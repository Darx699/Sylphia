proc worldName(): string =
  if pref.world in 0..3: return ["Album", "Galaxy", "Starlight", "Void"][pref.world]
  let i = pref.world-4
  if i in 0..<worldsList.len: return worldsList[i].name.short(13)
  "Album"

proc switchWorld(i: int, decoded = default(Gd)) =
  reset art[4]
  pref.world = 0
  pref.worldId = ""
  if i in 0..3: pref.world = i
  elif i-4 in 0..<worldsList.len:
    let w = worldsList[i-4]
    try:
      art[4] = if decoded.kind != 0: decoded else: texture(w.loadWorld())
      if art[4].kind == 0: raise newException(ValueError, "Image decoding failed")
      pref.world = i
      pref.worldId = w.id
    except CatchableError as e: report(e.msg)
proc refreshWorld() =
  worldsList = customWorlds(userDir)
  var id = pref.world
  if id >= 4:
    id = 0
    for i, w in worldsList:
      if w.id == pref.worldId: id = i+4
  switchWorld(id)

proc importBackdrop(path: string) =
  try:
    let snapshot = readBackdrop(path)
    let decoded = texture(snapshot)
    if decoded.kind == 0: raise newException(ValueError, "Redot could not decode this image.")
    var installed = installBackdrop(userDir, path, snapshot)
    worldsList = move installed.worlds
    switchWorld(installed.index + 4, decoded)
    report("Background selected — " & worldName())
  except CatchableError as e:
    report("Background import failed — " & e.msg)

when defined(windows):
  type BackdropDialog = object
    size: uint32
    owner, instance: pointer
    filter, customFilter: WideCString
    maxCustomFilter, filterIndex: uint32
    file: WideCString
    maxFile: uint32
    fileTitle: WideCString
    maxFileTitle: uint32
    initialDir, title: WideCString
    flags: uint32
    fileOffset, fileExtension: uint16
    defaultExtension: WideCString
    customData, hook, templateName, reserved: pointer
    reservedFlags, flagsEx: uint32
  when sizeof(pointer) == 8:
    static:
      doAssert sizeof(BackdropDialog) == 152
  proc openBackdropDialog(dialog: ptr BackdropDialog): int32 {.
    stdcall, importc: "GetOpenFileNameW", dynlib: "comdlg32.dll".}
  proc backdropDialogError(): uint32 {.
    stdcall, importc: "CommDlgExtendedError", dynlib: "comdlg32.dll".}

proc pickBackdrop() =
  when defined(windows):
    if headless: return
    let owner = singleton("DisplayServer").call("window_get_native_handle", 1).integer
    let filterText = tr("Images (PNG, JPEG, WebP, BMP)") & "\0*.png;*.jpg;*.jpeg;*.webp;*.bmp\0"
    var filters = newWideCString(filterText)
    var title = newWideCString(tr("Choose a background"))
    var filename = newWideCString(32768)
    # Explorer picker, existing file and path, preserve CWD, hide read-only,
    # omit the selected path from the system's recent documents.
    var dialog = BackdropDialog(size: uint32(sizeof(BackdropDialog)),
      owner: cast[pointer](owner), filter: filters, filterIndex: 1, title: title,
      file: filename, maxFile: 32768, flags: 0x0208180c'u32)
    if openBackdropDialog(addr dialog) != 0:
      importBackdrop($filename)
    elif backdropDialogError() != 0:
      report("Could not open the image picker.")
  else:
    report("Drop an image onto Settings to choose a background.")
