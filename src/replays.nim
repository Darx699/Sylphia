## Ss*R replay recorder, bounded decoder and forward player.
## v1 cursor traces use live judgment. v2-5 carry explicit outcomes.
import std/[algorithm, math, os, sets, strutils, unicode]
import ./[digest, rhythm]

const
  MaxEvents = 1_000_000
  MaxFileBytes = 24 * 1024 * 1024 # > 1M maximum-width records plus header
  MaxIdentity = 4_096
  SampleIntervals = [4_167'i64, 8_333'i64, 16_667'i64]
  DefaultCursorBudget = 900_000

type
  EventKind = enum
    cursor, hit, miss, pause, giveUp, ending, startUnpause, cancelUnpause,
    finishUnpause, skip, cancelGiveUp

  Event = object
    time: int64
    kind: EventKind
    sequence: uint32
    note: int
    x, y: float32

  Replay* = object
    noPause*: bool
    chartId*, fingerprint*: string
    rules*: Rules
    version*: int
    endUs*: int64
    events: seq[Event]
    pos, prevCursor, nextCursor, maxIndex, pauses, outcomes: int
    lastCursor, interval: int64
    cursorBudget, cursorSamples: int
    overflow: bool

proc require(ok: bool, why: string) {.inline.} =
  if not ok: raise newException(ValueError, "Replay: " & why)

func matches*(rep: Replay, chartId, fingerprint: string, noteCount = high(int)): bool =
  rep.version in 1 .. 5 and rep.chartId == chartId and
    (rep.version < 5 or rep.fingerprint == fingerprint) and
    rep.maxIndex < noteCount

proc newReplay*(chartId, fingerprint: string, rules: Rules,
                replayMode = 1, replayLimit = 0): Replay =
  require(replayMode in 0..2 and replayLimit in 0..100_000, "invalid recording settings")
  let interval = SampleIntervals[replayMode]
  Replay(version: 5, chartId: chartId, fingerprint: fingerprint, rules: rules,
         interval: interval, lastCursor: -interval, maxIndex: -1,
         cursorBudget: (if replayLimit == 0: DefaultCursorBudget else: replayLimit))

proc append(rep: var Replay, event: Event) =
  # Reserve room for the terminator. Never abort an active song on overflow.
  if rep.events.len >= MaxEvents - 1:
    rep.overflow = true
    return
  rep.events.add(event)

proc capture*(rep: var Replay, s: Session, x, y: float64) =
  ## Call once immediately after step. Record outcomes even between samples.
  if s.timeUs < 0 or rep.overflow: return
  rep.endUs = s.timeUs
  while rep.pauses < s.pauses:
    rep.append Event(time: s.timeUs, kind: pause)
    inc rep.pauses
  # Reserve a slot per outstanding note plus the final END event. The user
  # limit affects cursor traces only, so a short trace never truncates scoring.
  let remaining = s.notes.len - rep.outcomes
  if rep.cursorSamples < rep.cursorBudget and rep.events.len < MaxEvents - 1 - remaining and
      s.timeUs - rep.lastCursor >= rep.interval:
    rep.append Event(time: s.timeUs, kind: cursor, x: x.float32, y: y.float32)
    rep.lastCursor = s.timeUs
    inc rep.cursorSamples
  for ev in s.events:
    rep.append Event(time: ev.timeUs, kind: (if ev.hit: hit else: miss),
                     note: ev.index)
    rep.maxIndex = max(rep.maxIndex, ev.index)
    inc rep.outcomes

proc rewind*(rep: var Replay) =
  rep.pos = 0
  rep.nextCursor = 0
  rep.prevCursor = -1

proc play*(rep: var Replay, s: var Session, timeUs: int64, x, y: var float64) =
  ## Apply all due actions in timestamp/sequence order, even after a stall.
  ## Playback is strictly visual. A replay must never update a personal best.
  s.events.setLen(0)
  if s.done or (rep.pos > 0 and timeUs < s.timeUs): return
  if rep.version == 1:
    # Preserve cursor samples skipped over by a slower playback framerate.
    var batch: seq[Judgment]
    while rep.pos < rep.events.len and rep.events[rep.pos].time <= timeUs:
      let e = rep.events[rep.pos]
      inc rep.pos
      if e.kind == cursor:
        x = e.x
        y = e.y
        s.step(e.time, x, y)
        batch.add(s.events)
      elif e.kind == ending:
        s.done = true
    s.timeUs = timeUs
    s.events = move(batch)
    return
  s.timeUs = timeUs
  while rep.pos < rep.events.len and rep.events[rep.pos].time <= timeUs:
    let e = rep.events[rep.pos]
    inc rep.pos
    case e.kind
    of cursor:
      x = e.x
      y = e.y
      rep.lastCursor = e.time
      rep.prevCursor = rep.pos-1
      rep.nextCursor = rep.pos
      while rep.nextCursor < rep.events.len and rep.events[rep.nextCursor].kind != cursor:
        inc rep.nextCursor
    of hit, miss:
      s.applyOutcome(e.note, e.kind == hit, e.time)
    of pause:
      s.recordPause()
    of ending:
      s.done = true
    else: discard  # A replay follows song time, without real-time pause waits.
  # Judgments and pauses can occur between samples. Never treat an action's
  # default (0,0) coordinates as a cursor point.
  if rep.prevCursor >= 0 and rep.nextCursor > rep.prevCursor and rep.nextCursor < rep.events.len:
    let
      prev = rep.events[rep.prevCursor]
      next = rep.events[rep.nextCursor]
      gap = next.time - prev.time
    if gap in 1'i64 .. 100_000'i64:
      let t = clamp(float64(timeUs - prev.time) / float64(gap), 0.0, 1.0)
      x = prev.x.float64 + (next.x.float64 - prev.x.float64) * t
      y = prev.y.float64 + (next.y.float64 - prev.y.float64) * t

proc put(data: var string, value: SomeInteger, width: int) =
  for i in 0 ..< width:
    data.add char((value.uint64 shr (8*i)) and 255)

proc putFloat(data: var string, value: float32) =
  require(abs(value) < Inf, "non-finite sample")
  data.put(cast[uint32](value), 4)

proc putText(data: var string, value: string) =
  require(value.len in 1 .. MaxIdentity and value.validateUtf8 == -1 and
          '\0' notin value, "invalid header string")
  data.put(value.len, 2)
  data.add(value)

proc putEvent(data: var string, e: Event, seqNo: int) =
  data.put(ord(e.kind), 1)
  data.put(e.time, 8)
  data.put(seqNo, 4)
  case e.kind
  of cursor:
    data.putFloat(e.x)
    data.putFloat(e.y)
  of hit, miss: data.put(e.note, 4)
  else: discard

proc encodeReplay*(rep: Replay, s: Session): string =
  require(rep.version == 5 and s.rules == rep.rules and rep.rules.valid,
          "rules or version mismatch")
  require(not rep.overflow and rep.events.len < MaxEvents, "recording capacity exceeded")
  require(rep.outcomes == s.hits + s.misses and rep.pauses == s.pauses,
          "recording is missing judgments or pauses")
  result = newStringOfCap(512 + rep.events.len * 21)
  result.add("Ss*R")
  result.put(5, 2)
  result.put(0, 2)
  result.put(0, 4) # fill payload size after the end event
  # Store the presentation-only flag in the opaque ID so v5 readers still work.
  result.putText((if rep.noPause: "sylphia-np-" else: "sylphia-") & sha256Hex(rep.chartId & rep.fingerprint & $rep.endUs &
    s.rules.rulesKey & $s.score)[0 ..< 24])
  result.putText(rep.chartId)
  result.putText(rep.fingerprint)
  result.putText(rep.rules.rulesKey)
  result.put(rep.endUs, 8)
  # Retain v5 presentation defaults for readers that consume the camera fields.
  for value in [40'f32, 40, 0.5, 6.5, 1.63, 0, 70]: result.putFloat(value)
  result.put(0, 1)
  result.putFloat(0)
  result.put(1, 1)
  result.put((if s.failed: 1 elif s.done: 0 else: 2), 1)
  result.put(s.score, 8)
  for n in [s.hits, s.misses, s.hits + s.misses, s.maxCombo, s.pauses]:
    result.put(n, 4)
  result.put(rep.endUs, 8)
  result.put(rep.events.len + 1, 4)
  for i, ev in rep.events: result.putEvent(ev, i)
  result.putEvent(Event(kind: ending, time: rep.endUs), rep.events.len)
  for i in 0 ..< 4: result[8 + i] = char(((result.len - 12) shr (i*8)) and 255)
  let checksum = sha256(result)
  result.add(checksum)

proc saveReplay*(path: string, rep: Replay, s: Session) =
  let data = encodeReplay(rep, s)
  let parent = path.parentDir
  if parent.len > 0: createDir(parent)
  let tmp = path & "." & $getCurrentProcessId() & ".part"
  try:
    writeFile(tmp, data)
    moveFile(tmp, path)
  finally:
    if fileExists(tmp): removeFile(tmp)

proc readRules(key: string): Rules =
  result = defaultRules()
  # Pre-Sylphia Ss*R and early Sylphia files have no scoring tag.
  result.legacyScoring = true
  for field in key.split(';'):
    let fields = field.split(':', 1)
    let name = fields[0]
    let value = if fields.len == 2: fields[1] else: ""
    case name
    of "scoring":
      require(result.legacyScoring, "duplicate scoring version")
      require(value in ["2", "3"], "unsupported scoring version")
      result.legacyScoring = false
      result.fourXScoring = value == "2"
    of "s":
      let index = speedCodes.find(value)
      if index >= 0: result.speed = speedPresets[index]
      elif value.startsWith('c'): result.speed = parseFloat(value[1 .. ^1])
    of "speed": result.speed = parseFloat(value)
    of "hitw_us": result.windowUs = parseBiggestInt(value)
    of "hitw":
      let ms = parseFloat(value)
      require(ms in 0.0 .. 250.0, "invalid hit window")
      result.windowUs = round(ms * 1_000.0).int64
    of "hbox": result.hitbox = parseFloat(value)
    of "speedwin": result.scaleWindow = parseBool(value)
    of "hr", "m_hardrock": result.hardRock = value.len == 0 or parseBool(value)
    of "energy", "m_morehp": result.extraEnergy = value.len == 0 or parseBool(value)
    of "noregen", "m_noregen": result.noRegen = value.len == 0 or parseBool(value)
    of "nofail", "m_nofail": result.noFail = value.len == 0 or parseBool(value)
    of "sd", "m_sd": result.suddenDeath = value.len == 0 or parseBool(value)
    of "legacy", "hp_old": result.legacyHealth = value.len == 0 or parseBool(value)
    of "mx", "m_mirror_x": result.mirrorX = value.len == 0 or parseBool(value)
    of "my", "m_mirror_y": result.mirrorY = value.len == 0 or parseBool(value)
    else: discard
  require(result.valid, "invalid gameplay settings")

proc duelRules*(key:string): Rules =
  result = readRules(key)
  require(not result.legacyScoring and not result.fourXScoring and
    result.rulesKey == key, "Incompatible duel rules")

proc decodeReplay*(data: string): Replay =
  var p = 0
  var limit = data.len
  proc read(width: int): int64 =
    require(width <= limit - p, "truncated record")
    for i in 0 ..< width:
      result = result or (int64(ord(data[p])) shl (8*i))
      inc p
    require(result >= 0, "number exceeds supported range")
  proc sample(): float32 =
    result = cast[float32](read(4).uint32)
    require(abs(result) < Inf, "non-finite floating point value")
  proc text(maximum: int, line = false): string =
    if line:
      let start = p
      while p < limit and data[p] != '\n':
        require(p - start < maximum, "legacy field too long")
        inc p
      require(p < limit, "unterminated legacy field")
      result = data[start ..< p]
      if result.endsWith('\r'): result.setLen(result.len - 1)
      inc p
    else:
      let count = read(2).int
      require(count <= maximum and count <= limit - p, "invalid field length")
      result = data[p ..< p+count]
      p += count
    require(validateUtf8(result) == -1 and '\0' notin result, "invalid UTF-8 field")

  require(limit <= MaxFileBytes and data.startsWith("Ss*R"), "invalid size or signature")
  p = 4
  result.version = read(2).int
  result.maxIndex = -1
  require(result.version in 1 .. 5, "unsupported format")
  let v5 = result.version == 5
  if v5:
    require(read(2) == 0, "unsupported flags")
    require(read(4) + 44 == data.len, "size mismatch")
    limit -= 32
    require(sha256(data.toOpenArray(0, limit-1)) == data[limit .. ^1], "checksum mismatch")
    let recordingId = text(MaxIdentity)
    require(recordingId.len > 0, "empty recording ID")
    result.noPause = recordingId.startsWith("sylphia-np-")
    result.chartId = text(MaxIdentity)
    result.fingerprint = text(MaxIdentity)
    require(result.fingerprint.len > 0, "missing chart revision")
    result.rules = readRules(text(65_535))
    result.endUs = read(8)
  else:
    discard read(4)
    discard read(4)
    if result.version == 4: discard text(MaxIdentity, true) # Never keep a device ID
    let replayId = text(MaxIdentity, true)
    let dot = replayId.rfind('.')
    result.chartId = if dot > 0: replayId[0 ..< dot] else: replayId
    result.rules = readRules(text(65_535, true))
  require(result.chartId.len > 0, "empty chart ID")
  if result.version >= 3:
    for i in 0 ..< 7: discard sample()
    require(read(1) <= 1, "invalid camera flag")
    discard sample()

  var reportedHits, reportedMisses, reportedPauses: int
  var hasResult = false
  if v5:
    let present = read(1)
    require(present <= 1, "invalid results flag")
    hasResult = present == 1
    if hasResult:
      require(read(1) <= 3, "invalid end reason")
      discard read(8) # scores are always recomputed at playback
      reportedHits = read(4).int
      reportedMisses = read(4).int
      require(read(4) == reportedHits + reportedMisses, "inconsistent note count")
      require(read(4) <= reportedHits, "invalid max combo")
      reportedPauses = read(4).int
      discard read(8)
  else:
    discard read(1)
    result.endUs = read(4) * 1_000
  let count = read(4).int
  require(count in 1 .. MaxEvents and count * (if v5: 13 else: 1) <= limit - p,
          "invalid event count")
  var
    sequences, resolved: HashSet[int]
    lastTime = 0'i64
    hits, misses = 0
    ordered = true
  result.events = newSeqOfCap[Event](count)
  for i in 0 ..< count:
    let kind = read(1).int
    require(kind <= ord(high(EventKind)), "unknown event kind")
    var e = Event(kind: EventKind(kind), sequence: i.uint32)
    require((e.kind == ending) == (i == count-1), "missing or early end event")
    if v5:
      e.time = read(8)
      e.sequence = read(4).uint32
      require(not sequences.containsOrIncl(e.sequence.int), "duplicate event sequence")
      if i > 0 and (e.time, e.sequence) < (lastTime, result.events[^1].sequence):
        ordered = false
    else:
      require(result.version != 1 or e.kind in {cursor, ending}, "invalid v1 action")
      case e.kind
      of hit, miss: e.time = lastTime
      of ending: e.time = max(lastTime, result.endUs)
      else:
        e.time = read(4) * 1_000
        require(e.time >= lastTime, "legacy events out of order")
    case e.kind
    of cursor:
      e.x = sample()
      e.y = sample()
      require(abs(e.x) <= 10_000 and abs(e.y) <= 10_000, "cursor out of range")
    of hit, miss:
      e.note = read(4).int
      require(not resolved.containsOrIncl(e.note), "duplicate note outcome")
      result.maxIndex = max(result.maxIndex, e.note)
      if e.kind == hit: inc hits
      else: inc misses
    of pause: inc result.pauses
    else: discard
    result.events.add(e)
    lastTime = e.time
  require(p == limit, "unexpected trailing data")
  if not ordered:
    result.events.sort(proc(a, b: Event): int = cmp((a.time, a.sequence), (b.time, b.sequence)))
  require(result.events[^1].kind == ending, "events occur after end")
  result.endUs = max(result.endUs, lastTime)
  result.outcomes = hits + misses
  if result.version in 2 .. 4:
    require(result.outcomes > 0, "missing legacy outcomes")
  if hasResult:
    require(hits == reportedHits and misses == reportedMisses and
            result.pauses == reportedPauses, "results disagree with event stream")

proc loadReplay*(path: string): Replay =
  let file = open(path, fmRead)
  defer: file.close()
  let length = file.getFileSize()
  require(length in 6'i64 .. MaxFileBytes.int64, "invalid file length")
  var data = newString(length.int)
  require(file.readBuffer(addr data[0], data.len) == data.len, "short read")
  result = decodeReplay(data)
