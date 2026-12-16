## Persistent state separated from chart loading and the renderer.
import std/[json, jsonutils, os, strutils, tables]
import rhythm

const
  paletteNames* = ["Glacier", "Candy", "Solar", "Custom"]
  builtInPairs* = [@[0x82f3df, 0xb3a4ff], @[0xff92bd, 0x90d9ff], @[0xffbf55, 0x70e2ff]]
  maxPaletteColors* = 4096
  customPalette* = builtInPairs.len
  reverseLock* = 3

type
  Best* = object
    score*, hits*, misses*, pauses*, combo*, stars*: int
    passed*: bool
    grade*: string
  Profile* = object
    name*, worldId*, audioOutput*: string
    rules*: Rules
    sensitivity*, approach*, parallax*, cursorScale*, noteScale*: float
    offset*, music*, effects*, world*, palette*, mesh*: int
    customPair*: seq[int]  ## Keep the original JSON key so existing two-colour sets load unchanged.
    trail*, guides*, grid*, reduced*, absolute*, fullscreen*, autoRetry*, noPause*: bool
    border*, vsync*, borderless*, cameraUnlocked*, disableIntro*: bool
    targetFps*, cameraMode*: int
    renderScale*, fov*: float
    uiScale*, ghostStrength*: float
    replayBadges*, adaptiveUi*: bool
    showFps*, discord*, tablet*: bool
    master*, menu*, practiceMs*: int
    hitSound*, missSound*, autoPreview*, online*, lockMouse*: bool
    spawnDistance*, fadeLength*, noteOpacity*, spinX*, spinY*, spinZ*: float
    pushback*, spawnEffect*, halfGhost*, followGuides*, angledNotes*: bool
    showHit*, showMiss*, hitAtCursor*: bool
    gridParallax*, uiParallax*, edgeDrift*: float
    trailScale*, trailOpacity*, smartTrail*, showCursor*, faceVelocity*: bool
    trailTime*, cursorSpin*, trailAlpha*, trailSize*: float
    trailDetail*, cursorColor*, cursorMode*: int
    trueCombo*, showHp*, showTimer*, showLeft*, showRight*, showAccuracy*, showGrade*, showConfig*: bool
    simpleHud*, farHud*, rainbowGrid*, rainbowHud*, invertMouse*: bool
    absoluteScale*: float
    recordReplays*: bool
    replayMode*, replayLimit*, hitEffect*, missEffect*, language*: int
    favorites*: seq[string]
    bests*: Table[string, Best]
  SaveData* = object
    version*, selected*: int
    profiles*: seq[Profile]

func fresh*(name = "Player"): Profile =
  Profile(name: name, customPair: builtInPairs[0], rules: defaultRules(), sensitivity: 0.5, approach: 40,
    parallax: 6.5, cursorScale: 0.83, noteScale: 1, music: 65, effects: 45, world: 3,
    border: true, vsync: true, renderScale: 1, fov: 70, cameraMode: 1, uiScale: 1, discord: true,
    ghostStrength: 0.6, replayBadges: true, adaptiveUi: true,
    master: 100, menu: 40, autoPreview: true, hitSound: true, missSound: true, online: true, lockMouse: true,
    spawnDistance: 40, fadeLength: 0.5, noteOpacity: 1, pushback: true, hitAtCursor: true, angledNotes: true,
    trail: true, trailScale: true, trailOpacity: true, trailTime: 0.07, trailDetail: 10,
    smartTrail: true, trailAlpha: 0.8, trailSize: 1, showCursor: true, cursorColor: 0xFFFFFF,
    trueCombo: true, showHp: true, showTimer: true, showLeft: true, showRight: true,
    showAccuracy: true, showGrade: true, showConfig: true, farHud: true, absoluteScale: 1,
    recordReplays: true, replayMode: 1)

func noteColors*(p: Profile): seq[int] =
  if p.palette == customPalette: p.customPair else: builtInPairs[p.palette]

func validPalette*(colors: openArray[int]): bool =
  if colors.len notin 1..maxPaletteColors: return false
  for color in colors:
    if color notin 0..0xFFFFFF: return false
  true

func cameraFactor*(p: Profile, edge: float): float =
  if p.reduced or p.cameraMode == 0: return 0
  if p.cameraMode == 2: return 1.0
  let amount = 0.025*p.parallax + edge*p.edgeDrift*0.03
  let gain = if p.cameraUnlocked: amount else: min(amount, 0.94)
  if p.cameraMode == reverseLock: -gain else: gain

