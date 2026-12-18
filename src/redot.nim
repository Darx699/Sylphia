## Small Nim binding for Redot 26.2's single-precision GDExtension ABI.
## One runtime Node2D. Engine objects stay on the main thread.
import std/[tables,math]
type
  Gd* = object
    raw: array[3, uint64]
  Vec* = object
    x*, y*: float32
  Ink* = object
    r*, g*, b*, a*: float32
  GetProc = proc(name: cstring): pointer {.cdecl.}
  InitProc = proc(data: pointer, level: cint) {.cdecl.}
  Init = object
    minimum: cint
    data: pointer
    start, stop: InitProc
  Virtual = proc(obj: pointer, args: ptr UncheckedArray[pointer], ret: pointer) {.cdecl.}
  CreationInfo3 = object
    virtualFlag, abstractFlag, exposed, runtime: uint8
    propertyHooks: array[11, pointer]
    create, free, recreate, getVirtual, getData, callData, getRid, user: pointer
  Convert = proc(dest, src: pointer) {.cdecl.}
  Destroy = proc(dest: pointer) {.cdecl, raises: [].}
  CallableInfo = object
    data, token: pointer
    objectId: uint64
    handler: pointer
    optional: array[7, pointer]
  CallError = object
    code, arg, expected: cint
  AppHooks* = object
    ready*, draw*, exit*: proc(node: Gd)
    tick*: proc(node: Gd, dt: float64)
    input*: proc(node, event: Gd)
var
  hooks: AppHooks
  library: pointer
  names: Table[string, pointer]
  fromType, toType: array[39, Convert]
  dropName, dropString, dropBytes, dropVectors, dropFloats: Destroy
  drop: Destroy
  duplicate: Convert
  nameNew, strNew: proc(dest: pointer, text: cstring) {.cdecl.}
  strRead: proc(src: pointer, dest: cstring, n: int64): int64 {.cdecl.}
  construct, getSingle: proc(name: pointer): pointer {.cdecl.}
  setInstance: proc(obj, name, instance: pointer) {.cdecl.}
  register: proc(lib, cls, base, info: pointer) {.cdecl.}
  unregister: proc(lib, cls: pointer) {.cdecl.}
  callVariant: proc(self, meth, args: pointer, count: int64, ret, err: pointer) {.cdecl.}
  callStatic: proc(kind: cint, meth, args: pointer, count: int64, ret, err: pointer) {.cdecl.}
  vectorIndex: proc(data: pointer, i: int64): pointer {.cdecl.}
  floatIndex: proc(data: pointer, i: int64): pointer {.cdecl.}
  byteIndex: proc(data: pointer, i: int64): pointer {.cdecl.}
  makeVariant: proc(kind: cint, dest, args: pointer, n: cint, err: pointer) {.cdecl.}
  variantIndex: proc(value: pointer, index: int64, dest, valid, bounds: pointer) {.cdecl.}
  variantStr: proc(value, dest: pointer) {.cdecl.}
  makeCallable: proc(dest, info: pointer) {.cdecl.}
  dropCallable: Destroy
  receiveFiles: proc(paths: seq[string])
  closeRequested: proc()

