proc rankedMapCount(n:int):string =
  if n == 1: "1 map" else: $n & " maps"

proc rankBoard(x,y,w:float) =
  let board = rankData{"board"}
  if board == nil or board.len == 0:
    label(x,y,"No verified scores yet",17,dim)
    return
  var i = 0
  var place = 0
  for row in board:
    let base = y+i.float*33
    if i == 0 or row{"pp"} != board[i-1]{"pp"} or row{"score"} != board[i-1]{"score"}:
      place = i+1
    inc i
    label(x,base,$place,16,dim)
    rawLabel(x+32,base,row{"name"}.getStr.short(16),17,white,heavy,w-200)
    right(x+w-178,base,91,points(row{"score"}.getInt),15,dim)
    right(x+w-86,base,86,$row{"pp"}.getInt & " pp",17,mint,heavy)

proc rankResults() =
  pickerPanel(778,231,440,344)
  label(811,276,"RANKED",16,mint,heavy)
  if rankVerified:
    let gain = rankData{"gain"}.getInt
    label(811,325,$rankData{"pp"}.getInt & " pp   ·   Verified",24,white,heavy)
    right(1040,324,145,if gain > 0: "+" & $gain & " overall" else: "Best held",15,dim)
  else:
    rawLabel(811,327,rankMessage,18,white,heavy,375)
  let players = rankData{"players"}
  if players.len > 1:
    pickerButton(1002,248,184,39,if rankResultPage == 0: "Room scores" else: "Leaderboard","rankResults")
  if rankResultPage == 0 or players.len <= 1:
    label(811,364,"BEST PERFORMANCES",14,dim,heavy)
    rankBoard(811,403,371)
  else:
    var i = 0
    for p in players:
      let y = 365+i.float*25
      rawLabel(811,y,p{"name"}.getStr.short(16),16,if p{"self"}.getBool: mint else: white,heavy,183)
      if p{"done"}.getBool:
        right(996,y,99,points(p{"score"}.getInt),15,dim)
        right(1096,y,90,$p{"pp"}.getInt & " pp",16,mint,heavy)
      else: right(996,y,190,if p{"returned"}.getBool: "No score" else: "No result yet",15,dim)
      inc i

proc rankPager(count,stride:int,busy:bool) =
  if count <= stride: return
  pickerButton(91,534,120,42,"Previous","rankRooms:-" & $stride,false,not busy and roomOffset>0)
  center(250,561,268,$(roomOffset+1) & " – " & $min(count,roomOffset+stride) & "   /   " & $count,15,dim)
  pickerButton(556,534,120,42,"Next","rankRooms:" & $stride,false,not busy and roomOffset+stride<count)

