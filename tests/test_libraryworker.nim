import std/[monotimes, os, strutils, tempfiles, unittest]
import ../src/[charts, libraryworker]

const songs = currentSourcePath().parentDir().parentDir() / "songs"

proc receive(): Library =
  let deadline = getMonoTime().ticks + 20_000_000_000
  while getMonoTime().ticks < deadline:
    if takeScan(result): return
    sleep(2)
  raise newException(IOError, "Library worker timeout")

suite "Library worker":
  test "legacy root lists, comments, normalization, deduplication and bounds":
    let profile = createTempDir("profile-", "", getAppDir())
    defer: removeDir(profile)
    writeFile(profile / "map_folders.txt",
      "\xEF\xBB\xBF # ignored\r\nmaps\ncustom/../custom\r\n" & songs &
      "\ninvalid\0name\n" & repeat("a", 4097))
    writeFile(profile / "vmap_folders.txt", "user://custom\nuser://extras\n" & songs)
    check libraryRoots(profile) == @[profile / "maps", profile / "vmaps",
      profile / "packs", profile / "custom", songs, profile / "extras"]
    writeFile(profile / "vmap_folders.txt", "first\n" & repeat('#', 4 * 1024 * 1024))
    check libraryRoots(profile).len == 5

  test "real library scan, warm cache, and replacement":
    let profile = createTempDir("library-", "", getAppDir())
    defer:
      stopScan()
      removeDir(profile)
    var untouched: Library
    check not takeScan(untouched)
    let cache = profile / "cache.json"
    startScan(@[songs], cache)
    let cold = receive()
    require cold.songs.len == 3
    check cold.rejected == 0
    check fileExists(cache)
    check not takeScan(untouched)
    startScan(@[songs], cache)
    let warm = receive()
    check warm.cacheHits == 3
    check warm.songs == cold.songs
    for i in 0..<100: startScan(@[songs], "")
    startScan(@[profile], "")
    let latest = receive()
    check latest.songs.len == 0
    check not takeScan(untouched)

  test "stop, restart and shutdown during work":
    defer: stopScan()
    var snapshot: Library
    for i in 0..<20:
      startScan(@[songs], "")
      stopScan()
      stopScan()
      check not takeScan(snapshot)
    startScan(@[], "")
    check receive().songs.len == 0
