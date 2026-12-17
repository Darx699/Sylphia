## Offline MapDB browser and opt-in HTTPS downloads. One owned worker
## handles network, JSON, chart validation and file I/O off the Redot thread.
import std/[algorithm, atomics, json, math, monotimes, os, sets, strutils, tempfiles]
from std/unicode import validateUtf8, toLower
import ./[charts, digest]
when defined(windows):
  from std/winlean import moveFileW

const
  MapDbUrl = "https://cdn.rhythia.net/index.json"
  MapDbSnapshot = staticRead("catalog_mapdb.json")
  MaxCatalog = 16 * 1024 * 1024
  MaxMap = 128 * 1024 * 1024
  MaxEntries = 100_000
  MaxUrl = 8192
  CacheName* = "catalog_cache.json"
  EndpointName* = "catalog_url.txt"

type
  CatalogEntry* = object
    id*, title*, creator*, difficultyName*, download*: string
    difficulty*, noteCount*, version*: int
    broken*: bool
    checksum, expectedRanked: string
  CatalogOrigin* = enum coBundled, coLegacy, coSaved, coUpdated
  CatalogResult* = object
    origin: CatalogOrigin
    custom: bool
    entries*: seq[CatalogEntry]
    installed*: bool
    message*: string
  JobKind = enum cached, refresh, install
  Job = object
    kind: JobKind
    discover: bool
    dataDir: string
    entry: CatalogEntry

var
  catalogOrigin*: CatalogOrigin
  customEndpoint: bool
  indexed: bool
  previousSearch: string
  resultIndices: seq[int]
  searchKeys: seq[string]
  running: bool
  cancelled: Atomic[bool]
  jobs: Channel[Job]
  replies: Channel[CatalogResult]
  worker: Thread[void]

template ensure(condition: bool, message: string) =
  if not (condition): raise newException(ValueError, message)

proc checkCancel() =
  ensure not cancelled.load(), "Cancelled"

func validId(id: string): bool =
  id.len in 1..128 and id[0] != '_' and
    id.allCharsInSet({'a'..'z', '0'..'9', '-', '_'})

func hostEnd(url: string): int =
  let stop = url.find({'/', '?'}, 8)
  if stop < 0: url.len else: stop

func validCatalogUrl*(url: string): bool =
  ## Deliberately narrow subset of HTTPS. No alternate ports, fragments,
  ## numeric hosts, embedded credentials, backslashes or raw control bytes.
  if url.len notin 9..MaxUrl or not url.startsWith("https://"): return
  var hexRemaining = 0
  for c in url:
    if c notin {'!'..'~'} or c in {'#', '\\', '"', '<', '>'}: return
    if hexRemaining > 0:
      if c notin HexDigits: return
      dec hexRemaining
    elif c == '%': hexRemaining = 2
  if hexRemaining > 0: return
  let host = url[8 ..< hostEnd(url)].toLowerAscii()
  if host.len notin 4..253 or '.' notin host or host[^1] notin Letters: return
  if host.endsWith(".local") or host.endsWith(".localhost"): return
  for label in host.split('.'):
    if label.len notin 1..63 or label[0] == '-' or label[^1] == '-' or
        not label.allCharsInSet(Letters + Digits + {'-'}): return
  true

func readable(value: string): bool =
  value.len in 1 .. 4096 and validateUtf8(value) == -1 and
    value.find({'\0' .. '\31', '\127'}) == -1

proc number(node: JsonNode, fallback: int, low, high: int): int =
  if node == nil: return fallback
  case node.kind
  of JInt:
    let n = node.getBiggestInt()
    if n in low..high: return n.int
  of JFloat:
    let n = node.getFloat()
    if n in low.float..high.float and floor(n) == n: return n.int
  else: discard
  fallback

