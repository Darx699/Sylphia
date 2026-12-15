## Phosphor duotone glyphs. Balance optical sizes within identical hit targets.
const modIcons = [
  (id: 12, asset: "mods/fire", size: 40.0),
  (id: 13, asset: "mods/flip-horizontal", size: 38.0),
  (id: 14, asset: "mods/flip-vertical", size: 38.0),
  (id: 16, asset: "mods/shield-check", size: 40.0),
  (id: 17, asset: "mods/lightning", size: 38.0),
  (id: 18, asset: "mods/lightning-slash", size: 38.0),
  (id: 19, asset: "mods/skull", size: 40.0),
  (id: 20, asset: "mods/pause-slash", size: 38.0)
]

proc modsPopup() =
  targets.setLen(0)
  discard hot(0,0,1280,720,"dismiss")
  box(-2000,-1200,5280,3120,rgb(0x02030a,0.68))
  glass(361,172,558,376,rgb(0x161b29,0.98),30,17)
  label(395,225,"Mods",27,white,heavy)
  button(752,192,128,40,"Reset","resetMods")
  var caption = tr("Choose modifiers")
  for i,item in modIcons:
    let id = item.id
    let x = 395.0+(i mod 4).float*124.0
    let y = 257.0+(i div 4).float*83.0
    let on = optionValue(id) == "On"
    let over = hot(x,y,114,72,"mod:" & $id)
    if over: caption=tr(optionName(id))
    glass(x,y,114,72,if on: mint.fade(0.17) elif over: white.fade(0.16) else: white.fade(0.06),18,if on: 29 else: 9)
    icon(item.asset, x+57, y+36, item.size, if on: mint else: white)
    if on: disc(x+99,y+14,3.5,mint)
  rawCenter(380,447,520,caption,17,mint)
  button(395,469,57,46,"−","mod:-8")
  center(452,499,132,pref.rules.speed.fmt(2) & "×",19,white)
  button(584,469,57,46,"+","mod:8")
  button(684,469,196,46,"Done","dismiss",true)
