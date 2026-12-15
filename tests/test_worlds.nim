import std/[base64, json, os, strutils, tempfiles, unittest]
import ../src/[worlds, charts]

let pixel = decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")

proc bitmap(): string =
  result = newString(58)
  result[0] = 'B'
  result[1] = 'M'
  result[2] = char(58)
  result[10] = char(54)
  result[14] = char(40)
  result[18] = char(1)
  result[22] = char(1)
  result[26] = char(1)
  result[28] = char(24)
  result[54] = char(255)

proc manifest(id, name, image: string): string =
  $(%*{"schema_version": 1, "id": id, "name": name, "image": image,
       "creator": "Mapper", "motion_speed": -3.0, "background_color": "#081022"})

suite "Image worlds":
  test "import a Unicode filename twice without replacing the source or prior copy":
    let root = createTempDir("import-", "", getAppDir())
    defer: removeDir(root)
    let source = root / "étoiles 🌒.png"
    writeFile(source, pixel)
    let snapshot = readBackdrop(source)
    let first = installBackdrop(root, source, snapshot)
    let original = first.worlds[first.index]
    check original.name == "étoiles 🌒"
    check original.loadWorld() == snapshot
    check original.path != source and readFile(source) == pixel
    let second = installBackdrop(root, source, snapshot)
    check second.worlds.len == 2
    check second.worlds[second.index].id != original.id
    check second.worlds[second.index].path != original.path
    check original.loadWorld() == snapshot
    check customWorlds(root).len == 2
    writeFile(source, "malformed")
    expect ValueError: discard readBackdrop(source)
    expect ValueError: discard installBackdrop(root, source, @[byte 0, 0, 0])
    check customWorlds(root).len == 2

  test "legacy priority and fallback":
    let root = createTempDir("legacyworld-", "", getAppDir())
    defer: removeDir(root)
    check customWorlds(root).len == 0
    writeFile(root / "custombg.bmp", bitmap())
    writeFile(root / "panobg.png", "corrupt")
    let first = customWorlds(root)
    require first.len == 1
    check first[0].id == "ssp_custombg"
    check first[0].loadWorld().validBmp()
    writeFile(root / "panobg.png", pixel)
    let updated = customWorlds(root)
    require updated.len == 1
    check updated[0].path == root / "panobg.png"
    check updated[0].loadWorld().imageFormat() == "png"

  test "sorted deterministic manifests, clamped motion and reload validation":
    let root = createTempDir("world-", "", getAppDir())
    defer: removeDir(root)
    let dir = root / "visuals" / "worlds"
    createDir(dir / "images")
    writeFile(dir / "images" / "pixel.png", pixel)
    writeFile(dir / "a.world.json", manifest("ocean", "Ocean", "images/pixel.png"))
    writeFile(dir / "b.world.json", manifest("sky", "Air", "images\\pixel.png"))
    writeFile(dir / "c.world.json", manifest("sky", "Cloud", "images/pixel.png"))
    let list = customWorlds(root)
    require list.len == 2
    check list[0].id == "custom:sky" and list[0].name == "Air"
    check list[1].creator == "Mapper" and list[1].name == "Ocean"
    check list[1].background == "#081022" and list[1].motion == -0.1
    check list[0].loadWorld() == list[1].loadWorld()
    var changed = list[1]
    changed.path = root / "private.png"
    expect ValueError: discard changed.loadWorld()
    writeFile(dir / "images" / "pixel.png", "invalid")
    expect ValueError: discard list[1].loadWorld()
    check customWorlds(root).len == 0

  test "unsupported files, traversal, invalid dimensions and malformed manifests":
    let root = createTempDir("worldlimit-", "", getAppDir())
    defer: removeDir(root)
    let dir = root / "visuals" / "worlds"
    createDir(dir)
    writeFile(root / "outside.png", pixel)
    writeFile(dir / "image.png", pixel)
    writeFile(dir / "script.pck", pixel)
    writeFile(dir / "wrong.jpg", pixel)
    var oversized = pixel
    oversized[16] = char(1)
    writeFile(dir / "large.png", oversized)
    for i, bad in ["../../outside.png", "..\\..\\outside.png", "script.pck", "wrong.jpg",
                   "large.png", "C:\\outside.png", "missing.png", "image.png:alt.png",
                   "https://example.invalid/test.png", root / "outside.png", "image\0.png"]:
      writeFile(dir / ($i & ".world.json"), manifest($i, "Reject", bad))
    for i, bad in ["{}", "[]", repeat("[", 5000), repeat(" ", 262145),
                   manifest("", "Empty", "image.png"), manifest("a", repeat("z",129), "image.png"),
                   """{"schema_version":2,"id":"x","name":"X","image":"image.png"}"""]:
      writeFile(dir / ("bad" & $i & ".world.json"), bad)
    check customWorlds(root).len == 0

  test "world limit and duplicate image references":
    let root = createTempDir("worldcount-", "", getAppDir())
    defer: removeDir(root)
    let dir = root / "visuals" / "worlds"
    createDir(dir)
    writeFile(dir / "image.png", pixel)
    for i in 0..260: writeFile(dir / ($i & ".world.json"), manifest($i, $i, "image.png"))
    check customWorlds(root).len == 256
