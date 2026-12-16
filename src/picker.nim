## Modal editor. The preview renders in its own 3D world, outside the live chart.
const
  pickLeft = 274.0
  pickTop = 264.0
  pickWidth = 340.0
  pickHeight = 166.0
  hueY = 456.0
  stripLeft = 658.0
  stripWidth = 331.0
  swatchesPerPage = 6

var
  draft, beforeHex: PairDraft
  dragging: string
  hexInput: string
  hexActive, hexError: bool
  dropMessage: string
  dropWarning: bool
  satLayer, valueLayer, hueLayer, previewTexture: Gd

proc paletteText(en, fr, es: string): string =
  case languageId
  of 1: fr
  of 2: es
  else: en

proc paletteStrip(colors: openArray[int], x,y,w,h: float) =
  # Bound the draw count even for a 4,096-colour gradient.
  let count = min(w.int, colors.len)
  for i in 0..<count:
    let start = (i*w.int) div count
    let stop = ((i+1)*w.int) div count
    let index = i*colors.high div max(1,count-1)
    box(x+start.float,y,(stop-start).float,h,rgb(colors[index]))

proc gradientLayer(a,b: Ink, vertical = false, hue = false): Gd =
  let gradient = create("Gradient")
  gradient.call("set_color",0,a)
  gradient.call("set_color",1,b)
  if hue:
    for i in 1..5:
      gradient.call("add_point",i/6,rgb(Hsv(h:i/6,s:1,v:1).asRgb))
  result = create("GradientTexture2D")
  result.call("set_width",if vertical: 1 else: 512)
  result.call("set_height",if vertical: 256 else: 1)
  result.call("set_fill_from",vec(0,0))
  result.call("set_fill_to",if vertical: vec(0,1) else: vec(1,0))
  result.call("set_gradient",gradient)

proc beginPicker() =
  draft = startDraft(pref)
  dropMessage = ""
  dropWarning = false
  dragging = ""
  hexActive = false
  hexError = false
  focus = -1
  popover = "palette"
  if not headless and hueLayer.kind == 0:
    satLayer = gradientLayer(rgb(0xffffff),rgb(0xffffff,0))
    valueLayer = gradientLayer(rgb(0,0),rgb(0),true)
    hueLayer = gradientLayer(rgb(0xff0000),rgb(0xff0000),hue=true)

proc dropColors(paths: seq[string]) =
  if popover != "palette": return
  dragging = ""
  dropWarning = true
  if paths.len != 1:
    dropMessage = paletteText("Drop one colour set at a time.", "Dépose une seule palette à la fois.",
      "Suelta una sola paleta a la vez.")
    return
  try:
    let loaded = loadColors(paths[0])
    draft = PairDraft(selection: customPalette, custom: loaded.values)
    draft.selectSlot(0)
    hexActive = false
    hexError = false
    focus = -1
    dropWarning = loaded.ignored > 0
    dropMessage = $loaded.values.len & paletteText(" colours loaded", " couleurs chargées", " colores cargados")
    if dropWarning:
      dropMessage.add "  ·  " & $loaded.ignored & paletteText(" invalid entries skipped",
        " valeurs invalides ignorées", " valores no válidos omitidos")
  except CatchableError as err:
    dropMessage = case err.msg
      of "limit": paletteText("Limit of 4,096 colours including mirroring.", "Maximum de 4 096 couleurs, miroir inclus.",
        "Máximo de 4096 colores, incluido el reflejo.")
      of "size": paletteText("Choose a non-empty file up to 256 KiB.", "Choisis un fichier non vide de 256 Kio maximum.",
        "Elige un archivo no vacío de hasta 256 KiB.")
      else: paletteText("Choose a local TXT set with hex colours.", "Choisis un fichier TXT local de couleurs hexadécimales.",
        "Elige un TXT local con colores hexadecimales.")

proc pickerDrag(control: string) =
  if control == "colorStrip":
    let t = clamp((pointerX-stripLeft)/stripWidth,0.0,1.0)
    draft.selectSlot(int(t*draft.colorCount.float))
    return
  var hsv = draft.hsv
  let x = clamp((pointerX-pickLeft)/pickWidth,0.0,1.0)
  if control == "hue":
    hsv.h = x
  else:
    hsv.s = x
    hsv.v = clamp(1-(pointerY-pickTop)/pickHeight,0.0,1.0)
  draft.recolor(hsv)

