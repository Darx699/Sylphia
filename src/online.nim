## Included by client. Ranked requests require an explicit player action.
import std/json
import lobbyhttp, lobbywire, digest

var
  rankUrl, rankAddress, rankKey, rankCode, rankFp, rankOp, rankMessage, rankTrace, rankInvite: string
  rankData = newJObject()
  rankCatalogue = newJArray()
  rankSent, rankPoll: float
  rankDelay, roomOffset, rankResultPage, rankTab, rankRetries: int
  rankLast: int64
  rankPrepared, rankVerified, rankConfirm, rankPrivate: bool
  rankSession, rankAccountId, rankUsername, rankProof, rankPin:string
  rankCanLink, rankLinked, rankApproved:bool

proc clearDiscord() =
  rankSession = ""
  rankAccountId = ""
  rankUsername = ""
  rankProof = ""
  rankPin = ""
  rankCanLink = false
  rankLinked = false
  rankApproved = false
  if edit == discordCodeField: edit = inactive

proc serverAddress():string =
  rankAddress.strip().strip(leading=false,chars={'/'})

proc rankLocal(fp:string):int =
  for i,s in songs:
    if fp == s.fingerprint: return i
  return -1

proc mapIndex(fp:string):int =
  for i in 0..<rankCatalogue.len:
    if rankCatalogue[i]{"fp"}.getStr == fp: return i
  return -1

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
  if rankOp notin ["","poll"]: return
  if op in ["submit","poll","return"] and rankCode == "": return
  loadRankKey()
  let name = pref.name.replace("[","(").replace("{","(").runeSubStr(0,16)
  let header = %*{"v":lobbyVersion,"key":rankKey,"name":name,"op":op,
    "fp":(if op == "join" and next == "invite": "" else: rankFp),
    "next":next,"private":rankPrivate,"revision":rankData{"revision"}.getInt,
    "code":(if code.len > 0: code else: rankCode),
    "ticket":(if op == "submit": rankData{"ticket"}.getStr else: "")}
  if rankSession != "" or op.startsWith("discord"):
    if rankUrl != officialLobby or "--verify" in args: return
    if op == "discordLogin":
      header["proof"] = %rankProof
      header["pin"] = %rankPin.strip()
    else:
      header["session"] = %rankSession
  var body = $header & "\n"
  if op == "submit":
    body.add rankTrace
    rankMessage = "Verifying run…"
  rankSent = tickSeconds()
  rankOp = op
  sendLobby(rankUrl,move body,if op == "download": rankFp else: "",userDir)

proc openRank() =
  if connected or scanning: return
  if rankAddress == "":
    rankAddress = if "--verify" in args: localLobby else: officialLobby
    let file = userDir/"ranked_url.txt"
    if fileExists(file) and "--verify" notin args and getFileSize(file) <= 256:
      rankAddress = readFile(file).strip()
  if radio: stopRadio()
  cancelLobby()
  rankProof = ""
  rankPin = ""
  rankKey = ""
  rankOp = ""
  rankCode = ""
  rankInvite = ""
  rankMessage = ""
  rankData = newJObject()
  rankCatalogue = newJArray()
  roomOffset = 0
  rankTab = 0
  rankFp = if selected in 0..<songs.len: current.fingerprint else: ""
  changePage(rankPage)

