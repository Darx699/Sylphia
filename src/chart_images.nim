## Header checks only. Engine decoding must still succeed before display.
const MaxImageBytes = 16 * MiB

func dimensions(width, height: int): bool =
  width in 1..8192 and height in 1..8192 and width*height <= 16*MiB

func signature(data: openArray[byte], start: int, value: string): bool =
  if start < 0 or value.len > data.len-start: return false
  for i, c in value:
    if data[start+i] != byte(c): return false
  true

func little(data: openArray[byte], start, size: int): int =
  for i in 0..<size: result = result or (int(data[start+i]) shl (8*i))

func big(data: openArray[byte], start, size: int): int =
  for i in 0..<size: result = (result shl 8) or int(data[start+i])

func validBmp*(data: openArray[byte]): bool =
  ## Legacy image worlds support uncompressed Windows 24- and 32-bit BMP.
  if data.len notin 54..MaxImageBytes or not data.signature(0, "BM"): return false
  let offset = data.little(10,4)
  let header = data.little(14,4)
  if header notin [40,52,56,108,124] or offset < header+14 or offset > data.len or
      data.little(2,4) != data.len or data.little(26,2) != 1 or data.little(30,4) != 0:
    return false
  let bits = data.little(28,2)
  let width = data.little(18,4)
  let height = abs(int(cast[int32](uint32(data.little(22,4)))))
  if bits notin [24,32] or not dimensions(width, height): return false
  let row = ((width * (bits div 8) + 3) div 4) * 4
  row * height <= data.len - offset

func jpegHeader(data: openArray[byte]): bool =
  var pos = 2
  while pos+1 < data.len:
    if data[pos] != 0xff: return false
    while pos < data.len and data[pos] == 0xff: inc pos
    if pos+3 > data.len: return false
    let tag = int(data[pos])
    inc pos
    if tag in [0x00,0xd8,0xd9,0xda]: return false
    if tag == 1 or tag in 0xd0..0xd7: continue
    let size = data.big(pos,2)
    if size < 2 or size > data.len-pos: return false
    if tag in 0xc0..0xc2:
      if size < 11 or data[pos+2] != 8: return false
      let components = int(data[pos+7])
      return components in [1,3,4] and size == 8+3*components and
        dimensions(data.big(pos+5,2), data.big(pos+3,2))
    if tag in 0xc3..0xcf and tag notin [0xc4,0xc8,0xcc]: return false
    pos += size

func webpHeader(data: openArray[byte]): bool =
  if data.little(4,4) != data.len - 8 or not data.signature(8,"WEBP"): return false
  var pos = 12
  var canvasW, canvasH, width, height: int
  while pos+8 <= data.len:
    let size = data.little(pos+4,4)
    let start = pos+8
    if size > data.len-start: return false
    if data.signature(pos,"VP8X"):
      if pos != 12 or size != 10 or (data[start] and 2) != 0: return false
      canvasW = data.little(start+4,3)+1
      canvasH = data.little(start+7,3)+1
      if not dimensions(canvasW, canvasH): return false
    elif data.signature(pos,"VP8L"):
      if width != 0 or size < 5 or data[start] != 0x2f: return false
      let bits = data.little(start+1,4)
      if bits shr 29 != 0: return false
      width = (bits and 0x3fff)+1
      height = ((bits shr 14) and 0x3fff)+1
    elif data.signature(pos,"VP8 "):
      if width != 0 or size < 10 or (data[start] and 1) != 0 or
          not data.signature(start+3,"\x9d\x01\x2a"): return false
      width = data.little(start+6,2) and 0x3fff
      height = data.little(start+8,2) and 0x3fff
      if not dimensions(width, height): return false
    elif data.signature(pos,"ANIM") or data.signature(pos,"ANMF"): return false
    pos = start + size + size mod 2
  pos == data.len and dimensions(width,height) and
    (canvasW == 0 or (canvasW == width and canvasH == height))

func imageFormat*(data: openArray[byte]): string =
  ## Return the matching Redot decoder suffix or the empty string.
  if data.len notin 12..MaxImageBytes: return ""
  if data.signature(0,"\x89PNG\r\n\x1a\n"):
    if data.len >= 33 and data.big(8,4) == 13 and data.signature(12,"IHDR") and
        data[26] == 0 and data[27] == 0 and data[28] <= 1 and
        dimensions(data.big(16,4), data.big(20,4)): return "png"
  elif data.signature(0,"\xff\xd8"):
    if jpegHeader(data): return "jpg"
  elif data.signature(0,"RIFF"):
    if webpHeader(data): return "webp"

func hasCover*(song: Song): bool =
  song.coverSize in 1..MaxImageBytes and song.coverOffset in 8..MaxMedia and
    song.coverHash.len == 64

proc readCover*(song: Song): seq[byte] =
  ## Seek to the validated span only. Recheck offset, length, exact digest
  ## and header against these bytes before offering them to Redot.
  if not song.hasCover or splitFile(song.path).ext.toLowerAscii() notin [".sspm", ".phxm"]: return
  try:
    let f = open(song.path, fmRead)
    defer: f.close()
    let size = f.getFileSize()
    if size <= 0 or size > MaxMedia or song.coverSize > size-song.coverOffset: return
    f.setFilePos(song.coverOffset)
    var bytes = newSeq[byte](song.coverSize)
    if f.readBuffer(addr bytes[0], bytes.len) == bytes.len and imageFormat(bytes) != "" and
        sha256Hex(bytes.toOpenArrayChar(0,bytes.high)) == song.coverHash:
      result = move(bytes)
  except CatchableError: discard
