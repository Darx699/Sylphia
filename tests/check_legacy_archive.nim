## Read every indexed revision via the same lazy path used for a ranked submission.
import std/[os, sets, strutils]
import ../src/[legacyranked, charts, ranked]

let root = paramStr(1)
var expected = initHashSet[string]()
for row in lines("src/legacy_hashes.txt"):
  if row.len == 0: continue
  doAssert row.len >= 66 and row[64] == ' '
  let fp = row[0..<64]
  doAssert fp.allCharsInSet(HexDigits) and fp notin expected
  expected.incl fp
var count, notes, maxNotes, maxSeconds:int
for entry in legacyEntries(root):
  let fp = entry.song.fingerprint
  doAssert fp in expected and entry.notes.len == 0
  expected.excl fp
  let chart = legacyChart(root,entry.song)
  doAssert chart.notes.len == chart.song.noteCount
  doAssert chart.audio.len == 0 and chart.notes[^1].timeUs == entry.song.durationUs
  var previous = 0'i64
  for note in chart.notes:
    doAssert note.timeUs >= previous
    doAssert abs(note.x) <= 1_000_000 and abs(note.y) <= 1_000_000
    previous = note.timeUs
  # The client samples at 240 Hz and the verifier bounds each submitted trace.
  doAssert (previous div 4167) + 200 < MaxRankSamples
  maxSeconds = max(maxSeconds,int(previous div 1_000_000))
  maxNotes = max(maxNotes,chart.notes.len)
  inc count
  notes += chart.notes.len
doAssert count > 0 and expected.len == 0
echo "PASS ",count," ranked revisions, ",notes," notes, largest chart ",maxNotes,
  " notes, longest ",maxSeconds," seconds"
