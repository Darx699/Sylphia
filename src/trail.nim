## Sample input independently of frame presentation. Keep at most one sample
## per millisecond and always preserve the newest position, even on 8 kHz mice.
import std/[math, monotimes]

const
  # A Line2D creates a rounded join at every submitted point. Bound the
  # geometry even with a ten-second trail and high polling rates.
  MaxRibbonPoints* = 2049
  MaxKnots = 1024

type
  Sample* = tuple[x,y,t: float]
  History* = object
    samples: array[10004, Sample]
    first, count: int
    direction*: float
  Point* = tuple[x,y: float]

proc tickSeconds*(): float = getMonoTime().ticks.float / 1e9
proc clear*(h: var History) =
  h.first = 0
  h.count = 0
  h.direction = 0
func at(h: History, i: int): Sample {.inline.} =
  h.samples[(h.first+i) mod h.samples.len]
proc sample*(h: var History, x,y,t: float) =
  if h.count > 0:
    let p = h.at(h.count-1)
    if t < p.t: return
    if t-p.t > 0.12:
      # Resume at the new point rather than sweeping across a focus gap.
      h.clear()
      h.samples[0] = (x,y,t)
      h.count = 1
      return
    if x == p.x and y == p.y:
      if h.count == 1: h.samples[h.first].t = t
      return
    h.direction = arctan2(y-p.y,x-p.x)
    if h.count >= 2 and t-h.at(h.count-2).t < 0.001: dec h.count
  if h.count == h.samples.len:
    h.first = (h.first+1) mod h.samples.len
    dec h.count
  h.samples[(h.first+h.count) mod h.samples.len] = (x,y,t)
  inc h.count

func curve(a,b,c,d, u:float):float =
  # Monotone cubic tangent limiter. Never round a sharp reversal past its tip.
  let s = c-b
  if abs(s)<1e-10: return b
  let m = clamp((c-a)*0.5/s,0.0,1.5)
  let n = clamp((d-b)*0.5/s,0.0,1.5)
  b+s*u*(m+u*(3.0-2*m-n+u*(m+n-2)))

proc ribbon*(h:var History, now, lifetime, scale:float, detail:int, smart:bool,
    output:var seq[Point]):float =
  output.setLen(0)
  if lifetime <= 0 or h.count < 2: return
  let elapsed = max(0.0,now-h.at(h.count-1).t)
  if elapsed >= lifetime:
    let anchor = h.at(h.count-1)
    h.clear()
    h.sample(anchor.x,anchor.y,now)
    return
  let cutoff = now-lifetime
  while h.count >= 2 and h.at(1).t <= cutoff:
    h.first = (h.first+1) mod h.samples.len
    dec h.count
  if h.count < 2: return
  let first = h.at(0)
  let next = h.at(1)
  let k = clamp((cutoff-first.t)/max(1e-9,next.t-first.t),0.0,1.0)
  let start: Point = (first.x+(next.x-first.x)*k,first.y+(next.y-first.y)*k)
  let budget = min(MaxKnots,max(32,detail*12))
  # One extra slot handles the unaligned first segment in the ring.
  let stride = max(1,(h.count-2) div budget + 1)
  var knots {.noinit.}: array[MaxKnots+2,int]
  var segments = 0
  var last = start
  var i = 0
  while i < h.count-1:
    # Align subsampling with stable ring slots, not the moving cutoff.
    let j = min(i+stride-((h.first+i) mod stride),h.count-1)
    let c = h.at(j)
    if hypot(c.x-last.x,c.y-last.y)*scale > 0.3 or j == h.count-1:
      inc segments
      knots[segments] = j
      last = (c.x,c.y)
    i = j
  # Interpolate from the raw head backwards. A smart trail stops as soon
  # as its 162-pixel arc is complete, skipping all older invisible curves.
  var remaining = if smart: 162.0/scale else: Inf
  output.add last
  block trace:
    for j in countdown(segments,1):
      let c = h.at(knots[j])
      let d = h.at(min(knots[j]+stride,h.count-1))
      template knot(idx:int): Point =
        if idx <= 0: start
        else:
          let s = h.at(knots[idx])
          (s.x,s.y)
      let b = knot(j-1)
      let prev = knot(j-2)
      let dist = hypot(c.x-b.x,c.y-b.y)*scale
      let room = (MaxRibbonPoints-output.len) div j
      let steps = clamp(ceil(dist*min(24,detail).float/45.0).int,1,min(24,room))
      for step in countdown(steps-1,0):
        let u = step/steps
        let p: Point = (curve(prev.x,b.x,c.x,d.x,u),curve(prev.y,b.y,c.y,d.y,u))
        if smart:
          let a = output[^1]
          let length = hypot(p.x-a.x,p.y-a.y)
          if length > remaining:
            let f = remaining/length
            output.add (a.x+(p.x-a.x)*f,a.y+(p.y-a.y)*f)
            break trace
          remaining-=length
        output.add p
  for j in 0..<output.len div 2:
    swap(output[j],output[output.high-j])
  # Keep a steady width between periodic pen/replay samples, then ease out.
  let wait = min(lifetime*0.4,0.018)
  let t = clamp((elapsed-wait)/(lifetime-wait),0.0,1.0)
  result = 1.0-t*t*(3-2*t)
