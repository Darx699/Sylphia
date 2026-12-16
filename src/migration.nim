## Opt-in adapter for the versioned Redot 26.2 Rhythia2 data directory.
## No writes, automatic discovery, old executable content or profile enumeration.
import std/[json, math, os, sets, strutils, tables]
from std/unicode import validateUtf8, runes, add
import ./[charts, digest, profile, rhythm]

const
  MiB = 1024 * 1024
  settingsLimit = MiB
  favoritesLimit = 24 * MiB
  maxFavorites = 100_000

proc require(test: bool) =
  if not test: raise newException(ValueError, "Invalid Rhythia 2 data")

proc boundedRead(path: string, limit: int): string =
  require(fileExists(path) and not symlinkExists(path))
  let f = open(path, fmRead)
  defer: f.close()
  let length = f.getFileSize()
  require(length > 0 and length <= limit)
  result = newString(length.int)
  require(f.readBuffer(addr result[0], result.len) == result.len)

proc document(path: string, limit: int): JsonNode =
  let text = boundedRead(path, limit)
  # Bound recursive JSON parsing and the number of array/object elements.
  var escaped, quoted: bool
  var depth, nodes: int
  for c in text:
    if quoted:
      if escaped: escaped = false
      elif c == '\\': escaped = true
      elif c == '"': quoted = false
    else:
      case c
      of '"': quoted = true
      of '{', '[':
        inc depth
        inc nodes
        require(depth <= 24)
      of '}', ']':
        dec depth
        require(depth >= 0)
      of ',': inc nodes
      else: discard
  require(depth == 0 and nodes <= 500_000 and text.validateUtf8 == -1)
  result = parseJson(text)
  require(result.kind == JObject)

proc activeSettings(folder: string): JsonNode =
  for filename in ["settings.json", "settings.json.bak"]:
    try:
      let doc = document(folder / filename, settingsLimit)
      let schema = doc{"schema_version"}.getFloat()
      let values = doc{"settings"}
      if schema in [1.0, 2.0] and values != nil and values.kind == JObject:
        return values
    except CatchableError: discard
  raise newException(ValueError, "No supported Rhythia 2 settings found")

proc displayName(folder, id: string): string =
  if id.len in 1..512 and '\0' notin id:
    let filename = folder / "profiles" / ("k_" & sha256Hex(id) & ".profile.json")
    for path in [filename, filename & ".bak"]:
      try:
        let doc = document(path, settingsLimit)
        if doc{"schema_version"}.getFloat() != 1 or doc{"profile_id"}.getStr() != id:
          continue
        var value: string
        for r in doc{"display_name"}.getStr().runes:
          if r.int < 32 or r.int in 127..159 or r.int in 0x2028..0x202e or
              r.int in 0x2066..0x2069: continue
          let previous = value.len
          value.add(r)
          if value.len > 64:
            value.setLen(previous)
            break
        value = value.strip()
        if value.len > 0: return value
      except CatchableError: discard
  "Rhythia 2"

proc setting(values: JsonNode, key: string, fallback, low, high: float): float =
  let n = values{key}.getFloat(fallback)
  if n.classify in {fcNaN, fcInf, fcNegInf}: return fallback
  clamp(n, low, high)

proc volume(values: JsonNode, key: string): int =
  let channel = values.setting(key, 0, -80, 24)
  if channel <= -80: return 0
  clamp(round(100.0 * pow(10.0, channel / 20.0)).int, 0, 100)

proc favoriteEntries(folder: string): JsonNode =
  for file in ["favorites.json", "favorites.json.bak"]:
    try:
      let doc = document(folder / file, favoritesLimit)
      let entries = doc{"entries"}
      if doc{"schema_version"}.getFloat() == 1 and entries != nil and
          entries.kind == JArray and entries.len <= maxFavorites: return entries
    except CatchableError: discard

proc resolveFavorites(folder: string, songs: openArray[Song]): seq[string] =
  if songs.len == 0: return
  let entries = favoriteEntries(folder)
  if entries == nil: return
  var requested: Table[string, string]
  for entry in entries:
    let id = entry{"chart_id"}.getStr()
    let revision = entry{"chart_fingerprint"}.getStr()
    if id.len in 1..4096 and revision.len == 71 and revision.startsWith("sha256:") and
        id notin requested:
      requested[id] = revision
  var
    matched: Table[string, string]
    metaHashes: Table[string, string]
    remaining = 4 * MiB
  for song in songs:
    if song.id notin requested or song.chartDigest.len != 64 or song.fingerprint.len != 64:
      continue
    var revision = "sha256:" & song.chartDigest
    if song.path.toLowerAscii().endsWith(".json"):
      # Redot combined the two Vulnus revisions before saving favorites.
      # Only read a local sibling of a chart already present in the caller's index.
      let meta = song.path.parentDir() / "meta.json"
      if meta notin metaHashes:
        try:
          let bytes = boundedRead(meta, remaining)
          remaining -= bytes.len
          metaHashes[meta] = "sha256:" & sha256Hex(bytes)
        except CatchableError:
          metaHashes[meta] = ""
      if metaHashes[meta].len == 0: continue
      revision = "sha256:" & sha256Hex(metaHashes[meta] & ":" & revision)
    if requested[song.id] != revision: continue
    if song.id in matched and matched[song.id] != song.fingerprint:
      matched[song.id] = "" # Same old identity, ambiguous new audio revision.
    else:
      matched[song.id] = song.fingerprint
  var seen: HashSet[string]
  for song in songs:
    let fp = matched.getOrDefault(song.id)
    if fp != "" and not seen.containsOrIncl(fp): result.add fp