proc kind*(a: Gd): int = int(a.raw[0] and 0xffffffff'u64)
proc `=destroy`(a: Gd) =
  if a.kind != 0 and drop != nil: drop(addr a.raw)
proc `=copy`(a: var Gd, b: Gd) =
  if addr(a) == addr(b): return
  `=destroy`(a)
  duplicate(addr a, addr b)

proc sym(s: string): pointer =
  if not names.hasKey(s):
    var p: pointer
    nameNew(addr p, s.cstring)
    names[s] = p
  addr names[s]

proc wrap(kind: int, p: pointer): Gd = fromType[kind](addr result, p)
proc v*(x: Gd): Gd = x
proc v*(x: bool): Gd = wrap(1, addr x)
proc v*(x: SomeInteger): Gd =
  var n = int64(x)
  wrap(2, addr n)
proc v*(x: SomeFloat): Gd =
  var n = float64(x)
  wrap(3, addr n)
proc v*(x: string): Gd =
  var p: pointer
  strNew(addr p, x.cstring)
  result = wrap(4, addr p)
  dropString(addr p)
proc v*(x: Vec): Gd = wrap(5, addr x)
proc v*(x: Ink): Gd = wrap(20, addr x)
proc vec*(x, y: float64): Vec = Vec(x: x.float32, y: y.float32)
proc rectSize*(a:Gd): Vec =
  var r: array[2,Vec]
  toType[7](addr r, addr a)
  r[1]
proc rect*(x, y, w, h: float64): Gd =
  var r = [vec(x, y), vec(w, h)]
  wrap(7, addr r)
proc vec3*(x, y, z: float): Gd =
  var value = [x.float32, y.float32, z.float32]
  wrap(9, addr value)
proc transform3*(x, y, z, size: float): Gd =
  let s = size.float32
  var value = [s, 0'f32, 0, 0, s, 0, 0, 0, s, x.float32, y.float32, z.float32]
  wrap(18, addr value)
func noteBasis*(size,xx,yy,zz:float):array[9,float32] =
  if xx == 0 and yy == 0 and zz == 0:
    let s = size.float32
    return [s, 0'f32, 0, 0, s, 0, 0, 0, s]
  let (a,b,c,d,e,f) = (cos(xx),sin(xx),cos(yy),sin(yy),cos(zz),sin(zz))
  for i,t in [e*c, e*d*b-f*a, e*d*a+f*b, f*c, f*d*b+e*a, f*d*a-e*b, -d, c*b, c*a]:
    result[i] = float32(t*size)
proc turned*(x,y,z,size,xx,yy,zz:float):Gd =
  var m:array[12,float32]
  for i,t in noteBasis(size,xx,yy,zz): m[i] = t
  m[9]=x.float32
  m[10]=y.float32
  m[11]=z.float32
  wrap(18,addr m)
proc vec2i*(x, y: int): Gd =
  var value = [x.int32, y.int32]
  wrap(6, addr value)
proc recti*(x, y, w, h: int): Gd =
  var r = [x.int32, y.int32, w.int32, h.int32]
  wrap(8, addr r)
proc obj(p: pointer): Gd = wrap(24, addr p)
proc singleton*(s: string): Gd = obj(getSingle(sym(s)))
proc create*(s: string): Gd = obj(construct(sym(s)))
proc boolean*(a: Gd): bool = toType[1](addr result, addr a)
proc integer*(a: Gd): int = toType[2](addr result, addr a)
proc number*(a: Gd): float64 = toType[3](addr result, addr a)
proc point*(a: Gd): Vec = toType[5](addr result, addr a)
proc pixelPosition*(a: Gd): Vec =
  var coords: array[2,int32]
  toType[6](addr coords,addr a)
  vec(coords[0].float,coords[1].float)
proc `$`*(a: Gd): string =
  var p: pointer
  variantStr(addr a, addr p)
  let n = strRead(addr p, nil, 0)
  result = newString(n)
  if n > 0: discard strRead(addr p, cast[cstring](addr result[0]), n)
  dropString(addr p)
proc at*(a: Gd, i: int): Gd =
  var ok, oob: uint8
  variantIndex(addr a, i, addr result, addr ok, addr oob)
proc invoke(a: Gd, m: string, args: openArray[Gd], staticType = 0): Gd =
  var pointers: array[16, pointer]
  var err: CallError
  for i in 0..<args.len: pointers[i] = addr args[i]
  let name = sym(m)
  if staticType == 0:
    callVariant(addr a, name, addr pointers, args.len, addr result, addr err)
  else:
    callStatic(staticType.cint, name, addr pointers, args.len, addr result, addr err)
  if err.code != 0:
    raise newException(ValueError, "Redot method " & m & " error " & $err.code & " arg " & $err.arg &
        " expected " & $err.expected)
proc call*(a: Gd, m: string, args: varargs[Gd, v]): Gd {.discardable.} = invoke(a, m, args)
proc bytes*(data: openArray[byte]): Gd =
  var err: CallError
  makeVariant(29, addr result, nil, 0, addr err)
  if data.len == 0: return
  result.call("resize", data.len)
  var packed: array[2, uint64]
  toType[29](addr packed, addr result)
  copyMem(byteIndex(addr packed, 0), addr data[0], data.len)
  result = wrap(29, addr packed)
  dropBytes(addr packed)
proc byteData*(data:Gd): seq[byte] =
  if data.kind != 29: return
  result.setLen(data.call("size").integer)
  if result.len == 0: return
  var packed:array[2,uint64]
  toType[29](addr packed,addr data)
  copyMem(addr result[0],byteIndex(addr packed,0),result.len)
  dropBytes(addr packed)
proc packedPoints*(data: openArray[Vec]): Gd =
  var err: CallError
  makeVariant(35, addr result, nil, 0, addr err)
  if data.len == 0: return
  result.call("resize", data.len)
  var packed: array[2, uint64]
  toType[35](addr packed, addr result)
  reset result # release the shared array before obtaining mutable storage
  copyMem(vectorIndex(addr packed, 0), addr data[0], data.len*sizeof(Vec))
  result = wrap(35, addr packed)
  dropVectors(addr packed)
proc noteBuffer*(data: openArray[array[16,float32]]): Gd =
  # MultiMesh buffer layout for TRANSFORM_3D with per-instance colors.
  var err: CallError
  makeVariant(32, addr result, nil, 0, addr err)
  if data.len == 0: return
  result.call("resize", data.len * 16)
  var packed: array[2, uint64]
  toType[32](addr packed, addr result)
  reset result
  copyMem(floatIndex(addr packed, 0), addr data[0], data.len*sizeof(data[0]))
  result = wrap(32, addr packed)
  dropFloats(addr packed)
proc loadResource*(path: string): Gd = singleton("ResourceLoader").call("load", path)
proc onFiles(data: pointer, args: ptr UncheckedArray[ptr Gd], count: int64, ret: pointer,
    err: ptr CallError) {.cdecl.} =
  err.code = 0
  try:
    if count != 1: return
    var paths: seq[string]
    let files = args[0][]
    for i in 0..<min(64, files.call("size").integer):
      paths.add $files.at(i)
    receiveFiles(paths)
  except Exception as e: echo "File drop failed: ", e.msg
proc connectDrop*(node: Gd, handler: proc(paths: seq[string])) =
  receiveFiles = handler
  var info = CallableInfo(token: library, handler: cast[pointer](onFiles))
  var cb: array[2, uint64]
  makeCallable(addr cb, addr info)
  node.call("get_window").call("connect", "files_dropped", wrap(25, addr cb))
  dropCallable(addr cb)
proc onClose(data, args: pointer, count: int64, ret: pointer, err: ptr CallError) {.cdecl.} =
  err.code = 0
  closeRequested()
proc connectClose*(node: Gd, handler: proc()) =
  closeRequested = handler
  var info = CallableInfo(token: library, handler: cast[pointer](onClose))
  var cb: array[2, uint64]
  makeCallable(addr cb, addr info)
  if node.call("get_window").call("connect", "close_requested", wrap(25, addr cb)).integer == 0:
    node.call("get_tree").call("set_auto_accept_quit", false)
  dropCallable(addr cb)
proc newNode(data: pointer): pointer {.cdecl.} =
  result = construct(sym("Node2D"))
  setInstance(result, sym("SylphiaGame"), result)
proc freeNode(data, instance: pointer) {.cdecl.} = discard

template callback(name, body: untyped) =
  proc name(nodePtr: pointer, args: ptr UncheckedArray[pointer], ret: pointer) {.cdecl.} =
    try:
      let node {.inject.} = obj(nodePtr)
      let params {.inject, used.} = args
      if not singleton("Engine").call("is_editor_hint").boolean:
        body
    except Exception as e:
      echo "SYLPHIA ERROR ", e.msg, " ", e.getStackTrace()

callback(onReady): hooks.ready(node)
callback(onDraw): hooks.draw(node)
callback(onTick): hooks.tick(node, cast[ptr float64](params[0])[])
callback(onInput): hooks.input(node, wrap(24, params[0]))
callback(onExit): hooks.exit(node)

proc resolve(data, methodName: pointer): Virtual {.cdecl.} =
  let key = cast[ptr pointer](methodName)[]
  template match(s: string, handler: Virtual) =
    if key == cast[ptr pointer](sym(s))[]: return handler
  match("_ready", onReady)
  match("_process", onTick)
  match("_input", onInput)
  match("_draw", onDraw)
  match("_exit_tree", onExit)

proc start(data: pointer, level: cint) {.cdecl.} =
  if level != 2: return
  var info = CreationInfo3(exposed: 1, runtime: 1, create: cast[pointer](newNode),
    free: cast[pointer](freeNode), getVirtual: cast[pointer](resolve))
  for s in ["Node2D", "SylphiaGame", "_ready", "_process", "_input", "_draw", "_exit_tree"]:
    discard sym(s)
  register(library, sym("SylphiaGame"), sym("Node2D"), addr info)
proc stop(data: pointer, level: cint) {.cdecl.} =
  if level != 2: return
  unregister(library, sym("SylphiaGame"))
  for p in names.mvalues: dropName(addr p)
  names.clear()
  drop = nil
proc initialize*(get: GetProc, lib: pointer, init: ptr Init, app: AppHooks): uint8 =
  library = lib
  hooks = app
  template bindApi(field: untyped, s: string) =
    field = cast[typeof(field)](get(s))
    if field == nil:
      echo "Missing Redot API ", s
      return 0
  bindApi(drop, "variant_destroy")
  bindApi(duplicate, "variant_new_copy")
  bindApi(nameNew, "string_name_new_with_utf8_chars")
  bindApi(strNew, "string_new_with_utf8_chars")
  bindApi(strRead, "string_to_utf8_chars")
  bindApi(variantStr, "variant_stringify")
  bindApi(construct, "classdb_construct_object")
  bindApi(getSingle, "global_get_singleton")
  bindApi(setInstance, "object_set_instance")
  bindApi(register, "classdb_register_extension_class3")
  bindApi(unregister, "classdb_unregister_extension_class")
  bindApi(callVariant, "variant_call")
  bindApi(callStatic, "variant_call_static")
  bindApi(makeVariant, "variant_construct")
  bindApi(variantIndex, "variant_get_indexed")
  bindApi(vectorIndex, "packed_vector2_array_operator_index")
  bindApi(floatIndex, "packed_float32_array_operator_index")
  bindApi(byteIndex, "packed_byte_array_operator_index")
  bindApi(makeCallable, "callable_custom_create2")
  var getFrom, getTo: proc(kind: cint): Convert {.cdecl.}
  var getDrop: proc(kind: cint): Destroy {.cdecl.}
  bindApi(getFrom, "get_variant_from_type_constructor")
  bindApi(getTo, "get_variant_to_type_constructor")
  bindApi(getDrop, "variant_get_ptr_destructor")
  for i in [1, 2, 3, 4, 5, 6, 7, 8, 9, 18, 20, 24, 25, 29, 32, 35]:
    fromType[i] = getFrom(i.cint)
    toType[i] = getTo(i.cint)
  dropName = getDrop(21)
  dropCallable = getDrop(25)
  dropString = getDrop(4)
  dropBytes = getDrop(29)
  dropFloats = getDrop(32)
  dropVectors = getDrop(35)
  init[] = Init(minimum: 2, start: start, stop: stop)
  result = 1
template entryPoint*(app: AppHooks) =
  proc sylphia_init(get: GetProc, lib: pointer, init: ptr Init): uint8 {.cdecl, exportc, dynlib.} =
    initialize(get, lib, init, app)
