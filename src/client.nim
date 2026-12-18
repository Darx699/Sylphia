## Sylphia • Redot native client. UI and controls are split into includes so
## only this main-thread module owns scene state and the live audio session.
import std/[algorithm, math, os, random, sequtils, sets, strutils, tables, times]
from std/unicode import Rune, toUTF8, runeSubStr, runeLen
import redot, canvas, sound, charts, libraryworker, profile, rhythm, replays, peer, album, ranked
import trail, sources, bulk, presence, colorpair
import updates
import importer, migration, catalog, worlds, prepare, mapshare

type
  LoadMode = enum idleLoad, soloLoad, queueLoad, tapeLoad, duelLoad, previewLoad, rankLoad
  Page = enum libraryPage, duelPage, tapesPage, configPage, catalogPage, playing, paused, results, importPage, rankPage
  Field = enum inactive, searchField, ipField, nameField, tintField, settingField, catalogField,
    rankedServerField, roomCodeField, discordCodeField, onlineNameField, onlineSearchField

  Flash = tuple[x,y,born:float, hit:bool]
  Summary = object
    score, hits, misses, maps: int
var
  page: Page
  loading: LoadMode
  outputName: string
  audioMeter: float
  settingsQuery, catalogQuery: string
  resetTab = -1
  resetUntil, transitionAt, transitionLength: float
  previousPage: Gd
  pageDrag, dragged, penContact: bool
  pendingTap: string
  dragY, lastPenAt, lastAbsoluteAt: float
  settingsPage: int
  viewW = 1280.0
  viewH = 720.0
  menuScale = 1.0
  layoutDirty = true
  previewing: bool
  radio, radioPaused, radioShuffle, outro: bool
  radioSong: Song
  radioTracks, stationOrder: seq[int]
  held: string
  radioIndex, radioErrors: int
  lastInteraction, practiceLead: float
  practiceTarget: int64
  edit: Field
  data: SaveData
  userDir, savePath, legacyDir: string
  hostChoice: string
  useHostRules: bool
  sharedRules: Rules
  songs, builtins, queue: seq[Song]
  libraryRevision: int
  matchesIdx: seq[int]
  selected, scroll, sortBy, filterDiff, tab, screenFrame: int
  onlyFav, onlyRanked, scanning, showHelp, confirmDelete: bool
  popover, hoverHint: string
  updateTag: string
  message, query, nameEntry, tintEntry: string
  address = "127.0.0.1"
  time, until, saveTimer: float
  entries: seq[CatalogEntry]
  entryStart: int
  tapes: seq[string]
  tapeStart: int
  net: Peer
  chart: Chart
  game: Session
  replay: Replay
  isReplay, isDuel, isRanked, queued, personalBest: bool
  latestTape: string
  total: Summary
  cx, cy, resumeIn: float

  path: History
  bursts: seq[Flash]
  practice: bool
  previewAt, presenceAt: float
  lastPreview: string
  quitSoon, headless, initialized: bool
  captureAt: float
  args: seq[string]
  pendingTape: string
  skippedCount: int

template pref: untyped = data.profiles[data.selected]
template current: untyped = songs[selected]
template connected: bool = net != nil and net.phase != ppOffline
template report(s: string) =
  message = s
  until = time+4.0
  echo "Sylphia: ", message

const maxLibraryRows = 12
proc libraryRows(): int =
  # Reserve space for the navigation, filters and queue before adding rows.
  if not pref.adaptiveUi: return 4
  clamp(4 + int((viewH/menuScale - 720) / 86), 4, maxLibraryRows)
proc libraryLift(): float = (libraryRows()-4).float * 43

include backdrops

proc endPreview(force = false) =
  if radio and not force: return
  if previewing:
    stopMusic()
    previewing = false
proc cancelPending() =
  if loading != idleLoad:
    cancelLoad()
    loading = idleLoad
proc persist() =
  try: data.writeData(savePath)
  except CatchableError as e: report("Save failed — " & e.msg)
  saveTimer = 0
proc dirty() = saveTimer = 0.35
proc applyMaster() =
  singleton("AudioServer").call("set_bus_volume_db",0,if pref.master == 0: -80.0 else: 20*log10(pref.master/100))
proc applyAudio() =
  if not headless: chooseOutput(pref.audioOutput)
  applyMaster()
  outputName = activeDevice()