proc unpack(node: JsonNode, hint: string, entry: var CatalogEntry): bool =
  if node == nil or node.kind != JObject: return
  entry.id = if node.hasKey("id"): node{"id"}.getStr.strip else: hint
  entry.title = node{"name"}.getStr.strip
  entry.download = node{"download"}.getStr
  entry.difficultyName = node{"difficulty_name"}.getStr.strip
  entry.version = number(node{"version"}, -1, 0, 1_000_000)
  entry.difficulty = number(node{"difficulty"}, -2, -1, 10)
  entry.noteCount = number(node{"note_count"}, 0, 0, 100_000)
  entry.broken = node{"broken"}.getBool()
  if not entry.id.validId or not entry.title.readable or
      not entry.difficultyName.readable or not entry.download.validCatalogUrl or
      entry.version < 0 or entry.difficulty < -1: return
  if node.hasKey("sha256"):
    entry.checksum = node{"sha256"}.getStr.toLowerAscii()
    if entry.checksum.len != 64 or not entry.checksum.allCharsInSet(HexDigits): return
  let authors = node{"author"}
  if authors == nil or authors.kind != JArray or authors.len notin 1..64: return
  for author in authors:
    let name = author.getStr.strip
    if not name.readable: return
    if entry.creator != "": entry.creator.add ", "
    entry.creator.add name
    if entry.creator.len > 4096: return
  true

proc catalogDocument(data: string): JsonNode =
  ensure data.len in 1..MaxCatalog and data.validateUtf8 == -1, "Invalid catalogue size or encoding"
  # Bound memory and recursion before descending into arbitrary server JSON.
  var depth, nodes: int
  var quoted, escaped: bool
  for c in data:
    if quoted:
      if escaped: escaped = false
      elif c == '\\': escaped = true
      elif c == '"': quoted = false
    else:
      case c
      of '"': quoted = true
      of '{', '[':
        inc depth
        inc nodes
        ensure depth <= 16, "Catalogue nesting exceeds the limit"
      of '}', ']':
        dec depth
        ensure depth >= 0, "Invalid catalogue"
      of ',': inc nodes
      else: discard
  ensure nodes <= 1_500_000, "Catalogue exceeds the memory budget"
  result = parseJson(data)

proc parseCatalog*(data: string): seq[CatalogEntry] =
  var root = catalogDocument(data)
  if root.kind == JObject and root{"kind"}.getStr == "online_catalog":
    let payload = root{"payload"}.getStr
    ensure payload.len > 0 and payload.len == root{"payload_size"}.getInt(-1) and
      root{"payload_sha256"}.getStr == sha256Hex(payload), "Invalid catalogue envelope"
    root = catalogDocument(payload)
  if root.kind == JObject and root.hasKey("maps"): root = root["maps"]
  ensure root.kind in {JArray, JObject} and root.len <= MaxEntries, "Invalid catalogue container"
  var seen: HashSet[string]
  template addEntry(node: JsonNode, hint: string) =
    var entry: CatalogEntry
    if unpack(node, hint, entry) and not seen.containsOrIncl(entry.id):
      result.add move(entry)
  if root.kind == JArray:
    for item in root: addEntry(item, "")
  else:
    for id, item in root: addEntry(item, id)
  ensure result.len > 0, "No valid catalogue entries"
  result.sort(proc(a, b: CatalogEntry): int = cmp(a.id, b.id))

when defined(windows):
  # WinHTTP uses the OS trust store. Never change certificate verification.
  {.push stdcall, dynlib: "winhttp.dll", importc, gcsafe.}
  proc WinHttpOpen(agent: WideCString, mode: uint32, proxy, bypass: WideCString,
                   flags: uint32): pointer
  proc WinHttpConnect(session: pointer, host: WideCString, port: uint16,
                      reserved: uint32): pointer
  proc WinHttpOpenRequest(conn: pointer, verb, path, version, referer: WideCString,
                          accept: pointer, flags: uint32): pointer
  proc WinHttpSetTimeouts(handle: pointer, dns, conn, send, recv: int32): int32
  proc WinHttpSetOption(handle: pointer, option: uint32, data: pointer, size: uint32): int32
  proc WinHttpSendRequest(handle: pointer, headers: WideCString, size: uint32,
                          body: pointer, length, total: uint32, context: uint): int32
  proc WinHttpReceiveResponse(handle, reserved: pointer): int32
  proc WinHttpQueryHeaders(handle: pointer, prop: uint32, name: WideCString,
                           buf: pointer, size, index: ptr uint32): int32
  proc WinHttpReadData(handle, buffer: pointer, size: uint32, count: ptr uint32): int32
  proc WinHttpCloseHandle(handle: pointer): int32
  {.pop.}

