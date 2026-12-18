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
  heldSince: float
  pointerHold: bool
proc holdDuration():float = (if held=="retry":0.55 else:0.85)
proc beginHold(cmd:string,mouse=false) =
  if held.len>0 or (cmd=="retry" and (isDuel or isRanked)): return
  held=cmd
  heldSince=time
  pointerHold=mouse
proc releaseHold(cmd:string) =
  if cmd != held: return
  held=""
  if cmd=="leave" and page==playing and not pointerHold and not isDuel and not isRanked and (not pref.noPause or isReplay):
    pauseGame()
proc checkNumberFocus(n:Gd)
proc tickHold(n:Gd) =
  checkNumberFocus(n)
  if held.len==0: return
  if page notin {playing,paused} or (not headless and "--verify" notin args and not n.call("get_window").call("has_focus").boolean):
    held=""
  elif time-heldSince >= holdDuration():
    let cmd=held
    held=""
    if cmd=="retry": launch(isReplay)
    else: leavePlay()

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
  of 25: paletteNames[pref.palette]
  of 26: flag(pref.grid)
  of 27: flag(pref.trail)
  of 28: flag(pref.guides)
  of 29: pref.parallax.fmt(1)
  of 30: ["Thin squircle", "Squircle", "Square"][pref.mesh]
  else: extraValue(id)
proc optionChanged(id: int) =
  if id == 1: fx(0, pref.effects)
  if id in [32,33,34,35,95,96]: setMode()
  if id == 40: applyMaster()
  if id == 0 and not previewing: setGain(pref.music)
  if id == 41 and previewing: setGain(pref.menu)
  dirty()
  tellPeer()

proc adjust(id, step: int) =
  template r: untyped = pref.rules
  template toggle(x: untyped) = x = not x
  template shift(x: untyped, v, lo, hi: float) = x = clamp(round((x+step.float*v)*1e6)/1e6, lo, hi)
  case id
  of 0: pref.music = clamp(pref.music+step*5, 0, 100)
  of 1: pref.effects = clamp(pref.effects+step*5, 0, 100)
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
  of 25: pref.palette = (pref.palette+step+paletteNames.len) mod paletteNames.len
  of 26: toggle(pref.grid)
  of 27: toggle(pref.trail)
  of 28: toggle(pref.guides)
  of 29: shift(pref.parallax, 0.5, 0, 50)
  of 30: pref.mesh = (pref.mesh + step + 3) mod 3
  else:
    # Recording modes are stored in descending frequency order.
    if not adjustExtra(id,if id == 89: -step else: step): return
    if not pref.online:
      if connected: disconnect()
      cancelCatalog()
  optionChanged(id)
include numeric
include mixer

var
  migrationItems: seq[SettingsSource]
  migrationIndex: int

proc refreshMigration(extra="") =
  migrationItems = settingsSources(legacyDir.parentDir,extra)
  migrationIndex = 0

proc applyProfile(i: int)
proc copyProfile(path:string) =
  if connected or data.profiles.len >= 16: return
  let incoming = migrate(path,songs)
  data.profiles.add incoming
  applyProfile(data.profiles.high)
  report("Imported settings as a new profile")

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
  finishNumber(blur=true)
  if popover == "palette":
    dropColors(paths)
    return
  if page == configPage and tab == profileTab and paths.len == 1 and not connected:
    try:
      if dirExists(paths[0]): refreshMigration(paths[0])
      else: copyProfile(paths[0])
    except CatchableError as err: report(err.msg)
    return
  if page == configPage and (tab == 3 or 24 in visibleSettings) and paths.len == 1:
    importBackdrop(paths[0])
    dirty()
    return
  if page notin {libraryPage, tapesPage, importPage} or connected or loading notin {idleLoad,previewLoad} or copying: return
  if loading == previewLoad and not radio: cancelPending()
  if paths.len == 1 and dirExists(paths[0]) and not fileExists(paths[0]/"meta.json"):
    openImport(paths[0])
    return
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

include resetsettings

