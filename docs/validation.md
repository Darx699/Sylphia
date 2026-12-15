# Windows development build verification

The client targets Windows x64, Redot 26.2 stable, Nim 2.2.8 and x64 GCC. Diagnostics use temporary per-process profiles. Run the scripts in [README](../README.md) to reproduce them.

## Version 0.2.0

- All 93 release tests passed with the optional real SSPM fixture. Both the project and exported executable passed the input, pause, failure, save and replay smoke path. The Windows build also completed a direct two-client loopback duel.
- The ultrawide test rendered at 1680 × 720, with a second 1280 × 720 check. The test exercised Ctrl+O, setting search, UI scale, profile cloning, favourite-first sorting, the Mods palette, rainbow stars, the FPS counter and both hold actions.
- The tablet check simulated absolute pen coordinates at 75% horizontal and 25% vertical, yielding chart position (1.75, 0.25). No physical pen was tested. Discord tests used an isolated simulated IPC endpoint. [Discord setup](discord.md) explains the application name.
- The exported game opened WASAPI at 48 kHz. A music preview produced approximately −11.5 dB at the master bus during sampling. The audio test cannot establish which physical speakers the user can hear.
- The import test enumerated 411 Rhythia 2 files and three SS+ files. Linking them produced 207 additional library entries, with seven rejected files across duplicates, missing audio and size or object limits. These counts describe the local test library only. A separate copy test installed an SSPM and a PHXM with no errors and loaded a copied song. The test profiles and their copies remain isolated from live user data.
- The packaged 0.1.0 checkpoint completed the full automated queue shown below. The newer release ran scoring regression tests and shortened playback scenarios.

## Automated coverage

- Test suites cover the song simulation, seven-star thresholds and miss resets, replays, settings, migration, import formats, cover decoding, library indexing, catalogue validation, image worlds, peer protocol, mouse ribbon and worker shutdown. The local Shinsekai SSPM fixture adds one conditional case.
- A 10,000-entry synthetic library scan took 1,759 ms cold and 881 ms warm on this machine. Disk and metadata changes can affect this result.
- The smoke scenario sends Redot keyboard and mouse events, launches Big Shot, pauses, resumes, deliberately misses, saves and replays the result. It checks matching score totals. The separate full queue uses generated input with No Fail at 4× speed.

| Full queue | Hits | Misses | Score | Stars |
|---|---:|---:|---:|---:|
| Big Shot | 760 | 0 | 149,150 | 7 |
| Feral | 1,862 | 0 | 369,550 | 7 |
| Meteoric Impact | 1,471 | 0 | 291,350 | 7 |
| Total | 4,093 | 0 | 810,050 | |

## Scope of verification

Screens were checked in OpenGL windows using both muted and normal Windows audio on an NVIDIA GeForce RTX 4060 Ti. The editor tests exercised the default mesh, true black, independent border control, a custom image, album transitions, a curved mouse gesture, pause and results. The three OBJ files matched the SHA-256 hashes of the originals. The file-drop import was exercised. The native Windows image picker was not opened.

Duel checks run two clients on the same PC using loopback. Protocol tests include negotiation, mismatched charts, readiness changes, rematch and connection loss. See [peer limitations](peer.md).

Headless sessions reported a certificate-store warning in the isolated environment. The graphical driver reported accessibility initialization and NVAPI registration warnings. No live catalogue, screen reader or real network path has been certified. Hardware latency, frame-time percentiles, signing, production distribution and two-PC testing remain release work. Automated mouse input cannot establish human play feel. See [roadmap](../ROADMAP.md).
