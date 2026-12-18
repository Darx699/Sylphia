## Included by client. Restore saved official sign-ins when online is enabled.
import std/json
import lobbyhttp, lobbywire, digest, sessionstore

var
  rankUrl, rankAddress, rankKey, rankCode, rankFp, rankOp, rankMessage, rankTrace, rankInvite: string
  rankData = newJObject()
  rankCatalogue = newJArray()
  rankSent, rankPoll: float
  rankDelay, roomOffset, rankResultPage, rankTab, rankRetries: int
  rankLast: int64
  rankPrepared, rankVerified, rankConfirm, rankPrivate: bool
  rankSession, rankAccountId, rankUsername, rankProof, rankPin:string
  resumeToken:string
  resumeAt:float
  resumeManage:bool
  rankIndices:Table[string,int]
  rankSoloMode, rankAfterLogin, rankCustom, rankOnlineCatalog, rankChoosing:bool
  rankNameEntry, rankSearch:string
  rankRoomRefresh:float
  rankApprovedFiles:HashSet[string]
  rankLocalFiles:Table[string,int]
  rankVisible:seq[int]
  rankRules = defaultRules()
  rankAvailability, rankDifficulty, rankSort:int

const
  availabilityLabels = ["All maps","Installed","Downloadable","Liked"]
  difficultyLabels = ["All difficulties","Under 30 pp","30–74 pp","75–149 pp","150–249 pp","250+ pp"]
  rankSortLabels = ["Installed first","Title A–Z","Highest PP","Lowest PP","Shortest","Longest"]

proc selectedRankRules():Rules =
  # Carry the popup mods while keeping judgment geometry and HP standardized.
  result = pref.rules
  result.hitbox = DefaultHitbox
  result.windowUs = DefaultWindowUs
  result.scaleWindow = true
  result.legacyHealth = false

proc rankRuleLabel(r:Rules):string =
  result = r.speed.fmt(2) & "×"
  if r.hardRock: result.add "   HR"
  if r.mirrorX: result.add "   MX"
  if r.mirrorY: result.add "   MY"
  if r.noRegen: result.add "   NR"
  if r.noFail: result.add "   NF"
  if r.extraEnergy: result.add "   HP+"
  if r.suddenDeath: result.add "   SD"

const legacyHashList = staticRead("legacy_hashes.txt")
let bundledRanked = block:
  var ids:Table[string,string]
  for line in legacyHashList.splitLines:
    if line.len > 65: ids[line[0..<64]] = line[65..^1]
  ids

proc fromDiscover(fp:string):bool =
  rankUrl == officialLobby and fp in bundledRanked and bundledRanked[fp] != "-"

proc isApproved(fp:string):bool =
  if rankOnlineCatalog: fp in rankApprovedFiles
  else: fp in bundledRanked

proc autoRanked():bool =
  when defined(rankedPreview):
    let signed = (rankSession != "" and rankUrl == officialLobby) or
      ("--verify" in args and rankUrl == localLobby)
    result = signed and pref.online and not connected and matchesIdx.len > 0 and
      selected in 0..<songs.len and isApproved(current.rankedFingerprint) and
      pref.rules.rankedRules and pref.practiceMs == 0 and abs(pref.offset) <= 250

proc rankBusy():bool =
  # Background list/room refreshes are disposable. User actions take priority.
  rankOp notin ["","poll","rooms"]

func matchesRank(song:Song,fp:string):bool =
  song.fingerprint == fp or song.rankedFingerprint == fp

