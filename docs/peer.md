# Direct duels

Two players can race the same chart over a direct IPv4 TCP connection. Each computer runs its own music, judgment and score simulation. No Steam account, relay or central matchmaking service is required.

## Playing with a friend

1. Use a trusted home network or private VPN. Both players need the same game build. This release speaks `SYLPHIA/2` and rejects older duel clients.
2. One player hosts. The default TCP port is `38471`. The host listens on all interfaces until the first guest connects, then closes the listening socket.
3. The other player joins using the host's numeric IPv4 address, for example `192.168.1.23` or `192.168.1.23:38471`. Two instances on one computer can use `127.0.0.1`.
4. The guest follows the host's selection when a local copy matches its SHA-256 fingerprint. If needed, choose **Get host map**. The host can send the selected chart and music or decline. The guest checks the fingerprint, validates the content and installs it under a generated name. Only share content you have permission to distribute. Transfers are limited to 48 MiB. If rules differ, the guest can select **Use host rules for this duel**. This choice ends on disconnect and leaves profile settings intact.
5. Both players must mark themselves ready. Changing the map or rules clears readiness. The countdown begins automatically.
6. After finishing, stay connected until the opponent finishes. Both players can then return to the lobby and ready up again.

There is no discovery, automatic port forwarding, NAT traversal, relay, encryption, password or user authentication. The host must be reachable directly. Use a trusted connection and avoid exposing the listener on a public network. Map requests identify the host's selection by fingerprint and revision. Guests cannot ask for arbitrary file paths. Scores are self-reported, so duels are casual and unsuitable for ranked play.

## Runtime contract

Keep a single `Peer` per connection. Call `selectMap(title, fingerprint, rules)` after hosting or joining and after local selection changes. Use a stable content fingerprint up to 128 bytes and a canonical gameplay signature up to 512 bytes, both printable UTF-8 without surrounding whitespace. Names are limited to 48 bytes and display titles to 192. Gate changes with `locked()`.

Call `poll()` every frame, including on results. The handshake uses a versioned greeting and explicit map revisions. A ready message for a superseded map cannot authorize a start. The host takes at least three timestamp samples, then uses the lowest round-trip time from a rolling window of eight to estimate the guest clock offset. A two-way selection lock precedes a three-second countdown on monotonic clocks. Scheduling jitter, asymmetric network delays and audio device latency can still produce skew.

Enter play on the transition to `ppPlaying`. A negative `untilStartMs()` gives launch lateness. Call `publish` per frame with fractional accuracy and progress, score, combo, failure state and chart-space cursor. Updates are limited to 25 Hz. The final `publish(stats, finished = true)` bypasses throttling and latches the local result. Check `finished` before starting another run. Both results must arrive before `ppResults`. Use `rematch()` to clear round state and `close()` on every exit path.

Socket operations are nonblocking. Each poll reads up to 4 KiB in normal play or four 32 KiB map chunks plus framing while downloading. Partial control lines are limited to 1 KiB. The send queue is capped at the transfer budget plus 16 KiB for control traffic. Invalid messages, out-of-range values, unsolicited data or more than 160 incoming control frames per second end the connection. Handshake, heartbeat and silence deadlines are ten seconds. A disconnect ends the duel without attempting to reconnect.

The guest's `requestMap()` asks for the last advertised fingerprint. The host's `mapRequested` remains set for up to a minute while waiting for consent. The host calls `sendMapData()` with the selected map package or `declineMap()` to refuse it. A new host selection cancels the previous transfer. Every transfer has a request ID, a declared total length and exact chunk sizes. The guest consumes the bytes once via `takeMapData()` and must parse the package and verify its content fingerprint before installation. The transport never writes to disk.

## Verification

From the project directory run `nim c -r tests/test_peer.nim`. The tests use OS-assigned ports restricted to loopback. They exercise streaming and fragmentation, mismatched maps and rules, stale readiness, simultaneous ready events, clock alignment, live telemetry, final results, rematch, disconnects, download consent, binary content, oversized payloads and malformed frames. Physical network conditions and end-to-end audio alignment require testing on two machines.
