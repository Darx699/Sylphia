## A duel sends one selected chart and its required music. No directory,
## filename, script, archive or remote manifest is accepted from a peer.
import std/[os, strutils, json, tempfiles]
from std/unicode import validateUtf8
import ./[charts, digest, peer]

template requireMap(ok:bool) =
  if not (ok): raise newException(ValueError,"Invalid duel package or mismatched map hash")

proc localBytes(path:string,budget:int):string =
  requireMap path.len > 0 and not symlinkExists(path) and fileExists(path)
  let f = open(path,fmRead)
  defer: f.close()
  let size = f.getFileSize()
  if size notin 1..budget: raise newException(ValueError,"Duel map exceeds 48 MiB")
  result = newString(int(size))
  requireMap f.readBuffer(addr result[0],result.len) == result.len

func safeName(name:string):string =
  if name.len notin 1..512 or name.validateUtf8 != -1 or ":~:" in name or
      name.find({'\0'..'\31','\127'}) >= 0: return "Unknown"
  name

proc checkBytes(chart,audio,fp:string) =
  requireMap fp.len == 64 and fp.allCharsInSet(HexDigits)
  requireMap sha256Hex(sha256Hex(chart) & (if audio.len == 0: "" else: sha256Hex(audio))) == fp

proc shareMap*(song:Song):string =
  let inline = song.inlineText()
  let ext = if inline.len > 0: ".txt" else: song.path.splitFile.ext.toLowerAscii
  let audioExt = if song.audioPath == "": "-" else: song.audioPath.splitFile.ext.toLowerAscii
  requireMap ext in [".sspm",".phxm",".txt",".json"] and audioExt in ["-",".ogg",".mp3",".wav"]
  let chart = if inline.len > 0: inline else: localBytes(song.path,maxMapBytes)
  let audio = if audioExt == "-": "" else: localBytes(song.audioPath,maxMapBytes-chart.len)
  checkBytes(chart,audio,song.fingerprint)
  result = [ext,audioExt,$chart.len,safeName(song.title),safeName(song.creator)].join("\t") & "\n"
  if result.len+chart.len+audio.len > maxMapBytes:
    raise newException(ValueError,"Duel map exceeds 48 MiB")
  result.add chart
  result.add audio

proc installMap*(payload,expected,root:string):Song =
  requireMap payload.len in 1..maxMapBytes
  let cut = payload.find('\n')
  requireMap cut in 1..1100
  let h = payload[0..<cut].split('\t')
  requireMap h.len == 5 and h[0] in [".sspm",".phxm",".txt",".json"] and
    h[1] in ["-",".ogg",".mp3",".wav"] and h[2].len in 1..8 and h[2].allCharsInSet(Digits)
  let n = parseInt(h[2])
  requireMap n in 1..(payload.len-cut-1)
  let chart = payload[cut+1..cut+n]
  let audio = payload[cut+n+1..^1]
  requireMap (h[1] == "-") == (audio.len == 0) and (audio.len > 0 or h[0] in [".sspm",".phxm"])
  checkBytes(chart,audio,expected)
  let maps = root/"maps"
  requireMap root.len > 0 and not symlinkExists(root) and not symlinkExists(maps)
  createDir(maps)
  let target = maps/("duel-" & expected)
  let manifest = if h[0] == ".json": "meta.json" else: "pack.sspmr"
  requireMap not symlinkExists(target)
  if dirExists(target):
    result = importSources(target/manifest)[0]
    requireMap result.fingerprint == expected
    return
  let stage = createTempDir(".duel-","",maps)
  var published = false
  defer:
    if not published and stage.parentDir == maps and not symlinkExists(stage): removeDir(stage)
  let music = if audio.len == 0: "" else: "music" & h[1]
  let file = "chart" & h[0]
  writeFile(stage/file,chart)
  if music.len > 0: writeFile(stage/music,audio)
  let title = safeName(h[3])
  let mapper = safeName(h[4])
  if h[0] == ".json":
    let parts = title.split(" - ",1)
    let artist = if parts.len == 2: parts[0] else: "Unknown artist"
    let meta = %*{"_artist":artist,"_title":parts[^1],"_mappers":[mapper],
      "_music":music,"_difficulties":[file]}
    writeFile(stage/manifest,$meta)
  else:
    let row = ["0","duel_" & expected,title,mapper,"-1","0",music,file].join(":~:")
    writeFile(stage/manifest,row & "\n")
  result = importSources(stage/manifest)[0]
  requireMap result.fingerprint == expected
  result.path = target/file
  if music.len > 0: result.audioPath = target/music
  moveDir(stage,target)
  published = true
