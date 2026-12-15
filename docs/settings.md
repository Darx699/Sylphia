# Settings and controls

Press **Ctrl+O** from the library or open the gear. Search in English or the active interface language. Search ignores case and common French and Spanish accents. Click a toggle row to switch it, or use the plus and minus controls for a value. The wheel changes the value under the cursor or moves between pages. Tab, Shift+Tab and Enter support keyboard navigation.

| Tab | Controls |
|---|---|
| General | Language, UI scale, fullscreen, borderless mode, motion, VSync, frame cap, 3D render scale, FPS counter, Discord, online access, intro and recording settings |
| Gameplay | Speed, judgment, practice start, modifiers, energy, camera and parallax |
| Notes | Approach speed, spawn distance, fade length, note size, mesh, palette, opacity, pushback, spawn, half ghost, guides, spin and hit or miss effects |
| Visuals | World, custom image, independent grid and border, rainbow grid and HUD, HUD placement and individual readouts |
| Cursor | Size, colour, visibility, sensitivity, mouse mode, tablet, absolute scale, mouse capture, inversion, facing, spin, trail taper, fade, duration, detail, opacity and width |
| Audio | Master, music, preview and effect gain, offset, hit and miss sounds, auto preview, audio output, level meter and test playback |
| Profiles | Switch, save the current settings under a new name, delete with confirmation or import a copy of Rhythia 2 settings |

**Profiles** saves edits automatically. A new named profile starts with your active preferences and favourites. It has separate scores. The original record stays intact. The optional [Rhythia 2 importer](migration.md) reads the old installation.

## Input and display

Tablet mode accepts absolute screen coordinates from Windows pen input, touch or a tablet driver such as OpenTabletDriver in absolute mode. Map the driver to the game display. Fullscreen avoids mapping unused desktop space. Adjust **Absolute scale** to change the active area. Native pressure or tilt features and installing drivers are outside this build.

The default cursor is a solid white circle. Select its colour value to enter a six-digit RGB code. The ribbon follows unaccumulated input with millisecond timestamps, bounded cubic interpolation and a 70 ms default lifespan. Smart trail caps visible length at 162 design pixels. Neither interpolation nor the ribbon changes judgment coordinates. Reduced motion suppresses the trail, optional effects and parallax. Replay trails depend on recorded cursor samples.

Ultrawide uses the additional horizontal space for the backdrop and HUD. The 3D playfield retains its shape. Scale ranges from 75% to 135%. Panels stop enlarging when they reach the viewport margin, with text scaling up further where space permits. The frame limit sets a ceiling up to 1,000 fps or uncapped. Actual frame rate depends on hardware and VSync.

## Sound and status

Use **Audio → Test audio** to play a sample. The meter shows the game's output before the Windows volume controls. If it moves but you hear nothing, cycle the output, check the selected speakers and check the Windows app mixer. Auto preview is enabled for new profiles. Existing preferences are preserved. [Discord presence](discord.md) uses the desktop client and can be disabled in General.

## Compatibility

The settings baseline is the local Redot 26.2 client. There are 100 adjustable rows plus device selection, image import and profile actions. Spawn-ahead time is derived from approach rate, speed and spawn distance. Volume is a percentage up to unity gain. The interface offers English, French and Spanish. Palettes, meshes and effects use the shipped choices. Legacy executable scenes, external shader packs and Godot 3 experimental options are outside this build.
