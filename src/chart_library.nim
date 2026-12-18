## Included by charts.nim. A scan is local, synchronous and reentrant.
## Restrict references to the containing package, even for absolute SSPMR rows.
include chart_vulnus_ids

type
  Scan = object
    cancelled: proc(): bool {.gcsafe, closure.}
    library: Library
    importing: bool
    importBytes: int64
    known, seenPaths, claimed, embeddedRevisions, rankedRevisions: HashSet[string]
    cache, updated: JsonNode
    cachedBytes, retainedBytes, visited, attempted: int

proc stopped(scan: Scan): bool = scan.cancelled != nil and scan.cancelled()

proc keyPath(path: string): string =
  when defined(windows): normalizedPath(path).toLowerAscii()
  else: normalizedPath(path)

proc packageFile(folder, reference: string, absolute = false): string =
  let path = reference.strip().replace('\\', '/')
  require path.len in 1..4096 and '\0' notin path and not path.startsWith("//") and
    path.isAbsolute() == absolute, "Invalid package path"
  let relative = if absolute: relativePath(path, folder).replace('\\', '/') else: path
  result = folder
  for component in relative.split('/'):
    require component != "" and component != ".." and
      not component.endsWith(".") and not component.endsWith(" ") and
      ':' notin component, "Invalid package path"
    result = result / component
    require not symlinkExists(result), "Package links are unsupported"
  require fileExists(result), "Missing package file"

proc problem(scan: var Scan, path, message: string) =
  if scan.importing:
    raise newException(ValueError, extractFilename(path) & " - " & message)
  inc scan.library.rejected
  if scan.library.issues.len < 50:
    scan.library.issues.add extractFilename(path) & " - " & message[0..<min(256,message.len)]

proc stamp(path: string): string =
  let info = getFileInfo(path)
  require info.kind == pcFile and info.size in 1..MaxMedia, "Invalid file size"
  path & "\0" & $info.size & "\0" & $info.lastWriteTime.toUnix() &
    "." & $info.lastWriteTime.nanosecond

proc cacheKey(song: Song): string =
  var key = stamp(song.path)
  if song.audioPath != "": key.add "\0" & stamp(song.audioPath)
  key.add "\0" & song.id & "\0" & song.title & "\0" & song.creator & "\0" & $song.difficulty
  if song.raw != "": key.add "\0" & sha256Hex(song.raw)
  sha256Hex("sylphia-3\0" & key)

proc cached(source: Song, entry: JsonNode): Song =
  ## The cache supplies no paths. All paths originate in this scan.
  require entry != nil and entry.kind == JObject, "Invalid cache entry"
  result = source
  result.id = metadata(entry{"id"}.getStr())
  result.title = metadata(entry{"title"}.getStr())
  result.creator = metadata(entry{"creator"}.getStr())
  result.chartHash = entry{"chart"}.getStr()
  result.audioHash = entry{"audio"}.getStr()
  # Old entries have no gameplay hash. Re-read them once on the scan worker.
  result.noteHash = entry{"noteHash"}.getStr()
  require result.noteHash.len == 64 and result.noteHash.allCharsInSet(HexDigits), "Missing note hash"
  result.matchLegacy()
  if entry.hasKey("musicSize"):
    result.musicOffset = entry{"musicOffset"}.getInt()
    result.musicSize = entry{"musicSize"}.getInt()
    require source.chartKind() in [".sspm", ".phxm"] and result.musicOffset in 8..MaxMedia and
      result.musicSize in 4..MaxMedia-result.musicOffset, "Invalid embedded music range"
  if entry.hasKey("cover"):
    result.coverHash = entry{"cover"}.getStr()
    result.coverOffset = entry{"coverOffset"}.getInt()
    result.coverSize = entry{"coverSize"}.getInt()
    require source.chartKind() in [".sspm", ".phxm"] and result.hasCover and
      result.coverSize <= MaxMedia-result.coverOffset, "Invalid cover cache entry"
  result.durationUs = entry{"duration"}.getBiggestInt()
  result.noteCount = entry{"notes"}.getInt()
  result.warnings = entry{"warnings"}.getInt()
  result.difficulty = entry{"difficulty"}.getInt()
  require result.id != "" and result.title != "" and result.creator != "" and
    result.chartHash.len == 64 and result.audioHash.len == (if source.audioPath == "": 0 else: 64) and
    result.durationUs in 0'i64..4_294_967_295_000'i64 and result.noteCount in 1..MaxNotes and
    result.difficulty in -1..255 and result.warnings in 0..1_000_000, "Invalid cache entry"
  result.fingerprint = sha256Hex(result.chartHash & result.audioHash)

