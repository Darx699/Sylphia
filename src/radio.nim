## Menu playback uses the same decoder as gameplay. Keep a separate order
## so that browsing the library doesn't interrupt the station.
var radioTitle, radioArtist: string

proc describeTrack(song: Song, recording = "") =
  # A chart's creator is its mapper. Never credit them as the recording artist.
  radioTitle = ""
  radioArtist = ""
  for name in [recording, song.title]:
    let text = name.strip().replace(" – "," - ").replace(" — "," - ")
    if text.len == 0 or text == song.id or text == song.fingerprint: continue
    let parts = text.split(" - ",1)
    if parts.len == 2 and parts[0].strip().len > 0 and parts[1].strip().len > 0:
      radioArtist = parts[0].strip()
      radioTitle = parts[1].strip()
      break
    if radioTitle.len == 0: radioTitle = text
  if song.path.splitFile.ext.toLowerAscii == ".json" and radioTitle.endsWith("]"):
    let difficulty = radioTitle.rfind(" [")
    if difficulty > 0: radioTitle.setLen(difficulty)
  if radioTitle.len == 0: radioTitle = "Unknown track"
  if radioArtist.len == 0: radioArtist = "Unknown artist"

proc arrangeTracks() =
  radioTracks = stationOrder
  if radioShuffle: radioTracks.shuffle()
  radioIndex = -1
  for i, id in radioTracks:
    if songs[id].fingerprint == radioSong.fingerprint:
      radioIndex = i
      if radioShuffle:
        swap(radioTracks[0],radioTracks[i])
        radioIndex = 0
      break

proc orderRadio() =
  stationOrder = matchesIdx
  arrangeTracks()

proc startRadio() =
  if matchesIdx.len == 0 or connected: return
  radio = true
  radioPaused = false
  radioSong = current
  orderRadio()
  previewAt = 0
  lastPreview = current.fingerprint
  radioErrors = 0
  if previewing and chart.song.fingerprint == radioSong.fingerprint:
    describeTrack(radioSong,chart.recordingName)
    hold(false)
  else:
    describeTrack(radioSong)
    request(radioSong,previewLoad)

proc radioStep(step:int) =
  if radioTracks.len == 0:
    stopRadio()
    popover = ""
    return
  let follow = page == libraryPage and current.fingerprint == radioSong.fingerprint
  radioIndex = (radioIndex+step+radioTracks.len) mod radioTracks.len
  let id = radioTracks[radioIndex]
  radioSong = songs[id]
  describeTrack(radioSong)
  if follow and id in matchesIdx: choose(id)
  radioPaused = false
  request(radioSong,previewLoad)

proc radioFailure() =
  inc radioErrors
  if radioErrors >= min(8,radioTracks.len):
    stopRadio()
    popover = ""
  else: radioStep(1)

proc toggleRadioPause() =
  radioPaused = not radioPaused
  if previewing: hold(radioPaused)

proc tickListening() =
  if previewing and not radioPaused and not musicActive():
    endPreview(true)
    if radio: radioStep(1)
  if radio: return
  if pref.autoPreview and page == libraryPage and songs.len > 0 and matchesIdx.len > 0 and
      "--verify" notin args and not connected:
    if lastPreview != current.fingerprint:
      lastPreview = current.fingerprint
      previewAt = time+0.65
    elif previewAt > 0 and time >= previewAt and loading == idleLoad:
      previewAt = 0
      if not previewing: request(current,previewLoad)
  else:
    previewAt = 0
    lastPreview = ""
