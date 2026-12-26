"""Independently walk the exported CUR directories and RIFF chunk boundaries."""
import json
from pathlib import Path
from struct import unpack_from

root = Path(__file__).resolve().parents[1]
out = root / 'dist/Windows'
states = json.loads((root / 'theme/source/states.json').read_text())


def chunks(data):
    while data:
        tag, size = unpack_from('<4sI', data)
        end = 8 + size
        assert end + size % 2 <= len(data)
        yield tag, data[8:end]
        data = data[end + size % 2:]


def check_cur(data, state):
    assert unpack_from('<3H', data) == (0, 2, 5)
    offset = 86
    for i, n in enumerate((24, 32, 48, 64, 96)):
        entry = unpack_from('<4BHHII', data, 6 + i*16)
        hot = tuple(round(v*n/24) for v in state['hotspot_at_24px'])
        size = 40 + 4*n*n + ((n+31)//32)*4*n
        assert entry == (n, n, 0, 0, *hot, size, offset)
        assert unpack_from('<3I2H', data, offset) == (40, n, 2*n, 1, 32)
        offset += size
    assert offset == len(data)


for key, state in states.items():
    if state['frames'] == 1:
        check_cur((out / (key+'.cur')).read_bytes(), state)
    else:
        [(tag, body)] = chunks((out / (key+'.ani')).read_bytes())
        assert tag == b'RIFF' and body[:4] == b'ACON'
        fields = dict(chunks(body[4:]))
        assert unpack_from('<9I', fields[b'anih']) == (36, 48, 48, 0, 0, 0, 0, 1, 1)
        assert fields[b'LIST'][:4] == b'fram'
        frames = list(chunks(fields[b'LIST'][4:]))
        assert len(set(frames)) == len(frames) == state['frames']
        for tag, data in frames:
            assert tag == b'icon'
            check_cur(data, state)

inf = (out/'Install.inf').read_text(encoding='utf-16')
scheme = inf.split('0x00000000,"')[1].split('"')[0].split(',')
assert len(scheme) == 17
for path in scheme:
    assert (out / path.split('\\')[-1]).is_file()
assert (out/'OsuPulse.exe').read_bytes()[:2] == b'MZ'
print('PASS: 49 Windows cursors, five sizes, 48 frames per ANI, 17 scheme slots')