proc pickerAction(cmd: string) =
  dragging = ""
  if cmd == "dismiss":
    popover = ""
    focus = -1
    return
  if hexActive and hexInput.len > 0 and not draft.setHex(hexInput):
    hexError = true
    if cmd == "applyPair": return
    draft = beforeHex
  hexActive = false
  hexError = false
  case cmd
  of "applyPair":
    draft.apply(pref)
    dirty()
    popover = ""
    focus = -1
  of "editHex":
    beforeHex = draft
    hexActive = true
    hexInput = ""
  of "sv", "hue", "colorStrip":
    if not keyboardNav:
      dragging = cmd
      pickerDrag(cmd)
  of "swapPair", "moveRight": draft.moveColor(1)
  of "moveLeft": draft.moveColor(-1)
  of "addColor":
    draft.addColor()
    dropMessage = ""
  of "removeColor":
    draft.removeColor()
    dropMessage = ""
  of "prevColor": draft.selectSlot(draft.slot-1)
  of "nextColor": draft.selectSlot(draft.slot+1)
  else:
    if cmd.startsWith("pair:"):
      draft.selection = parseInt(cmd[5..^1])
      draft.selectSlot(draft.slot)
      dropMessage = ""
    elif cmd.startsWith("slot:"):
      draft.selectSlot(parseInt(cmd[5..^1]))

proc pickerKey(code, unicode:int, shift, ctrl:bool):bool =
  if hexActive:
    if code == 4194305:
      draft = beforeHex
      hexActive = false
      hexError = false
    elif code in [4194306,4194309]:
      hexError = hexInput.len > 0 and not draft.setHex(hexInput)
      hexActive = hexError
      if not hexActive and code == 4194306: return false
    else:
      if code == 4194308 and hexInput.len > 0: hexInput.setLen(hexInput.len-1)
      elif ctrl and code == 86:
        let pasted = ($singleton("DisplayServer").call("clipboard_get")).strip()
        let cleaned = if pasted.startsWith('#'): pasted[1..^1] else: pasted
        hexInput = if cleaned.len == 6 and cleaned.allCharsInSet(HexDigits): cleaned.toUpperAscii else: ""
        if hexInput.len == 0:
          hexError = true
          return true
      elif unicode in 0..127 and char(unicode) in HexDigits and hexInput.len < 6:
        hexInput.add char(unicode).toUpperAscii
      draft = beforeHex
      hexError = hexInput.len >= 6 and not draft.setHex(hexInput)
    return true
  if code in [4194317,4194318,4194323,4194324]:
    case code
    of 4194317: draft.selectSlot(0)
    of 4194318: draft.selectSlot(draft.colorCount-1)
    of 4194323: draft.selectSlot(draft.slot-swatchesPerPage)
    else: draft.selectSlot(draft.slot+swatchesPerPage)
    return true
  if keyboardNav and focus in 0..<targets.len and code in [4194319,4194320,4194321,4194322]:
    let cmd = targets[focus].action
    if cmd in ["hue","sv"]:
      let step = (if shift: 0.1 else: 0.01)*(if code in [4194319,4194322]: -1.0 else: 1.0)
      var color = draft.hsv
      if cmd == "hue": color.h = clamp(color.h+step,0.0,1.0)
      elif code in [4194319,4194321]: color.s = clamp(color.s+step,0.0,1.0)
      else: color.v = clamp(color.v+step,0.0,1.0)
      draft.recolor(color)
      return true
  if code in [4194319,4194321]:
    let step = if code == 4194319: -1 else: 1
    if ctrl: draft.moveColor(step)
    else: draft.selectSlot(draft.slot+step)
    return true

