proc helpScreen() =
  targets.setLen(0)
  box(0, 0, 1280, 720, navy.fade(0.88))
  glass(265, 115, 750, 490, rgb(0x191c2b, 0.96), 32)
  label(309, 184, "Catch the beat", 38, white, heavy)
  for i, s in ["Move onto each note as it reaches you. No clicks needed.",
              "Each hit starts at 50 points. Streaks of 10, 20 and 30 give 2x, 3x and 4x.",
              "Earn a star every 15% up to six. Hit every note for a seventh star.",
              "Esc pauses a solo run. R restarts it. Space skips long breaks.",
              "Adjust speed, sensitivity and timing in Settings. F11 toggles fullscreen.",
              "Drop SSPM, TXT + audio, SSPMR, a Vulnus folder or an SSPRE replay."]:
    label(310, 239+i.float*40, s, 18, if i == 0: mint else: white, regular, 662)
  button(309, 510, 661, 54, "Close", "help", true)

proc settingsScreen() =
  label(60, 157, "Settings", 36, white, heavy)
  rawLabel(620, 153, pref.name & "   /   F11", 16, dim, heavy, 551, 2)
  const baseTabs = ["General","Rules","Modifiers","Visuals"]
  const profileTab = baseTabs.len+extraTabs.len
  for i in 0..profileTab:
    let t = if i < 4: baseTabs[i] elif i == profileTab: "Profiles" else: extraTabs[i-4]
    let row = i div 7
    let width = 1110.0 / (if row == 0: 7 else: profileTab+1-7).float
    button(60+(i mod 7).float*width, 181+row.float*49, width-6, 42, t, "tab:" & $i, tab == i)
  if tab < profileTab:
    for j in 0..7:
      let id = rows[tab][j]
      if id < 0: continue
      let x = 60.0+float(j div 4)*566
      let y = 292.0+float(j mod 4)*78
      glass(x, y, 544, 65, white.fade(0.055), 18, 8)
      label(x+20, y+39, optionName(id), 18, white, heavy, 261)
      let value = optionValue(id)
      if value in ["On","Off"] and id notin [24,46,85]:
        let enabled = value == "On"
        let over = hot(x,y,544,65,"option:" & $(id+1))
        let color = if enabled: mint else: dim
        right(x+338,y+39,110,value,16,if enabled: mint else: dim,regular)
        glass(x+468,y+18,56,29,color.fade(if enabled: 0.26 elif over: 0.20 else: 0.095),15,if over: 34 else: 12)
        disc(x+(if enabled: 509 else: 483),y+32.5,10,if over: white else: color)
        continue
      if id == 85:
        if hot(x+338,y+11,147,43,"tint") or edit == tintField: glass(x+338,y+11,147,43,white.fade(0.10))
        disc(x+277,y+32,7,rgb(pref.cursorColor))
      button(x+293, y+11, 44, 43, "−", "option:" & $(-id-1))
      rawCenter(x+339, y+39, 146, if id == 85 and edit == tintField: tintEntry.short(10) & "│" elif id == 24 and pref.world >= 4: value else: tr(value), 17, mint)
      button(x+487, y+11, 44, 43, "+", "option:" & $(id+1))
    let hint = if tab >= 4: extraHints[tab-4] else: ["Practice starts apply to solo play. Online access allows manual connections and downloads.",
      "Each ruleset has its own personal best. Match these settings before a duel.",
      "No fail and Sudden death override conflicting energy options.",
      "Drop an image here or choose a file. Select Void for pure black."][tab]
    label(61, 635, hint, 17, dim, regular, if tab == 3: 864 else: 1100)
    if tab == 3: button(945, 606, 225, 46, "Choose image", "image")
  else:
    label(61, 324, "Active profile   /   " & $data.profiles.len & " saved", 17, dim)
    rawLabel(61, 369, pref.name, 30, mint, heavy, 526)
    button(61, 408, 215, 51, "Switch profile", "setprofile", false, not connected and data.profiles.len > 1)
    button(290, 408, 215, 51, if confirmDelete: "Confirm delete" else: "Delete", "delete", false,
        not connected and data.profiles.len > 1)
    label(623, 324, "New profile", 18, dim)
    field(623, 345, 483, nameEntry, "Enter a display name", "name", edit == nameField)
    button(623, 408, 483, 51, "Create profile", "addprofile", true, not connected and nameEntry.strip.len >
        0 and data.profiles.len < 16)
    button(61, 509, 444, 50, "Copy old Rhythia 2 settings", "migrate", false, not connected and
        data.profiles.len < 16)
    label(61, 599, "Imports the active settings and matching favourites into a new profile. Original files stay intact.",
        17, dim)
  button(60, 656, 192, 42, "Back to library", "library")

