## The camera uses the full viewport. Keep the 720-unit hit plane centred,
## then scale menus and the HUD independently of pointer coordinates.
var prevScale = 0.0
var prevAdaptive = false
proc layout(n:Gd) =
  let dimensions = n.call("get_viewport").call("get_visible_rect").rectSize
  if dimensions.x <= 6 or dimensions.y <= 6: return
  let w = dimensions.x.float
  let h = dimensions.y.float
  if not layoutDirty and viewW==w and viewH==h and prevScale == pref.uiScale and prevAdaptive == pref.adaptiveUi: return
  layoutDirty = false
  viewW = w
  viewH = h
  prevScale = pref.uiScale
  prevAdaptive = pref.adaptiveUi
  # Fit all interactive controls even when a large text scale is requested.
  menuScale = min(pref.uiScale,min((w-6)/1208,(h-6)/680))
  keepVisible()
  n.call("set_position",vec(w/2-640,h/2-360))
  for layer in [blank,surface,backdrop]: layer.call("set_size",vec(w,h))
  material.call("set_shader_parameter","viewport_size",vec(w,h))
  material.call("set_shader_parameter","ui_scale",menuScale)
  if page in {playing,paused}: camera.call("set_fov",cameraAngle())
  if "--verify" in args: echo "LAYOUT ",w," x ",h," UI ",menuScale
proc drawSpace(scale:float, x=640.0,y=360.0) =
  canvas.canvas.call("draw_set_transform",vec(x*(1-scale),y*(1-scale)),0.0,vec(scale,scale))
proc menuSpace() =
  drawSpace(menuScale)
  textZoom = clamp(pref.uiScale/menuScale,1.0,1.19)
proc wholeScreen(ink:Ink) =
  let w = viewW/menuScale
  let h = viewH/menuScale
  box(640-w/2,360-h/2,w,h,ink)
proc edgeHud() =
  if not pref.showFps: return
  let scale = pref.uiScale
  drawSpace(scale)
  textZoom = 1
  let fps = singleton("Engine").call("get_frames_per_second").number
  right(640+viewW/(2*scale)-152,360+viewH/(2*scale)-13,135,$round(fps).int & " FPS",14,dim)
  menuSpace()
