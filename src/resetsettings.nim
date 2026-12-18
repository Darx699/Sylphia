## Only settings in the selected tab are reset. Imported assets, custom colour
## sets, scores, favourites and profile identity belong to the player.
proc restoreTab(index: int) =
  if index notin 0..<profileTab: return
  let defaults = fresh()
  case index
  of 0:
    pref.language = defaults.language
    pref.uiScale = defaults.uiScale
    pref.adaptiveUi = defaults.adaptiveUi
    pref.replayBadges = defaults.replayBadges
    pref.fullscreen = defaults.fullscreen
    pref.borderless = defaults.borderless
    pref.reduced = defaults.reduced
    pref.vsync = defaults.vsync
    pref.targetFps = defaults.targetFps
    pref.renderScale = defaults.renderScale
    pref.showFps = defaults.showFps
    pref.discord = defaults.discord
    pref.online = defaults.online
    pref.disableIntro = defaults.disableIntro
    pref.recordReplays = defaults.recordReplays
    pref.replayMode = defaults.replayMode
    pref.replayLimit = defaults.replayLimit
  of 1:
    pref.rules = defaults.rules
    pref.autoRetry = defaults.autoRetry
    pref.noPause = defaults.noPause
    pref.fov = defaults.fov
    pref.cameraMode = defaults.cameraMode
    pref.cameraUnlocked = defaults.cameraUnlocked
    pref.parallax = defaults.parallax
    pref.edgeDrift = defaults.edgeDrift
  of 2:
    pref.approach = defaults.approach
    pref.spawnDistance = defaults.spawnDistance
    pref.fadeLength = defaults.fadeLength
    pref.noteScale = defaults.noteScale
    pref.mesh = defaults.mesh
    pref.palette = defaults.palette
    pref.noteOpacity = defaults.noteOpacity
    pref.pushback = defaults.pushback
    pref.spawnEffect = defaults.spawnEffect
    pref.halfGhost = defaults.halfGhost
    pref.ghostStrength = defaults.ghostStrength
    pref.angledNotes = defaults.angledNotes
    pref.spinX = defaults.spinX
    pref.spinY = defaults.spinY
    pref.spinZ = defaults.spinZ
    pref.showHit = defaults.showHit
    pref.hitAtCursor = defaults.hitAtCursor
    pref.hitEffect = defaults.hitEffect
    pref.showMiss = defaults.showMiss
    pref.missEffect = defaults.missEffect
  of 3:
    pref.world = defaults.world
    pref.worldId = defaults.worldId
    pref.grid = defaults.grid
    pref.border = defaults.border
    pref.guides = defaults.guides
    pref.followGuides = defaults.followGuides
    pref.rainbowGrid = defaults.rainbowGrid
    pref.gridParallax = defaults.gridParallax
    pref.uiParallax = defaults.uiParallax
    pref.simpleHud = defaults.simpleHud
    pref.farHud = defaults.farHud
    pref.rainbowHud = defaults.rainbowHud
    pref.showConfig = defaults.showConfig
    pref.trueCombo = defaults.trueCombo
    pref.showHp = defaults.showHp
    pref.showTimer = defaults.showTimer
    pref.showAccuracy = defaults.showAccuracy
    pref.showGrade = defaults.showGrade
    pref.showLeft = defaults.showLeft
    pref.showRight = defaults.showRight
  of 4:
    pref.cursorScale = defaults.cursorScale
    pref.showCursor = defaults.showCursor
    pref.cursorColor = defaults.cursorColor
    pref.cursorMode = defaults.cursorMode
    pref.trail = defaults.trail
    pref.sensitivity = defaults.sensitivity
    pref.absolute = defaults.absolute
    pref.tablet = defaults.tablet
    pref.lockMouse = defaults.lockMouse
    pref.absoluteScale = defaults.absoluteScale
    pref.trailTime = defaults.trailTime
    pref.trailDetail = defaults.trailDetail
    pref.smartTrail = defaults.smartTrail
    pref.trailScale = defaults.trailScale
    pref.trailOpacity = defaults.trailOpacity
    pref.trailAlpha = defaults.trailAlpha
    pref.trailSize = defaults.trailSize
    pref.cursorSpin = defaults.cursorSpin
    pref.faceVelocity = defaults.faceVelocity
    pref.invertMouse = defaults.invertMouse
  of 5:
    pref.master = defaults.master
    pref.music = defaults.music
    pref.effects = defaults.effects
    pref.offset = defaults.offset
    pref.menu = defaults.menu
    pref.autoPreview = defaults.autoPreview
    pref.hitSound = defaults.hitSound
    pref.missSound = defaults.missSound
    pref.audioOutput = defaults.audioOutput
  else: return
  if index == 3: refreshWorld()
  if index == 0: setMode()
  if index == 5:
    applyAudio()
    setGain(if previewing: pref.menu else: pref.music)
  if index == 1: tellPeer()
  dirty()
  resetTab = -1
