## Included by album.nim. A slow internet lookup never blocks local art.
import std/[algorithm, atomics, json, monotimes, tables, tempfiles, uri]
from std/unicode import toLower, validateUtf8
import ./[coverhttps, digest]

const
  RemoteLimit = 3*1024*1024
  MaxPending = 16
  SylphiaCoverContact {.strdefine.} = ""
  ClientAgent = "Sylphia/0.4.0" & (if SylphiaCoverContact.len > 0:
      " (" & SylphiaCoverContact & ")" else: " (Windows rhythm game)")

type
  AlbumResult* = object
    fingerprint*: string
    data*: seq[byte]
    localOnly*: bool
  Query = object
    artist, title, path: string
    duration: int64
  CoverJob = object
    song: Song
    query: Query
    network, priority, allowWeb: bool
  CoverLane = object
    requests: Channel[CoverJob]
    replies: Channel[AlbumResult]
    worker: Thread[ptr CoverLane]
    started: bool
    active: CoverJob
    pending: seq[CoverJob]

var
  localLane, webLane: CoverLane
  nextSearch: int64
  retryAt: Table[string,int64]

func normalized(value: string): string =
  for c in value.toLower():
    if c.isAlphaNumeric or ord(c) >= 128: result.add c

func identify(song: Song, dataDir: string): Query =
  # Never use the chart author's name, file path, profile or fingerprint as
  # remote search fields. Vulnus appends difficulty names in square brackets.
  var name = song.title.strip()
  if dataDir.len == 0 or name.len notin 1..384 or name.validateUtf8 != -1 or
      name.find({'\0'..'\x1f','\\','/','\x7f','@'}) >= 0: return
  for field in [song.fingerprint,song.id]:
    if field.len > 0 and name == field: return
    if field.len >= 6: name = name.replace(field,"").strip()
  let suffix = name.rfind(" [")
  if suffix > 0 and name.endsWith(']'): name.setLen(suffix)
  name = name.replace(" – "," - ").replace(" — "," - ")
  let pieces = name.split(" - ",1)
  if pieces.len == 2: result.artist = pieces[0].strip()
  result.title = pieces[^1].strip()
  if pieces.len == 1 and song.path.splitFile.ext.toLowerAscii == ".txt": return
  if result.title == song.id or result.title == song.fingerprint: return
  if result.title.normalized in ["","unknownsong","unknown","untitled"]: return
  result.duration = song.durationUs div 1000
  # Share across charts of the same recording. Disambiguate title-only songs.
  let key = if result.artist == "": "t" & $result.duration else: "a" & result.artist.normalized
  result.path = dataDir/"covers"/(sha256Hex(key & "\0" & result.title.normalized) & ".cover")

proc fromDisk(q: Query): seq[byte] =
  if q.path.len == 0 or not local(q.path): return
  let f = open(q.path,fmRead)
  defer: f.close()
  let size = f.getFileSize()
  if size notin 12..RemoteLimit: return
  result.setLen(size)
  if f.readBuffer(addr result[0],result.len) != result.len or result.imageFormat == "":
    result.setLen(0)

proc cacheArtwork(q: Query, data: string) =
  let dir = q.path.parentDir
  if symlinkExists(dir) or symlinkExists(q.path): return
  createDir(dir)
  let (f, tmp) = createTempFile("cover-", ".part", dir)
  try:
    try:
      f.write(data)
      f.flushFile()
    finally: f.close()
    if getFileSize(tmp) == data.len: moveFile(tmp,q.path)
  finally:
    if fileExists(tmp): removeFile(tmp)

func mbid(s: string): bool =
  if s.len != 36: return false
  for i,c in s:
    if i in [8,13,18,23]:
      if c != '-': return false
    elif c notin HexDigits: return false
  true

func matches(q: Query, rec: JsonNode): bool =
  if rec{"title"}.getStr.normalized != q.title.normalized: return false
  if q.artist.len == 0:
    # Without an artist, require a close duration match as well.
    let length = rec{"length"}.getBiggestInt()
    return q.duration > 10000 and length in q.duration-3000..q.duration+11000
  let credits = rec{"artist-credit"}
  if credits == nil or credits.kind != JArray: return false
  var combined: string
  for item in credits:
    let name = item{"artist","name"}.getStr
    let alias = item{"name"}.getStr(name)
    if q.artist.normalized in [name.normalized,alias.normalized]: return true
    combined.add alias & item{"joinphrase"}.getStr
  combined.normalized == q.artist.normalized

proc candidates(q: Query, body: string): seq[string] =
  if body.len == 0 or body.validateUtf8 != -1: return
  let recordings = parseJson(body){"recordings"}
  if recordings == nil or recordings.kind != JArray: return
  var ranked: seq[tuple[score:int, path:string]]
  for rec in recordings:
    if not q.matches(rec): continue
    let releases = rec{"releases"}
    if releases == nil or releases.kind != JArray: continue
    for release in releases:
      if release{"status"}.getStr notin ["","Official"]: continue
      let group = release{"release-group"}
      let id = release{"id"}.getStr
      let gid = group{"id"}.getStr
      let category = group{"primary-type"}.getStr
      var score = if category in ["Album","EP","Single"]: 2 else: 0
      if release{"date"}.getStr() == rec{"first-release-date"}.getStr("-"): score += 2
      if release{"country"}.getStr == "XW": inc score
      if gid.mbid: ranked.add (score+1,"release-group/" & gid)
      if id.mbid: ranked.add (score,"release/" & id)
  ranked.sort(proc(a,b:tuple[score:int,path:string]):int = cmp(b.score,a.score))
  for item in ranked:
    if item.path notin result: result.add item.path
    if result.len == 3: break

