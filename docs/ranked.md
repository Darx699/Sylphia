# Ranked replay verification

Ranked is a private prototype. The public 0.6.1 build disables the room entry point and polling. Direct duels remain separate.

In development builds, add `-d:rankedPreview` to the Nim client build. Select Ranked and Connect. Use an installed approved map to create a room, or join an open room. Press Ready to revalidate and load the map. The host can start with one to eight ready players. Standard rules apply. Audio offset is limited to ±250 ms. The server verifies each completed run before displaying its provisional PP. The result screen switches between chart bests and room scores.

The Windows prototype defaults to loopback. A private test deployment can specify a trusted HTTPS origin in `%APPDATA%\Sylphia\ranked_url.txt` without a path. Clients send a server-specific secret installation key, display name, approved map hash and cursor timings and positions for submitted runs. Keep the key files private. No accounts or shared hosting are configured. The local two-client check is in `tests/ranked-clients.ps1`.

## Local development

Build with `nim c -d:release --out:.cache/lobby.exe src/lobbyserver.nim`. Run `python tests/test_lobby.py .cache/lobby.exe` to exercise a private two-player room with temporary, synthetic map data. The test starts its own loopback server and requires no account.

For manual development, set `SYLPHIA_DATA` to a separate directory and put maps you are authorized to host under `maps` there. Run the server with `--list` to see the SHA-256 fingerprints. Review the list and save only selected entries in `approved.txt`, one hash per line. Comments can follow a #. Start without arguments. The server recomputes the list on startup, refuses changed revisions and stores the best verified performance per player per approved chart in `scores`. It never accepts a map upload from a player.

POST to `http://127.0.0.1:38472/v1` using one JSON line and a newline, followed by binary input only for submit. Send `v` as `sylphia-16-v1`, a display `name`, a private random 64-hex-character `key`, the chosen `fp` and room `code` when applicable. The `op` values are browse, create, join, ready, unready, start, poll, submit and leave. Only the host can start. Up to eight players receive a five-second countdown and separate one-use tickets. Each 12-byte input record stores three signed little-endian 32-bit integers. Add 5,000,000 to the chart timestamp in microseconds and multiply each cursor coordinate by 1,000,000 before rounding. See `src/lobbywire.nim`.

## Deployment limits

Keep the prototype on loopback. A random installation key is a provisional identity. Before public service, add account authentication, TLS termination, per-client request and bandwidth limits at the proxy, replay retention and duplicate review, a moderated approval process, score backups and a player privacy notice. The current duplicate check covers saved leaderboard entries. Timestamp checks and simulation cannot prove human input. The PP curve still needs calibration against real charts and player data.

The server loads an approved chart revision and calls `verifyRun(chart, samples)`. This Nim verifier creates a fresh session with `defaultRules()`, uses the ordinary hit window, cursor hitbox and health model, and replays timestamps and cursor positions through the same simulation as the player. The caller receives a completed passing session or a `ValueError`. No client hit flags, outcomes, multipliers, settings, score, combo, pause, skip or grade are accepted.

## Input contract

Record each judged frame as a `RankSample` with integer chart time `t` in microseconds and finite playfield coordinates `x` and `y`. Aim for 120–240 Hz. Keep samples during rests and include the exact final judgment. The server applies these bounds.

- The first timestamp may be between −5,000,000 and +50,000 µs, inclusive.
- Time strictly increases in increments of at most 100,000 µs. A rolling second accepts up to 1,016 samples. The per-run limit is 500,000 samples.
- Each coordinate stays within −0.36875 through 2.36875 with 0.00001 tolerance for serialization. The chart center is (1, 1).
- The first frame that resolves the last note must be the last frame sent. Failed runs, incomplete tracks, excess frames and invalid chart metadata are rejected. The verifier caps cumulative work at eight million note checks for dense overlapping windows.

The service must bind an authenticated player, approved chart revision and fresh single-use ticket to each attempt. Bound the network payload before decoding it. Check elapsed time independently on the server. An input trace cannot prove human play or expose a real-time pause omitted from chart time. This verification recomputes results from the supplied trajectory. It cannot authenticate the origin of that trajectory.

## Provisional performance points

PP v1 uses the actual approved notes. Chart metadata difficulty and client-reported ratings have no effect. For each distinct time transition, quantize coordinates to thousandths of a grid cell. Clamp coordinates to −1 through 3 for this calculation. Let `d` be the larger axis movement plus three eighths of the smaller movement, rounded down, capped at 3,000. The transition adds `floor(100 × (600 + floor(2d / 5)) / gap_ms)` strain, with the integer time gap clamped to 40–2,000 ms. Simultaneous notes add no transition strain.

Base PP equals `max(1, floor((total_strain + 100) / (notes + 100)))`. The denominator reduces the value of very short charts. Multiply by hit accuracy to the fourth power, keeping six decimal places by truncation at each squaring step. Round to the nearest whole point. Incomplete, failed, paused, modified and zero-hit sessions earn zero. This model is provisional. Scores from later revisions should be stored with their formula version or recalculated from approved runs.

Run `nim c -r tests/test_ranked.nim` from the project directory for verification and PP tests.
