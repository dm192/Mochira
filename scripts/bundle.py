"""Stage the same notices for every platform."""
import os
from pathlib import Path
import shutil
import tarfile
import zipfile
import sys


def bundle(kind):
    version = os.getenv('MOCHIRA_VERSION','0.0.0-dev')
    out = Path('dist/Mochira' if kind == 'theme' else 'dist/Windows')
    for name in ['LICENSE','NOTICE','CREDITS.md','README.md','AGENTS.md','CONTRIBUTING.md','CHANGELOG.md']:
        shutil.copyfile(name,out/name)
    for name in ['licenses','docs','assets/branding']:
        shutil.copytree(name,out/name,dirs_exist_ok=True)
    shutil.copyfile('assets/upstream/ATTRIBUTION.txt',out/'ATTRIBUTION.txt')
    (out/'VERSION').write_text(version+'\n')
    releases = Path('dist/releases')
    releases.mkdir(exist_ok=True)
    base = releases / f'Mochira-{version}'
    if kind == 'theme':
        with tarfile.open(str(base)+'-Linux-Xcursor.tar.gz','w:gz') as archive:
            archive.add(out,arcname='Mochira')
    else:
        with zipfile.ZipFile(str(base)+'-Windows-x64-Portable.zip','w',zipfile.ZIP_DEFLATED) as archive:
            for file in sorted(out.rglob('*')):
                if file.is_file():
                    archive.write(file,Path('Mochira') / file.relative_to(out))


if __name__ == '__main__':
    bundle(sys.argv[1])