proc pickerPopup() =
  targets.setLen(0)
  box(-2000,-1200,5280,3120,rgb(0x02030a,0.68))
  glass(240,48,800,575,rgb(0x141a29,0.985),30,18)
  label(274,99,"Palette",27,white,heavy,168)
  for i,name in paletteNames:
    let x = 450.0+i.float*141
    let selectedPair = draft.selection == i
    let over = hot(x,70,133,43,"pair:" & $i)
    let pair = if i == customPalette: draft.custom else: builtInPairs[i]
    glass(x,70,133,43,if selectedPair: mint.fade(0.13) elif over: white.fade(0.13) else: white.fade(0.055),16,if selectedPair or over: 30 else: 7)
    if pair.len == 2:
      disc(x+18,91.5,7,rgb(pair[0]))
      disc(x+30,91.5,7,rgb(pair[1]))
    else:
      paletteStrip(pair,x+12,84,25,15)
    center(x+42,97,82,name,15,if selectedPair: mint else: white)
  let pair = draft.colors
  let count = pair.len
  let first = (draft.slot div swatchesPerPage)*swatchesPerPage
  let shown = min(swatchesPerPage,count-first)
  rawLabel(274,159,paletteText("Colour ", "Couleur ", "Color ") & $(draft.slot+1) & " / " & $count,17,white,heavy,144)
  button(427,132,90,42,paletteText("+ Add","+ Ajouter","+ Añadir"),"addColor",false,count < maxPaletteColors)
  button(525,132,89,42,paletteText("Remove","Retirer","Quitar"),"removeColor",false,count > 1)
  button(274,194,36,46,"‹","prevColor",false,draft.slot > 0)
  button(578,194,36,46,"›","nextColor",false,draft.slot < count-1)
  let step = 264.0 / shown.float
  for i in first..<first+shown:
    let x = 312.0+(i-first).float*step
    let picked = i == draft.slot
    let over = hot(x,190,step,54,"slot:" & $i)
    let mx = x+step/2
    if over: glass(x+2,193,step-4,48,white.fade(0.14),14,15)
    disc(mx,217,15,white.fade(0.28))
    disc(mx,217,14,rgb(pair[i]))
    if picked: ring(mx,217,18,white,2)
  let hsv = draft.hsv
  discard hot(pickLeft,pickTop,pickWidth,pickHeight,"sv")
  box(pickLeft,pickTop,pickWidth,pickHeight,rgb(Hsv(h:hsv.h,s:1,v:1).asRgb))
  picture(satLayer,pickLeft,pickTop,pickWidth,pickHeight)
  picture(valueLayer,pickLeft,pickTop,pickWidth,pickHeight)
  frame(pickLeft,pickTop,pickWidth,pickHeight,white.fade(0.15))
  let x = pickLeft+pickWidth*hsv.s
  let y = pickTop+pickHeight*(1-hsv.v)
  ring(x,y,8,navy.fade(0.7),4)
  ring(x,y,8,rgb(0xffffff),2)
  discard hot(pickLeft,hueY-13,pickWidth,26,"hue")
  picture(hueLayer,pickLeft,hueY-6,pickWidth,12)
  let hx = pickLeft+hsv.h*pickWidth
  disc(hx,hueY,10,navy)
  disc(hx,hueY,9,white)
  disc(hx,hueY,6.5,rgb(Hsv(h:hsv.h,s:1,v:1).asRgb))
  let over = hot(274,482,209,45,"editHex")
  glass(274,482,209,45,white.fade(if hexActive or over: 0.13 else: 0.06),15,if hexActive: 36 else: 9)
  rawLabel(292,510,"HEX",14,dim,heavy)
  let code = if hexActive: hexInput & "│" else: toHex(pair[draft.slot],6)
  rawLabel(352,511,"#" & code,17,if hexError: peach else: white,heavy,120)
  if count <= 2:
    button(495,482,119,45,"Swap","swapPair",false,count > 1)
  else:
    button(495,482,56,45,"←","moveLeft")
    button(558,482,56,45,"→","moveRight")
  glass(641,132,365,395,rgb(0x05070c),20,10)
  if previewTexture.kind != 0: picture(previewTexture,647,217,353,300)
  disc(664,157,4,mint)
  label(677,162,"Live preview",15,dim,regular,145)
  rawLabel(822,162,paletteText("Drag to select","Glisse pour choisir","Arrastra para elegir"),14,dim,regular,167,2)
  let overStrip = hot(stripLeft,171,stripWidth,40,"colorStrip")
  paletteStrip(pair,stripLeft,179,stripWidth,23)
  frame(stripLeft-1,178,stripWidth+2,25,white.fade(if overStrip: 0.7 else: 0.22))
  let mark = stripLeft+(draft.slot.float+0.5)*stripWidth/count.float
  frame(mark-3,175,6,31,navy,4)
  frame(mark-3,175,6,31,white,2)
  rawLabel(274,565,paletteText("Drop a Rhythia or SS+ colour set here (.txt).",
    "Dépose une palette Rhythia ou SS+ ici (.txt).",
    "Suelta aquí una paleta de Rhythia o SS+ (.txt)."),16,white,regular,418)
  let tip = if hexError: tr("Use six hex digits")
            elif dropMessage.len > 0: dropMessage
            else: paletteText("← → select   ·   Ctrl + ← → reorder", "← → choisir   ·   Ctrl + ← → déplacer",
              "← → elegir   ·   Ctrl + ← → mover")
  rawLabel(274,588,tip,15,if hexError or (dropWarning and dropMessage.len > 0): peach else: dim,regular,418)
  button(709,548,133,47,"Cancel","dismiss")
  button(854,548,152,47,"Apply","applyPair",true)
