## Track browser. The flyouts keep secondary commands within keyboard reach.
var icons: Table[string, Gd]
proc icon(name: string, x, y: float, size = 22.0, c = white) =
  picture(icons[name], x-size/2, y-size/2, size, size, c)

include mods

proc initIcons() =
  for name in ["heart", "liked", "play", "more", "filters", "settings", "search", "queue", "preview", "stop",
      "shuffle", "exit", "help", "rating"]:
    icons[name] = loadResource("res://art/icons/" & name & ".svg")
  icons["logo"] = loadResource("res://art/sylphia.png")
  icons["banner"] = loadResource("res://art/banner.png")
  for item in modIcons:
    icons[item.asset] = loadResource("res://art/icons/" & item.asset & ".svg")

proc rating(x, y, spacing: float, count: int) =
  for i in 0..6:
    let shade = if pref.rainbowHud:
                   cycle(time*2+i.float*0.87).fade(if i < count: 1.0 else: 0.32)
                 elif count == 7: yellow elif i < count: mint else: white.fade(0.18)
    icon("rating", x+i.float*spacing, y, spacing*0.81, shade)
proc iconKey(x, y: float, name, cmd, hint: string, filled = false, active = false, size = 44.0) =
  let over = hot(x-size/2, y-size/2, size, size, cmd)
  if over: hoverHint = tr(hint)
  if over or filled or active:
    glass(x-size/2, y-size/2, size, size, white.fade(if over: 0.19 else: 0.085), size.int div 2,
        if filled: 14 else: 0)
  icon(name, x, y, if filled: 22.0 else: 21.0, if active: mint elif over or filled: white else: dim)

proc heading(title, sub: string) =
  label(60, 158, title, 40, white, heavy)
  rawLabel(61, 190, if page == results: sub else: tr(sub), 17, dim, regular, 1140)
proc nav() =
  icon("logo", 80, 59, 44,rgb(0xffffff))
  label(112, 68, "Sylphia", 28, white, heavy)
  glass(442, 34, 396, 50, white.fade(0.078), 25, 11)
  for i, s in ["Library", "Duel", "Replays"]:
    let x = 447.0+i.float*129
    let cmd = ["library", "duel", "tapes"][i]
    let over = hot(x, 39, 128, 40, cmd)
    let active = i == page.ord
    if active or over: glass(x, 39, 128, 40, white.fade(if active: 0.16 else: 0.09), 20, 0)
    center(x, 65, 128, s, 16, if active or over: white else: dim, if active: heavy else: regular)
    if i == 1 and connected: disc(x+94, 59, 3, mint)
  iconKey(1053, 59, "help", "help", "How to play")
  iconKey(1108, 59, "settings", "config", "Settings", false, page == configPage)
  let over = hot(1142, 37, 44, 44, "profile")
  if over: hoverHint = pref.name.short(15)
  glass(1144, 39, 40, 40, white.fade(if over: 0.2 else: 0.1), 20, 18)
  rawCenter(1144, 65, 40, pref.name.runeSubStr(0, 1).toUpperAscii, 16)
  iconKey(1220, 59, "exit", "quit", "Quit")

proc field(x, y, w: float, text, placeholder, cmd: string, active: bool) =
  let over = hot(x, y, w, 46, cmd)
  glass(x, y, w, 46, navy.fade(0.26), 15, if active: 48 elif over: 21 else: 9)
  var s = text
  if active and int(time*2) mod 2 == 0: s.add "|"
  let indent = if cmd == "search": 46.0 else: 16.0
  if cmd == "search": icon("search", x+23, y+23, 18, dim)
  rawLabel(x+indent, y+29, if text.len == 0 and not active: tr(placeholder) else: s, 16,
    if text.len == 0: dim else: white, regular, w-indent-12)

