## SHA-256 for portable chart fingerprints and Ss*R v5 file checksums.
## Data is a byte string. Full blocks are read directly from the source.

const roundKeys = [
  0x428a2f98'u32, 0x71374491'u32, 0xb5c0fbcf'u32, 0xe9b5dba5'u32,
  0x3956c25b'u32, 0x59f111f1'u32, 0x923f82a4'u32, 0xab1c5ed5'u32,
  0xd807aa98'u32, 0x12835b01'u32, 0x243185be'u32, 0x550c7dc3'u32,
  0x72be5d74'u32, 0x80deb1fe'u32, 0x9bdc06a7'u32, 0xc19bf174'u32,
  0xe49b69c1'u32, 0xefbe4786'u32, 0x0fc19dc6'u32, 0x240ca1cc'u32,
  0x2de92c6f'u32, 0x4a7484aa'u32, 0x5cb0a9dc'u32, 0x76f988da'u32,
  0x983e5152'u32, 0xa831c66d'u32, 0xb00327c8'u32, 0xbf597fc7'u32,
  0xc6e00bf3'u32, 0xd5a79147'u32, 0x06ca6351'u32, 0x14292967'u32,
  0x27b70a85'u32, 0x2e1b2138'u32, 0x4d2c6dfc'u32, 0x53380d13'u32,
  0x650a7354'u32, 0x766a0abb'u32, 0x81c2c92e'u32, 0x92722c85'u32,
  0xa2bfe8a1'u32, 0xa81a664b'u32, 0xc24b8b70'u32, 0xc76c51a3'u32,
  0xd192e819'u32, 0xd6990624'u32, 0xf40e3585'u32, 0x106aa070'u32,
  0x19a4c116'u32, 0x1e376c08'u32, 0x2748774c'u32, 0x34b0bcb5'u32,
  0x391c0cb3'u32, 0x4ed8aa4a'u32, 0x5b9cca4f'u32, 0x682e6ff3'u32,
  0x748f82ee'u32, 0x78a5636f'u32, 0x84c87814'u32, 0x8cc70208'u32,
  0x90befffa'u32, 0xa4506ceb'u32, 0xbef9a3f7'u32, 0xc67178f2'u32]

func rotr(x: uint32, n: int): uint32 {.inline.} =
  (x shr n) or (x shl (32 - n))

func compress(h: var array[8, uint32], chunk: openArray[char]) =
  var w {.noinit.}: array[64, uint32]
  for i in 0 ..< 16:
    let j = i * 4
    w[i] = (uint32(chunk[j]) shl 24) or (uint32(chunk[j+1]) shl 16) or
           (uint32(chunk[j+2]) shl 8) or uint32(chunk[j+3])
  for i in 16 ..< 64:
    let
      x = w[i-15]
      y = w[i-2]
      s0 = x.rotr(7) xor x.rotr(18) xor (x shr 3)
      s1 = y.rotr(17) xor y.rotr(19) xor (y shr 10)
    w[i] = w[i-16] + s0 + w[i-7] + s1
  var state = h
  for i in 0 ..< 64:
    let
      (a,b,c,d,e,f,g,last) = (state[0],state[1],state[2],state[3],
                              state[4],state[5],state[6],state[7])
      ch = (e and f) xor ((not e) and g)
      maj = (a and b) xor (a and c) xor (b and c)
      t1 = last + (e.rotr(6) xor e.rotr(11) xor e.rotr(25)) +
           ch + roundKeys[i] + w[i]
      t2 = (a.rotr(2) xor a.rotr(13) xor a.rotr(22)) + maj
    state = [t1+t2, a,b,c, d+t1, e,f,g]
  for i in 0 ..< 8: h[i] += state[i]

func sha256*(data: openArray[char]): string =
  var h = [0x6a09e667'u32, 0xbb67ae85'u32, 0x3c6ef372'u32, 0xa54ff53a'u32,
           0x510e527f'u32, 0x9b05688c'u32, 0x1f83d9ab'u32, 0x5be0cd19'u32]
  let tail = data.len - (data.len mod 64)
  var p = 0
  while p < tail:
    h.compress(data.toOpenArray(p, p+63))
    p += 64
  var padding: array[128, char]
  let
    remaining = data.len - tail
    padded = if remaining < 56: 64 else: 128
    bits = uint64(data.len) shl 3
  for i in 0 ..< remaining: padding[i] = data[tail+i]
  padding[remaining] = '\x80'
  for i in 0 ..< 8:
    padding[padded-1-i] = char((bits shr (8*i)) and 255)
  h.compress(padding.toOpenArray(0,63))
  if padded == 128: h.compress(padding.toOpenArray(64,127))
  result = newString(32)
  for i in 0 ..< 32:
    result[i] = char((h[i div 4] shr (24-8*(i mod 4))) and 255)

func sha256Hex*(data: openArray[char]): string =
  const hex = "0123456789abcdef"
  result = newStringOfCap(64)
  for c in sha256(data):
    result.add hex[ord(c) shr 4]
    result.add hex[ord(c) and 15]
