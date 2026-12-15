## Real TCP sockets on loopback only. No fixed port or internet connection.
import std/[monotimes, net, os, strutils, unittest]
import ../src/peer

proc paired(): tuple[host, guest: Peer] =
  let host = hostPeer("Host", 0, "127.0.0.1")
  doAssert host.phase == ppListening, host.message
  let guest = joinPeer("Luna 🌙", "127.0.0.1:" & $host.port)
  doAssert guest.phase == ppConnecting, guest.message
  (host, guest)

template waitUntil(a, b: Peer, condition: untyped) =
  block:
    let deadline = getMonoTime().ticks + 6_000_000_000
    while not (condition) and getMonoTime().ticks < deadline:
      a.poll()
      b.poll()
      if a.phase == ppOffline or b.phase == ppOffline: break
      sleep(2)
    if not (condition):
      echo "Peer diagnostic ", a.phase, " ", a.message, " / ", b.phase, " ", b.message
    require condition

suite "Sylphia direct peer":
  test "input validation and idempotent close":
    for dest in ["", "localhost", "::1", "127.0.0.1:0", "127.0.0.1:65536",
                 "127.0.0.1:9a", "999.1.1.1", "127.0.0.1:999999999999999999999"]:
      let p = joinPeer("Guest", dest)
      check p.phase == ppOffline
      p.close()
      p.close()
    check hostPeer("", -1).phase == ppOffline
    let absent: Peer = nil
    absent.poll()
    absent.close()

  test "map negotiation, readiness invalidation, synchronized start, results and rematch":
    let (a, b) = paired()
    defer:
      a.close()
      b.close()
    a.selectMap("Feral", "abc", "1.0x")
    b.selectMap("Different", "def", "1.0x")
    waitUntil(a, b, a.remoteTitle == "Different" and b.remoteTitle == "Feral")
    check a.remoteName == "Luna 🌙"
    check b.remoteName == "Host"
    check not a.matched and not b.matched
    a.toggleReady()
    check not a.ready
    b.selectMap("Feral", "abc", "1.25x")
    waitUntil(a, b, a.remoteRules == "1.25x")
    check not a.matched and not b.matched
    b.selectMap("Feral", "abc", "1.0x")
    waitUntil(a, b, a.matched and b.matched)
    a.toggleReady()
    waitUntil(a, b, b.remoteReady)
    b.selectMap("Different", "def", "1.0x")
    waitUntil(a, b, not a.matched)
    check not a.ready and not b.remoteReady
    b.selectMap("Feral", "abc", "1.0x")
    waitUntil(a, b, a.matched and b.matched)
    a.toggleReady()
    b.toggleReady()
    waitUntil(a, b, a.phase == ppCountdown and b.phase == ppCountdown)
    check a.locked() and b.locked()
    check abs(a.untilStartMs() - b.untilStartMs()) < 50
    check a.untilStartMs() in 2000..3100
    b.selectMap("Ignored", "wrong", "wrong")
    a.toggleReady()
    check a.ready and b.matched
    waitUntil(a, b, a.phase == ppPlaying and b.phase == ppPlaying)
    a.publish(Stats(score: 1550, combo: 41, accuracy: 0.974, progress: 0.62,
                    x: -0.5, y: 2.5))
    waitUntil(a, b, b.remote.score == 1550)
    check b.remote.combo == 41
    check abs(b.remote.accuracy - 0.974) < 1e-6
    check b.remote.progress == 0.62
    check b.remote.x == -0.5 and b.remote.y == 2.5
    b.publish(Stats(score: 500, combo: 9, failed: true), true)
    waitUntil(a, b, a.remoteFinished)
    check a.remote.failed and a.remote.score == 500
    check b.finished and b.phase == ppPlaying
    b.publish(Stats(score: 10000), true)
    a.publish(Stats(score: 1900, progress: 1), finished = true)
    waitUntil(a, b, a.phase == ppResults and b.phase == ppResults)
    check not a.locked() and not b.locked()
    check a.remote.score == 500 and b.remote.score == 1900
    b.rematch()
    b.toggleReady()
    waitUntil(a, b, a.remoteReady)
    a.rematch()
    check not a.finished and not b.remoteFinished
    check a.remote.score == 0 and b.remote.score == 0
    a.toggleReady()
    waitUntil(a, b, a.phase == ppCountdown and b.phase == ppCountdown)
    a.close()
    waitUntil(b, b, b.phase == ppOffline)
    check not b.locked() and b.untilStartMs() == 0

  test "incompatible greeting":
    let a = hostPeer("Host", 0, "127.0.0.1")
    let raw = newSocket(buffered = false)
    raw.connect("127.0.0.1", Port(a.port), 1000)
    raw.send("SYLPHIA/0\tGuest\n")
    waitUntil(a, a, a.phase == ppOffline)
    raw.close()
    check a.message.contains("Incompatible")

  test "empty lobby, simultaneous map change and stale ready":
    let (a, b) = paired()
    defer:
      a.close()
      b.close()
    waitUntil(a, b, a.phase == ppLobby and b.phase == ppLobby)
    a.selectMap("A", "A", "")
    b.selectMap("A", "A", "")
    waitUntil(a, b, a.matched and b.matched)
    b.toggleReady()
    a.selectMap("B", "B", "")
    a.selectMap("A", "A", "")
    a.toggleReady()
    waitUntil(a, b, b.remoteReady)
    check not a.remoteReady and not b.ready
    b.toggleReady()
    waitUntil(a, b, a.phase == ppCountdown and b.phase == ppCountdown)

  test "fragmented greetings and invalid network input":
    for input in ["WRONG/1\tunknown\n", repeat('x', 1025), "Q\t1\t1\n",
        "M\t2\tTitle\tbad\0id\t1x\n", "S\t0\t-1\t2\t3\t4\t5\t6\t1\n",
        "P\t99999999999999999999999\n", "P\tNaN\n", repeat("P\t1\n", 161)]:
      let a = hostPeer("Host", 0, "127.0.0.1")
      let raw = newSocket(buffered = false)
      raw.connect("127.0.0.1", Port(a.port), 1000)
      raw.send("SYL")
      a.poll()
      check a.phase == ppConnecting
      raw.send("PHIA/1\tGuest\n")
      waitUntil(a, a, a.phase == ppLobby)
      raw.send(input)
      waitUntil(a, a, a.phase == ppOffline)
      raw.close()
      check a.message.contains("invalid")
