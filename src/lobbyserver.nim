## Sylphia ranked preview. Run behind a TLS reverse proxy for internet play.
import std/[algorithm, asynchttpserver, asyncdispatch, json, monotimes, os, strutils, tables, times, sets]
from std/unicode import validateUtf8, runeSubStr
import ./[charts, rhythm, ranked, lobbywire, digest, standings, mapshare, discordauth]

type
  Player = ref object
    id, name, ticket: string
    seen: int64
    ready, finished, returned: bool
    pp, score, gain: int
  Room = ref object
    code, fp: string
    members, departed: seq[Player]
    start, expires: int64
    revision:int
    privateRoom:bool
  Service = ref object
    auth:DiscordAuth
    maps: OrderedTable[string,Chart]
    rooms: OrderedTable[string,Room]
    boards:Table[string,JsonNode]
    ladder:Ladder
    shared, allowed:HashSet[string]
    restricted:bool
    folder: string
    recent: Table[string,tuple[since:int64,count:int]]

proc nowMs():int64 = getMonoTime().ticks div 1_000_000

template expect(cond:bool,msg:string) =
  if not (cond): raise newException(ValueError,msg)

proc loadMaps(s:Service, root:string, listing:bool) =
  let path = root/"approved.txt"
  var allowed:seq[string]
  if not listing:
    for line in lines(path):
      let fp = line.split('#',1)[0].strip()
      if fp.len == 0: continue
      expect fp.len == 64 and fp.allCharsInSet(HexDigits),"Invalid approved hash"
      allowed.add fp.toLowerAscii
  for song in discover([root/"maps"]):
    if listing:
      echo song.fingerprint, " # ",song.title
      continue
    if song.fingerprint notin allowed: continue
    var c = loadChart(song)
    expect c.notes.len in 1..100_000 and c.notes[^1].timeUs <= 1_800_000_000,
      "Map exceeds ranked limits"
    # The immutable notes and fingerprint come from a fresh scan. No library cache.
    c.audio.setLen(0)
    s.maps[song.fingerprint] = move c
  if not listing:
    let minimum = if getEnv("SYLPHIA_ALLOW_EMPTY") == "1": 0 else: 1
    expect s.maps.len in minimum..256 and s.maps.len == allowed.len,
      "Missing, changed or duplicate approved map. Check --list against approved.txt"
    if fileExists(root/"share.txt"):
      for line in lines(root/"share.txt"):
        let fp = line.split('#',1)[0].strip().toLowerAscii()
        if fp.len == 0: continue
        expect fp in s.maps,"Only approved maps may be listed in share.txt"
        s.shared.incl fp

proc loadPlayers(s:Service,root:string) =
  let path = root/"players.txt"
  s.restricted = fileExists(path)
  if s.restricted:
    for line in lines(path):
      let id = line.split('#',1)[0].strip().toLowerAscii()
      if id.len == 0: continue
      expect id.len == 64 and id.allCharsInSet(HexDigits),"Invalid player ID"
      s.allowed.incl id

proc scoreFile(s:Service,fp:string):string = s.folder/(fp & ".json")
proc loadBests(s:Service) =
  for fp in s.maps.keys:
    let path = s.scoreFile(fp)
    let rows = if fileExists(path): parseFile(path) else: newJArray()
    expect rows.kind == JArray and rows.len <= 1000,"Invalid scores for " & fp
    var seen = initHashSet[string]()
    for row in rows:
      let id = row{"id"}.getStr
      expect id.len == 64 and id notin seen and row{"pp"}.getInt(-1) in 0..100_000 and
        row{"score"}.getInt(-1) >= 0 and row{"trace"}.getStr.len == 64 and
        row{"name"}.getStr.len in 1..64, "Invalid leaderboard row"
      seen.incl id
    s.boards[fp] = rows
  s.ladder.rebuild(s.boards)

proc board(s:Service,fp:string):JsonNode =
  result = newJArray()
  let rows = s.boards[fp]
  for i in 0..<min(rows.len,5):
    let r = rows[i]
    result.add %*{"name":r["name"],"pp":r["pp"],"score":r["score"]}

