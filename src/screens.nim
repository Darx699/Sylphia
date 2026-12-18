## Track browser. The flyouts keep secondary commands within keyboard reach.
var icons: Table[string, Gd]
proc icon(name: string, x, y: float, size = 22.0, c = white) =
  picture(icons[name], x-size/2, y-size/2, size, size, c)

proc dismissOutside()
include mods

proc initIcons() =
  for name in ["heart", "liked", "play", "more", "filters", "settings", "search", "queue", "preview", "stop",
      "shuffle", "exit", "help", "rating", "broadcast", "skip-back", "skip-forward", "pause", "logo"]:
    icons[name] = loadResource("res://art/icons/" & name & ".svg")
  icons["banner"] = loadResource("res://art/banner.png")
  initModAtlas()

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
proc profileLabel():string =
  when defined(rankedPreview):
    if rankSession != "": return rankUsername
  pref.name

proc profilePortrait(x,y,size:float,over=false) =
  glass(x,y,size,size,white.fade(if over: 0.2 else: 0.1),int(size/2),18)
  when defined(rankedPreview):
    if rankSession != "" and drawAvatar(x,y,size): return
  rawCenter(x,y+size*0.65,size,profileLabel().runeSubStr(0,1).toUpperAscii,int(size*0.4))

proc nav() =
  let y = 59.0-libraryLift()
  icon("logo", 80, y, 44,rgb(0xffffff))
  label(112, y+9, "Sylphia", 28, white, heavy)
  const sections = [(libraryPage,"Library","library"), (catalogPage,"Discover","catalog"),
                    (duelPage,"Online","duel"), (tapesPage,"Replays","tapes")]
  const navLeft = 284.0
  const tabWidth = 136.0
  const gap = 10.0
  glass(navLeft, y-25, 10+tabWidth*sections.len.float+gap*(sections.len-1).float, 50, white.fade(0.078), 25, 11)
  for i, section in sections:
    let x = navLeft+5+i.float*(tabWidth+gap)
    let online = section[0] == duelPage
    let cmd = if defined(rankedPreview) and online and not connected: "rank" else: section[2]
    let over = hot(x, y-20, tabWidth, 40, cmd)
    let active = page == section[0] or (online and page == rankPage)
    if active or over: glass(x, y-20, tabWidth, 40, white.fade(if active: 0.16 else: 0.09), 20, 0)
    center(x+12, y+6, tabWidth-24, section[1], 16, if active or over: white else: dim, if active: heavy else: regular)
    if online and connected: disc(x+tabWidth-12, y, 3, mint)
  if not connected and (radio or matchesIdx.len > 0):
    let active = radio and not radioPaused
    let overRadio = hot(892,y-22,122,44,"radio")
    let ink = if active: mint elif overRadio or radio: white else: dim
    glass(892,y-22,122,44,ink.fade(if overRadio: 0.18 elif radio: 0.12 else: 0.06),22,10)
    icon("broadcast",918,y,22,ink)
    label(938,y+6,"Radio",16,ink,heavy,50)
    if active: disc(994,y,3,mint)
  iconKey(1053, y, "help", "help", "How to play")
  iconKey(1108, y, "settings", "config", "Settings", false, page == configPage)
  let over = hot(1142, y-22, 44, 44, if defined(rankedPreview): "accountMenu" else: "profile")
  if over: hoverHint = profileLabel().short(15)
  profilePortrait(1144,y-20,40,over)
  when defined(rankedPreview):
    if rankSession != "":
      disc(1179,y+15,6,navy)
      disc(1179,y+15,4,mint)
  iconKey(1220, y, "exit", "quit", "Quit")

proc field(x, y, w: float, text, placeholder, cmd: string, active: bool) =
  let over = hot(x, y, w, 46, cmd)
  pickerField(x,y,w,active,over)
  var s = text
  if active and int(time*2) mod 2 == 0: s.add "|"
  let indent = if cmd == "search": 46.0 else: 16.0
  if cmd == "search": icon("search", x+23, y+23, 18, dim)
  rawLabel(x+indent, y+29, if text.len == 0 and not active: tr(placeholder) else: s, 16,
    if text.len == 0: dim else: white, regular, w-indent-12)

proc libraryHeight(): float =
  let rows = clamp(matchesIdx.len,3,libraryRows())
  163.0 + rows.float*86

proc libraryRanked(s:Song):bool =
  when defined(rankedPreview):
    result = isApproved(s.rankedFingerprint)

