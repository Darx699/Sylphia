## The camera projects the user's actual OBJ rings. The cursor and optional
## grid use the same vertical FOV at the hit plane (z=0).
import notevisuals
const
  cameraZ = 3.75
  meshFiles = ["thinnersquirclemesh", "squircle", "square"]
var
  camera, instances, renderer, backdrop, noteEnvironment: Gd
  meshes: array[3, Gd]
  activeMesh = -1
  capacity = 64
  inSong: bool
  noteAngles: seq[float32]
  visibleRings: seq[int]
  noteRows: seq[array[16,float32]]
  sparseFrames: int
  tail, taper, ramp: Gd
  ribbonPath: seq[Point]
  vertices: seq[Vec]
  frameStats: tuple[last, worst, update, worstUpdate: float, frames, slow, stalled,
    rings, trail, worstRings, worstTrail: int]

proc saveFrameStats() =
  # Only when the FPS overlay is enabled. No account, machine, cursor or map
  # identifiers. Replace one summary after play, never write mid-song.
  if frameStats.frames == 0: return
  let stats = frameStats
  reset frameStats
  let folder = userDir/"logs"
  let file = folder/"sylphia-frames.txt"
  try:
    if symlinkExists(folder) or symlinkExists(file): return
    createDir(folder)
    writeFile(file, "Gameplay frame intervals " & $stats.frames &
      "\nOver 33 ms " & $stats.slow & "\nOver 50 ms " & $stats.stalled &
      "\nLongest interval (ms) " & stats.worst.fmt(2) &
      "\nNote and trail CPU time at longest interval (ms) " & stats.worstUpdate.fmt(2) &
      "\nVisible notes " & $stats.worstRings & "\nTrail vertices " & $stats.worstTrail &
      "\nViewport " & $int(viewW) & " x " & $int(viewH) & "\n")
  except CatchableError: discard

proc measureFrame(start: float, rings: int) =
  if page != playing or outro or game.timeUs < 0 or resumeIn > 0 or practiceLead > 0:
    frameStats.last = 0
    return
  if frameStats.last > 0:
    let ms = (start-frameStats.last)*1000
    inc frameStats.frames
    if ms > 33: inc frameStats.slow
    if ms > 50: inc frameStats.stalled
    if ms > frameStats.worst:
      frameStats.worst = ms
      frameStats.worstUpdate = frameStats.update
      frameStats.worstRings = frameStats.rings
      frameStats.worstTrail = frameStats.trail
  frameStats.last = start
  frameStats.update = (tickSeconds()-start)*1000
  frameStats.rings = rings
  frameStats.trail = if pref.showCursor and pref.trail and not pref.reduced: ribbonPath.len else: 0

proc initNotes(root: Gd) =
  for i, name in meshFiles:
    meshes[i] = loadResource("res://meshes/" & name & ".obj")
    if meshes[i].kind == 0: raise newException(IOError, "Cannot load note mesh " & name)
  noteEnvironment = create("Environment")
  noteEnvironment.call("set_background", 3) # BG_CANVAS, only layer -1 is behind the 3D world
  noteEnvironment.call("set_canvas_max_layer", -1)
  # The viewport determines canvas order from the scenario environment.
  let world = create("WorldEnvironment")
  world.call("set_environment", noteEnvironment)
  root.call("add_child", world)
  camera = create("Camera3D")
  camera.call("set_perspective", 70.0, 0.05, 60.0)
  root.call("add_child", camera)
  camera.call("set_current", true)
  backdrop = create("TextureRect")
  backdrop.call("set_expand_mode", 1)
  backdrop.call("set_stretch_mode",6)
  backdrop.call("set_size", vec(1280, 720))
  backdrop.call("set_mouse_filter", 2)
  backdrop.call("set_modulate", rgb(0xffffff, 0.24))
  backdrop.call("hide")
  backgroundLayer.call("add_child", backdrop)
  let material = create("ShaderMaterial")
  material.call("set_shader", loadResource("res://art/notes.gdshader"))
  instances = create("MultiMesh")
  instances.call("set_transform_format", 1)
  instances.call("set_use_colors", true)
  instances.call("set_instance_count", capacity)
  instances.call("set_visible_instance_count", 0)
  renderer = create("MultiMeshInstance3D")
  renderer.call("set_multimesh", instances)
  renderer.call("set_material_override", material)
  renderer.call("set_cast_shadows_setting", 0)
  renderer.call("hide")
  root.call("add_child", renderer)
  tail = create("Line2D")
  tail.call("set_antialiased",true)
  tail.call("set_joint_mode",2) # round sharp reversals instead of forming spikes
  tail.call("set_end_cap_mode",2)
  tail.call("set_round_precision",6)
  tail.call("set_z_index",-1)
  tail.call("set_default_color", rgb(0xffffff))
  taper = create("Curve")
  taper.call("add_point",vec(0,0.015))
  taper.call("add_point",vec(1,1))
  ramp = create("Gradient")
  ramp.call("set_color",0,rgb(0xffffff,0))
  ramp.call("set_color",1,rgb(0xffffff))
  tail.call("hide")
  root.call("add_child",tail)

