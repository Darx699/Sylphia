## Included by charts.nim. A mapper credit describes the chart, not its audio.
from std/unicode import Rune, add

type TrackCredits* = tuple[artist,title: string]

func cleanCredit(s: string): string =
  let value = s.strip().replace("\r"," ").replace("\n"," ").replace("\t"," ")
  if value.len == 0 or value.len > 4096 or value.validateUtf8 != -1: return
  case value.splitWhitespace.join(" ").toLowerAscii
  of "artist name", "song name", "track name", "song title", "artist name / song name",
     "unknown", "unknown artist", "unknown song", "unknown title", "unknown track", "n/a":
    return
  else: return value

func splitCredits(text: string): TrackCredits =
  let s = text.strip().replace(" – "," - ").replace(" — "," - ")
  let fields = s.split(" - ",1)
  if fields.len == 2: result.artist = fields[0].cleanCredit
  result.title = fields[^1].cleanCredit

func trackCredits*(song: Song, recording = ""): TrackCredits =
  if recording notin [song.id,song.fingerprint]: result = splitCredits(recording)
  if result.artist == "" or result.title == "":
    # Plain text maps use their full title as the chart ID.
    if song.title notin [song.id,song.fingerprint] or
        (song.path.splitFile.ext.toLowerAscii == ".txt" and " - " in song.title):
      let map = splitCredits(song.title)
      if map.artist != "" and map.title != "": result = map
      else:
        if result.artist == "": result.artist = map.artist
        if result.title == "": result.title = map.title
  if song.path.splitFile.ext.toLowerAscii == ".json" and result.title.endsWith("]"):
    let suffix = result.title.rfind(" [")
    if suffix > 0: result.title.setLen(suffix)

func tagNumber(data: openArray[byte], pos, size: int, sync = false): int =
  for i in pos..<pos+size:
    if sync and data[i] > 127: return -1
    result = (result shl (if sync: 7 else: 8)) or data[i].int

func tagValue(data: openArray[byte]): string =
  if data.len notin 2..4097: return
  case data[0]
  of 0,3:
    for i in 1..<data.len:
      if data[i] == 0: break
      if data[0] == 0: result.add Rune(data[i])
      else: result.add char(data[i])
  of 1,2:
    var i = 1
    var little = false
    if data.len >= 3:
      let mark = tagNumber(data,1,2)
      if mark in [0xFFFE,0xFEFF]:
        little = mark == 0xFFFE
        i = 3
    var high = 0
    while i+1 < data.len:
      var code = if little: data[i].int + (data[i+1].int shl 8) else: tagNumber(data,i,2)
      i += 2
      if code == 0: break
      if high != 0:
        if code notin 0xDC00..0xDFFF: return ""
        code = 0x10000 + ((high-0xD800) shl 10) + code-0xDC00
        high = 0
      elif code in 0xD800..0xDBFF:
        high = code
        continue
      elif code in 0xDC00..0xDFFF: return ""
      result.add Rune(code)
    if high != 0: return ""
  else: return
  result = result.cleanCredit

func id3Credits(data: openArray[byte]): TrackCredits =
  if data.len < 10 or data[3].int notin 2..4 or (data[5] and 0xC0) != 0: return
  let size = tagNumber(data,6,4,true)
  if size notin 1..min(data.len-10,24*MiB): return
  let short = data[3] == 2
  let width = if short: 3 else: 4
  let header = if short: 6 else: 10
  var pos = 10
  for i in 0..<512:
    if pos+header > size+10 or data[pos] == 0: break
    var key = ""
    for k in pos..<pos+width: key.add char(data[k])
    let length = tagNumber(data,pos+width,width,data[3] == 4)
    let encoded = not short and data[pos+9] != 0
    pos += header
    if length notin 0..size+10-pos: break
    if not encoded and length in 2..4097:
      case key
      of "TIT2","TT2": result.title = tagValue(data.toOpenArray(pos,pos+length-1))
      of "TPE1","TP1": result.artist = tagValue(data.toOpenArray(pos,pos+length-1))
      else: discard
    if result.artist != "" and result.title != "": break
    pos += length

func vorbisCredits(data: openArray[byte]): TrackCredits =
  # Follow the identification and comment packets across Ogg lacing boundaries.
  var pos, packet: int
  var comments = ""
  for page in 0..<24:
    if pos+27 > data.len or tagNumber(data,pos,4) != 0x4F676753: return
    let laces = data[pos+26].int
    let table = pos+27
    pos = table+laces
    if pos > data.len: return
    for i in 0..<laces:
      let n = data[table+i].int
      if pos+n > data.len: return
      if packet == 1:
        for j in pos..<pos+n: comments.add char(data[j])
      pos += n
      if n < 255:
        inc packet
        if packet == 2: break
    if packet == 2: break
  if comments.len < 15 or not comments.startsWith("\x03vorbis"): return
  func word(s: string, start: int): int =
    for i in 0..3: result = result or (ord(s[start+i]) shl (8*i))
  pos = 11 + word(comments,7)
  if pos+4 > comments.len: return
  let count = word(comments,pos)
  pos += 4
  for i in 0..<min(count,4096):
    if pos+4 > comments.len: return
    let length = word(comments,pos)
    pos += 4
    if length > comments.len-pos: return
    if length in 7..4104:
      let pair = comments[pos..<pos+length].split('=',1)
      if pair.len == 2:
        case pair[0].toUpperAscii
        of "ARTIST": result.artist = pair[1].cleanCredit
        of "TITLE": result.title = pair[1].cleanCredit
        else: discard
    if result.artist != "" and result.title != "": break
    pos += length

proc resolveRecording*(chart: var Chart, audio: openArray[byte]) =
  ## Use the audio already staged on the loader worker. Tags never affect
  ## chart identity, and malformed or unsupported tags cannot reject a map.
  var credit = chart.song.trackCredits(chart.recordingName)
  if (credit.artist == "" or credit.title == "") and audio.len >= 10:
    var tags: TrackCredits
    if tagNumber(audio,0,3) == 0x494433: tags = id3Credits(audio)
    elif tagNumber(audio,0,4) == 0x4F676753: tags = vorbisCredits(audio)
    if credit.artist == "": credit.artist = tags.artist
    if credit.title == "": credit.title = tags.title
  if credit.artist != "" and credit.title != "":
    chart.recordingName = credit.artist & " - " & credit.title
  else: chart.recordingName = credit.title
