## Shared, read-only path restrictions for local user-data folders.
import std/[os, strutils]

func pathKey*(path: string): string =
  when defined(windows): normalizedPath(path).toLowerAscii
  else: normalizedPath(path)

proc acceptable*(path: string): bool =
  if path.len notin 1..4096 or path.find({'\0','\r','\n'}) >= 0 or
      not path.isAbsolute or path.startsWith("\\\\") or path.startsWith("//"): return false
  when defined(windows):
    if path.len < 3 or path[0] notin Letters or path[1] != ':' or
        path[2] notin {'\\','/'} or path.find(':', 2) >= 0: return false
  var p = normalizedPath(path)
  if p.parentDir == p or p.parentDir.len == 0: return false
  while p.len > 0:
    if symlinkExists(p): return false
    if p == p.parentDir: break
    p = p.parentDir
  result = true

proc isSSP*(folder: string): bool =
  folder.extractFilename.toLowerAscii.replace(" ", "") in ["soundspaceplus", "ss+"]

iterator productRoots*(roaming: string): string =
  if roaming.acceptable:
    for base in [roaming, roaming/"Godot/app_userdata", roaming/"Redot/app_userdata"]:
      if not dirExists(base) or not acceptable(base): continue
      for name in ["Rhythia2", "Rhythia", "SoundSpacePlus", "Sound Space Plus", "SS+",
                   "Rhythia 2", "Rhythia Nightly", "RhythiaNightly", "Rhythia Rewrite",
                   "RhythiaRewrite", "Rhythia Phoenix", "RhythiaPhoenix", "Phoenix"]:
        let folder = base/name
        if dirExists(folder) and acceptable(folder): yield folder