proc action(cmd: string) =
  if cmd == "": return
  if numberId >= 0:
    if cmd == "number:" & $numberId: return
    finishNumber(blur=true)
  if cmd != "resetTab": resetTab = -1
  if copying:
    if cmd in ["stopCopy","back"]: cancelCopy()
    return
  if popover == "palette":
    pickerAction(cmd)
    return
  if popover != "" and cmd notin ["sort", "filter", "favOnly", "rankedOnly"] and
      not (popover == "mods" and cmd in ["number:8","number:46","keepMods"]): popover = ""
  if loading notin {idleLoad,previewLoad}:
    if cmd in ["back", "cancelLoad"]: cancelPending()
    return
  if net.locked and cmd notin ["disconnect", "back", "leave"] and page != results: return
  if cmd != "delete": confirmDelete = false
  edit = inactive
  let pair = cmd.split(':', 1)
  let i = if pair.len == 2: parseInt(pair[1]) else: 0
  try:
    if pair[0] in ["fetch","install","host","join","rank","rankSignin","rankSolo","avatarPick","accountName"] and not pref.online:
      report("Online play is disabled in Settings.")
      return
    case pair[0]
    of "resetTab":
      if resetTab == tab and time < resetUntil: restoreTab(tab)
      else:
        resetTab = tab
        resetUntil = time+3
    of "import": openImport()
    of "link":
      toggleLink(userDir,collections[i])
      findSources()
      clearFilters()
      scan()
    of "copySongs": copySource(i)
    of "findSources": findSources()
    of "sources": sourceStart = clamp(sourceStart+i,0,max(0,collections.len-3))
    of "audioDevice":
      let devices = outputDevices()
      let index = max(0,devices.find(activeDevice()))
      pref.audioOutput = devices[(index+i+devices.len) mod devices.len]
      chooseOutput(pref.audioOutput)
      outputName = activeDevice()
      dirty()
      fx(0,pref.effects)
    of "soundCheck":
      if radio: stopRadio()
      elif loading == previewLoad: cancelPending()
      elif previewing: endPreview()
      elif pref.master == 0 or pref.menu == 0: report("Raise master and preview volume to hear this test.")
      elif songs.len > 0: request(current,previewLoad)
      else: fx(3,pref.menu)
    of "image":
      pickBackdrop()
      dirty()
    of "library": changePage(libraryPage)
    of "rank":
      when defined(rankedPreview): openRank()
    of "rankSignin","rankSolo","avatarPick","accountName":
      when defined(rankedPreview):
        if connected or scanning:
          report("Finish the library scan or leave your duel first.")
          return
        openRank(true)
        if rankSession == "":
          rankAfterLogin = cmd == "rankSolo"
          rankAction("rankDiscord",0)
        elif cmd == "rankSolo": startRankedSolo()
        elif cmd == "avatarPick": chooseAvatar()
        elif cmd == "accountName":
          rankNameEntry = ""
          edit = onlineNameField
    of "rankResults":
      if isRanked and page == results: rankResultPage = 1-rankResultPage
    of "rankAgain": returnToRoom()
    of "rankRefresh","rankPlayerId","rankCreate","rankJoin","rankMap","rankRooms","rankReady","rankStart",
       "rankPrivate","rankInvite","rankCopy","rankCode","rankAddress","rankTab","rankPick",
       "rankDownload","rankReturn","rankDiscord","rankRedeem","rankCancel",
       "rankSignOut","rankPair","rankAccount","rankName","rankSaveName","rankAvatar",
       "rankRemoveAvatar","rankFind","rankClearFind","rankBrowse","rankCustom","rankChoose",
       "rankAvailability","rankDifficulty","rankSort":
      rankAction(pair[0],i)
    of "duel": changePage(duelPage)
    of "rules":
      useHostRules = false
      tellPeer()
      tab = 1
      changePage(configPage)
    of "config":
      tab = 0
      changePage(configPage)
    of "catalog":
      changePage(catalogPage)
      if not catalogBusy(): startDiscover(userDir)
    of "fetch": startDiscover(userDir, true)
    of "catSearch": edit = catalogField
    of "catClear":
      catalogQuery = ""
      entryStart = 0
    of "catOpen":
      changePage(libraryPage)
      clearFilters()
      choose(i)
    of "cancel": cancelCatalog()
    of "install": startInstall(userDir, entries[i])
    of "catpage": entryStart = max(0,entryStart+i)
    of "userdir", "openFolder": singleton("OS").call("shell_open", userDir)
    of "profile":
      tab = profileTab
      refreshMigration()
      changePage(configPage)
    of "tapes":
      refreshTapes()
      changePage(tapesPage)
    of "palette": beginPicker()
    of "tint":
      tintEntry = ""
      edit = tintField
    of "settingSearch": edit = settingField
    of "settingClear":
      settingsQuery = ""
      settingsPage = 0
    of "settingPage": settingsPage = max(0,settingsPage+i)
    of "tab":
      settingsQuery = ""
      settingsPage = 0
      endPreview()
      tab = i
      if tab == profileTab: refreshMigration()
    of "number": beginNumber(i)
    of "option": adjust(abs(i)-1, if i < 0: -1 else: 1)
    of "setprofile":
      if not connected: applyProfile((data.selected+1) mod data.profiles.len)
    of "rename":
      if not connected and nameEntry.strip.len > 0 and nameEntry.strip.len <= 64 and
          nameEntry.find({'\0'..'\31','\127'}) < 0:
        pref.name = nameEntry.strip
        nameEntry = ""
        persist()
    of "addprofile":
      if not connected and nameEntry.strip.len > 0 and data.profiles.len < 16:
        var copy = pref
        copy.name = nameEntry.strip
        copy.bests = initTable[string,Best]()
        data.profiles.add copy
        applyProfile(data.profiles.high)
    of "delete":
      if data.profiles.len > 1 and not connected:
        if confirmDelete:
          data.profiles.delete(data.selected)
          applyProfile(0)
        else: confirmDelete = true
    of "migrate":
      if migrationIndex in 0..<migrationItems.len:
        copyProfile(migrationItems[migrationIndex].path)
    of "migrationSource":
      if migrationItems.len > 0:
        migrationIndex = (migrationIndex+i+migrationItems.len) mod migrationItems.len
    of "findProfiles": refreshMigration()
    of "name": edit = nameField
    of "options", "filters","mods","accountMenu":
      popover = cmd
      focus = -1
    of "preset":
      if i in 0..speedPresets.high:
        pref.rules.speed = speedPresets[i]
        dirty()
        tellPeer()
      popover = "mods"
    of "mod":
      adjust(abs(i),if i<0: -1 else: 1)
      popover="mods"
    of "resetMods":
      let defaults=defaultRules()
      let old=pref.rules
      pref.rules=defaults
      pref.rules.hitbox=old.hitbox
      pref.rules.windowUs=old.windowUs
      pref.rules.scaleWindow=old.scaleWindow
      pref.rules.legacyHealth=old.legacyHealth
      pref.noPause=false
      pref.practiceMs=0
      dirty()
      tellPeer()
      popover="mods"
    of "dismiss": popover = ""
    of "downloadUpdate":
      popover = ""
      if pref.online: singleton("OS").call("shell_open",downloadUrl)
    of "help": showHelp = not showHelp
    of "search": edit = searchField
    of "clear": clearFilters()
    of "sort","favFirst":
      if cmd=="favFirst": sortBy = (if sortBy==5: 0 else: 5)
      else: sortBy = (sortBy+1) mod 6
      filter()
      if matchesIdx.len>0: choose(matchesIdx[0])
    of "filter":
      filterDiff = if filterDiff >= 4: -1 else: filterDiff+1
      filter()
    of "favOnly":
      onlyFav = not onlyFav
      filter()
    of "rankedOnly":
      onlyRanked = not onlyRanked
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
    of "radio":
      if not radio: startRadio()
      if radio:
        popover = "radio"
        focus = -1
    of "radioStop": stopRadio()
    of "radioPause", "radioNext", "radioPrev", "radioShuffle", "radioSeek":
      if not radio: return
      popover = "radio"
      case cmd
      of "radioPause": toggleRadioPause()
      of "radioNext": radioStep(1)
      of "radioPrev": radioStep(-1)
      of "radioShuffle":
        radioShuffle = not radioShuffle
        arrangeTracks()
      of "radioSeek":
        if previewing and audioLengthUs > 0:
          seekMusic(int64(clamp((pointerX-642)/348,0.0,0.9999)*audioLengthUs.float),0)
          if radioPaused: hold(true)
      else: discard
    of "outroSkip":
      if page == playing and outro: finish()
    of "preview":
      if connected or matchesIdx.len == 0: return
      previewAt = 0
      lastPreview = current.fingerprint
      if radio:
        if radioSong.fingerprint == current.fingerprint: toggleRadioPause()
        else: startRadio()
      elif loading == previewLoad: cancelPending()
      elif previewing: endPreview()
      else: request(current, previewLoad)
    of "folder": singleton("OS").call("shell_open", userDir/"maps")
    of "queue":
      if matchesIdx.len > 0 and queue.len < 100:
        queue.add current
        report("Queued " & current.mainTitle)
    of "clearqueue": queue.setLen(0)
    of "playqueue": startSolo(true)
    of "localPlay": startSolo()
    of "play":
      if connected: changePage(duelPage)
      elif autoRanked():
        if scanning:
          report("Finishing your library scan. Try Play again in a moment.")
          return
        openRank(true)
        startRankedSolo()
      else: startSolo()
    of "ip": edit = ipField
    of "host", "join":
      if radio: stopRadio()
      disconnect()
      net = if cmd == "host": hostPeer(pref.name) else: joinPeer(pref.name, address)
      tellPeer()
    of "disconnect": disconnect()
    of "matchRules":
      if connected and not net.hosting and net.phase == ppLobby and net.sameMap:
        sharedRules = duelRules(net.remoteRules)
        useHostRules = true
        tellPeer()
    of "downloadMap":
      if connected and not net.hosting:
        var found = false
        for i,s in songs:
          if s.fingerprint == net.remoteFingerprint:
            if i notin matchesIdx: clearFilters()
            choose(i)
            found = true
            break
        if not found: discard net.requestMap()
    of "shareMap":
      if net.mapRequested and songs.len > 0:
        try:
          if not net.sendMapData(shareMap(current)): report("Map transfer cancelled")
        except CatchableError as err:
          net.declineMap()
          report(err.msg)
    of "denyMap": net.declineMap()
    of "ready":
      if net != nil and net.matched and not net.locked and not net.transferring:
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
      if not isDuel and not isRanked:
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
      elif page == rankPage: rankBack()
      elif page == duelPage and connected: disconnect()
      elif page != libraryPage: changePage(libraryPage)
      elif query != "" or filterDiff >= 0 or onlyFav or onlyRanked: clearFilters()
      elif connected: changePage(duelPage)
      else: quitSoon = true
    of "quit": quitSoon = true
    else: discard
  except CatchableError as e: report(e.msg)