proc credit(s:Service,fp,trace:string,p:Player,game:Session) =
  let digest = sha256Hex(trace)
  let rows = s.boards[fp]
  let before = s.ladder.totalPp(p.id)
  let pp = performancePoints(game)
  var next = newJArray()
  var improved = true
  for row in rows:
    expect row["trace"].getStr != digest,"This input has already been ranked"
    if row["id"].getStr == p.id:
      if (pp,game.score) > (row["pp"].getInt,row["score"].getInt): continue
      improved = false
    next.add row
  if improved:
    next.add %*{"id":p.id,"name":p.name,"pp":pp,"score":game.score,"trace":digest,
      "updated":getTime().toUnix(),"stars":game.stars,"hits":game.hits,"misses":game.misses}
    next.elems.sort(proc(a,b:JsonNode):int =
      cmp((b["pp"].getInt,b["score"].getInt),(a["pp"].getInt,a["score"].getInt)))
    if next.len > 1000: next.elems.setLen(1000)
    let path = s.scoreFile(fp)
    writeFile(path & ".tmp",$next)
    moveFile(path & ".tmp",path)
    s.boards[fp] = next
    s.ladder.rebuild(s.boards)
  p.gain = s.ladder.totalPp(p.id)-before
  p.score = game.score
  p.pp = pp
  p.finished = true

proc findPlayer(r:Room,id:string):Player =
  for p in r.members:
    if p.id == id: return p

proc resetRound(r:Room) =
  inc r.revision
  r.departed.setLen(0)
  r.start = 0
  r.expires = 0
  for p in r.members:
    p.ready = false
    p.finished = false
    p.returned = false
    p.ticket = ""
    p.pp = 0
    p.gain = 0
    p.score = 0

proc reopen(r:Room) =
  if r.start == 0: return
  for p in r.members:
    if not p.returned: return
  r.resetRound()

proc depart(r:Room,i:int) =
  if r.members[i].finished: r.departed.add r.members[i]
  r.members.delete(i)

proc prune(s:Service,now:int64) =
  var remove:seq[string]
  for code,r in s.rooms:
    for i in countdown(r.members.high,0):
      let p = r.members[i]
      if now-p.seen > 90_000: r.depart(i)
    if r.members.len == 0: remove.add code
    elif r.start != 0 and now > r.expires: r.resetRound()
    else: r.reopen()
  for code in remove: s.rooms.del(code)

proc view(s:Service,r:Room,me:Player,now:int64):JsonNode =
  var team = newJArray()
  for p in r.members & r.departed:
    team.add %*{"name":p.name,"ready":p.ready,"done":p.finished,"pp":p.pp,"score":p.score,
      "returned":p.returned,"self":p==me,"departed":p in r.departed}
  result = %*{"code":r.code,"fp":r.fp,"players":team,"owner":r.members[0]==me,
    "ready":me.ready,"live":r.start!=0,"leftMs":r.start-now,"ticket":me.ticket,
    "done":me.finished,"pp":me.pp,"score":me.score,"board":s.board(r.fp),
    "title":s.maps[r.fp].song.title.runeSubStr(0,80),"download":r.fp in s.shared,
    "profile":s.ladder.profile(me.id),"gain":me.gain,"returned":me.returned,
    "revision":r.revision,"private":r.privateRoom}

