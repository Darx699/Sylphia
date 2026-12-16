## Local Discord desktop IPC for the Windows client. No remote endpoint or token.
## The game calls updatePresence periodically on its main thread.
import std/[json, monotimes, os, strutils, times]
from std/unicode import runes, add, validateUtf8
when defined(windows):
  import std/winlean as win

const
  sylphiaId = "1346947564112707614"
  frameLimit = 65536
  backoff = 15000'i64
  minChange = 4000'i64

proc displayText(s: string): string =
  for r in s.runes:
    if int(r) < 32 or int(r) == 127: continue
    let before = result.len
    result.add r
    if result.len > 128:
      result.setLen(before)
      break
  result = result.strip()
  if result.len == 1: result = "♪ " & result
  if result.len == 0 or result.validateUtf8 != -1: result = "Unknown track"

proc packet(op: int, payload: string): string =
  result = newString(8)
  for i in 0..3:
    result[i] = char((op shr (8*i)) and 255)
    result[4+i] = char((payload.len shr (8*i)) and 255)
  result.add payload

proc number(s:string, pos:int): int =
  for i in 0..3: result = result or (ord(s[pos+i]) shl (8*i))

proc shallow(s: string): bool =
  var quoted, escape: bool
  var depth: int
  for c in s:
    if quoted:
      if escape: escape = false
      elif c == '\\': escape = true
      elif c == '"': quoted = false
    elif c == '"': quoted = true
    elif c in {'[','{'}:
      inc depth
      if depth > 16: return false
    elif c in {']','}'}:
      dec depth
      if depth < 0: return false
  depth == 0 and not quoted

