## Direct, two-player rhythm duels. All work runs on the owner's game loop.
## Call poll every frame, including on results, then close before dropping the peer.
import std/[monotimes, nativesockets, net, os, strutils]
from std/unicode import validateUtf8, runes, add

const
  defaultPeerPort* = 38471
  maxMapBytes* = 48 * 1024 * 1024
  chunkSize = 32 * 1024
  transferBudget = 4 * (chunkSize + 48)
  maxFrame = 1024
  maxPending = 16384
  countdownMs = 3000
  timeoutMs = 10000
  maxClock = 100_000_000_000_000'i64
  wireVersion = "SYLPHIA/2"

type
  Transfer = enum
    mtIdle, mtRequested, mtOffer, mtSending, mtReceiving, mtComplete
  PeerPhase* = enum
    ppOffline, ppListening, ppConnecting, ppLobby, ppCountdown, ppPlaying, ppResults
  Stats* = object
    score*, combo*: int
    accuracy*, progress*, x*, y*: float64
    failed*: bool
  Peer* = ref object
    phase*: PeerPhase
    message*, remoteName*, remoteTitle*, remoteFingerprint*, remoteRules*: string
    hosting*, ready*, remoteReady*, matched*, finished*, remoteFinished*: bool
    remote*: Stats
    port*, pingMs*: int
    socket: Socket
    name, title, fingerprint, rules, input, pending: string
    connected, arming: bool
    localRevision, mapRevision, remoteRevision, round: int
    deadline, lastHeard, lastSent, lastPing, pingAt, startAt, rateWindow: int64
    samples, packetCount: int
    latency: array[8, tuple[rtt, offset: int64]]
    transfer: Transfer
    fileData, scratch: string
    requestId, fileSize, offset, chunkLeft: int
    transferDeadline: int64

proc nowMs(): int64 = getMonoTime().ticks div 1_000_000

proc untilStartMs*(p: Peer): int =
  ## Signed time until chart launch on the local monotonic clock.
  if p != nil and p.startAt != 0: int(p.startAt - nowMs()) else: 0

proc locked*(p: Peer): bool =
  ## Prevent UI changes during the short final handshake or a running match.
  p != nil and (p.arming or p.phase in {ppCountdown, ppPlaying})

proc sameMap*(p: Peer): bool =
  p != nil and p.fingerprint.len > 0 and p.fingerprint == p.remoteFingerprint

proc mapRequested*(p: Peer): bool = p != nil and p.transfer == mtOffer

proc transferring*(p: Peer): bool =
  p != nil and p.transfer notin {mtIdle, mtComplete}

proc mapProgress*(p: Peer): float =
  if p != nil and p.fileSize > 0: p.offset / p.fileSize else: 0.0

proc clearTransfer(p: Peer) =
  p.transfer = mtIdle
  reset p.fileData
  p.fileSize = 0
  p.offset = 0
  p.chunkLeft = 0
  p.transferDeadline = 0

proc stop(p: Peer, reason: string) =
  if p.isNil: return
  if p.socket != nil:
    try: p.socket.close()
    except CatchableError: discard
    p.socket = nil
  p.phase = ppOffline
  p.connected = false
  p.arming = false
  p.startAt = 0
  p.matched = false
  p.ready = false
  p.remoteReady = false
  p.clearTransfer()
  p.message = reason

proc close*(p: Peer) = p.stop("Disconnected")

proc valid(test: bool) =
  if not test: raise newException(ValueError, "Invalid duel frame")

proc number(s: string, maximum: int64): int64 =
  # Reject signs, exponents, NaNs, overflows and trailing junk.
  valid(s.len in 1..15)
  for c in s:
    valid(c in {'0'..'9'})
    result = result * 10 + ord(c) - ord('0')
  valid(result <= maximum)

