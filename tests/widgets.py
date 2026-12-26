"""Only run through wayland.sh, inside the private headless compositor."""
import json
import os
from pathlib import Path

import dbus
import gi
gi.require_version('Gtk', '4.0')
from gi.repository import Gtk, GLib

assert os.environ['WAYLAND_DISPLAY'] == 'wayland-test'
assert os.environ['XDG_RUNTIME_DIR'] == os.environ['HOME']
bus = dbus.SessionBus()
name = 'org.gnome.Mutter.RemoteDesktop'
# Fail closed before opening any synthetic input session.
daemon = dbus.Interface(bus.get_object('org.freedesktop.DBus', '/org/freedesktop/DBus'),
                        'org.freedesktop.DBus')
if daemon.GetConnectionUnixProcessID(name) != int(os.environ['TEST_SHELL_PID']):
    raise RuntimeError('RemoteDesktop does not belong to the isolated Shell')
manager = dbus.Interface(bus.get_object(name, '/org/gnome/Mutter/RemoteDesktop'), name)
mouse = dbus.Interface(bus.get_object(name, manager.CreateSession()), name+'.Session')
mouse.Start()
ext = dbus.Interface(bus.get_object('org.gnome.Shell','/org/gnome/Shell'),
                     'org.gnome.Shell.Extensions')
uuid = 'osu-click@local'

def wait(ms):
    loop = GLib.MainLoop()
    GLib.timeout_add(ms, loop.quit)
    loop.run()

wait(1200)
Gtk.Settings.get_default().set_property('gtk-cursor-theme-name', 'OsuOutline')
window = Gtk.Window()
button = Gtk.Button(label='test')
button.set_margin_end(300)
window.set_child(button)
window.fullscreen()
window.present()
wait(700)
if not window.is_active():
    mouse.NotifyKeyboardKeysym(0xff1b, True)
    mouse.NotifyKeyboardKeysym(0xff1b, False)
    wait(800)

mouse.NotifyPointerMotionRelative(-2000., -2000.)
wait(200)
mouse.NotifyPointerMotionRelative(512., 384.)
wait(100)
mouse.NotifyPointerMotionRelative(-10., -10.)
wait(300)

assert window.is_active() and button.get_state_flags() & Gtk.StateFlags.PRELIGHT
events = []
gesture = Gtk.GestureClick()
gesture.set_button(0)
gesture.set_propagation_phase(Gtk.PropagationPhase.CAPTURE)
for name in ('pressed', 'released'):
    gesture.connect(name, lambda g, n, x, y, k=name: events.append((k, g.get_current_button())))
button.add_controller(gesture)
button.connect('clicked', lambda *_: events.append(('click',1)))

def click(ms=60, key=272):
    mouse.NotifyPointerButton(key, True)
    wait(ms)
    mouse.NotifyPointerButton(key, False)
    wait(65)

def run(enabled):
    events.clear()
    if enabled:
        assert ext.EnableExtension(uuid)
        wait(300)
        assert ext.GetExtensionInfo(uuid)['state'] == 1
    else:
        assert ext.GetExtensionInfo(uuid)['state'] != 1
    for _ in range(10):
        click()
    for _ in range(50):
        click(10)
    click(key=273)
    button.set_cursor_from_name('wait')
    wait(150)
    log = Path.home() / 'log'
    start = log.stat().st_size
    click(3000)
    if enabled:
        lines = log.read_bytes()[start:].decode().splitlines()
        frames = [int(line.split()[-1]) for line in lines if 'probe-frame ' in line]
        assert len(frames) > 2 and frames[-1] - frames[0] > 2800000
        gaps = sorted((b-a)/1000 for a,b in zip(frames, frames[1:]))
        print('Observed intervals ms (median/p95):', gaps[len(gaps)//2], gaps[int(.95*len(gaps))])
        print('Texture changes per second:', (len(frames)-1)*1e6/(frames[-1]-frames[0]))
    button.set_cursor_from_name('default')
    wait(600)
    print('RESULT', enabled, len(events), events.count(('click',1)))
    assert events.count(('click',1)) == 61
    assert events.count(('pressed', 3)) == events.count(('released', 3)) == 1
    assert events.count(('pressed', 1)) == events.count(('released', 1)) == 61
    if enabled:
        print('Press animations out of 62:', log.read_text().count('probe-press'))

    # Move off the button and change cursor while holding the mouse.
    mouse.NotifyPointerButton(272, True)
    wait(100)
    button.set_cursor_from_name('text')
    mouse.NotifyPointerMotionRelative(400., 0.)
    wait(1000)
    mouse.NotifyPointerButton(272, False)
    wait(100)
    assert events.count(('click', 1)) == 61
    mouse.NotifyPointerMotionRelative(-400., 0.)
    wait(200)
    other = Gtk.Window()
    item = Gtk.Button(label='second window')
    item.connect('clicked', lambda *_: events.append(('second', 1)))
    other.set_child(item)
    other.fullscreen()
    other.present()
    wait(650)
    click()
    assert events.count(('second', 1)) == 1
    menu = Gtk.MenuButton(label='Menu')
    menu.set_halign(Gtk.Align.CENTER)
    menu.set_valign(Gtk.Align.CENTER)
    menu.set_size_request(260, 150)
    popup = Gtk.Popover()
    popup.set_child(Gtk.Button(label='Action'))
    menu.set_popover(popup)
    other.set_child(menu)
    mouse.NotifyPointerMotionRelative(5., 5.)
    wait(250)
    click()
    wait(300)
    assert popup.get_visible()
    mouse.NotifyKeyboardKeysym(0xff1b, True)
    mouse.NotifyKeyboardKeysym(0xff1b, False)
    wait(300)
    assert not popup.get_visible()
    other.destroy()
    wait(500)
    click()
    assert events.count(('click', 1)) == 62
    return events.copy()

assert run(False) == run(True)
mouse.NotifyPointerButton(272, True)
for cursor in json.loads(Path('theme/source/states.json').read_text()):
    button.set_cursor_from_name(cursor)
    wait(65)
assert ext.DisableExtension(uuid)
wait(200)
mouse.NotifyPointerButton(272, False)
wait(200)
assert ext.EnableExtension(uuid)
wait(300)
click()
assert events.count(('click', 1)) == 64
mouse.Stop()
print('PASS: identical widget events, drag, window switch, disable and re-enable')
