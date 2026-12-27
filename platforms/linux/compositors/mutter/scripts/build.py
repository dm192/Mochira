"""Fetch a pinned Ubuntu source set, unpack Debian changes, patch and build."""
from pathlib import Path
import hashlib
import json
import os
import shutil
import subprocess as sp
import sys
import tempfile

target = Path(sys.argv[1])
t = json.loads(target.read_text())
backend = target.parents[1]
cache = Path(os.environ.get('MOCHIRA_CACHE', 'build/downloads')).resolve()
cache.mkdir(exist_ok=True, parents=True)
work = Path('build') / target.stem
if work.exists():
    shutil.rmtree(work)
work.mkdir(parents=True)
src = work/'src'
abi = t['abi']
lib = f'libmutter-{abi}.so.0'
patches = backend/'patches'/t['patches']


def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


for name, expected in t['sha256'].items():
    path = cache/name
    if not path.exists():
        with tempfile.NamedTemporaryFile(dir=cache, delete=False) as temp:
            origin = t['source']
            snapshot = f"https://snapshot.ubuntu.com/ubuntu/{t['snapshot']}/pool/main/m/mutter"
            for base in (origin, snapshot):
                if sp.call(['curl','-fsSL','--retry','2',f'{base}/{name}','-o',temp.name]) == 0:
                    break
            else:
                sys.exit(f'Cannot fetch {name}')
        if digest(Path(temp.name)) != expected:
            sys.exit(f'Checksum mismatch: {name}')
        os.replace(temp.name, path)
    if digest(path) != expected:
        sys.exit(f'Bad cached source: {path}')
    if name.endswith('.dsc'):
        dsc = path
sp.check_call(['dpkg-source','--no-check','-x',dsc,src])
for name in (patches/'series').read_text().splitlines():
    sp.check_call(['patch','--batch','--forward','--fuzz=0','-d',src,'-p1','-i',patches/name])
sp.check_call(['meson','setup',work/'b',src,'--prefix=/usr',*t['options']])
sp.check_call(['ninja','-C',work/'b','-j',os.getenv('JOBS','6'),f'src/{lib}.0.0'])
dest = Path('dist/native')/lib
dest.parent.mkdir(parents=True, exist_ok=True)
shutil.copy2(work/'b/src'/lib,dest)
triplet = sp.check_output(['dpkg-architecture','-qDEB_HOST_MULTIARCH'],text=True).strip()
sp.check_call(['patchelf','--force-rpath','--set-rpath',f'/usr/lib/{triplet}/mutter-{abi}',dest])
sp.check_call(['strip','--strip-unneeded',dest])
sp.check_call([sys.executable,'platforms/linux/packaging/deb.py',target,src])
