"""Generate native cursor sheets from the shared Mochira artwork."""
import io
import plistlib
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from theme.source import build as artwork

# Named CoreGraphics cursors and numbered macOS roles (Mousecape identifiers).
CORE = {
    'Arrow': 'default', 'IBeam': 'text', 'IBeamXOR': 'text', 'Wait': 'wait',
    'Copy': 'copy', 'Alias': 'alias', 'Move': 'move', 'ArrowCtx': 'context-menu',
}
ROLES = {
    2: 'alias', 3: 'not-allowed', 4: 'progress', 5: 'copy', 7: 'crosshair',
    8: 'crosshair', 11: 'grabbing', 12: 'grab', 13: 'pointer',
    17: 'w-resize', 18: 'e-resize', 19: 'col-resize', 20: 'cell',
    21: 'n-resize', 22: 's-resize', 23: 'row-resize', 24: 'context-menu', 25: 'no-drop',
    26: 'vertical-text', 27: 'e-resize', 28: 'ew-resize', 29: 'ne-resize',
    30: 'nesw-resize', 31: 'n-resize', 32: 'ns-resize', 33: 'nw-resize',
    34: 'nwse-resize', 35: 'se-resize', 36: 's-resize', 37: 'sw-resize',
    38: 'w-resize', 39: 'nwse-resize', 40: 'help', 41: 'cell', 42: 'zoom-in', 43: 'zoom-out',
}


def sheet(frames, pixels):
    # Each image representation is a vertical strip at one resolution.
    # Keep the same frame order and count across display scales.
    strip = Image.new('RGBA', (pixels, pixels * len(frames)))
    for i, image in enumerate(frames):
        frame = image.resize((pixels, pixels), Image.Resampling.LANCZOS)
        if not frame.getbbox():
            raise ValueError('Empty cursor frame')
        strip.paste(frame, (0, pixels * i))
    data = io.BytesIO()
    strip.save(data, 'PNG')
    return data.getvalue()


def generate(destination):
    roles = {f'com.apple.coregraphics.{key}': value for key, value in CORE.items()}
    roles.update({f'com.apple.cursor.{key}': value for key, value in ROLES.items()})
    images = artwork.render(ROOT / 'build/mac-atlas.svg', use_resvg=True)
    assets = {}
    for key in sorted(set(roles.values())):
        # WindowServer rejects 48-frame cursors. Keep the original loop period.
        frames = images[key][::2]
        x, y = artwork.shapes[key][2]
        assets[key] = dict(x=x, y=y, frames=len(frames),
                           duration=artwork.PERIOD_MS / 1000 / len(frames) if len(frames) > 1 else 0,
                           images=[sheet(frames, n) for n in (24, 48, 120)])
    destination.write_bytes(plistlib.dumps(dict(roles=roles, assets=assets), fmt=plistlib.FMT_BINARY))