proc freeNotes() =
  saveFrameStats()
  reset noteRows
  reset tail
  reset taper
  reset ramp
  reset meshes
  reset noteEnvironment
  reset camera
  reset renderer
  reset instances
  reset backdrop

proc cameraAngle():float = 360/PI*arctan(tan(pref.fov*PI/360)*viewH/720)
include layout

proc parallax(): float =
  let reach = max(abs(cx-1),abs(cy-1))
  result = pref.cameraFactor(clamp(reach-0.85,0.0,1.0))
  if result < 0 and reach > 0:
    # Reverse motion adds to outward cursor travel. Limit the displacement
    # at the viewport margin, without changing judgment coordinates.
    let margin = min(viewW,viewH)*0.5-15*pref.cursorScale-3
    let spare = max(0.0,margin/fieldUnit()/reach-1)
    result = max(result,-spare)

func cycle(t:float): Ink =
  result = rgb(0xffffff)
  result.r = float32(0.7+0.3*cos(t))
  result.g = float32(0.7+0.3*cos(t-2*PI/3))
  result.b = float32(0.7+0.3*cos(t+2*PI/3))

proc cursorTint(): Ink =
  case pref.cursorMode
  of 1: cycle(time*2.7)
  of 2:
    let colors = noteColors(pref)
    rgb(colors[game.first mod colors.len])
  of 3:
    let cap = if game.rules.legacyScoring: 8 elif game.rules.fourXScoring: 4 else: MaxLevel
    [white,mint,lilac,yellow][clamp((game.level-1)*3 div (cap-1),0,3)]
  else: rgb(pref.cursorColor)

proc updateRibbon() =
  if page != playing or outro or not pref.showCursor or not pref.trail or pref.reduced:
    tail.call("hide")
    return
  let unit = fieldUnit()
  let fade = path.ribbon(tickSeconds(),pref.trailTime,unit,pref.trailDetail,pref.smartTrail,ribbonPath)
  if fade <= 0 or ribbonPath.len < 2:
    tail.call("hide")
    return
  let drift = parallax()
  vertices.setLen(ribbonPath.len)
  for i,q in ribbonPath:
    vertices[i] = vec(640+(q.x-1-(cx-1)*drift)*unit,360+(q.y-1-(cy-1)*drift)*unit)
  tail.call("set_width", 26*pref.cursorScale*pref.trailSize*sqrt(fade))
  tail.call("set_modulate", cursorTint().fade(pref.trailAlpha*fade))
  tail.call("set_points", packedPoints(vertices))
  tail.call("show")

proc prepareNoteAngles() =
  noteAngles.setLen(if pref.angledNotes: game.notes.len else: 0)
  for i in 0..<noteAngles.len: noteAngles[i] = jumpAngle(game.notes,i).float32

