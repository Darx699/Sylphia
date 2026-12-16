import std/[json, os, strutils, tempfiles, unittest]
import ../src/[charts, digest, migration, profile, rhythm]

const project = currentSourcePath().parentDir().parentDir()

suite "Read-only Rhythia 2 migration":
  test "active settings, selected display name, exact revision and round trip":
    let root = createTempDir("migration-", "", getAppDir())
    defer: removeDir(root)
    let folder = root / "data"
    createDir(folder / "profiles")
    let id = "legacy:main"
    let selected = folder / "profiles" / ("k_" & sha256Hex(id) & ".profile.json")
    let source = %*{"schema_version": 2, "settings": {
      "selected_profile_id": id, "speed_multiplier": 1.25, "hitbox_size": 0.9,
      "speed_scales_hit_window": false, "hit_window_us": 47000, "hard_rock": true,
      "extra_energy": true, "no_regen": true, "music_offset_us": -12700,
      "master_volume_db": -6.0, "music_volume_db": -6, "effects_volume_db": -80,
      "sensitivity": 0.76, "approach_rate": 44, "parallax": 9, "note_size": 0.7,
      "window_mode": "borderless", "cursor_trail": true, "cursor_scale": 1.5,
      "absolute_mouse_mode": true, "note_visual_approach": true,
      "show_grid": true, "disable_background_effects": true, "restart_on_death": true,
      "disable_pausing": true}}
    let snapshot = %*{"schema_version": 1, "profile_id": id, "display_name": "Ari 🌙",
      "settings": {"schema_version": 2, "settings": {"sensitivity": 0.21}}}
    writeFile(folder / "settings.json", $source)
    writeFile(selected, $snapshot)
    let path = project / "songs" / "BigShot.txt"
    let song = loadSong(path, project / "sfx" / "hit.wav")
    let fav = %*{"chart_id": song.id, "chart_fingerprint": "sha256:" & sha256Hex(readFile(path)),
      "added_at_unix": 123}
    let favDoc = %*{"schema_version": 1, "entries": [fav, fav, {"chart_id": "unavailable"}]}
    writeFile(folder / "favorites.json", $favDoc)
    let p = migrate(root, [song])
    check p.name == "Ari 🌙"
    check p.rules.speed == 1.25 and p.rules.hitbox == 0.9 and p.rules.windowUs == 47000
    check p.rules.hardRock and p.rules.extraEnergy and p.rules.noRegen
    check not p.rules.scaleWindow and p.rules.valid()
    check p.master == 50 and p.music == 50 and p.effects == 0 and p.offset == -13
    check p.sensitivity == 0.76 and p.approach == 44 and p.parallax == 9
    check p.noteScale == 0.7 and p.cursorScale == 1.5
    check p.fullscreen and p.trail and p.grid and p.reduced and p.absolute
    check p.guides and p.autoRetry and p.noPause
    check p.favorites == @[song.fingerprint]
    check migrate(folder, [song]) == p
    check migrate(folder).favorites.len == 0
    check readFile(folder / "settings.json") == $source
    check readFile(selected) == $snapshot
    check readFile(folder / "favorites.json") == $favDoc
    let data = SaveData(version: 1, profiles: @[p])
    data.writeData(root / "sylphia.json")
    check loadData(root / "sylphia.json") == data
    var changed = song
    changed.fingerprint = repeat('a', 64)
    check migrate(folder, [song, changed]).favorites.len == 0
    fav["chart_fingerprint"] = %("sha256:" & repeat('0', 64))
    writeFile(folder / "favorites.json", $favDoc)
    check migrate(root, [song]).favorites.len == 0

  test "failed primary, safe fallback, clamped values and incompatible mods":
    let root = createTempDir("fallback-", "", getAppDir())
    defer: removeDir(root)
    let primary = root / "settings.json"
    writeFile(primary, repeat('[', 100_000))
    expect ValueError: discard migrate(root)
    writeFile(primary & ".bak", """{"schema_version":1.0,"settings":{
      "music_offset_us":2150000,"cursor_scale":16,"hitbox_size":-2,
      "sensitivity":"bad","no_fail":true,"extra_energy":true,
      "sudden_death":true,"no_regen":true,"speed_multiplier":1000,
      "selected_profile_id":"../../outside","play_hit_sound":false,
      "play_miss_sound":false}}""")
    let p = migrate(root)
    check p.name == "Rhythia 2"
    check p.rules.valid() and p.rules.suddenDeath
    check not p.rules.noFail and not p.rules.noRegen and not p.rules.extraEnergy
    check not p.hitSound and not p.missSound and p.offset == 2000 and p.cursorScale == 10
    check p.rules.hitbox == 0.05 and p.rules.speed == 4 and p.sensitivity == 0.5
    check readFile(primary) == repeat('[', 100_000)

  test "reverse-lock presets keep negative motion and its magnitude":
    let root = createTempDir("migration-", "", getAppDir())
    defer: removeDir(root)
    writeFile(root/"settings.json", """{"schema_version":2,"settings":{"parallax":10,"ui_parallax":-2.28}}""")
    let p = migrate(root)
    check p.valid and p.cameraMode == reverseLock and p.uiParallax == 2.28
    check p.cameraFactor(0) == -0.25

  test "camera, HUD, note, cursor, borders and replay preferences migrate independently":
    let root = createTempDir("migration-", "", getAppDir())
    defer: removeDir(root)
    writeFile(root / "settings.json", """{"schema_version":2,"settings":{
      "cursor_trail":false,"trail_time":0.14,"trail_detail":300,"smart_trail":false,
      "cursor_color":"#AB23CDff","cursor_color_mode":3,"show_cursor":false,
      "show_border":false,"display_true_combo":false,"show_left_panel":false,
      "record_replays":false,"replay_record_mode":2,"replay_sample_limit":2000,
      "render_scale":1.5,"target_fps":165,"vsync_enabled":false,"fov":110,
      "start_offset_us":60000000,"ui_parallax":7.5,"grid_parallax":4,
      "note_spin_x":-42,"note_opacity":0.25,"spawn_distance":100,"language":"fr_FR",
      "selected_mesh":"ssp_square","selected_space":"ssp_void","online_enabled":false,
      "selected_miss_effect":"burst","play_hit_sound":false,"play_miss_sound":true}}""")
    let p = migrate(root)
    check p.valid and not p.trail and not p.smartTrail and not p.border
    check not p.showCursor and not p.showLeft and not p.trueCombo
    check p.trailTime == 0.14 and p.trailDetail == 256 and p.cursorColor == 0xAB23CD
    check not p.recordReplays and p.replayMode == 2 and p.replayLimit == 2000
    check p.practiceMs == 60000 and p.uiParallax == 7.5 and p.gridParallax == 4
    check p.renderScale == 1.5 and p.targetFps == 165 and not p.vsync and p.fov == 110
    check p.spinX == -42 and p.noteOpacity == 0.25 and p.spawnDistance == 100
    check p.language == 1 and p.mesh == 2 and p.world == 3 and not p.online
    check p.missEffect == 1 and not p.hitSound and p.missSound

  test "Vulnus favorites require both difficulty and metadata revisions":
    let root = createTempDir("vulnus-", "", getAppDir())
    defer: removeDir(root)
    let folder = root / "song"
    createDir(folder)
    writeFile(root / "settings.json", """{"schema_version":2,"settings":{}}""")
    let meta = """{"_music":"clip.wav","_artist":"A","_title":"Song","_difficulties":["hard.json"]}"""
    let diff = """{"_name":"Hard","_notes":[{"_x":1,"_y":1,"_time":2}]}"""
    writeFile(folder / "meta.json", meta)
    writeFile(folder / "hard.json", diff)
    copyFile(project / "sfx" / "hit.wav", folder / "clip.wav")
    let song = loadSong(folder)
    let revision = "sha256:" & sha256Hex("sha256:" & sha256Hex(meta) &
      ":sha256:" & sha256Hex(diff))
    let favorites = %*{"schema_version": 1, "entries": [
      {"chart_id": song.id, "chart_fingerprint": revision, "added_at_unix": 123}]}
    writeFile(root / "favorites.json.bak", $favorites)
    check migrate(root, [song]).favorites == @[song.fingerprint]
    writeFile(folder / "meta.json", meta & "\n")
    check migrate(root, [song]).favorites.len == 0

  test "missing or unsupported data":
    let root = createTempDir("unsupported-", "", getAppDir())
    defer: removeDir(root)
    expect ValueError: discard migrate(root)
    for data in ["", "[]", "{}", """{"schema_version":3,"settings":{}}""",
                 """{"schema_version":2,"settings":[]}""", repeat('x', 1024 * 1024 + 1)]:
      writeFile(root / "settings.json", data)
      expect ValueError: discard migrate(root)
