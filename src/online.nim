## Included by client. Keep lobby credentials out of profiles, logs and replays.
import std/json
import lobbyhttp, lobbywire, digest

var
  rankUrl, rankKey, rankCode, rankFp, rankOp, rankMessage, rankTrace: string
  rankData = newJObject()
  rankSent, rankPoll: float
  rankDelay, roomOffset, rankResultPage: int
  rankLast: int64
  rankPrepared, rankVerified, rankConfirm: bool
  rankMaps: seq[int]

proc rankLocal(fp:string):int =
  for i,s in songs:
    if fp == s.fingerprint: return i
  return -1

proc rankAllReady():bool =
  let players = rankData{"players"}
  if players.len == 0: return false
  for p in players:
    if not p{"ready"}.getBool: return false
  true

proc rankSend(op:string,code="") =
  if rankOp notin ["","poll"]: return
  if rankKey == "":
    let path = userDir/("ranked-" & sha256Hex(rankUrl)[0..15] & ".key")
    if symlinkExists(path): raise newException(IOError,"Invalid ranked key file")
    if not fileExists(path): writeFile(path,newKey())
    if getFileSize(path) != 64: raise newException(IOError,"Invalid ranked key")
    let key = readFile(path)
    if not key.allCharsInSet(HexDigits): raise newException(IOError,"Invalid ranked key")
    rankKey = key
  let name = pref.name.replace("[","(").replace("{","(").runeSubStr(0,16)
  let header = %*{"v":lobbyVersion,"key":rankKey,"name":name,"op":op,
    "fp":rankFp,"code":(if code.len > 0: code else: rankCode),
    "ticket":(if op == "submit": rankData{"ticket"}.getStr else: "")}
  var body = $header & "\n"
  if op == "submit":
    body.add rankTrace
    rankTrace.setLen(0)
    rankMessage = "Verifying run…"
  rankSent = tickSeconds()
  rankOp = op
  sendLobby(rankUrl,move body)

proc openRank() =
  if connected or scanning: return
  rankUrl = localLobby
  let file = userDir/"ranked_url.txt"
  if fileExists(file) and "--verify" notin args:
    if getFileSize(file) > 256: raise newException(ValueError,"Invalid ranked server address")
    rankUrl = readFile(file).strip()
  if not validLobbyUrl(rankUrl): raise newException(ValueError,"Use an HTTPS server or local loopback")
  if radio: stopRadio()
  cancelLobby()
  rankKey = ""
  rankOp = ""
  rankMessage = ""
  rankData = newJObject()
  rankMaps.setLen(0)
  roomOffset = 0
  rankFp = if selected in 0..<songs.len: current.fingerprint else: ""
  changePage(rankPage)

proc rankBack() =
  if rankOp == "submit": return
  cancelLobby()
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

proc rankAction(cmd:string,i:int) =
  if page != rankPage or rankOp notin ["","poll"]: return
  rankMessage = ""
  case cmd
  of "rankRefresh": rankSend("browse")
  of "rankCreate":
    if rankLocal(rankFp) >= 0: rankSend("create")
  of "rankJoin":
    let rooms = rankData{"rooms"}
    if i in 0..<rooms.len and rankLocal(rooms[i]{"fp"}.getStr) >= 0:
      rankFp = rooms[i]{"fp"}.getStr
      rankSend("join",rooms[i]{"code"}.getStr)
  of "rankMap":
    if rankMaps.len > 0:
      let index = rankMaps.find(rankLocal(rankFp))
      rankFp = songs[rankMaps[(index+i+rankMaps.len) mod rankMaps.len]].fingerprint
      rankSend("browse")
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
  else: discard

proc tickOnline():bool =
  if page notin {rankPage,playing,results} or (page != rankPage and not isRanked): return
  var raw:string
  if rankOp == "":
    if rankCode != "" and time >= rankPoll and loading == idleLoad and
        (page == rankPage or (page == results and (rankVerified or rankConfirm))):
      rankSend("poll")
    return
  if not takeLobby(raw): return
  let op = rankOp
  rankOp = ""
  rankPoll = time+0.7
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
    if response.kind != JObject: raise newException(ValueError,"Invalid reply")
    if response{"error"}.getStr != "":
      rankMessage = response{"error"}.getStr.short(56)
      rankPoll = time+3
      return
    template requireRank(ok:bool) =
      if not (ok): raise newException(ValueError,"Malformed lobby reply")
    if response.hasKey("board"):
      requireRank response["board"].kind == JArray and response["board"].len <= 5
    if op == "browse":
      requireRank response["rooms"].kind == JArray and response["rooms"].len <= 32
      requireRank response["maps"].kind == JArray and response["maps"].len <= 256
      var hashes = initHashSet[string]()
      for m in response["maps"]: hashes.incl m{"fp"}.getStr
      rankMaps.setLen(0)
      for i,s in songs:
        if s.fingerprint in hashes:
          rankMaps.add i
          hashes.excl s.fingerprint
      rankData = response
      let existing = response{"membership","code"}.getStr
      let previousFp = response{"membership","fp"}.getStr
      if existing.len == 6 and existing.allCharsInSet(HexDigits) and previousFp.len == 64 and previousFp.allCharsInSet(HexDigits):
        rankFp = previousFp
        rankSend("join",existing)
        return
      if roomOffset >= response["rooms"].len: roomOffset = 0
      if rankMaps.len > 0 and rankLocal(rankFp) notin rankMaps:
        rankFp = songs[rankMaps[0]].fingerprint
        rankSend("browse")
      return
    let code = response{"code"}.getStr
    requireRank code.len == 6 and code.allCharsInSet(HexDigits) and rankCode in ["",code]
    requireRank response{"fp"}.getStr == rankFp and response["players"].kind == JArray and response["players"].len in 1..8
    rankCode = code
    rankData = response
    if op != "poll" or rankMessage == "Server unavailable": rankMessage = ""
    if op == "submit" or rankConfirm:
      rankConfirm = false
      rankVerified = response{"done"}.getBool and response{"score"}.getInt(-1) == game.score
      rankMessage = if rankVerified: "" elif response{"done"}.getBool: "Score mismatch" else: "Run not recorded"
    if page == rankPage and not response{"live"}.getBool and response{"ready"}.getBool and not rankPrepared:
      rankSend("unready")
      return
    if page == rankPage and response{"live"}.getBool:
      let left = response{"leftMs"}.getBiggestInt
      requireRank left in -2_000_000'i64..5000
      let ms = left.int - int((tickSeconds()-rankSent)*500)
      if ms < 450 or not rankPrepared or chart.song.fingerprint != rankFp or response{"ticket"}.getStr.len != 64:
        rankMessage = "Missed start. Leave and create a new room."
        rankPoll = time+3600
      elif ms <= 3200:
        rankDelay = ms*1000
        rankResultPage = 0
        isRanked = true
        queued = false
        rankTrace = ""
        rankLast = -6_000_000
        rankVerified = false
        rankMessage = ""
        return true
      else:
        rankPoll = time+0.35
  except CatchableError:
    rankMessage = "Invalid ranked server response"
    rankPoll = time+3
