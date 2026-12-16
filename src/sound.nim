## Decode local audio in Redot and keep the chart on the audio hardware clock.
import std/[math, strutils]
import redot, rhythm
var
  musicNode, mixer: Gd
  clips: array[4, Gd]
  streamReady*: bool
  latency: int64
  audioRunning*: bool
  audioLengthUs*: int64
  clockUs*: int64
  stalled: float
  previous: int64
  ended: bool

proc player(parent: Gd): Gd =
  result = create("AudioStreamPlayer")
  parent.call("add_child", result)
func volume(percent: int): float =
  if percent == 0: -80.0 else: 20.0*log10(percent/100)
proc initSound*(n: Gd) =
  musicNode = player(n)
  mixer = singleton("AudioServer")
  for i, s in ["hit", "miss", "fail", "new_best"]:
    clips[i] = player(n)
    clips[i].call("set_stream", loadResource("res://sfx/" & s & ".wav"))
    clips[i].call("set_max_polyphony", 8)
proc outputDevices*(): seq[string] =
  result = @["Default"]
  let devices = mixer.call("get_output_device_list")
  for i in 0..<devices.call("size").integer:
    let name = $devices.at(i)
    if name.len in 1..1024 and name notin result: result.add name

proc activeDevice*(): string = $mixer.call("get_output_device")
proc chooseOutput*(name:string) =
  let target = if name.len > 0 and name in outputDevices(): name else: "Default"
  if target != activeDevice(): mixer.call("set_output_device",target)
proc peakDb*(): float =
  max(mixer.call("get_bus_peak_volume_left_db",0,0).number,
      mixer.call("get_bus_peak_volume_right_db",0,0).number)
proc setGain*(level:int) = musicNode.call("set_volume_db",volume(level))
proc musicActive*(): bool = audioRunning and musicNode.call("is_playing").boolean
proc musicEnded*(): bool = ended
proc musicPosition*(): int64 =
  if audioRunning: int64(musicNode.call("get_playback_position").number*1e6)
  else: 0'i64
proc stopMusic*() =
  musicNode.call("stop")
  musicNode.call("set_stream_paused", false)
  audioRunning = false
  ended = false
proc silence*() =
  stopMusic()
  for clip in clips: clip.call("stop")
proc freeSound*() =
  silence()
  reset musicNode
  reset mixer
  reset clips
proc fx*(which, level: int) =
  if level > 0:
    clips[which].call("set_volume_db", volume(level))
    clips[which].call("play")
proc setMusic*(data: seq[byte], ext: string) =
  streamReady = false
  let cls = case ext.toLowerAscii
    of ".mp3": "AudioStreamMP3"
    of ".ogg": "AudioStreamOggVorbis"
    of ".wav": "AudioStreamWAV"
    else: raise newException(ValueError, "Unsupported audio format")
  let stream = singleton("ClassDB").call("class_call_static", cls, "load_from_buffer", bytes(data))
  if stream.kind == 0 or stream.call("get_length").number <= 0:
    raise newException(ValueError, "Cannot decode " & ext & " music")
  audioLengthUs = int64(stream.call("get_length").number*1e6)
  if cls == "AudioStreamWAV": stream.call("set_loop_mode",0)
  else: stream.call("set_loop",false)
  musicNode.call("set_stream", stream)
  streamReady = true
proc cue*(speed: float, level: int, leadUs: int64) =
  stopMusic()
  clockUs = -leadUs
  stalled = 0
  previous = -1
  musicNode.call("set_volume_db", volume(level))
  musicNode.call("set_pitch_scale", speed)
  latency = int64(mixer.call("get_output_latency").number*1e6)
proc hold*(suspend: bool) =
  if audioRunning: musicNode.call("set_stream_paused", suspend)
proc seekMusic*(target: int64, offset: int) =
  clockUs = target
  let start = max(0.0, (target+offset*1000).float/1e6)
  musicNode.call("play", start)
  audioRunning = true
  previous = -1
  stalled = 0
proc advance*(dt, speed: float, offset: int): int64 =
  let incUs = int64(round(dt*speed*1e6))
  if not audioRunning:
    clockUs+=incUs
    if not ended and clockUs+offset*1000 >= 0:
      seekMusic(-offset.int64*1000,offset)
  elif not musicNode.call("is_playing").boolean:
    audioRunning = false
    ended = true
  else:
    let pos = int64(musicNode.call("get_playback_position").number*1e6)
    let since = int64(mixer.call("get_time_since_last_mix").number*1e6)
    if pos == previous: stalled+=dt
    else: stalled = 0
    previous = pos
    if stalled > 0.25: clockUs+=incUs
    else: clockUs = max(clockUs, correctedTimeUs(pos, since, latency, offset*1000, speed))
  clockUs
