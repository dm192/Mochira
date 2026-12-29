"""Check exported outlines, optionally comparing an old Xcursor directory.

Run after building the theme. Pass --before PATH to include an A/B sheet.
All proofs go to dist/review, without changing the installed theme.
"""
import argparse
import json
import math
import struct
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageStat

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'dist/review'
SIZES = (16, 20, 24, 28, 32, 36, 40, 48, 56, 64, 72, 96)
DARK = '#191622'


def read(path):
    data = path.read_bytes()
    assert data[:4] == b'Xcur'
    for i in range(struct.unpack_from('<I', data, 12)[0]):
        n, offset = struct.unpack_from('<II', data, 20 + i*12)
        header, _, _, _, w, h, x, y, delay = struct.unpack_from('<9I', data, offset)
        assert n == w == h
        start = offset + header
        pixels = data[start:start + 4*n*n]
        yield (n, x, y, delay), Image.frombytes('RGBA', (n, n), pixels, 'raw', 'BGRa')


def check_frames(key, state, frames):
    count = 48 if key in ('wait', 'progress') else 1
    assert len(frames) == count * len(SIZES)
    for index, n in enumerate(SIZES):
        group = frames[index*count:(index+1)*count]
        hx, hy = (round(v*n/24) for v in state['hotspot_at_24px'])
        assert all(info[:3] == (n, hx, hy) for info, _ in group)
        assert sum(info[3] for info, _ in group) == (792 if count == 48 else 0)
        assert len({im.tobytes() for _, im in group}) == count
        for i, (_, icon) in enumerate(group):
            alpha = icon.getchannel('A')
            assert bool(alpha.getbbox()) == (key != 'none')
            # Faint antialiasing is fine. A solid edge risks clipping.
            for box in [(0, 0, n, 1), (0, 0, 1, n), (0, n-1, n, n), (n-1, 0, n, n)]:
                assert alpha.crop(box).getextrema()[1] < 128, (key, n, i)
            if count == 48:
                # Locate the pink dot independently of the arc and arrow.
                cx, cy, r = (12, 12, 7.2) if key == 'wait' else (17.5, 17.5, 3.75)
                angle = math.tau*i/count
                x = (cx + r*math.sin(angle))*n/24
                y = (cy - r*math.cos(angle))*n/24
                area = icon.crop((int(x)-1, int(y)-1, int(x)+2, int(y)+2))
                assert any(red-green > 25 and a > 100 for red, green, _, a in struct.iter_unpack('4B', area.tobytes())), (key, n, i)


