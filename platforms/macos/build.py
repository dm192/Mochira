"""Bundle the native executable with Mochira branding and localized menus."""
import argparse
import json
import re
import tempfile
import plistlib
import shutil
import subprocess
from pathlib import Path

from cursors import generate

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / 'dist/Mochira.app'
CONTENTS = APP / 'Contents'
RES = CONTENTS / 'Resources'
ICONS = ROOT / 'build/Mochira.iconset'


def run(*args):
    subprocess.run(args, check=True, stdout=subprocess.DEVNULL)


def resources():
    RES.mkdir(parents=True, exist_ok=True)
    ICONS.mkdir(parents=True, exist_ok=True)
    generate(RES / 'Cursors.plist')
    brand = ROOT / 'assets/branding'
    run('sips', '-s', 'format', 'png', brand / 'tray.svg', '--out', RES / 'tray.png')
    for size in [16, 32, 128, 256, 512]:
        for scale, suffix in [(1, ''), (2, '@2x')]:
            name = f'icon_{size}x{size}{suffix}.png'
            run('sips', '-s', 'format', 'png', '-Z', str(size * scale),
                brand / 'mochira.svg', '--out', ICONS / name)
    run('iconutil', '-c', 'icns', ICONS, '-o', RES / 'Mochira.icns')
    for name in ['LICENSE', 'NOTICE', 'CREDITS.md']:
        shutil.copy(ROOT / name, RES)
    shutil.copytree(ROOT / 'licenses', RES / 'licenses', dirs_exist_ok=True)
    # Share translations with the tray app. The macOS bundle uses script
    # identifiers for Chinese while the source files use region tags.
    for path in (ROOT / 'platforms/windows/locales').glob('*.json'):
        lang = {'zh-CN': 'zh-Hans', 'zh-TW': 'zh-Hant'}.get(path.stem, path.stem)
        folder = RES / f'{lang}.lproj'
        folder.mkdir(exist_ok=True)
        labels = json.loads(path.read_text(encoding='utf8'))
        labels.pop('xorgExperimental', None)
        (folder / 'Localizable.strings').write_bytes(plistlib.dumps(labels))


def package_dmg(version):
    releases = ROOT / 'dist/releases'
    releases.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=ROOT / 'build') as tmp:
        folder = Path(tmp) / 'Mochira'
        folder.mkdir()
        run('ditto', APP, folder / APP.name)
        (folder / 'Applications').symlink_to('/Applications')
        image = Path(tmp) / f'Mochira-{version}-macOS-Universal.dmg'
        run('hdiutil', 'create', '-volname', 'Mochira', '-srcfolder', folder,
            '-format', 'UDZO', image)
        run('hdiutil', 'verify', image)
        print(image.replace(releases / image.name))


def main():
    global APP, CONTENTS, RES
    parser = argparse.ArgumentParser()
    parser.add_argument('--version', default='0.0.1')
    parser.add_argument('--dmg', action='store_true')
    parser.add_argument('--service', action='store_true')
    args = parser.parse_args()
    if args.service:
        APP = ROOT / 'dist/preview/service/MochiraService.app'
        CONTENTS = APP / 'Contents'
        RES = CONTENTS / 'Resources'
    if not re.fullmatch(r'[0-9]+[.][0-9]+[.][0-9]+', args.version):
        parser.error('Expected x.y.z')
    print("Experimental macOS build. The app uses ad hoc signing without Apple notarization.")
    print("The optional system theme uses private APIs. Press scaling may not be visible.")
    package = Path(__file__).resolve().parent
    build = ['swift', 'build', '--package-path', str(package), '-c', 'release']
    if args.dmg:
        build.extend(['--arch', 'arm64', '--arch', 'x86_64'])
    subprocess.run(build, check=True)
    binary = Path(subprocess.check_output([*build, '--show-bin-path'], text=True).strip())
    if args.dmg:
        archs = subprocess.check_output(['lipo', '-archs', binary / 'Mochira'], text=True)
        if set(archs.split()) != {'arm64', 'x86_64'}:
            raise RuntimeError(f'Unexpected architectures: {archs}')
    if APP.exists():
        shutil.rmtree(APP)
    (CONTENTS / 'MacOS').mkdir(parents=True, exist_ok=True)
    shutil.copy(binary / 'Mochira', CONTENTS / 'MacOS/Mochira')
    info = dict(CFBundleName='Mochira', CFBundleExecutable='Mochira',
                CFBundleIdentifier='io.github.dm192.Mochira', CFBundlePackageType='APPL',
                CFBundleVersion=args.version, CFBundleShortVersionString=args.version,
                CFBundleDevelopmentRegion='en', CFBundleIconFile='Mochira',
                LSMinimumSystemVersion='13.0', LSUIElement=True, NSPrincipalClass='NSApplication',
                NSHumanReadableCopyright='© 2026 Malsa (dm192) and contributors')
    if args.service:
        info.update(CFBundleName='MochiraService', CFBundleIdentifier='io.github.dm192.Mochira.Service')
    (CONTENTS / 'Info.plist').write_bytes(plistlib.dumps(info))
    resources()
    run('codesign', '--force', '--sign', '-', APP)
    run('codesign', '--verify', '--strict', APP)
    print(APP)
    if args.dmg:
        package_dmg(args.version)


if __name__ == '__main__':
    main()
