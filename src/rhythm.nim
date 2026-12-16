## Deterministic playfield simulation. All timestamps are in song microseconds.
## No renderer, audio, disk, wall clock or network dependency.
import std/[algorithm, math]
import ./charts

const
  speedCodes* = ["---", "--", "-", "=", "+", "++", "+++", "++++"]
  speedPresets* = [1.0/1.35, 1.0/1.25, 1.0/1.15, 1.0, 1.15, 1.25, 1.35, 1.45]
  DefaultWindowUs* = 55_000'i64
  DefaultHitbox* = 1.14
  ResumeDurationUs* = 750_000'i64
  MaxLevel* = 16
  PreviousMaxLevel = 4
  LegacyMaxLevel = 8
  HitPoints* = 50
  LevelLength* = 10

type
  Rules* = object
    speed*, hitbox*: float64
    windowUs*: int64
    scaleWindow*, hardRock*, mirrorX*, mirrorY*: bool
    noFail*, extraEnergy*, noRegen*, suddenDeath*, legacyHealth*: bool
    legacyScoring*: bool          ## Only untagged historical replays use this.
    fourXScoring*: bool           ## Replay-only scoring:2, before the 16× cap.

  Judgment* = object
    index*: int
    hit*: bool
    timeUs*, offsetUs*: int64

  Session* = object
    ## Treat fields as read-only. A new play always gets its own Session.
    rules*: Rules
    notes*: seq[Note]
    timeUs*: int64
    first*: int                   ## Earliest pending note, possibly past its time
    events*: seq[Judgment]         ## Applies only to the most recent step
    score*, hits*, misses*, combo*, maxCombo*, level*, levelProgress*, pauses*: int
    energy*, maxEnergy*: float64
    done*, failed*, depleted*: bool
    resolved: seq[bool]
    started: bool
    lateUs: int64
    radius: float64
    baseAward: int

func defaultRules*(): Rules =
  Rules(speed: 1.0, hitbox: DefaultHitbox, windowUs: DefaultWindowUs,
        scaleWindow: true)

func valid*(r: Rules): bool =
  r.speed in 0.25 .. 4.0 and r.hitbox in 0.0 .. 5.0 and
  r.windowUs in 0'i64 .. 250_000'i64 and
  not (r.legacyScoring and r.fourXScoring) and
  not (r.suddenDeath and (r.extraEnergy or r.noRegen or r.noFail)) and
  not (r.noFail and (r.extraEnergy or r.noRegen))

func scoringVersion*(r: Rules): int =
  if r.legacyScoring: 1
  elif r.fourXScoring: 2
  else: 3

func multiplierCap*(r: Rules): int =
  if r.legacyScoring: LegacyMaxLevel
  elif r.fourXScoring: PreviousMaxLevel
  else: MaxLevel

func rulesKey*(r: Rules): string =
  ## Preserve field names for Ss*R v5 readers. Include all score modifiers.
  "hitw_us:" & $r.windowUs & ";hbox:" & $r.hitbox & ";speed:" & $r.speed &
    ";speedwin:" & $ord(r.scaleWindow) & ";hr:" & $ord(r.hardRock) &
    ";energy:" & $ord(r.extraEnergy) & ";noregen:" & $ord(r.noRegen) &
    ";nofail:" & $ord(r.noFail) & ";sd:" & $ord(r.suddenDeath) &
    ";legacy:" & $ord(r.legacyHealth) & ";mx:" & $ord(r.mirrorX) &
    ";my:" & $ord(r.mirrorY) & (if r.legacyScoring: "" else: ";scoring:" & $r.scoringVersion)

func effectiveWindowUs*(r: Rules): int64 =
  var scale = if r.scaleWindow: r.speed else: 1.0
  if r.hardRock: scale *= 0.8
  int64(round(float64(r.windowUs) * scale))

func halfHitbox*(r: Rules): float64 =
  # Sound Space's default '1.14' historically meant 1.1375.
  if abs(r.hitbox - DefaultHitbox) < 0.0000114: 0.56875
  else: r.hitbox * 0.5

