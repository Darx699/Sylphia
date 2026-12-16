## Stage one chart/audio pair off the render thread. A replacement cancels
## pending data at the next file boundary. Engine decoding runs on the owner.
import std/atomics
import charts

type
  Job = object
    token: int
    song: Song
  Prepared* = object
    token: int
    chart*: Chart
    audio*: seq[byte]
    error*: string
var
  input: Channel[Job]
  output: Channel[Prepared]
  generation: Atomic[int]
  worker: Thread[void]
  running: bool

proc processJob() {.thread.} =
  while true:
    let j = input.recv()
    if j.token == 0: break
    if j.token != generation.load(): continue
    var reply = Prepared(token: j.token)
    try:
      reply.chart = loadChart(j.song)
      if j.token != generation.load(): continue
      if reply.chart.audio.len > 0:
        reply.audio = move reply.chart.audio
      else:
        reply.audio = reply.chart.readAudio()
      if j.token != generation.load(): continue
      reply.chart.resolveRecording(reply.audio)
    except CatchableError as err:
      reply.error = err.msg
    if j.token == generation.load(): output.send(move reply)

proc cancelLoad*() =
  if not running: return
  discard generation.fetchAdd(1)
  while input.tryRecv().dataAvailable: discard
  while output.tryRecv().dataAvailable: discard

proc prepareSong*(s: Song) =
  if not running:
    input.open()
    output.open()
    createThread(worker, processJob)
    running = true
  cancelLoad()
  input.send(Job(token: generation.load(), song: s))

proc receiveSong*(prepared: var Prepared): bool =
  if not running: return
  while true:
    var msg = output.tryRecv()
    if not msg.dataAvailable: return false
    if msg.msg.token == generation.load():
      prepared = move msg.msg
      return true

proc stopLoader*() =
  if not running: return
  cancelLoad()
  input.send(Job())
  worker.joinThread()
  while output.tryRecv().dataAvailable: discard
  output.close()
  input.close()
  reset output
  reset input
  running = false
