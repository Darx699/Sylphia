# Bringing an existing library into Sylphia

## Songs

1. Open **Import songs** in the library. Sylphia looks for SS+, Rhythia Nightly, Rewrite and Phoenix in the Windows roaming application data folder and the Godot and Redot user data folders.
2. Check the path under each library name. Some versions share the same maps directory, so one row can cover several versions. For a portable installation or a different location, drop the map folder onto the page.
3. Choose **Link** to play from the original directory. **Unlink** removes that connection. Choose **Copy songs** to keep an independent copy in Sylphia. Both options leave originals untouched.
4. Let the scan finish before importing settings so favorites can be matched against the indexed charts.

The picker checks maps, vmaps, packs, songs, beatmaps and charts in the installation's user folder and its data subfolder. It also checks local folders listed in `map_folders.txt` and `vmap_folders.txt`. External folders appear separately and require their own Link or Copy choice. A relative path or `user://` refers to the folder containing the list. Counts estimate source files before validation and duplicate checks. A plus sign marks a partial count.

Supported sources include SSPM, Phoenix PHXM, SSPMR registries, Vulnus folders containing `meta.json` and text charts paired with same-name MP3, OGG or WAV audio.

## Settings

Open **Settings → Profiles**. Use the arrows under **Import settings** to select a source. You can also drop a user folder, its `data` folder or a `profiles` folder there to show just those choices. **Refresh** returns to automatic detection. Click **Import settings** to create and switch to a new profile. Dropping a supported JSON file directly on this tab imports it immediately. Sylphia keeps your existing profiles and supports up to 16 profiles.

| Edition | Recognized settings |
| --- | --- |
| SS+ and Rhythia Nightly | Flat `settings.json` and named `*.settings.json` snapshots. These editions share a format, so a moved SS+ folder may appear as Nightly. |
| Rhythia Rewrite | `data/settings.json` with schema 1 or 2 and nested `data/profiles/*.profile.json` snapshots. The active document imports the latest settings and resolves its selected profile's display name. |
| Rhythia Phoenix | PascalCase `profiles/*.json`. A matching `current_profile.txt` entry puts the active Phoenix profile first among its snapshots. |

Files can be renamed and dropped directly if their contents match a supported format. When a file is missing or malformed, the importer tries its corresponding `.json.bak`. Neither file is restored or modified. Keep the original folder layout to include palettes and favorites.

## What carries over

- Gameplay, input, camera, notes, cursor trail, HUD, audio, display, replay and modifier preferences carry over where equivalents exist. Values are clamped to Sylphia's supported ranges. Sudden death takes priority over no fail, which takes priority over extra energy and no regeneration.
- Rewrite and Nightly audio levels convert from decibels to percentages. Nightly and SS+ use the hit level for the shared effects channel, falling back to the miss level. Phoenix levels are percentages. Phoenix parallax, fade length and trail detail are approximations because the controls have different scales.
- Custom palettes resolve by filename, stem or the legacy filename digest inside `colorsets`. Recognized mesh, world and effect choices use Sylphia equivalents. Other world IDs need a matching local manifest.
- Rewrite favorites require a matching chart ID and SHA-256 revision. Vulnus charts also require the original metadata revision. Legacy `favorites.txt` entries use exact chart IDs. Missing or ambiguous matches are skipped.
- Scores, replay files, account data, custom meshes and binary settings streams are outside this import.

## For maintainers

`settingsSources(roaming, extra)` lists up to 128 choices, each with a label and path. `migrate(path, songs)` reads one file or resolves a folder and returns a profile. Omit songs to skip favorites. The adapter never writes to the source or the destination. Unsupported inputs raise `ValueError`.

Readers reject linked paths, excessive nesting and settings documents over 1 MiB. Rewrite favorites are capped at 24 MiB and 100,000 records. Text favorites and Vulnus metadata each have a 4 MiB budget. Use `tests/test_migration.nim`, `tests/test_sources.nim` and `tests/test_legacy_import.nim` for focused checks.
