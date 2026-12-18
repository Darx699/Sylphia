## Read-only, engine-independent local library and chart decoders.
## Paths name regular files on disk. Keep songs/ beside a packaged build.
import std/[algorithm, json, math, os, parseutils, sets, strutils, times]
# Nim 2.2 includes the legacy SSPM marker checksum. No third-party module is needed.
{.push warning[Deprecated]: off.}
import std/sha1
{.pop.}
from std/unicode import validateUtf8
import ./digest

type
  Note* = object
    ## Gameplay coordinates (0..2) may include off-grid and fractional notes.
    x*, y*: float64
    timeUs*: int64

  Song* = object
    ## A small library entry. Binary assets load on demand.
    id*, title*, creator*, fingerprint*, path*, audioPath*: string
    difficulty*, noteCount*: int
    durationUs*: int64
    warnings*: int
    raw: string     # inline SSPMR chart, if present
    chartHash, audioHash, noteHash, rankedAlias: string
    coverOffset, coverSize: int
    coverHash: string
    musicOffset, musicSize: int
    artworkPath*: string  # Optional local Vulnus manifest reference

  Chart* = object
    song*: Song
    recordingName*: string  # Optional soundtrack name, independent of the map title.
    notes*: seq[Note]
    audio*: seq[byte]  # embedded audio only
    audioExt*: string

  Library* = object
    songs*: seq[Song]
    rejected*, warnings*, cacheHits*: int
    issues*: seq[string]

func chartDigest*(song: Song): string = song.chartHash
func rankedFingerprint*(song: Song): string =
  ## Scores, favorites, replays and local file integrity use fingerprint.
  ## Only the approved catalogue and ranked protocol use this identity.
  if song.rankedAlias != "": song.rankedAlias else: song.fingerprint

const legacyNotes = block:
  var index: seq[tuple[digest, fp: string]]
  for row in staticRead("legacy_notes.txt").splitLines:
    if row.len == 0: continue
    doAssert row.len == 129 and row[64] == ' '
    if index.len > 0: doAssert index[^1].digest < row[0..<64]
    index.add (row[0..<64], row[65..^1])
  index

func matchLegacy(song: var Song) =
  # A single immutable index can be shared by the library and audio workers.
  let i = legacyNotes.binarySearch(song.noteHash,
    proc(row: tuple[digest, fp: string], key: string): int = cmp(row.digest,key))
  if i >= 0: song.rankedAlias = legacyNotes[i].fp

func noteDigest*(notes: openArray[Note]): string =
  # Same sorted x, y, microsecond records as the server's verification archive.
  static: doAssert cpuEndian == littleEndian and sizeof(Note) == 24
  if notes.len == 0: return ""
  let bytes = cast[ptr UncheckedArray[char]](unsafeAddr notes[0])
  sha256Hex(bytes.toOpenArray(0, notes.len*sizeof(Note)-1))

func inlineText*(song: Song): string = song.raw
func musicSpan*(song: Song): tuple[offset, size: int] =
  (song.musicOffset, song.musicSize)

const
  MiB = 1024 * 1024
  MaxMedia = 512 * MiB
  MaxText = 64 * MiB
  MaxJson = 16 * MiB
  MaxNotes = 100_000
  MaxFiles = 250_000
  AudioTypes = [".ogg", ".mp3", ".wav"]

template require(ok: bool, message: string) =
  if not (ok): raise newException(ValueError, message)

proc readBounded(path: string, limit: int): string =
  ## Measure and read through one handle. Never follow appends past the cap.
  let f = open(path, fmRead)
  defer: f.close()
  let size = f.getFileSize()
  require size > 0 and size <= limit, "File is empty or too large"
  result = newString(int(size))
  require f.readBuffer(addr result[0], result.len) == result.len, "Truncated file"

proc asBytes(data: string): seq[byte] =
  result = newSeq[byte](data.len)
  if data.len > 0: copyMem(addr result[0], unsafeAddr data[0], data.len)

