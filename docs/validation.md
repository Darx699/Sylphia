# Windows development build verification

The client targets Windows x64, Redot 26.2 stable, Nim 2.2.8 and x64 GCC. Diagnostics use temporary per-process profiles. Run the scripts in [README](../README.md) to reproduce them.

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

Screens were checked in a 1280 × 720 muted OpenGL window on an NVIDIA GeForce RTX 4060 Ti. The editor tests exercised the default mesh, true black, independent border control, a custom image, album transitions, a curved mouse gesture, pause and results. The three OBJ files matched the SHA-256 hashes of the originals. The file-drop import was exercised separately from the native Windows picker.

Duel checks run two clients on the same PC using loopback. Protocol tests include negotiation, mismatched charts, readiness changes, rematch and connection loss. See [peer limitations](peer.md).

Headless sessions reported a certificate-store warning in the isolated environment. The graphical driver reported accessibility initialization and NVAPI registration warnings. No live catalogue, screen reader or real network path has been certified. Hardware latency, frame-time percentiles, signing, production distribution and two-PC testing remain release work. Automated mouse input cannot establish human play feel. See [roadmap](../ROADMAP.md).
