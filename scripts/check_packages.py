"""Inspect staged release artifacts without executing installers."""
import hashlib
import json
import os
from pathlib import Path
import sys
import tarfile
import zipfile

from build import ROOT, targets, version

os.chdir(ROOT)
v = version(sys.argv[1]) if len(sys.argv) > 1 else '0.0.0-dev'
prefix = Path('dist/releases') / ('Mochira-'+v+'-')
required = ['LICENSE','NOTICE','CREDITS.md','README.md']
required += [p.as_posix() for p in Path('licenses').rglob('*') if p.is_file()]
required += [p.as_posix() for p in Path('docs').glob('*/README.md')]


def artifact(suffix):
    path = Path(str(prefix)+suffix)
    assert path.stat().st_size > 1024, path
    return path


def check(names, base=''):
    for name in required:
        assert base+name in names, name
    assert not any('__pycache__' in item or '/.git/' in item for item in names)


if len(sys.argv) < 3 or sys.argv[2] == 'theme':
    with tarfile.open(artifact('Linux-Xcursor.tar.gz')) as tar:
        check(tar.getnames(),'Mochira/')
        assert tar.extractfile('Mochira/VERSION').read().decode().strip() == v
        assert tar.extractfile('Mochira/cursors/default').read(4) == b'Xcur'
if len(sys.argv) < 3 or sys.argv[2] == 'windows':
    with zipfile.ZipFile(artifact('Windows-x64-Portable.zip')) as archive:
        check(archive.namelist(),'Mochira/')
        assert archive.read('Mochira/VERSION').decode().strip() == v
        assert archive.read('Mochira/Mochira.exe')[:2] == b'MZ'
    assert artifact('Windows-x64-Setup.exe').read_bytes()[:2] == b'MZ'
for key, path in targets().items():
    if len(sys.argv) >= 3 and sys.argv[2] != key:
        continue
    name = json.loads(path.read_text())['name']
    deb = artifact(name+'.deb')
    with tarfile.open(artifact(name+'-Tools.tar.gz')) as tar:
        check(tar.getnames())
        if path.parents[1].name == 'xorg':
            assert tar.extractfile('./native/Xorg').read(4) == b'\x7fELF'
            for script in ('install.sh', 'verify.sh', 'rollback.sh', 'target.env'):
                assert tar.getmember('./'+script).size
        expected = hashlib.sha256(deb.read_bytes()).hexdigest()+'  '+deb.name
        assert tar.extractfile('./tested.sha256').read().decode().strip() == expected
    with tarfile.open(artifact(name+'-Source.tar.xz')) as tar:
        check(tar.getnames())
        marker = {'xorg': 'xorg/mi/mipointer.c',
                  'kwin': 'kwin/src/scene/cursoritem.cpp',
                  'mutter': 'mutter/src/backends/meta-cursor-renderer.c'}
        assert marker[path.parents[1].name] in tar.getnames()
        assert str(path.relative_to(ROOT)) in tar.getnames()
print('PASS: packaged notices, versions and required artifacts')
