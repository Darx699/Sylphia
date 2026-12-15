## Command dispatch shared by pointer, keyboard, controller and test runs.
const
  escKey = 4194305
  enterKey = 4194309
  optionNames = [
    ["Music", "Effects", "Audio offset", "Sensitivity", "Mouse mode", "Fullscreen", "Reduced motion",
        "Retry on fail"],
    ["Speed", "Hit window", "Hitbox", "Scale window", "Hard rock", "Mirror X", "Mirror Y", "Health model"],
    ["No fail", "Extra energy", "No regeneration", "Sudden death", "Disable pause", "Note size",
        "Cursor size", "Approach rate"],
    ["World", "Palette", "Show grid", "Cursor trail", "Approach guides", "Parallax", "Note mesh", ""]]
var
  escTime: float
  escDown: bool

proc optionName(id: int): string =
  if id >= 31: extraName(id) else: optionNames[id div 8][id mod 8]
func flag(b: bool): string = (if b: "On" else: "Off")
proc optionValue(id: int): string =
  template r: untyped = pref.rules
  case id
  of 0: $pref.music & "%"
  of 1: $pref.effects & "%"
  of 2: $pref.offset & " ms"
  of 3: pref.sensitivity.fmt(2)
  of 4: (if pref.absolute: "Absolute" else: "Relative")
  of 5: flag(pref.fullscreen)
  of 6: flag(pref.reduced)
  of 7: flag(pref.autoRetry)
  of 8: r.speed.fmt(2) & "x"
  of 9: $(r.windowUs div 1000) & " ms"
  of 10: r.hitbox.fmt(2)
  of 11: flag(r.scaleWindow)
  of 12: flag(r.hardRock)
  of 13: flag(r.mirrorX)
  of 14: flag(r.mirrorY)
  of 15: (if r.legacyHealth: "Legacy" else: "Classic")
  of 16: flag(r.noFail)
  of 17: flag(r.extraEnergy)
  of 18: flag(r.noRegen)
  of 19: flag(r.suddenDeath)
  of 20: flag(pref.noPause)
  of 21: pref.noteScale.fmt(1)
  of 22: pref.cursorScale.fmt(1)
  of 23: $pref.approach.fmt(2)
  of 24: worldName()
  of 25: ["Glacier", "Candy", "Solar"][pref.palette]
  of 26: flag(pref.grid)
  of 27: flag(pref.trail)
  of 28: flag(pref.guides)
  of 29: pref.parallax.fmt(1)
  of 30: ["Thin squircle", "Squircle", "Square"][pref.mesh]
  else: extraValue(id)
proc adjust(id, step: int) =
  template r: untyped = pref.rules
  template toggle(x: untyped) = x = not x
  template shift(x: untyped, v, lo, hi: float) = x = clamp(round((x+step.float*v)*100)/100, lo, hi)
  case id
  of 0: pref.music = clamp(pref.music+step*5, 0, 100)
  of 1:
    pref.effects = clamp(pref.effects+step*5, 0, 100)
    fx(0, pref.effects)
  of 2: pref.offset = clamp(pref.offset+step*5, -2000, 2000)
  of 3: shift(pref.sensitivity, 0.05, 0.01, 10)
  of 4: toggle(pref.absolute)
  of 5:
    toggle(pref.fullscreen)
    if not pref.fullscreen: pref.borderless = false
    setMode()
  of 6: toggle(pref.reduced)
  of 7: toggle(pref.autoRetry)
  of 8: shift(r.speed, 0.05, 0.25, 4)
  of 9: r.windowUs = clamp(r.windowUs+step*5000, 5000, 250000)
  of 10: shift(r.hitbox, 0.05, 0.05, 5)
  of 11: toggle(r.scaleWindow)
  of 12: toggle(r.hardRock)
  of 13: toggle(r.mirrorX)
  of 14: toggle(r.mirrorY)
  of 15: toggle(r.legacyHealth)
  of 16:
    toggle(r.noFail)
    r.suddenDeath = false
    r.extraEnergy = false
    r.noRegen = false
  of 17:
    toggle(r.extraEnergy)
    r.noFail = false
    r.suddenDeath = false
  of 18:
    toggle(r.noRegen)
    r.noFail = false
    r.suddenDeath = false
  of 19:
    toggle(r.suddenDeath)
    r.noFail = false
    r.extraEnergy = false
    r.noRegen = false
  of 20: toggle(pref.noPause)
  of 21: shift(pref.noteScale, 0.1, 0.05, 10)
  of 22: shift(pref.cursorScale, 0.1, 0.05, 10)
  of 23: shift(pref.approach, 1, 0.05, 120)
  of 24:
    let count = 4+worldsList.len
    switchWorld((pref.world+step+count) mod count)
  of 25: pref.palette = (pref.palette+step+3) mod 3
  of 26: toggle(pref.grid)
  of 27: toggle(pref.trail)
  of 28: toggle(pref.guides)
  of 29: shift(pref.parallax, 0.5, 0, 50)
  of 30: pref.mesh = (pref.mesh + step + 3) mod 3
  else:
    if not adjustExtra(id,step): return
    if not pref.online:
      if connected: disconnect()
      cancelCatalog()
    if id in [32,33,34,35,40,95]: setMode()
  dirty()
  tellPeer()
