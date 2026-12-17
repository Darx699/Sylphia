import std/[json, tables, unittest]
import ../src/standings

suite "Ranked standings":
  test "best fifty, highest first, round once":
    check weightedPp([40,100,20]) == 156
    var best = newSeq[int](50)
    for x in best.mitems: x = 20
    check weightedPp(best) == weightedPp(best & @[10])
    check weightedPp([]) == 0
  test "tied ranks, public fields, renamed players and revoked charts":
    var b: Table[string,JsonNode]
    b["A"] = %*[{"id":"a","pp":100,"name":"old","updated":1},{"id":"b","pp":119,"name":"B"},{"id":"c","pp":50,"name":"C"}]
    b["B"] = %*[{"id":"a","pp":20,"name":"new","updated":2},{"id":"d","pp":0,"name":"D"}]
    var t:Ladder
    t.rebuild(b)
    check t.totalPp("a") == 119
    check t.profile("a"){"maps"}.getInt == 2
    check t.profile("a"){"place"}.getInt == 1
    check t.profile("b"){"place"}.getInt == 1
    check t.profile("c"){"place"}.getInt == 3
    check t.topPlayers("a").len == 3
    check t.topPlayers("a")[0]{"name"}.getStr == "new"
    check not t.topPlayers("a")[0].hasKey("id")
    b.del("B")
    t.rebuild(b)
    check t.profile("a"){"place"}.getInt == 2
    check t.profile("d"){"place"}.getInt == 0
