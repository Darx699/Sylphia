import std/[unittest, sequtils]
import ../src/[charts, rhythm, ranked]

func sample(t: int64, x = 1.0, y = 1.0): RankSample = RankSample(t: t, x: x, y: y)

func sequence(count: int, step = 100_000'i64, horizontal = false): Chart =
  for i in 0..<count:
    let x = if horizontal: float((i mod 2)*2) else: 1.0
    result.notes.add Note(x: x, y: 1, timeUs: i.int64*step)
  result.song.noteCount = count
  if count > 0: result.song.durationUs = result.notes[^1].timeUs

func follow(chart: Chart): seq[RankSample] =
  for n in chart.notes:
    result.add sample(n.timeUs, n.x, n.y)

suite "Ranked verification":
  test "recompute multiplier thresholds, stars and grade without client outcomes":
    let chart = sequence(160)
    let input = @[sample(-150_000), sample(-50_000)] & chart.follow()
    let result = verifyRun(chart, input)
    check result.rules == defaultRules() and not result.rules.legacyScoring
    check result.fullCombo and result.maxCombo == 160 and result.level == 16
    check result.stars == 7 and result.grade == "SS" and result.pauses == 0
    check result.score == 68_750 and result.score == result.perfectScore
    check result.performancePoints == 367
    check verifyRun(chart, input).performancePoints == result.performancePoints

  test "first sample may follow zero and inclusive cursor and time edges agree with gameplay":
    check verifyRun(sequence(1), @[sample(50_000)]).fullCombo
    let edge = sequence(2)
    let good = verifyRun(edge, @[sample(0, -0.36875, 2.36875),
                                  sample(55_000, 1.56875), sample(102_000)])
    check good.hits == 2
    let late = verifyRun(edge, @[sample(0, 0), sample(55_001), sample(102_000)])
    check late.hits == 1 and late.misses == 1 and late.score == 50
    check late.performancePoints < good.performancePoints

  test "reject missing samples, backward timestamps, gaps, extreme times and trailing input":
    let chart = sequence(3)
    for bad in [newSeq[RankSample](), @[sample(0)], @[sample(50_001),sample(100_000),sample(200_000)],
                @[sample(-5_000_001)], @[sample(0),sample(100_001),sample(200_000)],
                @[sample(0),sample(1),sample(0)], @[sample(0),sample(0),sample(100_000),sample(200_000)],
                @[sample(low(int64))], @[sample(0),sample(high(int64))],
                chart.follow() & @[sample(201_000)]]:
      expect ValueError: discard verifyRun(chart, bad)

  test "reject nonfinite cursor data and positions beyond the ranked boundary":
    for invalid in [NaN, Inf, NegInf, -0.369, 2.369]:
      expect ValueError: discard verifyRun(sequence(1), @[sample(0, invalid, 1)])
      expect ValueError: discard verifyRun(sequence(1), @[sample(0, 1, invalid)])

  test "reject failed runs, impossible sample density, and invalid charts":
    expect ValueError:
      discard verifyRun(sequence(5), @[sample(0, 0),sample(100_000, 0),sample(200_000, 0),
        sample(300_000, 0),sample(400_000, 0),sample(460_000, 0)])
    let tooFast = (0..1016).toSeq.mapIt(sample(int64(it)-1016))
    expect ValueError: discard verifyRun(sequence(1), tooFast)
    expect ValueError: discard verifyRun(sequence(1), newSeq[RankSample](MaxRankSamples+1))
    expect ValueError: discard verifyRun(Chart(), @[sample(0)])
    var chart = sequence(1)
    chart.song.noteCount = 2
    expect ValueError: discard verifyRun(chart, @[sample(0)])
    chart.song.noteCount = 1
    chart.notes[0].x = NaN
    expect ValueError: discard verifyRun(chart, @[sample(0)])
    chart.notes[0].timeUs = high(int64)
    expect ValueError: discard verifyRun(chart, @[sample(0)])

  test "PP rewards faster and larger jumps, reduces missed runs, ignores metadata":
    let slow = sequence(80, 100_000)
    let quick = sequence(80, 50_000)
    var jumps = sequence(80, 50_000, true)
    let a = verifyRun(slow, slow.follow())
    let b = verifyRun(quick, quick.follow())
    let c = verifyRun(jumps, jumps.follow())
    check b.performancePoints > a.performancePoints
    check c.performancePoints > b.performancePoints
    jumps.song.difficulty = 255
    check verifyRun(jumps, jumps.follow()).performancePoints == c.performancePoints
    var missed = slow.follow()
    missed[20].x = 0
    let d = verifyRun(slow, missed)
    check d.misses == 1 and d.performancePoints < a.performancePoints
    check newSession(slow.notes).performancePoints == 0
    var invalid = a
    invalid.pauses = 1
    check invalid.performancePoints == 0
    invalid.pauses = 0
    invalid.rules.legacyScoring = true
    check invalid.performancePoints == 0
