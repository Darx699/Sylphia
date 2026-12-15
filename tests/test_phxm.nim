import std/[base64, os, strutils, tempfiles, unittest]
import ../src/[charts, album]

func le(n: int, size = 4): string =
  for i in 0..<size: result.add char((n shr (8*i)) and 255)

func crc(data: string): string =
  var v = 0xffffffff'u32
  for c in data:
    v = v xor uint32(ord(c))
    for bit in 0..<8:
      if (v and 1) != 0: v = (v shr 1) xor 0xedb88320'u32
      else: v = v shr 1
  le(int(not v))

func stored(files: openArray[(string,string)]): string =
  var directory: string
  for (name, payload) in files:
    let common = le(20,2) & le(0,8) & crc(payload) & le(payload.len) &
      le(payload.len) & le(name.len,2) & le(0,2)
    directory.add "PK\x01\x02" & le(20,2) & common & le(0,10) & le(result.len) & name
    result.add "PK\x03\x04" & common & name & payload
  let eocd = "PK\x05\x06" & le(0) & le(files.len,2) & le(files.len,2) &
    le(directory.len) & le(result.len) & le(0,2)
  result.add directory & eocd

let
  info = """{"ID":"demo","Title":"Beat","Artist":"Tone","Mappers":["A","B"],"Difficulty":4,"Length":900}"""
  objects = le(12) & le(2) & le(1000) & "\0\x02\0" & le(500) &
    "\x01" & le(0x3f000000) & le(0xbe800000) & le(0,44)
  picture = decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")
  demo = stored([("metadata.json", info), ("objects.phxmo", objects),
    ("audio.ogg","OggSdemo"), ("cover.png",picture)])

suite "Rhythia PHXM":
  test "integer and centered coordinates, metadata, sorting, audio and artwork":
    let chart = parsePhxm(demo)
    check chart.song.title == "Tone - Beat" and chart.song.creator == "A, B"
    check chart.song.id == "demo" and chart.song.difficulty == 3
    check chart.song.durationUs == 1000000
    check chart.notes == @[Note(x: 1.5, y: 1.25, timeUs: 500000),
                           Note(x: 2, y: 2, timeUs: 1000000)]
    check chart.audioExt == ".ogg" and chart.audio.len == 8
    check chart.song.hasCover and parsePhxm(demo, false).audio.len == 0

  test "stored ZIP boundaries, checksums, traversal and object limits":
    for bad in [demo.replace("OggSdemo","OggSfaux"), demo[0..^2],
                demo.replace("metadata.json","../adata.json"),
                stored([("metadata.json", info), ("objects.phxmo",objects),("metadata.json",info)]),
                stored([("metadata.json", info), ("objects.phxmo",objects[0..^2])]),
                stored([("metadata.json", info), ("objects.phxmo",le(12) & le(100001) & objects[8..^1])])]:
      expect ValueError: discard parsePhxm(bad)
    for offset in [6, 8, 14, 18, 22, 26, 28, demo.len-6]:
      var damaged = demo
      damaged[offset] = char(ord(damaged[offset]) xor 1)
      expect ValueError: discard parsePhxm(damaged)

  test "direct, cached and registry-wrapped PHXM with no duplicate listing":
    let root = createTempDir("phxm-", "", getAppDir())
    defer: removeDir(root)
    let path = root / "chart.phxm"
    let cache = root / "cache.json"
    writeFile(path, demo)
    let song = loadSong(path)
    check song.albumCover().len == picture.len
    check song.loadChart().readAudio().len == 8
    check importSources(path)[0].fingerprint == song.fingerprint
    check scanLibrary([root],cache).songs.len == 1
    let warm = scanLibrary([root],cache)
    check warm.cacheHits == 1 and warm.songs[0].albumCover().len == picture.len
    let registry = root / "pack.sspmr"
    writeFile(registry, "0:~:demo:~:Tone - Beat:~:A, B:~:3:~:0:~::~:chart.phxm\n")
    check importSources(registry)[0].fingerprint == song.fingerprint
    check scanLibrary([root]).songs.len == 1
    writeFile(path,demo.replace("OggSdemo","OggSfaux"))
    expect ValueError: discard song.loadChart()

  test "missing embedded audio requires a companion":
    let root = createTempDir("phxm-audio-", "", getAppDir())
    defer: removeDir(root)
    let path = root / "silent.phxm"
    writeFile(path,stored([("metadata.json", info), ("objects.phxmo", objects)]))
    expect ValueError: discard loadSong(path)
    writeFile(root / "silent.ogg","OggSdemo")
    check loadSong(path).loadChart().readAudio().len == 8
