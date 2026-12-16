import std/[math, unittest]
import ../src/[charts,notevisuals]

func n(x,y:float,beat:int):Note = Note(x:x,y:y,timeUs:beat.int64*100_000)

suite "note cues":
  test "fixed angle on diagonal landings and true reversals":
    let cross = [n(2,0,1),n(1,2,2),n(2,0,3)]
    check jumpAngle(cross,0) == 0
    check jumpAngle(cross,1) == PI/4
    check jumpAngle(cross,2) == PI/4
    let turn = [n(2,0,1),n(1,0,2),n(0,1,3),n(0,2,4)]
    check jumpAngle(turn,2) == PI/4
    check jumpAngle(turn,3) == 0
  test "straight streams, A/V turns and stacks stay upright":
    for pattern in [[n(0,0,1),n(1,1,2),n(2,2,3)],
                    [n(0,0,1),n(1,1,2),n(2,0,3)],
                    [n(0,2,1),n(1,0,2),n(2,2,3)],
                    [n(0,0,1),n(2,2,2),n(2,2,3)],
                    [n(0,0,1),n(0,0,2),n(2,2,3)]]:
      for i in 0..pattern.high: check jumpAngle(pattern,i) == 0
  test "ghost opacity follows strength and time to impact":
    check ghostOpacity(0,0) == 1
    check ghostOpacity(0,0.6) == 0.4
    check ghostOpacity(0,1) == 0
    check ghostOpacity(0.5,1) == 1
    check ghostOpacity(0.2,0.6) < ghostOpacity(0.2,0.3)
    check ghostOpacity(0.1,0.6) < ghostOpacity(0.15,0.6)
