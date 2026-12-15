## A single scan owner so only one thread writes the metadata cache.
## Call the public API from the game thread. Stop before unloading the DLL.
import std/[atomics, os, sets, strutils]
from std/unicode import validateUtf8
import ./charts

type
  Request = object
    revision: int
    roots: seq[string]
    cache: string
    shutdown: bool
  Response = object
    revision: int
    library: Library

var
  requests: Channel[Request]
  completed: Channel[Response]
  scanner: Thread[void]
  generation: Atomic[int]
  active: bool

const
  maxPathListBytes = 4 * 1024 * 1024
  maxRootsPerFile = 4096
  maxPathBytes = 4096

proc folderLines(path: string): seq[string] =
  # Read at most one byte beyond the limit, including if the file grows mid-read.
  try:
    if not fileExists(path): return
    let file = open(path, fmRead)
    defer: file.close()
    let size = file.getFileSize()
    if size <= 0 or size > maxPathListBytes: return
    var data = newString(size.int + 1)
    let count = file.readBuffer(addr data[0], data.len)
    if count > size: return
    data.setLen(count)
    if data.startsWith("\xEF\xBB\xBF"): data = data[3..^1]
    for raw in data.splitLines:
      let value = raw.strip()
      if value.len notin 1..maxPathBytes or value[0] == '#' or
          '\0' in value or value.validateUtf8 != -1: continue
      result.add(value)
      if result.len >= maxRootsPerFile: break
  except CatchableError:
    discard # Optional list absent, locked or unreadable.

proc libraryRoots*(dataDir: string): seq[string] =
  ## Resolve relative paths against the profile's content directory, never CWD.
  var seen = initHashSet[string]()
  proc includeRoot(paths: var seq[string], raw: string) =
    let path =
      if raw.startsWith("user://"): dataDir / raw[7..^1]
      elif raw.isAbsolute(): raw
      else: dataDir / raw
    let canonical = normalizedPath(path)
    let key = when defined(windows): canonical.toLowerAscii() else: canonical
    if not seen.containsOrIncl(key): paths.add(canonical)
  for directory in ["maps", "vmaps", "packs"]: result.includeRoot(directory)
  for list in ["map_folders.txt", "vmap_folders.txt"]:
    for path in folderLines(dataDir / list): result.includeRoot(path)

proc runRequest(job: Request) =
  let current = job.revision
  proc cancelled(): bool {.gcsafe.} = generation.load() != current
  if cancelled(): return
  var response = Response(revision: current)
  try:
    response.library = scanLibrary(job.roots, job.cache, cancelled)
  except CatchableError as error:
    response.library.rejected = 1
    response.library.issues.add("Library scan failed: " & error.msg)
  if not cancelled(): completed.send(move response)

proc scanLoop() {.thread.} =
  while true:
    let job = requests.recv()
    if job.shutdown: break
    runRequest(job)

proc discardQueued[T](channel: var Channel[T]) =
  # Consume abandoned messages so their owned strings and arrays are released.
  while channel.tryRecv().dataAvailable: discard

proc startScan*(roots: seq[string], cachePath: string) =
  ## Supersedes any pending or running scan. Built-ins stay on the main thread.
  if not active:
    requests.open()
    completed.open()
    try:
      createThread(scanner, scanLoop)
    except CatchableError:
      requests.close()
      completed.close()
      reset(requests)
      reset(completed)
      raise
    active = true
  let revision = generation.fetchAdd(1) + 1
  requests.discardQueued()
  completed.discardQueued()
  requests.send(Request(revision: revision, roots: roots, cache: cachePath))

proc takeScan*(lib: var Library): bool =
  ## Nonblocking. Re-check the generation here to cover a completion race.
  if not active: return false
  while true:
    var response = completed.tryRecv()
    if not response.dataAvailable: return false
    if response.msg.revision == generation.load():
      lib = move response.msg.library
      return true

proc stopScan*() =
  ## Safe during an active scan, after a previous stop, or before first use.
  if not active: return
  discard generation.fetchAdd(1)
  requests.discardQueued()
  requests.send(Request(shutdown: true))
  scanner.joinThread()
  completed.discardQueued()
  requests.close()
  completed.close()
  # Nim 2.2 channels keep their old buffer address after close.
  reset(requests)
  reset(completed)
  active = false
