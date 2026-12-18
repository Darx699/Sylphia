# Sylphia Online on Bloom

Use the Generic Languages Python 3.12 template on the dedicated ranked split with a Bloom HTTPS website connection. The launcher supervises the native Linux executable and handles Discord HTTPS exchanges over an authenticated loopback socket. It uses `https://sylphia.blockworlds.io/auth/discord/callback` for Discord application 1346947564112707614. It needs outbound HTTPS to discord.com and uses S256 PKCE without a client secret.

## Sign-in and player data

Bloom sets `SYLPHIA_SIGNIN_ONLY=1`. Every verified Discord account can play. An installation key on its own cannot join, download, edit profiles or submit scores. The previous players.txt list is ignored in this mode. Preserve discord-links.json for identities linked on 0.7.3. The server keeps player names and thumbnails in profiles/ and bests in scores/. Remembered sessions use device-bound verifiers in discord-sessions/ for 30 days. Keep this folder private. Older clients sign in again on restart.

## Verify the legacy catalogue

From the repository root with Nim and Python installed, run the commands below. The download reads several gigabytes from the official Rhythia CDN. Start the downloader first and the processor in another terminal so it can release temporary music files as they arrive. Use a fresh .cache/legacy directory when the bundled catalogue changes.

```powershell
nim c -d:release --nimcache:.cache/indexnim --out:.cache/index_legacy.exe tools/index_legacy.nim
python -B tools/fetch_legacy.py
```

```powershell
python -B tools/build_legacy.py --follow
nim c -d:release --nimcache:.cache/archiveQA --out:.cache/archivecheck.exe tests/check_legacy_archive.nim
.\.cache\archivecheck.exe .cache\legacy
```

Review .cache/legacy/exceptions.json and fetch.log. Only parsed SSPMs with embedded audio, notes and supported lengths produce server entries. The client includes src/legacy_hashes.txt for offline badges. Online play uses the live catalogue. The server archive contains fingerprints, titles, note coordinates and timing, without audio or artwork. The client checks the exact file fingerprint before installing an eligible chart from Discover. Items flagged broken are excluded from direct downloads.

## Upgrade

With Nim 2.2.8 and Zig 0.14.1 on PATH, run `deploy\bloom\package.ps1 -Upgrade` with a fresh destination. Keep legacy074.dat on the server. Add -IncludeLegacy only on a fresh install. Extract discord076.zip at the server root. Set the startup file to discord076.py and restart only the ranked split. Verify /healthz reports ppVersion 2 and rankedMods true. The migration preserves each changed file in scores-before-pp2/. To roll back, preserve the current scores separately, restore the pre-upgrade score files as needed, then restore discord074.py as the startup file and restart. For a fresh install omit -Upgrade and start app.py. Preserve maps/, scores/, profiles/, discord-links.json, players.txt, approved.txt and share.txt. Never upload player keys.

Use the Windows server with --list in a separate folder of reviewed maps to identify additional revisions. Put matching files under maps/ and add approved hashes to approved.txt. Only list an approved hash in share.txt when both chart and audio may be redistributed. Restart to apply changes.

## Check the live server

GET /healthz should report sylphia-16-v2, the expected map count, restricted=false and discordRequired=true. An unsigned browse must return a Discord sign-in prompt. DuckPanel sometimes shows Starting while HTTP is already available. Verify the HTTPS endpoint before announcing a build.