proc budgetFile(scan: var Scan, path: string) =
  let bytes = getFileSize(path)
  require bytes in 1..MaxMedia, "File is empty or too large"
  scan.importBytes += bytes
  require scan.importBytes <= 1_073_741_824'i64, "Package exceeds 1 GiB"

proc indexSong(scan: var Scan, source: Song): Song =
  inc scan.attempted
  require scan.attempted <= MaxFiles, "Library limit exceeded"
  var candidate = source
  if candidate.chartKind() == ".txt" and candidate.audioPath == "":
    candidate.audioPath = audioFile(candidate.path)
    require candidate.audioPath != "", "Missing TXT companion audio"
  if scan.importing:
    require scan.attempted <= 1024, "Too many charts in package"
    if candidate.chartKind() in [".sspm", ".phxm"] and candidate.audioPath == "":
      # Account for the fallback companion even if this file turns out
      # to have its own embedded soundtrack.
      let sibling = audioFile(candidate.path)
      if sibling != "": scan.budgetFile(sibling)
    if candidate.raw == "": scan.budgetFile(candidate.path)
    if candidate.audioPath != "": scan.budgetFile(candidate.audioPath)
  var key: string
  if scan.cache != nil:
    key = cacheKey(candidate)
    if scan.cache.hasKey(key):
      try:
        result = cached(candidate, scan.cache[key])
        scan.cachedBytes += ($scan.cache[key]).len + key.len + 4
        if scan.cachedBytes < MaxJson: scan.updated[key] = scan.cache[key]
        inc scan.library.cacheHits
        return
      except CatchableError: discard
  result = decode(candidate, true).song
  if key != "" and result.audioPath == candidate.audioPath and scan.cachedBytes < MaxJson:
    let entry = %*{"id": result.id, "title": result.title, "creator": result.creator,
      "chart": result.chartHash, "audio": result.audioHash, "noteHash": result.noteHash,
      "duration": result.durationUs,
      "notes": result.noteCount, "warnings": result.warnings, "difficulty": result.difficulty}
    if result.hasCover:
      entry["cover"] = %result.coverHash
      entry["coverOffset"] = %result.coverOffset
      entry["coverSize"] = %result.coverSize
    if result.musicSize > 0:
      entry["musicOffset"] = %result.musicOffset
      entry["musicSize"] = %result.musicSize
    scan.cachedBytes += ($entry).len + key.len + 4
    if scan.cachedBytes < MaxJson: scan.updated[key] = entry

const legacyDigests = block:
  var hashes: seq[string]
  for line in staticRead("legacy_hashes.txt").splitLines:
    if line.len > 65: hashes.add line[0..<64]
  hashes.sort()
  hashes

proc register(scan: var Scan, song: sink Song) =
  # A legacy registry or conversion may already own the ID of an official
  # download. Keep that revision playable without surfacing every conversion
  # from linked libraries. Package imports still require unique IDs.
  let standalone = not scan.importing and song.audioPath == "" and song.chartKind == ".sspm"
  if standalone and song.fingerprint in scan.embeddedRevisions: return
  let approved = not scan.importing and legacyDigests.binarySearch(song.rankedFingerprint) >= 0
  if song.id in scan.known:
    let download = standalone and song.path.extractFilename.startsWith("online-")
    if approved and song.rankedFingerprint in scan.rankedRevisions and not download and
        song.fingerprint != song.rankedFingerprint: return
    require download or approved, "Duplicate chart ID"
  scan.retainedBytes += song.raw.len + song.path.len + song.audioPath.len +
    song.title.len + song.creator.len + song.id.len
  require scan.retainedBytes <= 128 * MiB, "Library metadata limit exceeded"
  scan.known.incl song.id
  if approved: scan.rankedRevisions.incl song.rankedFingerprint
  if standalone: scan.embeddedRevisions.incl song.fingerprint
  scan.claimed.incl keyPath(song.path)
  scan.library.warnings += song.warnings
  scan.library.songs.add song

