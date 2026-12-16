## settingsScreen is included after controls and screens.
from std/unicode import toLower

proc settingsText(en, fr, es: string): string =
  case languageId
  of 1: fr
  of 2: es
  else: en

include settinghints

proc localSetting(id: int): string =
  case id
  of 96: settingsText("UI scale", "Échelle de l’interface", "Escala de interfaz")
  of 97: settingsText("Show FPS", "Afficher les IPS", "Mostrar FPS")
  of 98: settingsText("Discord presence", "Statut Discord", "Estado en Discord")
  of 99: settingsText("Tablet mode", "Mode tablette", "Modo tableta")
  of 100: settingsText("Angled notes", "Notes inclinées", "Notas inclinadas")
  of 101: settingsText("Half ghost strength", "Intensité du semi-fantôme", "Intensidad del semifantasma")
  of 102: settingsText("Replay mod badges", "Icônes de mods en replay", "Mods en repeticiones")
  of 103: settingsText("Adaptive UI", "Interface adaptative", "Interfaz adaptable")
  else: tr(optionName(id))

proc settingTabName(index: int): string =
  if index == 1: settingsText("Gameplay", "Jeu", "Juego")
  else: tr(settingsTabs[index])

proc searchKey(s: string): string =
  result = s.toLower()
  for (accent, plain) in [("á","a"),("à","a"),("â","a"),("ä","a"),("é","e"),("è","e"),
                          ("ê","e"),("ë","e"),("î","i"),("í","i"),("ï","i"),("ñ","n"),
                          ("ó","o"),("ô","o"),("ú","u"),("ù","u"),("û","u"),("ç","c"),
                          ("’"," "),("'"," "),("-"," ")]:
    if accent in result: result = result.replace(accent, plain)

proc matchingSettings(): seq[int] =
  ## A search spans all categories and accepts English or localised labels.
  ## Cache the result until the keyboard input or locale changes.
  var lastSearch {.global.}: string
  var lastLanguage {.global.}: int
  var ids {.global.}: seq[int]
  if settingsQuery.strip.len == 0:
    if tab in 0..<profileTab: return rows[tab]
    return
  if settingsQuery != lastSearch or languageId != lastLanguage:
    lastSearch = settingsQuery
    lastLanguage = languageId
    ids.setLen(0)
    let words = searchKey(settingsQuery).splitWhitespace()
    for category, section in rows:
      let group = settingsTabs[category] & " " & settingTabName(category)
      for id in section:
        var names = group & " " & optionName(id) & " " & localSetting(id)
        case id
        of 23: names.add " approach speed note speed"
        of 24: names.add " image background wallpaper " & tr("Choose image") & " " & tr("Choose a background")
        of 25: names.add " note colors colours picker custom rgb hex couleurs des notes sélecteur personnalisé colores de notas selector personalizado"
        of 37:
          for mode in ["Fixed", "Half lock", "Full lock", "Reverse lock"]:
            names.add " " & mode & " " & tr(mode)
        of 40: names.add " audio output speakers headphones device " & tr("Audio output") & " " & tr("Test audio")
        of 88..90: names.add " replay " & tr("Replay")
        of 96: names.add " interface size zoom"
        of 97: names.add " frame rate counter"
        of 98: names.add " rich presence rpc"
        of 99: names.add " stylus pen"
        of 100: names.add " direction tilt angle next note orientation inclinaison siguiente dirección"
        of 101: names.add " transparency opacity fade"
        of 102: names.add " modifier icons playback"
        of 103: names.add " menu layout density song list scale size zoom"
        else: discard
        let key = searchKey(names)
        var ok = true
        for word in words:
          if word notin key:
            ok = false
            break
        if ok: ids.add id
  ids

