# Moving songs from SS+ and Rhythia

Press **I** in the library or select **Songs → … → Import songs**. Sylphia looks for installed collections in the Windows roaming directory and the Godot and Redot app data folders. Other locations can be dropped onto the library or import page. Drop a folder containing charts, rather than a whole drive.

- **Link** adds read-only search roots to Sylphia's own `sources.txt`. The library refreshes immediately. Unlink removes the connection. It leaves files and independent copies alone.
- **Copy songs** runs in the background. Each independent package is staged and validated before publishing. Previously installed charts are skipped, conflicting revisions are left alone, and cancellation retains completed packages. Copied songs need no connection to the originals.
- The initial count includes source files before validation, including alternate formats of one chart. A registry can also contain multiple maps. The final library combines playable charts with the three built-in songs. Use **Refresh library** after adding content to a linked directory.
- For a settings snapshot and compatible favourites, finish the music scan first and then open **Settings → Profiles → Copy old Rhythia 2 settings**. Historical scores, executable mods and account data stay in their original installation.

## Supported content

SSPM v1 and v2, stored PHXM note maps, TXT charts with audio, SSPMR registries and Vulnus packages are supported. Standalone TXT audio should share the chart basename or be dropped with the TXT file. The loader reads music and artwork from supported containers or companion files. See [format notes](charts.md).

Rhythia's stored PHXM archives contain metadata.json, objects.phxmo and optional artwork and music. The loader reads bounded ZIP members directly, checks their CRCs and accepts the 12-group note-only object stream. It never extracts member paths. Compressed or encrypted members, unsupported object groups and maps without required audio are skipped. A chart is limited to 100,000 notes. The original SSPM takes priority over a mirrored PHXM with the same ID when reading one folder.

Rejected entries from the last library scan are recorded under `%APPDATA%\Sylphia\library-issues.txt`. A rejection may concern a second copy of a playable chart.
