## Browser and game each prove possession of a separate random value.
## Only the Bloom launcher enables exchange. Discord tokens never enter the game.
import std/[asyncdispatch, asyncnet, asynchttpserver, base64, json, os, strutils, tables, times, uri]
import ./[digest, lobbywire]

const
  discordStart* = "/auth/discord/start"
  discordCallback* = "/auth/discord/callback"
  cookie = "__Host-sylphia="
  appId = "1346947564112707614"
  sessionLifetime = 30'i64 * 24 * 60 * 60
  transientLifetime = 12'i64 * 60 * 60
  maxSessions = 16384

type
  Attempt = object
    until:int64
    verifier, challenge, browser:string
  Identity* = object
    until:int64
    account*, name*, device*:string
  SavedSession = object
    identity:Identity
    digest:string
    persisted:bool
  DiscordAuth* = ref object
    port:Port
    secret, linkFile, sessionDir:string
    pending:Table[string,Attempt]
    pairs:Table[string,Identity]
    sessions:Table[string,SavedSession]
    links:Table[string,string]
    active:int
    nextPrune:int64

template checkAuth(ok:bool,msg:string) =
  if not (ok): raise newException(ValueError,msg)

func validHash(value:string):bool =
  value.len == 64 and value.allCharsInSet(HexDigits)

func sessionFile(a:DiscordAuth, device:string):string =
  a.sessionDir/(device & ".json")

proc loadSessions(a:DiscordAuth) =
  # Tokens are never written to disk. One replaceable verifier per installation.
  # Use UTC seconds for durable expiry, independent of the process's game clock.
  checkAuth not symlinkExists(a.sessionDir),"Invalid session folder"
  createDir(a.sessionDir)
  let now = getTime().toUnix()
  for path in walkFiles(a.sessionDir/"*.json"):
    let device = path.splitFile.name
    if not device.validHash or symlinkExists(path): continue
    try:
      if getFileSize(path) notin 1..2048: continue
      let obj = parseFile(path)
      let identity = Identity(account:obj{"id"}.getStr,device:device,
        name:obj{"name"}.getStr,until:obj{"expires"}.getBiggestInt)
      let digest = obj{"digest"}.getStr
      if not digest.validHash or not identity.account.validHash or identity.name.len notin 1..64: continue
      if identity.until <= now:
        removeFile(path)
      elif identity.until <= now+sessionLifetime and a.sessions.len < maxSessions:
        a.sessions[device] = SavedSession(identity:identity,digest:digest,persisted:true)
    except CatchableError:
      discard # Corrupt files cannot authenticate a player or prevent startup.

proc pruneSessions(a:DiscordAuth,now:int64) =
  if a.nextPrune > now: return
  a.nextPrune = now+60
  var expired:seq[string]
  for device,entry in a.sessions:
    if entry.identity.until <= now: expired.add device
  for device in expired:
    if a.sessions[device].persisted:
      try: removeFile(a.sessionFile(device))
      except OSError: discard
    a.sessions.del(device)

proc initDiscord*(root:string):DiscordAuth =
  result = DiscordAuth(linkFile:root/"discord-links.json",sessionDir:root/"discord-sessions")
  let secret = getEnv("SYLPHIA_DISCORD_SECRET")
  if not secret.validHash: return
  result.secret = secret
  result.port = Port(parseInt(getEnv("SYLPHIA_DISCORD_PORT")))
  result.loadSessions()
  if fileExists(result.linkFile):
    let saved = parseFile(result.linkFile)
    checkAuth saved.kind == JObject,"Invalid Discord link file"
    for account,device in saved:
      checkAuth account.validHash and device.getStr.validHash,"Invalid Discord link"
      result.links[account] = device.getStr

proc enabled*(a:DiscordAuth):bool = a.secret.len > 0

proc expire[T](items:var Table[string,T], now:int64) =
  var old:seq[string]
  for k,v in items:
    if now >= v.until: old.add k
  for k in old: items.del(k)

proc exchange(a:DiscordAuth,code,verifier:string):Future[Identity] {.async.} =
  let socket = newAsyncSocket()
  defer: socket.close()
  await socket.connect("127.0.0.1",a.port)
  await socket.send($(%*{"secret":a.secret,"code":code,"verifier":verifier}) & "\n")
  let line = socket.recvLine(maxLength=1024)
  checkAuth await withTimeout(line,14000),"Timeout"
  let user = parseJson(line.read())
  let uid = user{"uid"}.getStr
  let name = user{"name"}.getStr
  checkAuth uid.len in 6..20 and uid.allCharsInSet(Digits) and name.len in 1..64 and
    name.find({'\0'..'\31','\127','[','{'}) < 0,"Invalid Discord account"
  return Identity(account:sha256Hex("discord:" & uid),name:name)

proc page(title,detail:string):string =
  """<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Sylphia · Ranked</title><style>
body{background:#080b14;color:#f4f6ff;font:18px/1.5 system-ui;margin:0;padding:8vw 5vw}
main{max-width:28em;margin:auto;background:#141a29;border:1px solid #ffffff20;border-radius:26px;padding:clamp(20px,5vw,46px)}
b,code{color:#92f6df}h1{font-size:1.55em;letter-spacing:-.03em}code{display:block;font:600 clamp(20px,6vw,36px) monospace;letter-spacing:.07em;user-select:all;margin:1em 0}p{color:#c0c8db}
</style><main><b>✦ &nbsp; Sylphia &nbsp; / &nbsp; Ranked</b><h1>""" & title & "</h1><p>" & detail & "</p></main></html>"