def check_joins(icons):
    # Probe the centre of each connected stroke, away from antialiased edges.
    # Pink and white both have full red, unlike the old shadow overprints.
    paths = {
        'cell': [(12, t/4) for t in range(18, 79)] + [(t/4, 12) for t in range(18, 79)],
        'grabbing': [(7.4, t/4) for t in range(40, 50)],
        'not-allowed': [(t/4, t/4) for t in range(27, 70)],
    }
    for key in ('zoom-in', 'zoom-out'):
        paths[key] = [(t/4, t/4) for t in range(52, 77)]
        for i in range(180):
            angle = i*math.tau/180
            paths[key].append((9.2+5.55*math.cos(angle), 9.2+5.55*math.sin(angle)))
    for key, points in paths.items():
        for n in (24, 48, 96):
            for x, y in points:
                red, _, _, alpha = icons[key][n].getpixel((int(x*n/24), int(y*n/24)))
                assert red >= (200 if n == 24 else 230) and alpha >= 180, (key, n, x, y, red, alpha)
    # The three finger valleys must show background, even at 16 px.
    # Include the partially transparent outline halo in the allowance.
    for n, hand in icons['grab'].items():
        for x, y in ((9.6, 6.4), (13.9, 6.1), (18, 8.25)):
            alpha = hand.getpixel((int(x*n/24), int(y*n/24)))[3]
            assert alpha < (200 if n < 24 else 170), (n, x, y, alpha)

    # At 4x, keep the span of the upright fingers below 16.5 design
    # units and the pointing thumb high enough to balance the index.
    def span(key, y):
        image = icons[key][96]
        xs = [x for x in range(96) if image.getpixel((x, 4*y))[3] > 130]
        return (max(xs) - min(xs) + 1) / 4

    assert 14 < span('grab', 8) <= 16.5
    assert span('pointer', 10) >= 15

    # Follow the entire diagonal from one white shoulder through the
    # pink centre to the other. Neither badge may have a gap or dark cap.
    for key, start, stop in [('not-allowed', 27, 68), ('no-drop', 57, 80)]:
        pixels = [icons[key][96].getpixel((i, i)) for i in range(start, stop+1)]
        assert all(r > 240 and a > 240 for r, g, b, a in pixels), key
        assert min(pixels[0][1], pixels[-1][1]) > 235 and pixels[len(pixels)//2][1] < 170, key

    # Check both shoulders of the flared neck. An abrupt butt joint
    # leaves the centreline intact but misses these two points at 4x.
    for key in ('zoom-in', 'zoom-out'):
        for point in ((58, 51), (51, 58)):
            red, _, _, alpha = icons[key][96].getpixel(point)
            assert red > 180 and alpha > 180, (key, point)
    # The thin dark channel should continue through the middle of the X.
    assert icons['X_cursor'][96].getpixel((48, 48))[0] < 64

    # On white, the centre needs a dark rim distinct from the four arrows.
    move = icons['move'][96]
    white = Image.new('RGB', move.size, 'white')
    white.paste(move, mask=move.getchannel('A'))
    assert white.getpixel((48, 48))[0] > 235 and white.getpixel((52, 48))[0] < 195

    # Resampling can change RGB in nearly transparent pixels. Compare
    # premultiplied channels so only visible differences count.
    for source, target in [('text', 'vertical-text'), ('ew-resize', 'ns-resize'),
                           ('e-resize', 's-resize'), ('se-resize', 'sw-resize'),
                           ('col-resize', 'row-resize'), ('ew-scroll', 'ns-scroll')]:
        for n in SIZES:
            rotated = icons[source][n].transpose(Image.Transpose.ROTATE_270)
            diff = ImageChops.difference(rotated.convert('RGBa'), icons[target][n].convert('RGBa'))
            assert max(ImageStat.Stat(diff).mean) < 3, (source, target, n)


def paste(canvas, icon, x, y):
    canvas.paste(icon, (x, y), icon)


def proofs(icons, before):
    sizes = (16, 20, 24, 32, 48, 64, 96)
    for name, bg in [('light', '#ffffff'), ('dark', DARK), ('gray', '#808080'), ('color', '#388396')]:
        sheet = Image.new('RGB', (500, 106*len(icons)), bg)
        draw = ImageDraw.Draw(sheet)
        for row, (key, variants) in enumerate(icons.items()):
            y = row*106
            draw.text((8, y+47), key, fill='black' if name == 'light' else 'white')
            left = 112
            for n in sizes:
                paste(sheet, variants[n], left, y+53-n//2)
                left += n+12
        sheet.save(OUT / f'{name}.png')
    if not before:
        return
    for name, keys, scale, cols in [
        ('all', list(icons), 1, 7),
        ('hands', ['grab', 'pointer'], 3, 2),
        ('hand-and-ban', ['grab', 'not-allowed', 'grabbing', 'no-drop'], 2, 2),
        ('detail', ['pointer', 'grab', 'grabbing', 'cell', 'zoom-in', 'zoom-out',
                    'text', 'X_cursor', 'e-resize', 'move', 'color-picker', 'pencil'], 3, 2)
    ]:
        width, height = 200*scale+12, 96*scale+34
        canvas = Image.new('RGB', (width*cols, height*math.ceil(len(keys)/cols)), DARK)
        draw = ImageDraw.Draw(canvas)
        for i, key in enumerate(keys):
            x, y = i%cols*width, i//cols*height
            draw.text((x+8, y+5), key, fill='white')
            draw.text((x+width-94, y+5), 'OLD  /  NEW', fill='#ff86bf')
            for j, icon in enumerate((before[key], icons[key][96])):
                zoom = icon.resize((96*scale, 96*scale), Image.Resampling.NEAREST)
                paste(canvas, zoom, x+6+j*100*scale, y+22)
        canvas.save(OUT / f'{name}.png')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--before', type=Path)
    args = parser.parse_args()
    states = json.loads((ROOT / 'build/states.json').read_text())
    assert len(states) == 49
    icons, before = {}, {}
    OUT.mkdir(parents=True, exist_ok=True)
    animation = Image.new('RGB', (12*96, 8*96), DARK)
    for key, state in states.items():
        frames = list(read(ROOT / 'dist/Mochira/cursors' / key))
        check_frames(key, state, frames)
        icons[key] = {}
        for info, icon in frames:
            icons[key].setdefault(info[0], icon)
        if key in ('progress', 'wait'):
            for i, (_, icon) in enumerate(frames[-48:]):
                paste(animation, icon, i%12*96, (i//12 + (4 if key == 'wait' else 0))*96)
        if args.before:
            old = list(read(args.before / key))
            assert [f[0] for f in old] == [f[0] for f in frames], key
            if key == 'default':
                assert all(a[1].tobytes() == b[1].tobytes() for a, b in zip(old, frames))
            before[key] = next(im for info, im in old if info[0] == 96)
    animation.save(OUT / 'animation.png')
    proofs(icons, before)
    check_joins(icons)
    print('PASS: 49 states, 1716 frames, hotspots, margins, joins, symmetry and loader paths')


if __name__ == '__main__':
    main()