proc rankBack() =
  if rankOp == "submit": return
  cancelLobby()
  if rankOp == "discordLogout": clearDiscord()
  rankOp = ""
  rankPrepared = false
  rankVerified = false
  rankConfirm = false
  rankTrace = ""
  rankMessage = ""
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
  if page != rankPage or rankOp notin ["","poll"]: return
  rankMessage = ""
  case cmd
  of "rankRefresh","rankPlayerId","rankDiscord":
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
  of "rankCancel": clearDiscord()
  of "rankRedeem":
    if rankProof == "" or rankUrl != officialLobby: return
    if rankPin.len != 12 or not rankPin.allCharsInSet(HexDigits):
      rankMessage = "Paste the 12 characters shown in your browser."
    else:
      edit = inactive
      rankSend("discordLogin")
  of "rankLink":
    if rankCanLink and rankSession != "": rankSend("discordLink")
  of "rankSignOut":
    if rankSession != "": rankSend("discordLogout")
  of "rankAccount":
    if rankCode == "":
      rankData = newJObject()
      rankCatalogue = newJArray()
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
    roomOffset = 0
  of "rankCreate":
    if rankLocal(rankFp) >= 0 and mapIndex(rankFp) >= 0: rankSend("create")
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
      if rankData{"owner"}.getBool and not rankData{"live"}.getBool: rankSend("select",next=fp)
    else:
      rankFp = fp
      rankSend("browse")
  of "rankDownload":
    let index = mapIndex(rankFp)
    if index >= 0 and rankCatalogue[index]{"download"}.getBool and rankLocal(rankFp) < 0:
      rankSend("download")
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
  requireRank response["maps"].kind == JArray and response["maps"].len in 1..256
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
  rankData = response
  let existing = response{"membership","code"}.getStr
  if existing.len == 6 and existing.allCharsInSet(HexDigits):
    rankSend("join",existing,"invite")
    return
  if roomOffset >= (if rankTab == 1: rankCatalogue.len else: response["rooms"].len): roomOffset = 0
  if rankFp notin hashes:
    rankFp = rankCatalogue[0]{"fp"}.getStr
    for s in songs:
      if s.fingerprint in hashes:
        rankFp = s.fingerprint
        break
    rankSend("browse")

proc acceptRoom(response:JsonNode,op:string):bool =
  let code = response{"code"}.getStr
  let fp = response{"fp"}.getStr
  requireRank code.len == 6 and code.allCharsInSet(HexDigits) and rankCode in ["",code]
  requireRank mapIndex(fp) >= 0 and response["players"].kind == JArray and response["players"].len in 1..8
  requireRank response{"revision"}.getInt > 0
  if isRanked and response{"revision"}.getInt != rankData{"revision"}.getInt:
    # Keep the original result visible if the room has moved on.
    rankPoll = Inf
    rankConfirm = false
    if not rankVerified: rankMessage = "Round expired"
    return
  if fp != rankFp or response{"revision"}.getInt != rankData{"revision"}.getInt:
    rankPrepared = false
    rankFp = fp
  rankCode = code
  rankData = response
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
  if ms < 450 or not rankPrepared or chart.song.fingerprint != rankFp or response{"ticket"}.getStr.len != 64:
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
  if page notin {rankPage,playing,results} or (page != rankPage and not isRanked): return
  var raw:string
  var installed:Song
  if rankOp == "":
    if rankCode != "" and time >= rankPoll and loading == idleLoad:
      rankSend("poll")
    return
  if not takeLobby(raw,installed): return
  let op = rankOp
  rankOp = ""
  rankPoll = time+(if page == playing: 5.0 else: 0.7)
  if op == "discordLogout":
    clearDiscord()
    report(if raw.len > 0: "Signed out" else: "Signed out locally")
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
      if rankSession != "" and rankMessage.startsWith("Session expired"):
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
    if op in ["discordLogin","discordLink"]:
      let token = response{"session"}.getStr
      let id = response{"id"}.getStr
      let username = response{"name"}.getStr
      requireRank rankUrl == officialLobby and token.len == 64 and token.allCharsInSet(HexDigits)
      requireRank id.len == 64 and id.allCharsInSet(HexDigits) and username.len in 1..64
      clearDiscord()
      rankSession = token
      rankAccountId = id
      rankUsername = username
      rankCanLink = response{"canLink"}.getBool
      rankLinked = response{"linked"}.getBool
      rankApproved = response{"approved"}.getBool
      rankMessage = ""
      return
    if op == "download":
      requireRank installed.fingerprint == rankFp and installed.path != ""
      if rankLocal(rankFp) < 0:
        songs.add move installed
        filter()
      report("Approved map verified and installed")
      rankPoll = time
      return
    if response.hasKey("board"):
      requireRank response["board"].kind == JArray and response["board"].len <= 5
    if op == "browse": readCatalogue(response)
    else: return acceptRoom(response,op)
  except CatchableError:
    rankMessage = "Invalid ranked server response"
    rankPoll = time+3
