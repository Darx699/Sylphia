## Included from migration.nim. Match the document itself, since three
## editions can share one Rhythia2 folder and any folder can be moved.
type
  SettingsSource* = object
    label*, path*: string
  SourceKind = enum rewrite, nightly, ssp, phoenix
  Snapshot = object
    kind: SourceKind
    name, folder: string
    values: JsonNode

const editions = ["Rhythia Rewrite", "Rhythia Nightly", "SS+", "Rhythia Phoenix"]

proc legacyName(path: string): string =
  var name = path.extractFilename
  for ext in [".bak", ".json", ".settings", ".profile"]:
    if name.toLowerAscii.endsWith(ext): name.setLen(name.len - ext.len)
  if name.toLowerAscii != "settings": result = cleanName(name)

proc supports(v: JsonNode, keys: openArray[string]): bool =
  for key in keys:
    if v.hasKey(key) and v[key].kind in {JBool, JInt, JFloat, JString}: return true

proc snapshot(path: string): Snapshot =
  let lower = path.toLowerAscii
  require((lower.endsWith(".json") or lower.endsWith(".json.bak")) and path.acceptable)
  let doc = document(path, settingsLimit)
  result.folder = path.parentDir
  result.name = legacyName(path)
  if result.folder.extractFilename.toLowerAscii == "profiles":
    result.folder = result.folder.parentDir
  if doc.hasKey("schema_version"):
    result.kind = rewrite
    var data = doc
    if doc.hasKey("profile_id") or doc{"settings","schema_version"} != nil:
      require(doc{"schema_version"}.getFloat == 1)
      data = doc{"settings"}
      result.name = cleanName(doc{"display_name"}.getStr)
    require(data != nil and data{"schema_version"}.getFloat in [1.0,2.0])
    result.values = data{"settings"}
    require(result.values != nil and result.values.kind == JObject)
  elif doc.supports(["ApproachRate","ApproachDistance","CameraParallax","AbsoluteInput",
                     "NoteColors","VolumeMaster","TrailDetail","GameSpace"]):
    result.kind = phoenix
    result.values = doc
  elif doc.supports(["approach_rate","hitwindow_ms","note_hitbox_size","play_hit_snd",
                     "selected_colorset","absolute_mode","speed_hitwindow","enable_grid",
                     "trail_mode_scale","cursor_trail","enable_border","cursor_color_type"]):
    result.kind = if result.folder.isSSP: ssp else: nightly
    result.values = doc
  else: raise newException(ValueError, "Unsupported settings document")

proc candidates(path: string): seq[string] =
  if not path.acceptable: return
  if not dirExists(path): return @[path]
  # Read only known settings paths. Never use an identifier from a profile
  # marker as a filesystem path.
  for folder in [path/"data", path]:
    if not dirExists(folder) or not acceptable(folder): continue
    result.add folder/"settings.json"
    let profiles = if folder.extractFilename.toLowerAscii == "profiles": folder else: folder/"profiles"
    let base = if profiles == folder: folder.parentDir else: folder
    var active, chosen: string
    try:
      active = boundedRead(base/"current_profile.txt", 1024).strip
      active.removePrefix("\xEF\xBB\xBF")
      active = active.toLowerAscii
    except CatchableError: discard
    var named: seq[string]
    for location in [profiles, folder]:
      if not dirExists(location) or not acceptable(location): continue
      var remaining = 4096
      for kind, file in walkDir(location):
        dec remaining
        if remaining < 0 or named.len >= 128: break
        if kind != pcFile: continue
        var primary = file
        if primary.toLowerAscii.endsWith(".json.bak"): primary.setLen(primary.len-4)
        let name = primary.extractFilename.toLowerAscii
        if not name.endsWith(".json") or name == "settings.json": continue
        if location != profiles and not name.endsWith(".settings.json") and
            not name.endsWith(".profile.json"): continue
        if active.len != 0 and active in [name,name[0..^6]]:
          chosen = primary
        else: named.add primary
      if profiles == folder: break
    if chosen.len != 0: result.add chosen
    named.sort(cmpIgnoreCase)
    result.add named

proc discover(folder: string, limit: int): seq[SettingsSource] =
  var seen: HashSet[string]
  for candidate in candidates(folder):
    if seen.containsOrIncl(candidate.pathKey): continue
    for path in [candidate, candidate & ".bak"]:
      if not fileExists(path): continue
      try:
        let src = snapshot(path)
        let label = editions[ord(src.kind)] &
          (if src.name.len > 0: " · " & src.name else: " · Active")
        result.add SettingsSource(path: path, label: label)
        if result.len >= limit: return
        break
      except CatchableError: discard

