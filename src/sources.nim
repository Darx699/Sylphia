## Inspect names, never extract or write into the source. Keep automatic paths
## separate from manually maintained map_folders.txt and vmap_folders.txt.
import std/[os, strutils, sets, algorithm, tempfiles]
import legacypaths


type
  Collection* = object
    label*, folder*: string
    roots*: seq[string]
    files*: int
    limited*, linked*: bool

proc linkedRoots*(userDir:string):seq[string] =
  let file = userDir/"sources.txt"
  if not fileExists(file) or symlinkExists(file) or getFileSize(file)>1024*1024: return
  var seen:HashSet[string]
  for line in lines(file):
    if line.acceptable and not seen.containsOrIncl(pathKey(line)): result.add line
    if result.len >= 256: break

proc toggleLink*(userDir:string, item:Collection) =
  var previous = linkedRoots(userDir)
  var targets:HashSet[string]
  for root in item.roots: targets.incl root.pathKey
  var paths: seq[string]
  for path in previous:
    if path.pathKey notin targets: paths.add path
  if not item.linked:
    for root in item.roots:
      if not root.acceptable or not dirExists(root):
        raise newException(ValueError, "Source folder unavailable")
      paths.add root
  if paths.len>256: raise newException(ValueError,"Too many linked folders")
  let target = userDir/"sources.txt"
  if symlinkExists(target): raise newException(ValueError,"Invalid link file")
  var tmp = createTempFile("sources-",".tmp",userDir)
  try:
    try: tmp.cfile.write(paths.join("\n") & "\n")
    finally: tmp.cfile.close()
    moveFile(tmp.path,target)
  finally:
    if fileExists(tmp.path): removeFile(tmp.path)

proc inspectFolder(path:string,item:var Collection, budget:var int,depth=0) =
  if depth>32: return
  try:
    for kind, child in walkDir(path):
      if budget <= 0:
        item.limited = true
        break
      dec budget
      if child.extractFilename.startsWith("."): continue
      if kind == pcDir: inspectFolder(child,item,budget,depth+1)
      elif kind == pcFile:
        let ext = child.splitFile.ext.toLowerAscii
        if ext in [".sspm",".sspmr",".phxm"] or child.extractFilename.toLowerAscii=="meta.json":
          inc item.files
        elif ext == ".txt":
          for suffix in [".mp3",".ogg",".wav"]:
            if fileExists(child.changeFileExt(suffix)):
              inc item.files
              break
  except CatchableError: discard

proc listedFolders(folder:string):seq[string] =
  # A separate row for every external library. A user must explicitly opt in
  # to each folder before any songs from it can be linked or copied.
  for name in ["map_folders.txt","vmap_folders.txt"]:
    let path = folder/name
    try:
      if not fileExists(path) or not acceptable(path) or getFileSize(path)>4*1024*1024: continue
      var linesRead = 0
      for raw in lines(path):
        inc linesRead
        if linesRead > 4096 or result.len >= 128: break
        var line = raw.strip
        line.removePrefix("\xEF\xBB\xBF")
        if line.len notin 1..4096 or line.startsWith("#"): continue
        if line.startsWith("user://"): line.removePrefix("user://")
        if line.len == 0 or ".." in line.split({'/','\\'}) or
            line.startsWith("//") or line.startsWith("\\"): continue
        let candidate = if line.isAbsolute: line else: folder/line
        if acceptable(candidate) and dirExists(candidate):
          result.add candidate.normalizedPath
    except CatchableError: discard

proc sourcesFor*(roaming,userDir:string,extra=""):seq[Collection] =
  let links = linkedRoots(userDir)
  var linked,seen:HashSet[string]
  for path in links: linked.incl path.pathKey
  proc addCollection(items:var seq[Collection], folder,label:string, roots:seq[string]) =
    var entry = Collection(label:label,folder:folder,linked:true)
    var budget=12000
    for root in roots:
      let key = root.pathKey
      if not root.acceptable or key == userDir.pathKey or key in seen: continue
      if not dirExists(root) and key notin linked: continue
      seen.incl key
      if key notin linked: entry.linked = false
      entry.roots.add root
      if dirExists(root): inspectFolder(root,entry,budget)
    if entry.roots.len > 0 and (entry.files > 0 or entry.limited or entry.linked or extra==folder):
      items.add entry
  var products:seq[string]
  for folder in productRoots(roaming): products.add folder
  if extra.acceptable and dirExists(extra) and extra notin products:
    products.add extra
  var listed:seq[string]
  for folder in products:
    let label = if folder.isSSP: "Sound Space Plus"
                elif folder.extractFilename in ["Rhythia2","Rhythia 2"]: "Nightly / Rewrite / Phoenix"
                else: folder.extractFilename
    var roots:seq[string]
    for base in [folder,folder/"data"]:
      if not acceptable(base) or not dirExists(base): continue
      for name in ["maps","vmaps","packs","songs","beatmaps","charts"]:
        let root = base/name
        if dirExists(root) or root.pathKey in linked: roots.add root
      if listed.len < 256: listed.add listedFolders(base)
    if extra == folder and roots.len == 0: roots.add folder
    result.addCollection(folder,label,roots)
  for root in listed:
    result.addCollection(root,root.extractFilename,@[root])
  for root in links:
    result.addCollection(root,root.extractFilename,@[root])
  result.sort(proc(a,b:Collection):int = cmpIgnoreCase(a.label,b.label))
