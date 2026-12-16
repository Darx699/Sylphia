# Settings and controls

**Alt + mouse wheel** adjusts the master volume in 2% increments. Keep Alt pressed and scroll over a mixer row for finer control. Hold Shift with Alt to target gameplay music, Ctrl with Alt for effects, or both for radio and preview music. During gameplay the overlay shows only the active channel.

In **Profiles**, type a display name and click **Rename** to preserve the current profile's settings, favourites and scores. **Save as new profile** creates another profile. The [migration guide](migration.md) covers importing other clients' settings.

Press **Ctrl+O** from the library or open the gear. Search in English or the active interface language. Search ignores case and common French and Spanish accents. Click a number to type its value. Enter accepts the change and Escape cancels it. Decimal points and commas both work. Use plus and minus for small adjustments and arrows for text choices. The wheel scrolls through rows, including when over a value. You can also drag the scrollbar. Tab, Shift+Tab and Enter support keyboard navigation.

**Angled notes** rotates each note toward the next distinct position. Stacked notes share a direction. The final stack stays upright. This defaults on and has no effect on judgement or score.

| Tab | Controls |
|---|---|
| General | Language, UI scale, fullscreen, borderless mode, motion, VSync, frame cap, 3D render scale, FPS counter, Discord, online access, intro and recording settings |
| Gameplay | Speed, judgment, modifiers, energy, camera and parallax |
| Notes | Approach speed, spawn distance, fade length, note size, mesh, palette, opacity, pushback, spawn, half ghost, angled notes, spin and hit or miss effects |
| Visuals | World, custom image, approach guides, independent grid and border, rainbow grid and HUD, HUD placement and individual readouts |
| Cursor | Size, colour, visibility, sensitivity, mouse mode, tablet, absolute scale, mouse capture, inversion, facing, spin, trail taper, fade, duration, detail, opacity and width |
| Audio | Master, music, preview and effect gain, offset, hit and miss sounds, auto preview, audio output, level meter and test playback |
| Profiles | Switch, save the current settings under a new name, delete with confirmation or import a copy of Rhythia 2 settings |

**Profiles** saves edits automatically. A new named profile starts with your active preferences and favourites. It has separate scores. The original record stays intact. The optional [Rhythia 2 importer](migration.md) reads the old installation.

Use **Reset tab** and confirm within three seconds to restore all pages of that category. Imported assets, saved colour sets, scores, favourites and profile names stay intact. The button appears on each of the six settings tabs. Search and profile management span multiple categories and do not have a reset action.

## Colour and camera

Hover over a row or use Tab to see its explanation at the bottom. In **Notes → Palette**, click the palette name or the colour samples. Add, remove or select a colour, then drag the hue strip and the saturation and brightness square. The HEX field accepts six hexadecimal digits, including pasted values with a leading #. Ctrl + Left or Right moves the selected colour in the sequence.

Drop one Rhythia or SS+ colour file onto the open picker. The supported extensions are .txt, .colorset, .hex and .palette. Separate hex colours with commas, spaces or line breaks. An M token mirrors the interior of a gradient. The maximum is 4,096 colours after expansion and 256 KiB per file. **Apply** saves this profile’s custom set. **Cancel** discards the draft. Selecting a built-in palette keeps the custom set available.

The preview animates the selected mesh with the sequence of colours. Reduced motion holds it still. The preview limits extreme note sizes and keeps very transparent notes visible for editing. The cursor’s Note colour mode follows the active set.

In **Gameplay → Camera mode**, Reverse lock moves the camera opposite the cursor at the Half lock strength. Parallax adjusts that strength. Reverse motion is limited near the viewport edge. Absolute and tablet input respect the selected camera. Reduced motion keeps the camera fixed and skips menu transitions.

## Modifiers

Press **M** from the library. Hover or tab through modifiers to see which are active and what they change. The speed buttons use the classic ratios of 1/1.35, 1/1.25, 1/1.15, normal, 1.15×, 1.25×, 1.35× and 1.45×. The display rounds to two decimals. The timing and replay code use the full rate. Enter a custom speed from 0.25× to 4× or use − and + for 0.05× steps. Enter a solo **Practice start** in seconds or m:ss. Reset clears the modifiers, restores normal speed and resets practice to zero.

## Input and display

Tablet mode accepts Windows pen input, touch and absolute tablet drivers such as OpenTabletDriver. Map the driver to the game display. The client centres a square active area on that display for equal movement on both axes. Adjust **Absolute scale** to change the active area. Drag up or down on lists to scroll. A tap selects the item when you lift the pen.

The default cursor is a solid white circle. Select its colour value to enter a six-digit RGB code. The ribbon follows unaccumulated input with millisecond timestamps, bounded cubic interpolation and a 70 ms default lifespan. Smart trail caps visible length at 162 design pixels. Neither interpolation nor the ribbon changes judgment coordinates. Reduced motion suppresses the trail, optional effects and parallax. Replay trails depend on recorded cursor samples.

Ultrawide uses the additional horizontal space for the backdrop and HUD. The 3D playfield retains its shape. Scale ranges from 75% to 135%. Panels stop enlarging when they reach the viewport margin, with text scaling up further where space permits. The frame limit sets a ceiling up to 1,000 fps or uncapped. Actual frame rate depends on hardware and VSync.

## Sound and status

Use **Audio → Test audio** to play a sample. The meter shows the game's output before the Windows volume controls. If it moves but you hear nothing, cycle the output, check the selected speakers and check the Windows app mixer. Auto preview is enabled for new profiles. Existing preferences are preserved. [Discord presence](discord.md) uses the desktop client and can be disabled in General.

## Compatibility

The settings baseline is the local Redot 26.2 client. There are 100 adjustable rows plus device selection, image import and profile actions. Spawn-ahead time is derived from approach rate, speed and spawn distance. Volume is a percentage up to unity gain. The interface offers English, French and Spanish. Each profile has one custom colour set in addition to the shipped palettes. Meshes and effects use the shipped choices. Legacy executable scenes, external shader packs and Godot 3 experimental options are outside this build.


## New in 0.6.1

**Esc** pauses solo play. Press it again to leave, or press Enter to resume. **R** gives up and the backtick key retries. Pause buttons respond on the first click. Duels and the Disable pause modifier still allow holding Esc to leave.

**Adaptive UI** fits four to twelve library rows depending on the height available at your UI scale. Turn it off to keep four rows. **Open user folder** is available in Settings and under More in the library.

**Half ghost strength** controls the fade near impact. The default strength is 60% when Half ghost is enabled. Angled notes mark diagonal jump landings with a fixed 45° turn. Stacks, continuous streams and A/V turns stay upright. **Replay mod badges** shows recorded modifiers and speed during playback. Older replays may lack the Disable pause flag.

With online access on, the Windows client checks the itch.io Windows channel once per launch. The notice links to the project page. Install with the itch app for automatic updates.
