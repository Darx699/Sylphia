import std/[os,tempfiles,unittest,strutils]
import ../src/[mapshare,charts]

suite "Duel map packages":
  test "map and audio keep their fingerprint and never transmit paths":
    let dir = createTempDir("duel-package-","",getAppDir())
    defer: removeDir(dir)
    let local = dir/"private-label.txt"
    writeFile(local,"test,1|1|40,1|2|75")
    writeFile(dir/"private-label.ogg","OggSdemo")
    let song = loadSong(local)
    let data = shareMap(song)
    check "private-label" notin data
    let guest = dir/"guest"
    let received = installMap(data,song.fingerprint,guest)
    check received.fingerprint == song.fingerprint
    check loadChart(received).notes.len == 2
    check discover([guest/"maps"]).len == 1
    check installMap(data,song.fingerprint,guest).fingerprint == song.fingerprint
    expect ValueError: discard installMap(data & "x",song.fingerprint,guest)
    expect ValueError: discard installMap(data,repeat("0",64),guest)
    expect ValueError: discard installMap(data.replace(".txt","../evil"),song.fingerprint,guest)
    writeFile(dir/"private-label.ogg","OggSchanged")
    expect ValueError: discard shareMap(song)
  test "embedded audio and chart are validated as one SSPM":
    let dir = createTempDir("duel-sspm-","",getAppDir())
    defer: removeDir(dir)
    let local = dir/"original.sspm"
    proc le(n,size:int):string =
      for i in 0..<size: result.add char((n shr (8*i)) and 255)
    writeFile(local,"SS+m" & le(1,4) & "id\nTitle\nAuthor\n" & le(100,4) &
      le(1,4) & "\x03\x00\x01" & le(5,8) & "OggSx" & le(99,4) & "\x00\x02\x01")
    let song = loadSong(local)
    let installed = installMap(shareMap(song),song.fingerprint,dir/"guest")
    check installed.fingerprint == song.fingerprint
    check loadChart(installed).audio.len == 5