proc rankFilter() =
  rankLocalFiles.clear()
  var liked = pref.favorites.toHashSet
  for i,song in songs:
    # Prefer an exact download, but keep likes from all converted copies.
    rankLocalFiles[song.fingerprint] = i
    let approved = song.rankedFingerprint
    if approved notin rankLocalFiles: rankLocalFiles[approved] = i
    if song.fingerprint in liked: liked.incl approved
  rankVisible.setLen(0)
  let terms = rankSearch.toLowerAscii.splitWhitespace()
  for installed in [true,false]:
    for i in 0..<rankCatalogue.len:
      let row = rankCatalogue[i]
      let fp = row{"fp"}.getStr
      if (fp in rankLocalFiles) != installed: continue
      if rankAvailability == 1 and not installed: continue
      if rankAvailability == 2 and (installed or not (row{"download"}.getBool or fromDiscover(fp))): continue
      if rankAvailability == 3 and fp notin liked: continue
      let pp = row{"basePP"}.getInt(-1)
      let tier = if pp < 0: 0 elif pp < 30: 1 elif pp < 75: 2 elif pp < 150: 3 elif pp < 250: 4 else: 5
      if rankDifficulty != 0 and tier != rankDifficulty: continue
      if terms.len > 0:
        var title = row{"title"}.getStr.toLowerAscii
        if installed: title.add " " & songs[rankLocalFiles[fp]].creator.toLowerAscii
        if not terms.allIt(it in title): continue
      rankVisible.add i
  if rankSort > 0:
    rankVisible.sort(proc(a,b:int):int =
      let x = rankCatalogue[a]
      let y = rankCatalogue[b]
      case rankSort
      of 2: result = cmp(y{"basePP"}.getInt,x{"basePP"}.getInt)
      of 3: result = cmp(x{"basePP"}.getInt,y{"basePP"}.getInt)
      of 4: result = cmp(x{"seconds"}.getInt,y{"seconds"}.getInt)
      of 5: result = cmp(y{"seconds"}.getInt,x{"seconds"}.getInt)
      else: discard
      if result == 0: result = cmpIgnoreCase(x{"title"}.getStr,y{"title"}.getStr))
  roomOffset = 0

proc clearDiscord() =
  setAvatar("")
  rankOnlineCatalog = false
  rankApprovedFiles.clear()
  rankNameEntry = ""
  rankChoosing = false
  rankSoloMode = false
  rankSession = ""
  rankAccountId = ""
  rankUsername = ""
  rankProof = ""
  rankPin = ""
  if edit == discordCodeField: edit = inactive

proc serverAddress():string =
  rankAddress.strip().strip(leading=false,chars={'/'})

proc rankLocal(fp:string):int =
  let index = rankLocalFiles.getOrDefault(fp,-1)
  if index in 0..<songs.len and songs[index].matchesRank(fp): return index
  for i,s in songs:
    if s.matchesRank(fp): return i
  return -1

proc mapIndex(fp:string):int =
  if rankCatalogue.len == 0: return -1
  return rankIndices.getOrDefault(fp,-1)

proc rankAllReady():bool =
  let players = rankData{"players"}
  if players == nil or players.len == 0: return false
  for p in players:
    if not p{"ready"}.getBool: return false
  true

proc loadRankKey() =
  if rankKey == "":
    let path = userDir/("ranked-" & sha256Hex(rankUrl)[0..15] & ".key")
    if symlinkExists(path): raise newException(IOError,"Invalid ranked key file")
    if not fileExists(path): writeFile(path,newKey())
    if getFileSize(path) != 64: raise newException(IOError,"Invalid ranked key")
    let key = readFile(path)
    if not key.allCharsInSet(HexDigits): raise newException(IOError,"Invalid ranked key")
    rankKey = key

