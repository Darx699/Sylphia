## Collection UI. A link can be forgotten at any time. A copy is independent.
var
  collections:seq[Collection]
  sourceStart:int
  manualRoot, copyLabel:string
  copying:bool
  copyState:CopyStatus

proc findSources() =
  var root = legacyDir.parentDir
  if "--verify" in args:
    let at = args.find("--sources")
    if at > 0 and at+1<args.len: root = args[at+1]
  collections = sourcesFor(root,userDir,manualRoot)
  sourceStart = clamp(sourceStart,0,max(0,collections.len-3))

proc openImport(folder="") =
  if connected or copying: return
  changePage(importPage)
  if folder.len > 0: manualRoot = folder.normalizedPath
  sourceStart = 0
  findSources()
  if folder.len > 0:
    for i,c in collections:
      if c.folder == manualRoot: sourceStart = min(i,max(0,collections.len-3))

proc copySource(i:int) =
  if i notin 0..<collections.len or copying: return
  let c = collections[i]
  copyLabel = c.label
  reset copyState
  startCopy(c.roots,userDir)
  copying = true

proc importTick() =
  if copying and pollCopy(copyState) and copyState.done:
    copying = false
    clearFilters()
    scan()
    echo "COPY complete imported=",copyState.imported," skipped=",copyState.skipped,
      " errors=",copyState.errors," cancelled=",copyState.cancelled

proc importScreen() =
  let subtitle = case languageId
    of 1: "SS+ et Rhythia Nightly, Rewrite et Phoenix. Dépose un dossier de cartes ici pour l’ajouter."
    of 2: "SS+ y Rhythia Nightly, Rewrite y Phoenix. Arrastra otra carpeta de mapas aquí para añadirla."
    else: "SS+ and Rhythia Nightly, Rewrite and Phoenix. Drop a map folder here to add another library."
  heading("Import songs",subtitle)
  if copying:
    targets.setLen(0)
    glass(60,254,1110,222,white.fade(0.055),24)
    rawLabel(88,310,copyLabel.short(46),25,white,heavy)
    let t = copyState.checked/max(1,copyState.total)
    box(89,350,1050,4,white.fade(0.12))
    box(89,350,t*1050,4,mint)
    rawLabel(89,403,$copyState.checked & " / " & $copyState.total & "    ·    " & $copyState.imported & " " & tr("added"),19,mint)
    button(60,531,245,48,"Cancel","stopCopy")
    return
  if collections.len == 0:
    center(74,332,1080,"Drop a map folder to begin",28,white)
  for i in sourceStart..<min(collections.len,sourceStart+3):
    let y = 224.0+(i-sourceStart).float*91
    let c = collections[i]
    glass(60,y,1110,79,white.fade(0.055),18,9)
    rawLabel(82,y+32,c.label.short(32),21,white,heavy,340)
    rawLabel(444,y+32,$c.files & (if c.limited: "+" else: "") & " " & tr("files"),17,mint)
    rawLabel(82,y+59,c.folder,15,dim,regular,650)
    button(763,y+16,175,46,if c.linked: "Unlink" else: "Link","link:" & $i,c.linked,c.linked or c.files>0 or c.limited)
    button(948,y+16,201,46,"Copy songs","copySongs:" & $i,false,c.files>0 or c.limited)
  if copyState.done:
    rawLabel(61,529,(if copyState.cancelled: tr("Cancelled") else: copyLabel.short(27)) & "    ·    " &
      $copyState.imported & " " & tr("added") & "    ·    " & $copyState.skipped & " " & tr("skipped") &
      "    ·    " & $copyState.errors & " " & tr("errors"),18,mint,heavy,1105)
  elif scanning: label(61,529,"Scanning…",17,mint)
  elif collections.len>0 and songs.len>builtins.len:
    rawLabel(61,529,$(songs.len-builtins.len) & " " & tr("imported songs") & "    ·    " & $skippedCount & " " & tr("skipped"),17,mint)
  else:
    label(61,529,"Counts include source files before duplicate checks.",17,dim,regular,1105)
  label(61,563,"Link reads songs in place. Copy songs saves independent copies. Originals stay untouched.",17,dim,regular,1105)
  button(60,612,220,49,"Back to library","library",true)
  button(296,612,170,49,"Refresh","findSources")
  if collections.len>3:
    button(845,612,155,49,"Previous","sources:-3",false,sourceStart>0)
    button(1014,612,155,49,"Next","sources:3",false,sourceStart+3<collections.len)