proc fetch(url: string, limit: int): string =
  ensure url.validCatalogUrl, "Expected a direct HTTPS address"
  checkCancel()
  when defined(windows):
    let stop = url.hostEnd
    let host = url[8 ..< stop]
    var path = url[stop .. ^1]
    if not path.startsWith('/'): path.insert("/")
    let deadline = getMonoTime().ticks + 45_000_000_000'i64
    let session = WinHttpOpen(newWideCString("Sylphia/1"), 1, nil, nil, 0)
    ensure session != nil, "Windows HTTPS unavailable"
    defer: discard WinHttpCloseHandle(session)
    ensure WinHttpSetTimeouts(session, 3500, 3500, 3500, 3500) != 0, "HTTPS timeout setup failed"
    let conn = WinHttpConnect(session, newWideCString(host), 443, 0)
    ensure conn != nil, "Could not connect to catalogue host"
    defer: discard WinHttpCloseHandle(conn)
    let request = WinHttpOpenRequest(conn, newWideCString("GET"), newWideCString(path),
                                     nil, nil, nil, 0x00800000)
    ensure request != nil, "HTTPS request failed"
    defer: discard WinHttpCloseHandle(request)
    var disabled = 1'u32 or 2'u32 or 4'u32 # cookies, redirects, automatic auth
    ensure WinHttpSetOption(request, 63, addr disabled, 4) != 0, "HTTPS policy unavailable"
    checkCancel()
    ensure WinHttpSendRequest(request, nil, 0, nil, 0, 0, 0) != 0, "Connection or TLS failed"
    checkCancel()
    ensure WinHttpReceiveResponse(request, nil) != 0, "Server did not respond"
    var status, length: uint32
    var size = 4'u32
    ensure WinHttpQueryHeaders(request, 0x20000013, nil, addr status, addr size, nil) != 0,
      "Cannot read HTTP status"
    ensure status == 200, "HTTP " & $status & " (requires a direct link)"
    size = 4
    let hasLength = WinHttpQueryHeaders(request, 0x20000005, nil, addr length, addr size, nil) != 0
    ensure not hasLength or length.int <= limit, "Download exceeds size limit"
    var buf = newString(64 * 1024)
    while true:
      checkCancel()
      ensure getMonoTime().ticks <= deadline, "Download timed out"
      var count: uint32
      ensure WinHttpReadData(request, addr buf[0], buf.len.uint32, addr count) != 0,
        "Download interrupted"
      if count == 0: break
      ensure result.len + count.int <= limit, "Download exceeds size limit"
      let start = result.len
      result.setLen(start + count.int)
      copyMem(addr result[start], addr buf[0], count.int)
    ensure not hasLength or length.int == result.len, "Truncated download"
  else:
    raise newException(IOError, "HTTPS catalogue requires Windows")

proc readSmall(path: string, limit: int): string =
  let file = open(path, fmRead)
  defer: file.close()
  let size = file.getFileSize()
  ensure size in 1'i64 .. limit.int64, "Invalid catalogue file size"
  result = newString(size.int)
  ensure file.readBuffer(addr result[0], result.len) == result.len, "Short read"
  if result.startsWith("\xEF\xBB\xBF"): result = result[3 .. ^1]