proc settingsSources*(roaming: string, extra = ""): seq[SettingsSource] =
  ## A dropped folder narrows the picker until Refresh. Do not select
  ## an unrelated installation if the drop contained no usable profiles.
  if extra.len > 0: return discover(extra, 128)
  var seen: HashSet[string]
  for folder in productRoots(roaming):
    if result.len >= 128: break
    for src in discover(folder, 128 - result.len):
      if not seen.containsOrIncl(src.path.pathKey):
        var item = src
        if item.label.startsWith("Rhythia Phoenix"):
          item.label.add " (" & folder.extractFilename & ")"
        result.add item

proc renameKeys(raw, target: JsonNode, aliases: openArray[(string,string)]) =
  for (old, key) in aliases:
    if raw.hasKey(old): target[key] = raw[old]

proc flatSettings(raw: JsonNode): JsonNode =
  result = raw.copy()
  raw.renameKeys(result, [
    ("play_hit_snd","play_hit_sound"), ("play_miss_snd","play_miss_sound"),
    ("disable_bg_effects","disable_background_effects"), ("cam_unlock","camera_unlocked"),
    ("enable_grid","show_grid"), ("enable_border","show_border"),
    ("note_hitbox_size","hitbox_size"), ("speed_hitwindow","speed_scales_hit_window"),
    ("absolute_mode","absolute_mouse_mode"), ("absolute_scale","absolute_mouse_scale"),
    ("trail_mode_scale","trail_scale"), ("trail_mode_opacity","trail_opacity"),
    ("record_mode","replay_record_mode"), ("record_limit","replay_sample_limit"),
    ("selected_colorset","selected_color_set"), ("do_note_pushback","note_pushback"),
    ("cursor_color_type","cursor_color_mode"), ("custom_speed","speed_multiplier"),
    ("master_volume","master_volume_db"), ("music_volume","music_volume_db"),
    ("miss_volume","effects_volume_db"), ("hit_volume","effects_volume_db")])
  result["hit_window_us"] = %(raw.setting("hitwindow_ms",55,5,250)*1000)
  result["music_offset_us"] = %(raw.setting("music_offset",0,-2000,2000)*1000)
  if raw{"window_fullscreen"}.getBool: result["window_mode"] = %"fullscreen"
  elif raw{"window_borderless"}.getBool: result["window_mode"] = %"borderless"
  if raw.hasKey("language") and raw["language"].kind in {JInt,JFloat}:
    let index = raw.setting("language",0,0,3).int
    result["language"] = %(["en","ja","fr","es"][index])
  # Godot 3 Color.to_html(true) writes AARRGGBB.
  let color = raw{"cursor_color"}.getStr.strip(chars={'#'})
  if color.len == 8 and color.allCharsInSet(HexDigits):
    result["cursor_color"] = %color[2..7]

proc phoenixSettings(raw: JsonNode): JsonNode =
  result = newJObject()
  raw.renameKeys(result, [
    ("AbsoluteInput","absolute_mouse_mode"), ("ApproachDistance","spawn_distance"),
    ("ApproachRate","approach_rate"), ("AutoplayJukebox","auto_preview_song"),
    ("CursorScale","cursor_scale"), ("CursorTrail","cursor_trail"), ("FPS","target_fps"),
    ("FoV","fov"), ("GameSpace","selected_space"), ("HitPopups","show_hit_effect"),
    ("MissPopups","show_miss_effect"), ("NoteColors","selected_color_set"),
    ("NoteMesh","selected_mesh"), ("NoteOpacity","note_opacity"), ("NoteSize","note_size"),
    ("Pushback","note_pushback"), ("RecordReplays","record_replays"),
    ("Sensitivity","sensitivity"), ("SimpleHUD","simple_hud"), ("TrailTime","trail_time")])
  if raw{"Fullscreen"}.getBool: result["window_mode"] = %"fullscreen"
  if raw{"UnlockFPS"}.getBool: result["target_fps"] = %0
  for (key, dest, scale) in [("CameraParallax","parallax",40.0), ("HUDParallax","ui_parallax",40.0),
                             ("TrailDetail","trail_detail",100.0), ("VideoRenderScale","render_scale",0.01)]:
    if raw.hasKey(key) and raw[key].kind in {JInt,JFloat}:
      result[dest] = %(raw.setting(key,0,-1000,1000)*scale)
  let fade = raw.setting("FadeIn",0.5,0,200)
  result["fade_length"] = %(if fade > 1: fade / raw.setting("ApproachDistance",40,1,200) else: fade)