proc download(q: Query): seq[byte] =
  # A second difficulty may have supplied the same cover while we waited.
  result = q.fromDisk()
  if result.len != 0: return
  func quoted(s: string): string =
    "\"" & s.replace("\"","\\\"") & "\""
  var query = "recording:" & quoted(q.title)
  if q.artist.len != 0: query.add " AND artist:" & quoted(q.artist)
  let search = "https://musicbrainz.org/ws/2/recording/?fmt=json&limit=5&query=" &
               encodeUrl(query,usePlus=false)
  let body = coverGet(search,1024*1024,ClientAgent)
  for path in q.candidates(body):
    checkOnline()
    let image = coverGet("https://coverartarchive.org/" & path & "/front-500",RemoteLimit,ClientAgent)
    if image.len < 12 or imageFormat(image.toOpenArrayByte(0,image.high)) == "": continue
    result = newSeq[byte](image.len)
    copyMem(addr result[0],unsafeAddr image[0],image.len)
    try: q.cacheArtwork(image)
    except CatchableError: discard  # still display the cover on read-only disks
    return

proc serve(lane: ptr CoverLane) {.thread.} =
  while true:
    let job = lane.requests.recv()
    if job.song.fingerprint.len == 0: break
    var reply = AlbumResult(fingerprint:job.song.fingerprint)
    try:
      if job.network:
        reply.data = job.query.download()
      else:
        reply.data = job.song.albumCover()
        if reply.data.len == 0: reply.data = job.query.fromDisk()
    except CatchableError: discard
    lane.replies.send(move reply)

proc busy(lane: CoverLane): bool = lane.active.song.fingerprint.len != 0

proc pump(lane: var CoverLane) =
  if lane.busy or lane.pending.len == 0: return
  if lane.pending[0].network and getMonoTime().ticks < nextSearch: return
  if not lane.started:
    lane.requests.open()
    lane.replies.open()
    createThread(lane.worker,serve,addr lane)
    lane.started = true
  lane.active = move lane.pending[0]
  lane.pending.delete(0)
  lane.requests.send(lane.active)

proc enqueue(lane: var CoverLane, job: CoverJob) =
  if lane.pending.len >= MaxPending: lane.pending.setLen(MaxPending-1)
  if job.priority: lane.pending.insert(job,0)
  else: lane.pending.add job
  lane.pump()

proc setAlbumOnline*(enabled: bool) =
  if online.load() == enabled: return
  online.store(enabled)
  if not enabled: webLane.pending.setLen(0)

proc requestAlbum*(s: Song, dataDir: string, online: bool, priority = true) =
  if s.fingerprint.len == 0: return
  for lane in [addr localLane,addr webLane]:
    if lane.active.song.fingerprint == s.fingerprint:
      if priority: lane.active.priority = true
      return
    for i,job in lane.pending:
      if job.song.fingerprint == s.fingerprint:
        if priority and i > 0: swap(lane.pending[0],lane.pending[i])
        if priority: lane.pending[0].priority = true
        return
  # Registry songs can retain megabytes of inline note data. The artwork
  # worker only needs those songs' paths, never the note string.
  let source = if s.path.splitFile.ext.toLowerAscii == ".sspmr":
                 Song(fingerprint:s.fingerprint,path:s.path,audioPath:s.audioPath)
               else: s
  localLane.enqueue(CoverJob(song:source,query:identify(s,dataDir),allowWeb:online,priority:priority))

proc poll(lane: var CoverLane, reply: var AlbumResult): bool =
  lane.pump()
  if not lane.busy: return false
  var r = lane.replies.tryRecv()
  if not r.dataAvailable: return false
  var job = move lane.active
  reply = move r.msg
  let now = getMonoTime().ticks
  if job.network:
    # Even rapid scrolling cannot send more than one search per second.
    nextSearch = now + 1_100_000_000'i64
    if reply.data.len == 0 and online.load():
      if retryAt.len >= 4096: retryAt.clear()
      retryAt[job.query.path] = now + 600_000_000_000'i64
  lane.pump()
  if reply.data.len > 0: return true
  reply.localOnly = not (job.allowWeb and online.load())
  if not job.network and not reply.localOnly and job.query.path.len > 0 and
      now >= retryAt.getOrDefault(job.query.path):
    job.network = true
    job.song = Song(fingerprint:reply.fingerprint)
    webLane.enqueue(job)
    return false
  true

proc takeAlbum*(reply: var AlbumResult): bool =
  webLane.poll(reply) or localLane.poll(reply)

proc stopAlbums*() =
  setAlbumOnline(false)
  for lane in [addr localLane,addr webLane]:
    if lane.started:
      lane.requests.send(CoverJob())
      lane.worker.joinThread()
      if lane[].busy: discard lane.replies.recv()
      lane.requests.close()
      lane.replies.close()
      reset lane[]
    else: lane.pending.setLen(0)
  retryAt.clear()
  nextSearch = 0
