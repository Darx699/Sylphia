## Modal editor. The preview renders in its own 3D world, outside the live chart.
const
  pickLeft = 274.0
  pickTop = 264.0
  pickWidth = 340.0
  pickHeight = 166.0
  hueY = 456.0

var
  draft, beforeHex: PairDraft
  dragging: string
  hexInput: string
  hexActive, hexError: bool
  satLayer, valueLayer, hueLayer, previewTexture: Gd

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
  dragging = ""
  hexActive = false
  hexError = false
  focus = -1
  popover = "palette"
  if not headless and hueLayer.kind == 0:
    satLayer = gradientLayer(rgb(0xffffff),rgb(0xffffff,0))
    valueLayer = gradientLayer(rgb(0,0),rgb(0),true)
    hueLayer = gradientLayer(rgb(0xff0000),rgb(0xff0000),hue=true)

proc pickerDrag(control: string) =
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
  of "sv", "hue":
    if not keyboardNav:
      dragging = cmd
      pickerDrag(cmd)
  of "swapPair":
    let pair = draft.colors
    draft.custom = [pair[1], pair[0]]
    draft.selection = customPalette
    draft.selectSlot(draft.slot)
  else:
    if cmd.startsWith("pair:"):
      draft.selection = parseInt(cmd[5..^1])
      draft.selectSlot(draft.slot)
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

proc pickerPopup() =
  targets.setLen(0)
  box(-2000,-1200,5280,3120,rgb(0x02030a,0.68))
  glass(240,101,800,518,rgb(0x141a29,0.985),30,18)
  label(274,153,"Palette",27,white,heavy,168)
  for i,name in paletteNames:
    let x = 450.0+i.float*141
    let selectedPair = draft.selection == i
    let over = hot(x,124,133,43,"pair:" & $i)
    let pair = if i == customPalette: draft.custom else: builtInPairs[i]
    glass(x,124,133,43,if selectedPair: mint.fade(0.13) elif over: white.fade(0.13) else: white.fade(0.055),16,if selectedPair: 30 else: 7)
    disc(x+18,145.5,7,rgb(pair[0]))
    disc(x+30,145.5,7,rgb(pair[1]))
    center(x+42,151,82,name,15,if selectedPair: mint else: white)
  let pair = draft.colors
  for i,name in ["First colour","Second colour"]:
    let x = pickLeft+i.float*175
    let picked = i == draft.slot
    let over = hot(x,190,165,54,"slot:" & $i)
    glass(x,190,165,54,white.fade(if picked or over: 0.12 else: 0.05),15,if picked: 38 else: 8)
    disc(x+27,217,14,rgb(pair[i]))
    if picked: ring(x+27,217,17,white,1.5)
    label(x+52,222,name,16,if picked: white else: dim,heavy,104)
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
  button(495,482,119,45,"Swap","swapPair")
  glass(641,190,365,337,rgb(0x05070c),20,10)
  if previewTexture.kind != 0: picture(previewTexture,647,226,353,292)
  disc(664,215,4,mint)
  label(677,220,"Live preview",15,dim,regular,260)
  label(274,578,if hexError: "Use six hex digits" else: "Select a colour and drag to adjust it.",
      16,if hexError: peach else: dim,regular,418)
  button(709,548,133,47,"Cancel","dismiss")
  button(854,548,152,47,"Apply","applyPair",true)
