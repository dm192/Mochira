"""Host-native preview builds, intentionally independent of the release matrix."""
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess as sp
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from theme.source import build as artwork
from PIL import Image

APP = ROOT / 'apps/mochira'
ASSETS = APP / 'assets'
DIST = ROOT / 'dist/preview'
SERVICE = DIST / 'service'
HOST = {'Linux': 'linux', 'Windows': 'windows', 'Darwin': 'macos'}[platform.system()]


def run(*cmd, cwd=ROOT):
    sp.run(cmd, check=True, cwd=cwd)


def assets(version):
    ASSETS.mkdir(parents=True, exist_ok=True)
    Path('build').mkdir(exist_ok=True)
    icons = artwork.render(use_resvg=HOST == 'macos')
    data = dict(version=version, roles={}, languages={})
    for name, frames in icons.items():
        data['roles'][name] = len(frames)
        for i, frame in enumerate(frames):
            frame.resize((128, 128), Image.Resampling.LANCZOS).save(ASSETS / f'{name}-{i}.png')
    for path in Path('platforms/windows/locales').glob('*.json'):
        data['languages'][path.stem] = json.loads(path.read_text(encoding='utf8'))
        shutil.copy(f'docs/{path.stem}/README.md', ASSETS / f'guide-{path.stem}.md')
        shutil.copy(f'licenses/Malsora-1.0/{path.stem}.md', ASSETS / f'license-{path.stem}.md')
    (ASSETS / 'catalog.json').write_text(json.dumps(data), encoding='utf8')
    shutil.copy('NOTICE', ASSETS)
    svg = 'assets/branding/mochira.svg'
    if HOST == 'macos':
        from resvg_py import svg_to_bytes
        (ASSETS / 'brand.png').write_bytes(svg_to_bytes(svg_path=svg))
    else:
        run('inkscape', svg, '-o', ASSETS / 'brand.png')
    (APP / 'windows/runner/resources').mkdir(parents=True, exist_ok=True)
    with Image.open(ASSETS / 'brand.png') as logo:
        logo.save(APP / 'windows/runner/resources/app_icon.ico')
        for n in (16, 32, 64, 128, 256, 512, 1024):
            logo.resize((n, n), Image.Resampling.LANCZOS).save(
                APP / f'macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{n}.png')


def linux_service():
    for name in ('mochiractl', 'mochirad', 'backend.py', 'theme.py'):
        shutil.copy(Path('platforms/linux/control') / name, SERVICE)
    targets = {}
    for path in Path('platforms/linux/compositors').glob('*/targets/*.json'):
        targets.setdefault(path.parents[1].name, []).append(json.loads(path.read_text())['requires'])
    (SERVICE / 'targets.json').write_text(json.dumps(targets))
    run(sys.executable, 'theme/source/build.py')
    shutil.copytree('dist/Mochira', SERVICE / 'Mochira', symlinks=True)


def windows_service():
    run(sys.executable, 'platforms/windows/build.py')
    cc = os.environ.get('MINGW_CC', 'gcc')
    run(os.environ.get('WINDRES', 'windres'), '--preprocessor=' + cc, '--preprocessor-arg=-E',
        '--preprocessor-arg=-xc', 'app.rc', '-O', 'coff', '-o', 'app.o', cwd='build')
    run(cc, '-DMOCHIRA_SERVICE', '-Ibuild', '-Wall', '-Wextra', '-Werror', '-O2', '-mwindows',
        'platforms/windows/src/pulse.c', 'build/app.o', '-o', SERVICE / 'MochiraService.exe',
        '-lgdi32', '-lshell32', '-ladvapi32', '-lm')
    files = Path('build/roles.iss').read_text().split("'")[1].split(',')
    names = ','.join('L' + json.dumps(name) for name in files)
    Path('build/roles.h').write_text('static const wchar_t *files[] = {' + names + '};\n')
    run(cc, '-Ibuild', '-Wall', '-Wextra', '-Werror', '-O2', 'platforms/windows/src/control.c',
        '-o', SERVICE / 'MochiraCtl.exe', '-ladvapi32', '-luser32')
    for name in set(files):
        shutil.copy(Path('dist/Windows') / name, SERVICE / name)


def normalize_permissions(root):
    # Packaging must work even on machines with a private umask (077).
    for path in [root, *root.rglob('*')]:
        if not path.is_symlink():
            path.chmod(0o755 if path.is_dir() or path.stat().st_mode & 0o100 else 0o644)


