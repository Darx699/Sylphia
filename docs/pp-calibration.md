# Performance points v2

The server rates each approved chart by the cursor movement it requires. A stack
of 160 notes at one position used to give 367 PP at 10 notes per second. It now
gives 1 PP for a full combo, regardless of how quickly those notes arrive.

## What contributes to a rating

1. Follow the overlap of successive hitboxes on each axis. A note that requires
   no movement adds no strain. At a shared timestamp only the first target
   contributes. The rest still count toward hit accuracy.
2. Measure the distance to the next required target. Cap a single move at 1.5
   grid units. Weight a direct return along the same path by 0.72 to reflect
   the predictability of repeated back-and-forth jumps.
3. Use the actual time between moves at the selected speed, with a 35 ms floor.
   The previous workload decays exponentially with a one-second time constant.
   Square the workload halfway through each move and weight by the distance
   contribution from step 2. This gives sustained fast sections more weight
   than isolated jumps.
4. Divide ten times the accumulated strain by total weighted movement plus 145.
   This reduces the reward for very short bursts. Compress the resulting value
   with `720 × value / (720 + value)` to limit extreme charts.
5. Apply Hard Rock ×1.12, Extra Energy ×0.94 or No Fail ×0.88 when active.
   Hard Rock's coordinate expansion is undone before step 1 so the bonus
   applies only once. Mirror, No Regen and Sudden Death have no PP multiplier.
   The minimum full-combo value is 1 PP.
6. Multiply the unrounded rating by `accuracy⁵ / (1 + 0.025 × min(misses, 12))`
   and round once. Accuracy is the fraction of notes hit. Failed, paused and
   incomplete runs earn no PP.

The same calculation works on stored verified hit and miss counts. The previous
version only accepted standard rules. A new play under different rules uses a
fresh rating from the same authoritative chart.

## Legacy calibration

All 1,905 approved legacy revisions were evaluated at 1× speed under standard
rules with full accuracy. The labels below come from Discover and serve only
to group the measurements. Editing a map label cannot increase the rating.

| Discover label | Maps | Previous median | Minimum | Median | 90th percentile | Maximum |
|---|---:|---:|---:|---:|---:|---:|
| Easy | 97 | 242 | 1 | 7 | 19 | 41 |
| Medium | 180 | 395 | 3 | 24 | 59 | 117 |
| Hard | 312 | 554 | 1 | 58 | 93 | 162 |
| LOGIC? | 1,316 | 1,002 | 19 | 173 | 296 | 452 |

Two standard full combos previously worth 792 PP were *A Perfect Hero*
(now 128 PP) and *Chipparoony* (now 139 PP). *Fallen* is now worth 111 PP.

To reproduce the current distribution, pass the directory containing the
verified `legacy074.dat` archive. The tool reads only chart data and bundled
catalogue metadata. It does not connect to a lobby or use player scores.

```powershell
nim c -d:release --out:.cache/calibrate_pp.exe -r tools/calibrate_pp.nim PATH_TO_ARCHIVE_DIRECTORY
```

Percentiles select the value at zero-based index
`floor((group size − 1) × percentile / 100)` in ascending order.