func valid*(p: Profile): bool =
  p.name.len in 1..64 and p.rules.valid and p.sensitivity in 0.01..10.0 and
    p.approach in 0.05..120.0 and p.parallax in 0.0..50.0 and p.music in 0..100 and
    p.effects in 0..100 and p.offset in -2000..2000 and p.world in 0..259 and
    p.mesh in 0..2 and p.rules.scoringVersion == 3 and p.palette in 0..customPalette and
    validPalette(p.customPair) and
    p.cursorScale in 0.05..10.0 and p.noteScale in 0.05..10.0 and
    p.targetFps in 0..1000 and p.renderScale in 0.25..2.0 and p.fov in 30.0..150.0 and
    p.uiScale in 0.75..1.35 and p.ghostStrength in 0.0..1.0 and
    p.cameraMode in 0..reverseLock and p.audioOutput.len <= 1024 and p.master in 0..100 and p.menu in 0..100 and
    p.practiceMs in 0..86_400_000 and p.spawnDistance in 1.0..200.0 and
    p.fadeLength in 0.0..1.0 and p.noteOpacity in 0.0..1.0 and
    p.spinX in -3600.0..3600.0 and p.spinY in -3600.0..3600.0 and p.spinZ in -3600.0..3600.0 and
    p.gridParallax in 0.0..50.0 and p.uiParallax in 0.0..50.0 and p.edgeDrift in 0.0..10.0 and
    p.trailTime in 0.0..10.0 and p.trailDetail in 1..256 and p.cursorSpin in -3600.0..3600.0 and
    p.absoluteScale in 0.05..10.0 and p.cursorColor in 0..0xFFFFFF and p.cursorMode in 0..3 and
    p.replayMode in 0..2 and p.replayLimit in 0..100_000 and p.trailAlpha in 0.0..1.0 and
    p.trailSize in 0.05..3.0 and p.hitEffect in 0..2 and p.missEffect in 0..2 and p.language in 0..2

proc readProfiles(path: string): SaveData =
  let root = parseFile(path)
  if root.kind != JObject or not root.hasKey("profiles") or root["profiles"].kind != JArray:
    raise newException(ValueError, "Invalid profile list")
  let defaults = fresh().toJson
  for p in root["profiles"].items:
    if p.kind != JObject or not p.hasKey("rules") or p["rules"].kind != JObject:
      raise newException(ValueError, "Invalid profile rules")
    if not p.hasKey("mesh"):
      p["mesh"] = %0
      p["world"] = %3
      p["grid"] = %false
      p["guides"] = %false
    # Keep every explicit choice, including an opt-out from the new trail.
    for key, value in defaults:
      if not p.hasKey(key): p[key] = value
    # Older completed runs have the full note count. An abandoned or failed
    # attempt only recorded the notes seen, so its original rating is unknown.
    if p["bests"].kind == JObject:
      for key, entry in p["bests"]:
        if entry.kind != JObject or entry.hasKey("stars"): continue
        let hits = entry{"hits"}.getInt
        let misses = entry{"misses"}.getInt
        var earned = -1
        if entry{"passed"}.getBool and hits in 0..100_000_000 and misses in 0..100_000_000 and hits+misses > 0:
          if misses > 0: earned = min(6, hits * 100 div ((hits+misses) * 15))
          elif entry{"pauses"}.getInt == 0 or ";scoring:" in key: earned = 7
        entry["stars"] = %earned
    # Old scores retain their exact historical keys. New play always starts
    # with current scoring, even when upgrading a profile saved under a 4× cap.
    for key in ["legacyScoring", "fourXScoring"]:
      if not p["rules"].hasKey(key): p["rules"][key] = %false
  root.jsonTo(SaveData)

proc loadData*(path: string): SaveData =
  for source in [path, path & ".bak"]:
    try:
      if not fileExists(source) or getFileSize(source) > 32*1024*1024: continue
      let data = readProfiles(source)
      if data.version != 1 or data.selected notin 0..<data.profiles.len: continue
      var ok = true
      for p in data.profiles:
        if not p.valid: ok = false
      if ok: return data
    except CatchableError: discard
  SaveData(version: 1, profiles: @[fresh()])

proc writeData*(data: SaveData, path: string) =
  if data.version != 1 or data.selected notin 0..<data.profiles.len:
    raise newException(ValueError, "Invalid profile selection")
  for p in data.profiles:
    if not p.valid: raise newException(ValueError, "Invalid profile settings")
  let tmp = path & ".tmp"
  writeFile(tmp, $data.toJson)
  if parseFile(tmp).jsonTo(SaveData) != data:
    raise newException(IOError, "Settings validation failed")
  if fileExists(path):
    try:
      let old = readProfiles(path)
      if old.version == 1 and old.selected in 0..<old.profiles.len and old.profiles[old.selected].valid:
        copyFile(path, path & ".bak")
    except CatchableError: discard
  moveFile(tmp, path)

func bestKey*(fingerprint: string, rules: Rules): string =
  fingerprint & "/" & rules.rulesKey

proc updateBest*(p: var Profile, fingerprint: string, s: Session): bool =
  if not s.done: return false
  let key = bestKey(fingerprint, s.rules)
  let entry = Best(score: s.score, hits: s.hits, misses: s.misses, pauses: s.pauses,
    combo: s.maxCombo, passed: not s.failed, grade: s.grade, stars: s.stars)
  if key in p.bests:
    let old = p.bests[key]
    template rank(a: Best): untyped =
      (a.passed, a.score, a.hits, a.combo, -a.misses, -a.pauses)
    if rank(entry) <= rank(old): return false
  p.bests[key] = entry
  true

proc toggleFavorite*(p: var Profile, fp: string) =
  let i = p.favorites.find(fp)
  if i < 0: p.favorites.add fp
  else: p.favorites.delete(i)
