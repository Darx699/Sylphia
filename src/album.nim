## Read artwork on demand from the chosen local chart and music only.
## Neither URL picture frames nor external metadata paths are fetched.
import std/[base64, os, strutils]
import ./charts

const
  MaxImage = 16*1024*1024
  MaxTags = 24*1024*1024
  MaxMusic = 512*1024*1024
  ArtworkExt = [".jpg", ".jpeg", ".png", ".webp"]

func mayHaveAlbum*(song: Song): bool =
  ## Cheap hint for a visible item, with no filesystem work.
  song.hasCover or song.path.len > 0 or song.audioPath.len > 0

template checked(ok: bool) =
  if not (ok): raise newException(ValueError, "Malformed album metadata")

proc local(path: string): bool =
  if path.len notin 1..4096 or not path.isAbsolute() or path.startsWith("\\\\") or
      path.startsWith("//") or '\0' in path: return false
  let name = path.extractFilename()
  let stem = name.split('.', 1)[0].strip().toUpperAscii()
  if stem in ["CON","PRN","AUX","NUL","CONIN$","CONOUT$"] or
      (stem.len == 4 and stem[0..2] in ["LPT","COM"] and stem[3].isDigit): return false
  if name.find({'\0'..'\x1f', ':', '*','?','"', '<','>','|'}) >= 0: return false
  if not fileExists(path): return false
  var parent = path
  while parent != "":
    if symlinkExists(parent): return false
    let up = parent.parentDir()
    if up == parent: break
    parent = up
  true

proc sidecarCover*(song: Song, budget: var int): seq[byte] =
  ## Only fixed companion names, or a package-scoped Vulnus reference.
  var candidates: seq[string]
  var folders: seq[string]
  for path in [song.audioPath,song.path]:
    if path == "" or not path.isAbsolute() or '\0' in path: continue
    let parts = path.splitFile()
    if parts.dir notin folders: folders.add parts.dir
    for ext in ArtworkExt: candidates.add(parts.dir / (parts.name & ext))
  if song.artworkPath != "" and song.path.splitFile().ext.toLowerAscii() == ".json" and
      song.artworkPath.splitFile().ext.toLowerAscii() in ArtworkExt and
      song.artworkPath.isRelativeTo(song.path.parentDir()) and ".." notin song.artworkPath:
    candidates.add song.artworkPath
  for folder in folders:
    for stem in ["cover","folder","front","album","artwork","albumart"]:
      for ext in ArtworkExt: candidates.add(folder / (stem & ext))
  for path in candidates:
    if budget < 12: return
    try:
      if not local(path): continue
      let f = open(path, fmRead)
      defer: f.close()
      let size = f.getFileSize()
      if size notin 12..MaxImage or size > budget: continue
      budget -= int(size)
      var data = newSeq[byte](size)
      if f.readBuffer(addr data[0], data.len) == data.len and imageFormat(data) != "":
        return move(data)
    except CatchableError: discard

type Reader = object
  f: File
  left: int

proc read(r: var Reader, count: int): string =
  checked count in 0..r.left
  result = newString(count)
  if count > 0: checked r.f.readBuffer(addr result[0], count) == count
  r.left -= count

func number(s: string, start, size: int, little = false, syncSafe = false): int =
  checked start >= 0 and size in 1..4 and size <= s.len-start
  for i in 0..<size:
    let b = ord(s[start + (if little: size-1-i else: i)])
    if syncSafe: checked b < 128
    result = (result shl (if syncSafe: 7 else: 8)) or b

proc picture(s: string, start, size: int): seq[byte] =
  if start < 0 or size notin 12..MaxImage or size > s.len-start: return
  if imageFormat(s.toOpenArrayByte(start, start+size-1)) == "": return
  result = newSeq[byte](size)
  copyMem(addr result[0], unsafeAddr s[start], size)

proc unsync(s: var string) =
  # ID3 unsynchronisation inserts a padding byte after some 0xff bytes.
  var i, dest: int
  while i < s.len:
    s[dest] = s[i]
    if s[i] == '\xff' and i+1 < s.len and s[i+1] == '\0': inc i
    inc i
    inc dest
  s.setLen(dest)

proc apic(frame: string, version: int, front: var bool): seq[byte] =
  if frame.len < 6: return
  let encoding = ord(frame[0])
  if encoding > 3: return
  let endMime = if version == 2: 3 else: frame.find('\0', 1)
  if endMime < 1 or endMime > 256 or endMime+2 >= frame.len or frame[1..3] == "-->": return
  let kind = ord(frame[endMime+1])
  var pos = endMime+2
  if encoding in [1,2]:
    while pos+1 < frame.len:
      if frame[pos] == '\0' and frame[pos+1] == '\0': break
      pos += 2
    pos += 2
  else:
    let stop = frame.find('\0',pos)
    if stop < 0: return
    pos = stop+1
  front = kind == 3
  result = picture(frame,pos,frame.len-pos)