proc browserLogin*(a:DiscordAuth,req:Request,now:int64) {.async.} =
  let headers = newHttpHeaders({"Content-Type":"text/html; charset=utf-8",
    "Cache-Control":"no-store","Referrer-Policy":"no-referrer","X-Content-Type-Options":"nosniff",
    "Content-Security-Policy":"default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'"})
  var status = Http400
  var html = page("Sign-in expired","Start again from Ranked in Sylphia.")
  try:
    checkAuth req.url.query.len in 1..2048,"Invalid query"
    var params:Table[string,string]
    for k,v in decodeQuery(req.url.query):
      checkAuth k notin params,"Duplicate parameter"
      params[k] = v
    a.pending.expire(now)
    a.pairs.expire(now)
    if req.url.path == discordStart:
      let challenge = params.getOrDefault("challenge")
      checkAuth challenge.validHash and a.pending.len < 256,"Invalid challenge"
      let state = newKey()
      let verifier = newKey()
      let browser = newKey()
      a.pending[state] = Attempt(until:now+300000,verifier:verifier,challenge:challenge,browser:browser)
      let proof = base64.encode(sha256(verifier),safe=true).strip(chars={'='})
      headers["Set-Cookie"] = cookie & browser & "; Secure; HttpOnly; SameSite=Lax; Path=/; Max-Age=300"
      headers["Location"] = "https://discord.com/oauth2/authorize?" & encodeQuery({
        "client_id":appId,"redirect_uri":officialLobby & discordCallback,"scope":"identify",
        "response_type":"code","prompt":"consent","state":state,
        "code_challenge":proof,"code_challenge_method":"S256"})
      status = Http302
      html = ""
    else:
      let state = params.getOrDefault("state")
      checkAuth state in a.pending and params.getOrDefault("iss","https://discord.com") == "https://discord.com","Invalid state"
      let attempt = a.pending[state]
      var matched = false
      for item in string(req.headers.getOrDefault("Cookie")).split(';'):
        if item.strip == cookie & attempt.browser: matched = true
      checkAuth matched,"Missing cookie"
      a.pending.del(state)
      headers["Set-Cookie"] = cookie & "; Secure; HttpOnly; SameSite=Lax; Path=/; Max-Age=0"
      if "error" in params:
        status = Http200
        html = page("Sign-in cancelled","You can close this tab and return to Sylphia.")
      else:
        let code = params.getOrDefault("code")
        checkAuth code.len in 1..512 and a.active < 8 and a.pairs.len < 256,"Unavailable"
        inc a.active
        defer: dec a.active
        var account = await a.exchange(code,attempt.verifier)
        let pin = newKey()[0..<12]
        account.until = now+120000
        a.pairs[sha256Hex(attempt.challenge & pin)] = account
        status = Http200
        html = page("Return to Sylphia","Paste this one-time code into Ranked on the device where you started sign-in.<code>" &
          pin & "</code>Expires in two minutes. Never share this code. If you did not start sign-in, close this tab.")
  except CatchableError:
    html = page("Couldn’t sign in","Open Ranked and try again. Use the same browser and allow cookies for sign-in.")
  await req.respond(status,html,headers)

proc signOut*(a:DiscordAuth,device:string) =
  if device in a.sessions:
    if a.sessions[device].persisted: removeFile(a.sessionFile(device))
    a.sessions.del(device)

proc redeem*(a:DiscordAuth,proof,pin,device:string,now:int64,remember=false):string =
  checkAuth a.enabled and proof.validHash and pin.len == 12 and pin.allCharsInSet(HexDigits),"Invalid sign-in"
  let key = sha256Hex(sha256Hex(proof) & pin.toLowerAscii)
  checkAuth key in a.pairs and now < a.pairs[key].until,"Code expired or incorrect. Check your code."
  let wall = getTime().toUnix()
  a.pruneSessions(wall)
  checkAuth device.validHash and (device in a.sessions or a.sessions.len < maxSessions),"Try signing in later"
  var identity = a.pairs[key]
  a.pairs.del(key)
  identity.until = wall+(if remember: sessionLifetime else: transientLifetime)
  identity.device = device
  result = newKey()
  let entry = SavedSession(identity:identity,digest:sha256Hex(result),persisted:remember)
  if remember:
    let path = a.sessionFile(device)
    let tmp = path & ".tmp"
    checkAuth not symlinkExists(tmp) and not symlinkExists(path),"Invalid session file"
    writeFile(tmp,$(%*{"id":identity.account,"name":identity.name,"expires":identity.until,"digest":entry.digest}))
    moveFile(tmp,path)
  else: a.signOut(device)
  a.sessions[device] = entry

proc resolve*(a:DiscordAuth,token,device:string):Identity =
  let entry = a.sessions.getOrDefault(device)
  checkAuth token.validHash and entry.digest == sha256Hex(token) and
    entry.identity.until > getTime().toUnix(),"Session expired. Sign in again."
  result = entry.identity

proc playerId*(a:DiscordAuth,user:Identity):string =
  a.links.getOrDefault(user.account,user.account)

proc unlinked*(a:DiscordAuth,user:Identity):bool =
  if user.account in a.links: return false
  for device in a.links.values:
    if device == user.device: return false
  true

proc link*(a:DiscordAuth,user:Identity) =
  checkAuth a.unlinked(user),"Already linked"
  var updated = a.links
  updated[user.account] = user.device
  writeFile(a.linkFile & ".tmp",$(%updated))
  moveFile(a.linkFile & ".tmp",a.linkFile)
  a.links = move updated