proc rankSend(op:string,code="",next="") =
  if rankBusy(): return
  if op in ["submit","poll","return"] and rankCode == "": return
  loadRankKey()
  let name = (if pref.name.len > 0: pref.name else: "Player").replace("[","(").replace("{","(").runeSubStr(0,16)
  let header = %*{"v":lobbyVersion,"key":rankKey,"name":name,"op":op,
    "fp":(if op == "join" and next == "invite": "" else: rankFp),
    "next":next,"private":rankPrivate,"revision":rankData{"revision"}.getInt,
    "code":(if code.len > 0 and op != "setAvatar": code else: rankCode),
    "ticket":(if op == "submit": rankData{"ticket"}.getStr else: "")}
  if rankSession != "" or op.startsWith("discord"):
    if rankUrl != officialLobby or "--verify" in args: return
    if op == "discordLogin":
      header["proof"] = %rankProof
      header["pin"] = %rankPin.strip()
      header["remember"] = %defined(windows)
    elif op == "discordResume":
      header["session"] = %resumeToken
    else:
      header["session"] = %rankSession
  if op == "setName": header["display"] = %rankNameEntry.strip()
  if op == "poll" and page == playing and not rankConfirm: header["playing"] = %true
  if op in ["solo","create"]:
    rankRules = selectedRankRules()
    header["rules"] = %rankRules.rulesKey
  elif op in ["join","ready"]:
    header["rules"] = %rankRules.rulesKey
  var body = $header & "\n"
  if op == "setAvatar": body.add code
  if op == "submit":
    body.add rankTrace
    rankMessage = "Verifying run…"
  rankSent = tickSeconds()
  rankOp = op
  sendLobby(rankUrl,move body,if op == "download": rankFp else: "",userDir)

proc resumeDiscord() =
  # Never mark the account as signed in until the official server accepts
  # the saved session and returns the current display name and picture.
  resumeAt = Inf
  if headless or "--verify" in args or rankUrl notin ["",officialLobby]: return
  resumeToken = readSession(userDir)
  if resumeToken == "": return
  rankUrl = officialLobby
  rankAddress = officialLobby
  resumeManage = false
  try:
    rankSend("discordResume")
  except CatchableError:
    rankOp = ""
    resumeToken = ""

proc uploadAvatar(encoded:string) =
  if rankSession != "" and rankUrl == officialLobby and rankOp == "":
    rankSend("setAvatar",encoded)

proc openRank(manage=false) =
  if connected or scanning: return
  rankSoloMode = false
  rankAfterLogin = false
  rankChoosing = false
  rankCustom = false
  rankSearch = ""
  rankNameEntry = if rankUsername.len > 0: rankUsername.runeSubStr(0,16) else: ""
  if rankAddress == "":
    rankAddress = if "--verify" in args: localLobby else: officialLobby
    let file = userDir/"ranked_url.txt"
    if fileExists(file) and "--verify" notin args and getFileSize(file) <= 256:
      rankAddress = readFile(file).strip()
  if radio: stopRadio()
  if rankOp == "discordResume":
    resumeManage = manage
  else:
    cancelLobby()
    rankOp = ""
  rankProof = ""
  rankPin = ""
  rankKey = ""
  rankCode = ""
  rankInvite = ""
  rankMessage = ""
  rankData = newJObject()
  rankCatalogue = newJArray()
  roomOffset = 0
  rankTab = 0
  rankFp = if selected in 0..<songs.len: current.rankedFingerprint else: ""
  changePage(rankPage)
  if rankSession != "" and not manage: rankSend("browse")

proc startRankedSolo() =
  if not pref.online or selected notin 0..<songs.len or not isApproved(current.rankedFingerprint): return
  if abs(pref.offset) > 250:
    report("Ranked requires an audio offset between -250 and +250 ms.")
    return
  rankSoloMode = true
  rankRules = selectedRankRules()
  rankPrepared = false
  rankAfterLogin = false
  rankFp = current.rankedFingerprint
  rankData = newJObject()
  rankCode = ""
  rankMessage = ""
  request(current,rankLoad)

proc rankBack() =
  if rankOp in ["submit","discordLogout"]: return
  rankChoosing = false
  rankTab = 0
  cancelLobby()
  if rankOp == "discordResume":
    resumeToken = ""
    resumeAt = time+3
  rankOp = ""
  rankPrepared = false
  rankVerified = false
  rankConfirm = false
  rankTrace = ""
  rankMessage = ""
  if rankSoloMode:
    if rankCode != "": rankSend("leave")
    rankCode = ""
    rankSoloMode = false
    rankData = newJObject()
    changePage(libraryPage)
    return
  if rankCode != "":
    rankSend("leave")
    rankCode = ""
    rankData = newJObject()
  else:
    changePage(libraryPage)

proc leaveRanked() =
  if rankOp == "submit": return
  stopMusic()
  outro = false
  isRanked = false
  changePage(rankPage)
  rankBack()