proc libraryScreen() =
  if songs.len == 0:
    glass(265,164,750,404,navy.fade(0.68),32,18)
    icon("logo",640,242,74,mint)
    center(300,338,680,if scanning: "Reading your library…" else: "Add your first song",36,white)
    center(308,384,664,"Drop a map here, import a library or browse Discover.",18,dim,regular)
    if connected:
      button(472,439,336,56,"Return to duel","duel",true)
    else:
      button(365,439,267,56,"Import songs","import",true)
      button(648,439,267,56,"Discover","catalog")
    return
  let count = matchesIdx.len
  let rows = libraryRows()
  let h = libraryHeight()
  let top = 373-h/2
  let left = 76.0
  let w = 447.0
  pickerPanel(left,top,w,h)
  label(left+27, top+51, "Songs", 28, white, heavy)
  label(left+116, top+49, $count, 16, dim)
  iconKey(left+w-86, top+41, "shuffle", "random", "Random song")
  iconKey(left+w-37, top+41, "more", "options", "More options")
  field(left+21, top+76, 349, query, "Search", "search", edit == searchField)
  iconKey(left+w-47, top+99, "filters", "filters", "Filters", false, onlyFav or onlyRanked or filterDiff >= 0 or sortBy != 0)
  for i in scroll..<min(count, scroll+rows):
    let id = matchesIdx[i]
    let s = songs[id]
    let y = top+140+float(i-scroll)*86
    let on = selected == id
    let over = hot(left+15, y, w-30, 79, "choose:" & $id)
    pickerSelection(left+15,y,w-30,79,on,over)
    roundedCover(s.trackCover, left+28, y+12, 55)
    rawLabel(left+101, y+35, s.mainTitle.short(24), 19, white, heavy, 244)
    rawLabel(left+101, y+58, s.artist.short(27), 15, dim, regular, 238)
    let ranked = libraryRanked(s)
    let infoY = if ranked: y+31 else: y+46
    right(left+w-86, infoY, 50, stamp(s.durationUs,pref.rules.speed), 15, if on: white else: dim, regular)
    if s.fingerprint in pref.favorites: icon("liked", left+w-101, infoY-6, 14, mint)
    if ranked:
      glass(left+w-99,y+42,68,22,mint.fade(0.12),11,0)
      center(left+w-94,y+58,58,"Ranked",13,mint,heavy)
  if count > rows:
    let track = h - 195
    let sh = max(18.0, track*rows.float/count.float)
    glass(left+w-9, top+151+(track-sh)*scroll.float/(count-rows).float, 3, sh, white.fade(0.32), 1, 0)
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
    let ranked = not connected and libraryRanked(s)
    let spread = if ranked: 54.0 else: 0.0
    if not connected:
      let active = if radio: radioSong.fingerprint == s.fingerprint and not radioPaused else: previewing
      iconKey(678-spread,y,if not active: "preview" elif radio: "pause" else: "stop","preview",
          if not active: "Preview   P" elif radio: "Pause" else: "Stop",true,active,54)
    let liked = s.fingerprint in pref.favorites
    iconKey(746-spread, y, if liked: "liked" else: "heart", "favorite", if liked: "Unlike   F" else: "Like   F",
        true, liked, 54)
    if ranked:
      let automatic = autoRanked()
      pickerButton(734,y-29,118,58,if automatic: "Local" else: "Play",if automatic: "localPlay" else: "play")
      let over = hot(864,y-29,180,58,if automatic: "play" else: "rankSolo")
      glass(864,y-29,180,58,if over: white else: mint,29,0)
      icon("rating",891,y,19,navy)
      center(909,y+6,119,if automatic: "Play  ·  PP" else: "Play ranked",18,navy)
      if over:
        hoverHint = tr(if automatic: "Earn PP   ·   Enter" elif rankSession == "": "Sign in to rank" else: "Full map  ·  Mods on")
    else:
      let over = hot(790, y-29, 201, 58, "play")
      glass(790, y-29, 201, 58, if over: mint else: white, 29, 0)
      if connected: center(790, y+7, 201, "Return to duel", 18, navy)
      else:
        icon("play", 860, y, 20, navy)
        label(882, y+7, "Play", 20, navy, heavy)
    if not connected: iconKey(1034+spread, y, "queue", "queue", "Add to queue   Q", true, false, 54)
    let activeMods = pref.rules != defaultRules() or pref.noPause or pref.practiceMs > 0
    let overMods = hot(1075+spread,y-27,78,54,"mods")
    if overMods: hoverHint = tr("Mods") & "   ·   " & pref.rules.speed.fmt(2) & "×   M"
    glass(1075+spread,y-27,78,54,if activeMods: mint.fade(0.18) elif overMods: white.fade(0.18) else: white.fade(0.08),26,14)
    center(1075+spread,y+6,78,"Mods",16,if activeMods: mint else: white)
    if pb.hits+pb.misses > 0:
      if pb.stars >= 0: rating(844, 643, 15, pb.stars)
      center(x, 668, 624, (if pb.passed: "Best" else: "Best attempt") & "    " & points(pb.score) &
          "    ·    " & pb.grade, 15, dim, regular)

proc dismissOutside() =
  targets.setLen(0)
  let w = viewW/menuScale
  let h = viewH/menuScale
  discard hot(640-w/2,360-h/2,w,h,"dismiss")