proc registry(scan: var Scan, path: string) =
  let folder = path.parentDir()
  let text = readBounded(path, MaxText)
  require text.count('\n') < 300_000, "SSPMR has too many lines"
  for line in text.splitLines():
    let row = line.strip()
    if row == "" or row.startsWith("#"): continue
    if scan.stopped or scan.attempted >= MaxFiles: break
    try:
      let fields = row.split(":~:", maxsplit = 8)
      require fields.len == 8, "Invalid SSPMR field count"
      let kind = parseInt(fields[0].strip())
      let difficulty = parseInt(fields[4].strip())
      require kind in 0..4 and difficulty in -1..255, "Invalid SSPMR type or difficulty"
      var source = Song(id: metadata(fields[1]), title: metadata(fields[2]),
        creator: metadata(fields[3]), difficulty: difficulty)
      require source.id != "", "Missing SSPMR chart ID"
      if fields[6].strip() != "":
        source.audioPath = packageFile(folder, fields[6], kind in [1,2,4])
        require filenameExt(source.audioPath) in AudioTypes, "Invalid SSPMR audio"
      if kind in [3,4]:
        source.path = path
        source.raw = fields[7]
        require source.raw != "" and source.audioPath != "", "Missing inline TXT or audio"
      else:
        source.path = packageFile(folder, fields[7], kind == 1)
        require filenameExt(source.path) in [".sspm", ".txt", ".phxm"], "Invalid SSPMR chart type"
      let resolved = scan.indexSong(source)
      scan.register(resolved)
    except CatchableError as err: scan.problem(path, err.msg)

proc slug(text: string): string =
  for c in text.toLowerAscii():
    if c in {'a'..'z','0'..'9','-','_'}: result.add c
    elif c == ' ' and not result.endsWith("_"): result.add '_'
  result = result.strip(chars = {'_'})
  if result == "": result = sha256Hex(text)[0..15]

proc vulnusFolder(scan: var Scan, path: string) =
  let folder = path.parentDir()
  let meta = document(readBounded(path, MaxJson))
  let diffs = meta{"_difficulties"}
  require diffs != nil and diffs.kind == JArray and diffs.len in 1..4096,
    "Invalid Vulnus difficulty list"
  let audio = packageFile(folder, meta{"_music"}.getStr())
  require filenameExt(audio) in AudioTypes, "Invalid Vulnus audio type"
  let artist = metadata(meta{"_artist"}.getStr("Unknown Artist"))
  let title = metadata(meta{"_title"}.getStr("Unknown Song"))
  var artwork: string
  for field in ["_cover", "_coverImage", "_coverArt", "cover"]:
    let refName = meta{field}.getStr()
    if refName == "" or filenameExt(refName) notin [".jpg", ".jpeg", ".png", ".webp"]: continue
    try:
      artwork = packageFile(folder, refName)
      break
    except CatchableError: discard  # optional artwork cannot invalidate a chart
  var creator = ""
  let mappers = meta{"_mappers"}
  if mappers != nil and mappers.kind == JArray:
    for m in mappers:
      let name = metadata(m.getStr())
      if name != "":
        if creator != "": creator.add ", "
        creator.add name
        require creator.len <= 65535, "Vulnus mapper list too long"
  var ids: HashSet[string]
  for i in 0..<diffs.len:
    if scan.stopped or scan.attempted >= MaxFiles: break
    try:
      let file = packageFile(folder, diffs[i].getStr())
      require filenameExt(file) == ".json", "Expected Vulnus difficulty JSON"
      var song = scan.indexSong(Song(path: file, audioPath: audio))
      song.artworkPath = artwork
      let name = if song.id == "untitled": $i else: song.id
      song.id = "vmapimp_" & slug(title)
      if i > 0: song.id.add "_" & slug(name)
      let base = song.id
      var n = i
      while song.id in ids:
        song.id = base & "_" & $n
        inc n
      ids.incl song.id
      song.title = artist & " - " & title
      if diffs.len > 1: song.title.add " [" & name & "]"
      if creator != "": song.creator = creator
      if file.extractFilename() == "official.json": song.difficulty = officialVulnus(audio)
      scan.register(song)
    except CatchableError as err: scan.problem(path, err.msg)

proc collect(scan: var Scan, folder: string, files: var seq[string], depth = 0) =
  if depth > 32 or scan.visited >= MaxFiles: return
  try:
    for kind, path in walkDir(folder):
      if scan.stopped or scan.visited >= MaxFiles: break
      inc scan.visited
      if path.len > 4096 or path.extractFilename().startsWith("."): continue
      case kind
      of pcDir: scan.collect(path, files, depth+1)
      of pcFile:
        if path.filenameExt() in [".sspmr", ".txt", ".sspm", ".phxm"] or
            path.extractFilename().toLowerAscii() == "meta.json":
          files.add path
      else: discard
  except CatchableError as err: scan.problem(folder, err.msg)