proc drawSettingRow(slot, id: int) =
  let (x, y) = settingPosition(slot)
  let spec = numberSpec(id)
  let numeric = spec.high > 0
  let value = if numeric: "" else: optionValue(id)
  let toggle = not numeric and value in ["On", "Off"] and id notin [24, 25, 85]
  let over = toggle and hot(x, y, settingWidth, settingHeight, "option:" & $(id+1))
  glass(x, y, settingWidth, settingHeight, white.fade(if over: 0.118 else: 0.057), 16, if over: 25 else: 8)
  rawLabel(x+20, y+35, localSetting(id), 18, white, heavy, if toggle: 336 elif id == 25: 156 else: 258)
  if toggle:
    let enabled = value == "On"
    let ink = if enabled: mint else: dim
    right(x+355, y+35, 115, value, 16, ink, regular)
    glass(x+488, y+15, 56, 28, ink.fade(if enabled: 0.28 else: 0.11), 14, if over: 36 else: 12)
    disc(x+(if enabled: 529 else: 503), y+29, 10, if over: white else: ink)
    return
  if id == 85:
    if hot(x+350, y+8, 151, 42, "tint") or edit == tintField:
      glass(x+350, y+8, 151, 42, white.fade(0.10))
    disc(x+286, y+29, 7, rgb(pref.cursorColor))
  elif id == 25:
    # Arrows are registered last so they retain priority over the row.
    let active = hot(x, y, settingWidth, settingHeight, "palette")
    glass(x+350, y+8, 151, 42, mint.fade(if active: 0.21 else: 0.08), 14, if active: 22 else: 0)
    let swatches = noteColors(pref)
    if swatches.len <= 5:
      for i, colour in swatches:
        let px = x+286-23*(swatches.high-i).float
        disc(px,y+29,10,white.fade(0.35))
        disc(px,y+29,8,rgb(colour))
    else:
      paletteStrip(swatches,x+184,y+21,111,16)
      frame(x+184,y+21,111,16,white.fade(0.35))
  button(x+304, y+8, 42, 42, if numeric: "−" else: "←", "option:" & $(-id-1))
  if numeric:
    let active = numberId == id
    let pointed = hot(x+350,y+8,150,42,"number:" & $id)
    let ink = if active and numberInvalid: peach else: mint
    glass(x+350,y+8,150,42,ink.fade(if active: 0.18 elif pointed: 0.11 else: 0.042),13,
      if active: 28 elif pointed: 17 else: 5)
    if active and numberSelected: glass(x+358,y+14,134,30,ink.fade(0.19),8,0)
    let display = if not active: numberLabel(id,spec)
                  elif numberSelected: numberInput
                  else: numberInput[0..<numberCaret] & "│" & numberInput[numberCaret..^1]
    rawCenter(x+355,y+35,140,display,17,if active and not numberInvalid: white else: ink)
  else:
    let display = if id == 85 and edit == tintField: tintEntry.short(10) & "│"
                  elif id == 24 and pref.world >= 4: value
                  else: tr(value)
    rawCenter(x+350, y+35, 148, display, 17, mint)
  button(x+504, y+8, 42, 42, if numeric: "+" else: "→", "option:" & $(id+1))

proc drawProfileSettings() =
  glass(60, 237, 564, 214, white.fade(0.055), 24, 10)
  glass(638, 237, 564, 214, white.fade(0.055), 24, 10)
  label(84, 279, "Active profile   /   " & $data.profiles.len & " saved", 17, dim)
  rawLabel(84, 340, pref.name, 31, mint, heavy, 509)
  button(84, 373, 248, 51, "Switch profile", "setprofile", false, not connected and data.profiles.len > 1)
  button(346, 373, 251, 51, if confirmDelete: "Confirm delete" else: "Delete", "delete", false,
    not connected and data.profiles.len > 1)
  label(662, 279, "Display name", 17, dim)
  field(662, 303, 514, nameEntry, "Enter a display name", "name", edit == nameField)
  button(662,373,217,51,"Rename","rename",false, not connected and
    nameEntry.strip.len > 0 and nameEntry.strip != pref.name)
  button(891, 373, 285, 51, "Save as new profile", "addprofile", true, not connected and
    nameEntry.strip.len > 0 and data.profiles.len < 16)
  label(62,497,"Import settings",20,white,heavy)
  label(273,497,"Drop a settings file or profile folder here",16,dim,regular,885)
  button(60,519,52,48,"←","migrationSource:-1",false,migrationItems.len>1)
  if migrationIndex in 0..<migrationItems.len:
    rawCenter(120,550,569,migrationItems[migrationIndex].label.short(56),16,mint)
  else: center(120,550,569,"No profiles detected",16,dim)
  button(697,519,52,48,"→","migrationSource:1",false,migrationItems.len>1)
  button(766,519,155,48,"Refresh","findProfiles")
  button(935,519,267,48,"Import settings","migrate",true,
    migrationItems.len > 0 and not connected and data.profiles.len < 16)
  for i,t in targets:
    if (if keyboardNav: i == focus else: t.contains(pointerX,pointerY)):
      if t.action == "migrate":
        label(61, 623, "Imports the active settings and matching favourites into a new profile. Original files stay intact.",
          17, dim, regular, 1128)
      elif t.action == "rename":
        label(61,623,"Rename keeps your settings, favourites and scores.",16,dim)
      elif t.action in ["name","addprofile"]:
        rawLabel(61, 623, settingsText("New profiles copy your current settings.",
          "Les nouveaux profils reprennent tes réglages actuels.",
          "Los perfiles nuevos copian tus ajustes actuales."), 16, dim, regular, 1128)

