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
if backend.name != 'xorg':
    abi = t['abi']
    lib = f"libkwin.so.{abi}" if backend.name == "kwin" else f'libmutter-{abi}.so.0'
    dest = Path('dist/native')/lib
patches = backend/'patches'/t['patches']


def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


# Both mirrors and cache hits must match the pinned source set. The
# snapshot is a fallback when Ubuntu retires a particular update.
for name, expected in t['sha256'].items():
    path = cache/name
    if not path.exists():
        with tempfile.NamedTemporaryFile(dir=cache, delete=False) as temp:
            origin = t['source']
            snapshot = f"https://snapshot.ubuntu.com/ubuntu/{t['snapshot']}/pool/{origin.split('/pool/')[1]}"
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
if backend.name == 'xorg':
    # Ubuntu ships these as format 1.0 with a separate quilt series.
    for line in (src/'debian/patches/series').read_text().splitlines():
        line = line.partition('#')[0].strip()
        if line:
            sp.check_call(['patch', '--batch', '--forward', '--fuzz=0', '-p1',
                           '-i', 'debian/patches/'+line], cwd=src)
for name in (patches/'series').read_text().splitlines():
    sp.check_call(['patch','--batch','--forward','--fuzz=0','-d',src,'-p1','-i',patches/name])
Path('dist/native').mkdir(parents=True, exist_ok=True)
jobs = os.getenv('JOBS', '4')
if backend.name == 'xorg':
    sp.check_call(['meson','setup',work/'b',src,'--prefix=/usr',*t['options']])
    sp.check_call(['ninja','-C',work/'b','-j',jobs,'hw/xfree86/Xorg','hw/vfb/Xvfb'])
    for binary in ('hw/xfree86/Xorg', 'hw/vfb/Xvfb'):
        dest = Path('dist/native')/Path(binary).name
        # A previous isolated test may still be shutting down.
        with tempfile.TemporaryDirectory(dir=dest.parent) as stage:
            out = Path(stage)/dest.name
            shutil.copy2(work/'b'/binary, out)
            sp.check_call(['strip', '--strip-unneeded', out])
            os.replace(out, dest)
    sp.check_call(['cc','-O2','-Wall','-Werror',backend/'scripts/session.c',
                   '-lX11','-o','dist/native/session'])
elif backend.name == 'kwin':
    sp.check_call(['cmake','-G','Ninja','-S',src,'-B',work/'b','-DCMAKE_INSTALL_PREFIX=/usr',
                   '-DCMAKE_BUILD_TYPE=Release',*t['options']])
    sp.check_call(['cmake','--build',work/'b','--parallel',jobs,'--target','kwin'])
    built, = (work/'b').rglob(lib)
    shutil.copy2(built,dest)
    sp.check_call(['patchelf','--remove-rpath',dest])
else:
    sp.check_call(['meson','setup',work/'b',src,'--prefix=/usr',*t['options']])
    sp.check_call(['ninja','-C',work/'b','-j',jobs,f'src/{lib}.0.0'])
    shutil.copy2(work/'b/src'/lib,dest)
    triplet = sp.check_output(['dpkg-architecture','-qDEB_HOST_MULTIARCH'],text=True).strip()
    # Moving libmutter away from its build tree breaks relative lookups for
    # private dependencies. Resolve them from the matching distro ABI directory.
    sp.check_call(['patchelf','--force-rpath','--set-rpath',f'/usr/lib/{triplet}/mutter-{abi}',dest])
if backend.name != 'xorg':
    sp.check_call(['strip','--strip-unneeded',dest])
sp.check_call([sys.executable,'platforms/linux/packaging/deb.py',target,src])