proc dispatch(s:Service,body:string,now:int64,download:var string):JsonNode =
  let cut = body.find('\n')
  expect cut in 1..4095,"Invalid request"
  let header = body[0..<cut]
  expect header.count('{') == 1 and header.count('[') == 0 and header.validateUtf8 == -1,"Invalid header"
  let req = parseJson(header)
  expect req{"v"}.getStr == lobbyVersion,"Update Sylphia to join"
  let op = req{"op"}.getStr
  expect op == "submit" or body.len == cut+1,"Unexpected request data"
  let key = req{"key"}.getStr
  expect key.len == 64 and key.allCharsInSet(HexDigits),"Missing player key"
  let device = sha256Hex(key)
  var id = device
  var name = req{"name"}.getStr.strip()
  if op in ["discordLogin","discordLink","discordLogout"] or req.hasKey("session"):
    var token = req{"session"}.getStr
    if op == "discordLogin":
      token = s.auth.redeem(req{"proof"}.getStr,req{"pin"}.getStr,device,now)
    let user = s.auth.resolve(token,device,now)
    if op == "discordLogout":
      s.auth.signOut(token)
      return %*{"signedOut":true}
    if op in ["discordLogin","discordLink"]:
      var canLink = s.restricted and device in s.allowed and user.account notin s.allowed and
        s.auth.unlinked(user)
      if canLink:
        for rows in s.boards.values:
          for row in rows:
            if row{"id"}.getStr == user.account: canLink = false
      if op == "discordLink":
        expect canLink,"This player ID cannot be linked."
        s.auth.link(user)
        canLink = false
      id = s.auth.playerId(user)
      return %*{"session":token,"id":id,"name":user.name,"canLink":canLink,
        "approved":not s.restricted or id in s.allowed,"linked":id != user.account}
    id = s.auth.playerId(user)
    name = user.name
  expect not s.restricted or id in s.allowed,"Not approved. Send your player ID to the host."
  expect s.maps.len > 0,"Server online. No ranked maps approved yet."
  let fp = req{"fp"}.getStr
  expect name.len in 1..64 and name.find({'\0'..'\31','\127'}) < 0 and name.validateUtf8 == -1,"Invalid display name"
  s.prune(now)
  if op == "download":
    expect fp in s.shared,"This map is not available for download"
    download = mapPrefix & shareMap(s.maps[fp].song)
    return
  if op == "browse":
    var rooms = newJArray()
    var membership:JsonNode
    for code,r in s.rooms:
      if r.findPlayer(id) != nil:
        membership = %*{"code":code,"fp":r.fp}
      if r.privateRoom or r.start != 0 or r.members.len >= 8: continue
      rooms.add %*{"code":code,"fp":r.fp,"host":r.members[0].name,"size":r.members.len,"title":s.maps[r.fp].song.title.runeSubStr(0,80)}
    var approved = newJArray()
    for hash,c in s.maps:
      approved.add %*{"fp":hash,"title":c.song.title.runeSubStr(0,80),"download":hash in s.shared}
    result = %*{"maps":approved,"rooms":rooms,"profile":s.ladder.profile(id),"leaders":s.ladder.topPlayers(id)}
    if membership != nil: result["membership"] = membership
    if fp in s.maps: result["board"] = s.board(fp)
    return
  var code = req{"code"}.getStr
  if op in ["create","join"]:
    expect fp in s.maps or (op == "join" and fp == ""),"Chart or audio does not match an approved map"
    for _,other in s.rooms:
      let existing = other.findPlayer(id)
      if existing != nil:
        if (op == "join" and code == other.code) or (op == "create" and other.fp == fp):
          existing.seen = now
          return s.view(other,existing,now)
        raise newException(ValueError,"Leave the current room first")
    if op == "create":
      expect s.rooms.len < 32,"All rooms are occupied"
      code = newKey()[0..5]
      while code in s.rooms: code = newKey()[0..5]
      s.rooms[code] = Room(code:code,fp:fp,revision:1,privateRoom:req{"private"}.getBool)
    expect code in s.rooms,"Room closed"
    let r = s.rooms[code]
    expect (fp == "" or r.fp == fp) and r.start == 0 and r.members.len < 8,"Room unavailable"
    r.members.add Player(id:id,name:name,seen:now)
  expect code in s.rooms,"Room closed"
  let r = s.rooms[code]
  let me = r.findPlayer(id)
  expect me != nil,"Room closed"
  if op notin ["poll","join","create","leave"]:
    expect fp == r.fp and req{"revision"}.getInt == r.revision,"Room changed. Refresh and retry."
  me.seen = now
  case op
  of "create","join","poll": discard
  of "leave":
    r.depart(r.members.find(me))
    if r.members.len == 0: s.rooms.del(code)
    else: r.reopen()
    return %*{"left":true}
  of "select":
    expect r.start == 0 and me == r.members[0],"Only the host can change maps between rounds"
    let next = req{"next"}.getStr
    expect next in s.maps,"Map is not approved"
    if next != r.fp:
      r.fp = next
      r.resetRound()
  of "return":
    expect r.start > 0 and now >= r.start,"Round has not started"
    me.ticket = ""
    me.returned = true
    r.reopen()
  of "ready","unready":
    expect r.start == 0,"Round already started"
    me.ready = op == "ready"
  of "start":
    expect r.start == 0 and me == r.members[0],"Only the host can start"
    for p in r.members: expect p.ready,"Waiting for players"
    r.start = now+5000
    r.expires = r.start+s.maps[fp].notes[^1].timeUs div 1000+180_000
    for p in r.members: p.ticket = newKey()
  of "submit":
    expect r.start > 0 and now >= r.start and me.ticket.len > 0 and
      req{"ticket"}.getStr == me.ticket,"Invalid or spent run ticket"
    me.ticket = ""
    let trace = body[cut+1..^1]
    let samples = unpackSamples(trace)
    let elapsed = now-r.start
    expect abs(elapsed - samples[^1].t div 1000) <= 15_000 and
      elapsed+1000 >= samples[^1].t div 1000,"Round timing mismatch"
    let game = verifyRun(s.maps[fp],samples)
    s.credit(fp,trace,me,game)
  else: raise newException(ValueError,"Invalid operation")
  return s.view(r,me,nowMs())

