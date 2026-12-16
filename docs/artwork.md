# Artwork and audio

The supplied Sylphia icon appears on the Windows executable. The in-game header and [Discord presence](discord.md) use the transparent monochrome mark in `art/icons/logo.svg`. The supplied banner appears on startup and in Help. See [cover lookup](cover-lookup.md) for missing artwork and local caching.

Sylphia uses album artwork for track identification. The bundled audio files had no embedded covers. These 700 px images came from the artists' release pages and are packaged for local use. All rights remain with the respective creators. No requests are made to Bandcamp at runtime.

| Chart | Album and source | Local image |
|---|---|---|
| Big Shot | Toby Fox, [DELTARUNE Chapter 2 OST](https://tobyfox.bandcamp.com/album/deltarune-chapter-2-ost) | [Cover](https://f4.bcbits.com/img/a2853502166_5.jpg) in art/covers/bigshot.jpg |
| Feral | meganeko, [Eclipse](https://meganeko.bandcamp.com/album/eclipse) | [Cover](https://f4.bcbits.com/img/a1423791969_5.jpg) in art/covers/eclipse.jpg |
| Meteoric Impact | Kyutatsuki, [Estera Starlite](https://kyutatsuki.bandcamp.com/album/estera-starlite) | [Cover](https://f4.bcbits.com/img/a0464000138_5.jpg) in art/covers/estera.jpg |

The game keeps the original local audio edits. Covers identify the associated albums and do not imply that chart audio is an unmodified album master. The map registry credits 4354rty and ob1cb. The original interface icons and record fallback are SVGs. A Redot canvas shader samples two cover textures during transitions and uses soft, lower-resolution mip levels for the acrylic backdrop.

The three OBJ and MTL pairs in `meshes/` are local copies from `%APPDATA%\Rhythia2\meshes`. The default `thinnersquirclemesh.obj` matches the local player selection. Redot imports the original geometry. A separate unlit shader supplies the palette and distance fade during play. The source files in the player directory remain unchanged. Review mesh rights before distribution.

## Mod and radio icons

The broadcast, pause, skip-back and skip-forward icons use the same Phosphor package and license as the mods.

The eight SVGs in `art/icons/mods` use [Phosphor Icons Core 2.1.1](https://www.npmjs.com/package/@phosphor-icons/core/v/2.1.1) under the [MIT license](Phosphor-LICENSE.txt). Sylphia tints the duotone artwork at runtime, increases the secondary fill opacity and uses a custom crossed-out version of Pause for Disable pause.
