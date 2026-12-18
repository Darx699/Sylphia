import std/[os, strutils, tempfiles, unittest]
import ../src/sessionstore

suite "Sylphia saved sign-in":
  test "protect a synthetic session, replace it, reject damage and forget it":
    let folder = createTempDir("sylphia-session-","",getAppDir())
    defer: removeDir(folder)
    let first = repeat("a1",32)
    let second = repeat("b2",32)
    let file = folder/sessionName
    check readSession(folder) == ""
    check not saveSession(folder,"invalid")
    when defined(windows):
      require saveSession(folder,first)
      check first notin readFile(file)
      check readSession(folder) == first
      require saveSession(folder,second)
      check readSession(folder) == second
      var damaged = readFile(file)
      damaged[^1] = char(ord(damaged[^1]) xor 1)
      writeFile(file,damaged)
      check readSession(folder) == ""
      writeFile(file,first)
      check readSession(folder) == ""
      writeFile(file,repeat('a',8192))
      check readSession(folder) == ""
    else:
      check not saveSession(folder,first)
    check forgetSession(folder)
    check forgetSession(folder)
    check not fileExists(file)
    check readSession(folder) == ""
