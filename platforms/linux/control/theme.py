#!/usr/bin/python3
"""User-only Xcursor installation. Never remove unowned or customized files."""
import fcntl
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

HOME = Path.home()
BASE = Path(__file__).resolve().parent
CONFIG = Path(os.environ.get('XDG_CONFIG_HOME') or HOME / '.config')
ROOT = CONFIG / 'mochira'
TARGET = Path(os.environ.get('XDG_DATA_HOME') or HOME / '.local/share') / 'icons/Mochira'
ENTRY = CONFIG / 'autostart/mochira-controller.desktop'
DESKTOP = os.getenv('XDG_CURRENT_DESKTOP', '').lower().split(':')
KDE = 'kde' in DESKTOP
PLASMA = '6' if os.getenv('KDE_SESSION_VERSION') == '6' else '5'
BACKUP = ROOT / ('kde.json' if KDE else 'gnome.json')
SIZES = [16, 20, 24, 28, 32, 36, 40, 48, 56, 64, 72, 96]


def run(*args):
    return subprocess.check_output(args, text=True, timeout=5).strip()


def current():
    if KDE and shutil.which('kreadconfig' + PLASMA):
        def read(key, fallback):
            return run('kreadconfig' + PLASMA, '--file', 'kcminputrc', '--group', 'Mouse',
                       '--key', key, '--default', fallback)
        return [read('cursorTheme', 'breeze_cursors'), int(read('cursorSize', '24'))]
    if 'gnome' in DESKTOP:
        from gi.repository import Gio
        schema = 'org.gnome.desktop.interface'
        if Gio.SettingsSchemaSource.get_default().lookup(schema, True):
            settings = Gio.Settings.new(schema)
            return [settings.get_string('cursor-theme'), settings.get_int('cursor-size')]
    return None


def select(name, size):
    if KDE:
        # Plasma's tool notifies the running workspace as well as updating KConfig.
        run('plasma-apply-cursortheme', '--size', str(size), name)
    else:
        from gi.repository import Gio
        settings = Gio.Settings.new('org.gnome.desktop.interface')
        settings.delay()
        if not (settings.set_string('cursor-theme', name) and settings.set_int('cursor-size', size)):
            raise ValueError('Desktop policy prevents changing the cursor')
        settings.apply()
        Gio.Settings.sync()
    if current() != [name, size]:
        raise ValueError('Desktop did not confirm the new settings')


def contents(folder):
    result = {}
    for path in folder.rglob('*'):
        rel = str(path.relative_to(folder))
        if path.is_symlink():
            result[rel] = 'link:' + os.readlink(path)
        elif path.is_file():
            result[rel] = hashlib.sha256(path.read_bytes()).hexdigest()
    return result


def save(path, state):
    with tempfile.NamedTemporaryFile(dir=path.parent, mode='w', delete=False) as out:
        json.dump(state, out)
    os.replace(out.name, path)


def execute(op, size=24):
    live = current()
    installed = (TARGET / 'index.theme').is_file()
    manifest = ROOT / 'installed.json'
    owned = manifest.is_file() and not TARGET.is_symlink()
    active = bool(live and live[0] == 'Mochira')
    backup = json.loads(BACKUP.read_text()) if BACKUP.is_file() else None
    if op == 'theme':
        return dict(installed=installed, active=active, managed=owned,
                    canApply=bool(live and (not KDE or shutil.which('plasma-apply-cursortheme'))),
                    size=live[1] if live else 24, sizes=SIZES, current=live[0] if live else '',
                    auto=ENTRY.is_file(), canRestore=bool(backup and live == backup['applied']))
    if op in ('autoOn', 'autoOff'):
        if ENTRY.is_symlink() or (ENTRY.exists() and 'X-Mochira-Controller=true' not in ENTRY.read_text()):
            raise ValueError('Existing autostart entry')
        if op == 'autoOn':
            ENTRY.parent.mkdir(parents=True, exist_ok=True)
            exe = str(BASE / 'mochirad')
            if any(c in exe for c in '"\n$%`\\'):
                raise ValueError('Unsupported autostart path')
            ENTRY.write_text(f'[Desktop Entry]\nType=Application\nName=Mochira\nExec="{exe}"\nX-Mochira-Controller=true\n')
        else:
            ENTRY.unlink(missing_ok=True)
    elif op == 'install':
        if TARGET.exists() or TARGET.is_symlink():
            raise ValueError('Existing theme directory')
        TARGET.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=TARGET.parent) as folder:
            stage = Path(folder) / 'Mochira'
            shutil.copytree(BASE / 'Mochira', stage, symlinks=True)
            save(manifest, contents(stage))
            stage.rename(TARGET)
    elif op == 'uninstall':
        if not owned or not live or active or contents(TARGET) != json.loads(manifest.read_text()):
            raise ValueError('Switch themes first. Only unchanged managed themes can be removed.')
        shutil.rmtree(TARGET)
        manifest.unlink()
    elif op in ('apply', 'restore'):
        if not live or not installed or size not in SIZES:
            raise ValueError('Unsupported theme or desktop')
        if op == 'restore':
            if not backup or live != backup['applied']:
                raise ValueError('Settings changed externally')
            select(*backup['before'])
            BACKUP.unlink()
        else:
            target = ['Mochira', size]
            before = backup['before'] if backup and live == backup['applied'] else live
            save(BACKUP, dict(before=before, applied=target))
            try:
                select(*target)
            except Exception:
                if current() == target:
                    select(*live)
                if backup:
                    save(BACKUP, backup)
                else:
                    BACKUP.unlink()
                raise
    else:
        raise ValueError('Unsupported command')
    return True


if __name__ == '__main__':
    ROOT.mkdir(mode=0o700, parents=True, exist_ok=True)
    with (ROOT / 'theme.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        print(json.dumps(execute(sys.argv[1], *map(int, sys.argv[2:]))))
