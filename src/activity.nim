## Discord owns the application title. Details and state are the two
## activity lines below it. Only a playing, paused or finished chart is named.
const presenceIdleSeconds = 300.0
var lastActiveMedia: float

proc activityLines(): tuple[details, state: string] =
  let listening = radio and not radioPaused
  if page == playing or listening:
    lastActiveMedia = time
  result = case page
  of playing:
    let mode = if isReplay: "Watching a replay" elif isDuel: "Playing a duel" else: "Playing"
    (mode,chart.song.title)
  of paused: ("Paused",chart.song.title)
  of results: ("Viewing results",chart.song.title)
  of duelPage: ("In a duel lobby",if connected: "Choosing a map" else: "Setting up a duel")
  of configPage: ("In settings","Adjusting preferences")
  of catalogPage: ("Discovering songs","Browsing the catalogue")
  of tapesPage: ("In replays","Choosing a replay")
  of importPage: ("Importing songs",if copying: "Copying maps" else: "Choosing a collection")
  of libraryPage:
    ("In Main Menu",if listening: "Listening to music" else: "Selecting a song")
  if time - max(lastInteraction,lastActiveMedia) >= presenceIdleSeconds:
    result.state = "AFK"

proc tickPresence() =
  if headless or "--verify" in args or time < presenceAt: return
  presenceAt = time+0.5
  let lines = activityLines()
  updatePresence(pref.online and pref.discord,lines.details,lines.state)
