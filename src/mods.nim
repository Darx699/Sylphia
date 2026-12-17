## Shared mod artwork for the library and replay HUD.
const modIcons = [
  (id: 12, asset: "mods/fire", size: 40.0),
  (id: 13, asset: "mods/flip-horizontal", size: 38.0),
  (id: 14, asset: "mods/flip-vertical", size: 38.0),
  (id: 16, asset: "mods/shield-check", size: 40.0),
  (id: 17, asset: "mods/lightning", size: 38.0),
  (id: 18, asset: "mods/lightning-slash", size: 38.0),
  (id: 19, asset: "mods/skull", size: 40.0),
  (id: 20, asset: "mods/pause-slash", size: 38.0)
]

const speedMarks = ["−−−", "−−", "−", "Normal", "+", "++", "+++", "++++"]

proc modText(en, fr, es: string): string =
  case languageId
  of 1: fr
  of 2: es
  else: en

proc speedDescription(rate: float): string =
  if rate == 1:
    result = modText("Original song speed", "Vitesse d’origine", "Velocidad original")
  else:
    result = $(round(abs(rate-1.0)*100.0).int) &
      (if rate < 1:
        modText("% slower", " % plus lent", " % más lento")
      else:
        modText("% faster", " % plus rapide", " % más rápido"))
  if selected in 0..<songs.len and current.durationUs > 0:
    result.add "   ·   " & modText("Duration", "Durée", "Duración") &
      "  " & stamp(round(current.durationUs.float/rate).int64)

proc initModAtlas() =
  # Optical centres in the 1254 px source. Slice once, before the first frame.
  const columns = [166,472,777,1084]
  const rows = [174,477,785,1088]
  let atlas = loadResource("res://art/mod-atlas.png")
  let img = atlas.call("get_image")
  if img.kind == 0 or img.call("get_width").integer != 1254:
    for i,item in modIcons:
      icons[item.asset] = loadResource("res://art/icons/" & item.asset & ".svg")
      icons["pace" & $i] = icons["play"]
      icons["preset" & $i] = icons["play"]
    return
  if img.call("is_compressed").boolean: discard img.call("decompress")
  img.call("convert",5) # RGBA8
  let db = singleton("ClassDB")
  proc registerIcon(key:string, tile:Gd, pixels:seq[byte]) =
    tile.call("set_data",256,256,false,5,bytes(pixels))
    tile.call("resize",96,96,4)
    tile.call("generate_mipmaps")
    icons[key] = db.call("class_call_static","ImageTexture","create_from_image",tile)

  for i in 0..15:
    let x = columns[i mod 4]
    let y = rows[i div 4]
    let tile = img.call("get_region",recti(x-128,y-128,256,256))
    var pixels = tile.call("get_data").byteData
    if pixels.len != 256*256*4: raise newException(ValueError,"Invalid mod atlas")
    # Mask the soft spill outside each speed medallion. Suppress the faint
    # backdrop between the lower glyphs so they blend into the glass.
    for j in 0..<65536:
      let a = 4*j+3
      if i < 8:
        let dx = j mod 256-128
        let dy = j div 256-128
        let edge = clamp((14900-dx*dx-dy*dy).float/520,0.0,1.0)
        pixels[a] = byte(pixels[a].float*edge)
      else:
        pixels[a] = byte(clamp((pixels[a].int-56)*255 div 196,0,255))
    let key = if i < 8: "pace" & $i else: modIcons[i-8].asset
    registerIcon(key,tile,pixels)
    if i < 8:
      # Replays keep the full medallion. For the picker, isolate the white
      # chevrons so the button itself supplies the only circular background.
      for j in 0..<65536:
        let dx = j mod 256-128
        let dy = j div 256-128
        let p = j*4
        let alpha = if dx*dx+dy*dy > 10609: 0 else: clamp((pixels[p].int-211)*255 div 38,0,255)
        for channel in 0..2: pixels[p+channel] = 255
        pixels[p+3] = byte(alpha)
      registerIcon("preset" & $i,tile,pixels)

proc speedIcon(i:int,x,y,size:float,c:Ink) =
  icon("pace" & $i,x,y,size,c)

