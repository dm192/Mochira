#!/usr/bin/python3
"""One unprivileged controller per session bus. Never launch a compositor."""
import json
import shutil
import os
from pathlib import Path
import subprocess as sp
import time
from gi.repository import Gio, GLib

NAME = 'io.github.dm192.Mochira'
PATH = '/io/github/dm192/Mochira/Feedback'
API = NAME + '.Feedback1'
XML = f"""<node><interface name="{API}">
<method name="GetCapabilities"><arg type="a{{sv}}" direction="out"/></method>
<method name="GetStatus"><arg type="a{{sv}}" direction="out"/></method>
<method name="SetEnabled"><arg type="b" direction="in"/><arg type="b" direction="out"/></method>
<method name="Quit"/>
<signal name="StatusChanged"><arg type="a{{sv}}"/></signal>
</interface></node>"""
BASE = Path(__file__).resolve().parent
CONFIG = Path(GLib.get_user_config_dir())
RUNTIME = Path(GLib.get_user_runtime_dir())
XHELPER = Path('/usr/lib/mochira-xorg/session')


def desktop():
    if os.getenv('XDG_SESSION_TYPE') == 'x11':
        return 'xorg'
    if os.getenv('XDG_SESSION_TYPE') == 'wayland':
        names = os.getenv('XDG_CURRENT_DESKTOP', '').lower().split(':')
        if 'gnome' in names:
            return 'mutter'
        if 'kde' in names:
            return 'kwin'
    return 'unsupported'


backend = desktop()
flag = CONFIG / {'mutter': 'osu-outline/native-click.off', 'kwin': 'mochira-kwin/feedback.off',
                 'xorg': 'mochira/xorg.off'}.get(backend, 'mochira/unsupported')


def compatible():
    # Same exact dependency set as the build dispatcher, even after an upgrade.
    if not shutil.which('dpkg-query'):
        return False
    for target in json.loads((BASE / 'targets.json').read_text()).get(backend, []):
        if os.uname().machine != 'x86_64':
            continue
        for package, version in target.items():
            result = sp.run(['dpkg-query', '-W', '-f=${db:Status-Status} ${Version}', package],
                            capture_output=True, text=True, timeout=2)
            if result.stdout != 'installed ' + version:
                break
        else:
            return True
    return False


def live(bus):
    # The compositor publishes the effective state under its own PID. An
    # installed library or an old login's marker alone is not an acknowledgement.
    if backend == 'xorg' and XHELPER.is_file():
        code = sp.run([XHELPER, '--probe'], timeout=1).returncode
        return {0: True, 3: False}.get(code)
    if backend not in ('kwin', 'mutter'):
        return None
    name = 'org.kde.KWin' if backend == 'kwin' else 'org.gnome.Shell'
    try:
        pid, = bus.call_sync('org.freedesktop.DBus', '/org/freedesktop/DBus',
                             'org.freedesktop.DBus', 'GetConnectionUnixProcessID',
                             GLib.Variant('(s)', (name,)), GLib.VariantType('(u)'),
                             Gio.DBusCallFlags.NONE, 500, None).unpack()
        path = RUNTIME / f'mochira-{backend}-{pid}'
        # /proc starttime is measured from boot. Reject stale PID reuse.
        fields = Path(f'/proc/{pid}/stat').read_text().rsplit(')', 1)[1].split()
        age = time.clock_gettime(time.CLOCK_BOOTTIME) - int(fields[19]) / os.sysconf('SC_CLK_TCK')
        if path.stat().st_mtime < time.time() - age - 1:
            return None
        return {'0': False, '1': True}.get(path.read_text())
    except (OSError, GLib.Error):
        return None


