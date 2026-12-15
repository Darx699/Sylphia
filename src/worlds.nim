## Image-only backdrops. Never mount a world pack or execute user scripts.
import std/[algorithm, json, math, os, sets, strutils, tables, tempfiles]
from std/unicode import validateUtf8, runeLen, runeSubStr, runes
import ./charts

type
  World* = object
    name*, id*, path*, creator*, background*: string
    motion*: float64
    root, relative: string

const
  maxFiles = 4096
  maxWorlds = 256
  manifestLimit = 256 * 1024
  imageLimit = 16 * 1024 * 1024
  extensions = ["png", "jpg", "jpeg", "webp", "bmp"]

proc require(test: bool) =
  if not test: raise newException(ValueError, "Invalid or unsupported world")

proc displayText(s: string): string =
  result = s.strip()
  require(result.len > 0 and result.validateUtf8 == -1 and result.runeLen <= 128)
  for r in result.runes:
    require(r.int >= 32 and r.int notin 127..159 and
            r.int notin 0x2028..0x202e and r.int notin 0x2066..0x2069)

proc safeFile(root, relative: string): string =
  # Validate each unnormalized component before joining, including on reload.
  require(root.len > 0 and relative.len in 1..4096 and not relative.isAbsolute() and
          relative.validateUtf8 == -1 and ".." notin relative and '\0' notin relative)
  result = root
  for part in relative.replace('\\', '/').split('/'):
    require(part.len > 0 and part[^1] notin {'.', ' '} and
            part.find({'\0'..'\x1f', ':', '*', '?', '"', '<', '>', '|'}) < 0)
    let stem = part.split('.', 1)[0].strip().toUpperAscii()
    require(stem notin ["CON", "NUL", "AUX", "PRN", "CONIN$", "CONOUT$"] and
            not (stem.len == 4 and stem[0..2] in ["COM", "LPT"] and stem[3].isDigit))
    result = result / part
    require(not symlinkExists(result))
  require(fileExists(result))

proc imageType(path: string): string =
  let suffix = path.splitFile().ext.toLowerAscii()
  require(suffix.len > 1 and suffix[1..^1] in extensions)
  if suffix == ".jpeg": "jpg" else: suffix[1..^1]

proc imageMatches(bytes: seq[byte], expected: string): bool =
  if expected == "bmp": validBmp(bytes)
  else: imageFormat(bytes) == expected

proc readImage(w: World, probe: bool, budget: var int): seq[byte] =
  let path = safeFile(w.root, w.relative)
  require(path == w.path)
  let kind = imageType(path)
  let file = open(path, fmRead)
  defer: file.close()
  let size = file.getFileSize()
  require(size in 1..imageLimit)
  let count = if probe: min(size.int, 64 * 1024) else: size.int
  require(count <= budget)
  budget -= count
  result = newSeq[byte](count)
  require(file.readBuffer(addr result[0], count) == count)
  if imageMatches(result, kind) and (count == size or kind in ["jpg", "png"]): return
  # Some JPEG metadata precedes the dimension record. Other formats may
  # require the complete buffer to check a declared payload length.
  let rest = size.int - count
  require(rest > 0 and rest <= budget and kind != "png")
  budget -= rest
  result.setLen(size.int)
  require(file.readBuffer(addr result[count], rest) == rest)
  require(imageMatches(result, kind))

proc loadWorld*(w: World): seq[byte] =
  ## Load a discovered image. Always re-check the file in case it changed.
  var remaining = imageLimit
  readImage(w, false, remaining)

proc manifest(path: string, budget: var int): JsonNode =
  let file = open(path, fmRead)
  defer: file.close()
  let size = file.getFileSize()
  require(size in 1..manifestLimit and size <= budget)
  budget -= size.int
  var text = newString(size.int)
  require(file.readBuffer(addr text[0], text.len) == text.len)
  require(text.validateUtf8 == -1)
  var escaped, quoted: bool
  var depth, nodes: int
  for c in text:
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
        require(depth <= 12)
      of '}', ']':
        dec depth
        require(depth >= 0)
      of ',': inc nodes
      else: discard
  require(depth == 0 and nodes <= 1024)
  result = parseJson(text)
  require(result.kind == JObject and result{"schema_version"}.getFloat() == 1.0)

proc custom(root, relative: string, budget: var int): World =
  let doc = manifest(safeFile(root, relative), budget)
  result.id = "custom:" & displayText(doc{"id"}.getStr())
  result.name = displayText(doc{"name"}.getStr())
  result.creator = if doc.hasKey("creator"): displayText(doc["creator"].getStr()) else: "Unknown"
  result.root = root
  let filename = doc{"image"}.getStr().strip()
  require(filename.len in 1..4096 and not filename.isAbsolute())
  result.relative = "visuals/worlds/" & filename
  result.path = safeFile(root, result.relative)
  result.background = "#020307"
  let color = doc{"background_color"}.getStr()
  if color.len in [7, 9] and color[0] == '#' and color[1..^1].allCharsInSet(HexDigits):
    result.background = color
  let speed = if doc.hasKey("motion_speed"): doc["motion_speed"].getFloat(NaN) else: 0.0
  require(speed.classify notin {fcNaN, fcInf, fcNegInf})
  result.motion = clamp(speed, -0.1, 0.1)