proc modButton(i:int,y:float,action,asset:string,size:float,on:bool,offset=0.0):bool =
  let x = 310.0+i.float*83
  result = hot(x,y,76,76,action)
  glass(x+5,y+5,66,66,white.fade(if on: 0.146 elif result: 0.19 else: 0.085),33,
        if on: 30 else: 14)
  icon(asset,x+38+offset,y+38,size,if on: mint else: white)
  if on: disc(x+61,y+15,4,mint)

proc modValue(x:float,id:int) =
  let y = 447.0
  let enabled = id == 8 or not connected
  let active = numberId == id
  let over = enabled and hot(x+56,y,190,46,"number:" & $id)
  let col = if active and numberInvalid: peach elif active or over: mint else: white
  pickerField(x+56,y,190,active,over)
  if active and numberSelected: glass(x+71,y+8,160,30,mint.fade(0.13),9,0)
  let value = if active:
                if numberSelected: numberInput
                else: numberInput[0..<numberCaret] & "│" & numberInput[numberCaret..^1]
              elif id == 8: pref.rules.speed.fmt(2) & "×"
              elif pref.practiceMs == 0: tr("Off")
              else: numberLabel(46,numberSpec(46))
  rawCenter(x+60,y+29,182,value,18,col,heavy)
  pickerButton(x,y,46,46,"−","mod:-" & $id,false,enabled and (if id == 8: pref.rules.speed>0.25 else: pref.practiceMs>0))
  pickerButton(x+256,y,46,46,"+","mod:" & $id,false,enabled and (if id == 8: pref.rules.speed<4 else: pref.practiceMs<86_400_000))

proc modsPopup() =
  dismissOutside()
  discard hot(272,92,736,536,"keepMods")
  pickerPanel(272,92,736,536)
  label(310,147,"Mods",28,white,heavy)
  if selected in 0..<songs.len:
    rawLabel(410,145,current.mainTitle.short(40),16,dim,regular,412)
  pickerButton(850,113,119,44,"Reset","resetMods")
  let speed = pref.rules.speed
  var headingText = tr("Speed")
  var hintText = speedDescription(speed)
  for i,item in modIcons:
    let on = optionValue(item.id) == "On"
    if modButton(i,178,"mod:" & $item.id,item.asset,item.size-4,on):
      headingText = tr(optionName(item.id)) & "   ·   " & tr(optionValue(item.id))
      hintText = settingHint(item.id)
  label(310,297,"Speed",18,white,heavy)
  if selected in 0..<songs.len:
    right(740,297,224,stamp(round(current.durationUs.float/speed).int64),16,dim,regular)
  for i,rate in speedPresets:
    const opticalOffset = [1.5,1.0,-0.5,0.0,-0.5,-1.0,-1.0,-1.0]
    let on = abs(rate-speed) < 0.000001
    if modButton(i,310,"preset:" & $i,"preset" & $i,56,on,opticalOffset[i]):
      headingText = tr("Speed") & "   " & speedMarks[i] & "   ·   " & rate.fmt(2) & "×"
      hintText = speedDescription(rate)
  label(310,431,modText("Custom speed","Vitesse personnalisée","Velocidad personalizada"),17,dim)
  label(667,431,"Practice start",17,dim)
  modValue(310,8)
  modValue(667,46)
  if numberId >= 0 or (pointerY in 447.0..493.0 and pointerX in 667.0..969.0):
    let id = if numberId == 8: 8 else: 46
    headingText = tr(optionName(id))
    hintText = if id == 46 and connected: modText("Solo play only","Solo uniquement","Solo individual")
               elif id == 46: modText("Type seconds or m:ss. Set to 0 for a full run.","Secondes ou m:ss. 0 pour tout jouer.","Segundos o m:ss. Usa 0 para jugar desde el inicio.")
               else: numberRange(id)
  box(310,518,659,1,white.fade(0.095))
  rawLabel(310,557,headingText,17,mint,heavy,460)
  rawLabel(310,585,hintText,15,dim,regular,473)
  pickerButton(805,540,164,54,"Done","dismiss",true)
