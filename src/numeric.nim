## Numeric controls use display units for entry, limits and validation.
## This is included after adjust() so direct entry can share its side effects.
type NumberSpec = object
  value, low, high: float
  unit: string
  digits: int

var
  numberId = -1
  numberInput, initialNumber: string
  numberCaret: int
  numberSelected, numberInvalid: bool

proc numberSpec(id: int, write = false, amount = 0.0): NumberSpec =
  template bindNumber(field, lo, hi: untyped, unitText = "", places = 6, scale = 1.0) =
    result = NumberSpec(value: field.float * scale, low: lo.float, high: hi.float,
      digits: places, unit: unitText)
    if write:
      when field is SomeInteger: field = typeof(field)(round(amount / scale))
      else: field = amount / scale
  case id
  of 0: bindNumber(pref.music,0,100,"%",0)
  of 1: bindNumber(pref.effects,0,100,"%",0)
  of 2: bindNumber(pref.offset,-2000,2000," ms",0)
  of 3: bindNumber(pref.sensitivity,0.01,10)
  of 8: bindNumber(pref.rules.speed,0.25,4,"x")
  of 9: bindNumber(pref.rules.windowUs,5,250," ms",3,0.001)
  of 10: bindNumber(pref.rules.hitbox,0.05,5)
  of 21: bindNumber(pref.noteScale,0.05,10)
  of 22: bindNumber(pref.cursorScale,0.05,10)
  of 23: bindNumber(pref.approach,0.05,120)
  of 29: bindNumber(pref.parallax,0,50)
  of 33: bindNumber(pref.targetFps,0,1000," fps",0)
  of 34: bindNumber(pref.renderScale,25,200,"%",4,100.0)
  of 36: bindNumber(pref.fov,30,150,"°")
  of 40: bindNumber(pref.master,0,100,"%",0)
  of 41: bindNumber(pref.menu,0,100,"%",0)
  of 46: bindNumber(pref.practiceMs,0,86400," s",3,0.001)
  of 48: bindNumber(pref.spawnDistance,1,200)
  of 49: bindNumber(pref.fadeLength,0,100,"%",4,100.0)
  of 50: bindNumber(pref.noteOpacity,0,100,"%",4,100.0)
  of 51: bindNumber(pref.spinX,-3600,3600,"°/s")
  of 52: bindNumber(pref.spinY,-3600,3600,"°/s")
  of 53: bindNumber(pref.spinZ,-3600,3600,"°/s")
  of 61: bindNumber(pref.gridParallax,0,50)
  of 62: bindNumber(pref.uiParallax,0,50)
  of 63: bindNumber(pref.edgeDrift,0,10)
  of 66: bindNumber(pref.trailTime,0,10000," ms",3,1000.0)
  of 67: bindNumber(pref.trailDetail,1,256,"",0)
  of 70: bindNumber(pref.cursorSpin,-3600,3600,"°/s")
  of 84: bindNumber(pref.absoluteScale,0.05,10,"x")
  of 89:
    let rates = [240,120,60]
    result = NumberSpec(value: rates[pref.replayMode].float,low: 60,high: 240,unit: " Hz")
    if write: pref.replayMode = rates.find(int(amount))
  of 90: bindNumber(pref.replayLimit,0,100000,"",0)
  of 91: bindNumber(pref.trailAlpha,0,100,"%",4,100.0)
  of 92: bindNumber(pref.trailSize,5,300,"%",4,100.0)
  of 96: bindNumber(pref.uiScale,75,135,"%",4,100.0)
  of 101: bindNumber(pref.ghostStrength,0,100,"%",4,100.0)
  else: discard

func compactNumber(v: float, places = 6): string =
  if places == 0: return $round(v).int
  result = formatFloat(v,ffDecimal,places)
  result.trimZeros()

func numberText(id: int, spec: NumberSpec): string =
  if id == 46:
    let ms = round(spec.value*1000).int
    result = $(ms div 60000) & ":" & align($(ms div 1000 mod 60),2,'0')
    if ms mod 1000 > 0: result.add "." & align($(ms mod 1000),3,'0')
  else:
    result = compactNumber(spec.value,spec.digits)

proc numberLabel(id:int, spec:NumberSpec): string =
  if spec.value == 0 and id in [33,46,90]: return tr(optionValue(id))
  result = numberText(id,spec)
  if id != 46: result.add spec.unit

proc numberRange(id:int): string =
  let spec = numberSpec(id)
  if id == 89: return "60 / 120 / 240 Hz"
  if id == 46: return "0 – 86400 s  /  mm:ss"
  result = compactNumber(spec.low) & " – " & compactNumber(spec.high) & spec.unit
  if id in [33,90]: result.add "   ·   0 = " & tr(if id == 33: "Uncapped" else: "Auto")

