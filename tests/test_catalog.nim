import std/[json, os, strutils, tempfiles, unittest]
import ../src/[catalog, charts, digest]

const
  url = "https://maps.example.org/chart.sspm?version=1"
  raw = """{"name":"Ripple","author":["A","B"],"difficulty":4,"difficulty_name":"Expert","version":1,"note_count":1,"download":"https://maps.example.org/chart.sspm?version=1"}"""
  doc = """{"maps":{"alpha":""" & raw & "}}"

proc fixture(): string =
  let ogg = "OggS\x00"
  result = "SS+m\x01\0\0\0chart\nRipple\nA\n" &
    "\x64\0\0\0\x01\0\0\0\x05\0\x01\x05\0\0\0\0\0\0\0" & ogg &
    "\x64\0\0\0\0\x01\x01"

template scratch(body: untyped) =
  block:
    let folder {.inject.} = createTempDir("sylphia-catalog-", "", getAppDir())
    defer:
      stopCatalog()
      removeDir(folder)
    body

proc waitResult(): CatalogResult =
  for i in 0 ..< 1_000:
    if takeCatalog(result): return
    sleep(5)
  raise newException(IOError, "Worker failed to return")

suite "Sylphia optional catalogue (no network)":
  test "HTTPS parser restricts hosts, credentials, controls and ports":
    for u in [url, "https://m.example.org", "https://cdn.example.org/a%20b"]:
      check u.validCatalogUrl
    for u in ["http://maps.example.org/a", "file:///C:/bad", "https://", "https://127.0.0.1/",
              "https://name:secret@maps.example.org/path", "https://localhost/",
              "https://example.org:8080/", "https://example.org/hello\nx",
              "https://example.org/#next", "https://example.org/hello world",
              "https://example.org\\bad", "https://example.org/%0x", "https://bad-.org",
              "https://bad..example.org/", "https://example.org/" & repeat('x', 8192)]:
      check not u.validCatalogUrl

  test "map dictionary, array, duplicate filtering, sorting and metadata":
    let items = parseCatalog(doc)
    check items.len == 1
    let e = items[0]
    check e.id == "alpha" and e.title == "Ripple" and e.creator == "A, B"
    check e.version == 1 and e.difficulty == 4 and e.difficultyName == "Expert"
    check e.noteCount == 1 and not e.broken and e.download == url
    var rows = newJArray()
    for id in ["z-last", "alpha", "alpha", "../escape", "_reserved"]:
      var row = parseJson(raw)
      row["id"] = %id
      row["broken"] = %(id == "z-last")
      rows.add(row)
    rows.add(newJNull())
    let listed = parseCatalog($rows)
    check listed.len == 2 and listed[0].id == "alpha"
    check listed[1].id == "z-last" and listed[1].broken

  test "bad rows, invalid data and excessive nesting fail closed":
    for bad in ["", "false", "{}", "[]", "{\"maps\":null}", "{\"id\":42}",
                doc.replace("https:", "http:"), doc.replace("Ripple", "\\u0000"),
                doc.replace("Ripple", repeat('a', 4097)), doc.replace("alpha", "../bad"),
                doc.replace("Expert", ""), doc.replace(":4,", ":4.2,"),
                doc.replace(":4,", ":100,"), repeat('[', 17) & repeat(']', 17),
                doc.replace("Ripple", "\xff")]:
      expect CatchableError: discard parseCatalog(bad)

  test "SSPM installation validates bytes and does not replace existing work":
    scratch:
      let data = fixture()
      var row = parseJson(raw)
      row["id"] = %"alpha"
      row["sha256"] = %sha256Hex(data)
      let entry = parseCatalog($(%*[row]))[0]
      expect ValueError: discard installSspm(folder, entry, data & "edited")
      expect ValueError: discard installSspm(folder, parseCatalog(doc)[0], "invalid")
      var invalid = entry
      invalid.broken = true
      expect ValueError: discard installSspm(folder, invalid, data)
      invalid = entry
      invalid.id = "../outside"
      expect ValueError: discard installSspm(folder, invalid, data)
      check not dirExists(folder / "maps")
      let saved = installSspm(folder, entry, data)
      check saved == folder / "maps" / "online-alpha.sspm"
      check loadSong(saved).noteCount == 1
      writeFile(saved, "user data")
      expect CatchableError: discard installSspm(folder, entry, data)
      check readFile(saved) == "user data"
      for file in walkFiles(folder / "maps" / "*.part"):
        check file.len == 0

  test "cache-only startup, failed refresh fallback, disabled install and cancellation":
    scratch:
      stopCatalog()
      startCatalog(folder)
      check catalogBusy()
      let initial = waitResult()
      check initial.entries.len == 0 and initial.message.contains("catalog_url.txt")
      writeFile(folder / CacheName, doc)
      startCatalog(folder)
      let cache = waitResult()
      check cache.entries.len == 1 and not catalogBusy()
      startInstall(folder, cache.entries[0])
      check not waitResult().installed
      writeFile(folder / EndpointName, "http://insecure.example.org")
      startCatalog(folder, true)
      let failed = waitResult()
      check failed.entries.len == 1 and failed.message.contains("saved catalogue")
      check readFile(folder / CacheName) == doc
      for i in 0 .. 10:
        startCatalog(folder)
        cancelCatalog()
        stopCatalog()
        check not catalogBusy()
      startCatalog(folder)
      check waitResult().entries.len == 1
