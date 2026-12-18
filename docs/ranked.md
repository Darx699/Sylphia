# Ranked preview 0.7.5

The public 0.6.4 build keeps ranked rooms and polling disabled. Direct duels are separate. See [the player guide](../launch/RANKED.txt) and [the server guide](../launch/SERVER.txt) for setup.

## Build and run

From PowerShell in this checkout, supply the Redot editor and a fresh destination.

```powershell
.\package-ranked.ps1 -Redot $env:REDOT -Destination .\build\preview
.\tests\ranked-clients.ps1 -Preview .\build\preview -Render
python tests/test_lobby.py .\build\preview\Server\SylphiaLobby.exe
```

The client uses `-d:rankedPreview`. The two-client check runs an isolated loopback server and temporary synthetic charts. A guest with an empty library must download and verify both maps, play two rounds with the host and finish with matching totals. The Python check exercises access control, private rooms, ticket reuse, host transfer and persisted standings. For server-only development use `nim c -d:release --out:./lobby src/lobbyserver.nim`.

## Protocol

Clients connect explicitly to a trusted HTTPS origin or the loopback server. Device IDs use SHA-256 of the ASCII secret key for that exact origin. The optional players.txt list contains IDs only. Profiles on an installation share that identity.

On the official HTTPS origin, Discord sign-in uses the identify scope and S256 PKCE. The server verifies the browser cookie and state, exchanges the authorization code and reads the Discord user. A two-minute one-use code is bound to the game that opened the browser. The game sends discordLogin with the code and proof, then includes its in-memory session with subsequent requests. Sessions are bound to the installation and last up to twelve hours. Use discordLogout to revoke one. Run `python tests/test_discord.py PATH_TO_LOBBY_BINARY` to exercise this flow with a simulated provider.

Discord player IDs default to SHA-256 of `discord:` followed by the decimal Discord ID. Bloom requires Discord for every ranked player and accepts every valid sign-in. Existing linked identities retain their scores. A standalone server can still use a players.txt list. See [Bloom operations](../deploy/bloom/README.md).

Use the profile menu to edit the online name and picture. The client crops and resizes pictures locally, then sends a fixed 64×64 RGBA4444 thumbnail with setAvatar. An empty payload clears the picture. The game sends a display value with setName. Names and pictures are stored by resolved ID in profiles/. Names can change without altering score ownership.

POST to `/v2` with one JSON line and a newline. Only submit and setAvatar accept an additional payload. Send `v` as `sylphia-16-v2`, a display `name`, a private random 64-hex-character `key`, the chosen `fp` and room `code` when applicable. Operations include browse, rooms, download, create, join, select, ready, unready, start, solo, poll, submit, return and leave. Download replies use a SYLMAP2 line followed by a chart and audio package. A separate share.txt grants download permission for explicitly approved local maps. Legacy maps use Discover directly and verify the resulting revision locally.

Signed-in players using standard rules on a verified map start a ranked attempt through Library Play, Enter or Space. Local opts out. Practice, modified rules and queues remain local. Play ranked can start a standard attempt separately. Each solo attempt uses a private room, a 2.5-second lead-in and a fresh ticket. The server verifies solo and multiplayer submissions identically. Hosts can create a room before installing its map. Ready requires an exact local match. Empty public rooms persist for two minutes and the next player becomes host. Private rooms close when everyone leaves.

Map selections and rematches advance the room revision. Actions such as ready, start and submit must match both fingerprint and revision. Only the host can select and start. All players must be ready. Up to eight players receive a five-second countdown and separate one-use tickets. Clients poll during play. A player who has been absent for 90 seconds loses their seat. Completed results stay visible until the room resets.

Each 12-byte input record stores three signed little-endian 32-bit integers. Add 5,000,000 to the chart timestamp in microseconds and multiply each cursor coordinate by 1,000,000 before rounding. See `src/lobbywire.nim`.

## Standings

Each map retains up to 1,000 personal bests ordered first by PP and then score. Overall standings count nonzero bests from currently approved revisions only. Sort descending and sum the top 50 with weights 1, 0.95, 0.95² and so on, then round once. Equal totals share a rank. The server rebuilds standings from saved map results after startup or an improvement. The UI displays the top eight overall and the current player's rank, plus the top five per chart.

## Deployment limits

Keep standalone servers on loopback. Bloom uses HTTPS and requires a Discord session. Before competitive events, enforce per-client request and bandwidth limits at the proxy, define replay retention and duplicate review, back up scores and publish a player privacy notice. The current duplicate check covers saved leaderboard entries. Timestamp checks and simulation cannot prove human input. The PP curve still needs calibration against real charts and player data.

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
