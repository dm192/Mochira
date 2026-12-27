"""Package only after the native and stock Shell have delivered identical events."""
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

target, src = map(Path, sys.argv[1:])
backend = target.parents[1]
t = json.loads(target.read_text())
abi = t['abi']
package = f'libmutter-{abi}-0'
lib = Path(f'dist/native/libmutter-{abi}.so.0')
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
sp.check_call(['bash','tests/wayland.sh',lib.parent], env=dict(env, ABI=str(abi)))
sp.check_call(['bash','tests/wayland.sh'],env=dict(env, BASELINE='1'))
with tempfile.TemporaryDirectory() as tmp:
    base = Path(tmp)
    dst = base/'usr/lib/mochira'
    dst.mkdir(parents=True)
    shutil.copyfile(lib, dst/lib.name)
    docs = base/'usr/share/doc/mochira-mutter'
    docs.mkdir(parents=True)
    shutil.copyfile(f'/usr/share/doc/{package}/copyright',docs/'copyright')
    shutil.copyfile('licenses/third-party/GPL-2.0.txt',docs/'GPL-2.0.txt')
    for item in ('NOTICE','LICENSE','CREDITS.md'):
        shutil.copyfile(item,docs/item)
    shutil.copytree('licenses',docs/'licenses')
    (base/'DEBIAN').mkdir()
    (base/'DEBIAN/control').write_text(f"""Package: mochira-mutter
Version: {version.replace('-dev','~dev')}+mutter{t['requires'][package]}
Architecture: {t['arch']}
Depends: {package}
Maintainer: Malsa <117713200+dm192@users.noreply.github.com>
Description: Mochira native cursor feedback for {t['name']}
 Private library enabled only by the matching session launcher.
""")
    sp.check_call(['dpkg-deb','--root-owner-group','--build',base,deb])
    tools = base/'tools'
    tools.mkdir()
    for name in t['scripts']:
        shutil.copy2(backend/'scripts'/name,tools/name)
    variables = dict(ABI=abi, MUTTER=t['requires'][package], SHELL_VERSION=t['requires']['gnome-shell'],
                     SOURCE=t['source'], SNAPSHOT=t['snapshot'], UNIT=t['unit'], STOCK_HASH=t['stock_sha256'], DEB=deb.name)
    (tools/'target.env').write_text(''.join(f'{k}={shlex.quote(str(v))}\n' for k,v in variables.items()))
    (tools/'tested.sha256').write_text(f'{hashlib.sha256(deb.read_bytes()).hexdigest()}  {deb.name}\n')
    (tools/'native').mkdir()
    shutil.copyfile(lib, tools/'native'/lib.name)
    with tarfile.open(output/(prefix+'-Tools.tar.gz'),'w:gz') as tar:
        tar.add(tools,arcname='.')
        for name in ['LICENSE','NOTICE','CREDITS.md','licenses','docs','README.md','assets/branding','AGENTS.md','CONTRIBUTING.md','CHANGELOG.md']:
            tar.add(name)
with tarfile.open(output/(prefix+'-Source.tar.xz'),'w:xz',preset=2) as tar:
    tar.add(src, arcname='mutter')
    for name in ['.github','platforms','scripts','theme','assets','tests','licenses','LICENSE','NOTICE','CREDITS.md','docs','README.md','AGENTS.md','CONTRIBUTING.md','CHANGELOG.md']:
        tar.add(name,filter=lambda f: None if '__pycache__' in f.name else f)