proc fieldText(): var string =
  case edit
  of searchField: return query
  of settingField: return settingsQuery
  of catalogField: return catalogQuery
  of ipField: return address
  of rankedServerField: return rankAddress
  of roomCodeField: return rankInvite
  of discordCodeField: return rankPin
  of onlineNameField: return rankNameEntry
  of onlineSearchField: return rankSearch
  of tintField: return tintEntry
  else: return nameEntry
proc key(code, unicode: int, shift, ctrl: bool) =
  if loading notin {idleLoad,previewLoad}:
    if code == escKey: cancelPending()
    return
  if popover == "palette" and pickerKey(code,unicode,shift,ctrl): return
  if ctrl and code == 79 and page notin {playing,paused,results,rankPage}:
    if popover == "palette": pickerAction("dismiss")
    if page==configPage: action("back")
    else: action("config")
    return
  if code == 4194342:
    adjust(5, 1)
    return
  if numberKey(code, unicode, ctrl): return
  if edit != inactive:
    let textLimit = case edit
      of nameField,onlineNameField: 16
      of rankedServerField: 254
      of roomCodeField: 6
      of discordCodeField: 12
      else: 48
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
      if code == enterKey and was == rankedServerField: action("rankRefresh")
      if code == enterKey and was == roomCodeField: action("rankInvite")
      if code == enterKey and was == discordCodeField: action("rankRedeem")
      if code == enterKey and was == onlineNameField: action("rankSaveName")
      if code == enterKey and was == nameField: action("addprofile")
    elif code == 4194308:
      if fieldText().len > 0: fieldText() = fieldText().runeSubStr(0, fieldText().runeLen-1)
    elif ctrl and code == 86:
      let pasted = $singleton("DisplayServer").call("clipboard_get")
      if pasted.len > 0: fieldText() = pasted.splitLines()[0].runeSubStr(0,textLimit)
    elif unicode >= 32 and unicode < 0x110000 and fieldText().runeLen < textLimit:
      fieldText().add Rune(unicode).toUTF8
    if edit == onlineSearchField: rankFilter()
    if page == libraryPage: filter()
    if page == configPage and edit == settingField: settingsPage=0
    if page == catalogPage and edit == catalogField: entryStart=0
    return
  if page == playing:
    if outro:
      if code in [32,enterKey,escKey]: finish()
    elif code == escKey:
      if isDuel or isRanked or (pref.noPause and not isReplay): beginHold("leave")
      else: pauseGame()
    elif code == 82: leavePlay()
    elif (code == 96 or unicode == 96) and not isDuel and not isRanked: action("retry")
    elif code == 32 and practiceLead > 0:
      practiceLead = 0
      seekMusic(practiceTarget,pref.offset)
    elif code == 32 and not isReplay and not isDuel and not isRanked and game.skipTargetUs > game.timeUs:
      seekMusic(game.skipTargetUs, pref.offset)
    return
  if code == escKey:
    if popover != "":
      focus = -1
      popover = ""
      return
    if page == paused:
      leavePlay()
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
    of 66: action("radio")
    of 81: action("queue")
    of 82: action("random")
    of 47: action("search")
    of 72: action("help")
    of 73: action("import")
    of 77: action("mods")
    else: discard
  elif page in {paused, results}:
    if code == 82: leavePlay()
    elif code == 96 or unicode == 96: action("retry")
    elif code in [enterKey, 32]:
      if page == paused:
        resume()
      elif isDuel: action("rematch")
      elif isRanked: action("rankAgain")
      elif queued and queue.len > 0: action("next")
      else: leavePlay()
  elif page == duelPage and code == enterKey: action("ready")