proc clean(s: string, maximum: int): string =
  if s.validateUtf8 != -1: return ""
  for r in s.runes:
    if r.int < 32 or r.int in 127..159 or r.int in 0x2028..0x202e or
        r.int in 0x2066..0x2069: continue
    let before = result.len
    result.add(r)
    if result.len > maximum:
      result.setLen(before)
      break
  result = result.strip()

proc initPeer(name: string, hosting: bool): Peer =
  result = Peer(name: clean(name, 48), hosting: hosting,
                remote: Stats(x: 1, y: 1))
  if result.name.len == 0: result.name = if hosting: "Host" else: "Guest"

proc socketAddress(ip: string, port: int, storage: var Sockaddr_storage): SockLen =
  let address = parseIpAddress(ip)
  valid(address.family == IpAddressFamily.IPv4)
  address.toSockAddr(Port(port), storage, result)

proc hostPeer*(name: string, port = defaultPeerPort, bindIp = "0.0.0.0"): Peer =
  ## Port 0 asks the OS for an available port. Use bindIp="127.0.0.1" for tests.
  result = initPeer(name, true)
  if port notin 0..65535:
    result.stop("Invalid host port")
    return
  try:
    var storage: Sockaddr_storage
    let size = socketAddress(bindIp, port, storage)
    result.socket = newSocket(buffered = false)
    let fd = result.socket.getFd()
    fd.setBlocking(false)
    if fd.bindAddr(cast[ptr SockAddr](addr storage), size) < 0:
      raiseOSError(osLastError())
    result.socket.listen(1)
    result.port = result.socket.getLocalAddr()[1].int
    result.phase = ppListening
    result.message = "Waiting on TCP port " & $result.port
  except CatchableError:
    result.stop("Cannot host on this address or port")

proc wouldBlock(): bool =
  let err = osLastError().int32
  when defined(windows):
    err in [WSAEWOULDBLOCK, WSAEINPROGRESS, WSAEINTR]
  else:
    err in [EWOULDBLOCK, EINPROGRESS, EAGAIN, EINTR]

proc joinPeer*(name, address: string): Peer =
  result = initPeer(name, false)
  try:
    valid(address.len in 1..64)
    let pieces = address.strip().split(':')
    valid(pieces.len in 1..2)
    result.port = if pieces.len == 2: number(pieces[1], 65535).int else: defaultPeerPort
    valid(result.port > 0)
    var storage: Sockaddr_storage
    let size = socketAddress(pieces[0], result.port, storage)
    result.socket = newSocket(buffered = false)
    let fd = result.socket.getFd()
    fd.setBlocking(false)
    if fd.connect(cast[ptr SockAddr](addr storage), size) < 0 and not wouldBlock():
      result.stop("Cannot reach host")
      return
    result.phase = ppConnecting
    result.deadline = nowMs() + timeoutMs
    result.message = "Connecting..."
  except ValueError:
    result.stop("Enter an IPv4 address with optional port")
  except CatchableError:
    result.stop("Cannot reach host")

proc queue(p: Peer, line: string) =
  if not p.connected: return
  if line.len > maxFrame or p.pending.len + line.len + 1 > maxPending + transferBudget:
    p.stop("Peer too slow")
    return
  p.pending.add(line)
  p.pending.add('\n')

proc refresh(p: Peer) =
  p.matched = p.sameMap and p.rules == p.remoteRules
  if p.phase == ppLobby:
    p.message =
      if p.transfer == mtOffer: "Guest requested this map"
      elif p.transfer == mtRequested: "Waiting for host approval"
      elif p.transfer == mtSending: "Sending map"
      elif p.transfer == mtReceiving: "Downloading map"
      elif p.transfer == mtComplete: "Verifying map"
      elif p.fingerprint.len == 0: "Select a map"
      elif p.remoteFingerprint.len == 0: "Waiting for map"
      elif p.remoteFingerprint != p.fingerprint: "Choose the same map"
      elif not p.matched: "Match gameplay settings"
      elif p.ready and p.remoteReady: "Synchronizing clocks..."
      elif p.ready: "Map matched · waiting for ready"
      elif p.remoteReady: "Opponent ready"
      else: "Ready to play"