proc soundFormat(data: string, start, size: int): string =
  require start >= 0 and size >= 4 and size <= data.len - start, "Invalid audio range"
  case data[start ..< start+4]
  of "OggS": ".ogg"
  of "RIFF":
    require size >= 12 and data[start+8 ..< start+12] == "WAVE", "Invalid WAV"
    ".wav"
  else:
    require data[start ..< start+3] == "ID3" or
      (data[start] == '\xff' and (ord(data[start+1]) and 0xe0) == 0xe0),
      "Expected Ogg, MP3 or WAV audio"
    ".mp3"

proc metadata(s: string): string =
  result = s.strip()
  require result.len <= 65535 and '\0' notin result and validateUtf8(result) == -1,
    "Invalid chart metadata"

proc coordinate(value: float64): bool {.inline.} =
  abs(value) <= 1_000_000.0

proc addTimed(chart: var Chart, x, y, us: float64, origin: float64) =
  if coordinate(x) and coordinate(y) and us >= 0 and us <= 604_800_000_000.0:
    require chart.notes.len < MaxNotes, "Too many notes"
    chart.notes.add Note(x: origin-x, y: origin-y, timeUs: int64(round(us)))
  else:
    inc chart.song.warnings

proc finalize(chart: var Chart) =
  require chart.notes.len in 1..MaxNotes, "No playable notes"
  chart.notes.sort(proc(a, b: Note): int =
    result = cmp(a.timeUs, b.timeUs)
    if result == 0: result = cmp(a.y, b.y)
    if result == 0: result = cmp(a.x, b.x))
  chart.song.noteCount = chart.notes.len
  chart.song.durationUs = max(chart.song.durationUs, chart.notes[^1].timeUs)
  chart.song.id = metadata(chart.song.id)
  require chart.song.id != "", "Missing chart ID"
  if chart.song.title == "": chart.song.title = chart.song.id
  if chart.song.creator == "": chart.song.creator = "Unknown"
  chart.song.title = metadata(chart.song.title)
  chart.song.creator = metadata(chart.song.creator)

proc parseRaw*(text: string): Chart =
  ## Sound Space TXT. Consume tokens lazily so malformed fields cannot
  ## materialize an arbitrarily large nested array.
  require text.len <= MaxText and text.count(',') <= MaxNotes + 10_000,
    "Too many TXT fields"
  result.song.difficulty = -1
  var first = true
  for entry in text.split(','):
    if first:
      first = false
      result.song.id = entry.strip()
      result.song.id.removePrefix("\xef\xbb\xbf")
      continue
    let token = entry.strip()
    if token == "": continue
    if token.len > 256 or token.count('|') != 2:
      inc result.song.warnings
      continue
    var fields: array[3, float64]
    var i = 0
    for part in token.split('|'):
      let value = part.strip()
      if value.len == 0 or parseutils.parseFloat(value, fields[i]) != value.len: break
      inc i
    if i == 3:
      result.addTimed(fields[0], fields[1], fields[2] * 1000, 2)
    else:
      inc result.song.warnings
  result.finalize()

proc document(data: string): JsonNode =
  ## Preflight nesting before std/json's recursive descent, including on
  ## small Windows thread stacks. Ignore brackets in escaped strings.
  var depth, nodes: int
  var quoted, escaped: bool
  for ch in data:
    if quoted:
      if escaped: escaped = false
      elif ch == '\\': escaped = true
      elif ch == '"': quoted = false
    else:
      case ch
      of '"': quoted = true
      of '[', '{':
        inc depth
        inc nodes
        require depth <= 32, "JSON nesting too deep"
      of ']', '}': dec depth
      of ',': inc nodes
      else: discard
  require nodes <= 1_500_000, "JSON contains too many entries"
  result = parseJson(data)
  require result.kind == JObject, "Expected a JSON object"