proc scrollList(step:int) =
  finishNumber(blur=true)
  case page
  of libraryPage:
    if matchesIdx.len > 0:
      let next = clamp(matchesIdx.find(selected)+step,0,matchesIdx.high)
      if matchesIdx[next] != selected: choose(matchesIdx[next])
  of catalogPage: entryStart = max(0,entryStart+6*step)
  of rankPage:
    if rankChoosing or (rankCode == "" and rankData.hasKey("rooms") and rankTab != 2):
      let stride = if rankTab == 1: 4 else: 3
      let n = if rankTab == 1: rankVisible.len else: rankData["rooms"].len
      roomOffset = clamp(roomOffset+step*stride,0,max(0,(n-1) div stride)*stride)
  of configPage: settingsPage = max(0,settingsPage+step)
  of tapesPage: action("page:" & $step)
  of importPage: action("sources:" & $step)
  else: discard

proc settingScrollGesture(e:Gd,touch,button:bool):bool
proc listGesture(kind:string,e:Gd):bool =
  if popover != "" or showHelp or page notin {libraryPage,tapesPage,configPage,catalogPage,importPage}: return
  let touch = kind in ["InputEventScreenTouch","InputEventScreenDrag"]
  let button = kind in ["InputEventMouseButton","InputEventScreenTouch"]
  if button and not touch and e.call("get_button_index").integer != 1: return
  if page == configPage and settingScrollGesture(e,touch,button): return true
  if button and e.call("is_pressed").boolean:
    if not touch and not pref.tablet: return
    if page == libraryPage and pointerX notin 76.0..523.0: return
    if page == libraryPage:
      if pointerY notin (175.0-libraryLift())..(637.0+libraryLift()): return
    elif pointerY notin 175.0..637.0: return
    pageDrag = true
    dragged = false
    pendingTap = ""
    dragY = pointerY
    for i in countdown(targets.high,0):
      if targets[i].contains(pointerX,pointerY):
        pendingTap = targets[i].action
        break
    return true
  if not pageDrag: return
  if button:
    pageDrag = false
    if not dragged and abs(pointerY-dragY)<12 and pendingTap.len>0:
      action(pendingTap)
  else:
    if abs(pointerY-dragY) >= 12: dragged = true
    let stride = if page in {configPage,catalogPage}: 88.0 else: 52.0
    let step = int((dragY-pointerY)/stride)
    if step != 0:
      dragY -= step.float*stride
      scrollList(step)
  true