proc radioPopup() =
  dismissOutside()
  let y = 96.0-libraryLift()
  glass(618,y,396,230,navy.fade(0.90),30,0)
  pickerPanel(618,y,396,230)
  glass(638,y+18,68,68,white.fade(0.13),14,9)
  roundedCover(radioSong.trackCover,642,y+22,60)
  rawLabel(718,y+45,radioTitle.short(29),19,white,heavy,263)
  rawLabel(718,y+70,radioArtist.short(32),15,dim,regular,263)
  let pos = musicPosition()
  let duration = if previewing: audioLengthUs else: 0'i64
  let progress = clamp(pos/max(duration,1'i64),0.0,1.0)*348
  let seeking = hot(642,y+91,348,22,"radioSeek")
  glass(642,y+100,348,4,white.fade(0.18),2,0)
  if progress > 1: glass(642,y+100,progress,4,mint,2,0)
  if seeking: disc(642+progress,y+102,5,mint)
  rawLabel(642,y+128,stamp(pos),14,dim)
  rawCenter(936,y+128,60,stamp(duration),14,dim,regular)
  hoverHint = ""
  glass(636,y+141,360,62,white.fade(0.055),31,9)
  iconKey(666,y+172,"shuffle","radioShuffle","Shuffle",false,radioShuffle)
  iconKey(741,y+172,"skip-back","radioPrev","Previous")
  iconKey(816,y+172,if radioPaused: "play" else: "pause","radioPause",
    if radioPaused: "Resume" else: "Pause",true,true,54)
  iconKey(891,y+172,"skip-forward","radioNext","Next")
  iconKey(966,y+172,"stop","radioStop","Stop")
  if hoverHint != "": rawCenter(688,y+218,256,hoverHint,14,mint,regular)

proc drawPopover() =
  if popover == "accountMenu":
    dismissOutside()
    let y = 96.0-libraryLift()
    let signed = rankSession != ""
    let h = if signed: 308.0 else: 202.0
    glass(866,y,348,h,navy.fade(0.93),30,0)
    pickerPanel(866,y,348,h)
    profilePortrait(890,y+21,48)
    rawLabel(953,y+41,profileLabel().short(18),19,white,heavy,235)
    label(953,y+63,if signed: "Online" else: "Local profile",15,if signed: mint else: dim)
    pickerButton(889,y+88,302,43,if signed: "Manage account" else: "Sign in with Discord","rankSignin",true,not connected)
    if signed:
      pickerButton(889,y+141,302,43,"Change display name","accountName",false,not connected)
      pickerButton(889,y+194,302,43,"Upload picture","avatarPick",false,not connected)
    pickerButton(889,y+h-61,302,42,"Local profiles","profile")
    return
  if popover == "update":
    dismissOutside()
    box(-2000,-1200,5280,3120,rgb(0x02030a,0.62))
    glass(394,240,492,240,rgb(0x111726,0.97),29,18)
    icon("logo",449,300,42,mint)
    label(487,308,modText("Update available","Mise à jour disponible","Actualización disponible"),26,white,heavy,356)
    rawLabel(431,360,"Sylphia   " & buildVersion & "    →    " & updateTag,19,dim)
    button(431,398,163,48,modText("Later","Plus tard","Más tarde"),"dismiss")
    button(609,398,239,48,modText("Open itch.io","Ouvrir itch.io","Abrir itch.io"),"downloadUpdate",true)
    return
  if popover=="radio":
    radioPopup()
    return
  if popover=="palette":
    pickerPopup()
    return
  if popover=="mods":
    modsPopup()
    return
  dismissOutside()
  let filters = popover == "filters"
  let x = 284.0
  let top = 373-libraryHeight()/2
  let y = top+(if filters: 124.0 else: 69.0)
  let count = if filters and defined(rankedPreview): 6 else: 5
  glass(x, y, 218, 24+44*count.float, rgb(0x171d2c, 0.985), 20, 19)
  for i in 0..<count:
    let cmd = if filters and i == count-1: "clear"
      elif filters: ["favFirst", "sort", "filter", "favOnly", "rankedOnly"][i] else: ["import", "folder", "refresh", "openFolder",
        "help"][i]
    let title = case cmd
      of "import": "Import songs"
      of "folder": "Open maps folder"
      of "refresh": (if scanning: "Scanning…" else: "Refresh library")
      of "openFolder": "Open user folder"
      of "help": "How to play"
      of "favFirst": (if sortBy == 5: "Favourites first   ✓" else: "Favourites first")
      of "sort": (if sortBy==5: tr("Sort") & "   ·   " & tr("Favourites first") else: "Sort   ·   " & ["Default", "Title", "Level", "Mapper", "Length"][sortBy])
      of "filter": (if filterDiff < 0: "All levels" else: "Level   ·   " & diffName(Song(
          difficulty: filterDiff)))
      of "favOnly": (if onlyFav: "Liked only   ·   On" else: "Liked only   ·   Off")
      of "rankedOnly": modText("Ranked only","Classés uniquement","Solo clasificadas") & (if onlyRanked: "   ✓" else: "")
      else: "Reset filters"
    let by = y+12+i.float*44
    if hot(x+10, by, 198, 44, cmd): glass(x+10, by, 198, 44, white.fade(0.11), 12, 0)
    label(x+23, by+28, title, 16, white, regular, 175)
