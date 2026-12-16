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
      raw.send("PHIA/2\tGuest\n")
      waitUntil(a, a, a.phase == ppLobby)
      raw.send(input)
      waitUntil(a, a, a.phase == ppOffline)
      raw.close()
      check a.message.contains("invalid")

  test "host selects before a guest connects and matching title aliases stay ready":
    let a = hostPeer("Host", 0, "127.0.0.1")
    a.selectMap("A",repeat('a',64),"standard")
    let b = joinPeer("Guest","127.0.0.1:" & $a.port)
    defer:
      a.close()
      b.close()
    b.selectMap("Different label",repeat('a',64),"standard")
    waitUntil(a,b,a.matched and b.matched)
    check a.sameMap and b.sameMap
    check not b.requestMap()
    a.toggleReady()
    waitUntil(a,b,b.remoteReady)
    a.selectMap("Updated label",repeat('a',64),"standard")
    check a.ready and b.remoteReady

  test "map requests require consent, stream arbitrary binary and complete once":
    let (a,b) = paired()
    defer:
      a.close()
      b.close()
    a.selectMap("Host map",repeat('e',64),"standard")
    waitUntil(a,b,b.remoteTitle == "Host map" and a.phase == ppLobby)
    check not a.sendMapData("unsolicited")
    check not a.requestMap()
    check b.requestMap()
    check not b.requestMap()
    waitUntil(a,b,a.mapRequested)
    check not b.sendMapData("wrong direction")
    a.declineMap()
    waitUntil(a,b,not b.transferring)
    check not a.mapRequested
    check b.message.contains("declined")
    check b.requestMap()
    waitUntil(a,b,a.mapRequested)
    check not a.sendMapData("")
    waitUntil(a,b,not b.transferring)
    check b.requestMap()
    waitUntil(a,b,a.mapRequested)
    let content = repeat("\0D\t1\t20\n\xff\rM\t2\tx\n",210001)
    var received:string
    check a.sendMapData(content)
    check not a.mapRequested
    waitUntil(a,b,b.mapProgress > 0)
    check b.transferring and not b.takeMapData(received)
    waitUntil(a,b,b.mapProgress == 1)
    check b.takeMapData(received)
    check not b.takeMapData(received)
    check received == content
    b.selectMap("Downloaded",repeat('e',64),"standard")
    waitUntil(a,b,a.matched and b.matched)

  test "host selection changes invalidate requested and partially downloaded maps":
    let (a,b) = paired()
    defer:
      a.close()
      b.close()
    a.selectMap("First",repeat('a',64),"standard")
    waitUntil(a,b,b.remoteTitle == "First")
    check b.requestMap()
    waitUntil(a,b,a.mapRequested)
    a.selectMap("Second",repeat('b',64),"standard")
    waitUntil(a,b,b.remoteTitle == "Second")
    check not b.transferring and not a.mapRequested
    check not a.sendMapData("out of date")
    check b.requestMap()
    waitUntil(a,b,a.mapRequested)
    check a.sendMapData(repeat('z',3*1024*1024))
    waitUntil(a,b,b.mapProgress > 0)
    a.selectMap("Third",repeat('c',64),"standard")
    waitUntil(a,b,b.remoteTitle == "Third")
    check not b.transferring and not a.transferring
    var file:string
    check not b.takeMapData(file)

  test "guest rejects unsolicited, wrong-revision, oversized and short-chunk offers":
    let fp = repeat('d',64)
    for bad in ["B\t1\t" & fp & "\t40\n", "B\t1\t" & repeat('e',64) & "\t40\n",
                "B\t1\t" & fp & "\t" & $(maxMapBytes+1) & "\n",
                "B\t1\t" & fp & "\t40\nD\t1\t39\n"]:
      let raw = newSocket(buffered=false)
      raw.bindAddr(Port(0),"127.0.0.1")
      raw.listen()
      let b = joinPeer("Guest","127.0.0.1:" & $raw.getLocalAddr()[1].int)
      var server: owned(Socket)
      raw.accept(server)
      raw.close()
      server.send("SYLPHIA/2\tHost\nM\t1\tTest\t" & fp & "\tstandard\n")
      waitUntil(b,b,b.remoteFingerprint == fp)
      if bad != "B\t1\t" & fp & "\t40\n":
        check b.requestMap()
      server.send(bad)
      waitUntil(b,b,b.phase == ppOffline)
      check b.message.contains("invalid")
      check not b.transferring
      server.close()
