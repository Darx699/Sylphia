# Discord Rich Presence

Search Settings for **Discord presence** to turn activity sharing on or off. With sharing enabled, the game can send the current activity and a short status to the local Discord desktop client. These can include the song being played. The status can be visible to others according to your Discord privacy settings. Disable the option to stop updates and clear the session.

The game uses [Discord's desktop RPC protocol](https://docs.discord.com/developers/topics/rpc) over a local Windows named pipe. It sends a versioned handshake and waits for READY before sending SET_ACTIVITY. Updates are coalesced and sent at most once every four seconds. If the client is unavailable or stops replying, Sylphia closes the connection and retries after a delay. A disabled session never opens a pipe.

## Application identity

The default public Discord application ID is 1346947564112707614, inherited from the local project's discord.gd. Discord may display the original registered name. For a separate Sylphia identity, register a Discord application and set the environment variable SYLPHIA_DISCORD_APP_ID to its public application ID before launch. The client uses no token or application secret.

## Verification

Run the following command at the project root.

```powershell
nim c -r -d:release --nimcache:.cache/test_presence -o:.cache/test_presence.exe tests/test_presence.nim
```

The tests use a private, per-process simulated Discord server. They cover fragmented frames, the handshake, keepalives, duplicate suppression, activity changes, session clearing, timeouts, excess input size and Unicode boundaries. The test process never contacts a live Discord client. The displayed app name and visibility in a real Discord account remain release checks.
