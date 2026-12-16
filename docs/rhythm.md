# Song simulation and replays

The reference implementation is the local Rhythia 2 Redot 26.2 project, especially `core/gameplay`, `core/timing`, `core/replay` and `SongSessionPreparer`. The Nim core runs independently of Redot. It accepts a stream timestamp and a cursor position in the chart's 0–2 coordinate space, including fractional and off-grid notes.

## Timing and scoring

* `correctedTimeUs` adjusts the stream's playback position by the mixer age minus output latency, scaled to playback speed, then subtracts the configured song offset. All chart times are integer microseconds. The adapter owns audio playback, preroll and pause transitions.
* `newSession` builds an independent set of notes and flags for every play. It preserves equal-time note order. Horizontal and vertical mirrors reflect around the center. Hard Rock multiplies distances from the center by 1.35 and scales the window by 0.8.
* `step` ignores backwards audio jitter. A note can score only from its timestamp through its exact late deadline. The default late window is 55 ms, scaled by the playback rate. The default 1.14 square uses the original 0.56875 half-width. A stalled frame expires overdue notes before evaluating collisions. Simultaneous hits need no button press.
* Every hit starts at 50 points. The current hit counts toward the next multiplier immediately. A miss resets the streak and multiplier. Pausing preserves both. Speed, window and hitbox settings have no effect on the award per hit.
* Standard health starts at 5 or 8 with extra energy and regenerates 0.5 per hit. Legacy health starts at 6 or 10 and regenerates 1 per hit. No Regen suppresses recovery. No Fail keeps the song running at zero health. Sudden Death ends the run on the first miss. Incompatible combinations are rejected before play.
* Accuracy is hits divided by judged notes. SS, S, A, B, C and D begin at 100%, 98%, 95%, 90%, 85% and 80% respectively. A partial failure can have a high letter grade. A full combo requires all notes to be hit.

The public `Session` fields are for inspection. Keep one mutable session per active song. Consume `events` once immediately after each `step` and call `capture` at that same point. `visible` only visits the pending notes within the requested time horizon. `skipTargetUs` leaves an approach interval before the next pending note and returns the current time if skipping would cross a note or the gap is too small.

## Combo and stars

| Consecutive hit | Multiplier | Points per hit |
| --- | --- | --- |
| 1 through 9 | 1× | 50 |
| 10 through 19 | 2× | 100 |
| 20 through 29 | 3× | 150 |
| 30 through 39 | 4× | 200 |
| 40 through 49 | 5× | 250 |
| 50 through 59 | 6× | 300 |
| 60 through 69 | 7× | 350 |
| 70 through 79 | 8× | 400 |
| 80 through 89 | 9× | 450 |
| 90 through 99 | 10× | 500 |
| 100 through 109 | 11× | 550 |
| 110 through 119 | 12× | 600 |
| 120 through 129 | 13× | 650 |
| 130 through 139 | 14× | 700 |
| 140 through 149 | 15× | 750 |
| 150 onward | 16× | 800 |

Each tenth consecutive hit adds 1× to the multiplier, up to 16×. A hit at combo `c` awards `50 × min(16, 1 + floor(c / 10))` points. The session exposes the maximum possible score as `perfectScore`. A perfect run earns 28,000 points on a 100-note chart, 60,750 on a 150-note chart and another 800 per note thereafter.

`stars` measures hits as a fraction of all notes in the chart, including those still ahead. The first six stars unlock at 15%, 30%, 45%, 60%, 75% and 90%. The seventh requires a completed chart with every note hit, no misses and the maximum score. A one-note chart can award all seven stars in one hit. An empty chart awards none.

`starProgress` measures progress within the current band. It starts at zero at each new threshold, reaches 0.5 at 95% of the chart hit and reaches 1.0 with the seventh star. A single miss on a 100-note chart leaves six stars and 0.9 progress.

## Replay compatibility

Sylphia writes little-endian Ss*R v5 files with chart ID, revision fingerprint, scoring rules, result metadata, ordered cursor and judgment records, and a SHA-256 checksum. Cursor sampling targets 240, 120 or 60 Hz in chart time and depends on the available frame cadence. The default is 120 Hz. A sample limit of zero selects the automatic budget of up to 900,000 cursor samples. An explicit cap of 1–100,000 stops further cursor samples once reached. Hit and miss events are recorded independently, with space reserved for the remaining notes. The recorder includes pauses on the next captured frame. Saving stages a sibling file before replacing the destination. Over-capacity recordings cannot be saved and do not interrupt play.

New runs use `scoring:3`. Personal bests and multiplayer matches use the complete rules key, including that tag. Profile upgrades retain old scores under their original keys. Replaying a recording uses the scoring rules stored in its header for both the score and the seventh-star target.

| Rules tag | Playback behavior |
| --- | --- |
| `scoring:3` | 50 base points, 16× cap, full reset on a miss, combo preserved on pause |
| `scoring:2` | 50 base points, 4× cap, full reset on a miss, combo preserved on pause |
| Untagged Ss*R v1–5 | Historical speed and difficulty adjustments, multiplier increase after each ten hits up to 8×, one-level loss per miss, multiplier reset on pause |

Unknown and duplicate scoring tags are rejected.

Load with `loadReplay` and check `matches(song.id, song.fingerprint, chart.notes.len)` before starting. Use the recording's rules when building the session. `play` drains every due event and interpolates short gaps between cursor samples. To restart, call `rewind` and create a fresh session. Results are recomputed from recorded events. A checksum detects accidental file changes. Local recordings are untrusted and must stay outside personal bests and competitive multiplayer.

| Format | Behavior |
| --- | --- |
| Ss*R v1 | Re-evaluates the sampled cursor trajectory. Legacy recordings lack note outcomes, so a replay can differ from its original result. |
| Ss*R v2–4 | Restores explicit outcomes using the most recent timed event. Timestamps for these judgments are approximate. The v4 device ID is discarded. Matching uses the legacy chart ID alone. |
| Ss*R v5 | Requires the chart ID and fingerprint. Older clients may use a different naming or fingerprint scheme even when the underlying music is the same. |

Replay timing follows song time. Wall-clock pauses, unpause animations, skip actions and legacy camera or cosmetic settings are not recreated. New recordings use the reference v5 camera defaults for compatibility. The decoder limits input to 24 MiB and one million events. It rejects bad checksums, invalid field lengths, duplicate outcomes and inconsistent result counts.

## Verification

Run the following from the fork root with Nim 2.2.8.

```powershell
nim c -r -d:release --out:tests/test_rhythm.exe tests/test_rhythm.nim
nim c -r -d:release --out:tests/test_replays.exe tests/test_replays.nim
```

The suites cover timing boundaries, chords and stalls, modifiers, combo and health, SHA-256 vectors, legacy fixtures, malformed records and v5 round trips. The integration test records all three bundled charts with mixed hit and miss outcomes, then plays them back at a different frame cadence and compares totals. A separate local interoperability check passed a Sylphia recording through the original Redot 26.2 ReplayCodec, checked byte-for-byte identical re-encoding and loaded the result with Nim. This checks format compatibility independently of real device latency or player feel.
