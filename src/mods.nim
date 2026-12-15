## An icon palette with keyboard focus, active-state ticks and a single caption.
proc modGlyph(x,y:float,id:int,c:Ink) =
  template line(a,b,u,v:untyped) = stroke(x+float(a),y+float(b),x+float(u),y+float(v),c,2.4)
  case id
  of 12:
    for s in [-6,5]:
      line(-12,s+4,0,s-5)
      line(0,s-5,12,s+4)
  of 13,14:
    template edge(a,b,u,v:untyped) =
      if id == 13: line(a,b,u,v)
      else: line(b,a,v,u)
    edge(0,-14,0,14)
    for k in [-1,1]:
      edge(k*6,-10,k*6,10)
      edge(k*6,-10,k*15,10)
      edge(k*15,10,k*6,10)
  of 16:
    line(0,-14,12,-9)
    line(12,-9,10,6)
    line(10,6,0,14)
    line(0,14,-10,6)
    line(-10,6,-12,-9)
    line(-12,-9,0,-14)
    line(-5,0,-1,4)
    line(-1,4,6,-4)
  of 17,18:
    ring(x,y,14,c,2)
    line(-7,0,7,0)
    if id==17: line(0,-7,0,7)
    else: line(-11,11,11,-11)
  of 19:
    ring(x,y-2,12,c,2.4)
    for dx in [-4,4]: disc(x+dx.float,y-3,2.5,c)
    for dx in [-5,0,5]: line(dx,9,dx,14)
  of 20:
    line(-5,-10,-5,10)
    line(5,-10,5,10)
    line(-13,13,13,-13)
  else: discard

proc modsPopup() =
  const ids = [12,13,14,16,17,18,19,20]
  targets.setLen(0)
  discard hot(0,0,1280,720,"dismiss")
  box(-2000,-1200,5280,3120,rgb(0x02030a,0.68))
  glass(361,172,558,376,rgb(0x161b29,0.98),30,17)
  label(395,225,"Mods",27,white,heavy)
  button(752,192,128,40,"Reset","resetMods")
  var caption = tr("Choose modifiers")
  for i,id in ids:
    let x = 395.0+(i mod 4).float*124.0
    let y = 257.0+(i div 4).float*83.0
    let on = optionValue(id) == "On"
    let over = hot(x,y,114,72,"mod:" & $id)
    if over: caption=tr(optionName(id))
    glass(x,y,114,72,if on: mint.fade(0.17) elif over: white.fade(0.16) else: white.fade(0.06),18,if on: 29 else: 9)
    modGlyph(x+57,y+36,id,if on: mint else: white)
    if on: disc(x+99,y+14,3.5,mint)
  rawCenter(380,447,520,caption,17,mint)
  button(395,469,57,46,"−","mod:-8")
  center(452,499,132,pref.rules.speed.fmt(2) & "×",19,white)
  button(584,469,57,46,"+","mod:8")
  button(684,469,196,46,"Done","dismiss",true)
