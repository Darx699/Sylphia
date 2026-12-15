## Bulk copying is explicit. Enumeration and staging never modify source files.
## The foreground owns exactly one worker and consumes its bounded progress.
import std/[algorithm, atomics, os, sets, strutils, tables]
import ./[charts, importer]

type
  CopyStatus* = object
    done*, cancelled*: bool
    checked*, total*, imported*, skipped*, errors*: int
  CopyJob = object
    roots: seq[string]
    userDir: string
  Destination = object
    byId: Table[string, string]
    fingerprints, sspmIds: HashSet[string]
  Candidates = object
    visited: HashSet[string]
    registries, charts, phxm: seq[string]
    counted: int

var
  request: Channel[CopyJob]
  updates: Channel[CopyStatus]
  copier: Thread[void]
  cancel: Atomic[bool]
  running: bool

proc stopped(): bool {.gcsafe.} = cancel.load()
proc progress(state: CopyStatus) =
  # Keep the queue bounded even when the game is paused or closing.
  if state.done or updates.peek() == 0: updates.send(state)

func key(path: string): string =
  when defined(windows): path.normalizedPath().toLowerAscii()
  else: path.normalizedPath()

proc localRoot(path: string): string =
  if path.len notin 1..4096 or '\0' in path: return
  result = path.absolutePath().normalizedPath()
  if result.startsWith("\\\\") or result.startsWith("//"): return ""
  var at = result
  while at != "":
    if symlinkExists(at): return ""
    let parent = at.parentDir()
    if parent == at: break
    at = parent

proc collect(list: var Candidates, path, destination: string,
             state: var CopyStatus, depth = 0) =
  if stopped() or list.counted >= 250_000: return
  inc list.counted
  if list.counted == 250_000: inc state.errors
  if depth > 32 or path.len > 4096: return
  let canonical = path.key()
  if canonical == destination or list.visited.containsOrIncl(canonical): return
  if dirExists(path):
    try:
      for kind, child in walkDir(path, checkDir = true):
        if stopped() or list.counted >= 250_000: break
        if kind in {pcDir, pcFile} and not child.extractFilename().startsWith("."):
          list.collect(child, destination, state, depth + 1)
    except CatchableError: inc state.errors
  elif fileExists(path):
    let suffix = path.splitFile().ext.toLowerAscii()
    if suffix == ".sspmr":
      list.registries.add path
    elif suffix == ".phxm":
      list.phxm.add path
    elif suffix == ".sspm" or path.extractFilename().toLowerAscii() == "meta.json":
      list.charts.add path
    elif suffix == ".txt":
      # Skip readmes and unrelated notes in old installation roots. Registry
      # charts with differently named audio are copied by their owning pack.
      for ext in [".mp3", ".ogg", ".wav"]:
        if fileExists(path.changeFileExt(ext)):
          list.charts.add path
          break
  else: inc state.errors

proc remember(index: var Destination, song: Song) =
  index.byId[song.id] = song.fingerprint
  index.fingerprints.incl(song.fingerprint)
  if song.path.splitFile().ext.toLowerAscii() == ".sspm": index.sspmIds.incl(song.id)

proc install(index: var Destination, source, userDir: string,
             incoming: seq[Song], state: var CopyStatus) =
  if stopped() or incoming.len == 0: return
  var duplicates = 0
  for song in incoming:
    # Rhythia may ship the same map in maps/*.sspm and maps/default/*.phxm.
    # Prefer the installed SSPM without treating a different container as a
    # conflicting update. No existing package is modified.
    if song.path.splitFile().ext.toLowerAscii() == ".phxm" and song.id in index.sspmIds:
      inc duplicates
      continue
    if song.id in index.byId and index.byId[song.id] != song.fingerprint:
      inc state.errors # conflicting revision, never replace a user's files
      return
    if song.fingerprint in index.fingerprints: inc duplicates
  if duplicates > 0:
    # Preserve the structure and chart IDs of multi-difficulty Vulnus packs.
    if duplicates == incoming.len: state.skipped += duplicates
    else: inc state.errors
    return
  try:
    let published = stagePackage(source, userDir, incoming, stopped)
    for song in published: index.remember(song)
    state.imported += published.len
  except CatchableError:
    if not stopped(): inc state.errors

proc copyLibrary(job: CopyJob, state: var CopyStatus) =
  let base = localRoot(job.userDir)
  if base == "" or symlinkExists(base / "maps"):
    raise newException(ValueError, "Invalid destination")
  let destination = base.key()
  var list: Candidates
  for root in job.roots:
    if stopped(): return
    let path = localRoot(root)
    if path == "" or path.key().isRelativeTo(destination): inc state.errors
    else: list.collect(path, destination, state)
  list.registries.sort()
  list.charts.sort()
  list.phxm.sort()
  list.charts.add list.phxm
  state.total = list.registries.len + list.charts.len
  state.progress()
  if stopped() or state.total == 0: return
  var index: Destination
  var folders: seq[string]
  for name in ["maps", "packs", "vmaps"]:
    let path = base / name
    if dirExists(path) and not symlinkExists(path): folders.add path
  # The only scan of the destination. Update the in-memory index on commit.
  let existing = scanLibrary(folders, cancelled = stopped)
  for song in existing.songs: index.remember(song)
  var claimed: HashSet[string]
  for source in list.registries:
    if stopped(): return
    try:
      let pack = scanLibrary([source], cancelled = stopped)
      state.errors += pack.rejected
      if pack.songs.len == 0 and pack.rejected == 0: inc state.errors
      # Separate transactions let a large SS+ registry span more than 1 GiB
      # without lifting the per-package budget or rejecting unrelated charts.
      for song in pack.songs:
        if stopped(): return
        claimed.incl(song.path.key())
        index.install(source, base, @[song], state)
        state.progress()
    except CatchableError:
      if not stopped(): inc state.errors
    inc state.checked
    state.progress()
  for source in list.charts:
    if stopped(): return
    if source.key() notin claimed:
      try:
        index.install(source, base, importSources(source), state)
      except CatchableError:
        if not stopped(): inc state.errors
    inc state.checked
    state.progress()

proc run() {.thread.} =
  var state: CopyStatus
  let job = request.recv()
  try: copyLibrary(job, state)
  except CatchableError:
    if not stopped(): inc state.errors
  state.cancelled = stopped()
  state.done = true
  state.progress()

proc cleanup() =
  while updates.tryRecv().dataAvailable: discard
  request.close()
  updates.close()
  reset request
  reset updates
  running = false
  cancel.store(false)

proc startCopy*(roots: seq[string], userDir: string) =
  if running: return
  request.open()
  updates.open()
  cancel.store(false)
  request.send(CopyJob(roots: roots, userDir: userDir))
  try:
    createThread(copier, run)
    running = true
  except CatchableError:
    discard request.recv()
    cleanup()
    raise

proc pollCopy*(summary: var CopyStatus): bool =
  if not running: return false
  let next = updates.tryRecv()
  if not next.dataAvailable: return false
  summary = next.msg
  if summary.done:
    copier.joinThread()
    cleanup()
  true

proc cancelCopy*() =
  if running: cancel.store(true)

proc stopCopy*() =
  if not running: return
  cancelCopy()
  copier.joinThread()
  cleanup()