proc setMode() =
  layoutDirty = true
  languageId = pref.language
  applyAudio()
  if headless: return
  let ds = singleton("DisplayServer")
  if "--verify" notin args:
    let active = ds.call("window_get_mode").integer
    let desired = if pref.fullscreen: (if pref.borderless: 3 else: 4) else: 0
    if active != desired and (pref.fullscreen or active in [3,4]):
      ds.call("window_set_mode", desired)
    ds.call("window_set_vsync_mode",ord(pref.vsync))
    singleton("Engine").call("set_max_fps",pref.targetFps)
  canvas.canvas.call("get_viewport").call("set_scaling_3d_scale",pref.renderScale)
proc fieldUnit():float = 360.0/tan(pref.fov*PI/360.0)/3.75
proc transitionTo(next: Page) =
  reset previousPage
  if headless or pref.reduced or screenFrame < 1 or "--verify" in args or next == page or
      (page in {playing,paused} and next in {playing,paused}) or
      (next == playing and (pref.disableIntro or practice or isDuel or isRanked)): return
  # Capture only at page boundaries, never during chart playback.
  try:
    let img = canvas.canvas.call("get_viewport").call("get_texture").call("get_image")
    if img.kind == 0 or img.call("is_empty").boolean: return
    previousPage = singleton("ClassDB").call("class_call_static", "ImageTexture","create_from_image",img)
    transitionAt = time
    transitionLength = if next == results: 0.32 elif next in {playing,libraryPage}: 0.24 else: 0.17
  except CatchableError: reset previousPage

proc pointerMode(): int =
  if page != playing or isReplay or outro: 0
  elif pref.tablet or pref.absolute or not pref.lockMouse: 1
  else: 2

proc changePage(next: Page) =
  transitionTo(next)
  endPreview()
  if not radio or loading != previewLoad: cancelPending()
  page = next
  if next == configPage:
    settingsQuery.setLen(0)
    settingsPage = 0
  resetTab = -1
  pageDrag = false
  penContact = false
  lastPenAt = -1
  lastAbsoluteAt = -1
  screenFrame = 0
  focus = -1
  edit = inactive
  keyboardNav = false
  targets.setLen(0)
  popover = ""
  showHelp = false
  confirmDelete = false
  let mode = pointerMode()
  if page == playing:
    captureAt = time
    path.clear()
    if mode == 1: singleton("Input").call("set_mouse_mode",0)
  singleton("Input").call("set_mouse_mode", mode)
proc lobbyRules(): Rules = (if useHostRules: sharedRules else: pref.rules)
proc tellPeer() =
  if songs.len != 0: net.selectMap(current.title, current.fingerprint, lobbyRules().rulesKey)

func diffName(s: Song): string =
  ["Unrated", "Easy", "Medium", "Hard", "Logic", "Amogus"][clamp(s.difficulty+1, 0, 5)]
func mainTitle(s: Song): string = s.title.split(" - ", 1)[^1]
func artist(s: Song): string =
  let pieces = s.title.split(" - ", 1)
  if pieces.len > 1: pieces[0] else: s.creator
proc keepVisible() =
  let i = matchesIdx.find(selected)
  let rows = libraryRows()
  if i >= 0: scroll = clamp(scroll, max(0, i-rows+1), i)
  scroll = clamp(scroll, 0, max(0, matchesIdx.len-rows))
proc isApproved(fp:string):bool
proc filter() =
  matchesIdx.setLen(0)
  let text = query.toLowerAscii.strip
  for i, s in songs:
    if onlyFav and s.fingerprint notin pref.favorites: continue
    if onlyRanked and not isApproved(s.rankedFingerprint): continue
    if filterDiff >= 0 and s.difficulty != filterDiff: continue
    if text.len > 0 and text notin (s.title & " " & s.creator & " " & s.id).toLowerAscii: continue
    matchesIdx.add i
  if sortBy != 0:
    matchesIdx.sort(proc(a, b: int): int =
      case sortBy
      of 1: cmpIgnoreCase(songs[a].title, songs[b].title)
      of 2: cmp(songs[a].difficulty, songs[b].difficulty)
      of 3: cmpIgnoreCase(songs[a].creator, songs[b].creator)
      of 5:
        let fav = cmp(songs[b].fingerprint in pref.favorites,songs[a].fingerprint in pref.favorites)
        if fav != 0: fav else: cmpIgnoreCase(songs[a].title,songs[b].title)
      else: cmp(songs[a].durationUs, songs[b].durationUs))
  if matchesIdx.len > 0 and selected notin matchesIdx:
    endPreview()
    if loading == previewLoad and not radio: cancelPending()
    selected = matchesIdx[0]
  keepVisible()
  tellPeer()
