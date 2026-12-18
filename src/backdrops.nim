## Selected album art is shared by the library, playfield and results.
var
  worldsList: seq[World]
  jackets: array[4, Gd]
  blank, surface, material, cover, lastCover, backgroundLayer: Gd
  covers: Table[string, Gd]
  coverOrder: seq[string]
  coverKey: string
  transitionStart: float
  coversOnline: bool
  coverAttempts: Table[string,float]
  requestedRows: array[maxLibraryRows+2, string] # selection, visible rows and radio

proc texture(data: seq[byte], thumb = false): Gd =
  let ext = if data.validBmp: "bmp" else: data.imageFormat
  if ext == "": return
  var img = create("Image")
  if img.call("load_" & ext & "_from_buffer", bytes(data)).integer != 0: return
  if thumb:
    let w = img.call("get_width").integer
    let h = img.call("get_height").integer
    let side = min(w, h)
    if w != h: img = img.call("get_region", recti((w-side) div 2, (h-side) div 2, side, side))
    img.call("resize", min(side, 960), min(side, 960), 2)
  img.call("generate_mipmaps")
  result = singleton("ClassDB").call("class_call_static", "ImageTexture", "create_from_image", img)

include worldchoice

proc trackCover(s: Song): Gd =
  if s.fingerprint in covers: return covers[s.fingerprint]
  if s.fingerprint == coverKey and cover.kind != 0: return cover
  jackets[0]
proc initAlbums(n: Gd) =
  jackets[0] = loadResource("res://art/blank.svg")
  when not defined(itchRelease):
    for i, name in ["bigshot", "eclipse", "estera"]:
      jackets[i+1] = loadResource("res://art/covers/" & name & ".jpg")
  material = create("ShaderMaterial")
  material.call("set_shader", loadResource("res://art/album.gdshader"))
  surface = create("ColorRect")
  surface.call("set_size", vec(1280, 720))
  surface.call("set_mouse_filter", 2)
  surface.call("set_material", material)
  backgroundLayer = create("CanvasLayer")
  backgroundLayer.call("set_layer", -1)
  n.call("add_child", backgroundLayer)
  # BG_CANVAS retains the previous frame unless we paint the whole viewport.
  blank = create("ColorRect")
  blank.call("set_size", vec(1280, 720))
  blank.call("set_color", rgb(0x06070b))
  blank.call("set_mouse_filter", 2)
  backgroundLayer.call("add_child", blank)
  backgroundLayer.call("add_child", surface)
  cover = jackets[0]
  lastCover = cover
  art[0] = cover

proc setAlbum(next: Gd, animate: bool) =
  lastCover = cover
  cover = next
  art[0] = cover
  material.call("set_shader_parameter", "previous", lastCover)
  material.call("set_shader_parameter", "album", cover)
  transitionStart = if animate: time else: time-1.0
proc freeAlbums() =
  stopAlbums()
  coverAttempts.clear()
  reset requestedRows
  reset coverOrder
  reset coverKey
  reset blank
  reset surface
  reset backgroundLayer
  reset material
  reset cover
  reset lastCover
  reset jackets
  covers.clear()
  releaseStyles()

proc registerJackets() =
  for s in builtins:
    let slot = case s.id
      of "4354rty_toby_fox_big_shot": 1
      of "ob1cb_meganeko_feral": 2
      of "ssp_Meteoric_Impact": 3
      else: 0
    if slot > 0 and jackets[slot].kind != 0: covers[s.fingerprint] = jackets[slot]
  setAlbum(if songs.len > 0: current.trackCover else: jackets[0], false)

proc requestJacket(s: Song, slot: int) =
  let key = s.fingerprint
  if key.len == 0: return
  let changed = requestedRows[slot] != key
  if changed: requestedRows[slot] = key
  if key in covers:
    if changed:
      let i = coverOrder.find(key)
      if i >= 0:
        coverOrder.delete(i)
        coverOrder.add key
    return
  # Promote a newly selected song over older prefetches immediately. A
  # short retry window also covers jobs displaced during rapid scrolling.
  if not (slot == 0 and changed) and time < coverAttempts.getOrDefault(key): return
  if coverAttempts.len >= 4096: coverAttempts.clear()
  coverAttempts[key] = time+3
  requestAlbum(s,userDir,coversOnline,priority=slot==0)

proc receiveJacket() =
  # Keep large image uploads off gameplay frames. Decode at most one per tick.
  var ready: AlbumResult
  if not takeAlbum(ready): return
  let key = ready.fingerprint
  let next = texture(ready.data,true)
  if next.kind == 0:
    coverAttempts[key] = if ready.localOnly and coversOnline: 0.0 else: time+600
    return
  coverAttempts.del(key)
  if key notin covers:
    if coverOrder.len >= 16:
      # Never evict a visible thumbnail to display a late offscreen result.
      for i,old in coverOrder:
        if old notin requestedRows:
          covers.del(old)
          coverOrder.delete(i)
          break
    coverOrder.add key
  covers[key] = next
  if key == coverKey: setAlbum(next,not pref.reduced)

proc checkTrackCover(s: Song) =
  let allow = pref.online and "--verify" notin args
  if coversOnline != allow:
    coversOnline = allow
    setAlbumOnline(allow)
    coverAttempts.clear()
  if coverKey != s.fingerprint:
    let animate = coverKey != "" and not pref.reduced and s.fingerprint in covers
    coverKey = s.fingerprint
    # Never leave the previous song on screen during an asynchronous read.
    setAlbum(covers.getOrDefault(coverKey,jackets[0]),animate)
  if page != playing:
    requestJacket(s,0)
    if radio: requestJacket(radioSong,requestedRows.high)
    if page == libraryPage:
      for i in scroll..<min(matchesIdx.len,scroll+libraryRows()):
        let id = matchesIdx[i]
        if id != selected: requestJacket(songs[id],1+i-scroll)
    receiveJacket()
proc checkCover() =
  # Borrow the active song. A legacy registry may store megabytes of note
  # text inside the Song, which should never be copied each frame.
  let playingTrack = page in {playing, paused, results}
  if playingTrack: checkTrackCover(chart.song)
  elif songs.len != 0: checkTrackCover(current)
  else: checkTrackCover(Song())
  if page == playing and pref.world != 0: return
  let t = clamp((time-transitionStart)/0.16, 0.0, 1.0)
  material.call("set_shader_parameter", "blend_amount", t*t*(3-2*t))
  let frosted = (page == libraryPage and popover == "mods") or (page == results and isRanked)
  material.call("set_shader_parameter", "frosted", frosted)
  material.call("set_shader_parameter", "detail", if frosted: 0.27 elif page == libraryPage: 1.0 elif page == results and
      not isDuel: 0.84 elif playingTrack: 0.23 else: 0.11)
  material.call("set_shader_parameter", "darkness", if playingTrack and page != results: 0.58 elif page ==
      libraryPage: 0.0 else: 0.32)
