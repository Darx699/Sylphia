## Immediate mode drawing on the Redot CanvasItem. Coordinates are 1280 × 720.
import std/[math, strutils, tables]
from std/unicode import runeLen, runeSubStr
import redot
import ./locale
export locale

type
  Face* = enum regular, heavy, light
  Target* = object
    x*, y*, w*, h*: float
    action*: string
var
  canvas*: Gd
  textZoom* = 1.0
  fonts: array[Face, Gd]
  art*: array[5, Gd]

  pointerX*, pointerY*: float
  targets*: seq[Target]
  focus* = -1
  keyboardNav*: bool
  widths: Table[(string, int, Face), float]

func rgb*(hex: int, a = 1.0): Ink =
  Ink(r: ((hex shr 16 and 255)/255).float32, g: ((hex shr 8 and 255)/255).float32,
    b: ((hex and 255)/255).float32, a: a.float32)
func fade*(c: Ink, a: float): Ink =
  result = c
  result.a = (c.a.float*clamp(a, 0.0, 1.0)).float32
const
  mint* = rgb(0x94f8e1)
  white* = rgb(0xf4f8ff)
  dim* = rgb(0xb4bfcd)
  navy* = rgb(0x090b14)
  panel* = rgb(0x14223e, 0.94)
  lilac* = rgb(0xbfaaff)
  peach* = rgb(0xff9f9e)
  yellow* = rgb(0xffdc96)

proc initCanvas*(n: Gd) =
  canvas = n
  for i, s in ["Regular", "Black", "Light"]:
    fonts[Face(i)] = loadResource("res://fonts/Lato-" & s & ".ttf")
  for i, s in ["galaxy", "stars"]: art[i+1] = loadResource("res://art/" & s & ".png")

proc freeCanvas*() =
  widths.clear()
  reset fonts
  reset art

  reset canvas

proc box*(x, y, w, h: float, c: Ink) =
  if w > 0 and h > 0: canvas.call("draw_rect", rect(x, y, w, h), c)
proc frame*(x, y, w, h: float, c: Ink, t = 1.0) =
  canvas.call("draw_rect", rect(x, y, w, h), c, false, t, true)
proc picture*(tex: Gd, x, y, w, h: float, c = rgb(0xffffff)) =
  canvas.call("draw_texture_rect", tex, rect(x, y, w, h), false, c)

# Map the full texture onto a rounded outline. Keep the underlying album
# texture intact for the large, fading background and the gameplay layer.
const jacketUV = block:
  const radius = 1.0/6.0
  var uv: array[36,Vec]
  for corner in 0..3:
    let cx = if corner in [0,3]: 1-radius else: radius
    let cy = if corner < 2: 1-radius else: radius
    for j in 0..8:
      let angle = (corner.float+j.float/8)*PI/2
      uv[corner*9+j] = vec(cx+radius*cos(angle),cy+radius*sin(angle))
  uv

proc roundedCover*(tex:Gd, x,y,size:float) =
  var outline: array[jacketUV.len,Vec]
  for i,p in jacketUV:
    outline[i] = vec(x+p.x.float*size,y+p.y.float*size)
  canvas.call("draw_colored_polygon",packedPoints(outline),rgb(0xffffff),packedPoints(jacketUV),tex)
proc disc*(x, y, r: float, c: Ink) =
  canvas.call("draw_circle", vec(x, y), r, c, true, -1.0, true)
proc ring*(x, y, r: float, c: Ink, t = 1.5) =
  canvas.call("draw_circle", vec(x, y), r, c, false, t, true)
proc stroke*(x, y, u, z: float, c: Ink, w = 1.0) =
  canvas.call("draw_line", vec(x, y), vec(u, z), c, w, true)
proc star*(x, y, r: float, c: Ink) =
  for i in 0..3:
    let a = PI*0.5*i.float
    let dx = r*cos(a)
    let dy = r*sin(a)
    stroke(x+dx, y+dy, x+(dx+dy)*0.23, y+(dy-dx)*0.23, c, 1.7)
    stroke(x+dx, y+dy, x+(dx-dy)*0.23, y+(dy+dx)*0.23, c, 1.7)
  disc(x, y, r*0.32, c)

proc rawLabel*(x, y: float, s: string, size: int, c = white, face = regular, w = -1.0, align = 0) =
  if s.len == 0: return
  var px = int(round(size.float*textZoom))
  if w > 0 and s.len * px > w.int:
    let key = (s, px, face)
    if key notin widths:
      if widths.len >= 1024: widths.clear()
      widths[key] = fonts[face].call("get_string_size", s, 0, -1.0, px).point.x.float
    let full = widths[key]
    if full > w: px = min(px, max(11, floor(px.float * (w-2) / full).int))
  canvas.call("draw_string", fonts[face], vec(x, y), s, align, w, px, c)
proc rawCenter*(x, y, w: float, s: string, size: int, c = white, face = heavy) =
  rawLabel(x, y, s, size, c, face, w, 1)
proc label*(x, y: float, s: string, size: int, c = white, face = regular, w = -1.0, align = 0) =
  rawLabel(x, y, tr(s), size, c, face, w, align)
proc center*(x, y, w: float, s: string, size: int, c = white, face = heavy) =
  label(x, y, s, size, c, face, w, 1)
proc right*(x, y, w: float, s: string, size: int, c = white, face = heavy) =
  label(x, y, s, size, c, face, w, 2)
func short*(s: string, n: int): string =
  if s.runeLen > n: s.runeSubStr(0, n-1) & "…" else: s
func fmt*(v: float, d = 1): string = v.formatFloat(ffDecimal, d)
func stamp*(us: int64): string =
  let seconds = max(0, us div 1_000_000)
  $(seconds div 60) & ":" & align($(seconds mod 60), 2, '0')
func stamp*(us:int64, speed:float):string = stamp(int64(round(us.float/speed)))
func points*(v: int): string = insertSep($v, ' ')
proc contains*(t: Target, x, y: float): bool =
  x >= t.x and x < t.x+t.w and y >= t.y and y < t.y+t.h
proc hot*(x, y, w, h: float, action: string): bool =
  let t = Target(x: x, y: y, w: w, h: h, action: action)
  targets.add t
  if keyboardNav: result = targets.high == focus
  else: result = t.contains(pointerX, pointerY)

include glass