proc findPalette(folder, id: string, depth: int, budget: var int): string =
  if depth > 5 or not acceptable(folder) or not dirExists(folder): return
  for kind, child in walkDir(folder):
    dec budget
    if budget < 0: return
    if kind == pcDir:
      result = findPalette(child, id, depth+1, budget)
      if result.len != 0: return
    elif kind == pcFile:
      let name = child.extractFilename.toLowerAscii
      if name.splitFile.ext notin [".txt",".hex",".colorset",".palette"]: continue
      # Legacy Godot used this filename digest as the colorset identifier.
      if id == name or id == name.splitFile.name or
          (id.startsWith("custom_") and id == "custom_" & getMD5(name)):
        return child

proc importPalette(p: var Profile, src: Snapshot, key: string) =
  if key.len notin 1..4096: return
  var base = src.folder
  if src.kind == rewrite and base.extractFilename.toLowerAscii == "data":
    base = base.parentDir
  try:
    var budget = 4096
    let path = if key == "colorsfile": base/"colors.txt"
               else: findPalette(base/"colorsets",key.toLowerAscii,0,budget)
    if path.len > 0: p.customPair = loadColors(path).values
    elif key.startsWith("#") or ',' in key: p.customPair = parseColors(key).values
    else: return
    p.palette = customPalette
  except CatchableError: discard

proc flatFavorites(folder: string, songs: openArray[Song]): seq[string] =
  if songs.len == 0: return
  var requested: HashSet[string]
  try:
    var text = boundedRead(folder/"favorites.txt", 4*MiB)
    text.removePrefix("\xEF\xBB\xBF")
    for line in text.splitLines:
      let id = line.strip
      if id.len in 1..4096: requested.incl id
      if requested.len >= maxFavorites: break
  except CatchableError: return
  var matched: Table[string,string]
  for song in songs:
    if song.id notin requested or song.fingerprint.len != 64: continue
    if song.id in matched and matched[song.id] != song.fingerprint:
      matched[song.id] = ""
    else: matched[song.id] = song.fingerprint
  var seen: HashSet[string]
  for song in songs:
    let fp = matched.getOrDefault(song.id)
    if fp.len != 0 and not seen.containsOrIncl(fp): result.add fp

proc migrate*(sourceDir: string, songs: openArray[Song] = []): Profile =
  ## Read one selected settings document. A folder chooses the active file
  ## first. No Sylphia save or source file is modified here.
  let available = discover(sourceDir, 1)
  if available.len == 0: raise newException(ValueError, "No supported settings found")
  let src = snapshot(available[0].path)
  let raw = src.values
  let v = case src.kind
    of rewrite: raw
    of nightly, ssp: flatSettings(raw)
    of phoenix: phoenixSettings(raw)
  var name = src.name
  if name.len == 0:
    name = if src.kind == rewrite: displayName(src.folder, v{"selected_profile_id"}.getStr())
           else: editions[ord(src.kind)]
  result = fromNormalized(v, name)
  if src.kind == rewrite:
    result.favorites = resolveFavorites(src.folder, songs)
  else:
    let defaults = fresh()
    result.menu = defaults.menu
    if not v.hasKey("music_volume_db"): result.music = defaults.music
    if not v.hasKey("effects_volume_db"): result.effects = defaults.effects
    if not v.hasKey("cursor_scale"): result.cursorScale = defaults.cursorScale
    if not v.hasKey("auto_preview_song"): result.autoPreview = defaults.autoPreview
    result.favorites = flatFavorites(src.folder, songs)
    if src.kind == phoenix:
      result.master = round(raw.setting("VolumeMaster",defaults.master.float,0,100)).int
      result.music = round(raw.setting("VolumeMusic",defaults.music.float,0,100)).int
      result.effects = round(raw.setting("VolumeSFX",defaults.effects.float,0,100)).int
      result.showFps = raw{"DisplayFPS"}.getBool
      if raw.hasKey("FPS") or raw.hasKey("UnlockFPS"): result.vsync = false
  result.importPalette(src, v{"selected_color_set"}.getStr)
  require(result.valid())
