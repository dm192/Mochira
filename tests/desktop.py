#!/usr/bin/python3
"""Exercise the packaged Linux bridge in a disposable home and private bus."""
import json
import os
from pathlib import Path
import shutil
import subprocess as sp
import sys
import tempfile
import threading
import time

ROOT = Path(__file__).resolve().parents[1]


def isolated():
    with tempfile.TemporaryDirectory() as tmp:
        home = Path(tmp)
        for key in ('config', 'data', 'run'):
            (home / key).mkdir(mode=0o700)
        shutil.copytree(ROOT / 'dist/preview/service', home / 'service', symlinks=True)
        env = dict(HOME=tmp, PATH='/usr/bin:/bin', XDG_SESSION_TYPE='wayland',
                   XDG_CURRENT_DESKTOP='GNOME', XDG_CONFIG_HOME=str(home / 'config'),
                   XDG_DATA_HOME=str(home / 'data'), XDG_RUNTIME_DIR=str(home / 'run'),
                   GSETTINGS_BACKEND='keyfile', PYTHONDONTWRITEBYTECODE='1')
        sp.run(['dbus-run-session', '--', '/usr/bin/python3', Path(__file__).resolve(), tmp],
               check=True, env=env, cwd=home, timeout=60)


def exercise(home):
    from gi.repository import Gio, GLib
    assert home == Path.cwd() == Path.home() and os.environ['GSETTINGS_BACKEND'] == 'keyfile'
    service = home / 'service'
    ctl = service / 'mochiractl'

    def request(*args, fails=False):
        result = sp.run(args, capture_output=True, timeout=8)
        if fails:
            assert result.returncode, args
            return
        assert not result.returncode, result.stderr
        return json.loads(result.stdout)

    def theme(*args, **options):
        return request(sys.executable, service / 'theme.py', *args, **options)

    baseline = theme('theme')
    assert not baseline['installed'] and not baseline['active']
    theme('install')
    theme('install', fails=True)
    theme('apply', '32')
    theme('apply', '48')
    assert theme('theme')['size'] == 48
    theme('uninstall', fails=True)
    theme('restore')
    assert theme('theme')['current'] == baseline['current']
    assert theme('theme')['size'] == baseline['size']
    theme('apply', '24')
    sp.run(['gsettings', 'set', 'org.gnome.desktop.interface', 'cursor-theme', 'Other'], check=True)
    theme('restore', fails=True)
    assert theme('theme')['current'] == 'Other'
    custom = home / 'data/icons/Mochira/custom'
    custom.write_text('user file')
    theme('uninstall', fails=True)
    assert custom.is_file()
    custom.unlink()
    theme('uninstall')
    theme('autoOn')
    assert theme('theme')['auto']
    theme('autoOff')
    assert not theme('theme')['auto']
    assert not request(ctl, 'status')['running']

    # Simulate a backend at the D-Bus boundary. No system compositor, login
    # files, desktop settings or real pointer events are involved.
    bus = Gio.bus_get_sync(Gio.BusType.SESSION)
    bus.call_sync('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus',
                  'RequestName', GLib.Variant('(su)', ('org.gnome.Shell', 4)),
                  None, Gio.DBusCallFlags.NONE, 500, None)
    process = sp.Popen([service / 'mochirad'])
    done = threading.Event()
    try:
        for _ in range(20):
            if request(ctl, 'status')['running']:
                break
            time.sleep(.05)
        assert request(ctl, 'capabilities')['backend'] == 'mutter'
        assert not request(ctl, 'status')['loaded']
        request(ctl, 'enable', fails=True)
        marker = home / f'run/mochira-mutter-{os.getpid()}'
        marker.write_text('1')
        assert request(ctl, 'status')['enabled']
        flag = home / 'config/osu-outline/native-click.off'
        request(ctl, 'disable', fails=True)
        assert not flag.exists(), 'Missed acknowledgement must roll back'
        (service / 'targets.json').write_text('{"mutter":[{}]}')

        def respond():
            while not done.wait(.01):
                profile = flag.parent / 'profile.bin'
                receipt = marker.with_suffix('.motion')
                try:
                    receipt.write_bytes(profile.read_bytes() if profile.exists() else b'')
                except FileNotFoundError:
                    continue
                expected = '0' if flag.exists() else '1'
                if marker.read_text() != expected:
                    tmp = marker.with_suffix('.tmp')
                    tmp.write_text(expected)
                    tmp.replace(marker)

        threading.Thread(target=respond, daemon=True).start()
        data = b'MOT1' + bytes(3948)
        sp.run([ctl, 'set-profile'], input=data, capture_output=True, check=True, timeout=8)
        assert bytes(request(ctl, 'profile')) == data
        request(ctl, 'reset-profile')
        assert not request(ctl, 'profile')
        request(ctl, 'disable')
        assert not request(ctl, 'status')['enabled']
        (service / 'targets.json').write_text('{}')
        request(ctl, 'enable', fails=True)
        assert flag.exists()
        (service / 'targets.json').write_text('{"mutter":[{}]}')
        request(ctl, 'enable')
        assert request(ctl, 'status')['enabled']
        request(ctl, 'stop')
        assert process.wait(timeout=2) == 0
        assert flag.exists() and marker.read_text() == '0'
        assert request(ctl,'status')['preferred']
        process = sp.Popen([service / 'mochirad'])
        for _ in range(35):
            status = request(ctl, 'status')
            if status['running'] and status['effective']:
                break
            time.sleep(.05)
        assert status['serviceVersion']==2 and status['effective']
        request(ctl, 'disable')
        request(ctl, 'stop')
        assert process.wait(timeout=2)==0
        assert not request(ctl, 'status')['preferred']
    finally:
        done.set()
        if process.poll() is None:
            process.terminate()
            process.wait()
    print('PASS: isolated theme ownership, rollback, D-Bus lifecycle and simulated Mutter acknowledgement')


if __name__ == '__main__':
    if len(sys.argv) == 1:
        isolated()
    else:
        exercise(Path(sys.argv[1]))