func pointsPerHit*(r: Rules, level = 1): int =
  if not r.legacyScoring: return HitPoints * clamp(level, 1, r.multiplierCap)
  # Older replays use speed/difficulty-dependent base points and an 8x cap.
  let
    speedFactor = clamp((r.speed - 1.0) * 1.5 + 1.0, 0.0, 1.9)
    boxFactor = 1.0 - max(0.0, r.hitbox - DefaultHitbox) / DefaultHitbox
    windowFactor = 1.0 - max(0.0, float64(r.windowUs - DefaultWindowUs)) /
                           float64(DefaultWindowUs)
    ease = clamp(min(boxFactor, windowFactor), 0.0, 1.0)
  int(floor(50.0 * speedFactor * ease + 0.5)) * clamp(level, 1, LegacyMaxLevel)

func accuracy*(s: Session): float64 =
  s.hits / max(1, s.hits + s.misses)

func gradeForAccuracy*(accuracy: float64): string =
  if accuracy >= 1.0: "SS"
  elif accuracy >= 0.98: "S"
  elif accuracy >= 0.95: "A"
  elif accuracy >= 0.90: "B"
  elif accuracy >= 0.85: "C"
  elif accuracy >= 0.80: "D"
  else: "F"

func grade*(s: Session): string = s.accuracy.gradeForAccuracy

func fullCombo*(s: Session): bool =
  s.done and not s.failed and s.hits > 0 and s.hits == s.notes.len and s.misses == 0

func perfectScore*(s: Session): int =
  ## Add the number of notes eligible for each extra multiplier unit.
  ## New runs gain their second unit on hit 10, historical ones on hit 11.
  let legacy = s.rules.legacyScoring
  let limit = s.rules.multiplierCap
  var units = s.notes.len
  for i in 1 ..< limit:
    units += max(0, s.notes.len - i * LevelLength + ord(not legacy))
  units * s.baseAward

func stars*(s: Session): int =
  ## Integer comparisons keep exact percentage cutoffs stable.
  if s.notes.len == 0: return 0
  if s.fullCombo and s.score == s.perfectScore: return 7
  min(6, (s.hits * 100) div (s.notes.len * 15))

func starProgress*(s: Session): float64 =
  ## Fraction of the current band. The last band spans 90% to perfect.
  if s.notes.len == 0: return 0.0
  let earned = s.stars
  if earned == 7: return 1.0
  if s.hits == s.notes.len: return 0.0 # e.g. a legacy multiplier reset
  let width = if earned == 6: 10 else: 15
  clamp((s.hits * 100 - s.notes.len * earned * 15) / (s.notes.len * width), 0.0, 1.0)

func correctedTimeUs*(playbackUs, sinceMixUs, latencyUs, offsetUs: int64,
                      speed: float64): int64 =
  ## Convert wall-clock mixer/latency measurements to stream time.
  let correction = float64(max(0'i64, sinceMixUs) - max(0'i64, latencyUs))
  playbackUs + int64(round(correction * speed)) - offsetUs

func newSession*(notes: seq[Note], rules = defaultRules()): Session =
  if not rules.valid:
    raise newException(ValueError, "Invalid song settings or incompatible health modifiers")
  result.rules = rules
  result.level = 1
  result.lateUs = rules.effectiveWindowUs
  result.radius = rules.halfHitbox
  result.baseAward = rules.pointsPerHit
  result.maxEnergy =
    if rules.suddenDeath: 1.0
    elif rules.legacyHealth: (if rules.extraEnergy: 10.0 else: 6.0)
    elif rules.extraEnergy: 8.0
    else: 5.0
  result.energy = result.maxEnergy
  result.resolved = newSeq[bool](notes.len)
  result.done = notes.len == 0
  result.notes = newSeq[Note](notes.len)
  var sorted = true
  for i, original in notes:
    var n = original
    if n.timeUs < 0 or not (abs(n.x) < Inf and abs(n.y) < Inf):
      raise newException(ValueError, "Invalid note " & $i)
    if i > 0 and notes[i - 1].timeUs > n.timeUs: sorted = false
    if rules.mirrorX: n.x = 2.0 - n.x
    if rules.mirrorY: n.y = 2.0 - n.y
    if rules.hardRock:
      n.x = (n.x - 1.0) * 1.35 + 1.0
      n.y = (n.y - 1.0) * 1.35 + 1.0
    result.notes[i] = n
  if not sorted:
    result.notes.sort(proc(a, b: Note): int = cmp(a.timeUs, b.timeUs))