proc applyProfile(i: int) =
  data.selected = i
  refreshWorld()
  nameEntry = ""
  edit = inactive
  confirmDelete = false
  filter()
  setMode()
  persist()
proc dropped(paths: seq[string]) =
  if page == configPage and tab == 3 and paths.len == 1:
    importBackdrop(paths[0])
    dirty()
    return
  if page notin {libraryPage, tapesPage} or connected or loading != idleLoad: return
  endPreview()
  try:
    var audio, source: string
    for p in paths:
      if p.splitFile.ext.toLowerAscii in [".mp3", ".ogg", ".wav"]: audio = p
      elif source == "": source = p
    if source.splitFile.ext.toLowerAscii == ".sspre":
      playTape(source)
    elif source != "":
      let added = importContent(source, userDir, audio)
      report("Imported " & $added.len & " chart(s)")
      changePage(libraryPage)
      clearFilters()
      scan()
  except CatchableError as e: report(e.msg)

proc action(cmd: string) =
  if cmd == "": return
  if popover != "" and cmd notin ["sort", "filter", "favOnly"]: popover = ""
  if loading != idleLoad:
    if cmd in ["back", "cancelLoad"]: cancelPending()
    return
  if net.locked and cmd notin ["disconnect", "back", "leave"] and page != results: return
  if cmd != "delete": confirmDelete = false
  edit = inactive
  let pair = cmd.split(':', 1)
  let i = if pair.len == 2: parseInt(pair[1]) else: 0
  try:
    if pair[0] in ["catalog","fetch","install","host","join"] and not pref.online:
      report("Online play is disabled in Settings.")
      return
    case pair[0]
    of "image":
      pickBackdrop()
      dirty()
    of "library": changePage(libraryPage)
    of "duel": changePage(duelPage)
    of "rules":
      tab = 1
      changePage(configPage)
    of "config":
      tab = 0
      changePage(configPage)
    of "catalog":
      changePage(catalogPage)
      if entries.len == 0: startCatalog(userDir)
    of "fetch": startCatalog(userDir, true)
    of "cancel": cancelCatalog()
    of "install": startInstall(userDir, entries[i])
    of "catpage": entryStart = clamp(entryStart+i, 0, max(0, entries.len-6))
    of "userdir": singleton("OS").call("shell_open", userDir)
    of "profile":
      tab = 4+extraTabs.len
      changePage(configPage)
    of "tapes":
      refreshTapes()
      changePage(tapesPage)
    of "tint":
      tintEntry = ""
      edit = tintField
    of "tab": tab = i
    of "option": adjust(abs(i)-1, if i < 0: -1 else: 1)
    of "setprofile":
      if not connected: applyProfile((data.selected+1) mod data.profiles.len)
    of "addprofile":
      if not connected and nameEntry.strip.len > 0 and data.profiles.len < 16:
        data.profiles.add fresh(nameEntry.strip)
        applyProfile(data.profiles.high)
    of "delete":
      if data.profiles.len > 1 and not connected:
        if confirmDelete:
          data.profiles.delete(data.selected)
          applyProfile(0)
        else: confirmDelete = true
    of "migrate":
      if data.profiles.len < 16 and not connected:
        data.profiles.add migrate(legacyDir, songs)
        applyProfile(data.profiles.high)
        report("Imported settings as a new profile")
    of "name": edit = nameField
    of "options", "filters": popover = cmd
    of "dismiss": popover = ""
    of "help": showHelp = not showHelp
    of "search": edit = searchField
    of "clear": clearFilters()
    of "sort":
      sortBy = (sortBy+1) mod 5
      filter()
    of "filter":
      filterDiff = if filterDiff >= 4: -1 else: filterDiff+1
      filter()
    of "favOnly":
      onlyFav = not onlyFav
      filter()
    of "favorite":
      if matchesIdx.len > 0:
        pref.toggleFavorite(current.fingerprint)
        filter()
        dirty()
    of "choose": choose(i)
    of "random":
      if matchesIdx.len > 0: choose(matchesIdx.sample())
    of "refresh":
      endPreview()
      refreshWorld()
      scan()
    of "preview":
      if previewing: endPreview()
      elif matchesIdx.len > 0: request(current, previewLoad)
    of "folder": singleton("OS").call("shell_open", userDir/"maps")
    of "queue":
      if matchesIdx.len > 0 and queue.len < 100:
        queue.add current
        report("Queued " & current.mainTitle)
    of "clearqueue": queue.setLen(0)
    of "playqueue": startSolo(true)
    of "play":
      if connected: changePage(duelPage)
      else: startSolo()
    of "ip": edit = ipField
    of "host", "join":
      disconnect()
      net = if cmd == "host": hostPeer(pref.name) else: joinPeer(pref.name, address)
      tellPeer()
    of "disconnect": disconnect()
    of "ready":
      if net != nil and net.matched and not net.locked:
        if not net.ready: request(current, duelLoad)
        else: net.toggleReady()
    of "rematch":
      if net != nil and net.phase == ppResults:
        net.rematch()
        isDuel = false
        changePage(duelPage)
    of "next": startSolo(true)
    of "watch": playTape(latestTape)
    of "tape": playTape(tapes[i])
    of "page": tapeStart = clamp(tapeStart+i, 0, max(0, tapes.len-6))
    of "resume": resume()
    of "retry":
      if not isDuel:
        if queued and page == results:
          total.score-=game.score
          total.hits-=game.hits
          total.misses-=game.misses
          dec total.maps
        launch(isReplay)
    of "leave": leavePlay()
    of "back":
      if showHelp: showHelp = false
      elif page in {paused, results}: leavePlay()
      elif page == duelPage and connected: disconnect()
      elif page != libraryPage: changePage(libraryPage)
      elif query != "" or filterDiff >= 0 or onlyFav: clearFilters()
      elif connected: changePage(duelPage)
      else: quitSoon = true
    of "quit": quitSoon = true
    else: discard
  except CatchableError as e: report(e.msg)

