import std/[base64, os, strutils, tempfiles, unittest]
import ../src/[album, charts, importer]

const png = "\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR" &
  "\x00\x00\x00\x03\x00\x00\x00\x04\x08\x02\x00\x00\x00\x00\x00\x00\x00"
const jpeg = "\xff\xd8\xff\xe0\x00\x04ab\xff\xc0\x00\x0b\x08\x00\x04" &
  "\x00\x03\x01\x01\x11\x00\xff\xd9"

template scratch(body: untyped) =
  block:
    let folder {.inject.} = createTempDir("sylphia-art-", "", getAppDir())
    defer: removeDir(folder)
    body

proc le(value, width: int): string =
  for i in 0..<width: result.add char((value shr (8*i)) and 255)
proc be(value: int, width = 4, bits = 8): string =
  for i in countdown(width-1,0): result.add char((value shr (bits*i)) and ((1 shl bits)-1))

proc frame(version, kind: int, art: string): string =
  let payload = if version == 2: "\0PNG" & char(kind) & "\0" & art
                else: "\x01image/png\0" & char(kind) & "\xff\xfeA\0\0\0" & art
  if version == 2: "PIC" & be(payload.len,3) & payload
  else: "APIC" & be(payload.len,4,if version == 4: 7 else: 8) & "\0\0" & payload

proc id3(version: int, frames: string): string =
  "ID3" & char(version) & "\0\0" & be(frames.len,4,7) & frames

proc oggPage(sequence, flags: int, lacing, data: string): string =
  "OggS\0" & char(flags) & le(0,8) & le(3,4) & le(sequence,4) &
    le(0,4) & char(lacing.len) & lacing & data

proc vorbisTag(field: string): string =
  let first = "\x01vorbis"
  let comment = "\x03vorbis" & le(240,4) & repeat('x',240) & le(1,4) &
    le(field.len,4) & field
  oggPage(0,2,"\x07\xff",first & comment[0..<255]) &
    oggPage(1,1,$char(comment.len-255),comment[255..^1])

proc sspm(cover, audio: string): string =
  "SS+m" & le(1,4) & "id\nexample\nmapper\n" & le(1,4) & le(1,4) &
    "\x02\x02" & le(cover.len,8) & cover & "\x01" & le(audio.len,8) & audio &
    le(1,4) & "\0\x01\x01"

suite "Local album artwork":
  test "audio stem, chart stem and conventional names take priority over tags":
    scratch:
      let path = folder / "chart.txt"
      let music = folder / "track.mp3"
      writeFile(path, "id,0|0|0")
      writeFile(music, id3(3, frame(3,3,png & "tag")))
      let song = loadSong(path, music)
      check song.mayHaveAlbum
      check song.albumCover().len == png.len+3
      writeFile(folder / "cover.webp", png & "shared")
      check song.albumCover().len == png.len+6
      writeFile(folder / "chart.png", png)
      check song.albumCover().len == png.len
      writeFile(folder / "track.jpg", jpeg)
      check imageFormat(song.albumCover()) == "jpg"
      let installed = importContent(path, folder / "user", music)
      check imageFormat(installed[0].albumCover()) == "jpg"
      check fileExists(installed[0].path.changeFileExt(".jpg"))

  test "ID3 v2.2, v2.3 and v2.4 prefer the front and ignore broken lengths":
    scratch:
      let source = folder / "song.mp3"
      let song = Song(audioPath: source)
      for version in 2..4:
        let bytes = id3(version, frame(version,4,jpeg) &
                        frame(version,3,png & repeat('t',128)))
        writeFile(source,bytes)
        check imageFormat(song.albumCover()) == "png"
        writeFile(source,bytes[0..^2])
        check song.albumCover().len == 0
      writeFile(source,"ID3\x04\0\0\x7f\x7f\x7f\x7f")
      check song.albumCover().len == 0
      writeFile(source,id3(3,"APIC" & be(0xffffffff'i64.int) & "\0\0"))
      check song.albumCover().len == 0

  test "SSPM cover wins, then sidecar, then tagged embedded audio and warm cache":
    scratch:
      let source = folder / "song.sspm"
      let sound = id3(4, frame(4,3,jpeg))
      writeFile(source,sspm(png,sound))
      writeFile(folder / "song.png",png & "sibling")
      check loadSong(source).albumCover().len == png.len
      writeFile(source,sspm("",sound))
      check loadSong(source).albumCover().len == png.len+7
      writeFile(folder / "song.png","invalid")
      let cache = folder / "cache.json"
      let first = scanLibrary([folder],cache)
      check imageFormat(first.songs[0].albumCover()) == "jpg"
      let warm = scanLibrary([folder],cache)
      check warm.cacheHits == 1
      check imageFormat(warm.songs[0].albumCover()) == "jpg"

  test "Vorbis comments across pages handle both artwork encodings":
    scratch:
      let source = folder / "clip.ogg"
      let song = Song(audioPath: source)
      let pic = be(3) & be(9) & "image/png" & be(0) & be(3) & be(4) &
        be(24) & be(0) & be(png.len) & png
      let valid = vorbisTag("metadata_block_picture=" & base64.encode(pic))
      writeFile(source, valid)
      check imageFormat(song.albumCover()) == "png"
      writeFile(source, vorbisTag("COVERART=" & base64.encode(jpeg)))
      check imageFormat(song.albumCover()) == "jpg"
      writeFile(source, vorbisTag("COVERART=     =%%%%"))
      check song.albumCover().len == 0
      writeFile(source, valid[0..^2])
      check song.albumCover().len == 0

  test "Vulnus references remain local and survive import":
    scratch:
      let pack = folder / "local"
      createDir(pack / "images")
      let meta = pack / "meta.json"
      let doc = """{"_music":"clip.ogg","_title":"Example","_cover":"images/c.png","_difficulties":["notes.json"]}"""
      writeFile(pack / "clip.ogg","OggS\0")
      writeFile(pack / "notes.json","""{"_notes":[{"_x":0,"_y":1,"_time":2}]}""")
      writeFile(pack / "images" / "c.png",png)
      writeFile(folder / "outside.png",png)
      writeFile(meta,doc)
      check loadSong(pack).albumCover().len == png.len
      let installed = importContent(pack, folder / "user")
      check installed[0].albumCover().len == png.len
      for bad in ["../outside.png","https://invalid.invalid/image.png","file:///outside.png"]:
        writeFile(meta,doc.replace("images/c.png",bad))
        check loadSong(pack).albumCover().len == 0
      check not Song().mayHaveAlbum
      check Song().albumCover().len == 0
