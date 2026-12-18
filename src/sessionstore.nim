## Only the official Sylphia session is persisted. Never store a Discord access
## token or fall back to plaintext on platforms without user-bound encryption.
import std/[os, strutils]

const sessionName* = "sylphia-session.dpapi"

func validToken(token:string):bool =
  token.len == 64 and token.allCharsInSet(HexDigits)

when defined(windows):
  type Blob = object
    size:uint32
    data:pointer
  {.push stdcall, dynlib: "crypt32.dll", importc, gcsafe.}
  proc CryptProtectData(input:ptr Blob,description:pointer,entropy:ptr Blob,
                        reserved,prompt:pointer,flags:uint32,output:ptr Blob):int32
  proc CryptUnprotectData(input:ptr Blob,description:pointer,entropy:ptr Blob,
                          reserved,prompt:pointer,flags:uint32,output:ptr Blob):int32
  {.pop.}
  proc LocalFree(data:pointer):pointer {.stdcall,dynlib:"kernel32.dll",importc,gcsafe.}

  proc protectedData(data:string,seal:bool):string =
    const noUi = 1'u32
    let domain = "Sylphia/official-session/v1"
    var entropy = Blob(size:uint32(domain.len),data:unsafeAddr domain[0])
    var input = Blob(size:uint32(data.len),data:unsafeAddr data[0])
    var output:Blob
    let ok = if seal: CryptProtectData(addr input,nil,addr entropy,nil,nil,noUi,addr output)
             else: CryptUnprotectData(addr input,nil,addr entropy,nil,nil,noUi,addr output)
    if ok == 0 or output.data == nil: return
    defer:
      zeroMem(output.data,output.size.int)
      discard LocalFree(output.data)
    if output.size notin 1'u32..4096'u32: return
    result = newString(output.size.int)
    copyMem(addr result[0],output.data,result.len)

proc saveSession*(root,token:string):bool =
  when defined(windows):
    if root.len == 0 or not token.validToken: return
    let file = root/sessionName
    let tmp = file & "." & $getCurrentProcessId() & ".tmp"
    try:
      if symlinkExists(file) or symlinkExists(tmp): return
      let blob = protectedData(token,true)
      if blob.len == 0: return
      writeFile(tmp,blob)
      moveFile(tmp,file)
      result = true
    except CatchableError: discard

proc readSession*(root:string):string =
  when defined(windows):
    if root.len == 0: return
    let file = root/sessionName
    try:
      if symlinkExists(file) or not fileExists(file) or getFileSize(file) notin 1..4096: return
      let blob = readFile(file)
      if blob.len notin 1..4096: return
      let token = protectedData(blob,false)
      if token.validToken: result = token
    except CatchableError: discard

proc forgetSession*(root:string):bool =
  when defined(windows):
    if root.len == 0: return
    let file = root/sessionName
    try:
      if symlinkExists(file): return
      if fileExists(file): removeFile(file)
      result = true
    except CatchableError: discard
  else:
    result = true
