## Server-owned index of validated SSPM revisions. Only read notes at submission.
import std/[json, os, strutils]
import ./[charts, digest]
static: doAssert cpuEndian == littleEndian and sizeof(Note) == 24

const archive* = "legacy074.dat"

proc readStr(f:File,n:int):string =
  result = newString(n)
  if f.readBuffer(addr result[0],n) != n: raise newException(IOError,"Truncated archive")

iterator legacyEntries*(root:string):Chart =
  if fileExists(root/archive):
    let f = open(root/archive,fmRead)
    try:
      let size = f.getFileSize()
      while f.getFilePos() < size:
        let row = parseJson(f.readLine())
        let fp = row{"fp"}.getStr
        let n = row{"notes"}.getInt
        let at = f.getFilePos()
        let duration = row{"duration"}.getBiggestInt(-1)
        if fp.len != 64 or not fp.allCharsInSet(HexDigits) or n notin 1..100000 or
            duration notin 0'i64..1800000000'i64 or at+n*sizeof(Note) > size:
          raise newException(ValueError,"Invalid legacy archive")
        let bytes = f.readStr(n*sizeof(Note))
        let hash = row{"digest"}.getStr
        if sha256Hex(bytes) != hash: raise newException(ValueError,"Corrupt legacy notes")
        yield Chart(song:Song(fingerprint:fp,title:row{"title"}.getStr,noteCount:n,
          durationUs:duration,path: $at,id:hash))
    finally: f.close()

proc legacyChart*(root:string,song:Song):Chart =
  let f = open(root/archive,fmRead)
  defer: f.close()
  f.setFilePos(parseBiggestInt(song.path))
  let size = song.noteCount*sizeof(Note)
  let bytes = f.readStr(size)
  if bytes.len != size or sha256Hex(bytes) != song.id:
    raise newException(ValueError,"Changed legacy notes")
  result.song = song
  result.notes = newSeq[Note](song.noteCount)
  copyMem(addr result.notes[0],unsafeAddr bytes[0],size)