proc clearFilters() =
  query = ""
  filterDiff = -1
  onlyFav = false
  onlyRanked = false
  scroll = 0
  filter()
proc choose(i: int) =
  if i notin 0..<songs.len: return
  if selected != i:
    endPreview()
    if loading == previewLoad and not radio: cancelPending()
  selected = i
  keepVisible()
  tellPeer()
proc navigate(delta: int) =
  if matchesIdx.len == 0: return
  choose(matchesIdx[(matchesIdx.find(selected)+delta+matchesIdx.len) mod matchesIdx.len])
proc scan() =
  var roots = libraryRoots(userDir)
  try: roots.add linkedRoots(userDir)
  except CatchableError as e: report(e.msg)
  startScan(roots, userDir/"library-cache.json")
  scanning = true
proc orderRadio()
proc updateLibrary(lib: sink Library) =
  inc libraryRevision
  hostChoice = ""
  let fp = if songs.len > 0: current.fingerprint else: ""
  songs = builtins
  var known: HashSet[string]
  for s in songs: known.incl s.fingerprint
  for s in lib.songs:
    if not known.containsOrIncl(s.fingerprint): songs.add s
  selected = 0
  for i, s in songs:
    if s.fingerprint == fp: selected = i
  filter()
  if radio: orderRadio()
  scanning = false
  skippedCount = lib.rejected
  if lib.issues.len > 0:
    try: writeFile(userDir/"library-issues.txt", lib.issues.join("\n"))
    except CatchableError: discard
  echo "LIBRARY songs=", songs.len, " rejected=", lib.rejected, " cached=", lib.cacheHits
proc refreshTapes() =
  tapes.setLen(0)
  for file in walkFiles(userDir/"replays"/"*.sspre"): tapes.add file
  tapes.sort(SortOrder.Descending)
  tapeStart = 0

proc disconnect() =
  hostChoice = ""
  useHostRules = false
  if net != nil: net.close()
  net = nil
proc leaveRanked()
proc leavePlay() =
  if isRanked:
    leaveRanked()
    return
  outro = false
  stopMusic()
  if isDuel: disconnect()
  if queued: queue.setLen(0)
  queued = false
  changePage(if isReplay: tapesPage else: libraryPage)
  if isReplay: refreshTapes()
  isReplay = false
  isDuel = false
proc stopRadio() =
  if loading == previewLoad: cancelPending()
  endPreview(true)
  radio = false
  radioPaused = false
  radioTracks.setLen(0)
  stationOrder.setLen(0)
  previewAt = 0
  lastPreview = if songs.len > 0: current.fingerprint else: ""

proc request(s: Song, mode: LoadMode) =
  if mode != previewLoad and radio: stopRadio()
  endPreview(true)
  prepareSong(s)
  loading = mode

include radio
include avatars
include online
proc prepareNoteAngles()
proc launch(watch = false, duel = false) =
  outro = false
  practiceLead = 0
  let rules = if isRanked: rankRules elif watch: replay.rules elif duel: lobbyRules() else: pref.rules
  practice = not isRanked and not duel and not watch and pref.practiceMs > 0
  var startUs = 0'i64
  if practice:
    startUs = min(pref.practiceMs.int64*1000,chart.notes[^1].timeUs)
    var first = 0
    while first < chart.notes.high and chart.notes[first].timeUs < startUs: inc first
    game = newSession(chart.notes[first..^1], rules)
  else: game = newSession(chart.notes, rules)
  prepareNoteAngles()
  isDuel = duel
  until = 0
  isReplay = watch
  personalBest = false
  cx = 1
  cy = 1
  resumeIn = 0
  path.clear()
  bursts.setLen(0)

  if watch: replay.rewind()
  elif pref.recordReplays and not practice:
    replay = newReplay(chart.song.id, chart.song.fingerprint, rules, pref.replayMode, pref.replayLimit)
    replay.noPause = pref.noPause and not (duel or isRanked)
  let delay = if isRanked: rankDelay elif duel: 1_200_000+net.untilStartMs()*1000 elif pref.disableIntro: 0 else: 2_000_000
  let extra = if isRanked: pref.offset*1000 elif duel or pref.disableIntro: 0 else: max(0,pref.offset*1000)
  cue(rules.speed, pref.music, int64(delay.float*rules.speed)+extra)
  if practice:
    practiceTarget = startUs
    if pref.disableIntro: seekMusic(startUs,pref.offset)
    else:
      practiceLead = 2.0
      clockUs = startUs-int64(practiceLead*rules.speed*1e6)
  game.timeUs = clockUs
  changePage(playing)
  echo "PLAY ", chart.song.title, " notes=", game.notes.len, " duel=", duel, " replay=", watch
