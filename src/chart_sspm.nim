## Included by charts.nim. A reader walks one non-overlapping SSPM section
## at a time. Header counts and offsets are checked before allocations.
type
  SspmSection = tuple[start, size: int]
  MarkerDefinition = object
    note: bool
    fields: seq[int]

proc parseSspm*(data: string, withAudio = true): Chart =
  require data.len <= MaxMedia and data.startsWith("SS+m"), "Invalid SSPM"
  var pos = 4
  var limit = data.len
  var warnings = 0

  proc advance(n: int) =
    require n >= 0 and n <= limit - pos, "Truncated SSPM at byte " & $pos
    pos += n

  proc take(n: int): string =
    advance(n)
    data[pos-n ..< pos]

  proc number(n: int): uint64 =
    advance(n)
    for i in 0..<n:
      result = result or (uint64(ord(data[pos-n+i])) shl (i*8))

  template u8(): int = int(number(1))
  template u16(): int = int(number(2))
  template u32(): int64 = int64(number(4))

  proc bounded(n: int, maximum: int): int =
    let v = number(n)
    require v <= uint64(maximum), "SSPM count or size exceeds limit"
    int(v)

  proc line(): string =
    let begin = pos
    while pos < limit and data[pos] != '\n':
      require pos-begin < 65535, "SSPM line too long"
      inc pos
    result = metadata(data[begin ..< pos])
    advance(1)

  proc name(): string = metadata(take(u16()))

  proc position(): Note =
    case u8()
    of 0:
      result.x = float64(u8())
      result.y = float64(u8())
    of 1:
      result.x = float64(cast[float32](uint32(number(4))))
      result.y = float64(cast[float32](uint32(number(4))))
    else:
      raise newException(ValueError, "Unknown SSPM position type")
    require coordinate(result.x) and coordinate(result.y), "Invalid SSPM position"

  proc selectSection(section: SspmSection) =
    pos = section.start
    limit = pos + section.size

  var fieldBudget = 2_000_000
  proc skipValue(tag: int, depth = 0) =
    dec fieldBudget
    require depth <= 8 and fieldBudget >= 0, "SSPM data too complex"
    case tag
    of 1..4: advance(1 shl (tag - 1))
    of 5:
      let value = cast[float32](uint32(number(4)))
      require abs(value) < Inf, "Nonfinite SSPM float"
    of 6:
      let value = cast[float64](number(8))
      require abs(value) < Inf, "Nonfinite SSPM double"
    of 7: discard position()
    of 8, 9: advance(u16())
    of 10: advance(bounded(4, MaxText))
    of 11: advance(bounded(4, MiB))
    of 12:
      let kind = u8()
      require kind in 1..12, "Invalid SSPM array element type"
      let size = u32()
      let count = u16()
      let start = pos
      for i in 0..<count: skipValue(kind, depth+1)
      # Older writers leave array byte counts at zero.
      if size != 0 and size != pos - start: inc warnings
    else: raise newException(ValueError, "Unknown SSPM data type")

  var audio, cover: SspmSection
  let version = u16()
  case version
  of 1:
    require u16() == 0, "Invalid SSPM v1 reserved header"
    result.song.id = line()
    result.song.title = line()
    result.song.creator = line()
    result.song.durationUs = u32() * 1000
    let notes = bounded(4, MaxNotes)
    result.song.difficulty = u8() - 1
    let coverType = u8()
    if coverType == 1:
      let height = u16()
      let width = u16()
      require height > 0 and width > 0 and height * width <= 32 * MiB,
        "Invalid SSPM raw cover"
      advance(2) # mipmaps and image type, unused for gameplay
    require coverType in 0..2, "Invalid SSPM cover type"
    if coverType != 0:
      let size = bounded(8, MaxText)
      if coverType == 2: cover = (pos, size)
      advance(size)
    case u8()
    of 0: discard
    of 1:
      audio.size = bounded(8, MaxMedia)
      audio.start = pos
      advance(audio.size)
    else: raise newException(ValueError, "Invalid SSPM audio type")
    for i in 0..<notes:
      let time = u32() * 1000
      var note = position()
      note.timeUs = time
      result.notes.add note
    if pos != limit: inc warnings

  of 2:
    require u32() == 0, "Invalid SSPM v2 reserved header"
    let declaredHash = take(20)
    result.song.durationUs = u32() * 1000
    let notes = bounded(4, MaxNotes)
    let markers = bounded(4, 200_000)
    result.song.difficulty = u8() - 1
    advance(2) # rating
    let hasAudio = u8() != 0
    let hasCover = u8() != 0
    if u8() != 0: inc warnings # unsupported custom mods
    var sections: array[5, SspmSection]
    var first = data.len
    for i in 0..<sections.len:
      let start = bounded(8, data.len)
      let size = bounded(8, data.len)
      require size <= data.len - start, "SSPM section outside file"
      if size == 0: continue
      require start >= 128, "SSPM section inside header"
      for j in 0..<i:
        let other = sections[j]
        require other.size == 0 or start >= other.start + other.size or
          start + size <= other.start, "Overlapping SSPM sections"
      sections[i] = (start, size)
      first = min(first, start)
    let custom = sections[0]
    if hasAudio: audio = sections[1]
    if hasCover: cover = sections[2]
    if hasAudio != (sections[1].size > 0) or hasCover != (sections[2].size > 0):
      inc warnings
    let definitions = sections[3]
    let events = sections[4]
    limit = first
    result.song.id = name()
    result.song.title = name()
    result.recordingName = name()
    # Some SS+ writers always serialize their template in this field.
    # Preserve the map name and defer incomplete credits to the loader.
    if splitCredits(result.recordingName) == default(TrackCredits):
      result.recordingName = ""
    let authors = bounded(2, 4096)
    for i in 0..<authors:
      if i > 0: result.song.creator.add ", "
      result.song.creator.add name()
      require result.song.creator.len <= 65535, "SSPM author list too large"

    if custom.size > 0:
      selectSection(custom)
      let fields = bounded(2, 4096)
      for i in 0..<fields:
        require name() != "", "Missing SSPM custom field name"
        let tag = u8()
        if tag notin 1..12:
          # Legacy SS+ writers sometimes emit a private tag here. The optional
          # metadata section has already been range- and overlap-checked.
          # Never interpret those bytes as events or loosen event validation.
          inc warnings
          break
        skipValue(tag)
      if pos != limit: inc warnings

    selectSection(definitions)
    var schema = newSeq[MarkerDefinition](u8())
    for item in schema.mitems:
      let label = name()
      require label != "", "Missing SSPM marker type name"
      item.note = label == "ssp_note"
      let count = bounded(1, 64)
      for i in 0..<count:
        let field = u8()
        require field in 1..12, "Invalid SSPM marker field type"
        item.fields.add field
      if u8() != 0: inc warnings
    if pos != limit: inc warnings

    selectSection(events)
    for i in 0..<markers:
      let time = u32() * 1000
      result.song.durationUs = max(result.song.durationUs, time)
      let kind = u8()
      require kind < schema.len, "Undefined SSPM marker type"
      for j, field in schema[kind].fields:
        if schema[kind].note and j == 0 and field == 7:
          require result.notes.len < MaxNotes, "Too many SSPM notes"
          var note = position()
          note.timeUs = time
          result.notes.add note
        else:
          skipValue(field)
    if pos != limit or result.notes.len != notes: inc warnings
    if definitions.start + definitions.size == events.start and events.size > 0:
      let hash = Sha1Digest(secureHash(data.toOpenArray(definitions.start, limit-1)))
      if not equalMem(unsafeAddr hash[0], unsafeAddr declaredHash[0], 20): inc warnings
    else: inc warnings
  else:
    raise newException(ValueError, "Unsupported SSPM version " & $version)

  result.song.warnings = warnings
  result.finalize()
  if cover.size in 1..MaxImageBytes:
    let last = cover.start + cover.size - 1
    if imageFormat(data.toOpenArrayByte(cover.start, last)) != "":
      result.song.coverOffset = cover.start
      result.song.coverSize = cover.size
      result.song.coverHash = sha256Hex(data.toOpenArray(cover.start, last))
  if audio.size > 0:
    result.audioExt = soundFormat(data, audio.start, audio.size)
    result.song.musicOffset = audio.start
    result.song.musicSize = audio.size
    if withAudio:
      result.audio = newSeq[byte](audio.size)
      copyMem(addr result.audio[0], unsafeAddr data[audio.start], audio.size)