proc serveLobby(s:Service,port:int,bindAddr:string) {.async.} =
  let server = newAsyncHttpServer(maxBody=lobbyBodyLimit)
  proc handle(req:Request) {.async,gcsafe.} =
    let headers = newHttpHeaders({"Content-Type":"application/json","Cache-Control":"no-store"})
    if req.reqMethod == HttpGet and req.url.path == "/healthz":
      await req.respond(Http200,$(%*{"protocol":lobbyVersion,"maps":s.maps.len,
        "restricted":s.restricted}),headers)
      return
    let browser = req.reqMethod == HttpGet and req.url.path in [discordStart,discordCallback] and s.auth.enabled
    if not browser and (req.reqMethod != HttpPost or req.url.path != lobbyPath):
      await req.respond(Http404,"{}",headers)
      return
    var output:string
    try:
      let now = nowMs()
      if s.recent.len >= 4096: s.recent.clear()
      var rate = s.recent.getOrDefault(req.hostname)
      if now-rate.since > 10_000: rate = (now,0)
      inc rate.count
      s.recent[req.hostname] = rate
      expect rate.count <= 400,"Too many requests"
      if browser:
        await s.auth.browserLogin(req,now)
        return
      var download:string
      let reply = s.dispatch(req.body,now,download)
      if download.len > 0:
        headers["Content-Type"] = "application/octet-stream"
        output = move download
      else: output = $reply
    except IOError:
      output = $(%*{"error":"Score storage unavailable"})
    except ValueError as err:
      output = $(%*{"error":err.msg[0..<min(128,err.msg.len)]})
    except CatchableError:
      output = $(%*{"error":"Invalid lobby request"})
    await req.respond(Http200,output,headers)
  await server.serve(Port(port),handle,address=bindAddr)

when isMainModule:
  let root = getEnv("SYLPHIA_DATA",getAppDir())
  let listing = "--list" in commandLineParams()
  let service = Service(folder:root/"scores")
  service.loadMaps(root,listing)
  if not listing:
    service.auth = initDiscord(root)
    service.loadPlayers(root)
    createDir(service.folder)
    service.loadBests()
    let port = parseInt(getEnv("SERVER_PORT","38472"))
    expect port in 1..65535,"Invalid port"
    let bindAddr = getEnv("SYLPHIA_BIND","127.0.0.1")
    expect bindAddr in ["127.0.0.1","::1"] or service.restricted,
      "Configure players.txt before binding outside loopback"
    echo "Sylphia ranked preview | ",service.maps.len," approved maps | ",bindAddr,":",port
    waitFor service.serveLobby(port,bindAddr)
