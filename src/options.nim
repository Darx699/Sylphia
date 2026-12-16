## Advanced rows use the same zero-based IDs and +/- actions as the main settings.
## Included by client.nim after pref and before controls.
const
  settingsTabs = ["General", "Gameplay", "Notes", "Visuals", "Cursor", "Audio", "Profiles"]
  profileTab = settingsTabs.high
  settingsPerPage = 10
  # IDs stay stable for saved controls and keyboard shortcuts.
  rows = [
    @[95,6, 96,103, 5,35, 32,33, 34,97, 45,98, 88,102, 89,90, 39],
    @[8,11, 9,10, 12,7, 13,14, 15,20, 16,17, 18,19, 36,37, 38,29, 63],
    @[23,25, 48,49, 21,30, 50,100, 56,101, 54,55, 51,52, 53,60, 58,93, 59,94],
    @[24,28, 26,57, 31,62, 82,80, 61,81, 72,75, 73,76, 74,83, 77,79, 78],
    @[22,3, 69,4, 85,99, 86,47, 27,84, 66,91, 67,92, 68,70, 64,71, 65,87],
    @[40,41, 0,44, 1,42, 2,43]]
  extraNames = [
    ["VSync", "Frame limit", "Render scale", "Borderless", "Field of view", "Camera mode", "Unlock camera", "Skip intro"],
    ["Master volume", "Preview volume", "Hit sound", "Miss sound", "Auto preview", "Online access", "Practice start", "Lock mouse"],
    ["Spawn distance", "Fade length", "Note opacity", "Spin X", "Spin Y", "Spin Z", "Note pushback", "Spawn effect"],
    ["Half ghost", "Guide follow", "Hit effect", "Miss effect", "Hit at cursor", "Grid parallax", "UI parallax", "Edge drift"],
    ["Trail taper", "Trail fade", "Trail duration", "Trail detail", "Smart trail", "Show cursor", "Cursor spin", "Face movement"],
    ["True combo", "Energy bar", "Timer", "Left panel", "Right panel", "Accuracy", "Letter grade", "Show configuration"],
    ["Simple HUD", "Far HUD", "Rainbow grid", "Rainbow HUD", "Absolute scale", "Cursor colour", "Colour mode", "Invert mouse"],
    ["Record replays", "Recording rate", "Sample limit", "Trail opacity", "Trail size", "Hit style", "Miss style", "Language"]]
  cursorSwatches = [0xFFFFFF, 0x82F3DF, 0x93BDFF, 0xB3A4FF, 0xFF92BD, 0xFF6161, 0xFFBF55, 0xD4FF82]
  cursorLabels = ["White", "Mint", "Sky", "Iris", "Pink", "Red", "Amber", "Lime"]
  frameCaps = [0, 30, 60, 75, 90, 120, 144, 165, 180, 200, 240, 300, 360, 480, 500, 720, 1000]
  effectLabels = ["Ring", "Burst", "Square"]
  settingLeft = 60.0
  settingTop = 237.0
  settingStride = 578.0
  settingWidth = 564.0
  settingHeight = 58.0
  settingStep = 67.0

var visibleSettings: seq[int]

proc settingPosition(i: int): tuple[x, y: float] =
  (settingLeft + float(i mod 2)*settingStride, settingTop + float(i div 2)*settingStep)

proc hoveredSetting(x, y: float): int =
  for i, id in visibleSettings:
    let p = settingPosition(i)
    if x in p.x..p.x+settingWidth and y in p.y..p.y+settingHeight: return id
  -1

func extraName(id: int): string =
  if id == 31: return "Show border"
  if id in 32 .. 95: return extraNames[id div 8 - 4][id mod 8]
  if id in 96 .. 100: return ["UI scale", "Show FPS", "Discord presence", "Tablet mode", "Angled notes"][id - 96]
  if id in 101 .. 103: return ["Half ghost strength", "Replay mod badges", "Adaptive UI"][id - 101]

