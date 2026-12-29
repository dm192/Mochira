"""Exercise hot reload only inside the repository's disposable widget sessions."""
import os
from pathlib import Path
import struct
import subprocess
import sys
import time

home = Path.home()
backend, pid = sys.argv[1:]
if home != Path(os.environ['XDG_RUNTIME_DIR']) or not home.is_relative_to('/tmp'):
    raise SystemExit('Private test session required')
directory = home / '.config' / {'mutter': 'osu-outline', 'kwin': 'mochira-kwin', 'xorg': 'mochira'}[backend]
profile = directory / 'profile.bin'
if profile.exists():
    raise SystemExit('Expected fresh profile')
directory.mkdir(parents=True, exist_ok=True)


def confirm(data):
    if backend == 'xorg':
        subprocess.run(['dist/native/session', '--profile'], check=True, timeout=2)
        return
    receipt = home / f'mochira-{backend}-{int(pid)}.motion'
    for _ in range(100):
        if receipt.is_file() and receipt.read_bytes() == data:
            return
        time.sleep(.05)
    raise RuntimeError('MOT1 receipt mismatch')


# An independent wire fixture lets compositor builds run without jsonschema.
# Leave this profile active for the actual GTK and Qt delivery comparison.
gesture = bytearray()
for duration, first, last in [(120, 0, 1), (0, 1, 1), (0, 1, 1), (140, 1, 0)]:
    gesture.extend(struct.pack('<HBB', duration, 1, 1))
    for i in range(65):
        fraction = first + (last - first) * i / 64
        gesture.extend([100 - round(fraction * 10), round(fraction * 255), 255, 102, 170])
data = b'MOT1' + gesture * 3
for payload in (data, b'', data):
    if payload:
        tmp = profile.with_suffix('.tmp')
        tmp.write_bytes(payload)
        tmp.replace(profile)
    else:
        profile.unlink()
    confirm(payload)