proc numberVisible(id:int):bool =
  (page == configPage and id in visibleSettings) or
    (page == libraryPage and popover == "mods" and id in [8,46])

proc beginNumber(id:int) =
  let spec = numberSpec(id)
  if spec.high == 0 or not numberVisible(id): return
  numberId = id
  initialNumber = numberText(id,spec)
  numberInput = initialNumber
  numberSelected = true
  numberInvalid = false
  numberCaret = numberInput.len
  for i,t in targets:
    if t.action == "number:" & $id:
      focus = i
      break

proc parseNumber(id:int, text:string, value:var float):bool =
  let spec = numberSpec(id)
  var s = text.replace(',','.')
  if s.len == 0 or s.len > 16: return false
  if s[0] in {'+','-'}:
    if spec.low >= 0 and s[0] == '-': return false
  var minutes = 0
  let colon = s.find(':')
  if colon >= 0:
    if id != 46 or colon notin 1..4 or not s[0..<colon].allCharsInSet(Digits): return false
    minutes = parseInt(s[0..<colon])
    s = s[colon+1..^1]
    if s.len == 0 or s[0] in {'+','-'}: return false
  if not s.allCharsInSet(Digits + {'+','-','.'}): return false
  let dot = s.find('.')
  if dot != -1 and (spec.digits == 0 or s.len-dot-1 > spec.digits): return false
  try: value = parseFloat(s)
  except ValueError: return false
  if colon >= 0:
    if value >= 60: return false
    value += float(minutes*60)
  if id == 89 and value notin [60.0,120.0,240.0]: return false
  value in spec.low..spec.high

proc finishNumber(blur = false):bool {.discardable.} =
  if numberId < 0: return true
  let id = numberId
  if not numberVisible(id) or numberInput == initialNumber:
    numberId = -1
    return true
  var value:float
  if not parseNumber(id,numberInput,value):
    numberInvalid = true
    if blur: numberId = -1
    else: numberSelected = true
    return false
  numberId = -1
  discard numberSpec(id,true,value)
  optionChanged(id)
  true

proc checkNumberFocus(n:Gd) =
  if numberId < 0: return
  if not numberVisible(numberId) or (not headless and "--verify" notin args and not n.call("get_window").call("has_focus").boolean):
    finishNumber(blur=true)

proc numberKey(code, unicode:int, ctrl:bool):bool =
  if numberId < 0: return false
  if not numberVisible(numberId):
    numberId = -1
    return false
  if code == escKey:
    numberId = -1
    return true
  if code in [enterKey,4194310,4194306]:
    let ok = finishNumber()
    return code != 4194306 or not ok
  result = true
  template deleteSelection() =
    if numberSelected:
      numberCaret = 0
      numberInput = ""
      numberSelected = false
  if ctrl and code == 65:
    numberSelected = true
    return
  if ctrl and code in [67,88]:
    singleton("DisplayServer").call("clipboard_set",numberInput)
    if code == 88:
      numberSelected = true
      deleteSelection()
    return
  if code in [4194317,4194318,4194319,4194321]:
    if code == 4194317: numberCaret = 0
    elif code == 4194318: numberCaret = numberInput.len
    elif code == 4194319: numberCaret = if numberSelected: 0 else: max(0,numberCaret-1)
    else: numberCaret = if numberSelected: numberInput.len else: min(numberInput.len,numberCaret+1)
    numberSelected = false
    return
  numberInvalid = false
  if code in [4194308,4194312]:
    if numberSelected: deleteSelection()
    elif code == 4194308 and numberCaret > 0:
      dec numberCaret
      numberInput.delete(numberCaret..numberCaret)
    elif code == 4194312 and numberCaret < numberInput.len:
      numberInput.delete(numberCaret..numberCaret)
    return
  var insertText: string
  if ctrl and code == 86:
    let unit = numberSpec(numberId).unit.strip()
    insertText = ($singleton("DisplayServer").call("clipboard_get")).strip()
    if unit.len > 0 and insertText.endsWith(unit):
      insertText.setLen(insertText.len-unit.len)
      insertText = insertText.strip()
  elif not ctrl and unicode in 0..127:
    insertText = $char(unicode)
  let allowed = if numberId == 46: Digits + {'.',',',':'} else: Digits + {'.',',','+','-'}
  if insertText.len notin 1..16 or not insertText.allCharsInSet(allowed):
    if ctrl and code == 86: numberInvalid = true
    return
  deleteSelection()
  if insertText.len+numberInput.len > 16: return
  numberInput.insert(insertText,numberCaret)
  numberCaret += insertText.len
