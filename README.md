# Sylphia

A desktop rhythm game for Redot 26.2 on Windows x64. The game runs in a native Nim 2.2.8 GDExtension. The project includes one Redot scene, shaders for album art and 3D notes and no gameplay scripts in GDScript.

## Play

Extract the entire Windows ZIP and run **Sylphia.exe**. The first public build ships without songs. Open Discover to browse the offline legacy catalogue and download available maps, or press I to import your library. Keep the DLL and PCK beside the executable.

Move the cursor onto each approaching note as it reaches you. You don't need to click. The default uses relative mouse movement. Settings also supports absolute input, sensitivity, timing offset, note size, speed, hitbox, health modifiers, a reduced-motion mode and visual guides. To practise, open **Mods → Practice start**.

| Control | Action |
|---|---|
| Mouse wheel or arrows | Select a track |
| Enter or Space | Play the selected song |
| /, P, F, Q, R | Search, preview, like, queue, random track |
| B | Start radio or reopen its controls |
| Tab, Shift+Tab, Enter | Move focus and activate controls |
| Ctrl+O | Toggle settings from the library and other menus |
| Alt + wheel | Master volume, or the mixer row under the pointer |
| Alt + Shift / Ctrl / Ctrl + Shift with wheel | Music / effects / previews and radio |
| I, M, H | Import songs, open Mods, open help |
| Esc | Pause solo play. Press again to leave, or press Enter to resume |
| R during play | Give up and return to the library |
| Backtick (&#96;) | Retry immediately in solo play |
| Space during a long gap | Skip the break |
| F11 | Toggle fullscreen |

**Songs → … → Import songs** detects SS+ and Rhythia installations. Select **Link** to play charts in place, or **Copy songs** to install an independent local copy. You can also drop a map folder on the library. See [collection imports](docs/imports.md).

The filter beside search has separate **Favourites first** and **Liked only** choices. The **Discover** tab includes the legacy offline catalogue. Open **Mods** beside Play to see the icon palette. Hover or tab to a symbol to see its effect and current state. Pick a classic speed or fine-tune the rate with − and +. In **Settings → Notes**, click the palette name to edit and preview a colour sequence, or drop a Rhythia or SS+ colour file into the picker. The profile button opens the profile manager. Library art fades between albums. Play starts in **Void**, on true black with a thin squircle mesh, a subtle border, a solid white cursor and a short tapered trail. The upper corners show track progress, score and stars. Combo is centered above the playfield. A single energy bar sits below it.

- Search across six categories in **Settings**. **Notes** contains approach rate and note meshes. **Cursor** contains cursor size, tablet mode, colour and trail controls. **Visuals** controls the border, grid, custom image, HUD and world.
- **General** includes UI scale, FPS, VSync, render scale, language, replay settings and [Discord presence](docs/discord.md). **Mods** includes the practice start time. Practice runs skip best scores and replay saves.
- **Audio** lets you select an output and hear a test. Automatic previews play from the beginning through the full track. New profiles enable them by default.
- **Radio** plays your filtered library continuously, starting with the selected song. Click the progress bar to seek, or use shuffle, previous, pause, next and stop. Browse other songs without interrupting playback. Press P on another song to switch to it. Starting a map stops radio.
- **Solo play** gives you two seconds to get ready unless Skip intro is on. After the last note you can listen to the ending or press Space to see results immediately.

The native Redot camera and MultiMesh render the 3D notes. See [settings](docs/settings.md) for all control groups.

Each hit starts at 50 points. Every ten consecutive hits adds a multiplier level, up to 16× at hit 150. A miss resets the multiplier. The first six stars arrive at 15%, 30%, 45%, 60%, 75% and 90% of the chart. The seventh requires a perfect finish. [Scoring details](docs/rhythm.md)

In **Online preview 0.7.4**, open your profile at the top right and sign in with Discord to play ranked. Choose **Play ranked** on a badged Library song for a solo run. Open **Online** to join a room by code, take over an empty room or create a room from the searchable ranked map list. [Player guide](launch/RANKED.txt) · [Verification and PP](docs/ranked.md)

**Direct duel** connects two players directly. One hosts and one enters the host's IPv4 address. Use a trusted LAN or private VPN. Both players need matching chart files, music and rules. Select Ready on both computers. The default TCP port is 38471. [Connection details and limitations](docs/peer.md)

## Library and saves

Sylphia keeps its own data in `%APPDATA%\Sylphia`. The client does not write into the original Rhythia directories. To copy compatible settings and favourites, open **Settings → Profiles**. Old scores and replays are not automatically migrated.

Drop one PHXM, SSPM, TXT plus audio, SSPMR package, or Vulnus folder on the library. Drop an SSPRE recording to play it against a matching installed chart. Additional absolute paths go in `map_folders.txt` or `vmap_folders.txt`, one folder per line in the user directory. Refresh after changing the files. The library indexes local content on a worker. Artwork can come from the chart, a companion file, or supported audio tags.

- [Charts, covers and imports](docs/charts.md)
- [Rules, timing and replays](docs/rhythm.md)
- [Profiles and migration](docs/migration.md)
- [Custom backdrops](docs/worlds.md)
- [Offline catalogue and song downloads](docs/catalog.md)

**Songs → … → Discover songs** loads installed Rhythia and SS+ catalogues or the bundled offline index. Online access permits downloads and [automatic cover lookup](docs/cover-lookup.md). The game caches successful artwork downloads on disk.

## Build from the fork

Use PowerShell 7, Nim 2.2.8 with x64 GCC on PATH, Redot 26.2 stable and matching Windows export templates. Close any running editor using the DLL before rebuilding. No Nimble packages are required.

```powershell
$redot = 'C:\Users\virtualangel\Documents\Rhythia 2 Dev Folder\redot-engine\redot.windows.editor.x86_64.console.exe'
.\build.ps1 -Redot $redot -Tests -Smoke -Export
```

The Windows distribution lands under `build/windows` unless `-Destination` is set. Use `.\build.ps1` for the library alone. Open the root `project.godot` after compiling. The game UI is constructed at runtime. The class uses the single-precision Windows x64 GDExtension ABI.

```powershell
# Standalone diagnostics in separate per-process QA profiles
.\Sylphia.console.exe --headless -- --verify
.\Sylphia.console.exe --headless -- --verify --full
# Run these in two terminals, host first
.\Sylphia.console.exe --headless -- --verify --host-test
.\Sylphia.console.exe --headless -- --verify --guest-test
# Load an external chart directly without importing it
.\Sylphia.exe -- --map "D:\Music\example.sspm"
.\Sylphia.exe -- --txt "D:\Music\chart.txt" --audio "D:\Music\track.ogg"
```

## Scope

This is a playable development build. The local fork preserves upstream history at c087830, plus a separate `reference/redot-26.2` branch containing the previously uncommitted Redot source and selected legacy edits. The working branch is `sylphia`. It targets the newer single-player project and adds private duels. No upstream or public repository was modified.

Current differences include English, French and Spanish interface coverage, a smaller selection of bundled worlds and presentation options, and no VR, executable mod worlds, Steam matchmaking, relay, or ranked service. Some lower-level errors remain in English. Menus remain centered on ultrawide displays. The playfield keeps square proportions while the HUD moves to the edges. Cover decoding, imports and replay file validation can still block briefly on large files. The game has not passed broad hardware, input-latency, accessibility or internet playtesting. See [roadmap](ROADMAP.md) and [validation](docs/validation.md).

## Credits and distribution

The [Sylphia Noncommercial License](LICENSE.txt) permits noncommercial mods and redistribution of original Sylphia work. The original project portions by Basil remain under [MIT](docs/Basil-MIT.txt). Lato, Redot, Nim and Phosphor have separate notices.

Run `./package-itch.ps1 -Redot <editor path>` for the public Windows archive. It builds from a clean resource list, includes feedback sounds and the offline MapDB index, and excludes development songs, album covers, servers and diagnostic tools. The regular developer export still includes the local fixtures described in [credits](docs/artwork.md). Keep those builds private.
