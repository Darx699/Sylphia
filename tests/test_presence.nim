import std/unittest
include ../src/presence

when defined(windows):
  template fakePipe(body: untyped) =
    block:
      let path = r"\\?\pipe\sylphia-presence-test-" & $getCurrentProcessId()
      let server {.inject.} = win.createNamedPipe(newWideCString(path),
        win.PIPE_ACCESS_DUPLEX,win.PIPE_NOWAIT or 8,1,8192,8192,0,nil)
      require server != win.INVALID_HANDLE_VALUE
      defer:
        closePresence()
        discard win.closeHandle(server)
      require rpc.connectPipe(path,sylphiaId,100)
      body

  proc readFake(h:win.Handle):string =
    var n: int32
    if not win.peekNamedPipe(h,nil,0,nil,addr n,nil) or n == 0: return
    result = newString(n)
    var count: int32
    doAssert win.readFile(h,addr result[0],n,addr count,nil) != 0 and n == count

  proc sendFake(h:win.Handle, s:string) =
    var written: int32
    doAssert win.writeFile(h,unsafeAddr s[0],s.len.int32,addr written,nil) != 0 and written == s.len

  const ready = """{"cmd":"DISPATCH","evt":"READY"}"""

  suite "Discord desktop RPC on an isolated test pipe":
    test "fragmented handshake, keepalive, coalescing and clear":
      fakePipe:
        let hello = readFake(server)
        check number(hello,0) == 0
        check number(hello,4) == hello.len-8
        check parseJson(hello[8..^1])["client_id"].getStr() == sylphiaId
        let connected = packet(1,ready)
        sendFake(server,connected[0..<7])
        rpc.service("Playing","Solo",101)
        check not rpc.ready
        sendFake(server,connected[7..^1] & packet(3,"ping"))
        rpc.service("Playing","Solo",102)
        let answer = readFake(server)
        check answer.startsWith(packet(4,"ping"))
        let cmd = parseJson(answer[20..^1])
        check cmd["cmd"].getStr() == "SET_ACTIVITY"
        check cmd["args"]["activity"]["state"].getStr() == "Solo"
        let links = cmd["args"]["activity"]["buttons"]
        check links.len == 2
        check links[0]["url"].getStr() == "https://darx699.itch.io/sylphia"
        check links[1]["url"].getStr() == "https://discord.gg/JWrMKjJszS"
        check cmd["args"]["pid"].getInt() == getCurrentProcessId()
        sendFake(server,packet(1,"""{"cmd":"SET_ACTIVITY","nonce":"1"}"""))
        rpc.service("Playing","Solo",6000)
        check readFake(server) == ""
        rpc.service("Playing","Duel",6001)
        check readFake(server).contains("Duel")
        updatePresence(false,"","")
        check rpc.pipe == 0
        check readFake(server).contains("\"activity\":null")

    test "radio advertises the recording, follows seeks and restores the menu":
      fakePipe:
        discard readFake(server)
        sendFake(server,packet(1,ready))
        rpc.service("Feral","Meganeko",101,true,15_000_000,148_000_000)
        let track = parseJson(readFake(server)[8..^1])["args"]["activity"]
        check track["type"].getInt() == 2
        check track["status_display_type"].getInt() == 2
        check track["details"].getStr() == "Feral"
        check track["state"].getStr() == "Meganeko"
        let start = track["timestamps"]["start"].getBiggestInt()
        check track["timestamps"]["end"].getBiggestInt() == start + 148
        sendFake(server,packet(1,"""{"cmd":"SET_ACTIVITY","nonce":"1"}"""))
        rpc.service("Feral","Meganeko",5000,true,75_000_000,148_000_000)
        let seek = parseJson(readFake(server)[8..^1])["args"]["activity"]
        check seek["timestamps"]["start"].getBiggestInt() < start - 55
        sendFake(server,packet(1,"""{"cmd":"SET_ACTIVITY","nonce":"2"}"""))
        rpc.service("In Main Menu","Selecting a song",9500)
        let menu = parseJson(readFake(server)[8..^1])["args"]["activity"]
        check menu["type"].getInt() == 0
        check not menu["timestamps"].hasKey("end")

    test "invalid frame size and idle handshake use retry delay":
      fakePipe:
        sendFake(server,packet(1,repeat("a",frameLimit+1))[0..<8])
        rpc.service("Playing","Solo",200)
        check rpc.pipe == 0 and rpc.retry == 200+backoff
      fakePipe:
        rpc.service("Playing","Solo",10200)
        check rpc.pipe == 0 and rpc.retry == 10200+backoff

    test "only bounded valid display and JSON data":
      check displayText("  A\nB   ") == "AB"
      let long = displayText(repeat("あ",90))
      check long.len == 126 and long.validateUtf8 == -1
      check not shallow(repeat("[",100) & repeat("]",100))
      check shallow("""{"evt":"[READY]"}""")
