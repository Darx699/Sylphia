import std/[unittest, sequtils, strutils]
import ../src/[charts, rhythm, digest]

func note(t: int64, x = 1.0, y = 1.0): Note = Note(timeUs: t, x: x, y: y)

suite "Sylphia song simulation":
  test "latency, offset, speed and mixer time share a single unit":
    check correctedTimeUs(1_000_000, 10_000, 40_000, 25_000, 2.0) == 915_000
    check correctedTimeUs(1_000_000, -1, 40_000, -10_000, 0.5) == 990_000

  test "no early hits, default hitbox correction, inclusive deadline":
    var s = newSession(@[note(10_000)])
    s.step(-100_000, 1, 1)
    check s.timeUs == -100_000
    s.step(9_999, 1, 1)
    check s.hits == 0
    s.step(10_000, 1.569, 1)
    check s.hits == 0
    s.step(10_001, Inf, 1)
    check s.hits == 0
    s.step(65_000, 1.56875, 0.43125)
    check s.fullCombo and s.hits == 1 and s.score == 50
    check s.events[0].offsetUs == 55_000
    s.step(65_001, 1, 1)
    check s.events.len == 0 and s.hits == 1

  test "late rendering expires every overdue note before testing collision":
    var s = newSession(@[note(1000), note(2000), note(3000)])
    s.step(58_001, 1, 1)
    check s.misses == 3 and s.events.len == 3 and s.energy == 2

  test "pending holes survive equal-time chords and audio jitter":
    var s = newSession(@[note(400), note(0, 0), note(0, 2), note(0, 2)])
    s.step(0, 2, 1)
    check s.first == 0 and s.hits == 2
    check toSeq(s.visible(300)).mapIt(it.index) == @[0]
    s.step(-1, 0, 1)
    check s.timeUs == 0 and s.events.len == 0
    s.step(0, 0, 1)
    check s.first == 3
    s.step(400, 1, 1)
    check s.done and s.grade == "SS" and s.accuracy == 1

  test "hard rock plus mirrors transforms a copy, speed scales the window":
    var r = defaultRules()
    r.mirrorX = true
    r.mirrorY = true
    r.hardRock = true
    r.speed = 2.0
    let notes = @[note(0, 0, 2)]
    var s = newSession(notes, r)
    check s.rules.effectiveWindowUs == 88_000
    check notes[0].x == 0 and notes[0].y == 2
    check abs(s.notes[0].x - 2.35) < 1e-8 and abs(s.notes[0].y + 0.35) < 1e-8
    s.step(88_000, 2.35, -0.35)
    check s.score == 50 and s.stars == 7
    r.scaleWindow = false
    check r.effectiveWindowUs == 44_000

  test "every tenth hit increases the multiplier through 16x at hit 150":
    let notes = (0 .. 199).toSeq.mapIt(note(int64(it) * 100_000))
    var s = newSession(notes)
    check s.perfectScore == 100_750 and s.rules.rulesKey.endsWith(";scoring:3")
    for i in 1 .. 170:
      let before = s.score
      s.step(notes[i-1].timeUs, 1, 1)
      let level = min(16, 1 + i div 10)
      check s.level == level and s.combo == i
      check s.score == before + 50 * level
      if i mod 10 in [9,0]:
        let progress = s.levelProgress
        s.recordPause()
        check s.level == level and s.levelProgress == progress and s.combo == i
    check s.level == 16 and s.levelProgress == 10 and s.pauses == 34
    let before = s.score
    s.step(17_060_000, 1, 1)
    check s.level == 1 and s.combo == 0 and s.levelProgress == 0
    check s.score == before and s.maxCombo == 170
    s.step(17_100_000, 1, 1)
    check s.score == before + 50 and s.combo == 1
    s = newSession(notes)
    check s.score == 0 and s.pauses == 0 and s.level == 1 and s.energy == 5

  test "stars use total chart coverage and exact thresholds, even with no misses yet":
    let notes = (1 .. 100).toSeq.mapIt(note(int64(it) * 100_000))
    var s = newSession(notes)
    check s.stars == 0 and s.starProgress == 0
    for i in 1 .. 99:
      s.step(notes[i-1].timeUs, 1, 1)
      check s.accuracy == 1.0 and s.stars == i div 15
      check s.starProgress >= 0.0 and s.starProgress < 1.0
      if i mod 15 == 0: check s.starProgress == 0
      if i == 5: check abs(s.starProgress - 1.0/3.0) < 1e-8
      if i == 95: check s.starProgress == 0.5
    check s.stars == 6 and s.starProgress == 0.9 and not s.done
    var near = s
    near.step(notes[^1].timeUs + 60_000, 1, 1)
    check near.done and near.misses == 1 and near.stars == 6
    check near.starProgress == 0.9 and near.score < near.perfectScore
    s.recordPause()
    s.step(notes[^1].timeUs, 1, 1)
    check s.fullCombo and s.score == s.perfectScore
    check s.stars == 7 and s.starProgress == 1.0
    dec s.score
    check s.stars == 6 and s.starProgress < 1.0

  test "zero, single and fractional star boundaries":
    let empty = newSession(@[])
    check empty.stars == 0 and empty.starProgress == 0.0 and empty.perfectScore == 0
    var s = newSession(@[note(0)])
    check s.perfectScore == 50 and s.stars == 0
    s.step(0, 1, 1)
    check s.score == 50 and s.stars == 7 and s.starProgress == 1.0
    s = newSession(@[note(0)])
    s.step(55_001, 1, 1)
    check s.done and s.stars == 0 and s.score == 0
    s = newSession(@[note(0), note(1), note(2)])
    s.step(0, 1, 1)
    check s.stars == 2
    s.step(1, 1, 1)
    check s.stars == 4
    s.step(2, 1, 1)
    check s.stars == 7

  test "perfect score includes every multiplier threshold and no modifiers":
    var r = defaultRules()
    r.speed = 2.0
    r.windowUs = 180_000
    r.hitbox = 2.5
    for (count, score) in [(9, 450), (10, 550), (19, 1450), (20, 1600),
                           (29, 2950), (30, 3150), (31, 3350), (39, 4950), (40, 5200),
                           (100, 28000), (149, 59950), (150, 60750), (151, 61550), (200, 100750)]:
      var s = newSession(newSeqWith(count, note(1)), r)
      check s.perfectScore == score
      s.step(1, 1, 1)
      check s.score == score and s.stars == 7
    check r.pointsPerHit(10) == 500 and r.pointsPerHit() == 50
    check r.pointsPerHit(16) == 800 and r.pointsPerHit(99) == 800

  test "scoring version 2 retains its original 4x ceiling and resets on misses":
    var r = defaultRules()
    r.fourXScoring = true
    check r.rulesKey.endsWith(";scoring:2") and r.pointsPerHit(16) == 200
    var s = newSession(newSeqWith(100, note(1)), r)
    check s.perfectScore == 17_150
    for i in 0..<98: s.applyOutcome(i,true,1)
    s.recordPause()
    check s.level == 4 and s.levelProgress == 10 and s.combo == 98
    s.applyOutcome(98,false,1)
    s.applyOutcome(99,true,1)
    check s.level == 1 and s.score == 16_800 and s.stars == 6
    r.legacyScoring = true
    check not r.valid

  test "legacy replay multiplier boundaries, miss, pause and reset":
    let notes = (0 .. 99).toSeq.mapIt(note(int64(it) * 100_000))
    var r = defaultRules()
    r.legacyScoring = true
    var s = newSession(notes, r)
    for i in 0 .. 9: s.step(notes[i].timeUs, 1, 1)
    check s.score == 500 and s.level == 2
    s.step(1_000_000, 1, 1)
    check s.score == 600
    for i in 11 .. 69: s.step(notes[i].timeUs, 1, 1)
    check s.level == 8 and s.levelProgress == 10
    s.step(7_100_000, 1, 1)
    check s.level == 7 and s.combo == 1 and s.maxCombo == 70
    check s.energy == 4.5
    s.recordPause()
    check s.level == 1 and s.levelProgress == 0 and s.pauses == 1 and s.combo == 1
    s = newSession(notes)
    check s.score == 0 and s.pauses == 0 and s.level == 1 and s.energy == 5

  test "health models and terminal states":
    let notes = newSeqWith(6, note(0)) & @[note(200_000)]
    var r = defaultRules()
    var s = newSession(notes, r)
    s.step(100_000, 1, 1)
    check s.failed and s.done and s.depleted and s.misses == 5
    r.noFail = true
    s = newSession(notes, r)
    s.step(100_000, 1, 1)
    s.step(200_000, 1, 1)
    check s.depleted and s.done and not s.failed and s.energy == 0.5 and s.misses == 6
    r.noFail = false
    r.legacyHealth = true
    r.extraEnergy = true
    s = newSession(notes, r)
    s.step(100_000, 1, 1)
    s.step(200_000, 1, 1)
    check s.maxEnergy == 10 and s.energy == 5
    r.noRegen = true
    s = newSession(notes, r)
    s.step(100_000, 1, 1)
    s.step(200_000, 1, 1)
    check s.energy == 4
    r.suddenDeath = true
    expect ValueError: discard newSession(notes, r)
    r = defaultRules()
    r.suddenDeath = true
    s = newSession(notes, r)
    s.step(100_000, 1, 1)
    check s.failed and s.misses == 1
    check newSession(@[]).done

  test "legacy difficulty penalty, rounding before scaling and rank cutoffs":
    var r = defaultRules()
    r.legacyScoring = true
    r.windowUs = 82_500
    check r.pointsPerHit(3) == 75
    r.windowUs = 250_000
    check r.pointsPerHit == 0
    r.windowUs = 55_000
    r.hitbox = 1.5
    check r.pointsPerHit(3) == 102
    r.speed = NaN
    check not r.valid
    check @[1.0, 0.98, 0.95, 0.90, 0.85, 0.80, 0.799].mapIt(it.gradeForAccuracy) ==
      @["SS", "S", "A", "B", "C", "D", "F"]

  test "skip targets leave a playable approach and respect pending notes":
    var s = newSession(@[note(6_000_000), note(12_000_000)])
    check s.skipTargetUs == 4_500_000
    s.step(s.skipTargetUs, 0, 0)
    check s.skipTargetUs == s.timeUs
    s.step(6_000_000, 1, 1)
    check s.skipTargetUs == 10_500_000

suite "Chart and replay SHA-256":
  test "empty, single block, two padding blocks and long input":
    check sha256Hex("") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
    check sha256Hex("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    check sha256Hex("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq") ==
      "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"
    check sha256Hex(repeat('a', 1_000_000)) ==
      "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0"
