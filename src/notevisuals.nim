## Visual cues only. The session owns judgment and mirrored chart positions.
import std/math
from ./charts import Note

func ghostOpacity*(seconds, strength: float): float =
  # Measure real time to impact. A stronger setting also starts fading a
  # little earlier, independently of approach rate and playback speed.
  let t = clamp((seconds - 0.06) / (0.12 + 0.24 * strength), 0.0, 1.0)
  1.0 - strength * (1.0 - t*t*(3.0 - 2.0*t))

func masksJump(a,b: Note, dx,dy: float): bool =
  let x = b.x-a.x
  let y = b.y-a.y
  # Keep both ends of a stack upright, including slight off-grid jitter.
  if a.timeUs == b.timeUs or x*x+y*y < 0.04: return true
  if min(abs(x),abs(y)) < 0.2: return false
  # Continuous diagonals share both signs. A/V turns share one. Only
  # opposite-direction diagonals reverse both axes on successive jumps.
  x*dx > 0 or y*dy > 0

func jumpAngle*(notes: openArray[Note], i: int): float =
  ## Mark the destination of a diagonal jump with a 45-degree diamond.
  if i <= 0 or i >= notes.len: return 0
  let a = notes[i-1]
  let b = notes[i]
  let dx = b.x-a.x
  let dy = b.y-a.y
  if a.timeUs == b.timeUs or min(abs(dx),abs(dy)) < 0.6 or
      dx*dx + dy*dy < 1.69: return 0
  if i > 1 and masksJump(notes[i-2],a,dx,dy): return 0
  if i < notes.high and masksJump(b,notes[i+1],dx,dy): return 0
  PI / 4
