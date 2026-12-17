# Sylphia ranked lobby on Bloom

Use the Generic Languages Python 3.12 template with the default `app.py` startup file. The launcher supervises the native Linux executable, handles Discord HTTPS exchanges over an authenticated loopback socket and creates empty access lists on first startup. Use Bloom's HTTPS website connection for the client. Never use cleartext HTTP for a player login.

The official service uses `https://sylphia.blockworlds.io/auth/discord/callback` for Discord application 1346947564112707614. It needs outbound HTTPS to discord.com and no client secret. Preserve `discord-links.json` across upgrades. Each entry maps a hashed Discord identity to an existing approved player ID. To unlink, stop the split, back up the file, remove the corresponding entry and restart. Remove the approved ID from players.txt as well to revoke access for both methods. No scores are moved.

## Updating

For an existing 0.7.2 split, use `deploy\bloom\package.ps1 -Upgrade` and extract `discord073.zip` at the server root. Set the startup file to `discord073.py` and restart the ranked split. To roll back, restore `app.py` as the startup file and restart. The upgrade archive contains only the new executable and launcher.

From the repository root on Windows with Nim 2.2.8 and Zig 0.14.1 on PATH, run `deploy\bloom\package.ps1`. On the ranked split, stop the service, back up the data, upload the generated archive, extract it at the root and start the service. The archive excludes all state. Preserve `maps/`, `scores/`, `players.txt`, `approved.txt` and `share.txt`. Do not upload client key files.

## Access and maps

Use **Copy player ID** with the exact HTTPS origin to get a player's public ID. Put approved IDs in `players.txt`, one per line. This launcher creates an empty file if absent, so a new deployment denies access until configured. Each approval grants access to the whole private preview, including maps in the sharing list.

Use the matching Windows server with `--list` on a separate local folder of reviewed maps to identify each SHA-256 hash. Put the matching files under `maps/` on the server and add only approved revisions to `approved.txt`. Only add an approved hash to `share.txt` when both chart and audio may be redistributed. Restart just the ranked split to apply changes.

## Verification

`GET /healthz` reports protocol, map count and whether access is restricted. Expect `sylphia-16-v2` and `restricted=true`. No keys are required for this check. With zero maps the Bloom launcher opts into standby via `SYLPHIA_ALLOW_EMPTY=1`. In standby the ranked client receives a message about pending map approval after successful authentication. Other players receive an access denial. Ordinary standalone launches still require approved maps.

DuckPanel may show **Starting** while the HTTP endpoint works. Verify both the health response and a client connection after any restart. The underlying allocation is also reachable directly. Keep the allowlist active and add network filtering and traffic limits before expanding access.