proc stage(path, data: string, replace: bool) =
  let folder = path.parentDir()
  createDir(folder)
  let (file, tmp) = createTempFile(".sylphia-", ".part", folder)
  try:
    try:
      ensure file.writeBuffer(unsafeAddr data[0], data.len) == data.len, "Incomplete write"
      file.flushFile()
    finally: file.close()
    ensure getFileSize(tmp) == data.len, "Incomplete staging file"
    checkCancel()
    if replace: moveFile(tmp, path)
    else:
      when defined(windows):
        ensure moveFileW(newWideCString(tmp), newWideCString(path)) != 0,
          "Already installed or destination unavailable"
      else:
        createHardlink(tmp, path)
  finally:
    if fileExists(tmp): removeFile(tmp)

proc installSspm*(dir: string, entry: CatalogEntry, data: string): string =
  ## Never use server path components, extensions or map title as filenames.
  ensure dir.len > 0 and entry.id.validId and not entry.broken, "Unavailable map"
  ensure data.len in 1..MaxMap, "Invalid download size"
  if entry.checksum != "":
    ensure sha256Hex(data) == entry.checksum, "Map checksum mismatch"
  if entry.expectedRanked != "":
    ensure sha256Hex(sha256Hex(data)) == entry.expectedRanked, "Ranked map revision changed"
  let chart = parseSspm(data, false)
  ensure chart.audioExt != "" and chart.notes.len > 0, "Map requires embedded music and notes"
  let folder = dir / "maps"
  ensure not symlinkExists(folder), "Map folder is a link"
  result = folder / ("online-" & entry.id & ".sspm")
  stage(result, data, false)

func publicMap(e: CatalogEntry): bool =
  e.id.validId and e.download == "https://cdn.rhythia.net/maps/" & e.id & ".sspm"

proc canInstall*(entry: CatalogEntry): bool =
  not entry.broken and (entry.publicMap or customEndpoint)

proc catalogDisplay*(entries: seq[CatalogEntry], query: string): lent seq[int] =
  ## Build once on opening or refresh. Never copy the whole list while drawing.
  let needle = toLower(query.strip)
  if not indexed or searchKeys.len != entries.len:
    searchKeys.setLen(entries.len)
    for i, item in entries:
      searchKeys[i] = toLower(item.title & " " & item.creator & " " & item.difficultyName & " " & item.id)
    indexed = false
  if not indexed or needle != previousSearch:
    resultIndices.setLen(0)
    let words = needle.splitWhitespace()
    for i, key in searchKeys:
      var ok = true
      for word in words:
        if word notin key:
          ok = false
          break
      if ok: resultIndices.add i
    previousSearch = needle
    indexed = true
  resultIndices

proc savedCatalog(dataDir: string): CatalogResult =
  let base = dataDir.parentDir
  var files = @[dataDir/CacheName, dataDir/".mapdb_cache.json",
                dataDir/"data/online"/CacheName]
  for name in ["Rhythia2", "SoundSpacePlus", "Rhythia", "Sound Space Plus"]:
    for location in [base,base/"Godot/app_userdata",base/"Redot/app_userdata"]:
      let dir = location/name
      if symlinkExists(dir) or not dirExists(dir): continue
      files.add dir/"data/online"/CacheName
      files.add dir/".mapdb_cache.json"
  for i,path in files:
    checkCancel()
    if not fileExists(path) or symlinkExists(path): continue
    try:
      result.entries = parseCatalog(readSmall(path, MaxCatalog))
      result.origin = if i == 0: coSaved else: coLegacy
      break
    except CatchableError: discard
  if result.entries.len == 0:
    result.origin = coBundled
    result.entries = parseCatalog(MapDbSnapshot)
  let config = dataDir / EndpointName
  if fileExists(config) and result.origin == coSaved:
    try: result.custom = readSmall(config, MaxUrl + 8).strip.validCatalogUrl
    except CatchableError: discard

