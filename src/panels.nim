proc helpScreen() =
  targets.setLen(0)
  box(0, 0, 1280, 720, navy.fade(0.88))
  glass(265, 52, 750, 616, rgb(0x111a33), 32)
  picture(icons["banner"],464,64,352,198)
  for i, s in ["Move onto each note as it reaches you. No clicks needed.",
              "Hits start at 50 points. Every 10 in a row adds 1×, up to 16×.",
              "Earn a star every 15% up to six. Hit every note for a seventh star.",
              "Esc pauses. Esc again or R leaves. ` retries. Space skips breaks.",
              "Alt + wheel adjusts volume. Hover a channel to change its level.",
              "Drop SSPM, TXT + audio, SSPMR, a Vulnus folder or an SSPRE replay."]:
    label(310, 304+i.float*45, s, 18, if i == 0: mint else: white, regular, 662)
  button(309, 578, 661, 54, "Close", "help", true)

include settings

proc duelScreen() =
  heading("Private duel", "Direct connection   ·   TCP 38471")
  glass(60, 227, 569, 403, white.fade(0.055), 28)
  rawLabel(88, 276, if songs.len > 0: current.mainTitle.short(32) else: tr("Choose a song"), 28, white, heavy, 509)
  let rules = lobbyRules()
  label(88, 311, "Speed " & rules.speed.fmt(2) & "x    ·    Window " & $(rules.windowUs div 1000) &
      " ms    ·    Hitbox " & rules.hitbox.fmt(2), 17, mint)
  button(88, 341, 242, 46, "Change chart", "library", false, not net.locked)
  button(342, 341, 254, 46, "Change rules", "config", false, not net.locked)
  rawLabel(88, 439, tr("You") & "   /   " & pref.name, 19, white, heavy, 510)
  if connected and net.remoteName != "":
    rawLabel(88, 479, tr("Rival") & "   /   " & net.remoteName, 19, white, heavy, 510)
    rawLabel(88, 514, net.remoteTitle.short(41) & "    ·    " & $net.pingMs & " ms", 16, dim, regular, 510)
    let status = if net.remoteReady: "Rival ready" elif net.matched: "Map matched · waiting for ready"
                 elif net.sameMap: "Map matched · rules differ"
                 elif net.remoteFingerprint.len == 0: "Waiting for map"
                 else: "Different map or audio"
    label(88, 568, status, 17,if net.sameMap: mint else: dim)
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
    elif net.mapRequested:
      label(690,381,"Share this chart and its music with your guest?",16,white,regular,490)
      button(690,400,236,54,"Send map","shareMap",true)
      button(940,400,242,54,"Decline","denyMap")
    elif net.transferring:
      glass(690,419,492,6,white.fade(0.14),3,0)
      if net.mapProgress > 0: glass(690,419,492*net.mapProgress,6,mint,3,0)
      rawCenter(690,454,492,$int(net.mapProgress*100) & "%",16,mint)
    elif not net.hosting and net.sameMap and not net.matched:
      button(690,390,492,56,"Use host rules for this duel","matchRules",true)
    elif not net.hosting and net.phase == ppLobby and not net.sameMap and net.remoteFingerprint.len == 64:
      button(690,390,492,56,"Get host map","downloadMap",true)
      label(690,471,"Uses a local copy first. Downloads require host approval.",15,dim,regular,492)
    else:
      button(690, 390, 492, 56, if net.ready: "Cancel ready" else: "Ready", "ready", true, net.matched and
          not net.locked)
    button(690, 494, 492, 52, "Disconnect", "disconnect")
  label(61, 685, "Use a trusted connection and share only maps you have permission to send. Hold Esc to leave a match.", 16, dim)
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
include onlineui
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
  if isRanked:
    rankResults()
  elif isDuel:
    glass(778, 231, 440, 344, navy.fade(0.62), 28)
    rawLabel(811, 291, net.remoteName.short(18), 26, white, heavy, 372)
    label(811, 356, points(net.remote.score), 44, mint, heavy)
    let verdict = if net.phase != ppResults: net.message elif net.remote.score >
        game.score: "Rival wins" elif net.remote.score < game.score: "You win" else: "Draw"
    label(811, 420, verdict, 23, white, heavy, 384)
    button(811, 482, 372, 55, "Rematch", "rematch", true, net.phase == ppResults)
  elif queued and queue.len > 0: button(795, 515, 400, 60, "Next   /   " & queue[0].mainTitle.short(22),
      "next", true)
  button(60, 608, 210, 56, if isRanked and not rankSoloMode: "Leave room" elif isReplay: "Replays" else: "Library", "leave",false,rankOp != "submit")
  if isRanked:
    pickerButton(283,608,225,56,if rankSoloMode: "Play again" else: "Return to room","rankAgain",true,rankOp != "submit")
  if not isDuel and not isRanked:
    button(283, 608, 215, 56, "Retry     `", "retry", true)
    if not isReplay and not queued: button(512, 608, 247, 56, "Watch replay", "watch", false, latestTape != "")
