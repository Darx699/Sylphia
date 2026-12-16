## Colour edits stay local until the user applies the pair.
import std/[math, strutils]
import profile

type
  Hsv* = object
    h*, s*, v*: float
  PairDraft* = object
    selection*, slot*: int
    custom*: array[2,int]
    hsv*: Hsv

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

func colors*(d: PairDraft): array[2,int] =
  if d.selection == customPalette: d.custom else: builtInPairs[d.selection]

proc selectSlot*(d: var PairDraft, slot: int) =
  d.slot = slot
  d.hsv = asHsv(d.colors[slot],d.hsv.h)

proc startDraft*(p: Profile): PairDraft =
  result.selection = p.palette
  result.custom = p.customPair
  result.selectSlot(0)

proc recolor*(d: var PairDraft, color: Hsv) =
  d.custom = d.colors
  d.selection = customPalette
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
