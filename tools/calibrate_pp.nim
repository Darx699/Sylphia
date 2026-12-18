## Inspect full-combo PP on a verified legacy archive. No account data or network.
import std/[algorithm, json, os, strutils, tables, times]
import ../src/[legacyranked, ranked, rhythm]

if paramCount() != 1:
  quit("Pass the directory containing legacy074.dat")
let root = paramStr(1)
const
  catalog = staticRead("../src/catalog_mapdb.json")
  fingerprints = staticRead("../src/legacy_hashes.txt")
var labels: Table[string, int]
for row in parseJson(catalog):
  labels[row["id"].getStr] = row["difficulty"].getInt
var groups: Table[string, int]
for line in fingerprints.splitLines:
  if line.len > 65: groups[line[0..<64]] = labels[line[65..^1]]

var totals: array[4, seq[int]]
var notes, count: int
var ratingSeconds = 0.0
for entry in legacyEntries(root):
  let chart = legacyChart(root, entry.song)
  let start = cpuTime()
  let value = newSession(chart.notes).basePerformance
  let pp = earnedPerformance(value, chart.notes.len, 0)
  ratingSeconds += cpuTime() - start
  doAssert pp > 0
  totals[groups[entry.song.fingerprint]].add pp
  notes += chart.notes.len
  inc count
doAssert count == groups.len
echo "maps=", count, " notes=", notes, " rating CPU seconds=", ratingSeconds
echo "label\tmaps\tmin\tp10\tp25\tp50\tp75\tp90\tmax"
for i, label in ["Easy", "Medium", "Hard", "LOGIC?"]:
  totals[i].sort()
  let values = totals[i]
  stdout.write label, "\t", values.len
  for pct in [0,10,25,50,75,90,100]:
    stdout.write "\t", values[values.high * pct div 100]
  echo ""
