proc catalogScreen() =
  heading("Discover", "Optional HTTPS catalogue   /   Only connects when you refresh or install a chart")
  if entries.len == 0:
    label(61, 299, "Connect your catalogue", 26, mint, heavy)
    label(61, 343, "Save the feed’s HTTPS address in catalog_url.txt in your Sylphia folder.", 18, white)
    label(61, 379, "Use a trusted source. Downloads are checked before they enter the library.", 18, dim)
  for i in entryStart..<min(entryStart+6, entries.len):
    let y = 220.0+66*float(i-entryStart)
    let e = entries[i]
    glass(60, y, 1150, 55, white.fade(0.05))
    rawLabel(76, y+33, e.title.short(40), 19, white, heavy, 458)
    rawLabel(551, y+33, e.creator.short(21), 17, dim, regular, 265)
    rawLabel(826, y+33, e.difficultyName.short(16), 17, mint, regular, 199)
    button(1036, y+6, 158, 43, if e.broken: "Unavailable" else: "Install", "install:" & $i, false,
        not e.broken and not catalogBusy())
  button(60, 647, 186, 46, "Open user folder", "userdir")
  button(260, 647, 186, 46, if catalogBusy(): "Cancel" else: "Refresh online", if catalogBusy(): "cancel" else: "fetch", true)
  button(884, 647, 152, 46, "Previous", "catpage:-6", false, entryStart > 0)
  button(1048, 647, 152, 46, "Next", "catpage:6", false, entryStart+6 < entries.len)

proc draw(n: Gd) =
  if not initialized: return
  targets.setLen(0)
  hoverHint = ""
  if page in {playing, paused}: playfield()
  else:
    if page == configPage and tab == 3 and pref.world != 0:
      box(0, 0, 1280, 720, rgb(0))
      if pref.world != 3: picture(art[min(pref.world, 4)], 0, 0, 1280, 720, white.fade(0.23))
    if page != results: nav()
    case page
    of libraryPage: libraryScreen()
    of configPage: settingsScreen()
    of tapesPage: tapesScreen()
    of duelPage: duelScreen()
    of catalogPage: catalogScreen()
    of results: resultScreen()
    else: discard
  if popover != "": drawPopover()
  elif showHelp: helpScreen()
  elif hoverHint != "" and not keyboardNav:
    let tx = clamp(pointerX-76, 10.0, 1118.0)
    let ty = if pointerY < 90: pointerY+32 else: pointerY-56
    glass(tx, ty, 152, 34, navy, 12)
    rawCenter(tx+4, ty+22, 144, hoverHint, 14, white, regular)
  if loading != idleLoad:
    targets.setLen(0)
    box(0, 0, 1280, 720, navy.fade(0.75))
    center(420, 335, 440, "Preparing audio…", 29, mint)
    button(540, 373, 200, 51, "Cancel", "cancelLoad")
  if keyboardNav and focus in 0..<targets.len:
    let t = targets[focus]
    frame(t.x-3, t.y-3, t.w+6, t.h+6, yellow, 2)
  if time < until:
    glass(312, 94, 656, 49, navy.fade(0.95), 18, 17)
    rawCenter(318, 125, 644, tr(message.short(480)).short(86), 16, mint)

proc valueAfter(key: string): string =
  let i = args.find(key)
  if i >= 0 and i+1 < args.len: args[i+1] else: ""
proc loadCLI() =
  var file = valueAfter("--map")
  if file == "": file = valueAfter("-m")
  if file == "": file = valueAfter("--txt")
  if file == "": file = valueAfter("-t")
  var audio = valueAfter("--audio")
  if audio == "": audio = valueAfter("-a")
  if file != "":
    try:
      let s = loadSong(file, audio)
      songs.add s
      filter()
      choose(songs.high)
      startSolo()
    except CatchableError as e: report(e.msg)
  pendingTape = valueAfter("--replay")

proc ready(n: Gd) =
  randomize()
  let osApi = singleton("OS")
  headless = $singleton("DisplayServer").call("get_name") == "headless"
  let argv = osApi.call("get_cmdline_user_args")
  for i in 0..<argv.call("size").integer: args.add $argv.at(i)
  userDir = $osApi.call("get_user_data_dir")
  legacyDir = userDir.parentDir/"Rhythia2"
  if "--verify" in args:
    userDir = userDir/("qa-" & $getCurrentProcessId())
  savePath = userDir/"profiles.json"
  for dir in ["maps", "vmaps", "packs", "replays", "visuals/worlds"]: createDir(userDir/dir)
  data = loadData(savePath)
  initCanvas(n)
  initIcons()
  initSound(n)
  initAlbums(n)
  initNotes(n)
  refreshWorld()
  n.connectDrop(dropped)
  n.connectClose(proc() = quitSoon = true)
  singleton("Input").call("set_use_accumulated_input", false)
  let root = if osApi.call("has_feature", "editor").boolean:
             $singleton("ProjectSettings").call("globalize_path", "res://")
           else: ($osApi.call("get_executable_path")).parentDir
  builtins = discover([root/"songs"], userDir/"builtin-cache.json")
  songs = builtins
  if songs.len >= 2 and "--verify" notin args: selected = 1
  registerJackets()
  filterDiff = -1
  filter()
  initialized = true
  changePage(libraryPage)
  setMode()
  scan()
  echo "READY Sylphia songs=", songs.len, " root=", root, " profile=", userDir
  if songs.len == 0: report("No bundled music. Keep the songs folder next to Sylphia.")
  loadCLI()

