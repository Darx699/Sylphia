## Import inert chart data only. Build a private sibling directory, validate
## every staged chart and its music, then expose the package in one rename.
import std/[os, strutils, tables, tempfiles]
import ./[album, charts, digest]
when defined(windows):
  from std/winlean import moveFileW

const
  MaxPackage = 1_073_741_824'i64
  MaxFile = MaxPackage div 2

type
  Staging = object
    dir: string
    remaining: int64
    artworkBudget: int
    cancelled: proc(): bool {.gcsafe.}

proc reject(message: string) {.noreturn.} = raise newException(ValueError, message)

proc checkpoint(stage: Staging) =
  if stage.cancelled != nil and stage.cancelled(): reject("Import cancelled")

proc localFile(path: string): string =
  if path.len notin 1..4096 or '\0' in path: reject("Invalid import path")
  result = absolutePath(path).normalizedPath()
  if result.startsWith("\\\\") or result.startsWith("//") or symlinkExists(result) or
     not fileExists(result):
    reject("Select a regular local file")

proc reserve(stage: var Staging, size: int64) =
  stage.checkpoint()
  if size <= 0 or size > MaxFile or size > stage.remaining:
    reject("Import package is empty or too large")
  stage.remaining -= size

proc destination(stage: Staging, name: string): string =
  if name.len notin 1..255 or name[0] == '.' or name.endsWith(".") or
      name.endsWith(" ") or name.find({'/', '\\', ':', '\0'}) != -1:
    reject("Invalid package filename")
  result = stage.dir / name
  if symlinkExists(result) or fileExists(result) or dirExists(result):
    reject("Conflicting package filenames")

proc save(stage: var Staging, name, data: string) =
  stage.reserve(data.len)
  writeFile(stage.destination(name), data)

proc saveArtwork(stage: var Staging, song: Song, stem: string) =
  if song.hasCover or stage.artworkBudget <= 0: return
  let bytes = song.sidecarCover(stage.artworkBudget)
  let ext = imageFormat(bytes)
  if ext == "" or bytes.len > stage.remaining: return
  stage.reserve(bytes.len)
  writeFile(stage.destination(stem & "." & ext), bytes)

proc copy(stage: var Staging, name, source: string) =
  ## A growing source cannot silently exceed the budget during copying.
  let input = open(localFile(source), fmRead)
  defer: input.close()
  var left = input.getFileSize()
  stage.reserve(left)
  let output = open(stage.destination(name), fmWrite)
  defer: output.close()
  var buffer = newString(64*1024)
  while left > 0:
    stage.checkpoint()
    let n = min(left, buffer.len).int
    if input.readBuffer(addr buffer[0], n) != n or output.writeBuffer(addr buffer[0], n) != n:
      reject("Short read or write while staging package")
    left -= n

proc copyVulnus(stage: var Staging, meta: string, songs: seq[Song]) =
  # Preserve the numeric music filename used by the legacy difficulty map.
  stage.copy("meta.json", meta)
  let music = songs[0].audioPath
  if music.parentDir() != meta.parentDir(): reject("Vulnus music must be beside meta.json")
  stage.copy(music.extractFilename(), music)
  for song in songs:
    if song.path.parentDir() != meta.parentDir(): reject("Keep Vulnus charts beside meta.json")
    stage.copy(song.path.extractFilename(), song.path)
  stage.saveArtwork(songs[0], "cover")

proc copyRegistry(stage: var Staging, songs: seq[Song]) =
  # Normalize absolute and inline records to relocatable, relative entries.
  # No original path, script, archive or unrelated sibling is retained.
  var registry: string
  for i, song in songs:
    for field in [song.id, song.title, song.creator]:
      if field.find({'\n','\r','\0'}) != -1 or ":~:" in field:
        reject("Cannot represent multiline metadata in SSPMR")
    let stem = "map-" & $i
    var chart, audio: string
    if song.inlineText() != "":
      chart = stem & ".txt"
      stage.save(chart, song.inlineText())
    else:
      chart = stem & splitFile(song.path).ext.toLowerAscii()
      stage.copy(chart, song.path)
    if song.audioPath != "":
      audio = stem & splitFile(song.audioPath).ext.toLowerAscii()
      stage.copy(audio, song.audioPath)
    stage.saveArtwork(song, stem)
    registry.add ["0", song.id, song.title, song.creator, $song.difficulty,
                  "0", audio, chart].join(":~:") & "\n"
    if registry.len > 64*1024*1024: reject("Package metadata too large")
  stage.save("pack.sspmr", registry)

