"""Drive a private X server or nested KWin output. Compare delivered GTK and Qt events."""
import json
import os
from pathlib import Path
import subprocess

import gi
gi.require_version('Gtk', '4.0')
from gi.repository import GLib, Gtk
from PIL import Image, ImageChops, ImageGrab

home = Path.home()
assert home == Path(os.environ['XDG_RUNTIME_DIR'])
server = os.environ.get('X_TEST_SERVER')
outer = dict(os.environ)
if 'OUTER_DISPLAY' in outer:
    outer.update(DISPLAY=outer['OUTER_DISPLAY'], XAUTHORITY=outer['OUTER_AUTH'])
assert 'xvfb-run.' in outer['XAUTHORITY']
if server:
    assert server in ('Xvfb', 'Xorg') and os.environ['XDG_SESSION_TYPE'] == 'x11'
    assert (home/'bin/Xvfb').is_symlink()
else:
    assert os.environ['WAYLAND_DISPLAY'] == 'wayland-test' and (home/'wayland-test').is_socket()
scale = float(os.environ['TEST_SCALE'])
events = []


def send(*args):
    if args[0] == 'mousemove':
        args = ('mousemove', round(args[1]*scale), round(args[2]*scale))
    # Each invocation opens a new X connection. Fence the request with a
    # synchronous query on that connection before issuing the next event.
    subprocess.run(['xdotool', *map(str, args), 'getmouselocation'],
                   check=True, env=outer, stdout=subprocess.DEVNULL)


def wait(ms):
    loop = GLib.MainLoop()
    GLib.timeout_add(ms, loop.quit)
    loop.run()


def click(ms=60, key=1):
    send('mousedown', key)
    wait(ms)
    send('mouseup', key)
    wait(65)


def bounds(name):
    crop = tuple(round(v*scale) for v in (480, 352, 556, 428))
    if server == 'Xvfb':
        # XGetImage deliberately excludes the sprite. Read Xvfb's actual XWD framebuffer.
        import struct
        data = (home/'Xvfb_screen0').read_bytes()
        header = struct.unpack_from('>25I', data)
        assert header[4:6] == (1024, 768) and header[11] == 32
        offset = header[0] + 12 * header[19]
        image = Image.frombytes('RGB', (1024, 768), data[offset:], 'raw', 'BGRX', header[12])
    else:
        from unittest.mock import patch
        with patch.dict(os.environ, XAUTHORITY=outer['XAUTHORITY']):
            image = ImageGrab.grab(xdisplay=outer['DISPLAY'])
    frame = image.crop(crop).convert('RGB')
    frame.save('dist/' + (server or 'kwin') + '-' + name + '.png')
    blank = Image.new('RGB', frame.size, frame.getpixel((0, 0)))
    box = ImageChops.difference(frame, blank).convert('L').point(lambda v: 255 if v > 18 else 0).getbbox()
    pink = sum(r > g + 48 and b > g + 15 for r, g, b in frame.getdata())
    print(name, box, pink)
    assert box and (pink > 30 if name in ('down', 'held') else pink == 0)
    return box


Gtk.Settings.get_default().set_property('gtk-cursor-theme-name', 'Mochira')
if scale > 1:
    Gtk.Settings.get_default().set_property('gtk-theme-name', 'Adwaita-dark')
window = Gtk.Window()
button = Gtk.Button()
button.set_cursor_from_name('default')
button.set_margin_end(300)
window.set_child(button)
gesture = Gtk.GestureClick()
gesture.set_button(0)
gesture.set_propagation_phase(Gtk.PropagationPhase.CAPTURE)
for name in ('pressed', 'released'):
    gesture.connect(name, lambda g, n, x, y, k=name: events.append((k, g.get_current_button())))
button.add_controller(gesture)
button.connect('clicked', lambda *_: events.append(('click', 1)))
window.fullscreen()
window.present()
wait(1200)
send('mousemove', 490, 370)
wait(100)
send('mousemove', 512, 384)
wait(500)
assert button.get_state_flags() & Gtk.StateFlags.PRELIGHT
native = os.environ['MODE'] == 'native' and server != 'Xorg'
if native:
    before = bounds('before')
send('mousedown', 1)
wait(3000)
if native:
    down = bounds('down')
    assert down[3] - down[1] < before[3] - before[1]
    assert all(abs(x-y) <= 1 for x, y in zip(before[:2], down[:2]))
send('mouseup', 1)
wait(800)
if native:
    assert bounds('after') == before
for _ in range(10):
    click()
for _ in range(50):
    click(10)
click(key=3)
send('mousedown', 1)
wait(100)
button.set_cursor_from_name('text')
send('mousemove', 900, 384)
wait(300)
send('mouseup', 1)
wait(200)
print('GTK:', len(events), events.count(('click', 1)))
# The drag leaves the button before release. It contributes a press
# and release to the gesture log but no extra button activation.
assert events.count(('click', 1)) == 61
assert events.count(('pressed', 1)) == events.count(('released', 1)) == 62
assert events.count(('pressed', 3)) == events.count(('released', 3)) == 1
# Releasing one button must not end a two-button hold.
button.set_cursor_from_name('default')
send('mousemove', 512, 384)
wait(800)
send('mousedown', 1)
wait(200)
send('mousedown', 3)
wait(800)
send('mouseup', 1)
wait(650)
if native:
    assert bounds('held') == down
send('mouseup', 3)
wait(850)
if native:
    assert bounds('restored') == before

# Click a second fullscreen client and open its menu before closing it.
other = Gtk.Window()
menu = Gtk.MenuButton()
menu.set_halign(Gtk.Align.CENTER)
menu.set_valign(Gtk.Align.CENTER)
menu.set_size_request(260, 150)
popup = Gtk.Popover()
popup.set_child(Gtk.Button(label='Action'))
menu.set_popover(popup)
other.set_child(menu)
other.fullscreen()
other.present()
wait(850)
send('mousemove', 250, 384)
wait(150)
send('mousemove', 512, 384)
wait(250)
click()
wait(350)
assert popup.get_visible()
send('key', 'Escape')
wait(350)
assert not popup.get_visible()
other.destroy()
wait(450)
previous = events.count(('click', 1))
click()
assert events.count(('click', 1)) == previous + 1
window.destroy()
wait(300)

if os.environ['ABI'] == '5':
    from PyQt5.QtWidgets import QApplication, QPushButton
    from PyQt5.QtTest import QTest
else:
    from PyQt6.QtWidgets import QApplication, QPushButton
    from PyQt6.QtTest import QTest

app = QApplication([])
wait = QTest.qWait
qt = QPushButton('Qt')
qt.clicked.connect(lambda: events.append(('qt', 1)))
qt.showFullScreen()
wait(900)
send('mousemove', 512, 384)
wait(200)
for _ in range(10):
    click(20)
assert events.count(('qt', 1)) == 10
(home/'events').write_text(json.dumps(events))
print('PASS: GTK and Qt widget delivery')
