"""Export the shared artwork without installing it or invoking libXcursor."""
from pathlib import Path
from struct import pack
import importlib.util
import shutil
import tempfile

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'dist' / 'Windows'
spec = importlib.util.spec_from_file_location('theme', ROOT / 'theme/source/build.py')
theme = importlib.util.module_from_spec(spec)
spec.loader.exec_module(theme)
SIZES = (24, 32, 48, 64, 96)
# Windows scheme order, including alternate select, link, pin and person.
ROLES = ('default help progress wait crosshair text pencil not-allowed '
         'ns-resize ew-resize nwse-resize nesw-resize move n-resize pointer '
         'default pointer').split()


def cur(frame, hot):
    entries = bytearray(pack('<HHH', 0, 2, len(SIZES)))
    data = bytearray()
    for n in SIZES:
        image = frame.resize((n, n), Image.Resampling.LANCZOS).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        stride = (n + 31) // 32 * 4
        mask = bytearray(stride * n)
        for i, alpha in enumerate(image.getchannel('A').tobytes()):
            if not alpha:
                y, x = divmod(i, n)
                mask[y*stride + x//8] |= 128 >> (x % 8)
        dib = pack('<IiiHH6I', 40, n, 2*n, 1, 32, 0, 4*n*n, 0, 0, 0, 0)
        dib += image.tobytes('raw', 'BGRA') + mask
        x, y = (round(v*n/24) for v in hot)
        entries.extend(pack('<4BHHII', n, n, 0, 0, x, y, len(dib),
                            6 + 16*len(SIZES) + len(data)))
        data.extend(dib)
    return bytes(entries + data)


def chunk(tag, payload):
    return tag + pack('<I', len(payload)) + payload + bytes(len(payload) % 2)


def ani(frames):
    count = len(frames)
    # ANI uses whole 1/60 s ticks. 48 frames take 800 ms.
    head = pack('<9I', 36, count, count, 0, 0, 0, 0, 1, 1)
    icons = b''.join(chunk(b'icon', f) for f in frames)
    return chunk(b'RIFF', b'ACON' + chunk(b'anih', head) + chunk(b'LIST', b'fram' + icons))


def main():
    OUT.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory() as tmp:
        images = theme.render(Path(tmp)/'atlas.svg')
    names = {}
    for key, frames in images.items():
        resources = [cur(frame, theme.shapes[key][2]) for frame in frames]
        animated = len(resources) > 1
        names[key] = key + ('.ani' if animated else '.cur')
        (OUT / names[key]).write_bytes(ani(resources) if animated else resources[0])
    shutil.copyfile(ROOT/'theme/ATTRIBUTION.txt', OUT/'ATTRIBUTION.txt')
    shutil.copyfile(ROOT/'windows/README.md', OUT/'README.md')
    paths = ','.join('%10%\\Cursors\\OsuOutline\\' + names[key] for key in ROLES)
    files = list(names.values()) + ['ATTRIBUTION.txt']
    inf = ['[Version]', 'Signature="$Windows NT$"', '', '[DefaultInstall]',
           'CopyFiles=Pointers', 'AddReg=Scheme', '', '[DestinationDirs]',
           'Pointers=10,"Cursors\\OsuOutline"', '', '[Pointers]', *files, '',
           '[Scheme]', 'HKCU,"Control Panel\\Cursors\\Schemes","Osu Outline",0x00000000,"' + paths + '"']
    (OUT/'Install.inf').write_bytes(('\r\n'.join(inf)+'\r\n').encode('utf-16'))
    print(OUT)


if __name__ == '__main__':
    main()
