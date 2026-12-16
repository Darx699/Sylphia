import std/[unittest, os, tempfiles, json]
import ../src/[profile,colorpair]

suite "Palette and camera":
  test "all hues and achromatic RGB values survive the picker round trip":
    for r in countup(0,255,17):
      for g in countup(0,255,17):
        for b in countup(0,255,17):
          let code = (r shl 16) or (g shl 8) or b
          check code.asHsv.asRgb == code
    check asHsv(0x808080,0.77).h == 0.77
    check Hsv(h:1,s:1,v:1).asRgb == 0xff0000

  test "editing either swatch preserves the other and never alters a built-in":
    var p = fresh()
    p.palette = 2
    var d = startDraft(p)
    d.selectSlot(1)
    for bad in ["###123456", "#f", "00000", "fOFFFF", "abcdef0", "#", ""]:
      check not d.setHex(bad)
      check d.colors == builtInPairs[2]
    check d.setHex(" #00ff83 ")
    check d.selection == customPalette and d.colors == [0xffbf55,0x00ff83]
    check p.noteColors == builtInPairs[2]
    d.selectSlot(0)
    check d.setHex("061050")
    d.apply(p)
    check p.noteColors == [0x061050,0x00ff83]
    p.palette = 1
    check p.noteColors == builtInPairs[1]
    check p.customPair == [0x061050,0x00ff83]
    p.customPair[1] = -1
    check not p.valid
    p.customPair[1] = 0x1000000
    check not p.valid

  test "profile migration and custom pair persistence are independent":
    let dir = createTempDir("pair-", "", getAppDir())
    defer: removeDir(dir)
    let path = dir/"profiles.json"
    var p = fresh("Old")
    p.palette = 1
    p.rules.speed = 1.0/1.35
    var d = SaveData(version:1,profiles: @[p])
    d.writeData(path)
    var old = parseFile(path)
    old["profiles"][0].delete("customPair")
    writeFile(path,$old)
    d = loadData(path)
    check d.profiles[0] == p
    p.name = "New"
    p.palette = customPalette
    p.customPair = [0x000000,0xFFFFFF]
    p.cameraMode = reverseLock
    d.profiles.add(p)
    d.selected = 1
    d.writeData(path)
    let saved = loadData(path)
    check saved == d
    check saved.profiles[0].noteColors == builtInPairs[1]
    check saved.profiles[1].noteColors == [0,0xFFFFFF]

  test "reverse lock mirrors half lock including edge drift and respects stationary modes":
    var p = fresh()
    p.edgeDrift = 5
    let amount = p.cameraFactor(0.65)
    check amount > 0
    p.cameraMode = reverseLock
    check p.cameraFactor(0.65) == -amount
    p.parallax = 50
    check p.cameraFactor(0) == -0.94
    p.cameraUnlocked = true
    check p.cameraFactor(0) == -1.25
    p.absolute = true
    check p.cameraFactor(1) == 0
    p.absolute = false
    p.tablet = true
    check p.cameraFactor(1) == 0
    p.tablet = false
    p.reduced = true
    check p.cameraFactor(1) == 0
    p.cameraMode = reverseLock+1
    check not p.valid