proc customWorlds*(dataDir: string): seq[World] =
  ## Discover legacy backdrops first, then manifests in deterministic order.
  if dataDir.len == 0 or '\0' in dataDir or not dirExists(dataDir): return
  let root = dataDir.absolutePath().normalizedPath()
  # Bound aggregate discovery work even for thousands of invalid files.
  var manifestBudget = 32 * 1024 * 1024
  var imageBudget = 256 * 1024 * 1024
  block legacy:
    for base in ["panobg", "custombg"]:
      for ext in extensions:
        let relative = base & "." & ext
        if not fileExists(root / relative): continue
        try:
          let w = World(id: "ssp_custombg", name: "Custom Background", creator: "User",
            root: root, relative: relative, path: safeFile(root, relative), background: "#020307")
          discard readImage(w, true, imageBudget)
          result.add w
          break legacy
        except CatchableError: discard
  let folder = root / "visuals" / "worlds"
  if symlinkExists(root / "visuals") or symlinkExists(folder) or not dirExists(folder): return
  var files: seq[string]
  var visited = 0
  try:
    for kind, filename in walkDir(folder, relative = true):
      if visited >= maxFiles: break
      inc visited
      if kind == pcFile and filename.toLowerAscii().endsWith(".world.json"):
        files.add filename
  except CatchableError: return
  files.sort()
  var seen: HashSet[string]
  var checked: Table[string, bool]
  for filename in files:
    if result.len >= maxWorlds: break
    try:
      let w = custom(root, "visuals/worlds/" & filename, manifestBudget)
      if w.id in seen: continue
      if w.path notin checked:
        checked[w.path] = false
        discard readImage(w, true, imageBudget)
        checked[w.path] = true
      if checked[w.path]:
        seen.incl w.id
        result.add w
    except CatchableError: discard
  result.sort(proc(a, b: World): int =
    result = cmpIgnoreCase(a.name, b.name)
    if result == 0: result = cmp(a.id, b.id))

proc readBackdrop*(path: string): seq[byte] =
  ## Read the selected bytes once. The caller decodes this exact snapshot.
  if path.len == 0 or '\0' in path or path.startsWith("\\\\") or path.startsWith("//"):
    raise newException(ValueError, "Choose an image on a local disk.")
  let full = path.absolutePath().normalizedPath()
  let entry = World(path: full, root: full.parentDir(), relative: full.extractFilename())
  try:
    result = entry.loadWorld()
  except CatchableError:
    raise newException(ValueError, "Use a PNG, JPEG, WebP or BMP up to 16 MiB and 16 MP.")

proc writeUnique(folder, suffix: string, data: openArray[byte]): string =
  # createTempFile exclusively creates a new file, even across processes.
  let (file, path) = createTempFile("backdrop-", suffix, folder)
  try:
    try:
      when defined(windows):
        # Nim's temporary file stream defaults to CRT text mode.
        proc binaryMode(fd, mode: cint): cint {.importc: "_setmode", header: "<io.h>".}
        if binaryMode(file.getFileHandle().cint, 0x8000) == -1:
          raise newException(IOError, "Cannot open image in binary mode")
      if file.writeBuffer(unsafeAddr data[0], data.len) != data.len:
        raise newException(IOError, "Cannot save background")
      file.flushFile()
    finally:
      file.close()
    if getFileSize(path) != data.len: raise newException(IOError, "Incomplete background file")
    result = path
  except CatchableError:
    discard tryRemoveFile(path)
    raise

proc installBackdrop*(dataDir, sourcePath: string, data: seq[byte]):
    tuple[worlds: seq[World], index: int] =
  ## Commit only the approved bytes. A failed import removes its own files.
  let format = imageType(sourcePath)
  require(data.len in 1..imageLimit and imageMatches(data, format))
  require(dataDir.len > 0 and '\0' notin dataDir)
  let root = dataDir.absolutePath().normalizedPath()
  let folder = root / "visuals" / "worlds"
  require(not symlinkExists(root / "visuals") and not symlinkExists(folder))
  createDir(folder)
  require(not symlinkExists(root / "visuals") and not symlinkExists(folder))
  let name = displayText(sourcePath.splitFile().name.runeSubStr(0, 128))
  if customWorlds(root).len >= maxWorlds:
    raise newException(ValueError, "The custom background library is full.")
  let image = writeUnique(folder, "." & format, data)
  var descriptor: string
  try:
    let id = image.splitFile().name
    let manifest = $(%*{"schema_version": 1, "id": id, "name": name,
                        "creator": "User", "image": image.extractFilename()})
    descriptor = writeUnique(folder, ".world.json", manifest.toOpenArrayByte(0, manifest.high))
    result.worlds = customWorlds(root)
    for i, world in result.worlds:
      if world.id == "custom:" & id and world.path == image and world.loadWorld() == data:
        result.index = i
        return
    raise newException(IOError, "Cannot add the background to this library.")
  except CatchableError:
    if descriptor.len > 0: discard tryRemoveFile(descriptor)
    discard tryRemoveFile(image)
    raise