proc existing(songs: seq[Song], dataDir: string): seq[Song] =
  let library = scanLibrary([dataDir/"maps", dataDir/"packs", dataDir/"vmaps"])
  var byId: Table[string, int]
  for i, song in library.songs: byId[song.id] = i
  for song in songs:
    if song.id in byId:
      let prior = library.songs[byId[song.id]]
      if prior.fingerprint != song.fingerprint:
        reject("A different revision of this map is installed: " & song.title)
      result.add prior
  if result.len != 0 and result.len != songs.len:
    reject("Only some maps in this package are installed. No files changed.")

proc publish(source, target: string) =
  if dirExists(target) or fileExists(target) or symlinkExists(target):
    reject("This package already exists. No files changed.")
  when defined(windows):
    # Avoid a copy/delete fallback on a locked or conflicting destination.
    if moveFileW(newWideCString(source), newWideCString(target)) == 0:
      raiseOSError(osLastError())
  else:
    moveDir(source, target)

proc stagePackage*(source, dataDir: string, incoming: seq[Song],
                   cancelled: proc(): bool {.gcsafe.} = nil): seq[Song] =
  ## Shared transaction for validated input. The caller checks the destination
  ## index first. Bulk import keeps one index for the entire worker lifetime.
  if dataDir == "" or '\0' in dataDir or incoming.len notin 1..1024:
    reject("Invalid content directory")
  let base = absolutePath(dataDir).normalizedPath()
  let maps = base / "maps"
  if symlinkExists(base) or symlinkExists(maps): reject("Linked destination folder")
  if cancelled != nil and cancelled(): reject("Import cancelled")
  createDir(maps)
  var stage = Staging(dir: createTempDir(".import-", "", maps), remaining: MaxPackage,
                      artworkBudget: 64*1024*1024, cancelled: cancelled)
  var published = false
  defer:
    if not published and stage.dir.parentDir() == maps and not symlinkExists(stage.dir):
      removeDir(stage.dir)
  let vulnus = source.extractFilename().toLowerAscii() == "meta.json"
  if vulnus: stage.copyVulnus(source, incoming)
  else: stage.copyRegistry(incoming)

  let registry = stage.dir / (if vulnus: "meta.json" else: "pack.sspmr")
  stage.checkpoint()
  result = importSources(registry)
  if result.len != incoming.len: reject("Staged package is incomplete")
  var identity: string
  for i, song in result:
    let expected = incoming[i]
    if song.id != expected.id or song.fingerprint != expected.fingerprint or
        song.creator != expected.creator or song.title != expected.title or
        song.difficulty != expected.difficulty:
      reject("Content changed during import")
    identity.add sha256Hex(song.id) & song.fingerprint
  let target = maps / ("import-" & sha256Hex(identity)[0..23])
  for song in result.mitems:
    song.path = target / song.path.extractFilename()
    if song.audioPath != "": song.audioPath = target / song.audioPath.extractFilename()
    if song.artworkPath != "": song.artworkPath = target / song.artworkPath.extractFilename()
  stage.checkpoint()
  publish(stage.dir, target)
  published = true

proc importContent*(path, dataDir: string, audioPath = ""): seq[Song] =
  ## dataDir is Sylphia's user directory, not the maps subdirectory.
  if dataDir == "" or '\0' in dataDir or path == "" or '\0' in path:
    reject("Invalid content directory")
  let source = localFile(if dirExists(path): path / "meta.json" else: path)
  let audio = if audioPath == "": "" else: localFile(audioPath)
  let incoming = importSources(source, audio)
  let base = absolutePath(dataDir).normalizedPath()
  if symlinkExists(base) or symlinkExists(base / "maps"): reject("Linked destination folder")
  result = existing(incoming, base)
  if result.len == 0: result = stagePackage(source, base, incoming)