proc returnToRoom() =
  if not isRanked or page != results or rankOp notin ["","poll"]: return
  if rankSoloMode:
    isRanked = false
    changePage(rankPage)
    startRankedSolo()
    return
  if rankCode == "":
    isRanked = false
    changePage(rankPage)
    return
  rankPrepared = false
  rankVerified = false
  rankConfirm = false
  rankTrace = ""
  rankMessage = ""
  isRanked = false
  changePage(rankPage)
  rankSend(if rankPoll == Inf: "poll" else: "return")

proc rankAction(cmd:string,i:int) =
  if page != rankPage or rankBusy(): return
  rankMessage = ""
  case cmd
  of "rankCustom":
    rankCustom = not rankCustom
  of "rankName": edit = onlineNameField
  of "rankSaveName":
    if rankSession != "" and rankNameEntry.strip != "": rankSend("setName")
  of "rankAvatar":
    if rankSession != "": chooseAvatar()
  of "rankRemoveAvatar":
    if rankSession != "": uploadAvatar("")
  of "rankFind": edit = onlineSearchField
  of "rankAvailability":
    rankAvailability = (rankAvailability+1) mod availabilityLabels.len
    rankFilter()
  of "rankDifficulty":
    rankDifficulty = (rankDifficulty+1) mod difficultyLabels.len
    rankFilter()
  of "rankSort":
    rankSort = (rankSort+1) mod rankSortLabels.len
    rankFilter()
  of "rankClearFind":
    rankSearch = ""
    rankAvailability = 0
    rankDifficulty = 0
    rankSort = 0
    rankFilter()
  of "rankBrowse":
    rankSend("browse")
  of "rankRefresh","rankPlayerId","rankDiscord":
    if cmd == "rankDiscord": rankAddress = officialLobby
    let url = serverAddress()
    if rankProof != "" or (rankSession != "" and url != officialLobby): return
    if not validLobbyUrl(url) or ("--verify" in args and url != localLobby):
      rankMessage = "Use an HTTPS origin or http://127.0.0.1:38472"
      return
    if url != rankUrl:
      rankKey = ""
      rankUrl = url
    if cmd == "rankDiscord":
      if url != officialLobby or rankSession != "": return
      rankProof = newKey()
      rankPin = ""
      edit = discordCodeField
      singleton("OS").call("shell_open",officialLobby & "/auth/discord/start?challenge=" & sha256Hex(rankProof))
    elif cmd == "rankPlayerId":
      loadRankKey()
      let id = if rankSession != "": rankAccountId else: sha256Hex(rankKey)
      singleton("DisplayServer").call("clipboard_set",id)
      report("Player ID copied for this server")
    else:
      rankSend("browse")
  of "rankAddress":
    if rankSession == "" and rankProof == "": edit = rankedServerField
  of "rankPair": edit = discordCodeField
  of "rankCancel":
    rankAfterLogin = false
    clearDiscord()
  of "rankRedeem":
    if rankProof == "" or rankUrl != officialLobby: return
    if rankPin.len != 12 or not rankPin.allCharsInSet(HexDigits):
      rankMessage = "Paste the 12 characters shown in your browser."
    else:
      edit = inactive
      rankSend("discordLogin")
  of "rankSignOut":
    if rankSession != "":
      resumeAt = Inf
      if not forgetSession(userDir): report("Couldn't clear saved sign-in. Check folder permissions.")
      rankSend("discordLogout")
  of "rankAccount":
    if rankCode == "":
      if rankOp == "rooms":
        cancelLobby()
        rankOp = ""
      rankNameEntry = if rankUsername.len > 0: rankUsername.runeSubStr(0,16) else: ""
      rankData = newJObject()
  of "rankChoose":
    rankChoosing = not rankChoosing
    rankTab = if rankChoosing: 1 else: 0
    rankSearch = ""
    rankFilter()
  of "rankCode": edit = roomCodeField
  of "rankInvite":
    let code = rankInvite.strip().toLowerAscii()
    if code.len == 6 and code.allCharsInSet(HexDigits): rankSend("join",code,"invite")
    else: rankMessage = "Enter the six characters of the room code."
  of "rankCopy":
    singleton("DisplayServer").call("clipboard_set",rankCode)
    report("Room code copied")
  of "rankPrivate": rankPrivate = not rankPrivate
  of "rankTab":
    rankTab = clamp(i,0,2)
    if rankTab == 1: rankFilter()
    roomOffset = 0
  of "rankCreate":
    if rankCode == "" and mapIndex(rankFp) >= 0: rankSend("create")
  of "rankJoin":
    let rooms = rankData{"rooms"}
    if rooms != nil and i in 0..<rooms.len:
      rankFp = rooms[i]{"fp"}.getStr
      rankSend("join",rooms[i]{"code"}.getStr)
  of "rankMap","rankPick":
    if rankCatalogue.len == 0: return
    let index = if cmd == "rankPick": i else: (mapIndex(rankFp)+i+rankCatalogue.len) mod rankCatalogue.len
    if index notin 0..<rankCatalogue.len: return
    let fp = rankCatalogue[index]{"fp"}.getStr
    if rankCode != "":
      if rankData{"owner"}.getBool and not rankData{"live"}.getBool:
        rankChoosing = false
        rankTab = 0
        rankSend("select",next=fp)
    else:
      rankFp = fp
      rankData["board"] = newJArray()
      rankSend("rooms")
  of "rankDownload":
    if scanning or rankLocal(rankFp) >= 0: return
    let index = mapIndex(rankFp)
    if index >= 0 and rankCatalogue[index]{"download"}.getBool:
      rankSend("download")
    elif index >= 0 and fromDiscover(rankFp) and not scanning and not catalogBusy():
      installRanked(userDir,bundledRanked[rankFp],rankFp,rankCatalogue[index]{"title"}.getStr)
  of "rankRooms": roomOffset = max(0,roomOffset+i)
  of "rankReady":
    if rankData{"ready"}.getBool:
      rankPrepared = false
      rankSend("unready")
    elif abs(pref.offset) > 250:
      rankMessage = "Ranked requires an audio offset between -250 and +250 ms."
    else:
      let index = rankLocal(rankFp)
      if index >= 0: request(songs[index],rankLoad)
  of "rankStart":
    if rankPrepared and rankAllReady(): rankSend("start")
  of "rankReturn": rankSend("return")
  else: discard

