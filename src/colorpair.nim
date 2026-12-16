## Colour edits and file drops stay local until Apply.
import std/[math, os, strutils]
import profile

const maxPaletteBytes = 256 * 1024

type
  Hsv* = object
    h*, s*, v*: float
  PairDraft* = object
    selection*, slot*: int
    custom*: seq[int]
    hsv*: Hsv
  ImportedColors* = object
    values*: seq[int]
    ignored*: int

proc parseColors*(text: string): ImportedColors =
  ## Rhythia 2 accepts HTML colours and 'M' to mirror the interior of a ramp.
  ## Older Rhythia exports use comma-separated values without the hash.
  if text.len notin 1..maxPaletteBytes: raise newException(ValueError, "size")
  var mirror = false
  let first = if text.startsWith("\xEF\xBB\xBF"): 3 else: 0
  for item in text[first..^1].split(Whitespace + {',',';'}):
    if item.len == 0: continue
    if item in ["M","m"]:
      mirror = true
      continue
    let hex = if item[0] == '#': item[1..^1] else: item
    if hex.len notin [3,4,6,8] or not hex.allCharsInSet(HexDigits):
      inc result.ignored
      continue
    if result.values.len == maxPaletteColors: raise newException(ValueError, "limit")
    # Notes have their own opacity control. Preserve the RGB components only.
    let value = if hex.len <= 4: repeat(hex[0],2) & repeat(hex[1],2) & repeat(hex[2],2)
                else: hex[0..5]
    result.values.add parseHexInt(value)
  if result.values.len == 0: raise newException(ValueError, "empty")
  if mirror and result.values.len > 2:
    let last = result.values.high
    for i in countdown(last-1, 1):
      if result.values.len == maxPaletteColors: raise newException(ValueError, "limit")
      result.values.add result.values[i]

proc loadColors*(path: string): ImportedColors =
  if path.len notin 1..4096 or '\0' in path: raise newException(ValueError, "path")
  let filename = absolutePath(path).normalizedPath()
  if filename.startsWith("\\") or filename.startsWith("//") or
     filename.splitFile.ext.toLowerAscii notin [".txt",".colorset",".hex",".palette"] or
     symlinkExists(filename) or not fileExists(filename):
    raise newException(ValueError, "path")
  let file = open(filename, fmRead)
  defer: file.close()
  let size = file.getFileSize()
  if size notin 1'i64..int64(maxPaletteBytes): raise newException(ValueError, "size")
  var data = newString(int(size))
  if file.readBuffer(addr data[0],data.len) != data.len: raise newException(IOError, "read")
  parseColors(data)

func asRgb*(color: Hsv): int =
  let h = color.h*6
  for k in [5.0, 3.0, 1.0]:
    let c = (h+k) mod 6.0
    let level = color.v*(1-color.s*clamp(min(c,4.0-c),0.0,1.0))
    result = (result shl 8) or clamp(round(255*level).int,0,255)

func asHsv*(code: int, lastHue = 0.0): Hsv =
  let r = (code shr 16 and 255)/255
  let g = (code shr 8 and 255)/255
  let b = (code and 255)/255
  result.v = max(r,max(g,b))
  let delta = result.v - min(r,min(g,b))
  result.h = lastHue
  if delta == 0: return
  result.s = delta / result.v
  let sector = if result.v == r: (g-b)/delta
               elif result.v == g: 2+(b-r)/delta
               else: 4+(r-g)/delta
  result.h = (sector + (if sector < 0: 6.0 else: 0.0))/6

func colors*(d: PairDraft): seq[int] =
  if d.selection == customPalette: d.custom else: builtInPairs[d.selection]

func colorCount*(d: PairDraft): int =
  if d.selection == customPalette: d.custom.len else: builtInPairs[d.selection].len

proc selectSlot*(d: var PairDraft, slot: int) =
  d.slot = clamp(slot,0,d.colorCount-1)
  let code = if d.selection == customPalette: d.custom[d.slot] else: builtInPairs[d.selection][d.slot]
  d.hsv = asHsv(code, d.hsv.h)

proc startDraft*(p: Profile): PairDraft =
  result.selection = p.palette
  result.custom = p.customPair
  result.selectSlot(0)

proc editCustom(d: var PairDraft) =
  if d.selection != customPalette:
    d.custom = builtInPairs[d.selection]
    d.selection = customPalette

proc addColor*(d: var PairDraft) =
  if d.colorCount >= maxPaletteColors: return
  d.editCustom()
  let duplicate = d.custom[d.slot]
  d.custom.insert(duplicate, d.slot+1)
  d.selectSlot(d.slot+1)

proc removeColor*(d: var PairDraft) =
  if d.colorCount <= 1: return
  d.editCustom()
  d.custom.delete(d.slot)
  d.selectSlot(d.slot)

proc moveColor*(d: var PairDraft, delta: int) =
  if d.colorCount <= 1: return
  d.editCustom()
  let next = (d.slot+d.colorCount+delta) mod d.colorCount
  swap(d.custom[d.slot], d.custom[next])
  d.selectSlot(next)

proc recolor*(d: var PairDraft, color: Hsv) =
  d.editCustom()
  d.hsv = color
  d.custom[d.slot] = color.asRgb

proc setHex*(d: var PairDraft, value: string): bool =
  let s = value.strip()
  let key = if s.startsWith('#'): s[1..^1] else: s
  if key.len != 6 or not key.allCharsInSet(HexDigits): return false
  d.recolor(asHsv(parseHexInt(key), d.hsv.h))
  true

proc apply*(d: PairDraft, p: var Profile) =
  p.palette = d.selection
  p.customPair = d.custom
