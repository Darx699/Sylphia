proc catalogScreen() =
  template copyText(en,fr,es:string):string =
    (if languageId == 1: fr elif languageId == 2: es else: en)
  let hits {.cursor.} = catalogDisplay(entries, catalogQuery)
  let last = (max(0,hits.len-1) div 6)*6
  entryStart = clamp(entryStart,0,last)
  let source = case catalogOrigin
    of coLegacy: "Rhythia MapDB"
    of coSaved: copyText("Saved catalogue","Catalogue enregistré","Catálogo guardado")
    of coUpdated: copyText("Updated catalogue","Catalogue actualisé","Catálogo actualizado")
    of coBundled: copyText("Offline MapDB","MapDB hors ligne","MapDB local")
  let offline = copyText("Offline","Hors ligne","Sin conexión")
  label(60,151,"Discover",36,white,heavy,394)
  rawLabel(62,185,source & "    ·    " & $hits.len & " / " & $entries.len,16,dim,regular,476)
  field(550,128,510,catalogQuery,copyText("Song, mapper or difficulty","Titre, créateur ou difficulté",
    "Tema, creador o dificultad"),"catSearch",edit == catalogField)
  button(1070,128,140,46,"Clear","catClear",false,catalogQuery.len > 0)

  # Index installed IDs once per library change. Repeated frames only check
  # the six visible entries, even for large linked libraries.
  var installed {.global.}: Table[string,int]
  var lastSize, lastRevision {.global.}:int
  if lastSize != songs.len or lastRevision != libraryRevision or screenFrame < 2:
    installed.clear()
    for i, song in songs:
      installed[song.id] = i
      let filename = song.path.extractFilename
      if filename.startsWith("online-") and filename.endsWith(".sspm") and filename.len>12:
        installed[filename[7..^6]] = i
    # Prefer the verified revision over an identically named local edit.
    # Also recognize renamed files or copies imported from a different client.
    for i, song in songs:
      let id = bundledRanked.getOrDefault(song.rankedFingerprint)
      if id != "" and id != "-": installed[id] = i
    lastSize = songs.len
    lastRevision = libraryRevision
  if hits.len == 0:
    if catalogBusy(): rawCenter(60,394,1150,copyText("Reading catalogue…","Lecture du catalogue…","Cargando catálogo…"),22,mint)
    else: center(60,394,1150,"No matching charts",22,white)
  for pos in entryStart..<min(entryStart+6,hits.len):
    let i = hits[pos]
    let e = entries[i]
    let y = 211.0+67*float(pos-entryStart)
    glass(60,y,1150,57,white.fade(0.06),15,8)
    rawLabel(80,y+35,e.title.short(62),18,white,heavy,474)
    rawLabel(572,y+35,e.creator.short(28),16,dim,regular,244)
    rawLabel(830,y+35,e.difficultyName.short(22),16,mint,regular,181)
    let local = installed.getOrDefault(e.id,-1)
    if local in 0..<songs.len:
      button(1036,y+7,158,43,copyText("Open","Ouvrir","Abrir"),"catOpen:" & $local)
    else:
      let title = if e.broken: tr("Unavailable") elif not pref.online: offline
                  elif not e.canInstall: tr("Unavailable") else: tr("Install")
      button(1036,y+7,158,43,title,"install:" & $i,false,
             pref.online and e.canInstall and not catalogBusy() and not scanning)
  button(60,643,175,46,"Library","library")
  button(249,643,210,46,if catalogBusy(): "Cancel" else: "Refresh online",
         if catalogBusy(): "cancel" else: "fetch",false,catalogBusy() or pref.online)
  rawCenter(480,673,351,$(if hits.len == 0: 0 else: entryStart div 6 + 1) & "  /  " &
    $((hits.len+5) div 6),16,dim,regular)
  button(884,643,152,46,"Previous","catpage:-6",false,entryStart>0)
  button(1048,643,162,46,"Next","catpage:6",false,entryStart<last)