func pending*(s: Session, index: int): bool {.inline.} =
  index >= s.first and index < s.notes.len and not s.resolved[index]

iterator visible*(s: Session, lookAheadUs: int64): tuple[index: int, note: Note] =
  ## Pending only, including late-window notes. Cost scales with visible notes.
  var i = s.first
  while i < s.notes.len and s.notes[i].timeUs - s.timeUs <= lookAheadUs:
    if not s.resolved[i]: yield (i, s.notes[i])
    inc i

func skipTargetUs*(s: Session, leadUs = 1_500_000'i64): int64 =
  ## A skip never crosses a pending note or lands inside its approach.
  if not s.done and s.first < s.notes.len:
    let next = s.notes[s.first].timeUs
    if next - s.timeUs > max(5_000_000'i64, leadUs):
      return next - max(leadUs, 1'i64)
  s.timeUs

proc recordPause*(s: var Session) =
  if s.done: return
  inc s.pauses
  if s.rules.legacyScoring:
    s.level = 1
    s.levelProgress = 0

proc applyOutcome*(s: var Session, index: int, hit: bool, timeUs: int64) =
  ## Shared transition for live judgment and recorded replay outcomes.
  if s.done or not s.pending(index): return
  s.resolved[index] = true
  s.events.add Judgment(index: index, hit: hit, timeUs: timeUs,
                        offsetUs: timeUs - s.notes[index].timeUs)
  if hit:
    inc s.hits
    inc s.combo
    s.maxCombo = max(s.combo, s.maxCombo)
    if not s.rules.noRegen:
      s.energy = min(s.maxEnergy, s.energy + (if s.rules.legacyHealth: 1.0 else: 0.5))
    if s.rules.legacyScoring:
      s.score += s.baseAward * s.level
      if s.level < LegacyMaxLevel:
        inc s.levelProgress
        if s.levelProgress >= LevelLength:
          inc s.level
          if s.level < LegacyMaxLevel: s.levelProgress = 0
    else:
      let cap = s.rules.multiplierCap
      s.level = min(cap, 1 + s.combo div LevelLength)
      s.levelProgress = if s.level == cap: LevelLength else: s.combo mod LevelLength
      s.score += s.baseAward * s.level
  else:
    inc s.misses
    s.combo = 0
    s.levelProgress = 0
    s.level = if s.rules.legacyScoring: max(1, s.level - 1) else: 1
    s.energy = max(0.0, s.energy - 1.0)
    if s.energy <= 0.0:
      s.depleted = true
      s.failed = not s.rules.noFail
  while s.first < s.notes.len and s.resolved[s.first]:
    inc s.first
  s.done = s.failed or s.first == s.notes.len

func withinAxis(value, center, half: float64): bool {.inline.} =
  # Match the inclusive Redot is_equal_approx boundary for float cursor data.
  abs(value) < Inf and abs(value - center) <= half + max(1.0, abs(value)) * 0.00001

proc step*(s: var Session, timeUs: int64, x, y: float64) =
  ## An absolute timestamp permits audio-authoritative play and negative preroll.
  ## Leave non-colliding due notes open until strictly past their deadline.
  s.events.setLen(0)
  if s.done or (s.started and timeUs < s.timeUs): return
  s.started = true
  s.timeUs = timeUs
  var i = s.first
  while i < s.notes.len and not s.done:
    let note = s.notes[i]
    if note.timeUs > timeUs: break
    if not s.resolved[i]:
      if timeUs - note.timeUs > s.lateUs:
        s.applyOutcome(i, false, timeUs)
      elif withinAxis(x, note.x, s.radius) and withinAxis(y, note.y, s.radius):
        s.applyOutcome(i, true, timeUs)
    inc i
