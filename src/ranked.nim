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

proc verifyRun*(chart: Chart, samples: seq[RankSample]): Session =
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
  let rules = defaultRules()
  result = newSession(chart.notes, rules)
  let deadline = result.notes[^1].timeUs + rules.effectiveWindowUs + MaxRankGapUs
  let edge = 1.0 - CursorRange
  var due, checks: int
  for i, sample in samples:
    checkRank not result.done, "Extra ranked input after completion"
    checkRank sample.t in FirstUs..deadline, "Ranked timestamp out of range"
    if i > 0:
      checkRank sample.t - samples[i-1].t in 1'i64..MaxRankGapUs, "Ranked clock discontinuity"
    if i >= 1016:
      checkRank sample.t - samples[i-1016].t >= 1_000_000, "Ranked sampling rate too high"
    checkRank sample.x >= edge and sample.x <= 1.0 + CursorRange and
              sample.y >= edge and sample.y <= 1.0 + CursorRange, "Ranked cursor out of bounds"
    # Bound total work even when many overlapping notes are pending.
    while due < result.notes.len and result.notes[due].timeUs <= sample.t: inc due
    checks += due - result.first
    checkRank checks <= MaxJudgmentChecks, "Ranked judgment budget exceeded"
    result.step(sample.t, sample.x, sample.y)
    checkRank not result.failed, "Ranked run failed"
  checkRank result.done and result.hits + result.misses == result.notes.len,
    "Incomplete ranked run"

func performancePoints*(game: Session): int =
  ## Provisional PP v1. The source of difficulty is the approved note sequence.
  ## Quantize before applying integer weights and the fourth-power accuracy curve.
  let count = game.notes.len
  if not game.done or game.failed or game.pauses != 0 or game.rules != defaultRules() or
     count notin 1..MaxRankNotes or game.hits notin 1..count or game.misses != count-game.hits:
    return 0
  var strain = 0'i64
  var previous: int64
  var lastX, lastY: int
  for i, note in game.notes:
    if note.timeUs < previous or not (abs(note.x) < Inf and abs(note.y) < Inf): return 0
    let x = int(round(1000.0 * clamp(note.x, -1.0, 3.0)))
    let y = int(round(1000.0 * clamp(note.y, -1.0, 3.0)))
    if i > 0 and note.timeUs != previous:
      let dx = abs(x - lastX)
      let dy = abs(y - lastY)
      let travel = min(3000, max(dx,dy) + 3*min(dx,dy) div 8)
      let weight = 600 + 2*travel div 5
      let ms = clamp((note.timeUs - previous) div 1000, 40'i64, 2000'i64)
      strain += (100'i64 * weight.int64) div ms
    previous = note.timeUs
    lastX = x
    lastY = y
  let base = max(1'i64, (strain + 100) div (count + 100).int64)
  const scale = 1_000_000'i64
  let ratio = game.hits.int64 * scale div count.int64
  let squared = ratio * ratio div scale
  let quality = squared * squared div scale
  int((base * quality + scale div 2) div scale)
