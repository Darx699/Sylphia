# Charts, local copies and validation

Sylphia reads ordinary files from disk. Keep the `songs` folder next to the executable in a packaged build. The built-in registry controls order, display names, mappers and difficulty. It points to three TXT charts with separate audio files.

| Chart | Mapper | Notes | Last note |
|---|---|---:|---:|
| Toby Fox - Big Shot | 4354rty | 760 | 140.357 s |
| Meganeko - Feral | ob1cb | 1,862 | 180.453 s |
| Kyutatsuki - Meteoric Impact | ob1cb | 1,471 | 117.690 s |

## Adding songs

- A TXT file starts with a chart ID followed by comma-separated `x|y|milliseconds` records. Supply audio explicitly or give an Ogg, MP3 or WAV the same stem as the TXT. A TXT import uses the filename for the display title.
- SSPM v1 and v2 support embedded music. A companion may be supplied separately. Sylphia reads integer and floating-point positions and extracts `ssp_note` events. Custom fields are checked and skipped. Mod scripts and non-note event effects do not run.
- SSPMR registries support eight fields separated by `:~:` and types 0 through 4. Use a self-contained package. Even absolute paths must resolve inside its directory. A successful import converts the references to relative files and extracts inline TXT records.
- A Vulnus folder contains `meta.json`, the file named by `_music` and each JSON file listed in `_difficulties`. Keep them side by side for import. The official numeric audio ID table supplies difficulty for `official.json`.
- Archives, scripts, executable worlds and unrelated siblings are excluded. The library checks Ogg, MP3 and WAV signatures. Redot handles decoding at playback and can reject a malformed stream even if its signature is valid.

## Local album artwork

`albumCover(song)` looks for the first supported image in this order.

1. The cover stored directly in an SSPM file.
2. A companion named after the audio file, then the chart file. For example, `Song.mp3` can use `Song.jpg`, `Song.jpeg`, `Song.png` or `Song.webp`.
3. A local Vulnus image named by `_cover`, `_coverImage`, `_coverArt` or `cover` in the package manifest.
4. A sibling named `cover`, `folder`, `front`, `album`, `artwork` or `albumart` with a supported extension.
5. A picture embedded in the soundtrack, including music inside an SSPM. The reader prefers front covers in ID3v2.2 PIC, ID3v2.3/2.4 APIC and Vorbis `METADATA_BLOCK_PICTURE` entries. It also recognizes the older Vorbis `COVERART` field.

`mayHaveAlbum(song)` is a cheap hint for the UI. It performs no file access and makes no guarantee that a usable image exists. Discovery reads at most 32 MiB of companion files and 24 MiB of music metadata per request. It ignores remote image references, linked files, encrypted or compressed ID3 frames and unsupported artwork. When local art is missing, [cover lookup](cover-lookup.md) can fetch a matching release image if online access is enabled. A missing or malformed cover leaves the song playable.

The scanner recognizes PNG, JPEG and static WebP artwork inside SSPM v1 and v2. It retains an offset, length and SHA-256 digest. `song.hasCover` checks this descriptor. `readCover(song)` seeks directly to the image and rechecks its range, digest and dimensions. It returns an empty byte sequence if the image is unavailable, has changed or falls outside the limits. The metadata cache is rebuilt once for the new descriptor schema.

Preflight allows up to 16 MiB encoded, 8,192 pixels per axis and 16,777,216 pixels total. Raw v1 texture dumps and animated WebP files are skipped. The separate `validBmp` helper supports uncompressed Windows 24- and 32-bit BMP files for legacy worlds. Redot performs the actual image decoding. The original Shinsekai map yielded a 500 × 500 PNG of 326,062 bytes.

## Import behavior

`importContent(path, dataDir, audioPath)` stages content inside a private directory below `dataDir/maps`. It reopens every staged chart, hashes the chart and audio, verifies the expected identity and metadata, then publishes one directory. The Windows build uses a rename that refuses to overwrite an existing destination. No original files are moved or edited. Reimporting matching IDs and fingerprints returns the existing entries. If any ID conflicts with a different revision in the managed maps, packs or vmaps directories, or only part of a package is installed, the whole import stops. External read-only folders and the built-ins are outside that conflict check. An interrupted process can leave a hidden staging directory which discovery ignores.

