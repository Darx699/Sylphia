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
