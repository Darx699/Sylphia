# Sylphia 0.6.4 · Windows public preview

## Upload

Use the Windows x64 ZIP from `package-itch.ps1`. Its top level contains `Sylphia.exe`, `sylphia.dll`, `Sylphia.pck`, the itch launch manifest, instructions and notices. No songs, development cover art, profiles, server files, credentials or replays belong in this archive.

Use the [store page draft](itch-page.md) for [darx699.itch.io/sylphia](https://darx699.itch.io/sylphia). Set the platform to Windows and use the game download type. The ZIP is ready for manual upload. For an authorized Butler upload, use the extracted release folder on the Windows channel.

```powershell
butler push .\Sylphia-Windows-v0.6.4 darx699/sylphia:windows --userversion 0.6.4
```

[itch.io's upload guide](https://itch.io/docs/butler/pushing.html) describes channel updates. The [.itch.toml manifest](https://itch.io/docs/itch/integrating/manifest.html) selects the game executable.

Keep the channel name `windows` and set `--userversion` to the three-part release version. Direct ZIP installations query this channel for the optional update notice. A manual upload alone does not populate that version field. After publishing, check the [latest version response](https://api.itch.io/wharf/latest?target=darx699/sylphia&channel_name=windows). The [0.6.4 release notes](0.6.4.md) are ready for the devlog.

## Before publishing

- Confirm public distribution rights for the supplied branding, meshes, visual assets and Rhythia MapDB metadata. Keep all notices with the build. The noncommercial license applies to original Sylphia work.
- Check that the download link and Discord invite are active. Look at presence from another Discord account to inspect the two buttons and the logo asset.
- Test on a clean Windows PC. Start with an empty library, open Discover offline, then download an available map online. Check speakers, timing, radio and tablet movement.
- Try two PCs on a trusted network. Have the guest request a map, accept on the host, match the rules and finish a round.
- The executable is unsigned. Decide on code signing before distribution. Repackage and regenerate the checksum if any signed file changes.
- Keep the page in draft until these checks are complete. No hosted account, public matchmaking or ranked service is required for this build.