proc migrate*(sourceDir: string, songs: openArray[Song] = []): Profile =
  ## Pass either the old Rhythia2 root or its data/ subdirectory. The caller
  ## appends this snapshot as a new profile and retains the original profiles.
  if sourceDir.len == 0 or '\0' in sourceDir:
    raise newException(ValueError, "Missing Rhythia 2 folder")
  let folder = if dirExists(sourceDir / "data"): sourceDir / "data" else: sourceDir
  let v = activeSettings(folder)
  result = fresh(displayName(folder, v{"selected_profile_id"}.getStr()))
  result.rules.speed = v.setting("speed_multiplier", 1, 0.25, 4)
  result.rules.hitbox = v.setting("hitbox_size", 1.14, 0.05, 5)
  result.rules.windowUs = round(v.setting("hit_window_us", 55_000, 5_000, 250_000)).int64
  result.rules.scaleWindow = v{"speed_scales_hit_window"}.getBool(true)
  result.rules.hardRock = v{"hard_rock"}.getBool()
  result.rules.suddenDeath = v{"sudden_death"}.getBool()
  if not result.rules.suddenDeath:
    result.rules.noFail = v{"no_fail"}.getBool()
    if not result.rules.noFail:
      result.rules.extraEnergy = v{"extra_energy"}.getBool()
      result.rules.noRegen = v{"no_regen"}.getBool()
  result.sensitivity = v.setting("sensitivity", 0.5, 0.01, 10)
  result.approach = v.setting("approach_rate", 40, 0.05, 120)
  result.parallax = v.setting("parallax", 6.5, 0, 50)
  result.cursorScale = v.setting("cursor_scale", 1, 0.05, 10)
  result.noteScale = v.setting("note_size", 1, 0.05, 10)
  result.offset = round(v.setting("music_offset_us", 0, -2_000_000, 2_000_000) / 1000).int
  result.practiceMs = round(v.setting("start_offset_us", 0, 0, 86_400_000_000.0) / 1000).int
  result.master = v.volume("master_volume_db")
  result.music = v.volume("music_volume_db")
  result.effects = v.volume("effects_volume_db")
  result.menu = v.volume("menu_volume_db")
  result.hitSound = v{"play_hit_sound"}.getBool(true)
  result.missSound = v{"play_miss_sound"}.getBool(true)
  result.autoPreview = v{"auto_preview_song"}.getBool(false)
  result.online = v{"online_enabled"}.getBool(true)
  result.borderless = v{"window_mode"}.getStr() == "borderless"
  result.fullscreen = v{"window_mode"}.getStr() in ["fullscreen", "borderless"]
  result.vsync = v{"vsync_enabled"}.getBool(true)
  result.targetFps = round(v.setting("target_fps", 0, 0, 1000)).int
  result.renderScale = v.setting("render_scale", 1, 0.25, 2)
  result.fov = v.setting("fov", 70, 30, 150)
  result.cameraMode = round(v.setting("camera_mode", 1, 0, reverseLock.float)).int
  # The legacy reverse-lock presets used a negative UI or camera offset.
  if v.setting("ui_parallax", 0, -50, 50) < 0 or v.setting("parallax", 0, -50, 50) < 0:
    result.cameraMode = reverseLock
    result.parallax = abs(v.setting("parallax", 6.5, -50, 50))
  result.cameraUnlocked = v{"camera_unlocked"}.getBool()
  result.disableIntro = v{"disable_intro"}.getBool()
  result.lockMouse = v{"lock_mouse"}.getBool(true)
  result.absoluteScale = v.setting("absolute_mouse_scale", 1, 0.05, 10)
  result.invertMouse = v{"invert_mouse"}.getBool()
  result.spawnDistance = v.setting("spawn_distance", 40, 1, 200)
  result.fadeLength = v.setting("fade_length", 0.5, 0, 1)
  result.noteOpacity = v.setting("note_opacity", 1, 0, 1)
  result.spinX = v.setting("note_spin_x", 0, -3600, 3600)
  result.spinY = v.setting("note_spin_y", 0, -3600, 3600)
  result.spinZ = v.setting("note_spin_z", 0, -3600, 3600)
  result.pushback = v{"note_pushback"}.getBool(true)
  result.spawnEffect = v{"note_spawn_effect"}.getBool()
  result.halfGhost = v{"half_ghost"}.getBool()
  result.followGuides = v{"visual_approach_follow"}.getBool()
  result.showHit = v{"show_hit_effect"}.getBool()
  result.showMiss = v{"show_miss_effect"}.getBool()
  result.hitAtCursor = v{"hit_effect_at_cursor"}.getBool(true)
  result.gridParallax = v.setting("grid_parallax", 0, 0, 50)
  result.uiParallax = abs(v.setting("ui_parallax", 0, -50, 50))
  result.edgeDrift = v.setting("edge_drift", 0, 0, 10)
  result.trail = v{"cursor_trail"}.getBool(true)
  result.trailScale = v{"trail_scale"}.getBool(true)
  result.trailOpacity = v{"trail_opacity"}.getBool(true)
  result.trailTime = v.setting("trail_time", 0.07, 0, 10)
  result.trailDetail = round(v.setting("trail_detail", 10, 1, 256)).int
  result.smartTrail = v{"smart_trail"}.getBool(true)
  result.showCursor = v{"show_cursor"}.getBool(true)
  result.cursorSpin = v.setting("cursor_spin", 0, -3600, 3600)
  result.faceVelocity = v{"cursor_face_velocity"}.getBool()
  result.cursorMode = round(v.setting("cursor_color_mode", 0, 0, 3)).int
  let color = v{"cursor_color"}.getStr().strip(chars = {'#'})
  if color.len in [6, 8] and color.allCharsInSet(HexDigits):
    result.cursorColor = parseHexInt(color[0..5])
  result.border = v{"show_border"}.getBool(true)
  result.trueCombo = v{"display_true_combo"}.getBool(true)
  result.showHp = v{"show_hp_bar"}.getBool(true)
  result.showTimer = v{"show_timer"}.getBool(true)
  result.showLeft = v{"show_left_panel"}.getBool(true)
  result.showRight = v{"show_right_panel"}.getBool(true)
  result.showAccuracy = v{"show_accuracy_bar"}.getBool(true)
  result.showGrade = v{"show_letter_grade"}.getBool(true)
  result.showConfig = v{"show_config"}.getBool(true)
  result.simpleHud = v{"simple_hud"}.getBool()
  result.farHud = v{"faraway_hud"}.getBool(true)
  result.rainbowGrid = v{"rainbow_grid"}.getBool()
  result.rainbowHud = v{"rainbow_hud"}.getBool()
  result.recordReplays = v{"record_replays"}.getBool(true)
  result.replayMode = round(v.setting("replay_record_mode", 1, 0, 2)).int
  result.replayLimit = round(v.setting("replay_sample_limit", 0, 0, 100_000)).int
  let lang = v{"language"}.getStr().toLowerAscii()
  if lang.startsWith("fr"): result.language = 1
  elif lang.startsWith("es"): result.language = 2
  case v{"selected_mesh"}.getStr().toLowerAscii()
  of "ssp_rounded", "squircle": result.mesh = 1
  of "ssp_square", "square": result.mesh = 2
  else: discard
  case v{"selected_color_set"}.getStr().toLowerAscii()
  of "ssp_cottoncandy", "candy": result.palette = 1
  of "solar": result.palette = 2
  else: discard
  case v{"selected_space"}.getStr().toLowerAscii()
  of "ssp_void", "void", "": result.world = 3
  of "ssp_event_horizon", "ssp_baseplate_night", "starlight": result.world = 2
  of "ssp_deep_space", "ssp_space_tunnel", "ssp_neon_tunnel", "galaxy": result.world = 1
  of "album": result.world = 0
  else:
    let id = v{"selected_space"}.getStr()
    if id.len <= 256:
      result.worldId = id
      result.world = 4
  for i, key in ["selected_hit_effect", "selected_miss_effect"]:
    let id = v{key}.getStr().toLowerAscii()
    let style = if "burst" in id: 1 elif "square" in id: 2 else: 0
    if i == 0: result.hitEffect = style
    else: result.missEffect = style
  result.guides = v{"note_visual_approach"}.getBool()
  result.grid = v{"show_grid"}.getBool()
  result.reduced = v{"disable_background_effects"}.getBool()
  result.absolute = v{"absolute_mouse_mode"}.getBool()
  result.autoRetry = v{"restart_on_death"}.getBool()
  result.noPause = v{"disable_pausing"}.getBool()
  require(result.valid())
  result.favorites = resolveFavorites(folder, songs)
