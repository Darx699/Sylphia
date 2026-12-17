## Read one cached SSPM per line on stdin. The output contains no media.
import std/[os, strutils, json]
import ../src/[charts,digest]

static: doAssert sizeof(Note) == 24 and cpuEndian == littleEndian
for item in stdin.lines:
  if item.len notin 1..6 or not item.allCharsInSet(Digits): quit(1)
  let path = ".cache/legacy"/item
  try:
    let data = readFile(path & ".sspm")
    let chart = parseSspm(data,false)
    if chart.audioExt == "": raise newException(ValueError,"missing audio")
    if chart.notes.len notin 1..100000 or chart.notes[^1].timeUs > 1_800_000_000:
      raise newException(ValueError,"ranked length limit")
    let fingerprint = sha256Hex(sha256Hex(data))
    var bytes = newString(chart.notes.len*sizeof(Note))
    copyMem(addr bytes[0],unsafeAddr chart.notes[0],bytes.len)
    let header = %*{"fp":fingerprint,"title":chart.song.title,"notes":chart.notes.len,
      "digest":sha256Hex(bytes),"duration":chart.notes[^1].timeUs,"warnings":chart.song.warnings}
    writeFile(path & ".tmp",$header & "\n" & bytes)
    moveFile(path & ".tmp",path & ".bin")
    echo "valid"
  except CatchableError as err:
    writeFile(path & ".reject",err.msg)
    echo "invalid"
  flushFile(stdout)
