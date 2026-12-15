# Custom backdrops

For a single image, use **Settings → Visuals → Choose image** or drop it on that page. Sylphia validates the file, creates a separate copy and manifest, then selects the result for this profile. Use **World** to revisit it or select **Void** for true black. The image is cropped to fill the screen and dimmed during play. The library always uses album artwork.

Put a static image and a UTF-8 manifest in `user://visuals/worlds/` under Sylphia's user directory. The manifest filename must end in `.world.json`. This example uses `dusk.world.json` and `dusk.png`.

```json
{
  "schema_version": 1,
  "id": "dusk",
  "name": "Dusk",
  "creator": "Mapper",
  "image": "dusk.png",
  "background_color": "#081022",
  "motion_speed": 0.01
}
```

The required fields are `schema_version`, `id`, `name` and `image`. A world receives the stable ID `custom:dusk`. IDs, names and creator labels are limited to 128 characters each. Use a unique ID. The first valid manifest in filename order wins if IDs collide. Motion metadata is clamped to −0.1 through 0.1. The loader retains creator, motion and background color for the renderer.

Use a relative image path within the worlds folder. Local subfolders are allowed. Absolute paths, traversal, links, device names, archives and executable world packs are unsupported. The content must match the extension. Accepted formats are PNG, JPEG, static WebP, and uncompressed 24- or 32-bit Windows BMP. Sylphia applies the same image limits to backdrops and map covers, with up to 16 MiB per file, 8,192 pixels per axis and 16,777,216 pixels overall. A valid header still requires a successful Redot decode.

For older setups, place `panobg.png` or `custombg.png` directly under `user://`. The loader also checks `.jpg`, `.jpeg`, `.webp` and `.bmp` in that order. The first valid `panobg` takes priority over `custombg`. This entry appears as **Custom Background** and retains ID `ssp_custombg`.

Discovery checks up to 4,096 directory entries and 256 worlds including the legacy background. Each manifest is limited to 256 KiB. Per pass, manifest reads are bounded at 32 MiB and image preflight reads at 256 MiB in total. Most JPEG and PNG probes read only the first 64 KiB. The loader checks the path, size and image format again before returning the selected image. Invalid definitions are skipped independently.

Run `nim c -r tests/test_worlds.nim` from the project directory to check the loader with isolated fixtures.
