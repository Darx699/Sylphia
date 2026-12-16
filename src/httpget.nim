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