proc startSolo(fromQueue = false) =
  if connected or (not fromQueue and matchesIdx.len == 0): return
  try:
    if fromQueue:
      if queue.len == 0: return
      request(queue[0], queueLoad)
    else: request(current, soloLoad)
  except CatchableError as e: report("Cannot play — " & e.msg)
proc playTape(file: string) =
  if connected: return
  try:
    let rec = loadReplay(file)
    for i, s in songs:
      if rec.matches(s.id, s.fingerprint, s.noteCount):
        replay = rec
        selected = i
        request(s, tapeLoad)
        return
    report("This replay needs a matching installed chart.")
  except CatchableError as e: report(e.msg)
proc takePrepared() =
  if loading == idleLoad: return
  var response: Prepared
  if not receiveSong(response): return
  let mode = loading
  loading = idleLoad
  if response.error.len > 0:
    report("Cannot load — " & response.error)
    if mode == previewLoad and radio: radioFailure()
    return
  try:
    setMusic(response.audio, response.chart.audioExt)
    chart = move response.chart
    case mode
    of previewLoad:
      cue(1, pref.menu, 0)
      seekMusic(0,0)
      radioErrors = 0
      previewing = true
      if radio:
        describeTrack(radioSong,chart.recordingName)
        if radioPaused: hold(true)
    of rankLoad:
      if page == rankPage and rankSoloMode and rankCode == "" and chart.song.matchesRank(rankFp):
        rankPrepared = true
        rankSend("solo")
      elif page == rankPage and rankCode != "" and chart.song.matchesRank(rankFp):
        rankPrepared = true
        rankSend("ready")
      else: report("Chart changed. Refresh your library.")
    of duelLoad:
      if connected and net.matched and not net.ready and net.remoteFingerprint == chart.song.fingerprint:
        net.toggleReady()
    of tapeLoad:
      queued = false
      launch(true)
    of soloLoad, queueLoad:
      if mode != queueLoad or not queued: reset total
      queued = mode == queueLoad
      if queued: queue.delete(0)
      launch()
    else: discard
  except CatchableError as e:
    report(e.msg)
    if mode == previewLoad and radio: radioFailure()