proc drawAudioPicker() =
  label(62, 602, "Audio output", 17, dim, regular, 155)
  button(220, 574, 43, 43, "←", "audioDevice:-1")
  rawCenter(269, 602, 411, if outputName == "Default": tr("System default") else: outputName.short(48), 16, white)
  button(686, 574, 43, 43, "→", "audioDevice:1")
  box(752, 594, 205, 4, white.fade(0.13))
  box(752, 594, 205*audioMeter, 4, mint)
  button(978, 574, 223, 43, if previewing: "Stop" else: "Test audio", "soundCheck")

const
  settingTrackHeight = 4*settingStep+settingHeight
  settingTrackX = settingLeft+settingStride+settingWidth+18
  settingRows = settingsPerPage div 2
var
  settingsLastRow: int
  settingsThumbHeight, settingsGrab: float
  settingsDragging: bool

proc thumbY():float =
  settingTop + (settingTrackHeight-settingsThumbHeight)*settingsPage.float/max(1,settingsLastRow).float

proc settingScrollGesture(e:Gd,touch,button:bool):bool =
  if settingsLastRow <= 0 or (tab == profileTab and settingsQuery.strip.len == 0):
    settingsDragging = false
    return false
  if button and e.call("is_pressed").boolean:
    settingsDragging = abs(pointerX-settingTrackX) <= 15 and
      pointerY in settingTop..settingTop+settingTrackHeight
    if not settingsDragging: return false
    finishNumber(blur=true)
    let delta = pointerY-thumbY()
    settingsGrab = if delta in 0.0..settingsThumbHeight: delta else: settingsThumbHeight/2
  elif not settingsDragging: return false
  elif button or (not touch and (e.call("get_button_mask").integer and 1) == 0):
    settingsDragging = false
    return true
  let fraction = (pointerY-settingTop-settingsGrab)/(settingTrackHeight-settingsThumbHeight)
  settingsPage = round(clamp(fraction,0.0,1.0)*settingsLastRow.float).int
  true

