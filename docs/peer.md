# Direct duels

Two players can race the same chart over a direct IPv4 TCP connection. Each computer runs its own music, judgment and score simulation. No Steam account, relay or central matchmaking service is required.

## Playing with a friend

1. Use a trusted home network or private VPN. Both players need the same game build and local copy of the song and chart.
2. One player hosts. The default TCP port is `38471`. The host listens on all interfaces until the first guest connects, then closes the listening socket.
3. The other player joins using the host's numeric IPv4 address, for example `192.168.1.23` or `192.168.1.23:38471`. Two instances on one computer can use `127.0.0.1`.
4. Choose the same map and gameplay settings. A matching title alone is insufficient. Both players must mark themselves ready. Changing the map or rules clears readiness. The countdown begins automatically.
5. After finishing, stay connected until the opponent finishes. Both players can then return to the lobby and ready up again.

There is no discovery, automatic port forwarding, NAT traversal, relay, encryption, password or user authentication. The host must be reachable directly. Use a trusted connection and avoid exposing the listener on a public network. The protocol transfers no files and never uses a remote title as a path. Scores are self-reported, so duels are casual and unsuitable for ranked play.

## Runtime contract

Keep a single `Peer` per connection. Call `selectMap(title, fingerprint, rules)` after hosting or joining and after local selection changes. Use a stable content fingerprint up to 128 bytes and a canonical gameplay signature up to 512 bytes, both printable UTF-8 without surrounding whitespace. Names are limited to 48 bytes and display titles to 192. Gate changes with `locked()`.

Call `poll()` every frame, including on results. The handshake uses a versioned greeting and explicit map revisions. A ready message for a superseded map cannot authorize a start. The host takes at least three timestamp samples, then uses the lowest round-trip time from a rolling window of eight to estimate the guest clock offset. A two-way selection lock precedes a three-second countdown on monotonic clocks. Scheduling jitter, asymmetric network delays and audio device latency can still produce skew.

Enter play on the transition to `ppPlaying`. A negative `untilStartMs()` gives launch lateness. Call `publish` per frame with fractional accuracy and progress, score, combo, failure state and chart-space cursor. Updates are limited to 25 Hz. The final `publish(stats, finished = true)` bypasses throttling and latches the local result. Check `finished` before starting another run. Both results must arrive before `ppResults`. Use `rematch()` to clear round state and `close()` on every exit path.

Socket operations are nonblocking. Each poll reads up to 4 KiB, retains partial frames up to 1 KiB, and handles partial writes. The send queue is capped at 16 KiB. Invalid messages, out-of-range values, unsolicited replies or more than 160 incoming frames per second end the connection. Handshake, heartbeat and silence deadlines are ten seconds. A disconnect ends the duel without attempting to reconnect.

## Verification

From the project directory run `nim c -r tests/test_peer.nim`. The tests use OS-assigned ports restricted to loopback. They exercise streaming and fragmentation, mismatched maps and rules, stale readiness, simultaneous ready events, clock alignment, live telemetry, final results, rematch, disconnects and malformed frames. Physical network conditions and end-to-end audio alignment require testing on two machines.