proc fieldText(): var string =
  case edit
  of searchField: return query
  of ipField: return address
  of tintField: return tintEntry
  else: return nameEntry
proc key(code, unicode: int, shift, ctrl: bool) =
  if loading != idleLoad:
    if code == escKey: cancelPending()
    return
  if code == 4194342:
    adjust(5, 1)
    return
  if edit != inactive:
    if code in [enterKey, escKey, 4194306]:
      let was = edit
      edit = inactive
      if code == enterKey and was == tintField:
        let color = tintEntry.strip(chars={'#',' '})
        if color.len == 6 and color.allCharsInSet(HexDigits):
          pref.cursorColor = parseHexInt(color)
          pref.cursorMode = 0
          dirty()
        else: report("Use a six-digit RGB colour, e.g. #8ACBFF")
      if code == enterKey and was == ipField: action("join")
      if code == enterKey and was == nameField: action("addprofile")
    elif code == 4194308:
      if fieldText().len > 0: fieldText() = fieldText().runeSubStr(0, fieldText().runeLen-1)
    elif ctrl and code == 86:
      let pasted = $singleton("DisplayServer").call("clipboard_get")
      if pasted.len > 0: fieldText() = pasted.splitLines()[0].runeSubStr(0, if edit == nameField: 16 else: 48)
    elif unicode >= 32 and unicode < 0x110000 and fieldText().runeLen < (if edit == nameField: 16 else: 48):
      fieldText().add Rune(unicode).toUTF8
    if page == libraryPage: filter()
    return
  if page == playing:
    if code == escKey:
      escDown = true
      escTime = time
      pauseGame()
    elif code == 82 and not isDuel: action("retry")
    elif code == 32 and not isReplay and not isDuel and game.skipTargetUs > game.timeUs:
      seekMusic(game.skipTargetUs, pref.offset)
    return
  if code == escKey:
    if popover != "":
      popover = ""
      return
    if page == paused:
      escDown = false
      resume()
    else: action("back")
    return
  if code == 4194306 and targets.len > 0:
    keyboardNav = true
    focus = (focus+(if shift: -1 else: 1)+targets.len) mod targets.len
    return
  if code in [enterKey, 32] and keyboardNav and focus in 0..<targets.len:
    action(targets[focus].action)
    return
  if popover != "": return
  if showHelp:
    action("help")
    return
  if page == libraryPage:
    case code
    of 4194320, 4194319: navigate(-1)
    of 4194322, 4194321: navigate(1)
    of enterKey, 32: action("play")
    of 70: action("favorite")
    of 80: action("preview")
    of 81: action("queue")
    of 82: action("random")
    of 47: action("search")
    of 72: action("help")
    else: discard
  elif page in {paused, results}:
    if code == 82: action("retry")
    elif code in [enterKey, 32]:
      if page == paused:
        escDown = false
        resume()
      elif isDuel: action("rematch")
      elif queued and queue.len > 0: action("next")
      else: leavePlay()
  elif page == duelPage and code == enterKey: action("ready")
