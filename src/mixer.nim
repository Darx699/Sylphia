## Alt + wheel is handled ahead of pointer capture and list navigation.
var
  mixerUntil: float
  mixerChannel: int

const volumeLabels = ["Master volume","Music","Effects","Preview volume"]

proc volume(channel:int):var int =
  case channel
  of 1: return pref.music
  of 2: return pref.effects
  of 3: return pref.menu
  else: return pref.master

proc volumeWheel(e:Gd):bool =
  let wheel = e.call("get_button_index").integer
  if wheel notin [4,5] or not e.call("is_alt_pressed").boolean: return false
  if not e.call("is_pressed").boolean: return true
  if numberId >= 0: finishNumber(blur=true)
  let shift = e.call("is_shift_pressed").boolean
  let ctrl = e.call("is_ctrl_pressed").boolean
  mixerChannel = ord(shift)+2*ord(ctrl)
  if page != playing and time < mixerUntil and not shift and not ctrl and
      pointerX in 890.0..1218.0 and pointerY >= 121.0 and pointerY < 289.0:
    mixerChannel = int((pointerY-121)/42)
  let level = clamp(volume(mixerChannel)+(if wheel == 4: 2 else: -2),0,100)
  volume(mixerChannel) = level
  case mixerChannel
  of 0:
    singleton("AudioServer").call("set_bus_volume_db",0,if level == 0: -80.0 else: 20*log10(level/100))
  of 1:
    if not previewing: setGain(level)
  of 2:
    if page != playing: fx(0,level)
  of 3:
    if previewing: setGain(level)
  else: discard
  mixerUntil = time+1.85
  dirty()
  true

proc drawMixer() =
  if time >= mixerUntil: return
  let alpha = if pref.reduced: 1.0 else: clamp((mixerUntil-time)*5,0.0,1.0)
  let compact = page == playing
  let y = if compact: 155.0 else: 121.0
  glass(890,y-12,328,if compact: 66.0 else: 192.0,navy.fade(0.96*alpha),20,16)
  for i,name in volumeLabels:
    if compact and mixerChannel != i: continue
    let row = if compact: y else: y+42*i.float
    let active = mixerChannel == i or (not compact and pointerX in 890.0..1218.0 and
      pointerY >= row and pointerY < row+42)
    let ink = (if active: mint else: dim).fade(alpha)
    let amount = volume(i)
    label(912,row+19,name,15,ink,heavy,211)
    right(1131,row+19,65,$amount & "%",15,ink,regular)
    glass(912,row+29,284,4,white.fade(0.14*alpha),2,0)
    if amount > 0: glass(912,row+29,284*amount.float/100,4,ink,2,0)
