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


def wait(ms):
    loop = GLib.MainLoop()
    GLib.timeout_add(ms, loop.quit)
    loop.run()

wait(1200)
Gtk.Settings.get_default().set_property('gtk-cursor-theme-name', 'Mochira')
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

def run():
    events.clear()
    for _ in range(10):
        click()
    for _ in range(50):
        click(10)
    click(key=273)
    button.set_cursor_from_name('wait')
    wait(150)
    click(3000)
    button.set_cursor_from_name('default')
    wait(600)
    print('RESULT', bool(os.environ.get('NATIVE')), len(events), events.count(('click',1)))
    assert events.count(('click',1)) == 61
    assert events.count(('pressed', 3)) == events.count(('released', 3)) == 1
    assert events.count(('pressed', 1)) == events.count(('released', 1)) == 61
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
    # Avoid stacking two fullscreen windows on XWayland. Shell may
    # otherwise keep the original on top despite the new presentation.
    # Keep the first window mapped elsewhere so closing the second
    # exercises the usual focus restoration path.
    unmap_first = os.environ['GDK_BACKEND'] == 'x11' and Gtk.get_minor_version() == 14
    if unmap_first:
        window.set_visible(False)
    other.set_child(item)
    other.fullscreen()
    other.present()
    wait(650)
    mouse.NotifyPointerMotionRelative(4., 0.)
    for _ in range(60):
        if other.is_active() and item.get_state_flags() & Gtk.StateFlags.PRELIGHT:
            break
        wait(50)
    assert other.is_active() and item.get_state_flags() & Gtk.StateFlags.PRELIGHT, (
        other.is_active(), item.get_state_flags(), item.get_width(), item.get_height())
    click()
    # Delivery through Xwayland and the GTK main loop is asynchronous.
    # Wait for the original click, without sending a retry.
    for _ in range(40):
        if ('second', 1) in events:
            break
        wait(50)
    assert events.count(('second', 1)) == 1
    menu = Gtk.MenuButton(label='Menu')
    menu.set_halign(Gtk.Align.CENTER)
    menu.set_valign(Gtk.Align.CENTER)
    menu.set_size_request(260, 150)
    popup = Gtk.Popover()
    popup.set_child(Gtk.Button(label='Action'))
    menu.set_popover(popup)
    other.set_child(menu)
    # GTK 4.14 needs a fresh crossing after the replacement widget is allocated.
    for _ in range(40):
        if menu.get_mapped() and menu.get_width() > 0:
            break
        wait(50)
    assert menu.get_width() > 0
    mouse.NotifyPointerMotionRelative(200., 0.)
    wait(150)
    mouse.NotifyPointerMotionRelative(-195., 5.)
    wait(250)
    click()
    wait(300)
    assert popup.get_visible()
    mouse.NotifyKeyboardKeysym(0xff1b, True)
    mouse.NotifyKeyboardKeysym(0xff1b, False)
    wait(300)
    assert not popup.get_visible()
    other.destroy()
    if unmap_first:
        window.present()
    wait(650)
    mouse.NotifyPointerMotionRelative(-4., 0.)
    for _ in range(60):
        if window.is_active() and button.get_state_flags() & Gtk.StateFlags.PRELIGHT:
            break
        wait(50)
    assert window.is_active() and button.get_state_flags() & Gtk.StateFlags.PRELIGHT
    click()
    for _ in range(40):
        if events.count(('click', 1)) >= 62:
            break
        wait(50)
    assert events.count(('click', 1)) == 62
    return events.copy()

if os.environ.get('NATIVE'):
    from PIL import Image, ImageChops
    assert ext.EnableExtension('capture@local')
    wait(400)
    home = Path.home()

    def capture():
        (home/'capture').touch()
        for _ in range(100):
            wait(50)
            if (home/'ready').exists():
                (home/'ready').unlink()
                return Image.open(home/'frame.png').convert('RGB')
        raise TimeoutError('capture probe')

    button.set_child(None)
    button.set_cursor_from_name('default')
    wait(300)
    for theme_name in ('Adwaita', 'Adwaita-dark'):
        Gtk.Settings.get_default().set_property('gtk-theme-name', theme_name)
        events.clear()
        wait(500)
        before = capture()
        mouse.NotifyPointerButton(272, True)
        wait(1100)
        down = capture()
        mouse.NotifyPointerButton(272, False)
        wait(800)
        after = capture()
        # Compare against a blank patch of the same button in each state.
        def bounds(frame):
            area = frame.crop((470, 342, 546, 418))
            bg = Image.new('RGB', area.size, area.getpixel((0, 0)))
            return ImageChops.difference(area, bg).convert('L').point(
                lambda v: 255 if v > 18 else 0).getbbox()

        boxes = [bounds(f) for f in (before, down, after)]
        print('Native bounds:', boxes)
        for name, frame in zip(('before','down','after'), (before, down, after)):
            frame.crop((470,342,546,418)).save(Path('dist') / (theme_name+'-'+name+'.png'))
        a, b, c = boxes
        assert a and b and a == c and b[3]-b[1] < a[3]-a[1]
        assert abs(a[0]-b[0]) <= 1 and abs(a[1]-b[1]) <= 1
        pixels = iter(down.crop((470, 342, 546, 418)).tobytes())
        pink = sum(r > g + 48 and b > g + 15 for r, g, b in zip(pixels, pixels, pixels))
        assert pink > 30, pink
        assert events.count(('click', 1)) == 1
    assert ext.DisableExtension('capture@local')
    report = Path('dist') / 'native-events.json'
    report.write_text(json.dumps(run()))
    mouse.Stop()
    print('PASS: native shrink and recovery, repeatable GTK events')
    raise SystemExit

# Compare the ordered widget trace as well as the totals. A missing
# release and a later extra release can otherwise cancel each other out.
if os.environ.get('BASELINE'):
    assert json.dumps(run()) == Path('dist/native-events.json').read_text()
    print('PASS: native and stock widget events match')
    mouse.Stop()
    raise SystemExit

print('Stock events:', len(run()))
mouse.Stop()