template requireRank(ok:bool) =
  if not (ok): raise newException(ValueError,"Malformed lobby reply")

proc readCatalogue(response:JsonNode) =
  requireRank response["rooms"].kind == JArray and response["rooms"].len <= 32
  requireRank response["maps"].kind == JArray and response["maps"].len <= 8192
  requireRank response["leaders"].kind == JArray and response["leaders"].len <= 8
  var hashes = initHashSet[string]()
  for m in response["maps"]:
    let fp = m{"fp"}.getStr
    requireRank fp.len == 64 and fp.allCharsInSet(HexDigits) and fp notin hashes
    hashes.incl fp
  for room in response["rooms"]:
    let code = room{"code"}.getStr
    requireRank code.len == 6 and code.allCharsInSet(HexDigits) and room{"fp"}.getStr in hashes
  rankCatalogue = response["maps"]
  rankIndices.clear()
  for i in 0..<rankCatalogue.len: rankIndices[rankCatalogue[i]["fp"].getStr] = i
  rankRoomRefresh = time+6
  if rankUrl == officialLobby:
    rankOnlineCatalog = true
    rankApprovedFiles = hashes
    if onlyRanked: filter()
  rankFilter()
  rankData = response
  if rankCatalogue.len == 0:
    rankFp = ""
    return
  if rankAfterLogin:
    rankAfterLogin = false
    if selected in 0..<songs.len and current.rankedFingerprint in hashes:
      startRankedSolo()
      return
  let existing = response{"membership","code"}.getStr
  if existing.len == 6 and existing.allCharsInSet(HexDigits):
    rankSend("join",existing,"invite")
    return
  if roomOffset >= (if rankTab == 1: rankCatalogue.len else: response["rooms"].len): roomOffset = 0
  if rankFp notin hashes:
    rankFp = rankCatalogue[0]{"fp"}.getStr
    for s in songs:
      if s.rankedFingerprint in hashes or s.fingerprint in hashes:
        rankFp = if s.rankedFingerprint in hashes: s.rankedFingerprint else: s.fingerprint
        break
    rankSend("rooms")