proc browseRanked(busy:bool) =
  if rankChoosing:
    label(92,173,"Choose a room map",22,white,heavy)
    pickerButton(509,141,167,46,"Back to room","rankChoose")
  else:
    glass(86,142,594,48,white.fade(0.078),24,11)
    for i,s in ["Rooms","Ranked maps","Standings"]:
      let x = 91+i.float*195
      let over = not busy and hot(x,147,193,38,"rankTab:" & $i)
      if i == rankTab or over: glass(x,147,193,38,white.fade(if i==rankTab: 0.16 else: 0.08),19,0)
      center(x,172,193,s,16,if i==rankTab or over: white else: dim,if i==rankTab: heavy else: regular)
  case rankTab
  of 0:
    let rooms = rankData["rooms"]
    field(91,209,272,rankInvite,"Room code","rankCode",edit == roomCodeField)
    pickerButton(375,209,130,46,"Join","rankInvite",false,not busy and rankInvite.len==6)
    pickerButton(518,209,158,46,"Refresh","rankRefresh",false,not busy)
    if rooms.len == 0:
      center(91,361,585,"No open rooms",24,white,heavy)
      center(91,399,585,"Choose a ranked map to host, or join by code.",18,dim,regular)
    for i in roomOffset..<min(rooms.len,roomOffset+3):
      let y = 276+(i-roomOffset).float*83
      let room = rooms[i]
      glass(87,y,593,73,white.fade(0.05),17)
      rawLabel(105,y+30,room{"title"}.getStr.short(40),18,white,heavy,420)
      let host = if room{"size"}.getInt == 0: "Empty   ·   Join as host" else: room{"host"}.getStr.short(16)
      rawLabel(105,y+55,host & "    ·    " & $room{"size"}.getInt & " / 8    ·    " &
        room{"speed"}.getFloat(1).fmt(2) & "×",15,dim,regular,410)
      pickerButton(537,y+13,128,46,"Join","rankJoin:" & $i,false,not busy)
    rankPager(rooms.len,3,busy)
  of 1:
    field(91,201,468,rankSearch,"Find a ranked map","rankFind",edit == onlineSearchField)
    pickerButton(569,201,107,46,"Reset","rankClearFind",false,rankSearch.len > 0 or rankAvailability+rankDifficulty+rankSort != 0)
    pickerButton(91,255,177,37,availabilityLabels[rankAvailability] & "   ›","rankAvailability")
    pickerButton(277,255,191,37,difficultyLabels[rankDifficulty] & "   ›","rankDifficulty")
    pickerButton(477,255,199,37,rankSortLabels[rankSort] & "   ›","rankSort")
    if rankVisible.len == 0: center(91,406,585,"No matching ranked maps",20,dim)
    for pos in roomOffset..<min(rankVisible.len,roomOffset+4):
      let i = rankVisible[pos]
      let m = rankCatalogue[i]
      let y = 301+(pos-roomOffset).float*56
      let fp = m{"fp"}.getStr
      let over = not busy and hot(87,y,593,52,"rankPick:" & $i)
      pickerSelection(87,y,593,52,rankFp == fp,over)
      rawLabel(105,y+32,m{"title"}.getStr.short(38),17,white,heavy,344)
      let owned = fp in rankLocalFiles
      if m.hasKey("basePP"):
        right(453,y+32,77,$m["basePP"].getInt & " pp",15,white)
      right(532,y+32,130,if owned: "Installed" elif m{"download"}.getBool or fromDiscover(fp): "Downloadable" else: "Local copy only",
        15,if owned: mint else: dim)
    rankPager(rankVisible.len,4,busy)
  else:
    let leaders = rankData["leaders"]
    if leaders.len == 0: center(91,385,585,"No verified players yet",22,white)
    for i in 0..<leaders.len:
      let p = leaders[i]
      let y = 211+i.float*41
      let mine = p{"self"}.getBool
      if mine: glass(88,y,592,40,mint.fade(0.09),15,0)
      label(104,y+27,"#" & $p{"place"}.getInt,16,dim)
      rawLabel(159,y+27,p{"name"}.getStr.short(16),17,if mine: mint else: white,heavy,258)
      right(413,y+27,98,rankedMapCount(p{"maps"}.getInt),15,dim)
      right(523,y+27,142,points(p{"pp"}.getInt) & " pp",18,mint,heavy)
    label(101,570,"Best 50 maps   ·   Each successive map counts 95% as much.",15,dim)

proc roomPlayers(live:bool) =
  label(92,173,if rankData{"private"}.getBool: "Private room" else: "Open room",24,white,heavy)
  pickerButton(446,141,230,46,"Copy code   " & rankCode.toUpperAscii,"rankCopy")
  var i = 0
  for p in rankData["players"]:
    let y = 204+i.float*46
    let mine = p{"self"}.getBool
    if mine: glass(88,y,592,43,white.fade(0.07),16,0)
    if not drawPlayerAvatar(p{"avatar"}.getStr,104,y+6,32):
      disc(120,y+22,16,white.fade(0.10))
      rawCenter(104,y+27,32,p{"name"}.getStr.runeSubStr(0,1).toUpperAscii,14,white,heavy)
    rawLabel(150,y+29,p{"name"}.getStr.short(16),18,if mine: mint else: white,heavy,264)
    if i == 0: label(424,y+29,"Host",15,dim)
    let status = if p{"departed"}.getBool: "Left"
                 elif p{"returned"}.getBool: "In room" elif p{"done"}.getBool: "Results"
                 elif live: (if rankData{"leftMs"}.getInt>0: "Starting" else: "Playing")
                 elif p{"ready"}.getBool: "Ready" else: "Waiting"
    right(482,y+29,178,status,16,if status in ["Ready","In room"]: mint else: dim)
    inc i

