## SYL/2. Binary trajectory after a single line of JSON. No client judgments.
import std/[sysrand,strutils,math]
import ./ranked

const
  lobbyVersion* = "sylphia-16-v2"
  lobbyPath* = "/v2"
  mapPrefix* = "SYLMAP2\n"
  lobbyBodyLimit* = 4096 + MaxRankSamples*12
  localLobby* = "http://127.0.0.1:38472"
  officialLobby* = "https://sylphia.blockworlds.io"

proc newKey*(): string =
  var data: array[32,byte]
  if not urandom(data): raise newException(IOError,"Cannot generate online key")
  for b in data: result.add toHex(b,2).toLowerAscii

func fixedAim*(v:float):float = round(v * 1_000_000) / 1_000_000

proc append32(data:var string,v:int64) =
  for shift in [0,8,16,24]: data.add char((v shr shift) and 255)

proc appendSample*(data:var string,t:int64,x,y:float) =
  # Bias allows a negative lead-in. Approved maps are limited to 30 minutes.
  data.append32(t+5_000_000)
  data.append32(int64(round(x*1_000_000)))
  data.append32(int64(round(y*1_000_000)))

func read32(data:string,offset:int):int64 =
  var v:uint32
  for i in 0..3: v = v or (uint32(ord(data[offset+i])) shl (i*8))
  cast[int32](v).int64

proc unpackSamples*(data:string):seq[RankSample] =
  if data.len mod 12 != 0 or data.len div 12 notin 1..MaxRankSamples:
    raise newException(ValueError,"Invalid sample count")
  result = newSeq[RankSample](data.len div 12)
  for i in 0..<result.len:
    let at = i*12
    result[i] = RankSample(t:data.read32(at)-5_000_000,
      x:data.read32(at+4).float/1e6,y:data.read32(at+8).float/1e6)