proc libraryScreen() =
  let count = matchesIdx.len
  let h = if count <= 3: 421.0 else: 507.0
  let top = 373-h/2
  let left = 76.0
  let w = 447.0
  glass(left, top, w, h, white.fade(0.068), 30, 15)
  label(left+27, top+51, "Songs", 28, white, heavy)
  label(left+116, top+49, $count, 16, dim)
  iconKey(left+w-86, top+41, "shuffle", "random", "Random song")
  iconKey(left+w-37, top+41, "more", "options", "More options")
  field(left+21, top+76, 349, query, "Search", "search", edit == searchField)
  iconKey(left+w-47, top+99, "filters", "filters", "Filters", false, onlyFav or filterDiff >= 0 or sortBy != 0)
  for i in scroll..<min(count, scroll+4):
    let id = matchesIdx[i]
    let s = songs[id]
    let y = top+140+float(i-scroll)*86
    let on = selected == id
    let over = hot(left+15, y, w-30, 79, "choose:" & $id)
    if on or over: glass(left+15, y, w-30, 79, white.fade(if on: 0.146 else: 0.073), 18, if on: 8 else: 0)
    picture(s.trackCover, left+28, y+12, 55, 55)
    rawLabel(left+101, y+35, s.mainTitle.short(24), 19, white, heavy, 244)
    rawLabel(left+101, y+58, s.artist.short(27), 15, dim, regular, 238)
    right(left+w-86, y+46, 50, stamp(s.durationUs), 15, if on: white else: dim, regular)
    if s.fingerprint in pref.favorites: icon("liked", left+w-101, y+40, 14, mint)
  if count > 4:
    let sh = 312.0*4/count.float
    glass(left+w-9, top+151+(312-sh)*scroll.float/(count-4).float, 3, sh, white.fade(0.32), 1, 0)
  if count == 0:
    center(left, top+221, w, "No matching charts", 22, white)
    button(left+97, top+265, w-194, 45, "Reset filters", "clear")
  if queue.len > 0:
    button(left, top+h+16, 306, 47, "Play queue   ·   " & $queue.len, "playqueue", false, not connected)
    button(left+319, top+h+16, 128, 47, "Clear", "clearqueue")
  if count > 0:
    let s = current
    let pb = pref.bests.getOrDefault(bestKey(s.fingerprint, pref.rules))
    let x = 577.0
    rawCenter(x, 455, 624, s.mainTitle.short(32), if s.mainTitle.runeLen < 20: 50 else: 31, white)
    rawCenter(x, 491, 624, s.artist.short(40), 21, white.fade(0.86), regular)
    var meta = tr(s.diffName) & "    ·    " & $s.noteCount & tr(" notes") & "    ·    " & s.creator.short(21)
    if pref.rules.speed != 1: meta.add "    ·    " & pref.rules.speed.fmt(2) & "x"
    if pref.rules.noFail: meta.add "    ·    " & tr("No fail")
    rawCenter(x, 527, 624, meta, 16, dim, regular)
    let y = 591.0
    if not connected: iconKey(678, y, if previewing: "stop" else: "preview", "preview",
        if previewing: "Stop" else: "Preview   P", true, previewing, 54)
    let liked = s.fingerprint in pref.favorites
    iconKey(746, y, if liked: "liked" else: "heart", "favorite", if liked: "Unlike   F" else: "Like   F",
        true, liked, 54)
    let over = hot(790, y-29, 201, 58, "play")
    glass(790, y-29, 201, 58, if over: mint else: white, 29, 0)
    if connected: center(790, y+7, 201, "Return to duel", 18, navy)
    else:
      icon("play", 860, y, 20, navy)
      label(882, y+7, "Play", 20, navy, heavy)
    if not connected: iconKey(1034, y, "queue", "queue", "Add to queue   Q", true, false, 54)
    let activeMods = pref.rules != defaultRules() or pref.noPause
    let overMods = hot(1075,y-27,78,54,"mods")
    if overMods: hoverHint = tr("Mods") & "   ·   " & pref.rules.speed.fmt(2) & "×   M"
    glass(1075,y-27,78,54,if activeMods: mint.fade(0.18) elif overMods: white.fade(0.18) else: white.fade(0.08),26,14)
    center(1075,y+6,78,"Mods",16,if activeMods: mint else: white)
    if pb.hits+pb.misses > 0:
      center(x, 664, 624, (if pb.passed: "Best" else: "Best attempt") & "    " & points(pb.score) &
          "    ·    " & pb.grade, 15, dim, regular)

proc drawPopover() =
  if popover=="palette":
    pickerPopup()
    return
  if popover=="mods":
    modsPopup()
    return
  targets.setLen(0)
  discard hot(0, 0, 1280, 720, "dismiss")
  let filters = popover == "filters"
  let x = 284.0
  let top = if matchesIdx.len <= 3: 162.5 else: 119.5
  let y = top+(if filters: 124.0 else: 69.0)
  let count = 5
  glass(x, y, 218, 24+44*count.float, rgb(0x171d2c, 0.985), 20, 19)
  for i in 0..<count:
    let cmd = if filters: ["favFirst", "sort", "filter", "favOnly", "clear"][i] else: ["import", "folder", "refresh", "catalog",
        "help"][i]
    let title = case cmd
      of "import": "Import songs"
      of "folder": "Open maps folder"
      of "refresh": (if scanning: "Scanning…" else: "Refresh library")
      of "catalog": "Discover songs"
      of "help": "How to play"
      of "favFirst": (if sortBy == 5: "Favourites first   ✓" else: "Favourites first")
      of "sort": (if sortBy==5: tr("Sort") & "   ·   " & tr("Favourites first") else: "Sort   ·   " & ["Default", "Title", "Level", "Mapper", "Length"][sortBy])
      of "filter": (if filterDiff < 0: "All levels" else: "Level   ·   " & diffName(Song(
          difficulty: filterDiff)))
      of "favOnly": (if onlyFav: "Liked only   ·   On" else: "Liked only   ·   Off")
      else: "Reset filters"
    let by = y+12+i.float*44
    if hot(x+10, by, 198, 44, cmd): glass(x+10, by, 198, 44, white.fade(0.11), 12, 0)
    label(x+23, by+28, title, 16, white, regular, 175)
