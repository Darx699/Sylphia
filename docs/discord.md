# Discord Rich Presence

Search Settings for **Discord presence** to turn activity sharing on or off. With sharing enabled, the game can send the current activity and a short status to the local Discord desktop client. These can include the song being played. The status can be visible to others according to your Discord privacy settings. Disable the option to stop updates and clear the session.

The game uses [Discord's desktop RPC protocol](https://docs.discord.com/developers/topics/rpc) over a local Windows named pipe. It sends a versioned handshake and waits for READY before sending SET_ACTIVITY. Updates are coalesced and sent at most once every four seconds. If the client is unavailable or stops replying, Sylphia closes the connection and retries after a delay. A disabled session never opens a pipe.

## Application identity

The two activity buttons link to [Download Sylphia](https://darx699.itch.io/sylphia) and [Join Discord](https://discord.gg/JWrMKjJszS). The compatibility fallback omits buttons if Discord rejects optional fields.

Sylphia connects to application **1346947564112707614**. Discord supplies the application title. The game sends the next two lines and starts a fresh elapsed timer when the activity changes.

| Activity | Details | State |
|---|---|---|
| Song list | In Main Menu | Selecting a song |
| Radio playing | Song title | Recording artist |
| Idle song list | In Main Menu | AFK |
| Solo map | Playing | Song title |
| Duel | Playing a duel | Song title |
| Replay | Watching a replay | Song title |
| Paused map | Paused | Song title |
| Results | Viewing results | Song title |

Radio uses Discord's [Listening activity](https://docs.discord.com/developers/events/gateway-events#activity-object-activity-types). Its progress bar follows the audio, including seeks and track changes. The member list uses the song title. Browsing or opening Settings keeps the playing track visible. Pause or stop to return to the current page's activity. Automatic previews keep the menu status.

The player reads the artist from the recording or map title when it contains an artist and title separated by a dash. Missing credits appear as **Unknown artist**. The map author can be a different person.

After five minutes without input the state changes to **AFK**. Active gameplay, replay playback and radio listening keep the activity live. Preferences, imports, replay selection and Discover each display their own page and action. The client uses no token or application secret.

## Discord artwork

The client requests the large image asset **logo**. The transparent 1024 × 1024 [logo.png](logo.png) comes from the same white SVG mark used in the song browser. To publish this asset, the application owner can add that PNG to [Discord's application assets](https://discord.com/developers/applications/1346947564112707614/rich-presence/assets) under the key **logo**. The game does not upload files or modify the Discord application. Older clients that reject optional activity fields receive a simpler update.

## Verification

Run the following command at the project root.

```powershell
nim c -r -d:release --nimcache:.cache/test_presence -o:.cache/test_presence.exe tests/test_presence.nim
```

The tests use a private, per-process simulated Discord server. They cover fragmented frames, the handshake, keepalives, duplicate suppression, activity changes, session clearing, timeouts, excess input size and Unicode boundaries. The test process never contacts a live Discord client. The displayed app name and visibility in a real Discord account remain release checks.
