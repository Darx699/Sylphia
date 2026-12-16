# Discord Rich Presence

Search Settings for **Discord presence** to turn activity sharing on or off. With sharing enabled, the game can send the current activity and a short status to the local Discord desktop client. These can include the song being played. The status can be visible to others according to your Discord privacy settings. Disable the option to stop updates and clear the session.

The game uses [Discord's desktop RPC protocol](https://docs.discord.com/developers/topics/rpc) over a local Windows named pipe. It sends a versioned handshake and waits for READY before sending SET_ACTIVITY. Updates are coalesced and sent at most once every four seconds. If the client is unavailable or stops replying, Sylphia closes the connection and retries after a delay. A disabled session never opens a pipe.

## Application identity

Sylphia connects to application **1346947564112707614**. It sets the details line to **Sylphia** and asks Discord to display that line in the member list. The state shows the page or play mode and current song, with an elapsed timer for each activity. Older clients that reject the display option receive a simpler activity. The client uses no token or application secret.

Discord controls the registered title and icon on the activity card. This build uses the artwork associated with the application in Discord. The Windows icon and splash screen are packaged separately and are never uploaded.

## Verification

Run the following command at the project root.

```powershell
nim c -r -d:release --nimcache:.cache/test_presence -o:.cache/test_presence.exe tests/test_presence.nim
```

The tests use a private, per-process simulated Discord server. They cover fragmented frames, the handshake, keepalives, duplicate suppression, activity changes, session clearing, timeouts, excess input size and Unicode boundaries. The test process never contacts a live Discord client. The displayed app name and visibility in a real Discord account remain release checks.