proc rankScreen() =
  let inside = rankCode.len > 0
  let busy = rankBusy()
  let live = rankData{"live"}.getBool
  let hasList = rankData.hasKey("maps")
  let owner = rankData{"owner"}.getBool
  icon("logo",80,59,44,white)
  label(115,68,"Online",28,white,heavy)
  if hasList or inside:
    let profile = rankData{"profile"}
    let place = profile{"place"}.getInt
    let display = if rankSession != "": rankUsername else: pref.name
    profilePortrait(372,41,36)
    rawLabel(421,66,display.short(16),18,white,heavy,154)
    label(588,66,if place == 0: "Unranked" else: "#" & $place,18,mint,heavy)
    label(712,66,points(profile{"pp"}.getInt) & " pp",18,white,heavy)
    label(865,66,rankedMapCount(profile{"maps"}.getInt),16,dim)
  if hasList and not inside:
    pickerButton(966,36,119,46,"Account","rankAccount",false,not busy)
    pickerButton(1096,36,122,46,"Library","back")
  else:
    pickerButton(1044,36,174,46,if inside: "Leave room" else: "Library","back")
  pickerPanel(60,119,650,477)
  pickerPanel(730,119,488,477)
  if rankSoloMode:
    label(92,185,"Ranked play",28,white,heavy)
    label(92,231,rankRuleLabel(rankRules),18,mint)
    label(92,305,if busy: "Getting your run ticket…" else: "Ready to retry",18,dim)
    pickerButton(92,390,220,48,"Retry","rankSolo",true,not busy)
    pickerButton(326,390,192,48,"Library","back")
  elif rankChoosing: browseRanked(busy)
  elif inside: roomPlayers(live)
  elif hasList: browseRanked(busy)
  elif rankProof != "":
    label(92,175,"Finish Discord sign-in",27,white,heavy)
    label(92,223,"Authorize Sylphia in your browser, then paste the code.",17,dim)
    field(92,254,580,rankPin,"12-character code","rankPair",edit == discordCodeField)
    pickerButton(92,323,193,49,"Sign in","rankRedeem",true,not busy and rankPin.len == 12)
    pickerButton(299,323,159,49,"Cancel","rankCancel",false,not busy)
    label(92,440,"Use Ctrl + V to paste. The code lasts two minutes.",17,dim)
    label(92,475,"Never send the code to another person.",17,mint,heavy)
  elif rankSession != "":
    profilePortrait(92,157,72)
    rawLabel(185,187,rankUsername.short(24),25,white,heavy,410)
    label(185,216,"Signed in with Discord",16,mint)
    pickerButton(92,256,207,46,"Upload picture","rankAvatar",false,not busy)
    if myAvatar.kind != 0:
      pickerButton(311,256,153,46,"Remove","rankRemoveAvatar",false,not busy)
    label(92,352,"Display name",16,dim)
    field(92,368,384,rankNameEntry,"Up to 16 characters","rankName",edit == onlineNameField)
    pickerButton(490,368,178,46,"Save name","rankSaveName",false,not busy and rankNameEntry.strip.len > 0)
    pickerButton(92,504,242,52,"Browse rooms","rankBrowse",true,not busy)
    pickerButton(507,504,161,52,"Sign out","rankSignOut",false,not busy)
  elif rankCustom or "--verify" in args:
    label(92,175,"Custom server",27,white,heavy)
    label(92,221,"Use a trusted HTTPS server or http://127.0.0.1:38472",17,dim)
    field(92,244,580,rankAddress,"Server address","rankAddress",edit == rankedServerField)
    pickerButton(92,310,199,50,"Connect","rankRefresh",true,not busy)
    pickerButton(310,310,205,50,"Copy player ID","rankPlayerId",false,not busy)
    label(92,423,"Connecting sends your name and a server-specific key.",17,dim)
    pickerButton(92,505,223,46,"Back to Online","rankCustom",false,not busy)
  else:
    label(92,185,"Play online",30,white,heavy)
    label(92,231,"Sign in to browse rooms and earn performance points.",18,dim)
    pickerButton(92,278,294,54,"Sign in with Discord","rankDiscord",true,not busy)
    label(92,389,"Sylphia receives your Discord ID and username.",17,dim)
    label(92,423,"Completed ranked plays share cursor input for verification.",17,dim)
    pickerButton(92,505,223,46,"Custom server","rankCustom",false,not busy)
  let index = rankLocal(rankFp)
  let item = mapIndex(rankFp)
  let owned = index >= 0 and item >= 0
  let offered = item >= 0 and (rankCatalogue[item]{"download"}.getBool or fromDiscover(rankFp))
  label(761,166,if inside: "ROOM MAP" elif hasList: "APPROVED MAP" else: "LIBRARY SELECTION",15,mint,heavy)
  let title = if index >= 0: songs[index].mainTitle elif item >= 0: rankCatalogue[item]{"title"}.getStr else: "No map selected"
  rawLabel(761,211,title.short(36),25,white,heavy,425)
  if rankSoloMode:
    label(761,277,"Ranked solo",22,white,heavy)
    label(761,318,"Full song   ·   Default hitbox and hit window",17,dim)
    label(761,352,"Finish the song to submit your score.",17,dim)
  elif not inside and not hasList:
    label(761,271,"Solo or up to eight players",21,white,heavy)
    label(761,312,"Choose a map, invite friends and ready up.",17,dim)
    label(761,345,"Everyone plays with the host’s mods.",17,dim)
    label(761,443,"Map downloads are optional. Both the chart",17,dim)
    label(761,475,"and audio must match the approved files.",17,dim)
  else:
    if live:
      let left = rankData{"leftMs"}.getInt
      label(761,263,if left > 0: "Starting in " & $((left+999) div 1000) & "…" else: "Waiting for the round to finish",17,mint)
    else:
      if inside and owner:
        pickerButton(761,232,144,43,"Change map","rankChoose",false,not busy and rankCatalogue.len>1)
      elif not inside:
        pickerButton(761,232,64,43,"←","rankMap:-1",false,not busy and rankCatalogue.len>1)
        pickerButton(836,232,64,43,"→","rankMap:1",false,not busy and rankCatalogue.len>1)
      if owned:
        right(904,260,280,"Installed   ·   " & rankFp[0..7],16,dim)
      elif offered:
        pickerButton(938,232,249,43,if scanning or catalogBusy(): "Installing…" elif fromDiscover(rankFp): "Install from Discover" else: "Download map","rankDownload",false,not busy and not scanning and not catalogBusy())
      else: right(904,260,280,"Matching local copy required",15,dim)
    label(761,317,"BEST PERFORMANCES",15,dim,heavy)
    right(931,317,256,rankRuleLabel(if inside: rankRules else: selectedRankRules()),15,mint)
    rankBoard(761,352,423)
    if not inside:
      pickerButton(761,530,181,45,if rankPrivate: "Private room" else: "Open room","rankPrivate",false,not busy)
      pickerButton(953,530,234,45,if rankOp == "create": "Creating…" else: "Create room","rankCreate",true,not busy and item >= 0)
    elif not live:
      pickerButton(761,530,201,45,if rankData{"ready"}.getBool: "Unready" else: "Ready","rankReady",true,not busy and owned)
      if owner: pickerButton(973,530,212,45,"Start","rankStart",false,not busy and rankPrepared and rankAllReady())
    elif not rankPrepared and not rankData{"returned"}.getBool:
      pickerButton(761,530,424,45,"Return to room","rankReturn",true,not busy and rankData{"leftMs"}.getInt <= 0)
  let status = if rankOp == "download": "Downloading and verifying   ·   " & (lobbyReceived().float/1048576).fmt(1) & " MiB"
               elif rankMessage != "": rankMessage elif busy: "Connecting…"
               elif inside and not owned: "Install the room map before you ready up."
               elif rankTab == 1: $rankVisible.len & " matches   ·   PP shows a perfect play at 1.00× without mods."
               elif inside: "Room mods apply to everyone   ·   R to leave a run   ·   Only completed passes are submitted"
               elif hasList: $rankCatalogue.len & " ranked maps   ·   Select a map to create a room"
               else: "Sylphia Online   ·   Ranked play"
  rawLabel(65,657,status,18,if rankMessage == "": dim else: peach,regular,1120)
