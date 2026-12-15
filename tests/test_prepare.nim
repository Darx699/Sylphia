import std/[unittest,os,monotimes]
import ../src/[prepare,charts]
proc awaitReply():Prepared =
  let t=getMonoTime().ticks
  while getMonoTime().ticks-t<10_000_000_000:
    if receiveSong(result):return
    sleep(1)
  raise newException(IOError,"No loader reply")
suite "Song preparation":
  test "latest request wins and shutdown joins loads":
    let library=discover([currentSourcePath().parentDir().parentDir()/"songs"])
    for i in 0..12:prepareSong(library[i mod 3])
    prepareSong(library[1])
    let prepared=awaitReply()
    check prepared.error==""
    check prepared.chart.notes.len==1862
    check prepared.audio.len>0
    prepareSong(library[0])
    stopLoader()
  test "IO errors and repeated shutdown":
    prepareSong(Song(path:"missing.sspm"))
    check awaitReply().error.len>0
    stopLoader()
    stopLoader()
