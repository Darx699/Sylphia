## Network surface for MusicBrainz and Cover Art Archive only.
## Resolve CAA's redirects explicitly so no chart or response can select
## another service, a local path, a cleartext connection or a custom port.
import std/[atomics, monotimes, strutils, uri]

when defined(windows):
  {.push stdcall, dynlib: "winhttp.dll", importc, gcsafe.}
  proc WinHttpOpen(agent: WideCString, mode: uint32, proxy, bypass: WideCString,
                   flags: uint32): pointer
  proc WinHttpConnect(session: pointer, host: WideCString, port: uint16,
                      reserved: uint32): pointer
  proc WinHttpOpenRequest(conn: pointer, verb, path, version, referer: WideCString,
                          accept: pointer, flags: uint32): pointer
  proc WinHttpSetTimeouts(handle: pointer, dns, conn, send, recv: int32): int32
  proc WinHttpSetOption(handle: pointer, option: uint32, data: pointer, size: uint32): int32
  proc WinHttpSendRequest(handle: pointer, headers: WideCString, size: uint32,
                          body: pointer, length, total: uint32, context: uint): int32
  proc WinHttpReceiveResponse(handle, reserved: pointer): int32
  proc WinHttpQueryHeaders(handle: pointer, prop: uint32, name: WideCString,
                           buf: pointer, size, index: ptr uint32): int32
  proc WinHttpReadData(handle, buffer: pointer, size: uint32, count: ptr uint32): int32
  proc WinHttpCloseHandle(handle: pointer): int32
  {.pop.}

var online*: Atomic[bool]

proc checkOnline*() =
  if not online.load(): raise newException(IOError,"Cover lookup disabled")

when defined(windows):
  proc getOnce(session: pointer, host, path: string, limit: int, deadline: int64,
               redirect: var string): string =
    template require(ok: bool) =
      if not ok: raise newException(IOError,"Album lookup unavailable")
    let conn = WinHttpConnect(session,newWideCString(host),443,0)
    require conn != nil
    defer: discard WinHttpCloseHandle(conn)
    let request = WinHttpOpenRequest(conn,newWideCString("GET"),newWideCString(path),
                                     nil,nil,nil,0x00800000)
    require request != nil
    defer: discard WinHttpCloseHandle(request)
    var disabled = 1'u32 or 2'u32 or 4'u32  # cookies, redirects, automatic auth
    require WinHttpSetOption(request,63,addr disabled,4) != 0
    checkOnline()
    require WinHttpSendRequest(request,nil,0,nil,0,0,0) != 0
    checkOnline()
    require WinHttpReceiveResponse(request,nil) != 0
    var status, length: uint32
    var size = 4'u32
    require WinHttpQueryHeaders(request,0x20000013,nil,addr status,addr size,nil) != 0
    if status in [301'u32,302,303,307,308]:
      var location = newWideCString(4096)
      size = 8192
      require WinHttpQueryHeaders(request,33,nil,location[0].addr,addr size,nil) != 0
      redirect = $location
      return
    if status == 404: return
    require status == 200
    size = 4
    let known = WinHttpQueryHeaders(request,0x20000005,nil,addr length,addr size,nil) != 0
    require not known or length.int <= limit
    var buffer = newString(32768)
    while true:
      checkOnline()
      require getMonoTime().ticks <= deadline
      var n: uint32
      require WinHttpReadData(request,addr buffer[0],buffer.len.uint32,addr n) != 0
      if n == 0: break
      let start = result.len
      require start+n.int <= limit
      result.setLen(start+n.int)
      copyMem(addr result[start],addr buffer[0],n.int)
    require not known or result.len == length.int

proc coverGet*(address: string, limit: int, agent: string): string =
  when defined(windows):
    let session = WinHttpOpen(newWideCString(agent),1,nil,nil,0)
    if session == nil: return
    defer: discard WinHttpCloseHandle(session)
    if WinHttpSetTimeouts(session,2500,2500,2500,3500) == 0: return
    var url = address
    let deadline = getMonoTime().ticks+12_000_000_000'i64
    for hop in 0..5:
      checkOnline()
      if getMonoTime().ticks > deadline or url.len notin 12..4095 or
          url.find({'\0'..' ', '\\', '\x7f'..'\xff'}) >= 0: return
      let parts = parseUri(url)
      let host = parts.hostname.toLowerAscii
      let archive = host == "archive.org" or host.endsWith(".archive.org")
      if host notin ["musicbrainz.org","coverartarchive.org"] and not archive: return
      if hop != 0 and host == "musicbrainz.org": return
      if not host.allCharsInSet(Letters+Digits+{'.','-'}) or
          parts.port notin ["","443"] or parts.username != "" or parts.password != "" or
          not parts.path.startsWith('/') or parts.anchor != "": return
      # Legacy CAA replies advertise http://archive.org. Always connect via TLS.
      if parts.scheme != "https" and not (parts.scheme == "http" and archive): return
      var path = parts.path
      if parts.query.len > 0: path.add "?" & parts.query
      var redirect: string
      let data = getOnce(session,host,path,limit,deadline,redirect)
      if redirect.len == 0: return data
      if redirect.startsWith("/") and not redirect.startsWith("//"):
        url = "https://" & host & redirect
      else: url = redirect
