## Rhythia PHXM archives. Only the stored ZIP layout and the twelve-group
## note-only objects stream are supported. Never extract or follow member paths.
const crcTable = block:
  var values: array[256, uint32]
  for i in 0..255:
    var code = uint32(i)
    for bit in 0..<8:
      code = (code shr 1) xor (if (code and 1) == 1: 0xedb88320'u32 else: 0'u32)
    values[i] = code
  values

func phxmCrc(data: openArray[char]): uint32 =
  var crc = 0xffffffff'u32
  for c in data:
    crc = (crc shr 8) xor crcTable[(crc xor uint32(ord(c))) and 255]
  not crc

proc parsePhxm*(data: string, withAudio = true): Chart =
  require data.len in 22..MaxMedia, "Invalid PHXM size"
  proc value(pos: int, n = 4): int =
    require pos >= 0 and pos <= data.len-n, "Truncated PHXM"
    for i in 0..<n: result = result or (ord(data[pos+i]) shl (8*i))
  let eocd = data.len - 22
  require value(eocd) == 0x06054b50 and value(eocd+4) == 0 and value(eocd+20,2) == 0,
    "Expected a single PHXM ZIP archive without a comment"
  let count = value(eocd+10,2)
  let directory = value(eocd+16)
  require count in 2..4 and value(eocd+8,2) == count and
    directory + value(eocd+12) == eocd, "Invalid PHXM directory"
  var central = directory
  var local = 0
  var meta, objects, audio, cover: SspmSection
  var audioType: string
  for item in 0..<count:
    require central+46 <= eocd and value(central) == 0x02014b50 and
      value(central+42) == local and local+30 <= directory and value(local) == 0x04034b50,
      "Invalid PHXM ZIP header"
    let flags = value(central+8,2)
    require flags in [0, 0x800] and value(local+6,2) == flags and
      value(central+10,2) == 0 and value(local+8,2) == 0 and value(central+34,2) == 0,
      "PHXM requires unencrypted stored ZIP entries"
    let n = value(central+28,2)
    let size = value(central+24)
    let start = local+30+n+value(local+28,2)
    let stop = central+46+n+value(central+30,2)+value(central+32,2)
    require n in 1..32 and stop <= eocd and value(local+26,2) == n and
      size > 0 and start+size <= directory and size == value(central+20) and
      size == value(local+18) and size == value(local+22), "Invalid PHXM member bounds"
    let name = data[central+46..<central+46+n]
    require name == data[local+30..<local+30+n], "PHXM member names disagree"
    let section: SspmSection = (start, size)
    case name
    of "metadata.json":
      require meta.size == 0 and size <= MiB, "Invalid PHXM metadata"
      meta = section
    of "objects.phxmo":
      require objects.size == 0 and size in 52..52+13*MaxNotes, "Invalid PHXM objects"
      objects = section
    of "audio.mp3", "audio.ogg", "audio.wav":
      require audio.size == 0, "Duplicate PHXM audio"
      audio = section
      audioType = name[5..^1]
    of "cover.png", "cover.jpg", "cover.webp":
      require cover.size == 0 and size <= MaxImageBytes, "Invalid PHXM cover"
      cover = section
    else: raise newException(ValueError, "Unsupported PHXM member")
    require value(central+16) == value(local+14) and
      phxmCrc(data.toOpenArray(start, start+size-1)) == uint32(value(central+16)),
      "PHXM CRC mismatch"
    central = stop
    local = start+size
  require central == eocd and local == directory and meta.size > 0 and objects.size > 0,
    "Incomplete PHXM directory"
  let doc = document(data[meta.start..<meta.start+meta.size])
  result.song.id = metadata(doc{"ID"}.getStr())
  let artist = metadata(doc{"Artist"}.getStr())
  result.song.title = metadata(doc{"Title"}.getStr())
  if artist.len > 0 and not result.song.title.startsWith(artist & " - "):
    result.song.title = artist & " - " & result.song.title
  let mappers = doc{"Mappers"}
  require mappers != nil and mappers.kind == JArray and mappers.len <= 1024, "Invalid PHXM mappers"
  for item in mappers:
    let mapper = metadata(item.getStr())
    if mapper.len > 0:
      if result.song.creator.len > 0: result.song.creator.add ", "
      result.song.creator.add mapper
      require result.song.creator.len <= 65535, "PHXM mapper list too long"
  let diff = doc{"Difficulty"}.getInt()
  let length = doc{"Length"}.getBiggestInt()
  require diff in 0..255 and length in 0'i64..4294967295'i64, "Invalid PHXM difficulty or length"
  result.song.difficulty = diff-1
  result.song.durationUs = length*1000
  let notes = value(objects.start+4)
  var pos = objects.start+8
  let last = objects.start+objects.size-44
  require value(objects.start) == 12 and notes in 1..MaxNotes and
    last-pos >= notes*7, "Unsupported PHXM object layout"
  for i in 0..<notes:
    require pos+7 <= last, "Truncated PHXM note"
    var note = Note(timeUs: int64(value(pos))*1000)
    case ord(data[pos+4])
    of 0:
      note.x = ord(data[pos+5]).float
      note.y = 2.0 - ord(data[pos+6]).float
      pos += 7
    of 1:
      require pos+13 <= last, "Truncated PHXM position"
      note.x = 1.0 + cast[float32](uint32(value(pos+5))).float
      note.y = 1.0 - cast[float32](uint32(value(pos+9))).float
      pos += 13
    else: raise newException(ValueError, "Unknown PHXM position type")
    require coordinate(note.x) and coordinate(note.y), "Invalid PHXM coordinates"
    result.notes.add note
  require pos == last and data[last..<last+44] == repeat('\0', 44),
    "Unsupported non-note PHXM object groups"
  result.finalize()
  if cover.size > 0:
    let finish = cover.start+cover.size-1
    if imageFormat(data.toOpenArrayByte(cover.start, finish)) != "":
      result.song.coverOffset = cover.start
      result.song.coverSize = cover.size
      result.song.coverHash = sha256Hex(data.toOpenArray(cover.start, finish))
    else: inc result.song.warnings
  if audio.size > 0:
    result.audioExt = soundFormat(data, audio.start, audio.size)
    require audioType == result.audioExt, "PHXM audio format mismatch"
    result.song.musicOffset = audio.start
    result.song.musicSize = audio.size
    if withAudio:
      result.audio = newSeq[byte](audio.size)
      copyMem(addr result.audio[0], unsafeAddr data[audio.start], audio.size)