proc updateNotes() =
  let live = page in {playing, paused}
  if live != inSong:
    inSong = live
    if not live: saveFrameStats()
    if live:
      camera.call("set_perspective",cameraAngle(),0.05,220.0)
      tail.call("set", "width_curve", if pref.trailScale: taper else: default(Gd))
      tail.call("set", "gradient", if pref.trailOpacity: ramp else: default(Gd))
    let voidMode = live and pref.world == 3
    noteEnvironment.call("set_background", if voidMode: 0 else: 3)
    backgroundLayer.call("set_visible", not voidMode)
    renderer.call("set_visible", live)
    surface.call("set_visible", not live or pref.world == 0)
    let custom = live and pref.world notin [0, 3]
    if custom: backdrop.call("set_texture", art[min(4, pref.world)])
    backdrop.call("set_visible", custom)
  if not live:
    if vertices.len > 0:
      tail.call("hide")
      vertices.setLen(0)
    return
  let start = if pref.showFps: tickSeconds() else: 0.0
  updateRibbon()
  if pref.angledNotes and noteAngles.len != game.notes.len: prepareNoteAngles()
  if activeMesh != pref.mesh:
    activeMesh = pref.mesh
    instances.call("set_mesh", meshes[activeMesh])
    echo "MESH ", meshFiles[activeMesh], " bounds=", meshes[activeMesh].call("get_aabb")
  let drift = parallax()
  camera.call("set_position", vec3((cx-1)*drift, (1-cy)*drift, cameraZ))
  let look = int64(pref.spawnDistance/pref.approach*game.rules.speed*1e6)
  # Redot sorts a MultiMesh as a single object. Submit the farthest rings
  # first so an almost transparent foreground ring never masks a stack.
  visibleRings.setLen(0)
  for i, n in game.visible(look):
    visibleRings.add i
    if visibleRings.len >= 8192: break
  let count = visibleRings.len
  # Avoid keeping a large upload after a dense section. Hysteresis keeps
  # neighbouring counts from repeatedly reallocating the same MultiMesh.
  if capacity > 64 and count <= capacity div 4: inc sparseFrames
  else: sparseFrames = 0
  if sparseFrames >= 120:
    while capacity > 64 and count <= capacity div 4: capacity = capacity div 2
    instances.call("set_instance_count", capacity)
    sparseFrames = 0
  if count > capacity:
    while capacity < count: capacity*=2
    instances.call("set_instance_count", capacity)
  noteRows.setLen(capacity)
  let colors = noteColors(pref)
  let spinning = not pref.reduced and (pref.spinX != 0 or pref.spinY != 0 or pref.spinZ != 0)
  var index = 0
  for slot in countdown(visibleRings.high,0):
    let i = visibleRings[slot]
    let n = game.notes[i]
    let z = (n.timeUs-game.timeUs).float*pref.approach/(1e6*game.rules.speed)
    if z < (if pref.pushback: -3.55 else: -0.1): continue
    let alpha = pref.noteOpacity * (if pref.halfGhost: ghostOpacity(z/pref.approach,pref.ghostStrength) else: 1.0)
    if alpha <= 0: continue
    let visibility = if pref.fadeLength == 0: 1.0 else:
      clamp((pref.spawnDistance-z)/(pref.spawnDistance*pref.fadeLength),0.0,1.0)
    var color = rgb(colors[i mod colors.len])
    let intensity = float32(0.13+visibility*0.87)
    color.r *= intensity
    color.g *= intensity
    color.b *= intensity
    color.a = float32(alpha)
    let size = pref.noteScale*0.5*(if pref.spawnEffect and not pref.reduced: min(1.0,visibility*2) else: 1.0)
    let angle = if pref.angledNotes: noteAngles[i].float else: 0.0
    let k = if spinning: z/pref.approach*PI/180 else: 0.0
    let m = noteBasis(size,pref.spinX*k,pref.spinY*k,pref.spinZ*k+angle)
    noteRows[index] = [m[0],m[1],m[2],(n.x-1).float32,
                       m[3],m[4],m[5],(1-n.y).float32,
                       m[6],m[7],m[8],(-z).float32,
                       color.r,color.g,color.b,color.a]
    inc index
  if index > 0: instances.call("set_buffer",noteBuffer(noteRows))
  instances.call("set_visible_instance_count", index)
  if pref.showFps: measureFrame(start,index)