proc draw(n: Gd) =
  if not initialized: return
  targets.setLen(0)
  hoverHint = ""
  if page in {playing, paused}:
    drawSpace(1)
    textZoom = 1
    playfield()
  else:
    menuSpace()
    if page == configPage and tab == 3 and settingsQuery.len==0 and pref.world != 0:
      wholeScreen(rgb(0))
      if pref.world != 3:
        let w = viewW/menuScale
        let h = viewH/menuScale
        picture(art[min(pref.world,4)],640-w/2,360-h/2,w,h,white.fade(0.23))
    # Keep the live album layer, without drawing list text under the glass.
    if page notin {results,rankPage} and popover != "mods": nav()
    case page
    of libraryPage:
      if popover != "mods": libraryScreen()
    of configPage: settingsScreen()
    of tapesPage: tapesScreen()
    of rankPage: rankScreen()
    of duelPage: duelScreen()
    of catalogPage: catalogScreen()
    of importPage: importScreen()
    of results: resultScreen()
    else: discard
  if popover != "": drawPopover()
  elif showHelp: helpScreen()
  elif hoverHint != "" and not keyboardNav:
    let tx = clamp(pointerX-76, 10.0, 1118.0)
    let ty = if pointerY < 90: pointerY+32 else: pointerY-56
    glass(tx, ty, 152, 34, navy, 12)
    rawCenter(tx+4, ty+22, 144, hoverHint, 14, white, regular)
  if loading notin {idleLoad,previewLoad}:
    targets.setLen(0)
    box(0, 0, 1280, 720, navy.fade(0.75))
    center(420, 335, 440, "Preparing audio…", 29, mint)
    button(540, 373, 200, 51, "Cancel", "cancelLoad")
  if keyboardNav and focus in 0..<targets.len:
    let t = targets[focus]
    frame(t.x-3, t.y-3, t.w+6, t.h+6, yellow, 2)
  edgeHud()
  drawMixer()
  if held.len > 0 and page in {playing,paused}:
    let amount = clamp((time-heldSince)/holdDuration(),0.0,1.0)
    if amount > 0.075:
      let y = if page == paused: 582.0 else: 599.0
      center(480,y,320,if held=="retry": "Restart" else: "Leave track",17,white)
      glass(498,y+17,284,5,white.fade(0.21),2,0)
      glass(498,y+17,284*amount,5,if held=="retry": mint else: peach,2,0)
  if time < until:
    glass(312, 94, 656, 49, navy.fade(0.95), 18, 17)
    rawCenter(318, 125, 644, tr(message.short(480)).short(86), 16, mint)
  if previousPage.kind != 0:
    let t = clamp((time-transitionAt)/transitionLength,0.0,1.0)
    if t >= 1 or pref.reduced:
      reset previousPage
    else:
      drawSpace(1)
      picture(previousPage,640-viewW/2,360-viewH/2,viewW,viewH,rgb(0xffffff,1-t*t*(3-2*t)))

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
  if dirExists(root/"songs"):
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
  loadCLI()

