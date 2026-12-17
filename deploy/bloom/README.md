# Sylphia ranked lobby on Bloom

Use the Generic Languages Python 3.12 template with the default `app.py` startup file. The launcher replaces itself with the native Linux executable. It uses the panel's primary port and creates missing data folders and empty access lists on first startup. Keep the port dedicated to this service. Use Bloom's HTTPS website connection for the client. Never use cleartext HTTP for a player login.

## Updating

From the repository root on Windows with Nim 2.2.8 and Zig 0.14.1 on PATH, run `deploy\bloom\package.ps1`. On the ranked split, stop the service, back up the data, upload the generated archive, extract it at the root and start the service. The archive excludes all state. Preserve `maps/`, `scores/`, `players.txt`, `approved.txt` and `share.txt`. Do not upload client key files.

## Access and maps

Use **Copy player ID** with the exact HTTPS origin to get a player's public ID. Put approved IDs in `players.txt`, one per line. This launcher creates an empty file if absent, so a new deployment denies access until configured. Each approval grants access to the whole private preview, including maps in the sharing list.

Use the matching Windows server with `--list` on a separate local folder of reviewed maps to identify each SHA-256 hash. Put the matching files under `maps/` on the server and add only approved revisions to `approved.txt`. Only add an approved hash to `share.txt` when both chart and audio may be redistributed. Restart just the ranked split to apply changes.

## Verification

`GET /healthz` reports protocol, map count and whether access is restricted. Expect `sylphia-16-v2` and `restricted=true`. No keys are required for this check. With zero maps the Bloom launcher opts into standby via `SYLPHIA_ALLOW_EMPTY=1`. In standby the ranked client receives a message about pending map approval after successful authentication. Other players receive an access denial. Ordinary standalone launches still require approved maps.

DuckPanel may show **Starting** while the HTTP endpoint works. Verify both the health response and a client connection after any restart. The underlying allocation is also reachable directly. Keep the allowlist active, and add network filtering, traffic limits and account authentication before expanding access.
