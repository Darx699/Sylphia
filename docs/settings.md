# Settings

Open the gear icon. The controls save to the current profile. Click anywhere on a toggle row. Use the minus and plus buttons or scroll over a numeric or multi-choice row. Tab and Shift+Tab move keyboard focus. Enter activates a control. The profile button opens **Profiles** directly.

| Tab | Controls |
|---|---|
| General | Sensitivity, relative or absolute mouse mode, fullscreen, reduced motion, retry on fail, language, online access and solo practice start |
| Rules | Speed, hit window, hitbox, speed scaling, Hard Rock, both mirrors and health model |
| Modifiers | No fail, extra energy, no regeneration, sudden death, pause restriction, note size, cursor size and approach rate |
| Visuals | World, palette, grid, trail, approach guides, parallax, note mesh, border and custom image import |
| Display | VSync, maximum FPS, 3D render scale, borderless fullscreen, field of view, camera mode, camera limits and intro |
| Audio | Master, music, effects and menu preview volumes, audio offset, hit and miss sounds and automatic preview |
| Notes | Spawn distance, distance fade, opacity, three spin axes, pushback and spawn animation |
| Effects | Half ghost, guide tracking, hit and miss visibility, hit position and both effect styles |
| Cursor | Trail taper, fade, duration, detail, smart length limit, cursor visibility, opacity and width |
| HUD | True combo or multiplier, energy, timer, left and right readouts, accuracy, letter grade and speed label |
| Layout | Simple HUD, HUD spacing, rainbow grid and HUD, grid and UI parallax and edge drift |
| Replay | Record runs, sampling rate and limit |
| Input | Mouse capture, absolute scale, colour swatches or RGB entry, colour mode, invert vertical motion, cursor spin and facing |
| Profiles | Switch, create, delete with confirmation or import a copy of the active Rhythia 2 settings |

## Playfield

The border is independent from the grid. The thin squircle, thicker squircle and square are user-supplied OBJ meshes. **Void** uses black at RGB 0, 0, 0. A custom image selected in Visuals is installed locally. To return to black cycle **World** back to Void. No external art is requested when playing.

The cursor uses unaccumulated input. A monotonic history retains roughly one point per millisecond at high polling rates, including sub-frame input. The ribbon follows a bounded cubic curve and tapers by distance. Smart trail caps its visible length at 162 design pixels. Neither interpolation nor the ribbon changes judgment coordinates. Reduced motion suppresses the trail, optional effects and parallax. Replay trails depend on recorded cursor samples. To see the most samples, select 240 Hz and an automatic budget.

## Differences from earlier builds

The settings baseline is the local Redot 26.2 client. There are 96 adjustable rows plus image import and profile actions. Spawn-ahead time is derived from approach rate, speed and spawn distance. The default profile keeps effects off and the border on. Existing explicitly saved trail choices survive upgrades.

Some controls use different units and ranges. Volume is a percentage up to unity gain. The interface offers English, French and Spanish. The palette, mesh and effect lists use the shipped choices. Legacy executable scenes, external shader packs and Godot 3 experimental options are outside this build. [Profile migration](migration.md) explains how source settings are matched.