proc sendMap(p: Peer) =
  if not p.connected: return
  inc p.localRevision
  p.mapRevision = p.localRevision
  p.queue("M\t" & $p.localRevision & "\t" & p.title & "\t" & p.fingerprint & "\t" & p.rules)

proc selectMap*(p: Peer, title, fingerprint, rules: string) =
  ## Use a stable content fingerprint and a deterministic gameplay rule signature.
  if p == nil or p.phase notin {ppConnecting, ppListening, ppLobby} or p.arming: return
  if fingerprint.len > 128 or rules.len > 512 or fingerprint != clean(fingerprint, 128) or
      rules != clean(rules, 512):
    p.stop("Invalid map or gameplay signature")
    return
  let label = clean(title, 192)
  # A display-only rename or library refresh cannot invalidate the shared map.
  if p.fingerprint == fingerprint and p.rules == rules and fingerprint.len > 0:
    p.title = label
    return
  if p.hosting: p.clearTransfer()
  p.title = label
  p.fingerprint = fingerprint
  p.rules = rules
  p.ready = false
  p.remoteReady = false
  p.sendMap()
  p.refresh()

proc requestMap*(p: Peer): bool =
  ## Guest explicitly asks for the exact revision advertised by the host.
  if p == nil or p.hosting or p.phase != ppLobby or p.locked or p.sameMap or
      p.transfer != mtIdle or p.remoteFingerprint.len != 64 or
      not p.remoteFingerprint.allCharsInSet(HexDigits): return false
  inc p.requestId
  p.transfer = mtRequested
  p.transferDeadline = nowMs() + 90_000
  p.queue("X\t" & $p.requestId & "\t" & $p.remoteRevision & "\t" & p.remoteFingerprint)
  p.refresh()
  p.connected

proc declineMap*(p: Peer) =
  if not p.mapRequested: return
  p.queue("N\t" & $p.requestId)
  p.clearTransfer()
  p.refresh()

proc sendMapData*(p: Peer, data: sink string): bool =
  ## The host application supplies bytes only after accepting the request.
  if not p.mapRequested or p.phase != ppLobby or p.locked: return false
  if data.len notin 1..maxMapBytes:
    p.declineMap()
    return false
  p.fileSize = data.len
  p.fileData = move data
  p.transfer = mtSending
  p.transferDeadline = nowMs() + 30_000
  p.queue("B\t" & $p.requestId & "\t" & p.fingerprint & "\t" & $p.fileSize)
  p.refresh()
  p.connected

proc takeMapData*(p: Peer, data: var string): bool =
  ## The caller must parse and hash-check these untrusted bytes before installation.
  if p == nil or p.transfer != mtComplete: return false
  data = move p.fileData
  p.clearTransfer()
  p.refresh()
  true

proc queueChunks(p: Peer, now: int64) =
  # Keep enough headroom for ordinary frames and interleave heartbeats.
  while p.transfer == mtSending and p.pending.len + chunkSize + 48 <= transferBudget:
    let n = min(chunkSize, p.fileSize - p.offset)
    p.queue("D\t" & $p.requestId & "\t" & $n)
    if not p.connected: return
    let at = p.pending.len
    p.pending.setLen(at+n)
    copyMem(addr p.pending[at], addr p.fileData[p.offset], n)
    p.offset += n
    p.transferDeadline = now + 30_000
    if p.offset == p.fileSize:
      p.clearTransfer()
      p.refresh()

proc toggleReady*(p: Peer) =
  if p == nil or p.phase != ppLobby or not p.matched or p.arming or p.transferring: return
  p.ready = not p.ready
  inc p.localRevision
  p.queue("R\t" & $p.localRevision & "\t" & $p.remoteRevision & "\t" & $p.ready.int)
  p.refresh()

