"""Package the backend and, except for release builds, compare widget delivery."""
from pathlib import Path
import hashlib
import json
import os
import shlex
import shutil
import subprocess as sp
import sys
import tarfile
import tempfile

# Never package world-writable control files or private compositor libraries.
os.umask(0o022)
target, src = map(Path, sys.argv[1:])
backend = target.parents[1]
t = json.loads(target.read_text())
kind = backend.name
native = Path('dist/native')
if kind == 'xorg':
    package = 'xserver-xorg-core'
    lib = native/'Xorg'
elif kind == 'kwin':
    abi = t['abi']
    package = 'kwin-common' if abi == 5 else 'libkwin6'
    lib = native/f'libkwin.so.{abi}'
else:
    abi = t['abi']
    package = f'libmutter-{abi}-0'
    lib = native/f'libmutter-{abi}.so.0'
version = os.environ.get('MOCHIRA_VERSION','0.0.0-dev')
prefix = f"Mochira-{version}-{t['name']}"
output = Path('dist/releases')
output.mkdir(parents=True, exist_ok=True)
deb = output/(prefix+'.deb')
env = os.environ.copy()
for key in ('LD_LIBRARY_PATH','XDG_DATA_DIRS','PYTHONPATH','BASELINE'):
    env.pop(key, None)
links = sp.check_output(['ldd','-r',lib], text=True, env=env, stderr=sp.STDOUT)
if 'undefined symbol' in links or 'not found' in links:
    sys.exit(links)
sp.check_call([sys.executable,'theme/source/build.py'], env=env)
if os.getenv('MOCHIRA_BUILD_ONLY') != '1':
    if kind == 'xorg':
        qt = {'24.04': '5', '26.04': '6'}[t['release']]
        sp.check_call(['bash', 'tests/xorg.sh'], env=dict(env, ABI=qt))
    elif kind == 'kwin':
        for scale, client in [('1', 'wayland'), ('1.25', 'wayland'), ('1', 'x11')]:
            sp.check_call(['bash', 'tests/kwin.sh', lib],
                          env=dict(env, ABI=str(abi), TEST_SCALE=scale, XCLIENT=client))
    else:
        # Each patched session writes the event trace used by the very next
        # stock run. Keep each pair together so both use the same client backend.
        for client in ('wayland', 'x11'):
            session = dict(env, ABI=str(abi), XCLIENT=client)
            sp.check_call(['bash','tests/wayland.sh',lib.parent], env=session)
            sp.check_call(['bash','tests/wayland.sh'],env=dict(session, BASELINE='1'))
with tempfile.TemporaryDirectory() as tmp:
    base = Path(tmp)
    base.chmod(0o755)
    dst = base/('usr/lib/mochira' if kind == 'mutter' else f'usr/lib/mochira-{kind}')
    dst.mkdir(parents=True)
    shutil.copyfile(lib, dst/lib.name)
    if kind == 'kwin':
        # The stock binary has file capabilities, which suppress LD_LIBRARY_PATH.
        # Install the exact binary privately, with ordinary user privileges.
        shutil.copyfile("/usr/bin/kwin_wayland", dst/"kwin_wayland")
        (dst/"kwin_wayland").chmod(0o755)
    elif kind == 'xorg':
        (dst/'Xorg').chmod(0o755)
        shutil.copyfile(native/'session', dst/'session')
        (dst/'session').chmod(0o755)
        for name in ('launch','manage','gdm.conf','sddm.conf','mochira-xorg.desktop'):
            shutil.copyfile(backend/'scripts'/name, dst/name)
            (dst/name).chmod(0o755 if name in ('launch', 'manage') else 0o644)
        (dst/'version').write_text(t['requires'][package]+'\n')
        (dst/'Xorg.sha256').write_text(hashlib.sha256(lib.read_bytes()).hexdigest()+'  Xorg\n')
    docs = base/f'usr/share/doc/mochira-{kind}'
    docs.mkdir(parents=True)
    shutil.copyfile(f'/usr/share/doc/{package}/copyright',docs/'copyright')
    if kind != 'xorg':
        shutil.copyfile('licenses/third-party/GPL-2.0.txt',docs/'GPL-2.0.txt')
    for item in ('NOTICE','LICENSE','CREDITS.md'):
        shutil.copyfile(item,docs/item)
    shutil.copytree('licenses',docs/'licenses')
    for item in docs.rglob('*'):
        item.chmod(0o755 if item.is_dir() else 0o644)
    (base/'DEBIAN').mkdir()
    if kind == 'xorg':
        prerm = base/'DEBIAN/prerm'
        prerm.write_text('#!/bin/sh\nif [ "$1" = remove ]; then exec /usr/lib/mochira-xorg/manage disable; fi\n')
        prerm.chmod(0o755)
    (base/'DEBIAN/control').write_text(f"""Package: mochira-{kind}
Version: {version.replace('-dev','~dev')}+{kind}{t['requires'][package].split(':')[-1]}
Architecture: {t['arch']}
Depends: {package}{", libx11-6, libbsd0, libmd0" if kind == "xorg" else ""}
Maintainer: Malsa <117713200+dm192@users.noreply.github.com>
Description: Mochira native cursor feedback for {t['name']}{' (experimental)' if t.get('experimental') else ''}
 Private backend enabled only by the matching session launcher.
""")
    sp.check_call(['dpkg-deb','--root-owner-group','--build',base,deb])
    tools = base/'tools'
    tools.mkdir()
    for name in t['scripts']:
        shutil.copy2(backend/'scripts'/name,tools/name)
    if kind == 'xorg':
        variables = dict(XORG=t['requires'][package], DEB=deb.name)
    elif kind == 'kwin':
        variables = dict(ABI=abi, LIB_PACKAGE=package, KWIN=t['requires'][package],
                         UNIT=t['unit'], DEB=deb.name)
    else:
        variables = dict(ABI=abi, MUTTER=t['requires'][package], SHELL_VERSION=t['requires']['gnome-shell'],
                         SOURCE=t['source'], SNAPSHOT=t['snapshot'], UNIT=t['unit'], STOCK_HASH=t['stock_sha256'], DEB=deb.name)
    (tools/'target.env').write_text(''.join(f'{k}={shlex.quote(str(v))}\n' for k,v in variables.items()))
    # Historical filename retained for installer compatibility; this is an
    # artifact digest, not evidence of a runtime test of the release build.
    (tools/'tested.sha256').write_text(f'{hashlib.sha256(deb.read_bytes()).hexdigest()}  {deb.name}\n')
    (tools/'native').mkdir()
    shutil.copyfile(lib, tools/'native'/lib.name)
    with tarfile.open(output/(prefix+'-Tools.tar.gz'),'w:gz') as tar:
        tar.add(tools,arcname='.')
        for name in ['LICENSE','NOTICE','CREDITS.md','licenses','docs','README.md','assets/branding','AGENTS.md','CONTRIBUTING.md','CHANGELOG.md']:
            tar.add(name)
with tarfile.open(output/(prefix+'-Source.tar.xz'),'w:xz',preset=2) as tar:
    tar.add(src, arcname=kind)
    for name in ['.github','platforms','scripts','theme','assets','tests','licenses','LICENSE','NOTICE','CREDITS.md','docs','README.md','AGENTS.md','CONTRIBUTING.md','CHANGELOG.md']:
        tar.add(name,filter=lambda f: None if '__pycache__' in f.name else f)