when defined(windows):
  proc setPipeState(pipe: win.Handle, mode, count, timeout: ptr int32): int32 {.
    stdcall, dynlib: "kernel32", importc: "SetNamedPipeHandleState".}

  type Session = object
    pipe: win.Handle
    ready: bool
    retry, deadline, nextSend: int64
    input, previous, pending: string
    serial: int
    started: int64
    activityKey: string
    basic, textOnly: bool
  var rpc: Session

  proc send(s: Session, value: string): bool =
    var sent: int32
    win.writeFile(s.pipe, unsafeAddr value[0], value.len.int32, addr sent, nil) != 0 and sent == value.len

  proc requestActivity(s: var Session, activity: JsonNode): bool =
    inc s.serial
    s.pending = $s.serial
    let msg = %*{"cmd":"SET_ACTIVITY", "nonce":s.pending,
                "args":{"pid":getCurrentProcessId(),"activity":activity}}
    s.send(packet(1,$msg))

  proc resetPipe(s: var Session, retry: int64) =
    if s.pipe != 0: discard win.closeHandle(s.pipe)
    s = Session(retry: retry)

  proc connectPipe(s: var Session, address, id: string, now: int64): bool =
    # SECURITY_SQOS_PRESENT with anonymous impersonation level, local paths only.
    let pipe = win.createFileW(newWideCString(address), win.GENERIC_READ or win.GENERIC_WRITE,
      0, nil, 3, 0x00100000, 0)
    if pipe == win.INVALID_HANDLE_VALUE: return false
    var mode = win.PIPE_NOWAIT
    if setPipeState(pipe,addr mode,nil,nil) == 0:
      discard win.closeHandle(pipe)
      return false
    s.pipe = pipe
    s.deadline = now + 10000
    let hello = %*{"v":1,"client_id":id}
    if not s.send(packet(0,$hello)):
      s.resetPipe(now + backoff)
      return false
    true

  proc receive(s: var Session): bool =
    # Read a bounded amount at each tick. Preserve fragmented frames.
    var available: int32
    if not win.peekNamedPipe(s.pipe,nil,0,nil,addr available,nil): return false
    if available > 0:
      var chunk: array[16384,char]
      var count: int32
      if win.readFile(s.pipe,addr chunk[0],min(available,chunk.len.int32),addr count,nil) == 0 or count <= 0:
        return false
      let start = s.input.len
      s.input.setLen(start+count)
      copyMem(addr s.input[start],addr chunk[0],count)
    for i in 0..<12:
      if s.input.len < 8: break
      let op = number(s.input,0)
      let n = number(s.input,4)
      if n > frameLimit: return false
      if s.input.len < n+8: break
      let payload = s.input[8..<8+n]
      s.input = s.input[8+n..^1]
      case op
      of 1:
        if not shallow(payload): return false
        let msg = parseJson(payload)
        if msg.kind != JObject: return false
        let evt = msg{"evt"}.getStr()
        if evt == "ERROR":
          # Retry without optional fields if an older client rejects them,
          # or the application has not published the logo asset yet.
          if s.ready and not s.textOnly and s.pending.len > 0 and msg{"nonce"}.getStr() == s.pending:
            if s.basic: s.textOnly = true
            else: s.basic = true
            s.pending = ""
            s.deadline = 0
            s.previous = ""
            continue
          return false
        if not s.ready:
          if evt != "READY" or msg{"cmd"}.getStr() != "DISPATCH": return false
          s.ready = true
          s.deadline = 0
        elif msg{"cmd"}.getStr() == "SET_ACTIVITY" and msg{"nonce"}.getStr() == s.pending:
          s.pending = ""
          s.deadline = 0
      of 3:
        if not s.send(packet(4,payload)): return false
      of 4: discard
      else: return false
    s.input.len <= frameLimit+8

  proc service(s: var Session, details,state:string,now:int64,
               listening = false, positionUs = 0'i64, durationUs = 0'i64) =
    try:
      if not s.receive() or (s.deadline != 0 and now >= s.deadline):
        s.resetPipe(now+backoff)
        return
      if not s.ready or now < s.nextSend or s.pending.len > 0: return
      let action = displayText(details)
      let subject = displayText(state)
      let kind = if listening: 2 else: 0
      let key = $kind & "\n" & action & "\n" & subject
      let elapsed = if listening: clamp(positionUs,0'i64,durationUs) div 1_000_000 else: 0'i64
      let start = getTime().toUnix - elapsed
      # Use whole Unix seconds for desktop RPC. Ignore rounding jitter, but
      # resynchronise after seeking, resuming or looping the same recording.
      if key != s.activityKey or (listening and abs(start-s.started) > 1):
        s.started = start
        s.activityKey = key
      let activity = %*{"type":kind,"details":action,"state":subject,
                         "timestamps":{"start":s.started}}
      if listening and durationUs > 0:
        activity["timestamps"]["end"] = %(s.started + (durationUs+999_999) div 1_000_000)
      if not s.textOnly:
        activity["assets"] = %*{"large_image":"logo","large_text":"Sylphia"}
      if not s.basic:
        activity["buttons"] = %*[
          {"label":"Download Sylphia","url":"https://darx699.itch.io/sylphia"},
          {"label":"Join Discord","url":"https://discord.gg/JWrMKjJszS"}]
        # Show “Listening to <title>” or “Playing <chart>” in member lists.
        activity["status_display_type"] = %(if listening: 2 elif action == "Playing": 1 else: 0)
      let body = $activity
      if body == s.previous: return
      if not s.requestActivity(activity):
        s.resetPipe(now+backoff)
        return
      s.previous = body
      s.nextSend = now+minChange
      s.deadline = now+12000
    except CatchableError:
      s.resetPipe(now+backoff)

proc closePresence*() =
  when defined(windows):
    if rpc.ready: discard rpc.requestActivity(newJNull())
    rpc.resetPipe(0)

proc updatePresence*(enabled:bool, details,state:string,
                     listening = false, positionUs = 0'i64, durationUs = 0'i64) =
  when defined(windows):
    if not enabled:
      if rpc.pipe != 0 or rpc.retry != 0: closePresence()
      return
    let now = getMonoTime().ticks div 1_000_000
    if rpc.pipe == 0:
      if now < rpc.retry: return
      rpc.retry = now+backoff
      for i in 0..9:
        if rpc.connectPipe(r"\\?\pipe\discord-ipc-" & $i,sylphiaId,now): break
    if rpc.pipe != 0: rpc.service(details,state,now,listening,positionUs,durationUs)
