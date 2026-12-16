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
    return
  if img.call("is_compressed").boolean: discard img.call("decompress")
  img.call("convert",5) # RGBA8
  let db = singleton("ClassDB")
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
    tile.call("set_data",256,256,false,5,bytes(pixels))
    tile.call("resize",96,96,4)
    tile.call("generate_mipmaps")
    let key = if i < 8: "pace" & $i else: modIcons[i-8].asset
    icons[key] = db.call("class_call_static","ImageTexture","create_from_image",tile)

proc speedIcon(i:int,x,y,size:float,c:Ink) =
  icon("pace" & $i,x,y,size,c)

proc modValue(x:float,id:int) =
  let y = 447.0
  let enabled = id == 8 or not connected
  let active = numberId == id
  let over = enabled and hot(x+55,y,170,44,"number:" & $id)
  let col = if active and numberInvalid: peach elif active or over: mint else: white
  glass(x+55,y,170,44,col.fade(if active or over: 0.13 else: 0.05),13,if active: 34 else: 6)
  if active and numberSelected: glass(x+71,y+7,138,30,mint.fade(0.13),9,0)
  let value = if active:
                if numberSelected: numberInput
                else: numberInput[0..<numberCaret] & "│" & numberInput[numberCaret..^1]
              elif id == 8: pref.rules.speed.fmt(2) & "×"
              elif pref.practiceMs == 0: tr("Off")
              else: numberLabel(46,numberSpec(46))
  rawCenter(x+58,y+29,164,value,18,col,heavy)
  button(x,y,45,44,"−","mod:-" & $id,false,enabled and (if id == 8: pref.rules.speed>0.25 else: pref.practiceMs>0))
  button(x+235,y,45,44,"+","mod:" & $id,false,enabled and (if id == 8: pref.rules.speed<4 else: pref.practiceMs<86_400_000))

proc modsPopup() =
  dismissOutside()
  box(-2000,-1200,5280,3120,rgb(0x02030a,0.62))
  discard hot(272,92,736,536,"keepMods")
  glass(272,92,736,536,rgb(0x111726,0.965),32,18)
  label(310,147,"Mods",30,white,heavy)
  button(849,112,118,43,"Reset","resetMods")
  let speed = pref.rules.speed
  var headingText = tr("Speed") & "   " & speed.fmt(2) & "×"
  var hintText = speedDescription(speed)
  for i,item in modIcons:
    let x = 310.0+i.float*83.0
    let on = optionValue(item.id) == "On"
    let over = hot(x,178,76,76,"mod:" & $item.id)
    if over:
      headingText = tr(optionName(item.id)) & "   ·   " & tr(optionValue(item.id))
      hintText = settingHint(item.id)
    let ink = if on: mint else: white
    glass(x,178,76,76,ink.fade(if on: 0.16 elif over: 0.115 else: 0.048),21,if on: 43 elif over: 22 else: 6)
    icon(item.asset,x+38,215,item.size+2,ink.fade(if over or on: 1.0 else: 0.88))
    if on: glass(x+29,244,18,3,mint,1,0)
  label(310,297,"Speed",18,white,heavy)
  if selected in 0..<songs.len:
    right(740,297,224,stamp(round(current.durationUs.float/speed).int64),16,dim,regular)
  for i,rate in speedPresets:
    let x = 310.0+i.float*83
    let on = abs(rate-speed) < 0.000001
    let over = hot(x,310,76,78,"preset:" & $i)
    if over:
      headingText = tr("Speed") & "   " & speedMarks[i] & "   ·   " & rate.fmt(2) & "×"
      hintText = speedDescription(rate)
    let ink = if on: mint elif over: white else: dim
    if on or over: glass(x,310,76,78,ink.fade(0.10),18,if on: 26 else: 0)
    speedIcon(i,x+38,336,39,ink)
    rawCenter(x+2,378,72,rate.fmt(2) & "×",15,ink,if on: heavy else: regular)
  label(310,431,modText("Custom speed","Vitesse personnalisée","Velocidad personalizada"),17,dim)
  label(686,431,"Practice start",17,dim)
  modValue(310,8)
  modValue(686,46)
  if numberId >= 0 or (pointerY in 440.0..495.0 and pointerX in 686.0..966.0):
    let id = if numberId == 8: 8 else: 46
    headingText = tr(optionName(id))
    hintText = if id == 46 and connected: modText("Solo play only","Solo uniquement","Solo individual")
               elif id == 46: modText("Type seconds or m:ss. Set to 0 for a full run.","Secondes ou m:ss. 0 pour tout jouer.","Segundos o m:ss. Usa 0 para jugar desde el inicio.")
               else: numberRange(id)
  box(310,518,656,1,white.fade(0.095))
  rawLabel(310,557,headingText,17,mint,heavy,460)
  rawLabel(310,585,hintText,15,dim,regular,473)
  button(807,542,159,51,"Done","dismiss",true)