proc replayMods(x,y:float) =
  # Use recorded rules, not the current profile's selected modifiers.
  let rules = replay.rules
  var at = x
  var yPos = y
  if abs(rules.speed-1.0) > 0.000001:
    var mark = -1
    for i,rate in speedPresets:
      if abs(rules.speed-rate) < 0.000001: mark = i
    let w = if mark >= 0: 101.0 else: 72.0
    glass(at,y,w,34,navy.fade(0.75),12)
    if mark >= 0: speedIcon(mark,at+18,y+17,23,mint)
    rawCenter(at+w-71,y+23,69,rules.speed.fmt(2) & "×",15,mint,heavy)
    at += w+6
  for item in modIcons:
    let active = case item.id
      of 12: rules.hardRock
      of 13: rules.mirrorX
      of 14: rules.mirrorY
      of 16: rules.noFail
      of 17: rules.extraEnergy
      of 18: rules.noRegen
      of 19: rules.suddenDeath
      of 20: replay.noPause
      else: false
    if active:
      if at-x > 271:
        at = x
        yPos += 40
      glass(at,yPos,34,34,navy.fade(0.75),12)
      icon(item.asset,at+17,yPos+17,23,mint)
      at += 40

proc playfield() =
  let drift = parallax()
  let unit = fieldUnit()
  let x0 = 640-(cx-1)*drift*unit
  let y0 = 360-(cy-1)*drift*unit
  let nx = x0+(cx-1)*unit
  let ny = y0+(cy-1)*unit
  let rim = (if game.rules.hardRock: 1.97 else: 1.5)*unit
  let gridTint = if pref.rainbowGrid: cycle(time*2) else: white
  let g = if pref.reduced: 0.0 else: pref.gridParallax*0.01*unit
  let gx = x0-(cx-1)*g
  let gy = y0-(cy-1)*g
  if pref.border: frame(gx-rim,gy-rim,2*rim,2*rim,gridTint.fade(0.44),1.4)
  if pref.grid:
    for s in [-rim/3,rim/3]:
      stroke(gx+s,gy-rim,gx+s,gy+rim,gridTint.fade(0.10))
      stroke(gx-rim,gy+s,gx+rim,gy+s,gridTint.fade(0.10))
  if pref.guides:
    var guides = 0
    for i, n in game.visible(int64(0.22*game.rules.speed*1e6)):
      let size = unit*pref.noteScale
      let z = max(0.0,(n.timeUs-game.timeUs).float*pref.approach/(1e6*game.rules.speed))
      let scale = if pref.followGuides: cameraZ/(cameraZ+z) else: 1.0
      frame(640+(x0-640+(n.x-1)*unit)*scale-size/2,360+(y0-360+(n.y-1)*unit)*scale-size/2,size,size,white.fade(0.14))
      inc guides
      if guides >= 3: break
  if isDuel and net != nil and not net.remoteFinished:
    ring(x0+(net.remote.x-1)*unit, y0+(net.remote.y-1)*unit, 9, peach.fade(0.58), 1.6)
  for b in bursts:
    let phase = clamp((time-b.born)/0.19,0.0,1.0)
    let c = (if b.hit: mint else: peach).fade(0.67*(1-phase))
    let bx = x0+(b.x-1)*unit
    let by = y0+(b.y-1)*unit
    let r = 16+phase*38
    case (if b.hit: pref.hitEffect else: pref.missEffect)
    of 0: ring(bx,by,r,c,2)
    of 1:
      for i in 0..7:
        let a = i.float*PI/4
        stroke(bx+r*cos(a),by+r*sin(a),bx+(r+7)*cos(a),by+(r+7)*sin(a),c,2)
    else: frame(bx-r,by-r,r*2,r*2,c,2)
  if pref.showCursor and not outro:
    let radius = 15*pref.cursorScale
    disc(nx,ny,radius,cursorTint())
    if not pref.reduced and (pref.faceVelocity or pref.cursorSpin != 0):
      let a = (if pref.faceVelocity: path.direction else: 0.0)+time*pref.cursorSpin*PI/180
      disc(nx+radius*cos(a)*0.63,ny+radius*sin(a)*0.63,radius*0.18,navy)
  let scale = pref.uiScale
  let top = 360-viewH/2
  drawSpace(scale,640,top)
  let hp = clamp(game.energy/game.maxEnergy,0.0,1.0)
  let accent = if pref.rainbowHud: cycle(time*2) else: mint
  let uiMotion = if pref.reduced: 0.0 elif pref.cameraMode == reverseLock: -pref.uiParallax else: pref.uiParallax
  let dx = (1-cx)*uiMotion*0.36
  let dy = top+(1-cy)*uiMotion*0.36
  let inset = 640-viewW/(2*scale)+(if pref.farHud: 0.0 else: 95.0)
  let left = 49+inset+dx
  let rightX = 914-inset+dx
  if pref.showLeft and not pref.simpleHud:
    rawLabel(left,60+dy,chart.song.mainTitle.short(24),25,white,heavy,335)
    if pref.showTimer:
      let speed = if pref.showConfig: "     " & game.rules.speed.fmt(2) & "x" else: ""
      label(left+1,90+dy,stamp(game.timeUs,game.rules.speed) & "  /  " &
        stamp(max(chart.song.durationUs,audioLengthUs),game.rules.speed) & speed,16,dim)
      box(left+1,108+dy,200,2,white.fade(0.12))
      box(left+1,108+dy,200*progress(),2,accent)
    elif pref.showConfig: label(left,90+dy,game.rules.speed.fmt(2) & "x",16,dim)
  if pref.showRight:
    right(rightX,63+dy,316,points(game.score),36,white)
    if not pref.simpleHud:
      var stats = if pref.showAccuracy: (if game.hits+game.misses == 0: "—" else: (100*game.accuracy).fmt(2) & "%") else: ""
      if pref.showGrade and game.hits+game.misses > 0: stats.add("     " & game.grade)
      right(rightX,93+dy,316,stats,18,accent)
      rating(rightX+137,126+dy,28,game.stars)
      box(rightX+126,148+dy,190,2,white.fade(0.11))
      box(rightX+126,148+dy,190*game.starProgress,2,if game.stars == 7: yellow else: accent)
  let comboY = top+min(106.0,110.0/scale)
  center(450,comboY,380, (if pref.trueCombo: $game.combo else: $game.level & "×"),42,white)
  if pref.trueCombo and game.level > 1 and not pref.simpleHud: center(540,comboY+23,200,$game.level & "×",17,accent)
  if pref.showHp:
    box(503,top+viewH/scale-40,274,3,white.fade(0.16))
    box(503,top+viewH/scale-40,274*hp,3,if hp <= 0.3: peach else: accent)
  if isReplay and pref.replayBadges:
    replayMods(left,dy+(if pref.showLeft and not pref.simpleHud: 126 else: 44))
  if isDuel:
    rawLabel(left, 161+dy, net.remoteName.short(18), 18, peach, heavy)
    label(left, 194+dy, points(net.remote.score) & "   ·   " & $net.remote.combo & "x", 22, white, heavy)
    label(left, 220+dy, (net.remote.accuracy*100).fmt(2) & "%", 17, dim)
  menuSpace()
  if isReplay: center(490, 643, 300, "R E P L A Y", 16, mint)
  elif practice: center(490, 643, 300, "Practice", 16, mint)
  if outro:
    button(526,575,228,48,"Skip outro   Space","outroSkip",true)
  elif resumeIn > 0:
    center(440, 624, 400, "Resume   " & resumeIn.fmt(1), 22, white)
  elif practiceLead > 0 or game.timeUs < 0:
    let lead = if practiceLead > 0: practiceLead else: -game.timeUs.float/1e6/game.rules.speed
    center(440, 610, 400, $max(1,int(ceil(lead))), 24, mint)
  elif game.skipTargetUs > game.timeUs and not isDuel and not isRanked and not isReplay:
    center(420, 654, 440, "Space    Skip break", 18, mint)
  if page == paused:
    wholeScreen(navy.fade(0.87))
    center(390, 217, 500, "Paused", 48, white)
    rawCenter(365, 258, 550, chart.song.title.short(48), 19, dim, regular)
    button(460, 302, 360, 61, "Resume", "resume", true)
    button(460, 378, 360, 56, tr("Restart") & "     `", "retry")
    button(460, 449, 360, 56, tr("Leave track") & "     R / Esc", "leave")
