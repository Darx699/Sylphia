import std/[os, strutils, unittest]
import ../src/[charts, rhythm, replays, digest]

const
  chartId = "chart.alpha"
  fingerprint = "sha256:fixture-chart"
  notes = @[Note(timeUs: 1_000_000, x: 0.5, y: 1),
            Note(timeUs: 1_000_000, x: 0.5, y: 1),
            Note(timeUs: 1_100_000, x: 0.0, y: 0),
            Note(timeUs: 1_300_000, x: 1.5, y: 2)]

proc fixture(version: int, state = "s:++;hitw:55;hbox:1.14"): string =
  # Independent little-endian fixture matching the Redot legacy test layout.
  result = "Ss*R" & char(version) & repeat('\0', 9)
  if version == 4: result.add "device-id-must-not-be-retained\r\n"
  result.add chartId & ".2026-01-02\n" & state & "\n"
  if version >= 3:
    result.add repeat("\x00\x00\x80\x3f", 7) & "\x01\x00\x00\x00\x00"
  result.add "\x00\xd0\x07\x00\x00" # 2000 ms
  result.add (if version == 1: "\x02" else: "\x05") & "\0\0\0"
  result.add "\x00\xe8\x03\x00\x00\x00\x00\x00\x3f\x00\x00\x80\x3f"
  if version >= 2:
    result.add "\x01\0\0\0\0" & "\x03\xdc\x05\0\0" & "\x06\xdc\x05\0\0"
  result.add "\x05"

proc record(): tuple[rep: Replay, s: Session] =
  var r = defaultRules()
  r.speed = 1.25
  r.mirrorX = true
  r.legacyHealth = true
  r.hardRock = true
  r.noRegen = true
  var s = newSession(notes, r)
  var rep = newReplay(chartId, fingerprint, r)
  template frame(t: int64, x, y: float64) =
    s.step(t, x, y)
    rep.capture(s, x, y)
  frame(-10_000, 1, 1)
  frame(960_000, 0.5, 1)
  frame(1_000_000, 1.5, 1)
  s.recordPause()
  frame(1_001_000, 1.5, 1)
  frame(1_005_000, 1.5, 1)
  frame(1_200_000, 1.5, 1)
  frame(1_300_000, 0.5, 2)
  (rep, s)