proc input(n, e: Gd) =
  if not initialized: return
  lastInteraction = time
  let kind = $e.call("get_class")
  if kind == "InputEventKey":
    let code = e.call("get_keycode").integer
    if e.call("is_pressed").boolean:
      if edit != inactive or numberId >= 0 or not e.call("is_echo").boolean:
        let binding = if page in {playing,paused,results} and e.call("get_physical_keycode").integer == 96: 96 else: code
        key(binding, e.call("get_unicode").integer, e.call("is_shift_pressed").boolean, e.call(
            "is_ctrl_pressed").boolean)
    elif not pointerHold:
      if code==escKey: releaseHold("leave")
      elif code==82: releaseHold("retry")
  elif kind == "InputEventJoypadButton" and e.call("is_pressed").boolean:
    let i = e.call("get_button_index").integer
    case i
    of 0: key(enterKey, 0, false, false)
    of 1, 6:
      if page == playing: pauseGame()
      else: key(escKey, 0, false, false)
    of 11, 12: key(if page == libraryPage: (if i == 11: 4194320 else: 4194322) else: 4194306, 0, i == 11, false)
    else: discard
  elif kind == "InputEventPanGesture" and popover == "" and not showHelp:
    let dy = e.call("get_delta").point.y
    if abs(dy) > 0.1: scrollList(if dy > 0: 1 else: -1)
  elif kind in ["InputEventMouseMotion", "InputEventMouseButton", "InputEventScreenTouch",
      "InputEventScreenDrag"]:
    let touch = kind in ["InputEventScreenTouch","InputEventScreenDrag"]
    # Redot can echo the same contact as both a touch and an emulated mouse.
    if e.call("get_device").integer == -1: return
    if touch and e.call("get_index").integer != 0: return
    let p = e.call("get_position").point
    let scale = if page==playing and not outro: 1.0 else: menuScale
    pointerX = 640+(p.x.float-viewW/2)/scale
    pointerY = 360+(p.y.float-viewH/2)/scale
    if kind == "InputEventMouseButton" and volumeWheel(e): return
    if pointerHold and kind in ["InputEventMouseButton","InputEventScreenTouch"] and not e.call("is_pressed").boolean:
      held = ""
      pointerHold = false
    keyboardNav = false
    if numberId >= 0 and kind in ["InputEventMouseButton","InputEventScreenTouch"] and e.call("is_pressed").boolean:
      let same = (touch or e.call("get_button_index").integer == 1) and focus in 0..<targets.len and
        targets[focus].action == "number:" & $numberId and targets[focus].contains(pointerX,pointerY)
      if not same: finishNumber(blur=true)
    if listGesture(kind,e): return
    if popover == "palette":
      if kind in ["InputEventMouseButton","InputEventScreenTouch"] and not e.call("is_pressed").boolean:
        dragging = ""
        return
      if kind in ["InputEventMouseMotion","InputEventScreenDrag"] and dragging.len > 0:
        if kind == "InputEventMouseMotion" and (e.call("get_button_mask").integer and 1) == 0:
          dragging = ""
        else: pickerDrag(dragging)
        return
    if page == playing and not outro:
      if isReplay: return
      if touch or pref.tablet or pref.absolute:
        if touch:
          penContact = kind == "InputEventScreenDrag" or e.call("is_pressed").boolean
          lastPenAt = time
        elif penContact or time-lastPenAt < 0.06: return
        if kind != "InputEventMouseButton":
          lastAbsoluteAt = time
          aimAbsolute(pointerX-640,pointerY-360)
        return
      elif kind == "InputEventMouseMotion" and time-captureAt > 0.035:
        let delta = e.call("get_screen_relative").point
        cx+=delta.x*0.018*pref.sensitivity
        cy+=delta.y*0.018*pref.sensitivity*(if pref.invertMouse: -1 else: 1)
      clampCursor()
      path.sample(cx,cy,tickSeconds())
    elif kind in ["InputEventMouseButton", "InputEventScreenTouch"] and e.call("is_pressed").boolean:
      let buttonId = if kind == "InputEventScreenTouch": 1 else: e.call("get_button_index").integer
      if popover == "palette":
        if buttonId != 1: return
        for t in targets:
          if t.contains(pointerX,pointerY):
            action(t.action)
            return
        if pointerX notin 240.0..1040.0 or pointerY notin 48.0..623.0: action("dismiss")
        return
      if buttonId in [4, 5]:
        let step = if buttonId == 4: -1 else: 1
        if page == libraryPage and not showHelp and popover == "": navigate(step)
        if page in {tapesPage,catalogPage,importPage,rankPage} and popover == "" and not showHelp: scrollList(step)
        if page == configPage and not showHelp and popover == "": scrollList(step)
      elif buttonId == 1:
        edit = inactive
        for i in countdown(targets.high, 0):
          if targets[i].contains(pointerX, pointerY):
            action(targets[i].action)
            break
