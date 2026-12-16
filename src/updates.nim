## Optional, once per launch. No identifiers, account or game data are sent.
import std/[atomics, json, monotimes, strutils]
include winhttpapi

const
  downloadUrl* = "https://darx699.itch.io/sylphia"
  versionPath = "/wharf/latest?target=darx699/sylphia&channel_name=windows"
  buildVersion* = staticRead("../project.godot").split("config/version=\"")[1].split('"')[0]

proc versionNumber*(tag:string):int =
  var value = tag.strip()
  value.removePrefix("v")
  let parts = value.split('.')
  if parts.len != 3: return -1
  for v in parts:
    if v.len notin 1..3 or not v.allCharsInSet(Digits): return -1
    result = result*1000+parseInt(v)

proc newerBuild*(reply:string):int =
  try:
    if reply.len in 1..2048:
      let version = versionNumber(parseJson(reply){"latest"}.getStr)
      if version > versionNumber(buildVersion): return version
  except CatchableError: discard

var
  checking: Thread[void]
  started:bool
  enabled:Atomic[bool]
  found:Atomic[int]

proc checkOnline() =
  if not enabled.load(): raise newException(IOError,"Offline")
include httpget

proc query() {.thread.} =
  when defined(windows):
    try:
      checkOnline()
      let session = WinHttpOpen(newWideCString("Sylphia/Windows"),1,nil,nil,0)
      if session == nil: return
      defer: discard WinHttpCloseHandle(session)
      if WinHttpSetTimeouts(session,1400,1800,1800,2000) == 0: return
      var location:string
      let body = getOnce(session,"api.itch.io",versionPath,2048,getMonoTime().ticks+5_000_000_000'i64,location)
      if location == "": found.store(newerBuild(body))
    except CatchableError: discard

proc pendingUpdate*(allow,canShow:bool):string =
  enabled.store(allow)
  if not allow or not canShow: return
  if not started:
    started = true
    createThread(checking,query)
  let v = found.exchange(0)
  if v > 0: result = $(v div 1000000) & "." & $(v div 1000 mod 1000) & "." & $(v mod 1000)

proc closeUpdates*() =
  enabled.store(false)
  if started:
    checking.joinThread()
    started = false
