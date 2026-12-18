## Cached acrylic styles. Redot generates an antialiased rounded rectangle.
var styles: Table[(Ink, int, int), Gd]
proc releaseStyles*() = styles.clear()
proc glass*(x, y, w, h: float, fill: Ink, radius = 16, border = 12) =
  if w == h and radius.float >= w/2-0.5:
    disc(x+w/2, y+h/2, w/2, fill)
    if border > 0: ring(x+w/2, y+h/2, w/2-0.5, white.fade(border.float/100), 1.0)
    return
  let key = (fill, radius, border)
  if key notin styles:
    let style = create("StyleBoxFlat")
    style.call("set_bg_color", fill)
    style.call("set_corner_radius_all", radius)
    style.call("set_corner_detail", 14)
    if border > 0:
      style.call("set_border_width_all", 1)
      style.call("set_border_color", white.fade(border.float/100))
    styles[key] = style
  canvas.call("draw_style_box", styles[key], rect(x, y, w, h))

# The library and its modifier picker sit on the same album-tinted glass.
proc pickerPanel*(x, y, w, h: float) =
  glass(x, y, w, h, white.fade(0.068), 30, 15)

proc pickerField*(x, y, w: float, active, over: bool) =
  glass(x, y, w, 46, navy.fade(0.26), 15, if active: 48 elif over: 21 else: 9)

proc pickerSelection*(x, y, w, h: float, active, over: bool) =
  if active or over:
    glass(x, y, w, h, white.fade(if active: 0.146 else: 0.073), 18, if active: 8 else: 0)

proc pickerButton*(x,y,w,h:float, title,cmd:string, main = false, enabled = true) =
  let over = enabled and hot(x,y,w,h,cmd)
  let fill = if main and enabled: (if over: mint else: white)
             else: white.fade(if not enabled: 0.033 elif over: 0.19 else: 0.085)
  glass(x,y,w,h,fill,int(h/2),if main: 0 elif enabled: 14 else: 5)
  center(x+6,y+h/2+6,w-12,title,if main or w == h: 18 else: 16,
    if main and enabled: navy elif enabled: white else: dim.fade(0.45),if main: heavy else: regular)

proc button*(x, y, w, h: float, s, action: string, main = false, enabled = true) =
  let over = enabled and hot(x, y, w, h, action)
  let fill = if not enabled: white.fade(0.035)
           elif main: (if over: mint else: white)
           elif over: white.fade(0.17) else: white.fade(0.075)
  glass(x, y, w, h, fill, min(18, int(h/2)), if main or not enabled: 0 else: 11)
  let padding = min(9.0, w * 0.1)
  center(x+padding, y+h/2+6, w-padding*2, s, if main: 17 else: 16,
    if not enabled: dim.fade(0.5) elif main: navy else: white, if main: heavy else: regular)
