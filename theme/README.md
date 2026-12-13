# Osu Outline Complete — theme source

49 pointer states, 117 compatibility aliases, 12 sizes. The current theme source is in this archive, without the generated cursor binaries or the separate GNOME click-effects extension.

## Build
With Python 3 + Pillow, Inkscape, libXcursor (libXcursor.so.1), and DejaVu Sans fonts:
```sh
python3 source/build.py
```
This regenerates `cursors/` and the aliases, verifies the files with libXcursor, and writes a PNG gallery and an animated GIF next to the theme directory. It does not install anything or modify the GNOME session.

## Source
- `source/build.py`: edit the shape definitions here to regenerate everything.
- `source/cursor-atlas.svg`: editable SVG atlas output (the generator overwrites this).
- `source/osu-menu-cursor.png`: upstream default/menu cursor source.
- `source/states.json`, `source/aliases.json`: state, hotspot and alias maps.

See `ATTRIBUTION.txt` for the upstream osu!lazer asset and its CC BY-NC 4.0 terms.
