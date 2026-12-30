"""Repository invariants, safe to run without desktop or build dependencies."""
from pathlib import Path
import json
import os
import re
import subprocess
import sys

from unittest.mock import patch

from build import BACKENDS, ROOT, session_matches, targets, version

os.chdir(ROOT)
langs = {'en', 'zh-CN', 'zh-TW', 'ja', 'ko'}
locales = Path('platforms/windows/locales')
terms = Path('licenses/Malsora-1.0')
assert {p.stem for p in locales.glob('*.json')} == langs
assert {p.stem for p in terms.glob('*.md')} == langs
keys = json.loads((locales/'en.json').read_text(encoding='utf8')).keys()
for tag in langs:
    messages = json.loads((locales/f'{tag}.json').read_text(encoding='utf8'))
    assert messages.keys() == keys and all(v.strip() for v in messages.values()), tag
    guide = Path(f'docs/{tag}/README.md').read_text(encoding='utf8')
    for token in ('osu!', 'ppy Pty Ltd', 'macOS', 'Malsora', 'GPL-2.0-or-later',
                  'CC BY-NC-SA 4.0', 'CC BY-NC 4.0', 'CC BY-SA 4.0', 'Codex',
                  'Kubuntu 24.04', 'Plasma 5.27', 'Plasma 6', 'KWin', 'X11', 'Xorg', 'install.sh sddm', 'install.sh gdm', 'XWayland',
                  'verify.sh', 'rollback.sh', 'scripts/check.py', f'{tag}.md'):
        assert token in guide, (tag,token)
    # The menu and settings use the shared locale catalog. A missing key
    # would otherwise surface as an untranslated identifier in AppKit.
    marker = messages['macExperimental']
    assert marker in messages['cursors'] and marker in messages['shrink'], tag
    for key in ('animationMode', 'automatic', 'native', 'image', 'highlight', 'animationActive',
                'animationOff', 'animationFailed', 'animationUnmatched', 'animationNeedsTheme',
                'animationWaiting', 'animationUnverified'):
        assert key in messages, (tag, key)
    assert all(marker in messages[key] for key in ('native', 'image')), tag
    assert messages['animationMode'] in guide and '90%' in guide, tag
    for key in ('home', 'themes', 'service', 'install', 'useTheme', 'restore', 'uninstall',
                'installed', 'absent', 'active', 'running', 'stopped', 'run', 'stop', 'restart',
                'appearance', 'light', 'dark', 'tryHere', 'patch', 'patchHint', 'compatible',
                'unsupported', 'macStop', 'confirm', 'cancel', 'refresh', 'sizePx', 'guide',
                'requiresService', 'managedOnly'):
        assert key in messages, (tag, key)
    assert 'scripts/build.py desktop' in guide, tag
    assert 'macOS' in messages['macThemeHint'], tag
    assert 'Ctrl+Alt+F3' in guide and '## macOS 13+' in guide, tag
    assert 'ppy Pty Ltd' in messages['notice']
    legal = (terms/f'{tag}.md').read_text(encoding='utf8')
    assert re.findall(r'^## (\d+)\.', legal, re.M) == list(map(str,range(1,19)))
    assert 'LicenseRef-Malsora-1.0' in legal and 'osu' not in legal.lower().split()
for name in ['CC-BY-NC-4.0','CC-BY-SA-4.0','CC-BY-NC-SA-4.0','GPL-2.0']:
    assert Path(f'licenses/third-party/{name}.txt').stat().st_size > 15000
for directory in ['docs','assets','platforms','licenses','theme']:
    for page in Path(directory).rglob('*.md'):
        for href in re.findall(r'\]\(([^)#]+)',page.read_text(encoding='utf8')):
            if '://' not in href:
                assert (page.parent/href).exists(), (page,href)
for page in Path('.').glob('*.md'):
    for href in re.findall(r'\]\(([^)#]+)',page.read_text(encoding='utf8')):
        assert '://' in href or Path(href).exists(), (page,href)
assert version('1.2.3') == '1.2.3'
for bad in ['v1.2.3','01.0.0','0.1','1.2.3-rc','65536.1.1','1.0.0\n']:
    try:
        version(bad)
    except ValueError:
        continue
    raise AssertionError(bad)
for session, desktop, expected in [
    ('wayland', 'ubuntu:GNOME', ['mutter']),
    ('wayland', 'KDE', ['kwin']),
    ('wayland', 'sway', []),
    ('x11', 'KDE', ['xorg']),
    ('x11', 'ubuntu:GNOME', ['xorg']),
    ('', '', ['mutter', 'kwin', 'xorg']),
]:
    with patch.dict(os.environ, XDG_SESSION_TYPE=session, XDG_CURRENT_DESKTOP=desktop):
        assert [kind for kind in ('mutter', 'kwin', 'xorg') if session_matches(kind)] == expected

assert targets() and len(targets()) == len(list(BACKENDS.glob('*/targets/*.json')))
for key, path in targets().items():
    t = json.loads(path.read_text())
    backend = path.parents[1]
    assert t['build_dep'] == ('xorg-server' if backend.name == 'xorg' else backend.name)
    if backend.name == 'xorg':
        assert t['experimental'] and list(t['requires']) == ['xserver-xorg-core']
        assert {'-Dxcsecurity=true', '-Dsuid_wrapper=false'} <= set(t['options'])
        assert t['requires']['xserver-xorg-core'].split(':')[-1] == Path(t['patches']).name
        # Explain the login-manager override before the first privilege prompt.
        installer = (backend/'scripts/install.sh').read_text()
        assert installer.index('Experimental Xorg') < installer.index('sudo ')
        for script in ('manage', 'launch', *t['scripts']):
            subprocess.check_call(['sh' if script == 'launch' else 'bash', '-n', backend/'scripts'/script])
    if backend.name == 'kwin':
        lib = {5: 'kwin-common', 6: 'libkwin6'}[t['abi']]
        assert t['requires'][lib] == t['requires']['kwin-wayland']
        assert t['unit'] == 'plasma-kwin_wayland.service'
    assert re.fullmatch('[a-z0-9.-]+', key)
    assert re.fullmatch('[0-9]{8}T[0-9]{6}Z',t['snapshot'])
    assert all(re.fullmatch('[0-9a-f]{64}',d) for d in t['sha256'].values())
    folder = backend/'patches'/t['patches']
    series = (folder/'series').read_text().splitlines()
    assert series and all((folder/item).is_file() for item in series)
    assert all((backend/'scripts'/item).is_file() for item in t['scripts'])
    assert not list(backend.rglob('meson.build'))
assert subprocess.run([sys.executable,'scripts/build.py','linux','--target','unsupported'],
                      capture_output=True).stderr.startswith(b'No unique exact match')
for include_experimental in (False, True):
    args = ['--test-matrix'] if include_experimental else []
    output = subprocess.check_output([sys.executable, 'scripts/release.py', *args],
                                     env=dict(os.environ, TITLE='1.2.3', TAG='v1.2.3'), text=True)
    matrix = json.loads(output.split('matrix=')[1])['include']
    assert {row['target'] for row in matrix} == {
        key for key, path in targets().items()
        if include_experimental or not json.loads(path.read_text()).get('experimental')
    }
subprocess.check_call([sys.executable, 'tests/build_only.py'])
print('PASS: five languages, notices, links, versions and compositor recipes')
