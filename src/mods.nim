## Phosphor duotone glyphs. Balance optical sizes within identical hit targets.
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

proc lastModTargetHot(): bool =
  if keyboardNav: focus == targets.high
  else: targets[^1].contains(pointerX,pointerY)

proc modsPopup() =
  targets.setLen(0)
  discard hot(0,0,1280,720,"dismiss")
  box(-2000,-1200,5280,3120,rgb(0x02030a,0.65))
  glass(320,136,640,448,rgb(0x141a29,0.955),30,18)
  label(356,184,"Mods",27,white,heavy,295)
  let speed = pref.rules.speed
  var headingText = tr("Speed") & "   " & speed.fmt(2) & "×"
  var hintText = speedDescription(speed)
  button(812,155,112,40,"Reset","resetMods")
  if lastModTargetHot():
    headingText = tr("Reset")
    hintText = modText("Clear these modifiers and return to normal speed.",
      "Désactive ces modificateurs et rétablis la vitesse d’origine.",
      "Desactiva los modificadores y recupera la velocidad original.")

  for i,item in modIcons:
    let x = 356.0+i.float*72
    let on = optionValue(item.id) == "On"
    let over = hot(x,207,64,64,"mod:" & $item.id)
    if over:
      headingText = tr(optionName(item.id)) & "   ·   " & tr(optionValue(item.id))
      hintText = settingHint(item.id)
    let fill = if on: mint.fade(if over: 0.26 else: 0.15)
               elif over: white.fade(0.16) else: white.fade(0.065)
    glass(x,207,64,64,fill,17,if on: 29 elif over: 18 else: 8)
    icon(item.asset, x+32,239,item.size,if on: mint else: white)
    if on: disc(x+53,218,3,mint)

  label(356,306,"Speed",17,white,heavy,220)
  if selected in 0..<songs.len and current.durationUs > 0:
    right(652,306,272,stamp(round(current.durationUs.float/speed).int64),16,dim,regular)
  for i,rate in speedPresets:
    let x = 356.0+i.float*72
    let on = abs(rate-speed) < 0.000001
    let over = hot(x,324,64,62,"preset:" & $i)
    if over:
      headingText = tr("Speed") & "   " & speedMarks[i] & "   ·   " & rate.fmt(2) & "×"
      hintText = speedDescription(rate)
    let fill = if on: mint elif over: white.fade(0.17) else: white.fade(0.06)
    glass(x,324,64,62,fill,15,if on: 0 elif over: 19 else: 8)
    rawCenter(x+4,350,56,speedMarks[i],if i==3: 15 else: 18,if on: navy else: white)
    rawCenter(x+3,373,58,rate.fmt(2) & "×",14,if on: navy else: dim,regular)

  # An anchored tooltip keeps every control visible during mouse or Tab navigation.
  button(356,503,48,48,"−","mod:-8",false,speed>0.25)
  let slower = speed>0.25 and lastModTargetHot()
  rawCenter(405,534,135,speed.fmt(2) & "×",20,white)
  button(541,503,48,48,"+","mod:8",false,speed<4)
  if slower or (speed<4 and lastModTargetHot()):
    headingText = modText("Custom speed","Vitesse personnalisée","Velocidad personalizada")
    hintText = modText("Fine-tune playback in 0.05× steps, from 0.25× to 4×.",
      "Ajuste la vitesse par pas de 0,05×, de 0,25× à 4×.",
      "Ajusta la velocidad en pasos de 0,05×, de 0,25× a 4×.")
  button(750,503,174,48,"Done","dismiss",true)
  if lastModTargetHot():
    headingText = tr("Done")
    hintText = modText("Keep these settings and return to the library.",
      "Garde ces réglages et retourne à la bibliothèque.",
      "Guarda estos ajustes y vuelve a la biblioteca.")
  glass(356,403,568,81,navy.fade(0.44),16,6)
  rawLabel(376,434,headingText,17,mint,heavy,528)
  rawLabel(376,462,hintText,16,white,regular,528)