proc execute(job: Job): CatalogResult =
  let cache = job.dataDir / CacheName
  let config = job.dataDir / EndpointName
  ensure job.dataDir != "", "Missing profile directory"
  checkCancel()
  case job.kind
  of cached:
    if job.discover: return savedCatalog(job.dataDir)
    if not fileExists(cache):
      result.message = if fileExists(config): "Refresh to fetch your catalogue"
                       else: "Add an HTTPS address to catalog_url.txt in your user folder"
      return
    result.entries = parseCatalog(readSmall(cache, MaxCatalog))
    result.message = $result.entries.len & " cached maps"
  of refresh:
    result.custom = fileExists(config)
    ensure result.custom or job.discover, "Set an HTTPS address in catalog_url.txt"
    let url = if result.custom: readSmall(config, MaxUrl + 8).strip else: MapDbUrl
    result.origin = coUpdated
    let data = fetch(url, MaxCatalog)
    checkCancel()
    result.entries = parseCatalog(data)
    stage(cache, data, true)
    result.message = $result.entries.len & " maps available"
  of install:
    ensure not job.entry.broken and job.entry.id.validId, "Unavailable map"
    if not job.entry.publicMap:
      ensure fileExists(config), "Set an HTTPS address in catalog_url.txt"
      let url = readSmall(config, MaxUrl + 8).strip
      ensure url.validCatalogUrl, "Catalogue disabled"
    let data = fetch(job.entry.download, MaxMap)
    checkCancel()
    discard installSspm(job.dataDir, job.entry, data)
    result.installed = true
    result.message = "Installed " & job.entry.title

proc run() {.thread.} =
  let job = jobs.recv()
  var response: CatalogResult
  try: response = execute(job)
  except CatchableError as err:
    response.message = if cancelled.load(): "Cancelled" else: err.msg
    if job.kind == refresh and not cancelled.load():
      try:
        if job.discover:
          let reason = response.message
          response = savedCatalog(job.dataDir)
          response.message = reason
        else: response.entries = parseCatalog(readSmall(job.dataDir / CacheName, MaxCatalog))
        response.message.add " • Using saved catalogue"
      except CatchableError: discard
  replies.send(move response)

proc catalogBusy*(): bool = running

proc cancelCatalog*() =
  if running: cancelled.store(true)

proc cleanup() =
  jobs.close()
  replies.close()
  reset jobs
  reset replies
  running = false
  cancelled.store(false)

proc begin(job: Job) =
  if running: return
  jobs.open()
  replies.open()
  cancelled.store(false)
  jobs.send(job)
  try:
    createThread(worker, run)
    running = true
  except CatchableError:
    discard jobs.recv()
    cleanup()
    raise

proc startCatalog*(dataDir: string, refresh = false) =
  begin(Job(kind: (if refresh: JobKind.refresh else: cached), dataDir: dataDir))

proc startDiscover*(dataDir: string, refresh = false) =
  begin(Job(kind: (if refresh: JobKind.refresh else: cached), dataDir: dataDir,
    discover: true))

proc startInstall*(dataDir: string, entry: CatalogEntry) =
  begin(Job(kind: install, dataDir: dataDir, entry: entry))

proc installRanked*(dataDir,id,fp,title:string) =
  ensure id.validId and fp.len == 64 and fp.allCharsInSet(HexDigits),"Invalid map"
  startInstall(dataDir,CatalogEntry(id:id,title:title,expectedRanked:fp,
    download:"https://cdn.rhythia.net/maps/" & id & ".sspm"))

proc takeCatalog*(response: var CatalogResult): bool =
  if not running: return false
  var ready = replies.tryRecv()
  if not ready.dataAvailable: return false
  worker.joinThread()
  response = move ready.msg
  if response.entries.len > 0:
    indexed = false
    customEndpoint = response.custom
    catalogOrigin = response.origin
  cleanup()
  true

proc stopCatalog*() =
  if not running: return
  cancelCatalog()
  worker.joinThread()
  discard replies.recv()
  cleanup()