Imports retain recognized companion art alongside the copied files, with a 64 MiB image-read budget per package. A Vulnus package uses the first difficulty's cover for the whole folder. Separate artwork does not affect a song's multiplayer or replay fingerprint.

## Runtime contract

`src/charts.nim` exports `Song`, `Chart`, `Note`, `Library` and the parsing and discovery API. The SSPM reader and directory scanner are included from `chart_sspm.nim` and `chart_library.nim`. All game timestamps use integer microseconds. TXT maps use (2 − x, 2 − y), Vulnus uses (1 − x, 1 − y), and SSPM coordinates are already in game space. Notes sort by time, then y, then x. Duration includes the last note, declared duration and last marker.

`scanLibrary(roots, cachePath, cancelled)` accepts directories and individual files. It prefers packages within each root and checks duplicate chart IDs. A bad item is isolated from other valid entries. The result carries counts of warnings and rejections plus up to 50 diagnostic messages. Cancellation is cooperative between files and package entries. A file already being read or hashed can finish before cancellation takes effect. `discover` returns the songs alone. `loadSong` accepts a single path and optional audio override. `loadChart` validates the chart again and `readAudio` verifies any separate soundtrack.

- Fingerprints use lowercase SHA-256 over the concatenated hexadecimal chart digest and separate audio digest. Embedded audio is already part of the chart digest. Peers need byte-compatible files. Renaming a file does not change the fingerprint. Editing an ID3 tag or a line ending does.
- The optional cache uses path, size, modification time and source metadata as hints. Paths always come from the current scan. A file changed while keeping its size and timestamp can show stale menu metadata. Playback checks the exact bytes. Delete the generated library cache and rescan if this happens.
- Legacy SSPM v2 marker SHA-1 mismatches count as warnings. Full-file SHA-256 still determines the installed revision. The original Shinsekai fixture exhibits this legacy warning.
- Bounds include 100,000 playable notes, 200,000 SSPM markers, 512 MiB per media or SSPM file, 64 MiB per text or registry file, 16 MiB per JSON file, 32 directory levels and 250,000 scanned paths. Imports allow up to 1,024 charts and 1 GiB of referenced data, counting repeated companion references. Names and chart coordinates have separate checks. Text parsers ignore malformed individual notes and reject a chart with no valid notes.

## Reproducing the checks

Run from the Sylphia project root with Nim 2.2.8 and a configured C compiler. To enable the optional real-map test, set `SYLPHIA_SSPM_FIXTURE` to the full path of the original `testmaps/dyamodash_shiraishi_-_shinsekai (1).sspm`.

```powershell
New-Item -ItemType Directory -Force .cache | Out-Null
nim c -d:release -r --nimcache:.cache/chart-build -o:.cache/test_charts.exe tests/test_charts.nim
nim c -d:release -r --nimcache:.cache/album-build -o:.cache/test_album.exe tests/test_album.nim
nim c -d:release -r --nimcache:.cache/chart-bench -o:.cache/bench_charts.exe tests/bench_charts.nim
```

The test run loaded all three original songs plus Shinsekai with 1,067 notes and 1,526,941 bytes of MP3 audio. Tests cover short reads at every byte boundary of sample SSPM v1 and v2 files, invalid ranges, cache invalidation, package paths, repeated imports, conflict handling and rollback.

The opt-in benchmark creates 10,000 temporary SSPM v1 files in 100 folders and removes the generated tree afterward. Each file has 100 notes and 100 ms of PCM audio. A local Windows x64 release run took 1,759 ms with an empty metadata cache and 881 ms with all 10,000 entries cached. Both scans had zero rejections. The metadata file was 2,637,781 bytes. The OS file cache was warm from fixture generation. Full-length audio libraries require additional testing because first scans hash every byte.
