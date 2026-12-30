"""Regression of test routing, without starting a compositor or installing anything."""
from pathlib import Path
import os
import runpy
import shutil
import subprocess
import sys
import tempfile
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]


class PackagingReached(Exception):
    pass


def check_linux():
    for kind, expected in [('mutter', 4), ('kwin', 3), ('xorg', 1)]:
        target = next((ROOT / 'platforms/linux/compositors' / kind / 'targets').glob('*.json'))
        for mode in ('0', '1'):
            with tempfile.TemporaryDirectory() as tmp:
                previous = Path.cwd()
                try:
                    os.chdir(tmp)
                    with patch.dict(os.environ, MOCHIRA_BUILD_ONLY=mode), \
                         patch.object(sys, 'argv', ['deb.py', str(target), 'src']), \
                         patch('subprocess.check_output', return_value='linked') as links, \
                         patch('subprocess.check_call') as calls, \
                         patch('tempfile.TemporaryDirectory', side_effect=PackagingReached):
                        try:
                            runpy.run_path(str(ROOT / 'platforms/linux/packaging/deb.py'), run_name='__main__')
                        except PackagingReached:
                            pass
                        else:
                            raise AssertionError('Packaging was not reached')
                        commands = [c.args[0] for c in calls.call_args_list]
                        assert links.call_args.args[0][:2] == ['ldd', '-r']
                        assert commands[0][1] == 'theme/source/build.py'
                        assert len(commands) == 1 + (expected if mode == '0' else 0), (kind, mode, commands)
                        assert all(str(c[1]).startswith('tests/') for c in commands[1:])
                finally:
                    os.chdir(previous)


def check_windows_shell():
    if os.name != 'posix' or not shutil.which('bash'):
        return
    for mode in ('0', '1'):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root/'platforms/windows').mkdir(parents=True)
            (root/'build').mkdir()
            shutil.copyfile(ROOT/'platforms/windows/build.sh', root/'platforms/windows/build.sh')
            shim = root/'shim'
            shim.mkdir()
            for cmd in ('python3', 'compiler', 'windres', 'cc'):
                p = shim/cmd
                p.write_text('#!/bin/sh\nprintf "%s %s\\n" "${0##*/}" "$*" >> "$TRACE"\n')
                p.chmod(0o755)
            trace = root/'trace'
            env = dict(os.environ, PATH=str(shim)+os.pathsep+os.environ['PATH'], TRACE=str(trace),
                       MINGW_CC='compiler', WINDRES='windres', CC='cc', MOCHIRA_BUILD_ONLY=mode)
            subprocess.run(['bash', str(root/'platforms/windows/build.sh')], env=env, check=True)
            commands = trace.read_text().splitlines()
            assert any('platforms/windows/build.py' in c for c in commands)
            assert any(c.startswith('compiler ') for c in commands)
            assert any('scripts/bundle.py windows' in c for c in commands)
            assert sum('tests/' in c for c in commands) == (3 if mode == '0' else 0)


if __name__ == '__main__':
    check_linux()
    check_windows_shell()
    print('PASS: build-only retains linking/packaging and normal builds retain regression routing')
