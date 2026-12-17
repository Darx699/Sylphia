## The original image stays on the PC. Only a fixed 64×64 RGBA4444 thumbnail
## crosses the network. A remote player can never choose a decoder or dimensions.
import std/base64

const
  avatarSide = 64
  avatarBytes = avatarSide * avatarSide * 2
  avatarChars = ((avatarBytes+2) div 3) * 4

var
  myAvatar: Gd
  playerAvatars: Table[string, Gd]

proc uploadAvatar(encoded:string)

proc encodeAvatar(pixels: openArray[byte]): string =
  if pixels.len != avatarBytes*2: return
  var packed = newSeq[byte](avatarBytes)
  for i in 0..<packed.len:
    let highNibble = (int(pixels[2*i])+8) div 17
    let lowNibble = (int(pixels[2*i+1])+8) div 17
    packed[i] = byte((highNibble shl 4) or lowNibble)
  base64.encode(packed)

proc avatarPixels(encoded: string): seq[byte] =
  if encoded.len != avatarChars or encoded[^1] != '=': return
  for i in 0..<encoded.high:
    if encoded[i] notin Letters + Digits + {'+','/'}: return
  let packed = base64.decode(encoded)
  if packed.len != avatarBytes: return
  result = newSeq[byte](avatarBytes*2)
  for i, c in packed:
    result[2*i] = byte((ord(c) shr 4) * 17)
    result[2*i+1] = byte((ord(c) and 15) * 17)
  # Apply the same antialiased circle on every client, including for opaque photos.
  for i in 0..<avatarSide*avatarSide:
    let dx = float(i mod avatarSide) + 0.5 - avatarSide/2
    let dy = float(i div avatarSide) + 0.5 - avatarSide/2
    let edge = clamp(avatarSide/2 - sqrt(dx*dx+dy*dy),0.0,1.0)
    result[4*i+3] = byte(float(result[4*i+3])*edge)

proc avatarTexture(encoded: string): Gd =
  if encoded.len != avatarChars: return
  if encoded in playerAvatars: return playerAvatars[encoded]
  try:
    let pixels = avatarPixels(encoded)
    if pixels.len == 0: return
    let img = create("Image")
    img.call("set_data",avatarSide,avatarSide,false,5,bytes(pixels))
    img.call("generate_mipmaps")
    result = singleton("ClassDB").call("class_call_static","ImageTexture","create_from_image",img)
    if playerAvatars.len >= 48: playerAvatars.clear()
    playerAvatars[encoded] = result
  except CatchableError:
    # Fall back to the player's initial for malformed thumbnails.
    return

proc setAvatar(encoded: string) =
  if encoded.len == 0:
    reset myAvatar
    playerAvatars.clear()
  else:
    myAvatar = avatarTexture(encoded)

proc drawAvatar(x,y,size:float):bool =
  if myAvatar.kind == 0: return false
  picture(myAvatar,x,y,size,size)
  true

proc drawPlayerAvatar(encoded:string,x,y,size:float):bool =
  let tex = avatarTexture(encoded)
  if tex.kind == 0: return false
  picture(tex,x,y,size,size)
  true

proc readAvatar(path: string): string =
  # The existing backdrop reader validates local paths, file size, header,
  # pixel count and image type before passing these same bytes to the engine.
  let data = readBackdrop(path)
  let ext = if data.validBmp: "bmp" else: data.imageFormat
  var img = create("Image")
  if ext == "" or img.call("load_" & ext & "_from_buffer",bytes(data)).integer != 0:
    raise newException(ValueError,"Could not open this profile picture.")
  let w = img.call("get_width").integer
  let h = img.call("get_height").integer
  let side = min(w,h)
  if w != h:
    img = img.call("get_region",recti((w-side) div 2,(h-side) div 2,side,side))
  img.call("convert",5) # RGBA8
  img.call("resize",avatarSide,avatarSide,4)
  result = encodeAvatar(img.call("get_data").byteData)
  if result.len != avatarChars:
    raise newException(ValueError,"Could not resize this profile picture.")

proc chooseAvatar() =
  when defined(windows):
    if headless: return
    let owner = singleton("DisplayServer").call("window_get_native_handle",1).integer
    var filters = newWideCString(tr("Images (PNG, JPEG, WebP, BMP)") & "\0*.png;*.jpg;*.jpeg;*.webp;*.bmp\0")
    var title = newWideCString(tr("Upload a profile picture"))
    var filename = newWideCString(32768)
    var dialog = BackdropDialog(size:uint32(sizeof(BackdropDialog)),owner:cast[pointer](owner),
      filter:filters,filterIndex:1,title:title,file:filename,maxFile:32768,flags:0x0208180c'u32)
    if openBackdropDialog(addr dialog) != 0:
      try: uploadAvatar(readAvatar($filename))
      except CatchableError as err: report(err.msg)
    elif backdropDialogError() != 0:
      report("Could not open the image picker.")
  else:
    report("Profile picture uploads require Windows.")
