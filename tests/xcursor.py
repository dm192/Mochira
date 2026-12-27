"""Check the X11 theme through libXcursor on an isolated display."""
import ctypes as c
import os

class Images(c.Structure):
    _fields_ = [('count', c.c_int), ('frames', c.c_void_p), ('name', c.c_char_p)]


x = c.CDLL('libX11.so.6')
xc = c.CDLL('libXcursor.so.1')
x.XOpenDisplay.restype = c.c_void_p
display = c.c_void_p(x.XOpenDisplay(None))
assert display.value and os.environ['XCURSOR_THEME'] == 'Mochira'
xc.XcursorLibraryLoadCursor.restype = c.c_ulong
xc.XcursorLibraryLoadImages.restype = c.POINTER(Images)
xc.XcursorGetTheme.restype = c.c_char_p
assert xc.XcursorGetTheme(display) == b'Mochira'
for name in (b'default', b'text', b'wait', b'progress'):
    images = xc.XcursorLibraryLoadImages(name, b'Mochira', 24)
    assert images and images.contents.count == (48 if name in (b'wait', b'progress') else 1)
    xc.XcursorImagesDestroy(images)
    cursor = xc.XcursorLibraryLoadCursor(display, name)
    assert cursor, name
    x.XFreeCursor(display, c.c_ulong(cursor))
x.XCloseDisplay(display)
print('PASS: X11 cursor loading')