proc rematch*(p: Peer) =
  if p == nil or p.phase != ppResults: return
  p.phase = ppLobby
  p.finished = false
  p.remoteFinished = false
  p.remote = Stats(x: 1, y: 1)
  p.startAt = 0
  p.refresh()

proc settle(p: Peer) =
  if p.finished and p.remoteFinished:
    p.phase = ppResults
    p.message = "Duel complete"
    p.ready = false
    p.remoteReady = false
  elif p.finished:
    p.message = "Opponent still playing"

proc scaled(value: float64, maximum: float64): string =
  if value != value: return "0"
  $int(clamp(value, 0.0, maximum) * 1_000_000 + 0.5)

proc publish*(p: Peer, stats: Stats, finished = false) =
  ## Call each game frame. Regular updates are coalesced to at most 25 Hz.
  if p == nil or p.phase != ppPlaying or p.finished: return
  let now = nowMs()
  if not finished and (now - p.lastSent < 40 or p.pending.len > 2048): return
  p.lastSent = now
  let line = (if finished: "F" else: "S") & "\t" & $p.round &
    "\t" & $clamp(stats.score, 0, 100_000_000_000'i64) &
    "\t" & $clamp(stats.combo, 0, 10_000_000) &
    "\t" & scaled(stats.accuracy, 1) & "\t" & scaled(stats.progress, 1) &
    "\t" & scaled(stats.x + 1, 4) & "\t" & scaled(stats.y + 1, 4) &
    "\t" & $stats.failed.int
  p.queue(line)
  if finished and p.connected:
    p.finished = true
    p.settle()

proc launch(p: Peer, start: int64) =
  p.phase = ppCountdown
  p.arming = false
  p.message = "Get ready"
  p.startAt = start
  inc p.round

proc sample(p: Peer, sent, peerTime, now: int64) =
  valid(sent == p.pingAt and p.pingAt != 0)
  let rtt = now - sent
  p.latency[p.samples mod p.latency.len] = (rtt, peerTime - sent - rtt div 2)
  inc p.samples
  p.pingMs = rtt.int
  p.pingAt = 0

proc bestSample(p: Peer): tuple[rtt, offset: int64] =
  # Lower RTT reduces the effect of queueing and frame scheduling on clock offset.
  result = p.latency[0]
  for i in 1..<min(p.samples, p.latency.len):
    if p.latency[i].rtt < result.rtt: result = p.latency[i]

proc processLine(p: Peer, line: string, now: int64) =
  valid(line.len in 1..maxFrame)
  if now - p.rateWindow >= 1000:
    p.rateWindow = now
    p.packetCount = 0
  # Binary frames have a separate exact-size, per-poll byte budget.
  if not line.startsWith("D\t"):
    inc p.packetCount
    valid(p.packetCount <= 160)
  let f = line.split('\t', maxsplit = 10)
  if p.phase == ppConnecting:
    valid(f.len == 2 and f[0] == wireVersion and f[1].len > 0 and clean(f[1], 48) == f[1])
    p.remoteName = f[1]
    p.phase = ppLobby
    p.refresh()
    return
  case f[0]
  of "X":
    valid(f.len == 4 and p.hosting and p.phase == ppLobby and not p.arming)
    let id = number(f[1],1_000_000_000).int
    let target = number(f[2],1_000_000_000).int
    valid(id > p.requestId and p.transfer == mtIdle)
    p.requestId = id
    if target notin p.mapRevision..p.localRevision or p.fingerprint.len != 64 or
        f[3] != p.fingerprint or p.sameMap:
      p.queue("N\t" & $id)
    else:
      p.transfer = mtOffer
      p.transferDeadline = now + 60_000
      p.refresh()
  of "N":
    valid(f.len == 2 and not p.hosting)
    let id = number(f[1],1_000_000_000).int
    valid(id in 1..p.requestId)
    # A refused request can arrive just after the advertised map changed.
    if id == p.requestId and p.transfer == mtRequested:
      p.clearTransfer()
      p.refresh()
      p.message = "Host declined the map request"
  of "B":
    valid(f.len == 4 and not p.hosting and p.phase == ppLobby and
          p.transfer == mtRequested and f[2] == p.remoteFingerprint and
          number(f[1],1_000_000_000) == p.requestId)
    p.fileSize = number(f[3],maxMapBytes).int
    valid(p.fileSize > 0)
    p.transfer = mtReceiving
    p.transferDeadline = now + 30_000
    p.refresh()
  of "D":
    valid(f.len == 3 and not p.hosting and p.phase == ppLobby and
          p.transfer == mtReceiving and number(f[1],1_000_000_000) == p.requestId)
    p.chunkLeft = number(f[2],chunkSize).int
    valid(p.chunkLeft == min(chunkSize, p.fileSize-p.offset))
  of "M":
    valid(f.len == 5 and p.phase in {ppLobby, ppResults})
    let revision = number(f[1], 1_000_000_000).int
    valid(revision > p.remoteRevision and f[2] == clean(f[2], 192) and
          f[3] == clean(f[3], 128) and f[4] == clean(f[4], 512))
    p.remoteRevision = revision
    if not p.hosting: p.clearTransfer()
    p.remoteTitle = f[2]
    p.remoteFingerprint = f[3]
    p.remoteRules = f[4]
    p.remoteReady = false
    p.ready = false
    p.refresh()
  of "R":
    valid(f.len == 4 and p.phase in {ppLobby, ppResults})
    let revision = number(f[1], 1_000_000_000).int
    valid(revision > p.remoteRevision)
    p.remoteRevision = revision
    let target = number(f[2], 1_000_000_000).int
    p.remoteReady = number(f[3], 1) == 1 and p.matched and
                    target in p.mapRevision..p.localRevision
    p.refresh()
  of "P":
    valid(f.len == 2)
    let sent = number(f[1], maxClock)
    p.queue("Q\t" & $sent & "\t" & $now)
  of "Q":
    valid(f.len == 3)
    p.sample(number(f[1], maxClock), number(f[2], maxClock), now)
  of "A":
    # Lock both selections before committing to an absolute start time.
    valid(f.len == 2 and not p.hosting and p.phase == ppLobby and not p.arming)
    let revision = number(f[1], 1_000_000_000).int
    p.arming = revision == p.localRevision and p.matched and p.ready and p.remoteReady
    p.deadline = now + timeoutMs
    p.queue("K\t" & $p.arming.int)
  of "K":
    valid(f.len == 2 and p.hosting and p.phase == ppLobby and p.arming)
    p.arming = false
    if number(f[1], 1) == 1:
      valid(p.matched and p.ready and p.remoteReady)
      let sample = p.bestSample()
      valid(sample.rtt <= 1500)
      p.launch(now + countdownMs)
      p.queue("G\t" & $(p.startAt + sample.offset))
  of "G":
    valid(f.len == 2 and not p.hosting and p.phase == ppLobby and p.arming and
          p.matched and p.ready and p.remoteReady)
    let start = number(f[1], maxClock)
    valid(start - now in 250'i64..4000'i64)
    p.launch(start)
  of "S", "F":
    valid(f.len == 9 and p.phase in {ppCountdown, ppPlaying} and not p.remoteFinished)
    valid(number(f[1], 1_000_000_000) == p.round)
    p.remote = Stats(
      score: number(f[2], 100_000_000_000'i64).int,
      combo: number(f[3], 10_000_000).int,
      accuracy: number(f[4], 1_000_000).float / 1e6,
      progress: number(f[5], 1_000_000).float / 1e6,
      x: number(f[6], 4_000_000).float / 1e6 - 1,
      y: number(f[7], 4_000_000).float / 1e6 - 1,
      failed: number(f[8], 1) == 1)
    p.remoteFinished = f[0] == "F"
    p.settle()
  else: valid(false)

proc readFrames(p: Peer, now: int64) =
  let budget = if p.transfer in {mtRequested, mtReceiving}: transferBudget else: 4096
  if p.scratch.len < budget: p.scratch.setLen(budget)
  let received = p.socket.recv(addr p.scratch[0], budget)
  if received < 0 and wouldBlock(): return
  if received <= 0:
    p.stop("Opponent disconnected")
    return
  var i = 0
  while i < received:
    if p.chunkLeft > 0:
      let n = min(p.chunkLeft,received-i)
      p.fileData.setLen(p.offset+n)
      copyMem(addr p.fileData[p.offset],addr p.scratch[i],n)
      p.offset += n
      p.chunkLeft -= n
      i += n
      p.lastHeard = now
      p.transferDeadline = now + 30_000
      if p.offset == p.fileSize:
        p.transfer = mtComplete
        p.transferDeadline = 0
        p.refresh()
      continue
    if p.scratch[i] == '\n':
      p.processLine(p.input, now)
      if not p.connected: return
      p.input.setLen(0)
      p.lastHeard = now
    else:
      valid(p.input.len < maxFrame)
      p.input.add(p.scratch[i])
    inc i

proc flush(p: Peer) =
  if p.pending.len == 0: return
  let count = p.socket.send(addr p.pending[0], p.pending.len)
  if count < 0 and wouldBlock(): return
  if count <= 0:
    p.stop("Connection lost")
  else:
    p.pending = p.pending[count..^1]

proc connectStep(p: Peer, now: int64) =
  var fds = @[p.socket.getFd()]
  if p.hosting:
    if selectRead(fds, 0) != 1: return
    var client: owned(Socket)
    p.socket.accept(client, flags = {})
    p.socket.close()
    p.socket = client
    p.socket.getFd().setBlocking(false)
  else:
    let fd = fds[0]
    let writable = selectWrite(fds, 0)
    # Winsock signals a refused asynchronous connect as exceptional, not writable.
    if fd.getSockOptInt(SOL_SOCKET, SO_ERROR) != 0:
      p.stop("Connection refused")
      return
    if writable != 1: return
  p.socket.setSockOpt(OptNoDelay, true, level = IPPROTO_TCP.cint)
  p.phase = ppConnecting
  p.message = "Checking peer..."
  p.connected = true
  p.deadline = now + timeoutMs
  p.lastHeard = now
  p.queue(wireVersion & "\t" & p.name)
  p.sendMap()

proc poll*(p: Peer) =
  if p.isNil or p.phase == ppOffline: return
  let now = nowMs()
  try:
    if ((p.phase == ppConnecting or p.arming) and now >= p.deadline) or
       (p.connected and now - p.lastHeard >= timeoutMs):
      p.stop("Connection timed out")
      return
    if not p.connected:
      p.connectStep(now)
      if not p.connected: return
    p.readFrames(now)
    if not p.connected: return
    if p.transferDeadline > 0 and now >= p.transferDeadline:
      if p.mapRequested: p.declineMap()
      else:
        p.stop("Map transfer timed out")
        return
    let interval = if p.samples < 3: 120 else: 1000
    if now - p.lastPing >= interval and p.pingAt == 0:
      p.lastPing = now
      p.pingAt = now
      p.queue("P\t" & $now)
    elif p.pingAt != 0 and now - p.pingAt >= timeoutMs:
      p.stop("No response from opponent")
      return
    if p.hosting and p.phase == ppLobby and p.ready and p.remoteReady and
       p.matched and not p.arming and not p.transferring and p.samples >= 3:
      p.arming = true
      p.deadline = now + timeoutMs
      p.queue("A\t" & $p.remoteRevision)
    if p.phase == ppCountdown and now >= p.startAt:
      p.phase = ppPlaying
      p.message = "Playing"
    if p.connected:
      p.queueChunks(now)
      p.flush()
  except ValueError:
    p.stop("Incompatible or invalid duel data")
  except CatchableError:
    p.stop("Connection lost")