proc pollNetwork() =
  if net == nil: return
  let before = net.phase
  net.poll()
  if net.phase == ppLobby and not net.hosting and not net.locked:
    let fp = net.remoteFingerprint
    var package: string
    if net.takeMapData(package):
      try:
        let installed = installMap(package,fp,userDir)
        var known = false
        for s in songs:
          if s.fingerprint == fp: known = true
        if not known: songs.add installed
        hostChoice = ""
        report("Map verified and installed")
      except CatchableError as err: report(err.msg)
    if fp.len > 0 and fp != hostChoice:
      hostChoice = fp
      for i,s in songs:
        if s.fingerprint == fp:
          if i notin matchesIdx: clearFilters()
          choose(i)
          break
  if net.phase == ppOffline and before != ppOffline:
    report(net.message)
    if page == playing and isDuel:
      stopMusic()
      isDuel = false
      changePage(duelPage)
  if net.phase == ppPlaying and not net.finished and page != playing:
    if chart.song.fingerprint != net.remoteFingerprint or lobbyRules().rulesKey != net.remoteRules:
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
  if name in ["mods", "palette"]:
    let w = img.call("get_width").integer.int
    let h = img.call("get_height").integer.int
    let scale = menuScale
    let pw = int((if name == "mods": 780 else: 840).float*scale)
    let ph = int((if name == "mods": 580 else: 558).float*scale)
    let popup = img.call("get_region", recti((w-pw) div 2, (h-ph) div 2, pw, ph))
    echo "CAPTURE ", name, "-detail error=", popup.call("save_png", userDir/(name & "-detail.png")).integer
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
      if pref.tablet:
        motion.call("set_position",vec(viewW*(0.5+(note.x-1)/3),viewH*(0.5+(note.y-1)/3)))
      let delta = vec((note.x-cx)/(0.018*pref.sensitivity), (note.y-cy)/(0.018*pref.sensitivity))
      motion.call("set_screen_relative", delta)
      motion.call("set_relative", delta)
      singleton("Input").call("parse_input_event", motion)
  if "--palette-test" in args:
    if frameNo < 10 or scanning or screenFrame < 4 or time-qaTime < 0.39: return
    qaTime = time
    proc pointerAt(x,y:float,click=false) =
      let pos = vec(viewW/2+(x-640)*menuScale,viewH/2+(y-360)*menuScale)
      let event = create(if click: "InputEventMouseButton" else: "InputEventMouseMotion")
      event.call("set_position",pos)
      if click:
        event.call("set_button_index",1)
        event.call("set_pressed",true)
      input(n,event)
      if click:
        event.call("set_pressed",false)
        input(n,event)
    case qaStep
    of 0:
      choose(1)
      action("mods")
      for i,speed in speedPresets:
        action("preset:" & $i)
        if pref.rules.speed != speed or popover != "mods": echo "QA FAILED speed ",i
      action("mod:8")
      if pref.rules.speed != 1.50: echo "QA FAILED custom"
    of 1:
      pointerAt(460,355,true)
      if pref.rules.speed != 0.8: echo "QA FAILED preset input"
      pointerAt(892,239,true)
    of 2:
      snapshot(n,"mods")
      pointerAt(892,239,true)
      action("dismiss")
      action("config")
      action("tab:2")
      pointerAt(1047,263)
    of 3:
      snapshot(n,"hints")
      pointerAt(1047,263,true)
      if popover != "palette": echo "QA FAILED opening picker"
    of 4:
      # Exercise dragging across the hue strip with the primary button down.
      pointerAt(389,456,true)
      let press = create("InputEventMouseButton")
      press.call("set_position",vec(viewW/2+(389-640)*menuScale,viewH/2+96*menuScale))
      press.call("set_button_index",1)
      press.call("set_pressed",true)
      input(n,press)
      let drag = create("InputEventMouseMotion")
      drag.call("set_position",vec(viewW/2-180*menuScale,viewH/2+96*menuScale))
      drag.call("set_button_mask",1)
      input(n,drag)
      if abs(draft.hsv.h-186/340)>0.001: echo "QA FAILED drag"
      press.call("set_pressed",false)
      input(n,press)
      pointerAt(498,277,true)
      if draft.selection != customPalette or draft.colors == pref.noteColors: echo "QA FAILED SV"
      pointerAt(503,217,true)
      pointerAt(399,500,true)
      for ch in "F495FF": key(0,ord(ch),false,false)
      key(enterKey,0,false,false)
      if draft.colors[1] != 0xF495FF: echo "QA FAILED hex"
    of 5:
      snapshot(n,"palette")
      pointerAt(941,573,true)
      persist()
      let saved = loadData(savePath)
      if pref.palette != customPalette or pref.customPair[1] != 0xF495FF or
          saved.profiles[0].noteColors != draft.colors: echo "QA FAILED save"
      action("palette")
      action("swapPair")
      key(escKey,0,false,false)
      if pref.customPair[1] != 0xF495FF: echo "QA FAILED cancel"
      action("tab:1")
      action("settingPage:5")
      adjust(37,1)
      adjust(37,1)
      if pref.cameraMode != reverseLock or parallax() >= 0: echo "QA FAILED reverse"
      pointerAt(1062,334)
    of 6:
      snapshot(n,"reverse")
      echo "QA PALETTE complete ",pref.noteColors," rate ",pref.rules.speed," camera ",parallax()
      quitSoon = true
    else: discard
    inc qaStep
    return
  if "--ui-test" in args:
    if frameNo<10 or scanning: return
    if screenFrame<4 or time-qaTime<0.24: return
    qaTime=time
    case qaStep
    of 0:
      snapshot(n,"wide")
      choose(1)
      action("mods")
      for item in modIcons:
        let cmd = "mod:" & $item.id
        let before = optionValue(item.id)
        action(cmd)
        if optionValue(item.id) == before or icons[item.asset].call("get_width").integer <= 0:
          echo "QA FAILED mod ", item.asset
        action(cmd)
      action("mod:20")
      action("preset:1")
    of 1:
      snapshot(n,"mods")
      action("number:46")
      for ch in "1:23.5": key(0,ord(ch),false,false)
      key(enterKey,0,false,false)
      if pref.practiceMs != 83500 or popover != "mods": echo "QA FAILED practice field ",pref.practiceMs
      action("number:8")
      for ch in "1.25": key(0,ord(ch),false,false)
      key(enterKey,0,false,false)
      if pref.rules.speed != 1.25 or popover != "mods": echo "QA FAILED custom rate"
      action("resetMods")
      if pref.practiceMs != 0: echo "QA FAILED practice reset"
      action("dismiss")
      key(79,0,false,true)
      action("settingSearch")
      for ch in "cursor": key(0,ord(ch),false,false)
    of 2:
      snapshot(n,"search")
      action("settingClear")
      action("tab:2")
      adjust(96,1)
      adjust(96,1)
      adjust(97,1)
      adjust(83,1)
      adjust(99,1)
      let old = pref
      nameEntry = "Saved"
      action("addprofile")
      if pref.name!="Saved" or pref.uiScale != old.uiScale or not pref.tablet or not pref.rainbowHud or
          data.profiles[0].name=="Saved": echo "QA FAILED profile"
      else: echo "QA PROFILE clone ok"
    of 3:
      snapshot(n,"notes")
      action("library")
      action("play")
    of 4:
      if page!=playing: return
      let drag=create("InputEventScreenDrag")
      drag.call("set_position",vec(viewW*0.75,viewH*0.25))
      input(n,drag)
      let expectedX = min(2.36875,1+0.75*viewW/min(viewW,viewH))
      if abs(cx-expectedX)>0.01 or abs(cy-0.25)>0.01: echo "QA FAILED tablet ",cx," ",cy
      else: echo "QA TABLET mapped"
      key(82,0,false,false)
      if page!=libraryPage: echo "QA FAILED give up"
      action("play")
    of 5:
      if page!=playing: return
      key(96,0,false,false)
      snapshot(n,"restart")
    of 6:
      if held.len>0: return
      if page!=playing or game.timeUs>0: echo "QA FAILED restart"
      else: echo "QA restart ok"
      key(escKey,0,false,false)
    of 7:
      snapshot(n,"leave")
      if page!=paused: echo "QA FAILED pause"
      key(escKey,0,false,false)
    of 8:
      if held.len>0: return
      if page!=libraryPage: echo "QA FAILED double Esc"
      else: echo "QA double Esc ok"
      action("favorite")
      action("favFirst")
      if songs[matchesIdx[0]].fingerprint notin pref.favorites: echo "QA FAILED favourite"
      else: echo "QA FAVOURITE first"
      quitSoon=true
    else: discard
    inc qaStep
    return
  if "--sources" in args:
    if time > 110:
      echo "QA TIMEOUT sources"
      quitSoon = true
    elif qaStep == 0 and frameNo >= 8 and not scanning:
      action("import")
      for c in collections: echo "QA SOURCE ", c.label," files=",c.files
      qaStep = 1
    elif qaStep == 1 and screenFrame > 4:
      snapshot(n,"import")
      if "--copy-test" in args:
        if collections.len > 0: action("copySongs:0")
      else:
        for i in 0..<collections.len: action("link:" & $i)
      qaStep = 2
    elif qaStep == 2 and not copying and not scanning:
      echo "QA IMPORT songs=",songs.len," rejected=",skippedCount
      if songs.len > 3:
        choose(songs.high)
        action("library")
        action("play")
        qaStep = 3
      else: quitSoon=true
    elif qaStep == 3 and page == playing and game.timeUs>100000:
      echo "QA IMPORT PLAY notes=",game.notes.len
      quitSoon = true
    return
  if "--sound-test" in args:
    if time > 12:
      echo "QA TIMEOUT audio"
      quitSoon = true
    elif qaStep == 0 and frameNo >= 8 and not scanning:
      action("config")
      action("tab:5")
      action("soundCheck")
      qaStep = 1
    elif qaStep == 1 and previewing:
      qaTime = time
      qaStep = 2
    elif qaStep == 2:
      qaScore = max(qaScore,int(audioMeter*100))
      if time-qaTime > 2.5:
        echo "QA AUDIO mix=", singleton("AudioServer").call("get_mix_rate"), " meter=",qaScore, " dB=",peakDb()
        snapshot(n,"audio")
        action("soundCheck")
        qaTime = time
        qaStep = 3
    elif qaStep == 3 and time-qaTime > 0.4:
      fx(0,pref.effects)
      qaStep = 4
    elif qaStep == 4 and time-qaTime > 0.47:
      echo "QA FX dB=", peakDb()
      quitSoon = true
    return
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
  if time > (if "--rank-host" in args or "--rank-guest" in args: 50 else: 32):
    echo "QA TIMEOUT ", qaStep
    quitSoon = true
    return
  if "--rank-import" in args:
    # One converted map in the isolated QA library, with its approved
    # revision in the loopback lobby's legacy archive.
    if scanning or frameNo < 12 or loading != idleLoad or rankOp != "": return
    case qaStep
    of 0:
      action("rankedOnly")
      doAssert matchesIdx.len == 1 and current.fingerprint != current.rankedFingerprint
      pref.favorites.add current.fingerprint
      action("rank")
      action("rankRefresh")
    of 1:
      doAssert mapIndex(rankFp) >= 0 and rankLocal(rankFp) == selected
      action("rankTab:1")
      action("rankAvailability")
      doAssert rankVisible == @[mapIndex(rankFp)]
      action("rankDownload")
      doAssert rankOp == ""
      action("rankAvailability")
      doAssert mapIndex(rankFp) notin rankVisible
      action("rankAvailability")
      doAssert rankVisible == @[mapIndex(rankFp)]
      action("back")
      doAssert autoRanked()
      key(enterKey,0,false,false)
      doAssert rankSoloMode and loading == rankLoad
    else:
      if page == playing:
        doAssert isRanked and chart.song.fingerprint == current.fingerprint
        doAssert chart.song.rankedFingerprint == rankFp
        echo "QA IMPORT ranked without download"
        quitSoon = true
      elif rankMessage != "":
        echo "QA RANK ERROR ",rankMessage
        quitSoon = true
      return
    inc qaStep
    return
  if "--rank-solo" in args:
    if scanning or frameNo < 12 or loading != idleLoad or rankOp != "" or time-qaTime < 0.6: return
    qaTime = time
    case qaStep
    of 0:
      if songs.len == 0: quitSoon = true; return
      rankOnlineCatalog = true
      rankApprovedFiles.incl current.fingerprint
      action("rankedOnly")
      doAssert matchesIdx.len == 1 and current.fingerprint in rankApprovedFiles
      action("clear")
      doAssert matchesIdx.len == 2
      let ds = singleton("DisplayServer")
      let mode = ds.call("window_get_mode").integer
      adjust(40,-1)
      doAssert ds.call("window_get_mode").integer == mode
      doAssert stamp(120_000_000,1.5) == "1:20"
    of 1:
      snapshot(n,"library-online")
      action("accountMenu")
    of 2:
      snapshot(n,"account-menu")
      action("radio")
    of 3:
      snapshot(n,"radio")
      action("radioStop")
      action("rank")
      action("rankRefresh")
    of 4:
      if not rankData.hasKey("maps"):
        echo "QA RANK ERROR ",rankMessage
        quitSoon = true
        return
      snapshot(n,"room-list")
      action("rankTab:1")
      action("rankAvailability")
      doAssert rankVisible.len == 2
      action("rankAvailability")
      doAssert rankVisible.len == 0
      action("rankClearFind")
      action("rankDifficulty")
      action("rankSort")
      doAssert rankVisible.len == 2 and rankDifficulty == 1 and rankSort == 1
    of 5:
      snapshot(n,"online-maps")
      let original = rankFp
      action("rankMap:1")
      doAssert rankFp != original
      action("rankMap:-1")
      doAssert rankFp == original and rankOp == "rooms"
      action("back")
      action("preset:4")
      action("mod:13")
      action("dismiss")
    of 6:
      snapshot(n,"library-pp")
      # Start a modded run through the same library shortcut as a player.
      pref.practiceMs = 100
      doAssert not autoRanked()
      pref.practiceMs = 0
      pref.rules.hitbox = 2.0
      doAssert not autoRanked()
      pref.rules.hitbox = DefaultHitbox
      doAssert autoRanked()
      key(enterKey,0,false,false)
      doAssert rankSoloMode and loading == rankLoad
    else:
      if page == results:
        doAssert game.rules.speed == 1.15 and game.rules.mirrorX
        echo "QA SOLO verified=",rankVerified," score=",game.score," pp=",rankData{"pp"}.getInt
        snapshot(n,"solo-results")
        action("leave")
        quitSoon = true
      elif page == rankPage and rankMessage != "":
        echo "QA RANK ERROR ",rankMessage
        quitSoon = true
      return
    inc qaStep
    return
  if "--rank-host" in args or "--rank-guest" in args:
    let host = "--rank-host" in args
    if scanning or frameNo < 9 or loading != idleLoad or rankOp != "": return
    if qaStep == 0:
      pref.name = if host: "Host" else: "Guest"
      if host:
        pref.rules.speed = 1.25
        pref.rules.mirrorY = true
      action("rank")
      action("rankRefresh")
      inc qaStep
    elif qaStep == 1 and rankData.hasKey("rooms"):
      if host:
        if not headless:
          # Click the visible control while a background list refresh is
          # pending. This also covers creating before installing a map.
          if not targets.anyIt(it.action == "rankCreate"): return
          doAssert rankLocal(rankFp) == -1
          action("rankMap:1")
          action("rankMap:-1")
          doAssert rankOp == "rooms"
          let click = create("InputEventMouseButton")
          click.call("set_position",vec(viewW/2+430*menuScale,viewH/2+192*menuScale))
          click.call("set_button_index",1)
          click.call("set_pressed",true)
          input(n,click)
          doAssert rankOp == "create"
          echo "QA CREATE clicked before download during refresh"
        else: action("rankCreate")
      elif rankData["rooms"].len > 0: action("rankJoin:0")
      else:
        if time > qaTime+0.5:
          qaTime = time
          action("rankRefresh")
        return
      inc qaStep
    elif rankMessage.len > 0:
      echo "QA RANK ERROR ",rankMessage
      quitSoon = true
    elif qaStep in [2,6] and rankCode != "":
      if qaStep == 6 and rankData{"revision"}.getInt < 3: return
      if rankLocal(rankFp) < 0:
        echo "QA RANK fetching ",rankFp
        action("rankDownload")
      else:
        action("rankReady")
        qaTime = -1
        inc qaStep
    elif qaStep in [3,7] and host and rankData["players"].len == 2 and rankAllReady():
      if qaTime < 0: qaTime = time
      if not headless and time-qaTime < 0.4: return
      snapshot(n,"room")
      action("rankStart")
      inc qaStep
    elif page == results:
      if not headless and screenFrame < 6: return
      doAssert game.rules.speed == 1.25 and game.rules.mirrorY
      echo "QA RANK verified=",rankVerified," score=",game.score," pp=",rankData{"pp"}.getInt,
        " overall=",rankData{"profile","pp"}.getInt," maps=",rankData{"profile","maps"}.getInt
      snapshot(n,"ranked-results")
      if qaStep < 5:
        action("rankAgain")
        qaStep = 5
      else:
        action("leave")
        qaStep = 9
    elif qaStep == 5 and not rankData{"live"}.getBool:
      if host: action("rankMap:1")
      qaTime = time
      inc qaStep
    elif qaStep == 9 and rankData.hasKey("leaders"):
      if rankData["leaders"].len < 2:
        if time > qaTime+1:
          action("rankRefresh")
          qaTime = time
      else:
        action("rankTab:2")
        qaTime = time
        inc qaStep
    elif qaStep == 10 and time-qaTime > 0.45:
      snapshot(n,"standings")
      echo "QA RANK standings=",rankData["leaders"].len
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
  if page == configPage and (tab == 5 or 40 in visibleSettings):
    audioMeter = max(audioMeter-dt*1.7,clamp((peakDb()+60)/60,0.0,1.0))
  tickListening()
  when not defined(rankedPreview):
    let update = pendingUpdate(pref.online and not headless and "--verify" notin args,
      time > 3 and page == libraryPage and not scanning and not connected and
      loading in {idleLoad,previewLoad} and edit == inactive and not copying and
      popover == "" and not showHelp and not pageDrag and time-lastInteraction > 1.5)
    if update != "":
      updateTag = update
      popover = "update"
      focus = -1
  takePrepared()
  if scanning and loading == idleLoad and page notin {playing, paused, results} and not net.locked:
    var lib: Library
    if takeScan(lib):
      updateLibrary(move lib)
      if page == rankPage: rankFilter()
      if pendingTape != "":
        playTape(pendingTape)
        pendingTape = ""
  checkCover()
  var response: CatalogResult
  if takeCatalog(response):
    if response.entries.len > 0:
      entries = move response.entries
      entryStart = 0
    if response.installed: scan()
    if response.message.len > 0: report(response.message)
  if saveTimer > 0:
    saveTimer-=dt
    if saveTimer <= 0: persist()
  importTick()
  tickPresence()
  pollNetwork()
  when defined(rankedPreview):
    if tickOnline(): launch()
  tickHold(n)
  if page == playing:
    syncPointer(n)
    if not outro and not headless and not isRanked and not isDuel and not isReplay and not pref.noPause and
         "--verify" notin args and not n.call("get_window").call("has_focus").boolean:
      pauseGame()
    else: stepGame(dt)
  if "--verify" in args: verify(n)
  layout(n)
  updateNotes()
  updatePreview(n)
  n.call("queue_redraw")
proc bye(n: Gd) =
  if initialized:
    initialized = false
    closeUpdates()
    stopLobby()
    closePresence()
    disconnect()
    stopCatalog()
    stopCopy()
    stopScan()
    stopLoader()
    reset previousPage
    freePreview()
    freeNotes()
    freeAlbums()
    icons.clear()
    if saveTimer > 0: persist()
    freeSound()
    setAvatar("")
    freeCanvas()
    echo "EXIT Sylphia"
entryPoint(AppHooks(ready: ready, draw: draw, tick: tick, input: input, exit: bye))
