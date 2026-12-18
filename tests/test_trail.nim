import std/[unittest, math]
import ../src/trail

suite "Cursor ribbon":
  test "ten-second trails keep a bounded mesh and the current position through wraparound":
    var h: History
    var line: seq[Point]
    for i in 0..11023: h.sample(sin(i.float),0,i.float*0.001)
    let head = sin(11023.0)
    for detail in [1,10,128,256]:
      discard h.ribbon(11.023,10,270,detail,false,line)
      check line.len in 2..MaxRibbonPoints
      check line[^1].x == head
      discard h.ribbon(11.023,10,270,detail,true,line)
      check line.len in 2..MaxRibbonPoints
      check line[^1].x == head
      var length = 0.0
      for i in 1..<line.len: length += abs(line[i].x-line[i-1].x)*270
      check abs(length-162) < 0.001
  test "sub-frame samples preserve the raw head across presentation rates":
    var h: History
    var line: seq[Point]
    for i in 0..800:
      h.sample(i/800,0,i/8000)
      if i in [133,400,800]:
        check h.ribbon(i/8000,0.07,137,10,true,line) == 1
        check abs(line[^1].x-i/800) < 1e-7
        check abs(line[0].x-max(0.0,i/800-0.7)) < 0.002
    check h.ribbon(0.18,0.07,137,10,true,line) == 0
    check line.len == 0
  test "sharp turns are bounded and long flicks clip by arc length":
    var h: History
    var line: seq[Point]
    h.sample(0,0,0)
    h.sample(1,1,0.008)
    h.sample(0,1,0.016)
    discard h.ribbon(0.016,0.07,137,10,true,line)
    var length = 0.0
    for i,p in line:
      check p.x in 0.0..1.0 and p.y in 0.0..1.0
      if i>0: length+=hypot(p.x-line[i-1].x,p.y-line[i-1].y)*137
    check abs(length-162)<0.001
    h.clear()
    check h.ribbon(1,1,137,10,true,line)==0
