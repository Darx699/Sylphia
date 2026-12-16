## A small, isolated 3D view of the selected OBJ, using the playfield shader.
## Created on first use. Disable rendering while the picker is closed.
var
  pairView, pairInstances: Gd
  pairVisible: bool
  pairMesh = -1
  pairStart: float
  previewSlot = -1
  previewSet = -1
  previewSize = 0
const previewCount = 6

proc setupPreview(n: Gd) =
  pairView = create("SubViewport")
  pairView.call("set_size",vec2i(706,600))
  pairView.call("set_use_own_world_3d",true)
  pairView.call("set_transparent_background",true)
  pairView.call("set_msaa_3d",2)
  n.call("add_child", pairView)
  let eye = create("Camera3D")
  eye.call("set_perspective",45.0,0.05,60.0)
  eye.call("set_position",vec3(0,0,cameraZ))
  pairView.call("add_child",eye)
  eye.call("set_current",true)
  pairInstances = create("MultiMesh")
  pairInstances.call("set_transform_format",1)
  pairInstances.call("set_use_colors",true)
  pairInstances.call("set_instance_count",previewCount)
  let model = create("MultiMeshInstance3D")
  model.call("set_multimesh",pairInstances)
  model.call("set_material_override",renderer.call("get_material_override"))
  pairView.call("add_child",model)
  previewTexture = pairView.call("get_texture")

proc updatePreview(n: Gd) =
  if headless: return
  let visible = popover == "palette"
  if visible != pairVisible:
    if pairView.kind == 0: setupPreview(n)
    pairVisible = visible
    pairView.call("set_update_mode",if visible: 4 else: 0)
    pairStart = time
  if not visible: return
  if pairMesh != pref.mesh:
    pairMesh = pref.mesh
    pairInstances.call("set_mesh",meshes[pairMesh])
  let pair = draft.colors
  # Begin at the selected colour, then cycle through the complete set in order.
  # Reduced motion holds still and lets swatch navigation page through the set.
  if previewSlot != draft.slot or previewSet != draft.selection or previewSize != pair.len:
    previewSlot = draft.slot
    previewSet = draft.selection
    previewSize = pair.len
    pairStart = time
  let beat = if pref.reduced: 0.0 else: (time-pairStart)*1.12
  let unit = clamp(pref.noteScale,0.5,1.2)*0.43
  # Include both an upright move and a cross jump in the palette preview.
  const pattern = [
    Note(x: -0.87,y: 0.55,timeUs: 0), Note(x: 0.88,y: -0.55,timeUs: 1),
    Note(x: -0.65,y: -0.69,timeUs: 2), Note(x: 0.78,y: 0.73,timeUs: 3),
    Note(x: -0.87,y: 0.55,timeUs: 4)]
  for i in 0..<previewCount:
    let phase = i+int(beat)
    let depth = i.float - (beat-floor(beat))
    let slot = (phase+pattern.high-1) mod pattern.high + 1
    let x = pattern[slot].x
    let y = pattern[slot].y
    let angle = if pref.angledNotes: jumpAngle(pattern,slot) else: 0.0
    let opacity = clamp((depth+1)*3,0.0,1.0)*clamp((previewCount.float-1-depth)*0.72,0.0,1.0)
    let color = rgb(pair[(previewSlot+phase) mod pair.len],opacity*max(0.35,pref.noteOpacity))
    # Keep the nearest bevel inside the frame even as it fades out.
    let z = if depth < 0: -depth*0.39 else: -depth*1.53
    let spin = if pref.reduced: 0.0 else: -z/pref.approach*PI/180
    let index = previewCount-1-i
    pairInstances.call("set_instance_transform",index,turned(x,y,z,unit,pref.spinX*spin,pref.spinY*spin,pref.spinZ*spin+angle))
    pairInstances.call("set_instance_color",index,color)

proc freePreview() =
  reset previewTexture
  reset pairInstances
  reset pairView
  reset satLayer
  reset valueLayer
  reset hueLayer
