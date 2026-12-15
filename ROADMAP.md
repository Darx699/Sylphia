# Sylphia • Roadmap

The Windows x64 desktop game is the first target. The baseline is the local Redot 26.2 project and its corrected gameplay rules. The original Godot 3 history remains in Git. Sylphia owns a new save directory.

| Milestone | Owner | Exit test |
|---|---|---|
| 1 · Fork and engine | Integration | Independent history, native Nim extension, Redot editor import and runtime callbacks |
| 2 · Playable core | Rhythm agent | Deterministic judgment boundaries, transformed charts, pause, grades, health, rules, replay round trip |
| 3 · Library | Charts agent | Compare all three bundled maps and a real SSPM, reject malformed files, test external library formats and hashes |
| 4 · Duels | Peer agent | Two peers match by chart and rules, measure round trip time, start together, stream scores, finish, rematch and handle disconnect |
| 5 · Client | Integration | Keyboard and pointer navigation, song selection, game, pause, results, replay, profiles, modifiers, queue, saves, faded album art, true black or custom images, toggleable frame, native OBJ notes, cursor trail and configurable HUD |
| 6 · Candidate | Integration + agents | Run module tests, inspect rendered screens, exercise Redot clients, export Windows and run outside source |
| 7 · Release gate | QA | Two physical PCs across networks, timer drift and input feel at 60/144/240 Hz, audio calibration, large library and save migration checks, accessibility pass, content and dependency review, signing |

Milestones 1–6 have a working Windows build. [Validation](docs/validation.md) lists the evidence and gaps. Milestone 7 remains open.

## Version 0.2.0

The second Windows package adds SS+ and Rhythia linking and copying, stored PHXM loading, audio diagnostics, a responsive ultrawide viewport, absolute tablet mapping and Discord IPC. The settings search spans 100 rows across six categories. Profiles preserve current preferences when saved under a new name. The library has separate favourite filtering and sorting, plus an icon-based Mods popup.

Next, measure real pen and mouse latency, validate Discord under a dedicated Sylphia application ID, verify audio devices and hot swapping, play a full duel across two PCs, and test common monitor sizes and UI scale extremes. Keep the 0.1.0 and 0.2.0 tags as reproducible checkpoints.

## Quality targets

- Audio leads the chart during playback. Measure input to visible response and 99th percentile frame times on named hardware. Target under 6.94 ms per frame at 144 Hz on the reference PC, with 60 Hz fallback. Avoid allocations proportional to chart length per frame.
- Preserve 0–2 chart coordinates and the original hitbox and health semantics. Verify the new 50-point scoring rules, multiplier changes, miss resets and perfect-only seventh star. Reject mismatched duel content before countdown. Keep rounds local and unranked.
- Test keyboard navigation and mouse capture at 1280×720, 1920×1080, 4K and ultrawide. Include reduced motion, configurable cursor/trail and audio controls. Treat focus loss and exits as lifecycle tests.
- Run a long map, repeated restarts, invalid inputs, power-loss recovery, peer loss and a 10,000-chart cold/warm scan. Validate all settings on real input devices, including 1,000 Hz mice, and test localization with native speakers. Validate old replay fixtures and real user libraries before calling migration complete.
- Review remaining differences from the previous build in README.md before publishing. Milestones are acceptance criteria, not claims that unmeasured gates passed.
