proc rankBoard(x,y,w:float) =
  let board = rankData{"board"}
  if board == nil or board.len == 0:
    label(x,y,"No verified scores yet",17,dim)
    return
  var i = 0
  for row in board:
    let base = y+i.float*36
    inc i
    label(x,base,$i,16,dim)
    rawLabel(x+32,base,row{"name"}.getStr.short(16),17,white,heavy,w-145)
    right(x+w-110,base,110,$row{"pp"}.getInt & " pp",17,mint,heavy)

proc rankResults() =
  glass(778,231,440,344,navy.fade(0.62),28)
  label(811,276,"RANKED",16,mint,heavy)
  if rankVerified:
    label(811,327,$rankData{"pp"}.getInt & " pp   ·   Verified",27,white,heavy)
  else:
    rawLabel(811,327,rankMessage,18,white,heavy,375)
  let players = rankData{"players"}
  if players.len > 1:
    button(1002,248,184,39,if rankResultPage == 0: "Room scores" else: "Leaderboard","rankResults")
  if rankResultPage == 0 or players.len <= 1:
    label(811,364,"BEST PERFORMANCES",14,dim,heavy)
    rankBoard(811,403,371)
  else:
    var i = 0
    for p in players:
      let y = 365+i.float*25
      rawLabel(811,y,p{"name"}.getStr.short(16),16,white,heavy,183)
      if p{"done"}.getBool:
        right(996,y,99,points(p{"score"}.getInt),15,dim)
        right(1096,y,90,$p{"pp"}.getInt & " pp",16,mint,heavy)
      else: right(996,y,190,"No result yet",15,dim)
      inc i

proc rankScreen() =
  let inside = rankCode.len > 0
  let busy = rankOp notin ["","poll"]
  let live = rankData{"live"}.getBool
  let hasList = rankData.hasKey("maps")
  icon("logo",80,59,44,white)
  label(115,68,"Ranked",28,white,heavy)
  label(240,66,"PREVIEW",14,mint,heavy)
  rawLabel(356,65,rankUrl,16,dim,regular,518)
  button(1044,36,174,46,if inside: "Leave room" else: "Library","back")
  if not inside:
    button(880,36,152,46,if hasList: "Refresh" else: "Connect","rankRefresh",true,not busy)
  glass(60,119,650,477,white.fade(0.055),28)
  glass(730,119,488,477,white.fade(0.055),28)
  label(92,170,if inside: "Room  /  " & rankCode else: "Open rooms",27,white,heavy)
  if inside:
    var j = 0
    for p in rankData["players"]:
      let y = 225+j.float*45
      rawLabel(93,y,p{"name"}.getStr.short(16),19,white,heavy,330)
      if j == 0: label(433,y,"Host",15,mint)
      let ready = p{"ready"}.getBool
      right(505,y,171,if ready: "Ready" else: "Waiting",17,if ready: mint else: dim)
      inc j
  elif not hasList:
    label(92,235,"Play solo or with up to seven other players.",21,white,heavy)
    label(92,295,"Choose an approved map installed on your device.",18,dim)
    label(92,328,"Everyone plays the same revision with standard rules.",18,dim)
    label(92,405,"Connecting shares your name and a server-specific key.",17,dim)
    label(92,435,"On completion, the server replays your cursor input",17,dim)
    label(92,465,"to verify your score and calculate performance points.",17,dim)
    label(92,543,"A private server is required for this preview.",17,mint)
  else:
    let rooms = rankData["rooms"]
    if rooms.len == 0:
      label(92,258,"No open rooms",22,white,heavy)
      label(92,300,"Create one to start a solo run or invite friends.",18,dim)
    for i in roomOffset..<min(rooms.len,roomOffset+4):
      let y = 195+(i-roomOffset).float*82
      let room = rooms[i]
      let owned = rankLocal(room{"fp"}.getStr) >= 0
      glass(81,y,606,72,white.fade(0.05),17)
      rawLabel(101,y+29,room{"title"}.getStr.short(40),18,white,heavy,419)
      rawLabel(101,y+54,room{"host"}.getStr.short(16) & "    /    " & $room{"size"}.getInt & " of 8",15,dim,regular,410)
      button(538,y+12,137,48,if owned: "Join" else: "Map needed","rankJoin:" & $i,false,owned and not busy)
    if rooms.len > 4:
      button(86,536,151,41,"Previous","rankRooms:-4",false,roomOffset>0)
      button(246,536,151,41,"Next","rankRooms:4",false,roomOffset+4<rooms.len)
  let index = rankLocal(rankFp)
  let matched = index >= 0 and index in rankMaps
  label(761,166,if inside: "ROOM MAP" elif hasList: "APPROVED   /   " & $rankMaps.len & " INSTALLED" else: "LIBRARY SELECTION",15,mint,heavy)
  rawLabel(761,214,if index < 0: "No map selected" else: songs[index].mainTitle.short(36),25,white,heavy,425)
  if inside:
    label(761,263,if live: "Starting round…" else: "Standard rules   ·   No pauses or retries",17,dim)
  elif hasList and matched:
    button(760,234,96,44,"Previous","rankMap:-1",false,not busy and rankMaps.len>1)
    button(865,234,96,44,"Next","rankMap:1",false,not busy and rankMaps.len>1)
    button(974,234,212,44,"Create room","rankCreate",true,not busy)
  elif hasList:
    label(761,263,"No installed maps match this server.",18,dim)
    label(761,326,"APPROVED MAPS",15,dim,heavy)
    for i in 0..<min(6,rankData["maps"].len):
      rawLabel(761,365+i.float*34,rankData["maps"][i]{"title"}.getStr.short(42),17,white,regular,419)
  else:
    label(761,263,"Connect to check map approval.",18,dim)
  if inside or matched:
    label(761,326,"BEST PERFORMANCES",15,dim,heavy)
    rankBoard(761,365,423)
  if inside and not live:
    button(761,530,201,45,if rankData{"ready"}.getBool: "Unready" else: "Ready","rankReady",true,not busy)
    if rankData{"owner"}.getBool:
      button(973,530,212,45,"Start","rankStart",false,not busy and rankPrepared and rankAllReady())
  let status = if rankMessage != "": rankMessage elif busy: "Connecting…" elif inside: "Hold Esc to abandon a run. Only completed runs are submitted." else: "Each player needs the same chart and audio files."
  rawLabel(65,657,status,18,if rankMessage == "": dim else: peach,regular,1120)
