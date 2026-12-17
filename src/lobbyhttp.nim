## One bounded request at a time, never block the game loop on network I/O.
import std/[uri, strutils, monotimes, atomics]
import ./[lobbywire, charts, mapshare]
from ./peer import maxMapBytes
include winhttpapi

proc validLobbyUrl*(url:string):bool =
  if url.len notin 10..254 or url.find({'\0'..' ','\\','\x7f'..'\xff'}) >= 0: return false
  try:
    let part = parseUri(url)
    let host = part.hostname
    if host.len == 0 or not host.allCharsInSet(Letters+Digits+{'.','-'}) or
        host.startsWith(".") or host.endsWith(".") or ".." in host: return false
    if part.scheme != "https" and not (part.scheme == "http" and host == "127.0.0.1"): return false
    if part.port.len > 0 and (part.port.len > 5 or not part.port.allCharsInSet(Digits) or
        parseInt(part.port) notin 1..65535): return false
    result = url == part.scheme & "://" & host & (if part.port.len > 0: ":" & part.port else: "")
  except CatchableError: return false

type
  Request = object
    url, body, downloadFp, root:string
    generation:int
  Reply = object
    data:string
    song:Song
    generation:int

var
  generation: Atomic[int]
  received: Atomic[int]
  input: Channel[Request]
  output: Channel[Reply]
  worker: Thread[void]
  running: bool

proc post(job:Request):string =
  when defined(windows):
    template check(ok:bool) =
      if not (ok): return ""
    check validLobbyUrl(job.url) and job.body.len in 1..lobbyBodyLimit
    let address = parseUri(job.url)
    let secure = address.scheme == "https"
    let port = if address.port.len > 0: parseInt(address.port) elif secure: 443 else: 80
    let ses = WinHttpOpen(newWideCString("Sylphia/0.7"),1,nil,nil,0)
    check ses != nil
    defer: discard WinHttpCloseHandle(ses)
    check WinHttpSetTimeouts(ses,2500,3000,5000,4500) != 0
    let conn = WinHttpConnect(ses,newWideCString(address.hostname),uint16(port),0)
    check conn != nil
    defer: discard WinHttpCloseHandle(conn)
    let req = WinHttpOpenRequest(conn,newWideCString("POST"),newWideCString(lobbyPath),
      nil,nil,nil,if secure: 0x00800000'u32 else: 0'u32)
    check req != nil
    defer: discard WinHttpCloseHandle(req)
    var disabled = 7'u32 # no automatic credentials, redirects or cookies
    check WinHttpSetOption(req,63,addr disabled,4) != 0
    let headers = "Content-Type: application/octet-stream\r\n"
    let size = job.body.len.uint32
    check job.generation == generation.load()
    check WinHttpSendRequest(req,newWideCString(headers),headers.len.uint32,
      unsafeAddr job.body[0],size,size,0) != 0
    check WinHttpReceiveResponse(req,nil) != 0
    var status:uint32
    var len = 4'u32
    check WinHttpQueryHeaders(req,0x20000013,nil,addr status,addr len,nil) != 0 and status == 200
    let download = job.downloadFp.len == 64
    let limit = if download: maxMapBytes+mapPrefix.len else: 4*1024*1024
    let deadline = getMonoTime().ticks+(if download: 60_000_000_000'i64 else: 6_000_000_000'i64)
    var buffer:array[16384,char]
    while true:
      check job.generation == generation.load() and getMonoTime().ticks < deadline
      var count:uint32
      check WinHttpReadData(req,addr buffer[0],buffer.len.uint32,addr count) != 0
      if count == 0: break
      let old = result.len
      check old+count.int <= limit
      result.setLen(old+count.int)
      copyMem(addr result[old],addr buffer[0],count.int)
      if download: received.store(result.len)

proc lobbyReceived*():int = received.load()

proc run() {.thread.} =
  while true:
    let job = input.recv()
    if job.generation == 0: return
    if job.generation != generation.load(): continue
    var reply = Reply(generation:job.generation)
    try:
      reply.data = post(job)
      if job.downloadFp.len > 0 and reply.data.startsWith(mapPrefix):
        if job.generation != generation.load(): continue
        reply.song = installMap(reply.data[mapPrefix.len..^1],job.downloadFp,job.root)
        reply.data = "{\"installed\":true}"
      elif reply.data.len > 4*1024*1024: reply.data = ""
    except CatchableError:
      reply.data = if job.downloadFp.len > 0: "{\"error\":\"Map verification or installation failed\"}" else: ""
    if job.generation == generation.load(): output.send(move reply)

proc cancelLobby*() =
  discard generation.fetchAdd(1)
  if running:
    while input.tryRecv().dataAvailable: discard
    while output.tryRecv().dataAvailable: discard

proc sendLobby*(url:string,body:sink string,downloadFp="",root="") =
  if not running:
    input.open()
    output.open()
    createThread(worker,run)
    running = true
  cancelLobby()
  received.store(0)
  input.send(Request(url:url,body:move body,downloadFp:downloadFp,root:root,generation:generation.load()))

proc takeLobby*(reply:var string,song:var Song):bool =
  if not running: return false
  while true:
    var msg = output.tryRecv()
    if not msg.dataAvailable: return false
    if msg.msg.generation == generation.load():
      reply = move msg.msg.data
      song = move msg.msg.song
      return true

proc stopLobby*() =
  if not running: return
  cancelLobby()
  input.send(Request())
  worker.joinThread()
  output.close()
  input.close()
  reset output
  reset input
  running = false
