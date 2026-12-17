## Discord owns the application title. Details and state are the two
## activity lines below it. Radio follows the player independently of selection.
const presenceIdleSeconds = 300.0
var lastActiveMedia: float

proc activityLines(): tuple[details, state: string] =
  if page == playing:
    lastActiveMedia = time
  result = case page
  of playing:
    let mode = if isReplay: "Watching a replay" elif isRanked: "Playing ranked" elif isDuel: "Playing a duel" else: "Playing"
    (mode,chart.song.title)
  of paused: ("Paused",chart.song.title)
  of results: ("Viewing results",chart.song.title)
  of rankPage: ("Online",if rankCode.len > 0: "In a lobby" elif rankProof != "": "Signing in" else: "Browsing rooms")
  of duelPage: ("In a duel lobby",if connected: "Choosing a map" else: "Setting up a duel")
  of configPage: ("In settings","Adjusting preferences")
  of catalogPage: ("Discovering songs","Browsing the catalogue")
  of tapesPage: ("In replays","Choosing a replay")
  of importPage: ("Importing songs",if copying: "Copying maps" else: "Choosing a collection")
  of libraryPage: ("In Main Menu","Selecting a song")
  if time - max(lastInteraction,lastActiveMedia) >= presenceIdleSeconds:
    result.state = "AFK"

proc tickPresence() =
  if headless or "--verify" in args or time < presenceAt: return
  presenceAt = time+0.5
  if radio and previewing and not radioPaused and musicActive():
    lastActiveMedia = time
    updatePresence(pref.online and pref.discord,radioTitle,radioArtist,
      listening = true, positionUs = musicPosition(), durationUs = audioLengthUs)
    return
  let lines = activityLines()
  updatePresence(pref.online and pref.discord,lines.details,lines.state)