proc duelScreen() =
  heading("Private duel", "Direct connection   ·   TCP 38471")
  glass(60, 227, 569, 403, white.fade(0.055), 28)
  rawLabel(88, 276, if songs.len > 0: current.mainTitle.short(32) else: tr("Choose a song"), 28, white, heavy, 509)
  label(88, 311, "Speed " & pref.rules.speed.fmt(2) & "x    ·    Window " & $(pref.rules.windowUs div 1000) &
      " ms    ·    Hitbox " & pref.rules.hitbox.fmt(2), 17, mint)
  button(88, 341, 242, 46, "Change chart", "library", false, not net.locked)
  button(342, 341, 254, 46, "Change rules", "config", false, not net.locked)
  rawLabel(88, 439, tr("You") & "   /   " & pref.name, 19, white, heavy, 510)
  if connected and net.remoteName != "":
    rawLabel(88, 479, tr("Rival") & "   /   " & net.remoteName, 19, white, heavy, 510)
    rawLabel(88, 514, net.remoteTitle.short(41) & "    ·    " & $net.pingMs & " ms", 16, dim, regular, 510)
    label(88, 568, if net.remoteReady: "Rival ready" else: "Rival choosing", 17,
        if net.remoteReady: mint else: dim)
  else:
    label(88, 487, "Host on a trusted LAN or private VPN.", 17, dim)
    label(88, 522, "Share your IPv4 address with the other player.", 17, dim)
    label(88, 557, "Both players need the same chart, audio and rules.", 17, dim)
  glass(654, 227, 565, 403, white.fade(0.055), 28)
  if not connected:
    button(690, 271, 492, 58, "Host duel", "host", true)
    label(691, 388, "Or join a host", 20, white, heavy)
    field(690, 406, 492, address, "IPv4 address or IPv4:port", "ip", edit == ipField)
    button(690, 468, 492, 52, "Join duel", "join")
    if net != nil: label(691, 578, net.message, 17, peach)
  else:
    label(690, 286, if net.hosting: "Hosting" else: "Joining", 25, mint, heavy)
    label(690, 346, net.message, 21, white, heavy, 493)
    if net.phase == ppCountdown:
      label(690, 426, "Starting in " & (net.untilStartMs/1000).fmt(1), 36, mint, heavy)
    else:
      button(690, 390, 492, 56, if net.ready: "Cancel ready" else: "Ready", "ready", true, net.matched and
          not net.locked)
    button(690, 494, 492, 52, "Disconnect", "disconnect")
  label(61, 685, "Friendly matches only. No matchmaking or relay. Leave a live match by holding Esc for one second.", 16, dim)
proc tapesScreen() =
  heading("Replays", "Recordings are saved after each run. Watching one never changes your best.")
  if tapes.len == 0: label(62, 280, "Finish a run or drop an .sspre file here.", 23, mint, heavy)
  for i in tapeStart..<min(tapeStart+6, tapes.len):
    let y = 221+(i-tapeStart).float*66
    glass(60, y, 1120, 56, white.fade(0.06))
    rawLabel(81, y+35, tapes[i].splitFile.name.short(70), 18, white, heavy, 905)
    button(1012, y+7, 155, 42, "Watch", "tape:" & $i, false, not connected)
  button(60, 647, 152, 46, "Previous", "page:-6", false, tapeStart > 0)
  button(222, 647, 152, 46, "Next", "page:6", false, tapeStart+6 < tapes.len)
  right(860, 676, 312, $tapes.len & " recordings", 17, dim)
proc resultScreen() =
  let title = if practice: "Practice" elif isReplay: "Replay" elif game.failed: "Track failed" elif game.fullCombo: "Full combo" else: "Track complete"
  heading(title, chart.song.title.short(65))
  glass(60, 231, 699, 344, white.fade(0.055), 28)
  label(95, 370, game.grade, 117, if game.failed: peach else: mint, heavy)
  rating(307, 282, 36, game.stars)
  label(289, 370, points(game.score), 64, white, heavy, 455)
  for i, pair in [("Accuracy", (100*game.accuracy).fmt(2) & "%"), ("Hits", $game.hits), ("Misses",
      $game.misses), ("Max combo", $game.maxCombo)]:
    let x = 97.0+i.float*165
    label(x, 438, pair[0], 16, dim)
    label(x, 478, pair[1], 28, white, heavy)
  if personalBest and game.hits > 0: label(97, 539, (if game.failed: "BEST ATTEMPT" else: "NEW PERSONAL BEST"),
      16, mint, heavy)
  if queued: label(334, 539, "Queue   /   " & $total.maps & " played   ·   " & points(total.score) &
      " points", 16, white, heavy)
  if isDuel:
    glass(778, 231, 440, 344, navy.fade(0.62), 28)
    rawLabel(811, 291, net.remoteName.short(18), 26, white, heavy, 372)
    label(811, 356, points(net.remote.score), 44, mint, heavy)
    let verdict = if net.phase != ppResults: net.message elif net.remote.score >
        game.score: "Rival wins" elif net.remote.score < game.score: "You win" else: "Draw"
    label(811, 420, verdict, 23, white, heavy, 384)
    button(811, 482, 372, 55, "Rematch", "rematch", true, net.phase == ppResults)
  elif queued and queue.len > 0: button(795, 515, 400, 60, "Next   /   " & queue[0].mainTitle.short(22),
      "next", true)
  button(60, 608, 210, 56, if isReplay: "Replays" else: "Library", "leave")
  if not isDuel:
    button(283, 608, 215, 56, "Retry     R", "retry", true)
    if not isReplay and not queued: button(512, 608, 247, 56, "Watch replay", "watch", false, latestTape != "")
