"""Mochira build entry point. Only exact distribution targets are accepted."""
import argparse
import json
import os
from pathlib import Path
import platform
import re
import subprocess as sp
import sys

ROOT = Path(__file__).resolve().parents[1]
BACKENDS = ROOT/'platforms/linux/compositors'


def version(value):
    if not re.fullmatch(r'(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)', value):
        raise ValueError('Expected x.y.z')
    if max(map(int, value.split('.'))) > 65535:
        raise ValueError('Windows numeric version components must fit in 16 bits')
    return value


def targets():
    return {p.stem: p for p in sorted(BACKENDS.glob('*/targets/*.json'))}


def matches(t):
    osinfo = platform.freedesktop_os_release()
    if (osinfo['ID'], osinfo['VERSION_ID']) != (t['distribution'], t['release']):
        return False
    if sp.check_output(['dpkg','--print-architecture'], text=True).strip() != t['arch']:
        return False
    for package, expected in t['requires'].items():
        installed = sp.run(['dpkg-query','-W','-f=${db:Status-Status} ${Version}',package], capture_output=True, text=True)
        if installed.returncode or installed.stdout != 'installed ' + expected:
            return False
    return True


def session_matches(backend):
    """Route by the login session. XWayland clients use the host compositor."""
    session = os.getenv('XDG_SESSION_TYPE', '')
    if session == 'x11':
        return backend == 'xorg'
    if backend == 'xorg':
        return not session and not os.getenv('XDG_CURRENT_DESKTOP')
    desktops = os.getenv('XDG_CURRENT_DESKTOP', '').lower().split(':')
    candidates = {name for tag, name in [('gnome', 'mutter'), ('kde', 'kwin')] if tag in desktops}
    return desktops == [''] or backend in candidates


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument('component', choices=['theme','windows','linux','app','service','desktop'])
    cli.add_argument('--list-targets', action='store_true')
    cli.add_argument('--target', default='auto')
    cli.add_argument('--version', type=version)
    args = cli.parse_args()
    os.chdir(ROOT)
    if args.list_targets:
        print(*targets(), sep='\n')
        return
    os.environ['MOCHIRA_VERSION'] = args.version or '0.0.0-dev'
    if args.component in ('app','service','desktop'):
        sp.check_call([sys.executable, 'scripts/desktop.py', args.component, args.version or '0.3.0'])
    elif args.component == 'theme':
        sp.check_call([sys.executable,'theme/source/build.py'])
        if os.getenv('MOCHIRA_BUILD_ONLY') != '1':
            with open('dist/gallery.png','wb') as out:
                sp.check_call([sys.executable,'tests/gallery.py'],stdout=out)
        sp.check_call([sys.executable,'scripts/bundle.py','theme'])
    elif args.component == 'windows':
        sp.check_call(['cmd','/c','platforms\\windows\\build.cmd'] if os.name == 'nt'
                      else ['bash','platforms/windows/build.sh'])
    else:
        found = [p for name,p in targets().items() if args.target in ('auto',name)
                 and (args.target != "auto" or session_matches(p.parents[1].name))
                 and matches(json.loads(p.read_text()))]
        if len(found) != 1:
            sys.exit('No unique exact match. Inspect --list-targets and installed package versions.')
        target = found[0]
        if json.loads(target.read_text()).get('experimental'):
            print(f'Experimental target {target.stem} is for testing only and excluded from releases.',
                  file=sys.stderr, flush=True)
        sp.check_call([sys.executable,target.parents[1]/'scripts/build.py',target])


if __name__ == '__main__':
    main()