proc scanLibrary*(roots: openArray[string], cachePath = "",
                  cancelled: proc(): bool {.gcsafe, closure.} = nil): Library =
  ## Process roots in user order. Within a root, process registries first
  ## to avoid indexing packaged TXT charts twice under their raw IDs.
  var scan = Scan(cancelled: cancelled)
  if cachePath != "" and not scan.stopped:
    scan.updated = newJObject()
    try: scan.cache = document(readBounded(cachePath, MaxJson))
    except CatchableError: scan.cache = newJObject()
  for root in roots:
    if scan.stopped: break
    if root.len == 0 or root.len > 4096 or '\0' in root: continue
    if scan.attempted >= MaxFiles or scan.visited >= MaxFiles:
      scan.problem(root, "Library limit exceeded")
      break
    var files: seq[string]
    let path = absolutePath(root).normalizedPath()
    if dirExists(path): scan.collect(path, files)
    elif fileExists(path): files.add path
    else: continue
    files.sort()
    # Prefer the source SSPM when Rhythia also cached a converted PHXM.
    for pass in 0..2:
      for file in files:
        if scan.stopped or scan.attempted >= MaxFiles: break
        let ext = file.filenameExt()
        let priority = if ext in [".sspmr", ".json"]: 0 elif ext == ".phxm": 2 else: 1
        if pass != priority: continue
        let key = keyPath(file)
        if key in scan.claimed or scan.seenPaths.containsOrIncl(key): continue
        try:
          case ext
          of ".sspmr": scan.registry(file)
          of ".json":
            if file.extractFilename().toLowerAscii() == "meta.json": scan.vulnusFolder(file)
          of ".sspm", ".txt", ".phxm":
            let song = scan.indexSong(Song(path: file))
            if ext == ".phxm" and song.id in scan.known and song.rankedAlias == "": continue
            scan.register(song)
          else: discard
        except CatchableError as err: scan.problem(file, err.msg)
  if cachePath != "" and not scan.stopped:
    try:
      let folder = cachePath.parentDir()
      if folder != "": createDir(folder)
      let tmp = cachePath & "." & $getCurrentProcessId() & ".tmp"
      writeFile(tmp, $scan.updated)
      moveFile(tmp, cachePath)
    except CatchableError: inc scan.library.warnings
  result = move(scan.library)

proc discover*(roots: openArray[string], cachePath = ""): seq[Song] =
  scanLibrary(roots, cachePath).songs

proc importSources*(path: string, audioPath = ""): seq[Song] =
  ## Fail the whole import at the first invalid reference. Browsing remains
  ## tolerant so one broken chart cannot hide healthy library entries.
  var scan = Scan(importing: true)
  let ext = path.filenameExt()
  require audioPath == "" or ext in [".txt", ".sspm", ".phxm"], "Unexpected audio override"
  case ext
  of ".sspmr", ".json":
    let size = getFileSize(path)
    require size in 1..MaxText, "Invalid package size"
    scan.importBytes = size
    if ext == ".sspmr": scan.registry(path)
    else:
      require path.extractFilename().toLowerAscii() == "meta.json", "Select Vulnus meta.json"
      scan.vulnusFolder(path)
  of ".txt", ".sspm", ".phxm":
    var song = scan.indexSong(Song(path: path, audioPath: audioPath))
    if ext == ".txt": song.title = metadata(splitFile(path).name)
    scan.register(song)
  else: raise newException(ValueError, "Choose an SSPM, PHXM, TXT, SSPMR or Vulnus folder")
  require scan.library.songs.len > 0, "Empty package"
  result = move(scan.library.songs)

proc loadSong*(path: string, audioPath = ""): Song =
  ## Accept a direct chart plus optional explicit external audio, or pick
  ## the first valid difficulty in a package.
  try:
    require path != "" and '\0' notin path and '\0' notin audioPath, "Invalid path"
    if dirExists(path) or path.filenameExt() in [".sspmr", ".json"]:
      let library = scanLibrary([path])
      if library.songs.len > 0: return library.songs[0]
      if library.issues.len > 0: raise newException(ValueError, library.issues[0])
      raise newException(ValueError, "No playable charts in this package")
    var source = Song(path: absolutePath(path).normalizedPath())
    if audioPath != "": source.audioPath = absolutePath(audioPath).normalizedPath()
    result = decode(source, true).song
  except CatchableError as err: raise newException(ValueError, err.msg)
