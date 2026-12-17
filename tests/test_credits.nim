import std/[unittest, strutils]
import ../src/charts

func le(n,width:int): string =
  for i in 0..<width: result.add char((n shr (8*i)) and 255)
func field(s:string):string = le(s.len,2) & s

func chartBytes(mapName, recording: string): string =
  let names = field("map-id") & field(mapName) & field(recording) & le(1,2) & field("Mapper")
  let schema = "\x01" & field("ssp_note") & "\x01\x07\x00"
  let notes = le(10,4) & "\x00\x00\x01\x01"
  result = "SS+m" & le(2,6) & repeat('\0',20) & le(10,4) & le(1,4) & le(1,4) &
           "\x04\x00\x00\x00\x00\x00"
  var pos = 128+names.len
  for section in ["","","",schema,notes]:
    result.add le(pos,8) & le(section.len,8)
    pos += section.len
  result.add names & schema & notes

func id3():string =
  let singer = "\x01\xFF\xFE\x41\x00\x3C\xD8\xB5\xDF"
  let title = "\x03Étoile"
  let body = "TPE1\0\0\0" & char(singer.len) & "\0\0" & singer &
             "TIT2\0\0\0" & char(title.len) & "\0\0" & title
  "ID3\x03" & repeat('\0',5) & char(body.len) & body

func ogg():string =
  let artist = "artist=Orchestra"
  let title = "TITLE=Moon"
  let comment = "\x03vorbis" & le(0,4) & le(2,4) & le(artist.len,4) & artist &
                le(title.len,4) & title
  "OggS" & repeat('\0',22) & "\x02\x07" & char(comment.len) & "\x01vorbis" & comment

suite "Radio metadata":
  test "plain text chart IDs preserve the displayed song title":
    let song = Song(id:"Preview - First",title:"Preview - First",path:"First.txt")
    check song.trackCredits() == ("Preview","First")
  test "SSPM defaults never replace the map artist and title after a skip":
    for templateName in ["Artist Name - Song Name","Artist Name / Song Name","ARTIST NAME – song NAME"]:
      let chart = parseSspm(chartBytes("Composer - Real Track",templateName))
      check chart.recordingName == ""
      check chart.song.trackCredits(chart.recordingName) == ("Composer","Real Track")
      check chart.song.creator == "Mapper"
  test "real recording credit overrides map name and preserves remix descriptions":
    let chart = parseSspm(chartBytes("Remix - Hard","Singer — Title - Live"))
    check chart.song.trackCredits(chart.recordingName) == ("Singer","Title - Live")
    check Song(title:"A - B [Hard]",path:"pack/level.json").trackCredits == ("A","B")
    check Song(title:"Actual title",creator:"Mapper").trackCredits("Artist Name - Song Name") == ("","Actual title")
  test "audio tags supply missing credits without overriding chart credits":
    var c = Chart(song:Song(title:"Artist Name - Song Name",creator:"Mapper"))
    let mp3 = id3()
    c.resolveRecording(mp3.toOpenArrayByte(0,mp3.high))
    check c.song.trackCredits(c.recordingName) == ("A🎵","Étoile")
    let track = ogg()
    c = Chart(song:Song(title:"Uncredited"))
    c.resolveRecording(track.toOpenArrayByte(0,track.high))
    check c.song.trackCredits(c.recordingName) == ("Orchestra","Uncredited")
    c = Chart(song:Song(title:"Existing - Title"))
    c.resolveRecording(track.toOpenArrayByte(0,track.high))
    check c.song.trackCredits(c.recordingName) == ("Existing","Title")
  test "incomplete audio tags never reject the chart or credit its mapper":
    for track in [id3(),ogg()]:
      for length in 1..<track.len:
        var c = Chart(song:Song(title:"One",creator:"Mapper"))
        c.resolveRecording(track.toOpenArrayByte(0,length-1))
        check c.song.trackCredits(c.recordingName) == ("","One")
