# Importing a Rhythia 2 profile

The opt-in importer reads the Redot edition's active settings from `%APPDATA%\Rhythia2\data\settings.json`. Finish indexing the songs you want before importing. Favorites are translated against the current library. Original Rhythia 2 files, including recovery backups, remain unchanged.

## What carries over

| Source | Sylphia behavior |
| --- | --- |
| Active settings schema 1 or 2 | Import speed, hitbox, hit window and scaling, Hard Rock, and health modifiers. Conflicting health options resolve in order of sudden death, no fail, then extra energy and no regeneration. |
| Selected profile | Retrieve the display name from the selected profile's hashed filename. Use the live settings document so later changes take precedence over a saved snapshot. The fallback name is Rhythia 2. |
| Input and visuals | Import sensitivity, absolute mouse mode, approach rate, parallax, cursor and note scales, trail, approach guides, grid, reduced background effects, restart on death, and pause restrictions. Windowed, borderless and exclusive fullscreen choices are preserved. Gameplay camera, trajectory, HUD, cursor, effect and replay controls migrate when compatible. Values are clamped to Sylphia's supported ranges. |
| Audio | Convert microseconds to the nearest millisecond within ±2,000 ms. Master, music, preview and effects convert separately to linear percentages capped at 100%. Hit and miss toggles remain independent. |
| Favorites schema 1 | Require a matching chart ID and Redot SHA-256 revision. Store the new combined chart and audio fingerprint. Skip absent, changed, ambiguous or malformed entries. For Vulnus maps, verify the sibling `meta.json` and the difficulty chart together. |

This imports one active settings snapshot. The other profile snapshots, scores, replay files, levels, custom meshes and worlds remain in the old installation. Recognized meshes, effects, worlds and palettes map to bundled choices. Other world IDs require a matching local manifest. Legacy Godot 3 settings and binary streams are unsupported.

## For maintainers

Call `migrate(sourceDir, songs)` with the Rhythia2 root or its `data` subdirectory and all currently indexed songs. Calling it without songs imports settings alone. The returned `Profile` can be appended to the caller's own save data. No destination is written by the adapter. Missing or unsupported settings raise `ValueError`. Optional profile-name and favorite documents can fail independently. Each reader tries the corresponding `.bak` after a missing or invalid primary without restoring either file.

Settings and profile documents are limited to 1 MiB each. Favorites are limited to 24 MiB and 100,000 records. Parsing rejects excessive nesting. For Vulnus favorites, reading sibling metadata is capped at 4 MiB in total. Tests use synthetic settings under temporary directories and a bundled chart via `nim c -r tests/test_migration.nim`.

The separate library worker indexes `maps`, `vmaps` and `packs` beneath Sylphia's user directory. To keep content in place, add an absolute folder path per line to `map_folders.txt` or `vmap_folders.txt` there. Relative paths and `user://` refer to Sylphia's user directory. Blank lines and lines beginning with `#` are ignored. Each list accepts up to 4,096 entries of at most 4,096 bytes and a total of 4 MiB. A new scan supersedes old requests. Cancellation is checked between files, so an in-progress file read or hash can finish before shutdown.
