import std/[json, os, strutils, tempfiles, unittest]
import ../src/[charts, importer]

const
  builtins = currentSourcePath().parentDir().parentDir() / "songs"
  mp3 = "ID3\x04\x00\x00\x00\x00\x00\x00"
  ogg = "OggS\x00"

template scratch(body: untyped) =
  block:
    let folder {.inject.} = createTempDir("sylphia-charts-", "", getAppDir())
    defer: removeDir(folder)
    body

proc le(value, width: int): string =
  for i in 0..<width: result.add char((value shr (8*i)) and 255)

proc field(text: string): string = le(text.len, 2) & text

proc sspmOne(cover = "jpeg"): string =
  result = "SS+m" & le(1,4) & "example\ntest chart\nmapper\n" & le(5,4) &
    le(2,4) & "\x03\x02" & le(cover.len,8) & cover & "\x01" & le(ogg.len,8) & ogg
  result.add le(111,4) & "\x00\x02\x01"
  result.add le(99,4) & "\x01" & le(0x3fc00000,4) & le(0x3f000000,4)

proc sspmTwo(cover = ""): string =
  # Two marker types with an additional typed field and a custom array.
  let names = field("map-id") & field("map") & field("song") & le(2,2) &
    field("one") & field("two")
  let custom = le(1,2) & field("extra") & "\x0c\x01" & le(0,4) & le(2,2) & "ok"
  let schema = "\x02" & field("ssp_note") & "\x02\x07\x01\x00" &
               field("event") & "\x01\x09\x00"
  let events = le(99,4) & "\x00\x00\x01\x02\xff" & le(201,4) & "\x01" & field("event")
  result = "SS+m" & le(2,6) & repeat('\0', 20) & le(100,4) & le(1,4) & le(2,4) &
    "\x04\x00\x00\x01" & le(ord(cover.len > 0),1) & "\x00"
  var start = 128 + names.len
  for section in [custom, mp3, cover, schema, events]:
    result.add le(start,8) & le(section.len,8)
    start += section.len
  result.add names & custom & mp3 & cover & schema & events

