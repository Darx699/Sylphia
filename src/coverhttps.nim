## Network surface for MusicBrainz and Cover Art Archive only.
## Resolve CAA's redirects explicitly so no chart or response can select
## another service, a local path, a cleartext connection or a custom port.
import std/[atomics, monotimes, strutils, uri]

include winhttpapi

var online*: Atomic[bool]

proc checkOnline*() =
  if not online.load(): raise newException(IOError,"Cover lookup disabled")

include httpget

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
