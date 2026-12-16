import std/[json, os, strutils, tempfiles, unittest]
import ../src/[charts, migration, profile, sources]

suite "Legacy settings and song sources":
  test "SS+ and Nightly read settings, palette hash, backups and unambiguous favorites":
    let dir = createTempDir("legacy-", "", getAppDir())
    defer: removeDir(dir)
    let game = dir/"Godot/app_userdata/SoundSpacePlus"
    let night = dir/"Rhythia2"
    createDir(game/"colorsets/sub")
    createDir(night)
    let file = game/"settings.json"
    let data = %*{"sensitivity": 0.81, "approach_rate": 60, "hitwindow_ms": 47.5,
      "music_offset": -12.7, "note_hitbox_size": 0.86, "speed_hitwindow": false,
      "custom_speed": 1.25, "hit_volume": -6, "master_volume": -80, "language": 2,
      "enable_grid": true, "enable_border": false, "absolute_mode": true,
      "window_borderless": true, "play_hit_snd": false, "trail_mode_opacity": false,
      "cursor_color": "AA22BBDD", "ui_parallax": -3, "record_mode": 2,
      "selected_colorset": "custom_916d4adc33286ef697a5b2863ffcfc3e"}
    writeFile(file, "\xEF\xBB\xBF" & $data)
    writeFile(game/"colorsets/sub/Aurora.txt","#abc\n#123\n#eed\nM")
    writeFile(game/"favorites.txt","first\r\nfirst\r\nsecond\n")
    writeFile(night/"Study.settings.json","{}")
    writeFile(night/"Study.settings.json.bak",$data)
    let a = Song(id: "first", fingerprint: repeat("a",64))
    let b = Song(id: "second", fingerprint: repeat("b",64))
    let c = Song(id: "second", fingerprint: repeat("c",64))
    let p = migrate(game, [a,b,c])
    check p.valid and p.language == 1 and p.sensitivity == 0.81
    check p.approach == 60 and p.rules.windowUs == 47500 and p.offset == -13
    check p.rules.hitbox == 0.86 and not p.rules.scaleWindow and p.rules.speed == 1.25
    check p.master == 0 and p.effects == 50 and p.menu == fresh().menu
    check p.fullscreen and p.borderless and not p.border and p.grid and p.absolute
    check p.cameraMode == reverseLock and p.replayMode == 2
    check not p.hitSound and not p.trailOpacity and p.cursorColor == 0x22BBDD
    check p.noteColors == @[0xaabbcc,0x112233,0xeeeedd,0x112233]
    check p.favorites == @[a.fingerprint]
    check migrate(night).name == "Study"
    check readFile(night/"Study.settings.json") == "{}"
    let items = settingsSources(dir)
    check items.len == 2
    check items[0].label == "Rhythia Nightly · Study"
    check items[1].label.startsWith("SS+")
    check migrate(items[0].path).approach == 60

  test "Phoenix active marker selects a profile without treating its text as a path":
    let dir = createTempDir("phoenix-", "", getAppDir())
    defer: removeDir(dir)
    let root = dir/"Rhythia"
    createDir(root/"profiles")
    createDir(root/"colorsets")
    let chosen = root/"profiles/Studio.json"
    let data = %*{"_Version": 1, "AbsoluteInput": true, "ApproachDistance": 30,
      "ApproachRate": 45, "CameraParallax": -0.25, "CursorScale": 0.75,
      "CursorTrail": false, "DisplayFPS": true, "FPS": 240, "FoV": 85,
      "Fullscreen": true, "NoteColors": "Sky", "NoteOpacity": 0.6,
      "Sensitivity": 0.65, "Pushback": false, "RecordReplays": false,
      "TrailDetail": 0.3, "TrailTime": 0.09, "VideoRenderScale": 125,
      "VolumeMaster": 80, "VolumeMusic": 60, "VolumeSFX": 35}
    writeFile(chosen,$data)
    writeFile(root/"profiles/Arcade.json","""{"ApproachRate":35}""")
    writeFile(root/"current_profile.txt","Studio\r\n")
    writeFile(root/"colorsets/Sky.txt","#123456,#654321")
    let items = settingsSources(dir)
    check items.len == 2 and items[0].path == chosen
    let p = migrate(root)
    check p.valid and p.name == "Studio" and p.absolute and p.approach == 45
    check p.cameraMode == reverseLock and p.parallax == 10 and p.fov == 85
    check p.showFps and p.targetFps == 240 and not p.vsync
    check p.master == 80 and p.music == 60 and p.effects == 35
    check p.renderScale == 1.25 and p.cursorScale == 0.75 and not p.trail
    check p.trailDetail == 30 and p.trailTime == 0.09 and not p.pushback
    check p.spawnDistance == 30 and p.noteOpacity == 0.6 and not p.recordReplays
    check p.noteColors == @[0x123456,0x654321]
    check migrate(root/"profiles") == p
    check migrate(chosen) == p
    writeFile(root/"current_profile.txt","../../outside")
    writeFile(dir/"outside.json","""{"ApproachRate":110}""")
    check migrate(root).name == "Arcade"

  test "moved Rewrite snapshot, explicit file drops, and unsupported documents":
    let dir = createTempDir("moved-", "", getAppDir())
    defer: removeDir(dir)
    let moved = dir/"backup/data/profiles"
    createDir(moved)
    createDir(dir/"Rhythia")
    createDir(dir/"empty")
    writeFile(dir/"Rhythia/settings.json","""{"hitwindow_ms":44}""")
    let settings = %*{"schema_version":2, "settings":{"sensitivity":0.41}}
    let snapshot = %*{"schema_version":1,"profile_id":"id","display_name":"Saved 🚀",
      "settings":settings}
    let path = moved/"k_123.profile.json"
    writeFile(path,$snapshot)
    check settingsSources(dir,dir/"backup").len == 1
    check settingsSources(dir,dir/"empty").len == 0
    check migrate(dir/"backup").name == "Saved 🚀"
    check migrate(path).sensitivity == 0.41
    let dropped = dir/"portable.json"
    writeFile(dropped,"""{"approach_rate":45,"selected_colorset":"../outside"}""")
    writeFile(dir/"outside.txt","abcdef")
    check migrate(dropped).palette != customPalette
    check settingsSources(dir,dropped)[0].path == dropped
    writeFile(dropped,"""{"sensitivity":1}""")
    expect ValueError: discard migrate(dropped)
    writeFile(dropped,"""{"schema_version":3,"approach_rate":42}""")
    expect ValueError: discard migrate(dropped)

  test "shared installation and map lists show independent, deduplicated libraries":
    let dir = createTempDir("libraries-", "", getAppDir())
    defer: removeDir(dir)
    let root = dir/"Redot/app_userdata/Rhythia Rewrite"
    let elsewhere = dir/"separate"
    let player = dir/"Sylphia"
    createDir(root/"data/maps")
    createDir(root/"other")
    createDir(elsewhere)
    createDir(player)
    writeFile(root/"data/maps/test.phxm","chart")
    writeFile(root/"other/test.sspm","chart")
    writeFile(elsewhere/"meta.json","{}")
    writeFile(root/"map_folders.txt","# an external folder\n" & elsewhere & "\nuser://other\n")
    writeFile(root/"vmap_folders.txt",elsewhere & "\n../bad\nother\n")
    let items = sourcesFor(dir,player)
    check items.len == 3
    for item in items:
      check item.roots.len == 1 and item.files == 1 and not item.linked
    check linkedRoots(player).len == 0
    let moved = dir/"backup"
    createDir(moved/"maps")
    writeFile(moved/"maps/test.sspm","chart")
    check sourcesFor(dir,player,moved).len == 4