proc acceptRoom(response:JsonNode,op:string):bool =
  let code = response{"code"}.getStr
  let fp = response{"fp"}.getStr
  requireRank code.len == 6 and code.allCharsInSet(HexDigits) and rankCode in ["",code]
  if rankSoloMode:
    requireRank fp == rankFp and isApproved(fp) and response{"private"}.getBool
  else: requireRank mapIndex(fp) >= 0
  requireRank response["players"].kind == JArray and response["players"].len in 1..8
  requireRank response{"revision"}.getInt > 0
  let synced = if response.hasKey("rules"): duelRules(response["rules"].getStr) else: defaultRules()
  requireRank synced.rankedRules
  if op == "solo" and synced != rankRules:
    rankMessage = "This server does not support your mods. Update the lobby."
    return
  if isRanked: requireRank synced == game.rules
  rankRules = synced
  if isRanked and response{"revision"}.getInt != rankData{"revision"}.getInt:
    # Keep the original result visible if the room has moved on.
    rankPoll = Inf
    rankConfirm = false
    if not rankVerified: rankMessage = "Round expired"
    return
  if fp != rankFp or (op != "solo" and response{"revision"}.getInt != rankData{"revision"}.getInt):
    rankPrepared = false
    rankFp = fp
  rankCode = code
  rankData = response
  if rankChoosing and (not response{"owner"}.getBool or response{"live"}.getBool):
    rankChoosing = false
    rankTab = 0
  if op != "poll" or rankMessage == "Server unavailable": rankMessage = ""
  if op == "submit" or rankConfirm:
    rankConfirm = false
    if not response{"done"}.getBool and response{"ticket"}.getStr.len == 64 and
       rankRetries == 0 and rankTrace.len > 0:
      inc rankRetries
      rankSend("submit")
      return
    rankTrace = ""
    rankVerified = response{"done"}.getBool and response{"score"}.getInt(-1) == game.score
    rankMessage = if rankVerified: "" elif response{"done"}.getBool: "Score mismatch" else: "Run not recorded"
  if page != rankPage: return
  if not response{"live"}.getBool:
    if response{"ready"}.getBool and not rankPrepared: rankSend("unready")
    return
  if response{"returned"}.getBool: return
  let left = response{"leftMs"}.getBiggestInt
  requireRank left in -2_000_000'i64..5000
  let ms = left.int - int((tickSeconds()-rankSent)*500)
  if ms < 450 or not rankPrepared or not chart.song.matchesRank(rankFp) or response{"ticket"}.getStr.len != 64:
    rankPrepared = false
    rankMessage = "Round in progress. Return to the room for the next one."
  elif ms <= 3200:
    rankDelay = ms*1000
    rankResultPage = int(response["players"].len > 1)
    isRanked = true
    queued = false
    rankTrace = ""
    rankLast = -6_000_000
    rankVerified = false
    rankRetries = 0
    rankMessage = ""
    return true
  else:
    rankPoll = time+0.35

