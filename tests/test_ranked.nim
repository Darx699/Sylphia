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
  test "modded verification uses the room's mirrored notes and wall time":
    let chart = sequence(12, 125_000, true)
    var mods = defaultRules()
    mods.speed = 1.25
    mods.mirrorX = true
    mods.hardRock = true
    var trace:seq[RankSample]
    for n in newSession(chart.notes,mods).notes: trace.add sample(n.timeUs,n.x,n.y)
    check verifyRun(chart,trace,mods).fullCombo
    expect ValueError: discard verifyRun(chart,trace)
    mods.speed = 0.75
    expect ValueError: discard verifyRun(chart,trace,mods)
    mods.hitbox = 2.0
    expect ValueError: discard verifyRun(chart,trace,mods)

  test "recompute multiplier thresholds, stars and grade without client outcomes":
    let chart = sequence(160)
    let input = @[sample(-150_000), sample(-50_000)] & chart.follow()
    let result = verifyRun(chart, input)
    check result.rules == defaultRules() and not result.rules.legacyScoring
    check result.fullCombo and result.maxCombo == 160 and result.level == 16
    check result.stars == 7 and result.grade == "SS" and result.pauses == 0
    check result.score == 68_750 and result.score == result.perfectScore
    check result.performancePoints == 1 # Holding still never farms movement PP.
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
    var slow = sequence(80, 100_000, true)
    var quick = sequence(80, 50_000, true)
    for n in slow.notes.mitems: n.x *= 0.88
    for n in quick.notes.mitems: n.x *= 0.88
    var jumps = sequence(80, 50_000, true)
    let a = verifyRun(slow, slow.follow())
    let b = verifyRun(quick, quick.follow())
    let c = verifyRun(jumps, jumps.follow())
    check b.performancePoints > a.performancePoints
    check c.performancePoints > b.performancePoints
    jumps.song.difficulty = 255
    check verifyRun(jumps, jumps.follow()).performancePoints == c.performancePoints
    var missed = slow.follow()
    missed[20].x = 1
    let d = verifyRun(slow, missed)
    check d.misses == 1 and d.performancePoints < a.performancePoints
    check newSession(slow.notes).performancePoints == 0
    var invalid = a
    invalid.pauses = 1
    check invalid.performancePoints == 0
    invalid.pauses = 0
    invalid.rules.legacyScoring = true
    check invalid.performancePoints == 0

  test "stacks, overlapping hitboxes and repeated holds add no movement strain":
    let still = sequence(1400, 5_000)
    var overlap = still.notes
    for i, n in overlap.mpairs: n.x = (i mod 2).float
    check newSession(overlap).basePerformance == 1.0
    let chart = sequence(500, 140_000, true)
    var padded: seq[Note]
    for note in chart.notes:
      padded.add note
      padded.add note
      padded.add Note(timeUs: note.timeUs + 5_000, x: note.x, y: note.y)
    check newSession(padded).basePerformance == newSession(chart.notes).basePerformance

  test "speed, hard rock and assists use server rules, mirrors remain neutral":
    let chart = sequence(400, 100_000, true)
    let standard = newSession(chart.notes).basePerformance
    var rules = defaultRules()
    rules.mirrorX = true
    rules.mirrorY = true
    rules.noRegen = true
    check newSession(chart.notes, rules).basePerformance == standard
    rules.noRegen = false
    rules.suddenDeath = true
    check newSession(chart.notes, rules).basePerformance == standard
    rules.suddenDeath = false
    rules.speed = 0.8
    check newSession(chart.notes, rules).basePerformance < standard
    rules.speed = 1.25
    check newSession(chart.notes, rules).basePerformance > standard
    rules.speed = 1
    rules.hardRock = true
    let hr = newSession(chart.notes, rules).basePerformance
    check hr > standard and hr < standard * 1.13
    rules.hardRock = false
    rules.extraEnergy = true
    check newSession(chart.notes, rules).basePerformance < standard
    rules.extraEnergy = false
    rules.noFail = true
    check newSession(chart.notes, rules).basePerformance < standard
    rules.windowUs = 99_000
    check newSession(chart.notes, rules).basePerformance == 0

  test "longer streams, varied directions and accurate runs earn more":
    let short = sequence(20, 100_000, true)
    let repeat = sequence(400, 100_000, true)
    var varied = repeat.notes
    for i, note in varied.mpairs:
      note.x = (if i mod 4 in [1,2]: 2.0 else: 0.0)
      note.y = (if i mod 4 in [2,3]: 2.0 else: 0.0)
    let simple = newSession(repeat.notes).basePerformance
    check newSession(short.notes).basePerformance < simple
    check newSession(varied).basePerformance > simple
    let game = verifyRun(repeat, repeat.follow())
    check game.performancePoints == earnedPerformance(simple, 400, 0)
    check game.performancePoints > earnedPerformance(simple, 399, 1)
    check earnedPerformance(simple, 399, 1) > earnedPerformance(simple, 380, 20)
    check earnedPerformance(simple, -1, 0) == 0
    check earnedPerformance(NaN, 400, 0) == 0

  test "calibration keeps beginner streams below the expert range":
    let beginner = newSession(sequence(240, 475_000, true).notes)
    check beginner.basePerformance in 1.0..30.0
    let expert = newSession(sequence(1200, 60_000, true).notes)
    check expert.basePerformance in 200.0..500.0