proc input(n, e: Gd) =
  if not initialized: return
  let kind = $e.call("get_class")
  if kind == "InputEventKey":
    let code = e.call("get_keycode").integer
    if e.call("is_pressed").boolean:
      if edit != inactive or not e.call("is_echo").boolean:
        key(code, e.call("get_unicode").integer, e.call("is_shift_pressed").boolean, e.call(
            "is_ctrl_pressed").boolean)
    elif code == escKey: escDown = false
  elif kind == "InputEventJoypadButton" and e.call("is_pressed").boolean:
    let i = e.call("get_button_index").integer
    case i
    of 0: key(enterKey, 0, false, false)
    of 1, 6: key(escKey, 0, false, false)
    of 11, 12: key(if page == libraryPage: (if i == 11: 4194320 else: 4194322) else: 4194306, 0, i == 11, false)
    else: discard
  elif kind in ["InputEventMouseMotion", "InputEventMouseButton", "InputEventScreenTouch",
      "InputEventScreenDrag"]:
    let p = e.call("get_position").point
    pointerX = p.x
    pointerY = p.y
    keyboardNav = false
    if page == playing:
      if isReplay: return
      if pref.absolute or kind.startsWith("InputEventScreen"):
        cx = 1+(pointerX-640)*pref.absoluteScale/fieldUnit()
        cy = 1+(pointerY-360)*pref.absoluteScale/fieldUnit()
      elif kind == "InputEventMouseMotion" and time-captureAt > 0.035:
        let delta = e.call("get_screen_relative").point
        cx+=delta.x*0.018*pref.sensitivity
        cy+=delta.y*0.018*pref.sensitivity*(if pref.invertMouse: -1 else: 1)
      clampCursor()
      path.sample(cx,cy,tickSeconds())
    elif kind in ["InputEventMouseButton", "InputEventScreenTouch"] and e.call("is_pressed").boolean:
      let buttonId = if kind == "InputEventScreenTouch": 1 else: e.call("get_button_index").integer
      if buttonId in [4, 5]:
        let step = if buttonId == 4: -1 else: 1
        if page == libraryPage and not showHelp and popover == "": navigate(step)
        if page == tapesPage: action("page:" & $step)
        if page == configPage and tab < 4+extraTabs.len and not showHelp:
          for j in 0..7:
            let x = 60.0+float(j div 4)*566
            let y = 292.0+float(j mod 4)*78
            if pointerX in x..x+544 and pointerY in y..y+65:
              let id = rows[tab][j]
              if id >= 0 and (id == 46 or optionValue(id) notin ["On","Off"]): adjust(id,-step)
              break
      elif buttonId == 1:
        edit = inactive
        for i in countdown(targets.high, 0):
          if targets[i].contains(pointerX, pointerY):
            action(targets[i].action)
            break