proc tickOnline():bool =
  if page == libraryPage and time >= resumeAt and pref.online and rankSession == "" and rankOp == "" and not connected:
    resumeDiscord()
  if rankOp == "discordResume":
    if not pref.online:
      cancelLobby()
      rankOp = ""
      resumeToken = ""
      resumeAt = 0
      return
    if page in {playing,paused}: return
  elif page notin {rankPage,playing,results} or (page != rankPage and not isRanked):
    if rankOp == "leave":
      var ignored:string
      var song:Song
      if takeLobby(ignored,song): rankOp = ""
    return
  var raw:string
  var installed:Song
  if rankOp == "":
    if rankCode != "" and time >= rankPoll and loading == idleLoad:
      rankSend("poll")
    elif page == rankPage and rankData.hasKey("rooms") and rankTab == 0 and
        time > rankRoomRefresh and rankSession != "" and edit == inactive:
      rankRoomRefresh = time+6
      rankSend("rooms")
    return
  if not takeLobby(raw,installed): return
  let op = rankOp
  rankOp = ""
  var restoring:string
  if op == "discordResume":
    restoring = move resumeToken
    resumeAt = time+60
  rankPoll = time+(if page == playing: 5.0 else: 0.7)
  if op == "discordLogout":
    clearDiscord()
    var revoked = false
    try: revoked = parseJson(raw){"signedOut"}.getBool
    except CatchableError: discard
    report(if revoked: "Signed out" else: "Signed out locally")
    return
  if op == "leave":
    rankSend("browse")
    return
  try:
    if raw.len == 0:
      if op == "submit": rankConfirm = true
      rankMessage = if rankConfirm: "Waiting for score confirmation…" else: "Server unavailable"
      rankPoll = time+2
      return
    let response = parseJson(raw)
    requireRank response.kind == JObject
    if response{"error"}.getStr != "":
      rankMessage = response{"error"}.getStr.short(56)
      if (rankSession != "" or op == "discordResume") and rankMessage.startsWith("Session expired"):
        resumeAt = Inf
        discard forgetSession(userDir)
        clearDiscord()
        rankCode = ""
        rankData = newJObject()
        rankCatalogue = newJArray()
        rankPrepared = false
        rankConfirm = false
        rankPoll = Inf
        return
      rankPoll = time+2
      return
    if op in ["discordLogin","discordResume"]:
      let token = response{"session"}.getStr
      let id = response{"id"}.getStr
      let username = response{"name"}.getStr
      requireRank rankUrl == officialLobby and token.len == 64 and token.allCharsInSet(HexDigits)
      requireRank id.len == 64 and id.allCharsInSet(HexDigits) and username.len in 1..64
      requireRank op == "discordLogin" or restoring == token
      resumeAt = Inf
      when defined(windows):
        if op == "discordLogin" and not saveSession(userDir,token):
          report("Signed in for this game session only.")
      clearDiscord()
      rankSession = token
      rankAccountId = id
      rankUsername = username
      rankNameEntry = username.runeSubStr(0,16)
      setAvatar(response{"avatar"}.getStr)
      rankMessage = ""
      if page == rankPage and (op == "discordLogin" or not resumeManage or rankAfterLogin):
        rankSend("browse")
      return
    if op in ["setAvatar","setName"]:
      requireRank rankSession.len > 0 and response{"name"}.getStr.len in 1..64
      rankUsername = response["name"].getStr
      rankNameEntry = if rankUsername.len > 0: rankUsername.runeSubStr(0,16) else: ""
      setAvatar(response{"avatar"}.getStr)
      report("Online profile saved")
      return
    if op == "rooms":
      requireRank response{"rooms"} != nil and response["rooms"].kind == JArray and response["rooms"].len <= 32
      requireRank response["leaders"].kind == JArray and response["leaders"].len <= 8
      for room in response["rooms"]:
        requireRank room{"fp"}.getStr.len == 64 and room{"code"}.getStr.len == 6
      rankData = response
      rankData["maps"] = rankCatalogue
      return
    if op == "download":
      requireRank installed.fingerprint == rankFp and installed.path != ""
      if rankLocal(rankFp) < 0:
        songs.add move installed
        filter()
        rankFilter()
      report("Approved map verified and installed")
      rankPoll = time
      return
    if op == "poll" and response{"alive"}.getBool:
      requireRank response{"code"}.getStr == rankCode and response{"revision"}.getInt == rankData{"revision"}.getInt
      return
    if response.hasKey("board"):
      requireRank response["board"].kind == JArray and response["board"].len <= 5
    if op == "browse": readCatalogue(response)
    else: return acceptRoom(response,op)
  except CatchableError:
    rankMessage = "Invalid ranked server response"
    rankPoll = time+3