proc progress(): float = clamp(game.timeUs/max(1'i64, max(chart.song.durationUs,audioLengthUs)), 0.0, 1.0)
proc publishStats() =
  net.publish(Stats(score: game.score, combo: game.combo, accuracy: game.accuracy,
    progress: progress(), x: cx, y: cy, failed: game.failed), game.done)
proc finish() =
  outro = false
  stopMusic()
  if game.failed and pref.autoRetry and not isRanked and not isDuel and not isReplay:
    launch()
    return
  changePage(results)
  if not isReplay:
    personalBest = not practice and pref.updateBest(chart.song.fingerprint, game)
    if personalBest: persist()
    let stamp = now().format("yyyyMMdd-HHmmss")
    var title = chart.song.mainTitle.short(36)
    for c in title.mitems:
      if c in {'/', '\\', ':', '*', '?', '"', '<', '>', '|', '\0'..'\31'}: c = '_'
    let name = stamp & "  " & title & "  " & game.grade & "  " & $game.score & "  " & $getCurrentProcessId() & ".sspre"
    latestTape = ""
    if pref.recordReplays and not practice:
      try:
        saveReplay(userDir/"replays"/name, replay, game)
        latestTape = userDir/"replays"/name
      except CatchableError as e: report("Replay save failed — " & e.msg)
    if queued:
      total.score+=game.score
      total.hits+=game.hits
      total.misses+=game.misses
      inc total.maps
    if game.failed: fx(2, pref.effects)
    elif personalBest: fx(3, pref.effects)
  echo "RESULT score=", game.score, " hits=", game.hits, " misses=", game.misses, " stars=", game.stars, " grade=", game.grade,
      " failed=", game.failed
proc pauseGame() =
  if outro:
    finish()
    return
  if isDuel or isRanked:
    return
  if pref.noPause and not isReplay:
    return
  hold(true)
  if not isReplay and resumeIn <= 0: game.recordPause()
  changePage(paused)
proc resume() =
  resumeIn = 0.75
  changePage(playing)
proc clampCursor() =
  let r = if game.rules.hardRock: 1.96875 else: 1.36875
  cx = clamp(cx, 1-r, 1+r)
  cy = clamp(cy, 1-r, 1+r)

proc aimAbsolute(dx,dy: float) =
  # A square active area preserves the aspect of circles on ultrawide displays.
  let unit = if pref.tablet: min(viewW,viewH)/3 else: fieldUnit()
  let gain = pref.absoluteScale/unit
  cx = 1+dx*gain
  cy = 1+dy*gain*(if pref.invertMouse: -1 else: 1)
  clampCursor()
  path.sample(cx,cy,tickSeconds())

proc syncPointer(n: Gd) =
  if headless or isReplay or outro or "--verify" in args: return
  if not n.call("get_window").call("has_focus").boolean:
    penContact = false
    return
  let inp = singleton("Input")
  let mode = pointerMode()
  if inp.call("get_mouse_mode").integer != mode:
    inp.call("set_mouse_mode",mode)
    captureAt = time
    path.clear()
  if not (pref.tablet or pref.absolute) or penContact or time-lastPenAt < 0.06 or
      time-lastAbsoluteAt < 0.06: return
  # Read the desktop cursor for absolute drivers which only deliver a new
  # position after refocus. Convert client pixels into the same units as input.
  let ds = singleton("DisplayServer")
  let p = ds.call("mouse_get_position").pixelPosition
  let origin = ds.call("window_get_position").pixelPosition
  let size = ds.call("window_get_size").pixelPosition
  if size.x > 0 and size.y > 0:
    aimAbsolute(((p.x-origin.x)/size.x-0.5)*viewW,((p.y-origin.y)/size.y-0.5)*viewH)

proc stepGame(dt: float) =
  if resumeIn > 0:
    resumeIn-=dt
    if resumeIn <= 0: hold(false)
    return
  if practiceLead > 0:
    practiceLead = max(0.0,practiceLead-dt)
    game.timeUs = practiceTarget-int64(practiceLead*game.rules.speed*1e6)
    if practiceLead > 0: return
    seekMusic(practiceTarget,pref.offset)
  let t = advance(dt, game.rules.speed, pref.offset)
  if outro:
    game.timeUs = t
    if musicEnded(): finish()
    return
  if isReplay: replay.play(game, t, cx, cy)
  else:
    let inp = singleton("Input")
    let vel = dt*max(0.5, pref.sensitivity*8.0)
    cx+=vel*(inp.call("get_action_strength", "ui_right").number-inp.call("get_action_strength",
        "ui_left").number)
    cy+=vel*(inp.call("get_action_strength", "ui_down").number-inp.call("get_action_strength",
        "ui_up").number)
    clampCursor()
    if isRanked:
      if t < -300_000:
        game.timeUs = t
        return
      let interval = max(int64(ceil(4167*game.rules.speed)),chart.song.durationUs div 490_000)
      if t-rankLast < interval: return
      rankLast = t
      rankTrace.appendSample(t,cx,cy)
      game.step(t,fixedAim(cx),fixedAim(cy))
    else: game.step(t, cx, cy)
    if pref.recordReplays and not practice: replay.capture(game, cx, cy)
  path.sample(cx,cy,tickSeconds())
  while bursts.len > 0 and time-bursts[0].born > 0.19: bursts.delete(0)
  for i, j in game.events:
    if i >= 4: break
    if (if j.hit: pref.hitSound else: pref.missSound): fx(ord(not j.hit), pref.effects)
    if not pref.reduced and (if j.hit: pref.showHit else: pref.showMiss):
      let n = game.notes[j.index]
      if j.hit and pref.hitAtCursor: bursts.add (cx,cy,time,true)
      else: bursts.add (n.x.float,n.y.float,time,j.hit)
  if isDuel: publishStats()
  if game.done:
    if isRanked:
      if game.failed: rankMessage = "Failed runs earn no PP"
      else: rankSend("submit")
    if not game.failed and not musicEnded():
      outro = true
      held = ""
      bursts.setLen(0)
      path.clear()
      singleton("Input").call("set_mouse_mode",0)
    else: finish()

func cycle(t:float):Ink
proc heading(title, sub:string)
include importpage
include options
include picker
include controls
proc settingHint(id: int): string
include screens
include panels
include playfield
include preview
include activity
include lifecycle