def status(bus):
    enabled = live(bus)
    installed = {'kwin': '/usr/lib/mochira-kwin/kwin_wayland',
                 'mutter': '/usr/lib/mochira', 'xorg': XHELPER}.get(backend)
    return dict(protocol=1, serviceVersion=2, backend=backend, running=True, compatible=compatible(),
                effective=bool(enabled), preferred=bool(enabled) or resume.exists(),
                profile="MOT1" if profile.is_file() else "classic",
                installedPatch=bool(installed and Path(installed).exists()),
                loaded=enabled is not None, enabled=bool(enabled))


def change(bus, enabled):
    if live(bus) is None or (enabled and not compatible()):
        raise ValueError('Patch unavailable or incompatible')
    flag.parent.mkdir(parents=True, exist_ok=True)
    old = flag.exists()

    def persist(off):
        if off:
            if not flag.exists():
                flag.open('xb').close()
        else:
            flag.unlink(missing_ok=True)

    persist(not enabled)
    try:
        if backend == 'xorg' and live(bus) != enabled:
            if enabled:
                sp.Popen([XHELPER], start_new_session=True, stdout=sp.DEVNULL, stderr=sp.DEVNULL)
            else:
                sp.run([XHELPER, '--stop'], check=True, timeout=1)
        for _ in range(30):
            if live(bus) == enabled:
                return
            time.sleep(.025)
        raise ValueError('Backend did not acknowledge change')
    except Exception:
        persist(old)
        raise

MOTION = NAME + '.Feedback2'
MOTION_XML = f"""<node><interface name="{MOTION}">
<method name="GetProfile"><arg type="ay" direction="out"/></method>
<method name="SetProfile"><arg type="ay" direction="in"/></method>
<method name="ResetProfile"/>
</interface></node>"""
profile = flag.parent / 'profile.bin'
# Keep a per-backend intent separate from the compositor's effective off flag.
# A stopped controller must not accidentally undo an explicit user disable.
resume = CONFIG / 'mochira' / ('resume-' + backend)


def suspend(bus):
    if live(bus) is not True:
        return
    resume.parent.mkdir(parents=True, exist_ok=True)
    resume.touch(mode=0o600)
    try:
        change(bus, False)
    except Exception:
        resume.unlink(missing_ok=True)
        raise


def restore(bus):
    if not resume.exists():
        return False
    if live(bus) is None or not compatible():
        return True  # The compositor may start after the login service.
    try:
        change(bus, True)
        resume.unlink(missing_ok=True)
    except (OSError, ValueError, sp.SubprocessError, GLib.Error):
        return True
    return False


def get_profile():
    return profile.read_bytes() if profile.is_file() else b''


def set_profile(bus, data):
    import tempfile
    if data and (len(data) != 3952 or not data.startswith(b'MOT1')):
        raise ValueError('Expected MOT1 profile')
    if live(bus) is None or not compatible():
        raise ValueError('Patch unavailable')
    old = get_profile()

    def persist(value):
        if value:
            with tempfile.NamedTemporaryFile(dir=profile.parent, delete=False) as f:
                f.write(value)
            os.replace(f.name, profile)
        else:
            profile.unlink(missing_ok=True)

    profile.parent.mkdir(parents=True, exist_ok=True)
    persist(data)
    try:
        if backend == 'xorg':
            sp.run([XHELPER, '--profile'], check=True, timeout=1)
            return
        name = 'org.kde.KWin' if backend == 'kwin' else 'org.gnome.Shell'
        pid, = bus.call_sync('org.freedesktop.DBus', '/org/freedesktop/DBus',
                             'org.freedesktop.DBus', 'GetConnectionUnixProcessID',
                             GLib.Variant('(s)', (name,)), GLib.VariantType('(u)'),
                             Gio.DBusCallFlags.NONE, 500, None).unpack()
        receipt = RUNTIME / f'mochira-{backend}-{pid}.motion'
        for _ in range(30):
            if receipt.is_file() and receipt.read_bytes() == data:
                return
            time.sleep(.025)
        raise ValueError('Feedback2 unavailable')
    except Exception:
        persist(old)
        raise
