import std/[os, strutils, tempfiles, monotimes, times]
import ../src/charts

proc le(value, width: int): string =
  for i in 0..<width: result.add char((value shr (8*i)) and 255)

proc main() =
  const count = 10_000
  let root = createTempDir("generated-", "", getAppDir())
  defer: removeDir(root)
  let maps = root/"maps"
  let cache = root/"index.json"
  let wav = "RIFF" & le(836,4) & "WAVEfmt " & le(16,4) & le(1,2) & le(1,2) & le(8000,4) &
    le(8000,4) & le(1,2) & le(8,2) & "data" & le(800,4) & repeat('\x80', 800)
  var payload = le(99,4) & le(100,4) & "\x03\x00\x01" & le(wav.len,8) & wav
  for i in 0..<100: payload.add le(i,4) & "\x00" & char(i mod 3) & char((i div 3) mod 3)
  for i in 0..<count:
    let folder = maps / $(i div 100)
    if i mod 100 == 0: createDir(folder)
    writeFile(folder / ($i & ".sspm"), "SS+m" & le(1,4) & $i & "\nSynthetic " & $i & "\nQA\n" & payload)
  for stage in ["empty metadata cache", "warm metadata cache"]:
    let start = getMonoTime()
    let lib = scanLibrary([maps], cache)
    let elapsed = (getMonoTime()-start).inMilliseconds
    echo stage, ": ", lib.songs.len, " songs, ", lib.cacheHits, " cache hits, ", lib.rejected,
      " rejected, ", elapsed, " ms wall, ", getFileSize(cache), " bytes on disk for cache"
    doAssert lib.songs.len == count and lib.rejected == 0
    if stage.startsWith("warm"): doAssert lib.cacheHits == count
    doAssert loadChart(lib.songs[^1]).notes.len == 100
main()