def bundle(version):
    shutil.copytree(ROOT/'motion', SERVICE/'motion', dirs_exist_ok=True,
                    ignore=shutil.ignore_patterns('__pycache__', 'test*.py'))
    name = f'Mochira-{version}-{HOST}-preview'
    out = DIST / 'Mochira'
    if out.exists():
        shutil.rmtree(out)
    if HOST == 'macos':
        out = DIST / 'Mochira.app'
        if out.exists():
            shutil.rmtree(out)
        run('ditto', APP / 'build/macos/Build/Products/Release/Mochira.app', out)
        helpers = out / 'Contents/Helpers'
        helpers.mkdir(exist_ok=True)
        shutil.copytree(SERVICE/'motion', helpers/'motion')
        run('ditto', SERVICE / 'MochiraService.app', helpers / 'MochiraService.app')
        run('codesign', '--force', '--deep', '--sign', '-', out)
        run('hdiutil', 'create', '-ov', '-volname', 'Mochira', '-srcfolder', out,
            '-format', 'UDZO', DIST / (name + '.dmg'))
        return
    build = 'linux/x64/release/bundle' if HOST == 'linux' else 'windows/x64/runner/Release'
    shutil.copytree(APP / 'build' / build, out, symlinks=True)
    shutil.copytree(SERVICE, out, dirs_exist_ok=True, symlinks=True)
    for file in ('NOTICE', 'LICENSE', 'CREDITS.md', 'README.md'):
        shutil.copy(file, out)
    shutil.copytree('licenses', out / 'licenses')
    shutil.copytree('docs', out / 'docs')
    (out / "community").mkdir(exist_ok=True)
    shutil.copy("community/README.md", out / "community")
    shutil.copy("community/openapi.json", out / "community")
    shutil.copy('assets/upstream/ATTRIBUTION.txt', out)
    if HOST == 'windows':
        shutil.make_archive(str(DIST / name), 'zip', DIST, 'Mochira')
        run(os.environ.get('ISCC', 'ISCC.exe'), '/DAppVer=' + version, 'platforms/windows/installer/Desktop.iss')
        return
    normalize_permissions(out)
    shutil.make_archive(str(DIST / name), 'gztar', DIST, 'Mochira')
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        (root / 'DEBIAN').mkdir()
        (root / 'DEBIAN/control').write_text(
            f'Package: mochira-preview\nVersion: {version}\nArchitecture: amd64\nMaintainer: Mochira contributors\n'
            'Depends: libgtk-3-0t64, libstdc++6, python3-gi, python3-gi-cairo, gir1.2-rsvg-2.0, python3-jsonschema, desktop-file-utils, python3-pil, libsecret-1-0, libjsoncpp25 | libjsoncpp26, gir1.2-glib-2.0\nDescription: Mochira desktop preview\n')
        shutil.copytree(out, root / 'opt/mochira', symlinks=True)
        launch = root / 'usr/share/applications'
        launch.mkdir(parents=True)
        shutil.copy(ASSETS / 'brand.png', root / 'opt/mochira/brand.png')
        (launch / 'mochira.desktop').write_text('[Desktop Entry]\nType=Application\nName=Mochira\n'
            'Exec=/opt/mochira/mochira %u\nMimeType=x-scheme-handler/mochira;\nIcon=/opt/mochira/brand.png\nCategories=Settings;\n')
        (root / 'usr/bin').mkdir()
        (root / 'usr/bin/mochiractl').symlink_to('/opt/mochira/mochiractl')
        (root / 'usr/bin/mochira-pack').symlink_to('/opt/mochira/motion/mochira-pack')
        normalize_permissions(root)
        run('dpkg-deb', '-Zgzip', '--root-owner-group', '--build', root, DIST / (name + '.deb'))


def main(component, version):
    os.chdir(ROOT)
    os.environ['MOCHIRA_VERSION'] = version
    DIST.mkdir(exist_ok=True, parents=True)
    if component != 'app':
        if SERVICE.exists():
            shutil.rmtree(SERVICE)
        SERVICE.mkdir()
        if HOST == 'linux':
            linux_service()
        elif HOST == 'windows':
            windows_service()
        else:
            run(sys.executable, 'platforms/macos/build.py', '--service', '--version', version)
    if component != 'service':
        assets(version)
        store = os.environ.get('MOCHIRA_STORE') or 'http://localhost:8080'
        run('flutter', 'build', HOST, '--release', '--build-name=' + version,
            '--dart-define=MOCHIRA_STORE=' + store, cwd=APP)
    if component == 'desktop':
        bundle(version)


if __name__ == '__main__':
    main(*sys.argv[1:])