suite "Sylphia chart formats":
  test "gameplay identity ignores packaging but catches edited notes":
    let a = parseRaw("first,2|1|111,1|0|99")
    let b = parseRaw("renamed,1|0|99,2|1|111")
    let moved = parseRaw("first,2|1|111,1|1|99")
    let shifted = parseRaw("first,2|1|110,1|0|99")
    check noteDigest(a.notes) == noteDigest(b.notes)
    check noteDigest(a.notes) != noteDigest(moved.notes)
    check noteDigest(a.notes) != noteDigest(shifted.notes)

  test "pre-upgrade entries are rescanned and forged cached matches fail at load":
    scratch:
      let cache = folder / "cache.json"
      writeFile(folder / "map.sspm", sspmOne())
      let original = scanLibrary([folder],cache).songs[0]
      var index = parseFile(cache)
      for key, row in index: row.delete("noteHash")
      writeFile(cache,$index)
      let upgraded = scanLibrary([folder],cache)
      check upgraded.cacheHits == 0
      check upgraded.songs[0].fingerprint == original.fingerprint
      check scanLibrary([folder],cache).cacheHits == 1
      index = parseFile(cache)
      const alias = staticRead("../src/legacy_notes.txt")[0..<129]
      for key, row in index: row["noteHash"] = %alias[0..<64]
      writeFile(cache,$index)
      let forged = scanLibrary([folder],cache).songs[0]
      check forged.rankedFingerprint == alias[65..^1]
      check forged.fingerprint == original.fingerprint
      expect ValueError: discard loadChart(forged)

  test "Discover revision survives an ID collision and cached rescans":
    scratch:
      let original = folder / "edit.sspm"
      let download = folder / "online-example.sspm"
      writeFile(original, sspmOne().replace("test chart", "edited chart"))
      writeFile(download, sspmOne())
      writeFile(folder / "online-copy.sspm", sspmOne())
      let ranked = loadSong(download)
      for pass in 0..1:
        let lib = scanLibrary([folder], folder / ".index")
        check lib.songs.len == 2 and lib.rejected == 0
        if pass == 1: check lib.cacheHits == 3
        check lib.songs[0].id == ranked.id and lib.songs[0].fingerprint != ranked.fingerprint
        check loadChart(lib.songs[1]).song.fingerprint == ranked.fingerprint

  test "bundled registry resolves every chart once, in curated order":
    let library = scanLibrary([builtins, builtins])
    check library.rejected == 0
    check library.songs.len == 3
    for i, song in library.songs:
      let c = loadChart(song)
      check song.noteCount == [760, 1862, 1471][i]
      check song.durationUs == [140357000'i64, 180453000, 117690000][i]
      check song.fingerprint.len == 64
      check c.notes.len == song.noteCount
      check c.audio.len == 0
      check c.audioExt == [".ogg", ".mp3", ".mp3"][i]
      check c.readAudio().len == [2003139, 4583015, 4751479][i]
    check library.songs[0].title == "Toby Fox - Big Shot"

  test "TXT conversion, ordering, sub-millisecond timing and malformed fields":
    let c = parseRaw("\xef\xbb\xbfraw,0|1|5,1.5|0|4.321,2|2|5,2|1|5,bad,0|NaN|0,0|0|-1,")
    check c.song.id == "raw"
    check c.song.warnings == 3
    check c.notes == @[Note(x: 0.5, y: 2, timeUs: 4321), Note(x: 0, y: 0, timeUs: 5000),
                       Note(x: 0, y: 1, timeUs: 5000), Note(x: 2, y: 1, timeUs: 5000)]
    expect ValueError: discard parseRaw(",0|0|0")
    expect ValueError: discard parseRaw("chart,1|0|Inf")
    expect ValueError: discard parseRaw("chart," & repeat(',', 110_000))

  test "SSPM v1 embedded audio, cover, integer and floating positions":
    let c = parseSspm(sspmOne())
    check c.notes == @[Note(x: 1.5, y: 0.5, timeUs: 99000), Note(x: 2, y: 1, timeUs: 111000)]
    check c.song.difficulty == 2 and c.song.durationUs == 111000
    check c.audioExt == ".ogg" and c.audio.len == ogg.len
    check parseSspm(sspmOne(), false).audio.len == 0

  test "legacy private metadata leaves the independently bounded note stream readable":
    let normal = sspmTwo()
    let privateTag = normal.replace("extra\x0c","extra\x00")
    check parseSspm(privateTag).notes == parseSspm(normal).notes
    expect ValueError: discard parseSspm(normal.replace("ssp_note\x02\x07","ssp_note\x02\x00"))

  test "SSPM v2 custom arrays, marker schema and advisory bad hash":
    let c = parseSspm(sspmTwo())
    check c.song.creator == "one, two"
    check c.song.difficulty == 3 and c.song.durationUs == 201000
    check c.song.warnings == 1
    check c.notes == @[Note(x: 1, y: 2, timeUs: 99000)]
    check c.audioExt == ".mp3" and c.audio.len == mp3.len

  test "SSPM truncation, huge lengths and overlap never escape the reader":
    for data in [sspmOne(), sspmTwo()]:
      for i in 0..<data.len:
        expect ValueError: discard parseSspm(data[0..<i])
    var bad = sspmTwo()
    bad[64..71] = bad[48..55]
    expect ValueError: discard parseSspm(bad)
    bad = sspmTwo()
    bad[72..79] = repeat('\xff',8)
    expect ValueError: discard parseSspm(bad)
    bad = sspmTwo()
    bad[34..37] = le(100001,4)
    expect ValueError: discard parseSspm(bad)

  test "local SSPMR types 0 through 4, rejection of paths outside the package":
    scratch:
      let registry = folder / "pack.sspmr"
      let music = folder / "music.mp3"
      let data = folder / "notes.txt"
      writeFile(music, mp3)
      writeFile(data, "raw,0|0|1")
      var lines = ""
      for kind in 0..4:
        let audioPath = if kind in [0,3]: "music.mp3" else: music
        let chart = if kind in [3,4]: "raw,0|0|1" elif kind == 1: data else: "notes.txt"
        lines.add $kind & ":~:map" & $kind & ":~:A:~:B:~:2:~:0:~:" & audioPath & ":~:" & chart & "\n"
      lines.add "0:~:bad:~:bad:~:bad:~:0:~:0:~:../music.mp3:~:notes.txt\n"
      writeFile(registry, lines)
      let lib = scanLibrary([folder])
      check lib.songs.len == 5 and lib.rejected == 1
      for i, song in lib.songs:
        check song.id == "map" & $i
        check loadChart(song).notes == @[Note(x: 2, y: 2, timeUs: 1000)]

  test "Vulnus multi-difficulty metadata, centered coordinates and safe paths":
    scratch:
      writeFile(folder / "meta.json",
        """{"_music":"2078819639.ogg","_title":"Example","_artist":"Artist","_mappers":["a","b"],
            "_difficulties":["official.json","hard.json","../evil.json"]}""")
      writeFile(folder / "2078819639.ogg", ogg)
      for name in ["official", "hard"]:
        writeFile(folder / (name & ".json"),
          """{"_name":"Hard","_notes":[null,{"_x":-1,"_y":0.5,"_time":1.25}]}""")
      let library = scanLibrary([folder])
      check library.rejected == 1
      check library.songs.len == 2
      check library.songs[0].id == "vmapimp_example"
      check library.songs[1].id == "vmapimp_example_hard"
      check library.songs[0].difficulty == 0 and library.songs[1].difficulty == -1
      check library.songs[0].creator == "a, b"
      check loadChart(library.songs[0]).notes == @[Note(x: 2, y: 0.5, timeUs: 1_250_000)]

  test "metadata cache, cancellation and revalidation on playback":
    scratch:
      let chartPath = folder / "sample.txt"
      let audioPath = folder / "sample.mp3"
      let cache = folder / "cache.json"
      writeFile(chartPath, "map,0|0|0")
      writeFile(audioPath, mp3)
      let cold = scanLibrary([folder], cache)
      let warm = scanLibrary([folder], cache)
      check cold.cacheHits == 0 and warm.cacheHits == 1
      let previous = readFile(cache)
      check scanLibrary([folder], cache, proc(): bool = true).songs.len == 0
      check readFile(cache) == previous
      let chart = loadChart(warm.songs[0])
      writeFile(audioPath, mp3 & "changed")
      expect ValueError: discard readAudio(chart)
      let changed = scanLibrary([folder], cache)
      check changed.cacheHits == 0
      check changed.songs[0].fingerprint != chart.song.fingerprint
      writeFile(chartPath, "map,1|2|3")
      expect ValueError: discard loadChart(chart.song)
      writeFile(cache, "{invalid")
      check scanLibrary([folder], cache).songs.len == 1
      check loadSong(chartPath, audioPath).noteCount == 1

  if getEnv("SYLPHIA_SSPM_FIXTURE") != "":
    test "original Shinsekai map, embedded MP3 and fractional notes":
      let c = loadChart(loadSong(getEnv("SYLPHIA_SSPM_FIXTURE")))
      check c.song.id == "dyamodash_shiraishi_-_shinsekai"
      check c.song.noteCount == 1067
      check c.song.durationUs == 89_923_000
      check c.audio.len == 1_526_941 and c.audioExt == ".mp3"
      let art = c.song.readCover()
      check art.len == 0x4f9ae and imageFormat(art) == "png"
      check c.notes[0] == Note(x: 2, y: 2, timeUs: 1_634_000)



suite "Sylphia staged content imports":
  test "TXT arbitrary companion name, idempotency, conflicts and source independence":
    scratch:
      let source = folder / "first chart.txt"
      let music = folder / "song soundtrack.mp3"
      let data = folder / "data"
      writeFile(source, "abc,0|0|2")
      writeFile(music, mp3)
      let imported = importContent(source, data, music)
      check imported.len == 1
      check imported[0].title == "first chart"
      check imported[0].path.startsWith(data / "maps")
      check fileExists(imported[0].path)
      let again = importContent(source, data, music)
      check again[0].path == imported[0].path
      writeFile(source, "abc,1|0|3")
      expect ValueError: discard importContent(source, data, music)
      writeFile(music, "broken")
      check loadChart(imported[0]).notes[0].timeUs == 2000
      check loadChart(imported[0]).readAudio().len == mp3.len
      check scanLibrary([data / "maps"]).songs.len == 1

  test "package containing an invalid entry leaves nothing installed":
    scratch:
      let registry = folder / "pack.sspmr"
      let data = folder / "data"
      writeFile(folder / "song.ogg", ogg)
      let good = "3:~:entry:~:Inline:~:Mapper:~:1:~:0:~:song.ogg:~:inline,0|0|100\n"
      writeFile(registry, good & "0:~:second:~:Bad:~:Mapper:~:1:~:0:~:song.ogg:~:../bad.txt")
      expect ValueError: discard importContent(registry, data)
      check not dirExists(data / "maps")
      writeFile(registry, good)
      let imported = importContent(registry, data)
      check imported.len == 1
      check imported[0].path.endsWith(".txt")
      check loadChart(imported[0]).notes[0].timeUs == 100000

  test "Vulnus import retains the manifest and referenced data only":
    scratch:
      let data = folder / "data"
      writeFile(folder / "meta.json",
        """{"_music":"2078819639.ogg","_title":"Example","_artist":"Artist",
        "_difficulties":["official.json","hard.json"]}""")
      writeFile(folder / "2078819639.ogg", ogg)
      writeFile(folder / "extra.gd", "unrelated")
      for name in ["official", "hard"]:
        writeFile(folder / (name & ".json"),
          """{"_name":"Hard","_notes":[{"_x":-1,"_y":0.5,"_time":1.25}]}""")
      let imported = importContent(folder, data)
      check imported.len == 2
      check imported[0].difficulty == 0
      check not fileExists(imported[0].path.parentDir() / "extra.gd")
      check loadChart(imported[1]).notes.len == 1
      check discover([data / "maps"]).len == 2

  test "SSPM import keeps embedded sound without a companion file":
    scratch:
      let file = folder / "map.sspm"
      writeFile(file, sspmOne())
      let songs = importContent(file, folder / "data")
      check songs.len == 1 and songs[0].audioPath == ""
      check loadChart(songs[0]).audio.len == ogg.len
      check readFile(songs[0].path) == sspmOne()

  test "failure after staging cleans up the private directory":
    scratch:
      let file = folder / "bad.sspm"
      let data = folder / "data"
      writeFile(file, sspmOne().replace("test chart", "test:~:chart"))
      expect ValueError: discard importContent(file, data)
      var count: int
      for kind, path in walkDir(data / "maps"): inc count
      check count == 0



# Header stubs exercise dimension preflight. The real Shinsekai fixture
# above verifies an intact PNG with compressed image data.
const pngHeader = "\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR" &
  "\x00\x00\x00\x03\x00\x00\x00\x04\x08\x02\x00\x00\x00\x00\x00\x00\x00"
const jpegHeader = "\xff\xd8\xff\xe0\x00\x04ab\xff\xc0\x00\x0b\x08\x00\x04" &
  "\x00\x03\x01\x01\x11\x00\xff\xd9"

proc detect(s: string): string = imageFormat(s.toOpenArrayByte(0,s.high))

proc webp(chunks: string): string = "RIFF" & le(chunks.len+4,4) & "WEBP" & chunks

suite "Image preflight and lazy SSPM covers":
  test "PNG, JPEG, lossless WebP, lossy WebP and extended WebP":
    let vp8l = "VP8L" & le(5,4) & "\x2f" & le(2+(3 shl 14),4) & "\x00"
    let vp8 = "VP8 " & le(10,4) & "\0\0\0\x9d\x01\x2a" & le(3,2) & le(4,2)
    let extended = "VP8X" & le(10,4) & le(0,4) & le(2,3) & le(3,3)
    check detect(pngHeader) == "png"
    check detect(jpegHeader) == "jpg"
    check detect(webp(vp8l)) == "webp"
    check detect(webp(vp8)) == "webp"
    check detect(webp(extended & vp8)) == "webp"
    check detect(webp(extended & vp8l)) == "webp"
    for data in [pngHeader, jpegHeader, webp(vp8l), webp(extended & vp8)]:
      for i in 0..<data.len:
        discard detect(data[0..<i]) # every truncated prefix must be safe
    check detect(webp(extended & vp8 & vp8l)) == ""
    check detect(webp(extended[0..^4] & le(4,3) & vp8l)) == ""
    check detect(webp("ANIM" & le(0,4) & vp8l)) == ""
    check detect(webp("VP8L" & le(5,4) & "\x2f" & le(0x1fffffff,4) & "\0")) == ""

  test "oversized, invalid, missing and compressed headers":
    var png = pngHeader
    png[16..23] = "\x00\x00\x20\x00\x00\x00\x20\x00"
    check detect(png) == ""
    png[16..23] = "\xff\xff\xff\xff\x00\x00\x00\x01"
    check detect(png) == ""
    check detect("\xff\xd8\xff\xe0\xff\xff" & jpegHeader) == ""
    check detect(pngHeader & repeat('x', 16*1024*1024)) == ""
    check detect("") == ""
    var bmp = "BM" & le(58,4) & le(0,4) & le(54,4) & le(40,4) & le(1,4) &
      le(1,4) & le(1,2) & le(24,2) & repeat('\0',28)
    check validBmp(bmp.toOpenArrayByte(0,bmp.high))
    check detect(bmp) == ""
    bmp[30] = '\x01'
    check not validBmp(bmp.toOpenArrayByte(0,bmp.high))

  test "v1 and v2 cache hits retain valid covers and reject stale ranges":
    scratch:
      let cache = folder / "cache.json"
      let v1 = folder / "one.sspm"
      let v2 = folder / "two.sspm"
      writeFile(v1, sspmOne(pngHeader))
      writeFile(v2, sspmTwo(jpegHeader))
      let cold = scanLibrary([folder], cache)
      let warm = scanLibrary([folder], cache)
      check warm.cacheHits == 2 and cold.songs == warm.songs
      require warm.songs.len == 2
      for i, song in warm.songs:
        check song.hasCover
        check imageFormat(song.readCover()) == ["png","jpg"][i]
      let old = loadSong(v1)
      var replacement = pngHeader
      replacement[^1] = 'x'
      writeFile(v1, sspmOne(replacement))
      check old.readCover().len == 0
      check loadSong(v1).readCover().len == replacement.len
      writeFile(v1,"SS+m")
      check old.readCover().len == 0
      check not parseSspm(sspmTwo()).song.hasCover
      check not parseSspm(sspmOne()).song.hasCover
      check Song().readCover().len == 0