proc extraValue(id: int): string =
  template onOff(b: bool): string = (if b: "On" else: "Off")
  template percent(v: float): string = $round(100.0*v).int & "%"
  template decimal(v: float): string = v.formatFloat(ffDecimal, 2)
  case id
  of 31: onOff(pref.border)
  of 32: onOff(pref.vsync)
  of 33: (if pref.targetFps == 0: "Uncapped" else: $pref.targetFps & " fps")
  of 34: percent(pref.renderScale)
  of 35: onOff(pref.borderless)
  of 36: $pref.fov.int & "°"
  of 37: ["Fixed", "Half lock", "Full lock", "Reverse lock"][pref.cameraMode]
  of 38: onOff(pref.cameraUnlocked)
  of 39: onOff(pref.disableIntro)
  of 40: $pref.master & "%"
  of 41: $pref.menu & "%"
  of 42: onOff(pref.hitSound)
  of 43: onOff(pref.missSound)
  of 44: onOff(pref.autoPreview)
  of 45: onOff(pref.online)
  of 46:
    if pref.practiceMs == 0: "Off"
    else: $(pref.practiceMs div 60_000) & ":" & align($(pref.practiceMs div 1000 mod 60), 2, '0')
  of 47: onOff(pref.lockMouse)
  of 48: decimal(pref.spawnDistance)
  of 49: percent(pref.fadeLength)
  of 50: percent(pref.noteOpacity)
  of 51: $pref.spinX.int & "°/s"
  of 52: $pref.spinY.int & "°/s"
  of 53: $pref.spinZ.int & "°/s"
  of 54: onOff(pref.pushback)
  of 55: onOff(pref.spawnEffect)
  of 56: onOff(pref.halfGhost)
  of 57: onOff(pref.followGuides)
  of 58: onOff(pref.showHit)
  of 59: onOff(pref.showMiss)
  of 60: onOff(pref.hitAtCursor)
  of 61: decimal(pref.gridParallax)
  of 62: decimal(pref.uiParallax)
  of 63: decimal(pref.edgeDrift)
  of 64: onOff(pref.trailScale)
  of 65: onOff(pref.trailOpacity)
  of 66: $round(1000*pref.trailTime).int & " ms"
  of 67: $pref.trailDetail
  of 68: onOff(pref.smartTrail)
  of 69: onOff(pref.showCursor)
  of 70: $pref.cursorSpin.int & "°/s"
  of 71: onOff(pref.faceVelocity)
  of 72: onOff(pref.trueCombo)
  of 73: onOff(pref.showHp)
  of 74: onOff(pref.showTimer)
  of 75: onOff(pref.showLeft)
  of 76: onOff(pref.showRight)
  of 77: onOff(pref.showAccuracy)
  of 78: onOff(pref.showGrade)
  of 79: onOff(pref.showConfig)
  of 80: onOff(pref.simpleHud)
  of 81: onOff(pref.farHud)
  of 82: onOff(pref.rainbowGrid)
  of 83: onOff(pref.rainbowHud)
  of 84: decimal(pref.absoluteScale) & "x"
  of 85:
    let i = cursorSwatches.find(pref.cursorColor)
    if i < 0: "#" & toHex(pref.cursorColor, 6) else: cursorLabels[i]
  of 86: ["Fixed", "Rainbow", "Note", "Combo"][pref.cursorMode]
  of 87: onOff(pref.invertMouse)
  of 88: onOff(pref.recordReplays)
  of 89: ["240 Hz", "120 Hz", "60 Hz"][pref.replayMode]
  of 90: (if pref.replayLimit == 0: "Auto" else: $pref.replayLimit)
  of 91: percent(pref.trailAlpha)
  of 92: percent(pref.trailSize)
  of 93: effectLabels[pref.hitEffect]
  of 94: effectLabels[pref.missEffect]
  of 95: ["English", "Français", "Español"][pref.language]
  of 96: percent(pref.uiScale)
  of 97: onOff(pref.showFps)
  of 98: onOff(pref.discord)
  of 99: onOff(pref.tablet)
  of 100: onOff(pref.angledNotes)
  of 101: percent(pref.ghostStrength)
  of 102: onOff(pref.replayBadges)
  of 103: onOff(pref.adaptiveUi)
  else: ""

