# Mochira Motion

The Studio editor, command line and community validator share the same Python compiler. Use Python 3.10 or later with Pillow and jsonschema. For SVG import use PyGObject, Rsvg 2 and pycairo on Linux, or resvg-py on Windows and macOS. Only standalone SVG shapes are accepted. Import converts them to 128 px PNGs. Source SVG files never go into distribution packages.

## First project

From the repository root run the following commands. On Windows substitute `python motion/pack.py` for `motion/mochira-pack`.

```sh
motion/mochira-pack init my-click --template ripple
motion/mochira-pack validate my-click
motion/mochira-pack preview my-click > preview.json
motion/mochira-pack build my-click my-click.mochira
motion/mochira-pack inspect my-click.mochira
motion/mochira-pack import my-click.mochira
motion/mochira-pack list
```

To open an existing archive as a new draft, use Studio’s Import button or run `motion/mochira-pack edit my-click.mochira my-copy`. Keep the original credits and check permission before publishing a derivative. Templates include classic, minimal, ripple, sparkle, comet and empty. Change the initial ID, author, license, credits and version before sharing. Use a stable ID like `creator.rings` and increment the three-part version for every upload. Preserve the rights of upstream authors. An inheritance reference does not redistribute any bundled artwork. Bundling artwork requires the corresponding licenses and credits described in [NOTICE](../NOTICE).

## Contents

The archive is a ZIP with root files `manifest.json`, `LICENSE` and `ATTRIBUTION.md`. See the [manifest schema](schemas/manifest-v1.json), [timeline schema](schemas/motion-v1.json), [roles](roles.json) and [example timeline](templates/ripple.json). Regenerate the schemas and examples with `python3 motion/schema.py`.

* A motion sets `type` to `motion` and names a file such as `motions/default.json` in `motion`.
* A cursor pack sets `type` to `cursor` and maps role names under `cursor`. An entry such as `{"image":"cursors/arrow.png","hotspot":[3,4]}` uses pixel coordinates from the top left. For animations replace `image` with an ordered `frames` array of equal square PNGs and set `period` in milliseconds per frame. Use `"inherit":"Mochira"` for missing roles.
* A bundle declares both fields and `"type":"bundle"`. Any sprite textures go in `textures/`. The maximum archive is 50 MiB with 2,048 entries, 200 MiB expanded and 32 megapixels of PNGs. The validator rejects links, path traversal, case collisions, duplicate JSON keys, executable formats and unknown fields.
* All projects are local until submitted. Studio keeps drafts under the Mochira configuration directory. Source mode edits a JSON object containing both `manifest` and `motion`. Confirm to validate and save. Studio uses the fixed motion path above.

## Animation

Each state has a duration in ms, static target values and optional tracks. Track keys use increasing time, value and easing to the key. Use `"current"` only at time zero. Easing supports linear, outSine, outQuad, outCubic, outQuint, outBack, outElastic, outBounce and cubic Bézier control points. A hold or drag can loop, with zero for indefinite playback. Drag can inherit hold. Branches left, right and both override individual states. Omitted buttons default to left and right.

```json
{
  "version": 1,
  "color": "#5083FF",
  "states": {
    "press": {"duration": 140, "tracks": {"scale": [{"time": 140, "value": 0.9, "easing": "outQuad"}]}, "tint": 0.6},
    "hold": {"scale": 0.9},
    "drag": {"inherit": "hold"},
    "release": {"duration": 240}
  },
  "branches": {"right": {"press": {"duration": 90, "tint": 0.8}}},
  "effects": [{"type": "particles", "count": 16, "seed": 2}]
}
```

Compile with `motion/mochira-pack compile my-click/motions/default.json profile.bin > samples.json`. MOT1 is 3,952 bytes. After its four-byte magic are left, right and both branches. Each contains press, hold, drag and release blocks in that order. Each block starts with a little-endian uint16 duration and byte-sized loop and enabled fields. Its 65 samples each store scale percent, tint intensity and RGB in five bytes. Native readers use fixed offsets. The preview supports extra tracks, idle and cancel plus ripple, particles, sprite and trail effects. Screen previews are approximate. The website shows a simplified preview.

## Applying and reverting

Run the packaged CLI to use native adapters. Import optionally accepts `--sha256 HEX`. Use paths returned by `list` with `activate PATH --part cursor`, `activate PATH --part motion`, `trial PATH --part motion`, `export PATH NEWFILE` or `uninstall PATH`. Apply an older installed version to roll back. Use `reset --part motion` or `reset --part cursor` to restore. The 30-second trial depends on the CLI staying alive. Reset manually after an interrupted trial. Uninstall removes the archive. Previously generated platform cursor directories can remain on disk.

Only new native backends read MOT1. Windows draws a click-through highlight. macOS limits scaling to 90–105% on supported routes and uses the overlay otherwise. Its theme loader supports at most 24 frames per role. Linux uses the existing native tint palette and scale. The built-in fallback remains available with older patches. Motion v1 extra effects stay inside Studio and library previews. Test changes to system cursors in an isolated session.

## Motion v2 layers (experimental)

Choose `shrink`, `bounce`, `wave`, `burst`, `tail` or `bloom` in Studio or the CLI. Start from [Bloom](templates/bloom.json) to combine a cursor track, a press ripple and a release burst. Keep manifest version 1 and set `minimumAppVersion` to at least `0.3.0`. The [layer schema](schemas/motion-v2.json) describes the JSON inside the motion file.

```sh
motion/mochira-pack init draft --template bloom
motion/mochira-pack build draft bloom.mochira
motion/mochira-pack compile bloom.mochira windows.bin --target mot2 > windows.json
motion/mochira-pack compile bloom.mochira linux.bin > linux.json
```

Layers paint in array order, back to front. Add at most one cursor and eight effects. A cursor accepts the same states and button branches as v1. A locked layer stays visible. Hidden layers are omitted during compilation. This example delays a ripple until 60 ms after a right click and fades it over 400 ms.

```json
{
  "version": 2,
  "layers": [
    {
      "type": "ripple", "buttons": ["right"], "trigger": "press",
      "delay": 60, "duration": 400, "radius": 64, "width": 3,
      "tracks": {"opacity": [{"time": 0, "value": 1}, {"time": 400, "value": 0}]}
    }
  ]
}
```

Effects use independent clocks. Triggers are press, hold, drag and release. Idle and cancel are preview states. Select left, right or both explicitly for chord-specific effects. Use a fixed seed for repeatable particles. The combined limits are 256 particles, 128 trail points and 32 sprite frames. Include sprite PNGs in the package so the compiler can resolve their paths.

Windows service v2 renders click-through overlays. MOT2 embeds the 3,952-byte MOT1 profile after the magic, then four bytes for effect count, cursor position, image count and padding. Three button branches each contain four cursor tracks of 65 samples. Each effect adds a 16-byte header and 65 samples. Each sample occupies 18 bytes. A 64×64 RGBA atlas follows. See [the decoder](../platforms/windows/src/layers.h) and [compiler](compiler.py). Only the compiler handles archive paths.

Linux receives the original MOT1 scale and tint data. Keep a cursor layer for meaningful feedback on Linux. Check the Linux preview before publishing. The six existing patches need no new binary format. Preview-only layers do not create a separate desktop overlay. Existing v1 packages keep their original behavior.
