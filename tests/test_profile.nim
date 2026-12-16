import std/[unittest,os,tempfiles,tables,json,math,strutils]
import ../src/[profile,charts,rhythm]
var pref: Profile
include ../src/options

suite "Profiles and personal bests":
  test "new profiles enable the border and a short smart trail":
    let p = fresh()
    check p.valid and p.trail and p.smartTrail and p.border
    check p.trailTime == 0.07 and p.trailDetail == 10 and p.trailAlpha == 0.8
    check p.trailScale and p.trailOpacity and p.trailSize == 1
    check not p.showHit and not p.showMiss and p.uiParallax == 0
    check p.recordReplays and p.replayMode == 1 and p.replayLimit == 0
    check p.uiScale == 1 and not p.showFps and p.discord and not p.tablet

  test "every expanded setting has a reachable value and persists":
    check profileTab == 6 and settingsTabs[profileTab] == "Profiles"
    check rows.len == profileTab and settingsPerPage == 10
    check 22 in rows[4] and settingsTabs[4] == "Cursor"
    check 23 in rows[2] and settingsTabs[2] == "Notes"
    var seen: array[104,int]
    for tab in rows:
      for page in 0 .. ((tab.len-1) div settingsPerPage):
        let start = page * settingsPerPage
        visibleSettings = tab[start ..< min(tab.len, start+settingsPerPage)]
        for i, id in visibleSettings:
          inc seen[id]
          let pos = settingPosition(i)
          check hoveredSetting(pos.x+20, pos.y+25) == id
          check pos.x+settingWidth <= 1280 and pos.y+settingHeight < 574
    check hoveredSetting(0,0) == -1
    for id, count in seen:
      check count == ord(id != 46) # Practice start lives in Mods.
    pref = fresh()
    for id in 31..103:
      check extraName(id).len > 0
      let before = extraValue(id)
      check before.len > 0
      check adjustExtra(id, 1)
      check pref.valid
      if extraValue(id) == before:
        check adjustExtra(id, -1)
      check extraValue(id) != before
      check pref.valid
    check not adjustExtra(104, 1)
    let dir = createTempDir("profile-", "", getAppDir())
    defer: removeDir(dir)
    let path = dir/"save.json"
    let data = SaveData(version: 1, profiles: @[pref, fresh("Other")])
    data.writeData(path)
    check loadData(path) == data

  test "repeated row changes stay within range and values outside bounds are rejected":
    for id in 31..103:
      pref = fresh()
      for step in [1, -1]:
        for i in 0..300:
          discard adjustExtra(id, step)
        check pref.valid
    template invalid(key: untyped, bad: untyped) =
      block:
        var p = fresh()
        p.key = bad
        check not p.valid
    invalid(trailTime, 11)
    invalid(trailDetail, 257)
    invalid(fov, 151)
    invalid(targetFps, -1)
    invalid(practiceMs, 86_400_001)
    invalid(ghostStrength, -0.01)
    invalid(ghostStrength, 1.01)
    invalid(renderScale, NaN)
    invalid(uiScale, 0.74)
    invalid(uiScale, 1.36)
    invalid(absoluteScale, Inf)
    invalid(spinY, -3601)
    invalid(cursorColor, 0x1000000)
    invalid(language, 3)
    invalid(replayMode, 3)
    invalid(replayLimit, 100_001)

  test "upgrading retains explicitly disabled trails and applies only missing defaults":
    let dir = createTempDir("profile-", "", getAppDir())
    defer: removeDir(dir)
    let path = dir/"save.json"
    let data = SaveData(version: 1, profiles: @[fresh("Opt out"), fresh("New fields")])
    data.writeData(path)
    let old = parseFile(path)
    for p in old["profiles"].items:
      for key in ["smartTrail", "border", "trailTime", "showHit", "language", "replayMode",
                  "uiScale", "showFps", "discord", "tablet", "ghostStrength", "adaptiveUi", "replayBadges"]:
        p.delete(key)
    old["profiles"][0]["trail"] = %false
    old["profiles"][1].delete("trail")
    writeFile(path, $old)
    let upgraded = loadData(path)
    check upgraded.profiles.len == 2
    check not upgraded.profiles[0].trail
    check upgraded.profiles[1].trail
    for p in upgraded.profiles:
      check p.smartTrail and p.border and p.trailTime == 0.07 and not p.showHit
      check p.replayMode == 1
      check p.uiScale == 1 and not p.showFps and p.discord and not p.tablet
      check p.ghostStrength == 0.6 and p.adaptiveUi and p.replayBadges

  test "legacy bests retain stars when the note count can be recovered":
    let dir = createTempDir("profile-stars-", "", getAppDir())
    defer: removeDir(dir)
    let path = dir/"save.json"
    var data = SaveData(version: 1, profiles: @[fresh("Stars")])
    let key = bestKey("song", defaultRules())
    var run = newSession(@[Note(x:1,y:1,timeUs:0)])
    run.step(0,1,1)
    check data.profiles[0].updateBest("song",run)
    check data.profiles[0].bests[key].stars == 7
    data.profiles[0].bests["passed"] = Best(hits:9,misses:1,passed:true)
    data.profiles[0].bests["failed"] = Best(hits:1,misses:3,passed:false)
    data.writeData(path)
    let old = parseFile(path)
    for _, entry in old["profiles"][0]["bests"]: entry.delete("stars")
    writeFile(path,$old)
    let upgraded = loadData(path).profiles[0]
    check upgraded.name == "Stars" and upgraded.bests[key].stars == 7
    check upgraded.bests["passed"].stars == 6 and upgraded.bests["failed"].stars == -1

  test "rules and revisions isolated, best cannot regress":
    var p=fresh()
    var s=newSession(@[Note(x:1,y:1,timeUs:0)])
    s.step(0,1,1)
    check p.updateBest("song",s)
    check not p.updateBest("song",s)
    check p.updateBest("other",s)
    var changed=s
    changed.rules.speed=1.5
    check p.updateBest("song",changed)
    check p.bests.len==3
    var poor=newSession(@[Note(x:1,y:1,timeUs:0)])
    poor.step(60000,0,0)
    check not p.updateBest("song",poor)

  test "profile upgrades keep 4x bests while new runs have a separate 16x key":
    let dir = createTempDir("profile-scoring-", "", getAppDir())
    defer: removeDir(dir)
    let path = dir/"save.json"
    var d = SaveData(version: 1, profiles: @[fresh("Old")])
    let newKey = bestKey("song", defaultRules())
    let oldKey = newKey.replace(";scoring:3",";scoring:2")
    check oldKey != newKey
    d.profiles[0].bests[oldKey] = Best(score: 17150,passed:true)
    d.writeData(path)
    let old = parseFile(path)
    old["profiles"][0]["rules"].delete("fourXScoring")
    writeFile(path,$old)
    d = loadData(path)
    check d.profiles[0].rules.scoringVersion == 3 and newKey notin d.profiles[0].bests
    var s = newSession(newSeq[Note](100),d.profiles[0].rules)
    s.step(0,0,0)
    check d.profiles[0].updateBest("song",s)
    d.writeData(path)
    let p = loadData(path).profiles[0]
    check p.bests[oldKey].score == 17150 and p.bests[newKey].score == 28000
    var stale = p
    stale.rules.fourXScoring = true
    check not stale.valid

  test "older saves gain the empty playfield and respect later customisation":
    let dir = createTempDir("profile-", "", getAppDir())
    defer: removeDir(dir)
    let path = dir/"save.json"
    var d = loadData(path)
    d.profiles[0].name = "Custom"
    d.writeData(path)
    let old = parseFile(path)
    let entry = old["profiles"][0]
    entry.delete("mesh")
    entry["rules"].delete("legacyScoring")
    entry["world"] = %0
    for key in ["grid", "trail", "guides"]: entry[key] = %true
    writeFile(path, $old)
    var upgraded = loadData(path)
    let p = upgraded.profiles[0]
    check p.name == "Custom" and p.world == 3 and p.mesh == 0
    check p.trail and not (p.grid or p.guides or p.rules.legacyScoring)
    upgraded.profiles[0].world = 1
    upgraded.profiles[0].mesh = 2
    upgraded.writeData(path)
    check loadData(path) == upgraded

  test "profile backup recovery and favourites":
    let dir=createTempDir("profile-","",getAppDir())
    defer: removeDir(dir)
    let path=dir/"save.json"
    var d=loadData(path)
    d.profiles[0].toggleFavorite("fav")
    d.writeData(path)
    d.profiles[0].toggleFavorite("fav")
    d.writeData(path)
    check loadData(path).profiles[0].favorites.len==0
    for malformed in ["{", "null", """{"profiles":0}""", """{"profiles":[null]}""", """{"profiles":[{"rules":false}]}"""]:
      writeFile(path, malformed)
      check loadData(path).profiles[0].favorites == @["fav"]