proc pollNetwork() =
  if net == nil: return
  let before = net.phase
  net.poll()
  if net.phase == ppOffline and before != ppOffline:
    report(net.message)
    if page == playing and isDuel:
      stopMusic()
      isDuel = false
      changePage(duelPage)
  if net.phase == ppPlaying and not net.finished and page != playing:
    if chart.song.fingerprint != net.remoteFingerprint or pref.rules.rulesKey != net.remoteRules:
      disconnect()
      report("Chart changed before countdown. Please reconnect.")
    else:
      queued = false
      launch(false, true)

var
  frameNo: int
  qaStep: int
  qaTime: float
  verifiedInput: bool
  qaScore: int
  drainAt: float
proc snapshot(n: Gd, name: string) =
  if headless: return
  let img = n.call("get_viewport").call("get_texture").call("get_image")
  let err = img.call("save_png", userDir/(name & ".png")).integer
  echo "CAPTURE ", name, " error=", err
proc verify(n: Gd) =
  ## Isolated runtime smoke path. Never opens a network listener outside loopback.
  if page == playing and not isReplay and game.first < game.notes.len and time-captureAt > 0.08:
    # Drive real mouse events through Redot for the first four notes. The
    # standard smoke run then deliberately misses to exercise the fail path.
    if "--trace" in args and game.timeUs in 305000..550000:
      let u = (game.timeUs-305000).float/245000
      let motion = create("InputEventMouseMotion")
      let delta = vec((1.0-cos(u*PI)-cx)/(0.018*pref.sensitivity),(1.0+0.58*sin(u*PI)-cy)/(0.018*pref.sensitivity))
      motion.call("set_screen_relative",delta)
      motion.call("set_relative",delta)
      singleton("Input").call("parse_input_event",motion)
    elif game.first < 4 or "--full" in args or "--showcase" in args:
      let note = game.notes[game.first]
      let motion = create("InputEventMouseMotion")
      let delta = vec((note.x-cx)/(0.018*pref.sensitivity), (note.y-cy)/(0.018*pref.sensitivity))
      motion.call("set_screen_relative", delta)
      motion.call("set_relative", delta)
      singleton("Input").call("parse_input_event", motion)
  if "--fixture" in args:
    if time > 16:
      echo "QA TIMEOUT fixture"
      quitSoon = true
    elif qaStep == 0 and not scanning and frameNo >= 9:
      dropped(@[valueAfter("--fixture")])
      inc qaStep
    elif qaStep == 1 and not scanning and songs.len > 3:
      choose(songs.high)
      qaTime = time
      inc qaStep
    elif qaStep == 2 and time-qaTime > 0.85:
      echo "QA ALBUM ", cover.call("get_width"), "x", cover.call("get_height")
      snapshot(n, "external")
      action("play")
      inc qaStep
    elif qaStep == 3 and page == playing and game.timeUs > 500000:
      echo "QA EXTERNAL notes=", game.notes.len, " hits=", game.hits
      quitSoon = true
    return
  if "--showcase" in args:
    if time > 65:
      echo "QA TIMEOUT showcase"
      quitSoon = true
    elif qaStep == 0 and not scanning and frameNo >= 9:
      pref.rules.speed = 4
      pref.rules.noFail = true
      action("play")
      qaStep = 1
    elif qaStep == 1 and page == playing and game.hits >= 400 and game.first < game.notes.len and
        game.notes[game.first].timeUs-game.timeUs in 50000..120000:
      snapshot(n, "combo")
      qaStep = 2
    elif qaStep < 3 and page == results:
      qaTime = time
      qaStep = 3
    elif qaStep == 3 and time-qaTime > 0.6:
      snapshot(n, "stars")
      quitSoon = true
    return
  if "--full" in args:
    if time > 175:
      echo "QA TIMEOUT full"
      quitSoon = true
    elif qaStep == 0 and not scanning and frameNo >= 9:
      pref.rules.speed = 4
      pref.rules.noFail = true
      queue = builtins
      action("playqueue")
      qaStep = 1
    elif qaStep == 1 and page == results and loading == idleLoad:
      if queue.len > 0: action("next")
      else:
        echo "QA QUEUE maps=", total.maps, " score=", total.score, " hits=", total.hits, " misses=", total.misses
        quitSoon = true
    return
  if time > 32:
    echo "QA TIMEOUT ", qaStep
    quitSoon = true
    return
  if "--host-test" in args or "--guest-test" in args:
    if qaStep == 0:
      if "--guest-test" in args and time < 0.7: return
      changePage(duelPage)
      net = if "--host-test" in args: hostPeer("Host", 38992, "127.0.0.1") else: joinPeer("Guest", "127.0.0.1:38992")
      tellPeer()
      qaStep = 1
    elif qaStep == 1 and net.matched:
      action("ready")
      qaStep = 2
    elif qaStep == 2 and page == results and net.phase == ppResults:
      echo "QA DUEL COMPLETE remote=", net.remoteName, " score=", net.remote.score, " ping=", net.pingMs
      qaTime = time
      qaStep = 3
    elif qaStep == 3 and time-qaTime > 0.3: quitSoon = true
    return
  if frameNo < 9 or scanning: return
  case qaStep
  of 0:
    snapshot(n, "library")
    let ev = create("InputEventKey")
    ev.call("set_keycode", 4194322)
    ev.call("set_pressed", true)
    singleton("Input").call("parse_input_event", ev)
    inc qaStep
  of 1:
    let release = create("InputEventKey")
    release.call("set_keycode",4194322)
    release.call("set_pressed",false)
    singleton("Input").call("parse_input_event",release)
    verifiedInput = selected == 1
    echo "QA INPUT ", verifiedInput
    action("config")
    action("tab:3")
    if "--french" in args: action("option:96")
    if "--image-test" in args:
      dropped(@[valueAfter("--image-test")])
      echo "QA WORLD ", worldName()
      action("option:32")
    inc qaStep
  of 2:
    if screenFrame < 4: return
    snapshot(n, "settings")
    action("duel")
    inc qaStep
  of 3:
    if screenFrame < 4: return
    snapshot(n, "duel")
    action("library")
    qaTime = time
    qaStep = 31
  of 31:
    if time-qaTime < 0.5: return
    snapshot(n, "feral")
    choose(2)
    qaTime = time
    qaStep = 32
  of 32:
    if time-qaTime < 0.5: return
    snapshot(n, "estera")
    choose(0)
    if "--album-test" in args: pref.world = 0
    action("play")
    qaStep = 4
  of 4:
    if game.timeUs < 490000: return
    snapshot(n, "play")
    pauseGame()
    inc qaStep
  of 5:
    if screenFrame < 4: return
    snapshot(n, "pause")
    resume()
    inc qaStep
  of 6:
    if page != results or screenFrame < 6: return
    snapshot(n, "result")
    echo "QA SAVED ", fileExists(savePath), " ", fileExists(latestTape), " hits=", game.hits
    qaScore = game.score
    action("watch")
    inc qaStep
  of 7:
    if page == results and screenFrame > 3 and isReplay:
      if game.score != qaScore or qaScore == 0:
        echo "QA FAILED score=", game.score, " expected=", qaScore
      echo "QA COMPLETE songs=", songs.len, " input=", verifiedInput, " replay=", game.hits+game.misses
      quitSoon = true
  else: discard