proc vulnus(data: string): Chart =
  let doc = document(data)
  let notes = doc{"_notes"}
  require notes != nil and notes.kind == JArray and notes.len <= MaxNotes,
    "Invalid Vulnus note array"
  result.song.difficulty = -1
  result.song.id = metadata(doc{"_name"}.getStr())
  if result.song.id == "": result.song.id = "untitled"
  for n in notes:
    result.addTimed(n{"_x"}.getFloat(NaN), n{"_y"}.getFloat(NaN),
                    n{"_time"}.getFloat(NaN) * 1_000_000.0, 1)
  result.finalize()

include credits
include chart_images
include chart_sspm
include chart_phxm

proc filenameExt(path: string): string = splitFile(path).ext.toLowerAscii()

proc chartKind(song: Song): string =
  if song.raw != "": ".txt" else: filenameExt(song.path)

proc audioFile(path: string): string =
  for ext in AudioTypes:
    let candidate = changeFileExt(path, ext)
    if fileExists(candidate) and not symlinkExists(candidate): return candidate

proc decode(source: Song, indexing: bool): Chart =
  let kind = source.chartKind()
  let data = if source.raw != "": source.raw
             elif kind == ".txt": readBounded(source.path, MaxText)
             elif kind == ".json": readBounded(source.path, MaxJson)
             elif kind in [".sspm", ".phxm"]: readBounded(source.path, MaxMedia)
             else: raise newException(ValueError, "Unsupported chart type")
  let hash = sha256Hex(data)
  if not indexing:
    require hash == source.chartHash, "Chart has changed, refresh your library"

  case kind
  of ".txt": result = parseRaw(data)
  of ".json": result = vulnus(data)
  of ".sspm": result = parseSspm(data, not indexing and source.audioPath == "")
  of ".phxm": result = parsePhxm(data, not indexing and source.audioPath == "")
  else: raise newException(ValueError, "Unsupported chart type")

  if indexing:
    result.song.path = source.path
    result.song.raw = source.raw
    result.song.chartHash = hash
    if source.id != "":
      result.song.id = source.id
      result.song.title = if source.title != "": source.title else: source.id
      result.song.creator = if source.creator != "": source.creator else: "Unknown"
      result.song.difficulty = source.difficulty
    result.song.audioPath = source.audioPath
    if result.song.audioPath == "" and result.audioExt == "":
      result.song.audioPath = audioFile(source.path)
    if result.song.audioPath != "":
      require filenameExt(result.song.audioPath) in AudioTypes, "Unsupported audio type"
      let sound = readBounded(result.song.audioPath, MaxMedia)
      result.audioExt = soundFormat(sound, 0, sound.len)
      require result.audioExt == filenameExt(result.song.audioPath), "Mismatched audio type"
      result.song.audioHash = sha256Hex(sound)
    require result.audioExt != "", "Missing audio"
    # Two local copies can match across installations, independent of path.
    result.song.fingerprint = sha256Hex(hash & result.song.audioHash)
    result.song.noteHash = noteDigest(result.notes)
    result.song.matchLegacy()
  else:
    require source.noteCount == result.notes.len and source.durationUs == result.song.durationUs,
      "Inconsistent library entry, refresh your library"
    # Never trust a cached match to stand in for the actual decoded notes.
    if source.rankedAlias != "":
      require noteDigest(result.notes) == source.noteHash, "Ranked chart changed, refresh your library"
    result.song = source
    if source.audioPath != "": result.audioExt = filenameExt(source.audioPath)

proc loadChart*(song: Song): Chart =
  ## Revalidate even cached chart data before a run. External music is read
  ## separately via readAudio so clients can choose a streaming path instead.
  try: result = decode(song, false)
  except CatchableError as err: raise newException(ValueError, err.msg)

proc readAudio*(chart: Chart): seq[byte] =
  if chart.audio.len > 0: return chart.audio
  try:
    let sound = readBounded(chart.song.audioPath, MaxMedia)
    require sha256Hex(sound) == chart.song.audioHash, "Audio changed, refresh your library"
    result = asBytes(sound)
  except CatchableError as err: raise newException(ValueError, err.msg)

include chart_library