proc id3(reader: var Reader): seq[byte] =
  let head = reader.read(10)
  let version = ord(head[3])
  let flags = ord(head[5])
  checked version in 2..4
  let size = number(head,6,4,syncSafe = true)
  var tags = reader.read(size)
  let escaped = (flags and 0x80) != 0
  if escaped and version < 4: unsync(tags)
  var pos: int
  if (flags and 0x40) != 0:
    checked version != 2
    let extended = number(tags,0,4,syncSafe = version == 4)
    checked extended >= 6
    pos = extended + (if version == 3: 4 else: 0)
  let short = version == 2
  let headerSize = if short: 6 else: 10
  for i in 0..<4096:
    if pos+headerSize > tags.len or tags[pos] == '\0': break
    let kind = tags[pos..pos+(if short: 2 else: 3)]
    let length = if short: number(tags,pos+3,3)
                 else: number(tags,pos+4,4,syncSafe = version == 4)
    let options = if short: 0 else: ord(tags[pos+9])
    var start = pos+headerSize
    checked length <= tags.len-start
    pos = start+length
    if kind notin ["APIC","PIC"] or length < 6: continue
    if version == 3:
      if (options and 0xc0) != 0: continue # compressed or encrypted
      if (options and 0x20) != 0: inc start
    elif version == 4:
      if (options and 0x0c) != 0: continue
      if (options and 0x40) != 0: inc start
      if (options and 1) != 0: start += 4
    var frame = tags[start..<pos]
    if version == 4 and (escaped or (options and 2) != 0): unsync(frame)
    var front = false
    var art = apic(frame,version,front)
    if art.len != 0:
      if front: return move(art)
      if result.len == 0: result = move(art)

proc flacPicture(data: string, front: var bool): seq[byte] =
  front = number(data,0,4) == 3
  let mime = number(data,4,4)
  checked mime <= 256 and data.len >= 8+mime
  if data[8..<8+mime] == "-->": return
  let description = number(data,8+mime,4)
  let pos = 12+mime+description
  let length = number(data,pos+16,4)
  checked length == data.len-pos-20
  result = picture(data,pos+20,length)

proc comments(s: string): seq[byte] =
  checked s.startsWith("\x03vorbis")
  var pos = 11 + number(s,7,4,little = true) # skip vendor string
  let count = number(s,pos,4,little = true)
  checked count <= 8192
  pos += 4
  for i in 0..<count:
    let length = number(s,pos,4,little = true)
    let start = pos+4
    checked length <= s.len-start
    pos = start+length
    if length <= 9: continue
    let equals = s.find('=', start, min(start+32,pos)-1)
    if equals <= start: continue
    let key = s[start..<equals].toUpperAscii()
    if key notin ["METADATA_BLOCK_PICTURE","COVERART"]: continue
    try:
      let payload = s[equals+1..<pos]
      checked payload.len mod 4 != 1 and
        payload.allCharsInSet({'a'..'z','A'..'Z','0'..'9','+','/','='})
      let data = base64.decode(payload)
      var front = false
      var art = if key == "COVERART": picture(data,0,data.len)
                else: flacPicture(data,front)
      if art.len != 0:
        if front: return move(art)
        if result.len == 0: result = move(art)
    except CatchableError: discard

proc vorbis(reader: var Reader): seq[byte] =
  var packet: string
  var identified = false
  var serial = -1
  for page in 0..<512:
    let header = reader.read(27)
    checked header.startsWith("OggS\0")
    let stream = number(header,14,4,little = true)
    if serial == -1: serial = stream
    checked stream == serial and ((ord(header[5]) and 1) != 0) == (packet.len != 0)
    let segments = reader.read(ord(header[26]))
    var bytes: int
    for part in segments: bytes += ord(part)
    let content = reader.read(bytes)
    var pos: int
    for part in segments:
      let n = ord(part)
      packet.add content[pos..<pos+n]
      pos += n
      if n < 255:
        if identified: return comments(packet)
        checked packet.startsWith("\x01vorbis")
        identified = true
        packet.setLen(0)
      elif not identified and packet.len > 65536: return

proc tagged(song: Song): seq[byte] =
  let embedded = song.audioPath == ""
  let path = if embedded: song.path else: song.audioPath
  let ext = path.splitFile().ext.toLowerAscii()
  if (embedded and ext notin [".sspm", ".phxm"]) or (not embedded and ext notin [".mp3",".ogg"]): return
  if not local(path): return
  let f = open(path,fmRead)
  defer: f.close()
  let size = f.getFileSize()
  if size notin 10..MaxMusic: return
  let span = song.musicSpan()
  let offset = if embedded: span.offset else: 0
  let length = if embedded: span.size else: size.int
  if offset < 0 or length < 10 or length > size-offset: return
  var r = Reader(f: f, left: min(length,MaxTags))
  f.setFilePos(offset)
  let magic = r.read(4)
  f.setFilePos(offset)
  r.left += 4
  if magic.startsWith("ID3"): result = id3(r)
  elif magic == "OggS": result = vorbis(r)

proc albumCover*(song: Song): seq[byte] =
  ## Decode candidates in priority order, retaining no global image buffers.
  try:
    var budget = 2*MaxImage
    if song.hasCover and local(song.path):
      result = song.readCover()
    if result.len == 0: result = song.sidecarCover(budget)
    if result.len == 0: result = tagged(song)
  except CatchableError: discard
