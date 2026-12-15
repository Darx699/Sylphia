## Inspect names, never extract or write into the source. Keep automatic paths
## separate from manually maintained map_folders.txt and vmap_folders.txt.
import std/[os, strutils, sets, algorithm, tempfiles]


type
  Collection* = object
    label*, folder*: string
    roots*: seq[string]
    files*: int
    limited*, linked*: bool

func pathKey(path:string):string =
  when defined(windows): normalizedPath(path).toLowerAscii
  else: normalizedPath(path)

proc acceptable(path:string):bool =
  if not path.isAbsolute or path.len > 4096 or path.startsWith("\\\\") or
      path.startsWith("//") or path.find({'\0','\r','\n'}) >= 0: return false
  var p = normalizedPath(path)
  if p.parentDir == p or p.parentDir.len == 0: return false
  while p.len > 0:
    if symlinkExists(p): return false
    if p == p.parentDir: break
    p = p.parentDir
  result = true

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
  for name in ["SoundSpacePlus","Sound Space Plus","SS+","Rhythia","Rhythia2","Rhythia 2"]:
    let label = if name in ["SoundSpacePlus","Sound Space Plus","SS+"]: "Sound Space Plus" elif name=="Rhythia2": "Rhythia 2" else: name
    for base in [roaming,roaming/"Godot/app_userdata",roaming/"Redot/app_userdata"]:
      let folder = base/name
      if not dirExists(folder) or symlinkExists(folder): continue
      var roots = @[folder/"maps",folder/"vmaps",folder/"packs",folder/"songs",folder/"beatmaps"]
      result.addCollection(folder,label,roots)
  if extra.len>0 and dirExists(extra):
    result.addCollection(extra,extra.extractFilename,@[extra])
  for root in links:
    result.addCollection(root,root.extractFilename,@[root])
  result.sort(proc(a,b:Collection):int = cmpIgnoreCase(a.label,b.label))