proc tick(n: Gd, dt: float64) =
  if not initialized: return
  time+=dt
  if quitSoon:
    if drainAt == 0:
      silence()
      drainAt = time+0.25
    elif time >= drainAt: n.call("get_tree").call("quit")
    return
  inc frameNo
  inc screenFrame
  if previewing and time >= previewUntil: endPreview()
  if pref.autoPreview and page == libraryPage and songs.len > 0 and matchesIdx.len > 0 and "--verify" notin args:
    if lastPreview != current.fingerprint:
      lastPreview = current.fingerprint
      previewAt = time+0.38
    elif previewAt > 0 and time >= previewAt and loading == idleLoad:
      previewAt = 0
      if not previewing: request(current,previewLoad)
  else:
    lastPreview = ""
  checkCover()
  takePrepared()
  if scanning and loading == idleLoad and page notin {playing, paused, results} and not net.locked:
    var lib: Library
    if takeScan(lib):
      updateLibrary(move lib)
      if pendingTape != "":
        playTape(pendingTape)
        pendingTape = ""
  var response: CatalogResult
  if takeCatalog(response):
    if response.entries.len > 0:
      entries = move response.entries
      entryStart = 0
    if response.installed: scan()
    report(response.message)
  if saveTimer > 0:
    saveTimer-=dt
    if saveTimer <= 0: persist()
  pollNetwork()
  if page == playing:
    if escDown and time-escTime > 1.0:
      escDown = false
      leavePlay()
    elif not headless and not isDuel and not isReplay and not pref.noPause and
         "--verify" notin args and not n.call("get_window").call("has_focus").boolean:
      pauseGame()
    else: stepGame(dt)
  if "--verify" in args: verify(n)
  updateNotes()
  n.call("queue_redraw")
proc bye(n: Gd) =
  if initialized:
    initialized = false
    disconnect()
    stopCatalog()
    stopScan()
    stopLoader()
    freeNotes()
    freeAlbums()
    icons.clear()
    if saveTimer > 0: persist()
    freeSound()
    freeCanvas()
    echo "EXIT Sylphia"
entryPoint(AppHooks(ready: ready, draw: draw, tick: tick, input: input, exit: bye))
