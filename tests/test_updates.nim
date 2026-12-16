import std/unittest
import ../src/updates

suite "itch Windows channel":
  test "compare numerical components":
    check versionNumber("v0.10.1") > versionNumber("0.9.9")
    check newerBuild("{\"latest\":\"99.1.0\"}") == 99001000
  test "offline, unsafe, ambiguous and older responses stay quiet":
    for response in ["", "{}", "[]", "not-json", "{\"latest\":1}", "{\"latest\":\"0.0.1\"}",
                    "{\"latest\":\"1.2.3-beta\"}", "{\"latest\":\"https://example.org\"}",
                    "{\"latest\":\"" & buildVersion & "\"}"]:
      check newerBuild(response) == 0
