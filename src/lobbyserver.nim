## Sylphia ranked preview. Run behind a TLS reverse proxy for internet play.
import std/[algorithm, asynchttpserver, asyncdispatch, json, monotimes, os, strutils, tables]
from std/unicode import validateUtf8, runeSubStr
import ./[charts, rhythm, ranked, lobbywire, digest]

type
  Player = ref object
    id, name, ticket: string
    seen: int64
    ready, finished: bool
    pp, score: int
  Room = ref object
    code, fp: string
    members: seq[Player]
    start, expires: int64
  Service = ref object
    maps: OrderedTable[string,Chart]
    rooms: OrderedTable[string,Room]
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
    expect s.maps.len in 1..256 and s.maps.len == allowed.len,
      "Missing, changed or duplicate approved map. Check --list against approved.txt"

proc scoreFile(s:Service,fp:string):string = s.folder/(fp & ".json")
proc scores(s:Service,fp:string):JsonNode =
  let path = s.scoreFile(fp)
  if fileExists(path): parseFile(path) else: newJArray()

proc board(s:Service,fp:string):JsonNode =
  result = newJArray()
  let rows = s.scores(fp)
  for i in 0..<min(rows.len,5):
    let r = rows[i]
    result.add %*{"name":r["name"],"pp":r["pp"],"score":r["score"]}

proc credit(s:Service,fp,trace:string,p:Player,game:Session) =
  let digest = sha256Hex(trace)
  var rows = s.scores(fp)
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
    next.add %*{"id":p.id,"name":p.name,"pp":pp,"score":game.score,"trace":digest}
    next.elems.sort(proc(a,b:JsonNode):int =
      cmp((b["pp"].getInt,b["score"].getInt),(a["pp"].getInt,a["score"].getInt)))
    if next.len > 1000: next.elems.setLen(1000)
    let path = s.scoreFile(fp)
    writeFile(path & ".tmp",$next)
    moveFile(path & ".tmp",path)
  p.score = game.score
  p.pp = pp
  p.finished = true

proc findPlayer(r:Room,id:string):Player =
  for p in r.members:
    if p.id == id: return p

proc prune(s:Service,now:int64) =
  var remove:seq[string]
  for code,r in s.rooms:
    if r.start == 0:
      for i in countdown(r.members.high,0):
        if now-r.members[i].seen > 18_000: r.members.delete(i)
    if r.members.len == 0 or (r.start != 0 and now > r.expires): remove.add code
  for code in remove: s.rooms.del(code)

proc view(s:Service,r:Room,me:Player,now:int64):JsonNode =
  var team = newJArray()
  for p in r.members:
    team.add %*{"name":p.name,"ready":p.ready,"done":p.finished,"pp":p.pp,"score":p.score}
  result = %*{"code":r.code,"fp":r.fp,"players":team,"owner":r.members[0]==me,
    "ready":me.ready,"live":r.start!=0,"leftMs":r.start-now,"ticket":me.ticket,
    "done":me.finished,"pp":me.pp,"score":me.score,"board":s.board(r.fp)}

proc dispatch(s:Service,body:string,now:int64):JsonNode =
  let cut = body.find('\n')
  expect cut in 1..4095,"Invalid request"
  let header = body[0..<cut]
  expect header.count('{') == 1 and header.count('[') == 0 and header.validateUtf8 == -1,"Invalid header"
  let req = parseJson(header)
  expect req{"v"}.getStr == lobbyVersion,"Update Sylphia to join"
  let op = req{"op"}.getStr
  let key = req{"key"}.getStr
  expect key.len == 64 and key.allCharsInSet(HexDigits),"Missing player key"
  let id = sha256Hex(key)
  let fp = req{"fp"}.getStr
  let name = req{"name"}.getStr.strip()
  expect name.len in 1..64 and name.find({'\0'..'\31','\127'}) < 0 and name.validateUtf8 == -1,"Invalid display name"
  s.prune(now)
  if op == "browse":
    var rooms = newJArray()
    var membership:JsonNode
    for code,r in s.rooms:
      if r.findPlayer(id) != nil:
        membership = %*{"code":code,"fp":r.fp}
      if r.start != 0 or r.members.len >= 8: continue
      rooms.add %*{"code":code,"fp":r.fp,"host":r.members[0].name,"size":r.members.len,"title":s.maps[r.fp].song.title.runeSubStr(0,80)}
    var approved = newJArray()
    for hash,c in s.maps:
      approved.add %*{"fp":hash,"title":c.song.title.runeSubStr(0,80)}
    result = %*{"maps":approved,"rooms":rooms}
    if membership != nil: result["membership"] = membership
    if fp in s.maps: result["board"] = s.board(fp)
    return
  var code = req{"code"}.getStr
  if op in ["create","join"]:
    expect fp in s.maps,"Chart or audio does not match an approved map"
    for _,other in s.rooms:
      let existing = other.findPlayer(id)
      if existing != nil:
        if other.fp == fp and (op == "create" or code == other.code):
          return s.view(other,existing,now)
        raise newException(ValueError,"Leave the current room first")
    if op == "create":
      expect s.rooms.len < 32,"All rooms are occupied"
      code = newKey()[0..5]
      while code in s.rooms: code = newKey()[0..5]
      s.rooms[code] = Room(code:code,fp:fp)
    expect code in s.rooms,"Room closed"
    let r = s.rooms[code]
    expect r.fp == fp and r.start == 0 and r.members.len < 8,"Room unavailable"
    r.members.add Player(id:id,name:name,seen:now)
  expect code in s.rooms,"Room closed"
  let r = s.rooms[code]
  let me = r.findPlayer(id)
  expect me != nil and fp == r.fp,"Room or chart changed"
  me.seen = now
  case op
  of "create","join","poll": discard
  of "leave":
    r.members.delete(r.members.find(me))
    if r.members.len == 0: s.rooms.del(code)
    return %*{"left":true}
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
    if req.reqMethod != HttpPost or req.url.path != "/v1":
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
      output = $s.dispatch(req.body,now)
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
    createDir(service.folder)
    let port = parseInt(getEnv("SERVER_PORT","38472"))
    expect port in 1..65535,"Invalid port"
    let bindAddr = getEnv("SYLPHIA_BIND","127.0.0.1")
    echo "Sylphia ranked preview | ",service.maps.len," approved maps | ",bindAddr,":",port
    waitFor service.serveLobby(port,bindAddr)