suite "Sylphia replays":
  test "classic speed buttons match legacy codes and numeric replay rules":
    for i,code in ["---","--","-","=","+","++","+++","++++"]:
      let rate = [1/1.35,1/1.25,1/1.15,1.0,1.15,1.25,1.35,1.45][i]
      check speedPresets[i] == rate
      check decodeReplay(fixture(4, "s:" & code)).rules.speed == rate
      var rules = defaultRules()
      rules.speed = rate
      let rec = newReplay(chartId, fingerprint, rules)
      let data = encodeReplay(rec,newSession(notes,rules))
      check decodeReplay(data).rules.rulesKey == rules.rulesKey

  test "cursor recording rates and caps leave exact judgments intact":
    let chart = @[Note(timeUs: 20_000)]
    let rules = defaultRules()
    var fileSizes: array[3, int]
    for mode in 0..2:
      var live = newSession(chart, rules)
      var rec = newReplay(chartId, fingerprint, rules, mode, 0)
      for i in 0..4:
        live.step(i.int64 * 5_000, 0, 0)
        rec.capture(live, i.float, 0)
      fileSizes[mode] = encodeReplay(rec, live).len
    # 5 ms frames produce 5, 3 and 2 samples at 240, 120 and 60 Hz.
    # Every cursor record is a 13-byte header plus two 32-bit floats.
    check fileSizes[0] - fileSizes[1] == 2 * 21
    check fileSizes[1] - fileSizes[2] == 21
    var live = newSession(chart, rules)
    var capped = newReplay(chartId, fingerprint, rules, 0, 1)
    live.step(0, 1, 1)
    capped.capture(live, 1, 1)
    live.step(20_000, 0, 0)
    capped.capture(live, 0, 0)
    let encoded = encodeReplay(capped, live)
    check encoded.len == fileSizes[2] - 21
    var replay = decodeReplay(encoded)
    var restored = newSession(chart, replay.rules)
    var x, y: float64
    replay.play(restored, 20_000, x, y)
    check restored.done and restored.hits == 1 and restored.score == 50
    check x == 1 and y == 1
    expect ValueError: discard newReplay(chartId, fingerprint, rules, 3, 0)
    expect ValueError: discard newReplay(chartId, fingerprint, rules, 0, 100_001)

  test "all bundled charts reproduce every judgment at a different frame cadence":
    const songs = currentSourcePath().parentDir().parentDir() / "songs"
    let builtins = discover([songs])
    check builtins.len == 3
    for song in builtins:
      let chart = loadChart(song)
      var r = defaultRules()
      r.noFail = true
      var live = newSession(chart.notes, r)
      var rec = newReplay(song.id, song.fingerprint, r)
      for i, n in chart.notes:
        # Deliberately move out of bounds on selected notes.
        let x = if i mod 11 == 0: -3.0 else: n.x
        live.step(n.timeUs, x, n.y)
        rec.capture(live, x, n.y)
      if not live.done:
        live.step(chart.notes[^1].timeUs + 60_000, -3, -3)
        rec.capture(live, -3, -3)
      check live.done and live.hits + live.misses == chart.notes.len
      check live.hits > 0 and live.misses > 0
      var loaded = decodeReplay(encodeReplay(rec, live))
      check loaded.matches(song.id, song.fingerprint, chart.notes.len)
      var replayed = newSession(chart.notes, loaded.rules)
      var x, y: float64
      var t = 0'i64
      while not replayed.done and t <= loaded.endUs + 123_457:
        loaded.play(replayed, t, x, y)
        t += 123_457
      check replayed.done and live.hits == replayed.hits and live.misses == replayed.misses
      check live.score == replayed.score and live.grade == replayed.grade
      check live.maxCombo == replayed.maxCombo and live.energy == replayed.energy
      check live.stars == replayed.stars and live.starProgress == replayed.starProgress

  test "v5 preserves 16x, previous 4x, and untagged historical 8x scoring":
    var chart: seq[Note]
    for i in 1 .. 160: chart.add Note(timeUs: int64(i) * 100_000)
    for version in 1..3:
      var r = defaultRules()
      r.legacyScoring = version == 1
      r.fourXScoring = version == 2
      var s = newSession(chart, r)
      var rep = newReplay(chartId, fingerprint, r)
      for i, n in chart:
        if i == 30: s.recordPause()
        s.step(n.timeUs, 0, 0)
        rep.capture(s, 0, 0)
      let bytes = encodeReplay(rep, s)
      check bytes.contains(";scoring:") == (version != 1)
      if version != 1: check bytes.contains(";scoring:" & $version)
      var loaded = decodeReplay(bytes)
      check loaded.rules.scoringVersion == version and loaded.rules == r
      var replayed = newSession(chart, loaded.rules)
      var x, y: float64
      loaded.play(replayed, loaded.endUs, x, y)
      check replayed.score == s.score and replayed.pauses == 1
      if version == 1:
        check replayed.score == 41_000 and replayed.perfectScore == 50_000
        check replayed.stars == 6 and replayed.level == 8
      else:
        check replayed.score == (if version == 2: 29_150 else: 68_750)
        check replayed.score == replayed.perfectScore and replayed.stars == 7
        check replayed.level == (if version == 2: 4 else: 16)
        let payload = bytes[0 ..< bytes.len-32]
        let unknown = payload.replace(";scoring:" & $version, ";scoring:9")
        expect ValueError: discard decodeReplay(unknown & sha256(unknown))
        let duplicate = payload.replace(";speedwin:1", ";scoring:2;")
        expect ValueError: discard decodeReplay(duplicate & sha256(duplicate))

  test "Ss*R v5 recording, exact outcomes, pause and cursor interpolation":
    let (rec, live) = record()
    check live.done and live.hits == 3 and live.misses == 1 and live.pauses == 1
    let bytes = encodeReplay(rec, live)
    check bytes == encodeReplay(rec, live)
    check bytes.startsWith("Ss*R\x05\x00")
    check bytes[bytes.len-32 .. ^1] == sha256(bytes[0 ..< bytes.len-32])
    var rep = decodeReplay(bytes)
    check rep.version == 5 and rep.rules == rec.rules
    check rep.matches(chartId, fingerprint, notes.len)
    check not rep.matches(chartId, fingerprint, 3)
    check not rep.matches(chartId, "different")
    check not rep.matches("different", fingerprint)
    var s = newSession(notes, rep.rules)
    var x, y: float64
    rep.play(s, 980_000, x, y)
    check x == 1 and y == 1 and s.hits == 0
    rep.play(s, 1_001_000, x, y)
    check x == 1.5 and s.hits == 2 and s.pauses == 1 and s.events.len == 2
    rep.play(s, 1_300_000, x, y)
    check s.done and s.score == live.score and s.hits == live.hits
    check s.maxCombo == live.maxCombo and s.energy == live.energy
    check s.events.len == 2 and not s.events[0].hit
    rep.rewind()
    s = newSession(notes, rep.rules)
    rep.play(s, 1_300_000, x, y)
    check s.done and s.score == live.score and s.events.len == 4 and s.pauses == 1

  test "same directory save, replacement and file read":
    let path = getAppDir() / ("replay-test-" & $getCurrentProcessId() & ".sspre")
    let (rec, live) = record()
    try:
      saveReplay(path, rec, live)
      saveReplay(path, rec, live)
      let loaded = loadReplay(path)
      check loaded.rules == live.rules
      check loaded.endUs == live.timeUs
    finally:
      if fileExists(path): removeFile(path)

  test "v1 through v4, legacy rules, no device ID retained":
    for v in 1 .. 4:
      var rep = decodeReplay(fixture(v))
      check rep.version == v and rep.matches(chartId, fingerprint)
      check rep.rules.legacyScoring
      check rep.rules.speed == 1.25 and rep.endUs == 2_000_000
      check not ($rep).contains("device-id")
      var s = newSession(notes, rep.rules)
      var x, y: float64
      rep.play(s, 1_500_000, x, y)
      check x == 0.5 and y == 1
      if v == 1:
        check s.hits == 2
      else:
        check s.hits == 1 and s.pauses == 1
      rep.play(s, 2_000_000, x, y)
      check s.done
    let r = decodeReplay(fixture(4, "s:c1.33;m_morehp;m_noregen;m_mirror_x;hp_old"))
    check r.rules.speed == 1.33 and r.rules.extraEnergy and r.rules.noRegen
    check r.rules.mirrorX and r.rules.legacyHealth

  test "truncation, invalid rules, count bounds and checksum":
    let (rec, live) = record()
    let bytes = encodeReplay(rec, live)
    for input in [fixture(1), fixture(2), fixture(3), fixture(4), bytes]:
      for i in 0 ..< input.len:
        expect ValueError: discard decodeReplay(input[0 ..< i])
      expect ValueError: discard decodeReplay(input & "\0")
    for bad in ["s:cNaN", "hitw:Inf", "hbox:NaN", "m_sd;m_nofail", "speed:9"]:
      expect ValueError: discard decodeReplay(fixture(4, bad))
    var corrupt = bytes
    corrupt[20] = char(ord(corrupt[20]) xor 1)
    expect ValueError: discard decodeReplay(corrupt)
    corrupt = fixture(2)
    corrupt[^33 .. ^30] = "\xff\xff\xff\xff"
    expect ValueError: discard decodeReplay(corrupt)

  test "v5 malformed event data rejected even with a recomputed checksum":
    let (rec, live) = record()
    let bytes = encodeReplay(rec, live)
    var bad = bytes[0 ..< bytes.len-32]
    bad[^13] = '\xff'
    expect ValueError: discard decodeReplay(bad & sha256(bad))
    bad = bytes[0 ..< bytes.len-32]
    # Last judgment references note 0 a second time.
    bad[^17 .. ^14] = "\0\0\0\0"
    expect ValueError: discard decodeReplay(bad & sha256(bad))

  test "omitted capture cannot produce a misleading recording":
    let (rec, live) = record()
    expect ValueError:
      discard encodeReplay(newReplay(chartId, fingerprint, rec.rules), live)
