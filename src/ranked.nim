## Replay only cursor positions against a server-owned, approved chart.
## This module has no socket, disk, wall-clock or client score dependencies.
import std/math
import ./[charts, rhythm]

type RankSample* = object
  t*: int64
  x*, y*: float

const
  MaxRankSamples* = 500_000
  MaxRankGapUs* = 100_000'i64
  MaxRankNotes = 100_000
  FirstUs = -5_000_000'i64
  LatestStartUs = 50_000'i64
  CursorRange = 1.36875 + 0.00001
  MaxJudgmentChecks = 8_000_000

template checkRank(condition: bool, message: string) =
  if not (condition): raise newException(ValueError, message)

func rankedRules*(r:Rules):bool =
  r.valid and r.scoringVersion == 3 and not r.legacyHealth and
    r.scaleWindow and r.windowUs == DefaultWindowUs and r.hitbox == DefaultHitbox

proc verifyRun*(chart: Chart, samples: seq[RankSample], rules = defaultRules()): Session =
  ## Timing is chart-relative. The caller separately verifies wall time,
  ## authenticated player, one-use run ticket, approved revision and rules.
  checkRank chart.notes.len in 1..MaxRankNotes, "Invalid ranked chart size"
  checkRank chart.song.noteCount == 0 or chart.song.noteCount == chart.notes.len,
    "Ranked chart note count mismatch"
  checkRank samples.len in 1..MaxRankSamples, "Invalid ranked sample count"
  checkRank samples[0].t in FirstUs..LatestStartUs, "Ranked run started outside the allowed lead-in"
  for note in chart.notes:
    checkRank note.timeUs in 0'i64..MaxRankGapUs*MaxRankSamples.int64 and
      abs(note.x) <= 1_000_000 and abs(note.y) <= 1_000_000, "Invalid ranked chart note"
  checkRank rules.rankedRules, "Unsupported ranked rules"
  result = newSession(chart.notes, rules)
  # Samples are chart-relative. The real-time sampling limits stay fixed.
  let gap = int64(round(MaxRankGapUs.float*rules.speed))
  let deadline = result.notes[^1].timeUs + rules.effectiveWindowUs + gap
  let reach = CursorRange + (if rules.hardRock: 0.6 else: 0.0)
  let edge = 1.0 - reach
  var due, checks: int
  for i, sample in samples:
    checkRank not result.done, "Extra ranked input after completion"
    checkRank sample.t in FirstUs..deadline, "Ranked timestamp out of range"
    if i > 0:
      checkRank sample.t - samples[i-1].t in 1'i64..gap, "Ranked clock discontinuity"
    if i >= 1016:
      checkRank sample.t - samples[i-1016].t >= gap*10, "Ranked sampling rate too high"
    checkRank sample.x >= edge and sample.x <= 1.0 + reach and
              sample.y >= edge and sample.y <= 1.0 + reach, "Ranked cursor out of bounds"
    # Bound total work even when many overlapping notes are pending.
    while due < result.notes.len and result.notes[due].timeUs <= sample.t: inc due
    checks += due - result.first
    checkRank checks <= MaxJudgmentChecks, "Ranked judgment budget exceeded"
    result.step(sample.t, sample.x, sample.y)
    checkRank not result.failed, "Ranked run failed"
  checkRank result.done and result.hits + result.misses == result.notes.len,
    "Incomplete ranked run"

type Reach = object
  lo, hi: float

func travel(reach: var Reach, center, radius: float): float {.inline.} =
  ## Intersect successive hitboxes until movement on this axis is mandatory.
  let lo = center - radius
  let hi = center + radius
  if lo > reach.hi:
    result = lo - reach.hi
    reach = Reach(lo: lo, hi: lo)
  elif hi < reach.lo:
    result = hi - reach.lo
    reach = Reach(lo: hi, hi: hi)
  else:
    reach.lo = max(reach.lo, lo)
    reach.hi = min(reach.hi, hi)

func basePerformance*(game: Session): float =
  ## PP v2. Rate the server-owned notes after newSession applies the mods.
  ## Estimate sustained cursor work instead of paying per note. The same
  ## calculation is used for the map browser, new plays and legacy bests.
  let rules = game.rules
  if game.notes.len notin 1..MaxRankNotes or not rankedRules(rules): return
  let radius = rules.halfHitbox
  # Undo HR's coordinate expansion, then award its difficulty once below.
  let scale = if rules.hardRock: 1.0 / 1.35 else: 1.0
  var x = Reach(lo: -Inf, hi: Inf)
  var y = x
  var previous = -1'i64
  var lastMove = 0'i64
  var lastDx, lastDy, load, effort, strain: float
  for note in game.notes:
    if note.timeUs < 0 or note.timeUs < previous or
        not (abs(note.x) <= 2_000_000 and abs(note.y) <= 2_000_000): return 0
    if note.timeUs == previous: continue
    previous = note.timeUs
    let dx = x.travel(note.x * scale, radius)
    let dy = y.travel(note.y * scale, radius)
    let distance = sqrt(dx*dx + dy*dy)
    if distance < 0.00001: continue
    let dt = max(0.035, (note.timeUs - lastMove).float / (rules.speed * 1e6))
    # A predictable back-and-forth is easier than new directions at this rate.
    let reversal = abs(lastDx + dx) + abs(lastDy + dy) < 0.02
    let amount = min(distance, 1.5) * (if reversal: 0.72 else: 1.0)
    # One-second exponential memory. Mid-step sampling avoids letting a
    # single isolated jump count as a sustained stream.
    load *= exp(-dt)
    let rate = load + 0.5 * amount
    strain += rate * rate * amount
    effort += amount
    load += amount
    lastMove = note.timeUs
    lastDx = dx
    lastDy = dy
  # Saturating length credit and diminishing returns for extreme rates.
  let raw = 10.0 * strain / (effort + 145.0)
  result = 720.0 * raw / (720.0 + raw)
  if rules.hardRock: result *= 1.12
  if rules.extraEnergy: result *= 0.94
  if rules.noFail: result *= 0.88
  result = max(1.0, result)

func earnedPerformance*(base: float, hits, misses: int): int =
  ## Re-rate a stored best from the same authoritative counters as live PP.
  if not (base > 0 and base <= 1000) or hits notin 1..MaxRankNotes or
     misses notin 0..(MaxRankNotes-hits): return 0
  let accuracy = hits / (hits + misses)
  let squared = accuracy * accuracy
  let consistency = 1.0 / (1.0 + 0.025 * min(misses, 12).float)
  int(round(base * squared * squared * accuracy * consistency))

func performancePoints*(game: Session): int =
  if not game.done or game.failed or game.pauses != 0 or
     game.hits notin 1..game.notes.len or game.misses != game.notes.len-game.hits:
    return 0
  earnedPerformance(basePerformance(game), game.hits, game.misses)
