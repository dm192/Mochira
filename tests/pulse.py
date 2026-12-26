"""Offline composition, not a screenshot of the Windows desktop."""
import subprocess
import sys
from pathlib import Path
from struct import unpack_from
from PIL import Image, ImageChops, ImageFilter, ImageDraw

root = Path(__file__).resolve().parents[1]
out = root / 'dist/Windows'
frames = []
payload = bytearray()
for path in sorted(out.glob('*.cur')) + sorted(out.glob('*.ani')):
    data = path.read_bytes()
    if path.suffix == '.ani':
        # The exporter emits one LIST/fram containing icon chunks.
        data = data[data.index(b'framicon')+12:]
    for i in range(5):
        n, _, _, _, x, y, _, offset = unpack_from('<4BHHII', data, 6+i*16)
        image = Image.frombytes('RGBA', (n, n), data[offset+40:offset+40+4*n*n],
                                'raw', 'BGRA', 0, -1)
        payload.extend(bytes((n, x, y)) + image.getchannel('A').tobytes())
        frames.append((path.stem, n, image))

raw = subprocess.check_output([sys.argv[1]], input=payload)
pos = 0
keys = ['default', 'pointer', 'text', 'ew-resize', 'wait']
sheet = Image.new('RGB', (660, 88*len(keys)), '#25232c')
draw = ImageDraw.Draw(sheet)
for key, n, image in frames:
    size = n + 8
    end = pos + size*size*4
    layer = Image.frombytes('RGBA', (size, size), raw[pos:end], 'raw', 'BGRa')
    pos = end
    native = Image.new('RGBA', layer.size)
    native.paste(image, (4, 4))
    alpha = layer.getchannel('A')
    assert bool(alpha.getbbox()) == (key != 'none'), (key, n)
    radius = 1 + (n >= 48) + (n >= 96)
    limit = native.getchannel('A').filter(ImageFilter.MaxFilter(2*radius+1))
    assert ImageChops.subtract(alpha, limit.point(lambda v: min(255, 2*v))).getbbox() is None, (key, n)
    for j, color in enumerate(('#25232c', '#fafafa')):
        bg = Image.new('RGBA', layer.size, color)
        normal = Image.alpha_composite(bg, native)
        held = Image.alpha_composite(Image.alpha_composite(bg, layer), native)
        changed = sum(abs(a-b) > 35 for a, b in zip(normal.getchannel('G').tobytes(),
                                                   held.getchannel('G').tobytes()))
        if key == 'default':
            assert changed >= n, (n, changed)
        if n == 64 and key in keys:
            y = keys.index(key)*88
            draw.text((18, y+35), key, fill='white')
            x = 120+j*270
            draw.rectangle((x, y, x+269, y+87), fill=color)
            sheet.paste(normal, (x+24, y+8))
            sheet.paste(held, (x+156, y+8))
assert pos == len(raw) and len(frames) == 245
sheet.save(root / 'dist/windows-comparison.png')
print('PASS: timing, short release, two buttons, 245 masks, light/dark composites')