proc settingsScreen() =
  let searching = settingsQuery.strip.len > 0
  visibleSettings.setLen(0)
  label(60, 151, "Settings", 36, white, heavy, 298)
  rawLabel(369, 147, pref.name.short(28), 16, dim, regular, 257, 2)
  let hint = settingsText("Search all settings", "Rechercher un réglage", "Buscar en todos los ajustes")
  field(655, 113, if searching: 439 else: 547, settingsQuery, hint, "settingSearch", edit == settingField)
  if searching: button(1105, 113, 97, 46, "Clear", "settingClear")
  for i in 0..profileTab:
    let x = 60.0 + i.float*164
    let selectedTab = i == tab and not searching
    let over = hot(x, 174, 158, 44, "tab:" & $i)
    if selectedTab or over:
      glass(x, 174, 158, 44, if selectedTab: mint.fade(0.14) else: white.fade(0.08), 17, 0)
    rawCenter(x+6, 202, 146, settingTabName(i), 17, if selectedTab: mint elif over: white else: dim)
  if tab == profileTab and not searching:
    settingsLastRow = 0
    drawProfileSettings()
  else:
    let ids = matchingSettings()
    let last = max(0, (ids.len+1) div 2 - settingRows)
    settingsLastRow = last
    settingsPage = clamp(settingsPage, 0, last)
    let first = settingsPage * 2
    for i in first ..< min(first+settingsPerPage, ids.len): visibleSettings.add ids[i]
    var pointed = if keyboardNav: -1 else: hoveredSetting(pointerX, pointerY)
    for slot, id in visibleSettings:
      let start = targets.len
      drawSettingRow(slot, id)
      if keyboardNav and focus in start..<targets.len: pointed = id
    if numberId >= 0 and numberId in visibleSettings: pointed = numberId
    if popover != "" or showHelp: pointed = -1
    let audioRow = (tab == 5 and not searching) or (searching and 40 in visibleSettings)
    let imageRow = (tab == 3 and not searching) or (searching and 24 in visibleSettings)
    if pointed >= 0:
      let pos = settingPosition(visibleSettings.find(pointed))
      let invalid = pointed == numberId and numberInvalid
      let ink = if invalid: peach else: mint
      var hintText = settingHint(pointed)
      if pointed == numberId:
        hintText = numberRange(pointed)
        if invalid:
          hintText = settingsText("Enter a value in range", "Saisis une valeur valide", "Introduce un valor válido") &
            "   ·   " & hintText
        else:
          hintText.add settingsText("   ·   Enter to apply   ·   Esc to cancel",
            "   ·   Entrée pour valider   ·   Échap pour annuler",
            "   ·   Intro para aplicar   ·   Esc para cancelar")
      glass(pos.x+6, pos.y+15, 3, 28, ink, 1, 0)
      # Use the empty fifth row on Audio. A full search page has space beside Back.
      if audioRow and visibleSettings.len > 8:
        rawLabel(292, 675, hintText, 16, ink, regular, if last > 0: 480 else: 909)
      else:
        rawLabel(61, if audioRow: 541 else: 604, hintText, 18, ink, regular,
          if imageRow: 889 else: 1140)
    if ids.len == 0:
      rawCenter(60, 363, 1142, settingsText("No matching settings", "Aucun réglage trouvé",
        "No se encontraron ajustes"), 23, white)
      button(516, 392, 238, 46, "Clear", "settingClear")
    elif audioRow:
      drawAudioPicker()
    elif imageRow:
      button(977, 574, 225, 46, "Choose image", "image")
    if not searching:
      let confirm = resetTab == tab and time < resetUntil
      let title = if confirm: settingsText("Confirm reset", "Confirmer", "Confirmar")
                  else: settingsText("Reset tab", "Réinitialiser l’onglet", "Restablecer pestaña")
      button(285,647,212,45,title,"resetTab",confirm)
    if last > 0:
      settingsThumbHeight = max(32.0, settingTrackHeight*settingRows.float/(last+settingRows).float)
      let active = settingsDragging or (abs(pointerX-settingTrackX) <= 15 and
        pointerY in settingTop..settingTop+settingTrackHeight)
      glass(settingTrackX-3,settingTop,6,settingTrackHeight,white.fade(0.1),3,0)
      glass(settingTrackX-3,thumbY(),6,settingsThumbHeight,mint.fade(if active: 1.0 else: 0.62),3,0)
      button(936,647,46,45,"↑","settingPage:-1",false,settingsPage > 0)
      rawCenter(985,675,168,$(first+1) & "–" & $(first+visibleSettings.len) & "  /  " & $ids.len,16,dim)
      button(1156,647,46,45,"↓","settingPage:1",false,settingsPage < last)
  if not searching:
    button(if tab == profileTab: 285.0 else: 511.0,647,226,45,
      settingsText("Open user folder","Dossier utilisateur","Carpeta de usuario"),"openFolder")
  button(60, 647, 211, 45, "Back to library", "library")
