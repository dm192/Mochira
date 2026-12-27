"""Inspect the actual Xcursor pixels and timing. Write a review sheet to stdout."""
import json
import struct
import sys
from pathlib import Path

from PIL import Image, ImageDraw

theme = Path(__file__).resolve().parents[1] / 'dist/Mochira'
states = json.loads((theme.parents[1] / 'build/states.json').read_text())
assert len(states) == 49
sizes = (16, 24, 48, 96)
sheet = Image.new('RGB', (700, len(states) * 100), '#231f2b')
draw = ImageDraw.Draw(sheet)
for row, (key, state) in enumerate(states.items()):
    data = (theme / 'cursors' / key).read_bytes()
    assert data[:4] == b'Xcur'
    count = struct.unpack_from('<I', data, 12)[0]
    animated = key in ('progress', 'wait')
    steps = 48 if animated else 1
    assert count == 12 * steps and state['frames'] == steps
    frames = {}
    for i in range(count):
        _, n, offset = struct.unpack_from('<3I', data, 16 + i*12)
        length, _, _, _, w, h, x, y, delay = struct.unpack_from('<9I', data, offset)
        assert n == w == h and x < n and y < n
        pixels = data[offset+length:offset+length+4*n*n]
        assert bool(any(pixels)) == (key != 'none')
        frames.setdefault(n, []).append((x, y, delay, pixels))
    assert len(frames) == 12
    for n, group in frames.items():
        assert len({frame[:2] for frame in group}) == 1
        assert len({frame[3] for frame in group}) == steps, (key, n)
        assert sum(frame[2] for frame in group) == (792 if animated else 0)
    top = row * 100
    draw.text((6, top+40), key, fill='white')
    left = 100
    for bg in ('#18161c', '#fafafa', None):
        for n in sizes:
            x, y, _, pixels = frames[n][0]
            box = (left, top, left+n+3, top+99)
            if bg:
                draw.rectangle(box, fill=bg)
            else:
                for j in range(0, 100, 5):
                    draw.rectangle((left, top+j, left+n+3, top+j+4),
                                   fill=('#826f9a', '#b5cfa7')[j//5 % 2])
            icon = Image.frombytes('RGBA', (n,n), pixels, 'raw', 'BGRa')
            sheet.paste(icon, (left+2, top+50-n//2), icon)
            left += n+4
sheet.save(sys.stdout.buffer, 'PNG')