proc adjustExtra(id, step: int): bool =
  template flip(field: untyped) = field = not field
  template rotate(field: untyped, length: int) = field = (field + step + length) mod length
  template change(field: untyped, incBy, low, high: float) =
    field = clamp(round((field + incBy * step.float) * 1_000_000) / 1_000_000, low, high)
  case id
  of 31: flip(pref.border)
  of 32: flip(pref.vsync)
  of 33:
    var i = 0
    if step > 0:
      while i < frameCaps.high and frameCaps[i] <= pref.targetFps: inc i
      if pref.targetFps == frameCaps[^1]: i = 0
    else:
      i = frameCaps.high
      while i > 0 and frameCaps[i] >= pref.targetFps: dec i
      if pref.targetFps == 0: i = frameCaps.high
    pref.targetFps = frameCaps[i]
  of 34: change(pref.renderScale, 0.05, 0.25, 2)
  of 35:
    flip(pref.borderless)
    if pref.borderless: pref.fullscreen = true
  of 36: change(pref.fov, 1, 30, 150)
  of 37: rotate(pref.cameraMode, reverseLock+1)
  of 38: flip(pref.cameraUnlocked)
  of 39: flip(pref.disableIntro)
  of 40: pref.master = clamp(pref.master + step*5, 0, 100)
  of 41: pref.menu = clamp(pref.menu + step*5, 0, 100)
  of 42: flip(pref.hitSound)
  of 43: flip(pref.missSound)
  of 44: flip(pref.autoPreview)
  of 45: flip(pref.online)
  of 46: pref.practiceMs = clamp(pref.practiceMs + step*5000, 0, 86_400_000)
  of 47: flip(pref.lockMouse)
  of 48: change(pref.spawnDistance, 1, 1, 200)
  of 49: change(pref.fadeLength, 0.05, 0, 1)
  of 50: change(pref.noteOpacity, 0.05, 0, 1)
  of 51: change(pref.spinX, 30, -3600, 3600)
  of 52: change(pref.spinY, 30, -3600, 3600)
  of 53: change(pref.spinZ, 30, -3600, 3600)
  of 54: flip(pref.pushback)
  of 55: flip(pref.spawnEffect)
  of 56: flip(pref.halfGhost)
  of 57: flip(pref.followGuides)
  of 58: flip(pref.showHit)
  of 59: flip(pref.showMiss)
  of 60: flip(pref.hitAtCursor)
  of 61: change(pref.gridParallax, 0.5, 0, 50)
  of 62: change(pref.uiParallax, 0.5, 0, 50)
  of 63: change(pref.edgeDrift, 0.05, 0, 10)
  of 64: flip(pref.trailScale)
  of 65: flip(pref.trailOpacity)
  of 66: change(pref.trailTime, (if pref.trailTime > 0.5 or (pref.trailTime == 0.5 and step > 0): 0.1 else: 0.01), 0, 10)
  of 67: pref.trailDetail = clamp(pref.trailDetail + step, 1, 256)
  of 68: flip(pref.smartTrail)
  of 69: flip(pref.showCursor)
  of 70: change(pref.cursorSpin, 30, -3600, 3600)
  of 71: flip(pref.faceVelocity)
  of 72: flip(pref.trueCombo)
  of 73: flip(pref.showHp)
  of 74: flip(pref.showTimer)
  of 75: flip(pref.showLeft)
  of 76: flip(pref.showRight)
  of 77: flip(pref.showAccuracy)
  of 78: flip(pref.showGrade)
  of 79: flip(pref.showConfig)
  of 80: flip(pref.simpleHud)
  of 81: flip(pref.farHud)
  of 82: flip(pref.rainbowGrid)
  of 83: flip(pref.rainbowHud)
  of 84: change(pref.absoluteScale, 0.05, 0.05, 10)
  of 85:
    let i = cursorSwatches.find(pref.cursorColor)
    let n = cursorSwatches.len
    pref.cursorColor = cursorSwatches[(max(0, i) + step + n) mod n]
  of 86: rotate(pref.cursorMode, 4)
  of 87: flip(pref.invertMouse)
  of 88: flip(pref.recordReplays)
  of 89: rotate(pref.replayMode, 3)
  of 90: pref.replayLimit = clamp(pref.replayLimit + step*1000, 0, 100_000)
  of 91: change(pref.trailAlpha, 0.05, 0, 1)
  of 92: change(pref.trailSize, 0.05, 0.05, 3)
  of 93: rotate(pref.hitEffect, 3)
  of 94: rotate(pref.missEffect, 3)
  of 95: rotate(pref.language, 3)
  of 96: change(pref.uiScale, 0.05, 0.75, 1.35)
  of 97: flip(pref.showFps)
  of 98: flip(pref.discord)
  of 99: flip(pref.tablet)
  of 100: flip(pref.angledNotes)
  of 101: change(pref.ghostStrength, 0.05, 0, 1)
  of 102: flip(pref.replayBadges)
  of 103: flip(pref.adaptiveUi)
  else: return false
  true
