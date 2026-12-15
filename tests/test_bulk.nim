import std/[os, strutils, tempfiles, unittest]
import ../src/[album, bulk, charts, importer]

const png = "\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR" &
  "\x00\x00\x00\x03\x00\x00\x00\x04\x08\x02\x00\x00\x00\x00\x00\x00\x00"
const ogg = "OggS\x00"
const sspm = "SS+m\x01\0\0\0chart\nRipple\nA\n" &
    "\x64\0\0\0\x01\0\0\0\x05\0\x01\x05\0\0\0\0\0\0\0" & ogg &
    "\x64\0\0\0\0\x01\x01"

template scratch(body: untyped) =
  block:
    let folder {.inject.} = createTempDir("sylphia-bulk-", "", getAppDir())
    let source {.inject.} = folder / "source"
    let user {.inject.} = folder / "user"
    createDir(source)
    defer:
      stopCopy()
      removeDir(folder)
    body

proc waitForCopy(): CopyStatus =
  for i in 0..3000:
    if pollCopy(result):
      check result.checked <= result.total
      if result.done: return
    sleep(5)
  raise newException(IOError, "Worker failed to return")

suite "Bulk copy":
  test "loose and packaged maps, registries, mixed audio, cover, overlaps and repeat":
    scratch:
      let pack = source / "pack"
      let vulnus = source / "vmap"
      createDir(pack)
      createDir(vulnus)
      writeFile(source/"example.sspm", sspm)
      writeFile(source/"same.sspm", sspm)
      writeFile(source/"loose.txt", "loose,0|0|100")
      writeFile(source/"loose.ogg", ogg)
      writeFile(source/"loose.png", png)
      writeFile(source/"readme.txt", "unrelated")
      writeFile(pack/"file.txt", "raw,0|1|50")
      writeFile(pack/"file.ogg", ogg)
      writeFile(pack/"file.png", png)
      writeFile(pack/"registry.sspmr",
        "0:~:entry:~:Track:~:Me:~:3:~:0:~:file.ogg:~:file.txt\n" &
        "3:~:inline:~:Inline:~:Me:~:2:~:0:~:file.ogg:~:inline,1|1|125\n")
      writeFile(vulnus/"meta.json",
        """{"_music":"clip.ogg","_artist":"Artist","_title":"Song","_difficulties":["hard.json","easy.json"]}""")
      writeFile(vulnus/"hard.json", """{"_name":"Hard","_notes":[{"_x":1,"_y":1,"_time":2}]}""")
      writeFile(vulnus/"easy.json", """{"_name":"Easy","_notes":[{"_x":0,"_y":0,"_time":4}]}""")
      writeFile(vulnus/"clip.ogg", ogg)
      writeFile(vulnus/"cover.png", png)
      startCopy(@[source, pack, source], user)
      let first = waitForCopy()
      check first.done and not first.cancelled
      check first.imported == 6 and first.errors == 0 and first.skipped == 1
      check first.checked == first.total and first.total == 6
      let lib = scanLibrary([user/"maps"])
      check lib.songs.len == 6 and lib.rejected == 0
      for song in lib.songs:
        check song.path.isRelativeTo(user)
        check song.id != "raw"
        check loadChart(song).notes.len == 1
        if song.id != "chart": check song.albumCover.len == png.len
      startCopy(@[source], user)
      let second = waitForCopy()
      check second.imported == 0 and second.skipped == 7 and second.errors == 0
      check readFile(source/"example.sspm") == sspm
      check readFile(pack/"file.txt") == "raw,0|1|50"

  test "malformed sources and conflicting revisions leave installed files unchanged":
    scratch:
      let path = source/"a.txt"
      writeFile(path, "chart,0|0|0")
      writeFile(source/"a.ogg", ogg)
      let installed = importContent(path, user)[0]
      writeFile(path, "chart,1|0|50")
      writeFile(source/"broken.sspm", "bad")
      writeFile(source/"valid.txt", "another,0|1|0")
      writeFile(source/"valid.ogg", ogg)
      startCopy(@[source], user)
      let state = waitForCopy()
      check state.imported == 1 and state.errors == 2
      check scanLibrary([user/"maps"]).songs.len == 2
      check readFile(installed.path) == "chart,0|0|0"
      for kind, file in walkDir(user/"maps"):
        check not file.extractFilename.startsWith(".import-")

  test "cancel, stop and start again":
    scratch:
      for i in 0..60:
        writeFile(source/($i & ".txt"), "chart" & $i & ",1|1|0")
        writeFile(source/($i & ".ogg"), ogg)
      startCopy(@[source], user)
      cancelCopy()
      let state = waitForCopy()
      check state.cancelled
      startCopy(@[source], user)
      stopCopy()
      stopCopy()
      startCopy(@[source/"0.txt"], user)
      let done = waitForCopy()
      check done.done and not done.cancelled
      check done.imported + done.skipped == 1
      for kind, file in walkDir(user/"maps"):
        check not file.extractFilename.startsWith(".import-")

  test "cancelling during a multi-chunk copy discards the in-progress package":
    scratch:
      let chart = source/"a.txt"
      writeFile(chart, "original,0|0|0")
      writeFile(source/"a.ogg", ogg & repeat('x', 512 * 1024))
      var copyChecks = 0
      proc cancelDuringCopy(): bool {.gcsafe.} =
        inc copyChecks
        copyChecks >= 7
      let incoming = importSources(chart)
      expect ValueError: discard stagePackage(chart, user, incoming, cancelDuringCopy)
      check copyChecks >= 7
      check readFile(chart) == "original,0|0|0"
      var staged = 0
      for kind, file in walkDir(user/"maps"): inc staged
      check staged == 0
