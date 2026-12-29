#!/usr/bin/env python3
"""Build the native Xcursor theme and a visual catalog. Requires Pillow and Inkscape or librsvg."""
import base64, ctypes, ctypes.util, io, json, math, os, pathlib, shutil, struct, subprocess, tempfile
from functools import partial
from PIL import Image, ImageDraw, ImageFont
P = pathlib.Path(__file__).resolve().parent
ROOT = P.parents[1]
THEME = ROOT / "dist/Mochira"
BUILD = ROOT / "build"
SIZES = (16, 20, 24, 28, 32, 36, 40, 48, 56, 64, 72, 96)
SCALE = 8
C = SCALE * 24
# The upstream sprite uses opaque white over half-transparent black.
WHITE, INK, PINK = '#ffffff', '#000000', '#ff86bf'
PERIOD_MS = 792
FRAME_COUNT = 48
ANGLES = tuple(i * 360 / FRAME_COUNT for i in range(FRAME_COUNT))

def delays(unit=1, count=FRAME_COUNT):
    # Round cumulative time, so quantization never accumulates across a turn.
    boundaries = [round(i * PERIOD_MS / (count * unit)) for i in range(count+1)]
    return [unit * (b-a) for a,b in zip(boundaries,boundaries[1:])]

DELAYS = delays()
# Keep the shadow behind the complete path, including crossings.
def line(d, colour=WHITE, width=1.55):
    return (f'<path d="{d}" fill="none" stroke="{INK}" stroke-opacity=".39" '
            f'stroke-width="{width+1.55}" stroke-linecap="round" stroke-linejoin="round"/>'
            f'<path d="{d}" fill="none" stroke="{colour}" stroke-width="{width}" '
            'stroke-linecap="round" stroke-linejoin="round"/>')


def fill(d, colour=INK, opacity=.5):
    return (f'<path d="{d}" fill="{colour}" fill-opacity="{opacity}" stroke="{INK}" '
            'stroke-opacity=".24" stroke-width="2.7" stroke-linejoin="round"/>'
            f'<path d="{d}" fill="none" stroke="{WHITE}" stroke-width="1.55" '
            'stroke-linecap="round" stroke-linejoin="round"/>')


def ring(x, y, r):
    return f'M{x+r} {y}a{r} {r} 0 1 0 {-2*r} 0a{r} {r} 0 1 0 {2*r} 0Z'


def circ(x, y, r):
    return line(ring(x, y, r))


def rot(s, a, x=12, y=12):
    return f'<g transform="rotate({a} {x} {y})">{s}</g>'


def dot(x, y, r=.75, c=PINK):
    return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{c}"/>'


def badge(mark):
    # Local origin at the centre. The dark disc provides contrast on its
    # own, so marks need no black stroke that could overlap the white rim.
    return ('<g transform="translate(17.25 17.25)">'
            '<circle r="4.4" fill="#140e1b" fill-opacity=".88" stroke="#000" '
            'stroke-opacity=".39" stroke-width="2.9"/>'
            f'<circle r="4.4" fill="none" stroke="{WHITE}" stroke-width="1.4"/>'
            f'<path d="{mark}" fill="none" stroke="{PINK}" stroke-width="1.18" '
            'stroke-linecap="round" stroke-linejoin="round"/></g>')


def svgimg(im,x,y,w,h):
    tmp=io.BytesIO(); im.save(tmp,format='PNG')
    return f'<image x="{x}" y="{y}" width="{w}" height="{h}" href="data:image/png;base64,{base64.b64encode(tmp.getvalue()).decode()}"/>'
osu = Image.open(ROOT/'assets/upstream/osu-menu-cursor.png').convert('RGBA')
osu = osu.crop(osu.getbbox())
arrow = svgimg(osu, 1, 1, 22*osu.width/osu.height, 22)
short_arrow = svgimg(osu, 1, 1, 17.5*osu.width/osu.height, 17.5)
POINTER = (2.5,1.7)
SHORT = (2.3,1.6)
shapes = {}
groups = {}
# All exporters use the same 24-unit design grid. Keep the hotspot in that
# grid until each format rounds to its own pixel or point size.
def add(group,key,label,art,hot=(12,12)):
    groups.setdefault(group,[]).append(key)
    shapes[key] = (label, art if isinstance(art,list) else [art], hot)
B='01  Everyday'
R='02  Resize'
D='03  Drag & feedback'
T='04  Precision'
S='05  Scroll'
add(B,'default','Default',arrow,POINTER)
# A centreline that doubles back at a knuckle leaves a cusp on the
# outside of the stroke. Draw the two boundaries independently: shallow
# saddles on the outside, deeper, rounded finger divisions on the inside.
def outline(outer, holes, colour='none', opacity=.5):
    d = outer + holes
    return (f'<path d="{outer}" fill="{colour}" fill-opacity="{opacity}"/>'
            f'<path d="{d}" fill="none" '
            'stroke="#000" stroke-opacity=".34" stroke-width="1.3" '
            'stroke-linejoin="round"/>'
            f'<path d="{d}" fill="{WHITE}" fill-rule="evenodd"/>')


# The fingertip covers the existing click point (9.1, 3.3). Bring the
# thumb and curled knuckles up towards it to shorten the exposed index.
hand = outline(
    'M6.68 9.2V5.48C6.68 2.26 11.52 2.26 11.52 5.48V6.87'
    'C11.52 7.38 11.77 7.4 12.23 7.33'
    'C13.64 7.12 13.81 8.38 14.77 8.1'
    'C16.46 7.61 16.89 9.37 17.9 9.03'
    'C19.64 8.44 21.1 9.84 21.1 11.6V14'
    'C21.1 19 18.5 22 14.1 22Q10.5 22 7.95 19.1L3.2 13.7'
    'C1.46 11.72 3.74 8.57 6.04 9.77Q6.68 10.1 6.68 9.2Z',
    'M8.2 11.85V5.48C8.2 4.26 10 4.26 10 5.48V9.43'
    'C10 10.65 11.44 10.65 11.56 9.67C11.71 8.47 13.4 8.54 13.4 9.79V10.25'
    'C13.4 11.5 14.87 11.5 14.97 10.46C15.09 9.24 16.6 9.42 16.6 10.65V11.36'
    'C16.6 12.56 18 12.56 18.12 11.5C18.25 10.37 19.55 10.49 19.55 11.6V14'
    'C19.55 18 17.65 20.45 14.1 20.45Q11.2 20.45 9.11 18.08L4.36 12.68'
    'C3.55 11.76 4.81 10.51 5.75 11.46L6.66 12.38Q8.2 13.94 8.2 11.85Z', INK)
add(B, 'pointer', 'Link', hand, (9.1, 3.3))

# The two shoulders merge in a shallow rounded valley instead of a
# sharp notch where three strokes meet.
beam = outline(
    'M7.4 3.825H9C11 3.825 11.15 4.8 12 4.8S13 3.825 15 3.825H16.6'
    'a.775 .775 0 0 1 0 1.55H15Q12.775 5.375 12.775 7.6V16.4'
    'Q12.775 18.625 15 18.625H16.6a.775 .775 0 0 1 0 1.55H15'
    'C13 20.175 12.85 19.2 12 19.2S11 20.175 9 20.175H7.4'
    'a.775 .775 0 0 1 0-1.55H9Q11.225 18.625 11.225 16.4V7.6'
    'Q11.225 5.375 9 5.375H7.4a.775 .775 0 0 1 0-1.55Z', '')
add(B, 'text', 'Text', beam)
add(B, 'vertical-text', 'Vertical text', rot(beam, 90))
add(B, 'help', 'Help', short_arrow + badge(
    'M-1.4-1.4C-1.2-2.8 1.4-2.8 1.4-1.3C1.4-.3 0-.35 0 .55M0 2.3h.01'), SHORT)
add(B, 'context-menu', 'Context menu', short_arrow + badge(
    'M-1.85-1.85H1.85M-1.85 0H1.85M-1.85 1.85H1.85'), SHORT)


def loader(x, y, r, angle):
    # The unbroken track stays fixed. The leading dot and arc share a pivot.
    track = (f'<circle cx="{x}" cy="{y}" r="{r}" fill="none" stroke="#9386a8" '
             'stroke-opacity=".70" stroke-width="1.15"/>')
    arc = line(f'M{x} {y-r}a{r} {r} 0 1 1 {-r} {r}', WHITE, 1.45)
    return track + rot(arc + dot(x, y-r, 1.05), angle, x, y)


add(B, 'progress', 'Working', [short_arrow + loader(17.5, 17.5, 3.75, a) for a in ANGLES], SHORT)
add(B, 'wait', 'Wait', [loader(12, 12, 7.2, a) for a in ANGLES])
# Mirror about (12, 12) using one master for each arrow family.
half = fill('M2.9 12L8.2 7.25V9.28Q8.2 10.5 9.42 10.5H10.5V13.5H9.42Q8.2 13.5 8.2 14.72V16.75Z')
double = half + rot(half, 180)
for key,label,a in [('ew-resize','Horizontal',0),('ns-resize','Vertical',90),('nwse-resize','Diagonal NW–SE',45),('nesw-resize','Diagonal NE–SW',-45)]:
    add(R,key,label,rot(double,a))
single=fill('M20.3 12L13.8 17.4V15.3Q13.8 14 12.5 14H5.55Q4.9 14 4.9 13.35V10.65Q4.9 10 5.55 10H12.5Q13.8 10 13.8 8.7V6.6Z')
for key,label,a in [('e-resize','East',0),('se-resize','South-east',45),('s-resize','South',90),('sw-resize','South-west',135),('w-resize','West',180),('nw-resize','North-west',225),('n-resize','North',270),('ne-resize','North-east',315)]:
    add(R,key,label,rot(single,a))
column = double + line('M12 3.8V6.5M12 17.5V20.2', PINK, 1.1)
add(R, 'col-resize', 'Column', column)
add(R, 'row-resize', 'Row', rot(column, 90))

# A relaxed palm. Separate the nearly parallel fingers by staggered
# heights and shallow valleys, without fanning out the fingertips.
open_hand = outline(
    'M6.13 10.55L5.74 6.67C5.5 4.37 8.82 4.03 9.05 6.34L9.25 8.3'
    'C9.3 8.83 10.09 8.79 10.09 8.22V5.08'
    'C10.09 2.76 13.49 2.76 13.49 5.08V8.1'
    'C13.49 8.68 14.27 8.7 14.31 8.13L14.46 6.2'
    'C14.64 3.92 17.92 4.17 17.75 6.45L17.51 9.58'
    'C17.46 10.21 18.21 10.29 18.31 9.66L18.5 8.48'
    'C18.85 6.33 21.97 6.83 21.62 8.98L20.59 15.24'
    'C19.86 19.68 17.1 22 12.65 22Q8.83 22 6.59 19.1L2.7 14.07'
    'C1.12 12.03 3.56 9.25 5.54 10.94Q6.24 11.54 6.13 10.55Z',
    'M7.77 13.06L7.04 6.54C6.98 5.98 7.7 5.9 7.76 6.47L8.01 8.86'
    'C8.21 10.8 11.39 10.6 11.39 8.68V5.08'
    'C11.39 4.47 12.19 4.47 12.19 5.08V8.67'
    'C12.19 10.58 15.44 10.7 15.59 8.75L15.74 6.3'
    'C15.78 5.75 16.51 5.8 16.47 6.35L16.18 10.03'
    'C16.03 11.97 19.25 12.27 19.56 10.27L19.76 8.69'
    'C19.85 8.16 20.45 8.26 20.36 8.78L19.26 15.02'
    'C18.62 18.67 16.45 20.57 12.65 20.57Q9.47 20.57 7.68 18.23L3.78 13.22'
    'C3.1 12.35 4.22 11.37 5.06 12.24L6.33 13.55C7.17 14.42 7.9 14.21 7.77 13.06Z', INK)
add(D, 'grab', 'Open hand', open_hand)

# Retain a shorter, closed silhouette while separating all four knuckles.
fist = outline(
    'M6.45 10.05V8.55C6.45 6.36 8.74 5.75 9.78 7.18'
    'Q10.21 7.77 10.55 7.12C11.18 5.91 12.86 5.78 13.58 7.18'
    'Q13.98 7.96 14.47 7.36C15.36 6.27 16.76 6.77 17.29 8.12'
    'Q17.55 8.78 18.15 8.47C19.47 7.79 20.8 8.93 20.8 10.4'
    'V14.25C20.8 19.05 17.7 22 12.75 22Q8.8 22 6.6 19.1L2.75 14'
    'C1.15 11.88 3.53 9.05 5.85 10.49Q6.45 10.86 6.45 10.05Z',
    'M8 12.7V8.55C8 7.57 9.25 7.65 9.38 8.91C9.52 10.27 10.97 10.27 11.14 8.9'
    'C11.33 7.36 12.86 7.39 13 8.94C13.11 10.19 14.54 10.23 14.77 9.2'
    'C15.03 8.03 16.05 8.11 16.19 9.53C16.36 11.25 17.6 11.48 17.94 10.54'
    'C18.32 9.49 19.25 9.52 19.25 10.4V14.25'
    'C19.25 18.1 16.8 20.45 12.75 20.45Q9.6 20.45 7.83 18.15L4 13.05'
    'C3.32 12.15 4.39 11.11 5.22 11.98L6.6 13.42Q8 14.88 8 12.7Z', '#512c49', .82)
add(D, 'grabbing', 'Closed hand', fist + line('M10.65 12.8H15.9', PINK, 1.18))
four = fill('M12 2.4L15.4 6.25H14.5Q13.35 6.25 13.35 7.4V9.2H10.65V7.4Q10.65 6.25 9.5 6.25H8.6Z')
# A white centre alone disappears over light backgrounds.
centre = '<circle cx="12" cy="12" r="1.45" fill="#000" fill-opacity=".42"/>' + dot(12, 12, .8, WHITE)
move = ''.join(rot(four, a) for a in (0, 90, 180, 270)) + centre
add(D, 'move', 'Move', move)
add(D, 'copy', 'Copy', short_arrow + badge('M-2.2 0H2.2M0-2.2V2.2'), SHORT)
add(D, 'alias', 'Shortcut', short_arrow + badge(
    'M-1.95 1.8V.7Q-1.95-.75-.5-.75H2M.6-2.15L2-.75.6 .65'), SHORT)
add(D, 'dnd-move', 'Drop: move', short_arrow + badge(
    'M-2.7 0H2.7M-1.4-1.35L-2.7 0-1.4 1.35M1.4-1.35L2.7 0 1.4 1.35'), SHORT)


def prohibition(name, outer, inner, half_bar, background='none'):
    # The two cutouts define the bar and rim in a single silhouette.
    # A tangent return at each of the four corners avoids exposed end
    # caps. Work horizontally so the lower opening is an exact mirror.
    y = half_bar + .8
    x = math.sqrt(inner**2 - y**2)
    control = x + .8*y/x
    flat = control - .95
    openings = ''
    for sign in (-1, 1):
        h = sign*half_bar
        tip = sign*y
        sweep = int(sign < 0)
        openings += (f'M{-x} {tip}A{inner} {inner} 0 0 {sweep} {x} {tip}'
                     f'Q{control} {h} {flat} {h}H{-flat}Q{-control} {h} {-x} {tip}Z')
    # Blend the accent into the white shoulders *inside* the solid bar.
    # There is no second outline or translucent seam across the circle.
    accent = (f'<linearGradient id="{name}">'
              f'<stop stop-color="{WHITE}"/><stop offset=".18" stop-color="{PINK}"/>'
              f'<stop offset=".82" stop-color="{PINK}"/><stop offset="1" stop-color="{WHITE}"/>'
              '</linearGradient>'
              f'<rect x="{-flat}" y="{-half_bar}" width="{2*flat}" height="{2*half_bar}" '
              f'fill="url(#{name})"/>')
    return outline(ring(0, 0, outer), openings, background, .88) + accent


deny = prohibition('ban', 8.275, 6.725, .85)
blocked = prohibition('blocked', 5.1, 3.7, .63, '#140e1b')
add(D, 'not-allowed', 'Not allowed', f'<g transform="translate(12 12) rotate(45)">{deny}</g>')
add(D, 'no-drop', 'Drop: blocked', short_arrow +
    f'<g transform="translate(17.25 17.25) rotate(45)">{blocked}</g>', SHORT)

cross = line('M12 3.6V9M12 15V20.4M3.6 12H9M15 12H20.4')
add(T, 'crosshair', 'Crosshair', cross)
# One quadrant of the reticle. The concave blends join the circle
# tangentially, and the four openings have softly rounded inside corners.
def quadrant(index, x, y):
    for _ in range(index):
        x, y = -y, x
    return f' {12+x:.3f} {12+y:.3f}'


cell_outer = 'M12.775 4'
cell_holes = ''
for i in range(4):
    q = partial(quadrant, i)

    cell_outer += ('L' + q(.775, -4.9) + 'Q' + q(.775, -4.34) + q(1.31, -4.12) +
                   'A4.325 4.325 0 0 1' + q(4.12, -1.31) +
                   'Q' + q(4.34, -.775) + q(4.9, -.775) +
                   'L' + q(8, -.775) + 'A.775 .775 0 0 1' + q(8, .775))
    cell_holes += ('M' + q(.775, -1.18) + 'L' + q(.775, -2.25) +
                   'Q' + q(.775, -2.69) + q(1.2, -2.5) +
                   'A2.775 2.775 0 0 1' + q(2.5, -1.2) +
                   'Q' + q(2.69, -.775) + q(2.25, -.775) +
                   'L' + q(1.18, -.775) + 'Q' + q(.775, -.775) + q(.775, -1.18) + 'Z')
add(T, 'cell', 'Cell select', outline(cell_outer + 'Z', cell_holes))

# Construct the magnifier horizontally, with a flared neck tangent to the
# rim on both sides. The handle never intrudes on the circular opening.
lens = rot(outline(
    'M15.2 7.2A6.325 6.325 0 1 0 15.2 11.2'
    'Q15.52 10.25 16.55 10.25H23.77a1.05 1.05 0 0 0 0-2.1H16.55'
    'Q15.52 8.15 15.2 7.2Z', ring(9.2, 9.2, 4.775)), 45, 9.2, 9.2)
for k, label, mark in [('zoom-in', 'Zoom in', 'M6.6 9.2H11.8M9.2 6.6V11.8'),
                       ('zoom-out', 'Zoom out', 'M6.6 9.2H11.8')]:
    add(T, k, label, lens + line(mark, PINK, 1.2), (9.2, 9.2))

# Design along the nib axis, then rotate around the original hotspot.
# Round the transition from the taper into the barrel on both contours.
def nib(x, y, outer, holes):
    body = outline(outer, holes, INK)
    return f'<g transform="translate({x} {y}) rotate(45)">{body}</g>' + dot(x, y, .7)


dropper = nib(3.3, 20.4,
    'M-.7 .35Q0 1.4 .7 .35L2.25-2.32Q2.6-2.92 2.6-3.8V-14.15'
    'C2.6-15.55 4-15.25 4-16.8V-20.3a4 4 0 0 0-8 0V-16.8'
    'C-4-15.25-2.6-15.55-2.6-14.15V-3.8Q-2.6-2.92-2.25-2.32Z',
    'M-.32-1.97Q0-1.42 .32-1.97L.82-2.84Q1.05-3.24 1.05-3.8V-14.45'
    'Q1.05-15.1 .4-15.1H-.4Q-1.05-15.1-1.05-14.45V-3.8Q-1.05-3.24-.82-2.84Z'
    'M-1.65-16.65H1.65Q2.45-16.65 2.45-17.45V-20.3a2.45 2.45 0 0 0-4.9 0V-17.45'
    'Q-2.45-16.65-1.65-16.65Z')
add(T, 'color-picker', 'Eyedropper', dropper, (3.3, 20.4))
pen = nib(3.4, 20.6,
    'M-.7 .35Q0 1.4 .7 .35L2.5-2.76Q2.9-3.45 2.9-4.3V-20.65'
    'Q2.9-22.75 .8-22.75H-.8Q-2.9-22.75-2.9-20.65V-4.3Q-2.9-3.45-2.5-2.76Z',
    'M-.32-1.97Q0-1.42 .32-1.97L1.1-3.32Q1.35-3.76 1.35-4.3V-17.1'
    'Q1.35-17.65 .8-17.65H-.8Q-1.35-17.65-1.35-17.1V-4.3Q-1.35-3.76-1.1-3.32Z'
    'M-.8-19.2H.8Q1.35-19.2 1.35-19.75V-20.55Q1.35-21.2 .7-21.2H-.7'
    'Q-1.35-21.2-1.35-20.55V-19.75Q-1.35-19.2-.8-19.2Z')
add(T, 'pencil', 'Pencil', pen, (3.4, 20.6))


def cross_boundary(w, length, root, cap):
    # Build both sides of the X independently. A single stroked polygon
    # would pinch the thin channel closed at the four inside corners.
    edge = length - cap
    arm = w - cap
    path = 'M' + quadrant(0, w, -edge)
    for i in range(4):
        q = partial(quadrant, i)

        path += ('L' + q(w, -root) + 'Q' + q(w, -w) + q(root, -w) +
                 'L' + q(edge, -w) + 'Q' + q(length, -w) + q(length, -arm) +
                 'L' + q(length, arm) + 'Q' + q(length, w) + q(edge, w))
    return path + 'Z'


unavailable = outline(cross_boundary(1.97, 10.1, 3.1, .95),
                      cross_boundary(.42, 8.55, .95, .32), INK)
add(T, 'X_cursor', 'Unavailable', rot(unavailable, 45))
add(T,'none','Hidden','')
scroll_edge = fill('M12 2.3L15 6H9Z')
scroll_hub = circ(12, 12, 3.8)
add(S,'all-scroll','Free scroll',scroll_hub + ''.join(rot(scroll_edge,a) for a in (0,90,180,270)))
add(S,'ew-scroll','Horizontal scroll',scroll_hub + rot(scroll_edge,90)+rot(scroll_edge,270))
add(S,'ns-scroll','Vertical scroll',scroll_hub + scroll_edge+rot(scroll_edge,180))
for key,label,a in [('n-scroll','Scroll N',0),('ne-scroll','Scroll NE',45),('e-scroll','Scroll E',90),('se-scroll','Scroll SE',135),('s-scroll','Scroll S',180),('sw-scroll','Scroll SW',225),('w-scroll','Scroll W',270),('nw-scroll','Scroll NW',315)]:
    add(S,key,label,scroll_hub + rot(scroll_edge,a))
aliases = {
'default':'arrow left_ptr top_left_arrow center_ptr right_ptr draft_large draft_small',
'pointer':'hand2 link pointing_hand pointing-hand',
'text':'xterm ibeam text-beam',
'vertical-text':'vertical_text',
'help':'question_arrow left_ptr_help whats_this',
'context-menu':'context_menu',
'progress':'left_ptr_watch half-busy busy-arrow',
'wait':'watch clock busy',
'ew-resize':'h_double_arrow sb_h_double_arrow split_h',
'ns-resize':'v_double_arrow sb_v_double_arrow split_v',
'nwse-resize':'bd_double_arrow size_fdiag diagonal-resize-1',
'nesw-resize':'fd_double_arrow size_bdiag diagonal-resize-2',
'n-resize':'top_side top_tee',
'ne-resize':'top_right_corner ur_angle',
'e-resize':'right_side right_tee',
'se-resize':'bottom_right_corner lr_angle',
's-resize':'bottom_side bottom_tee',
'sw-resize':'bottom_left_corner ll_angle',
'w-resize':'left_side left_tee',
'nw-resize':'top_left_corner ul_angle',
'col-resize':'col_resize',
'row-resize':'row_resize',
'grab':'hand1 openhand open-hand dnd-none',
'grabbing':'closedhand closed-hand',
'move':'fleur all-resize size_all size-all dnd-ask',
'copy':'dnd-copy drag-copy',
'alias':'dnd-link link_drag drag-link',
'dnd-move':'drag-move',
'not-allowed':'crossed_circle prohibited forbidden',
'no-drop':'dnd-no-drop drag-none',
'crosshair':'cross cross_reverse diamond_cross tcross plus',
'cell':'cell_select',
'zoom-in':'zoom_in',
'zoom-out':'zoom_out',
'color-picker':'color_picker eyedropper',
'pencil':'draft pen',
'X_cursor':'pirate',
'none':'blank invisible',
'all-scroll':'all_scroll middle_ptr scroll',
'n-scroll':'sb_up_arrow',
's-scroll':'sb_down_arrow',
'w-scroll':'sb_left_arrow',
'e-scroll':'sb_right_arrow',
}
alias_to={a:key for key, names in aliases.items() for a in names.split()}
if len(alias_to)!=sum(len(s.split()) for s in aliases.values()) or set(alias_to)&set(shapes):
    raise RuntimeError('duplicate or shadowed alias')
# Toolkit-specific legacy names are also patched in after the canonical outline names.
for label,key in {
'00008160000006810000408080010102':'ns-resize',
'028006030e0e7ebffc7f7070c0600140':'ew-resize',
'2870a09082c103050810ffdffffe0204':'ew-resize',
'14fef782d02440884392942c11205230':'ns-resize',
'03b6e0fcb3499374a867c041f52298f0':'not-allowed',
'3ecb610c1bf2410f44200f48c40d3599':'progress',
'08e8e1c95fe2fc01f976f1e063a24ccd':'progress',
'd9ce0ab605698f320427677b458ad60b':'help',
'5c6cd98b3f3ebcb1f9c7f1c204630408':'help',
'6407b0e94181790501fd1e167b474872':'copy',
'1081e37283d90000800003c07f3ef6bf':'copy',
'3085a0e285430894940527032f8b26df':'alias',
'fcf1c3c7cd4491d801f1e1c78f100000':'alias',
'4498f0e0c1937ffe01fd06f973665830':'move',
'9d800788f1b08800ae810202380a0822':'pointer',
'e29285e634086352946a0e7090d73106':'pointer',
'c7088f0f3e6c8088236ef8e1e3e70000':'nwse-resize',
'50585d75b494802d0151028115016902':'nesw-resize',
}.items(): alias_to[label]=key

def packed(*a): return struct.pack('<'+'I'*len(a),*a)
def xcursor(frames,hot,dest):
    data=bytearray(); table=bytearray()
    # Xcursor stores one 12-byte entry per size and frame. Chunk offsets are
    # absolute, so reserve the entire table before calculating the first one.
    header_size=16+12*len(SIZES)*len(frames)
    for n in SIZES:
        x,y=(min(n-1,round(k*n/24)) for k in hot)
        for i,frame in enumerate(frames):
            pix=frame.resize((n,n),Image.Resampling.LANCZOS)
            table.extend(packed(0xfffd0002,n,header_size+len(data)))
            data.extend(packed(36,0xfffd0002,n,1,n,n,x,y,DELAYS[i] if len(frames)>1 else 0))
            # Pillow supplies straight RGBA. Little-endian Xcursor stores
            # premultiplied ARGB words, with blue first in memory.
            for r,g,b,a in struct.iter_unpack('4B', pix.tobytes()):
                data.extend(bytes(((b*a+127)//255,(g*a+127)//255,(r*a+127)//255,a)))
    dest.write_bytes(b'Xcur'+packed(16,0x10000,len(SIZES)*len(frames))+table+data)

def render(atlas=BUILD/"cursor-atlas.svg", *, use_resvg=False):
    # Flatten once and reuse this order when slicing the rasterized atlas.
    # Changing the order on only one side silently swaps animation frames.
    entries=[(key,el) for key,(_,frames,_) in shapes.items() for el in frames]
    cols=10; rows=math.ceil(len(entries)/cols)
    parts=[f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="{cols*C}" height="{rows*C}" viewBox="0 0 {cols*24} {rows*24}">']
    for i,(key,el) in enumerate(entries):
        parts.append(f'<g id="frame-{i}-{key}" transform="translate({i%cols*24} {i//cols*24})">'+el.replace(' href=',' xlink:href=')+'</g>')
    parts.append('</svg>')
    atlas.write_text('\n'.join(parts))
    with tempfile.TemporaryDirectory(prefix='outline-') as td:
        temp=pathlib.Path(td)/'atlas.png'
        if use_resvg:
            from resvg_py import svg_to_bytes
            temp.write_bytes(svg_to_bytes(svg_path=str(atlas)))
        elif shutil.which('inkscape'):
            subprocess.run(['inkscape',str(atlas),'-o',str(temp)],check=True)
        else:
            import gi
            gi.require_version('Rsvg', '2.0')
            from gi.repository import Rsvg
            import cairo
            gi.require_foreign('cairo')
            surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, C*cols, C*rows)
            viewport = Rsvg.Rectangle()
            viewport.width, viewport.height = C*cols, C*rows
            Rsvg.Handle.new_from_file(str(atlas)).render_document(cairo.Context(surface), viewport)
            surface.write_to_png(str(temp))
        im=Image.open(temp).convert('RGBA')
        if im.size != (C*cols,C*rows): raise RuntimeError(im.size)
        result={}
        for i,(key,_) in enumerate(entries):
            x,y=i%cols*C,i//cols*C
            result.setdefault(key,[]).append(im.crop((x,y,x+C,y+C)))
        return result

def validate(images,dest):
    # Resolve aliases and parse native cursor binaries with libXcursor, not only the generator.
    class Cur(ctypes.Structure):
        _fields_=[(k,ctypes.c_uint) for k in ('version','size','width','height','x','y','delay')]
    class Images(ctypes.Structure):
        _fields_=[('count',ctypes.c_int),('images',ctypes.POINTER(ctypes.POINTER(Cur)))]
    L=ctypes.CDLL(ctypes.util.find_library('Xcursor') or 'libXcursor.so.1')
    L.XcursorFilenameLoadImages.argtypes=[ctypes.c_char_p,ctypes.c_int]
    L.XcursorFilenameLoadImages.restype=ctypes.POINTER(Images)
    L.XcursorImagesDestroy.argtypes=[ctypes.POINTER(Images)]
    for key,(label,_,hot) in shapes.items():
        for n in SIZES:
            p=L.XcursorFilenameLoadImages(os.fsencode(dest/key),n)
            assert p and p.contents.count==len(images[key]),(key,n)
            for i in range(p.contents.count):
                c=p.contents.images[i].contents
                assert (c.width,c.height,c.x,c.y)==(n,n,*[min(n-1,round(k*n/24)) for k in hot]),(key,n)
                assert c.delay == (DELAYS[i] if len(images[key])>1 else 0)
            L.XcursorImagesDestroy(p)
        for frame in images[key]:
            bounds = frame.getbbox()
            if key == 'none':
                assert bounds is None
            else:
                assert bounds and min(bounds[:2]) > 0 and max(bounds[2:]) < C, (key, bounds)
    for alias,key in alias_to.items():
        assert (dest/alias).is_symlink() and (dest/alias).resolve()==(dest/key).resolve()
    ad=pathlib.Path('/usr/share/icons/Adwaita/cursors')
    if ad.is_dir():
        missing={file.name for file in ad.iterdir()}-set(shapes)-set(alias_to)
        assert not missing,missing
    print(f'{len(shapes)} shapes; {len(alias_to)} aliases; {len(SIZES)} sizes; validated with libXcursor.')

def draw_preview(images):
    W=1360; columns=8; Y=163
    sections=[]
    for group,keys in groups.items():
        sections.append((group,keys,Y))
        Y+=38+math.ceil(len(keys)/columns)*141+22
    H=Y+49
    im=Image.new('RGB',(W,H),'#15131b')
    d=ImageDraw.Draw(im)
    def font(sz,b=False):
        return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans'+('-Bold' if b else '')+'.ttf',sz)
    d.rounded_rectangle((43,39,72,44),3,fill='#fa8cc3')
    d.text((84,34),'CURSOR STUDIES   /   FULL SET',font=font(13,True),fill='#f4a6ce')
    d.text((40,59),'Mochira',font=font(49,True),fill='#f9f5ff')
    d.text((43,123),f'{len(shapes)} states   /   80 px dark preview + 24 px light proof',font=font(16),fill='#c7b9d4')
    d.text((1317,125),'LINUX  ·  XCURSOR',anchor='ra',font=font(13,True),fill='#bcaad0')
    gridw=150; gap=11
    for group, keys, y in sections:
        d.text((43,y),group,font=font(19,True),fill='#f3deef')
        d.line((270,y+13,1320,y+13),fill='#3f3449',width=1)
        for i,key in enumerate(keys):
            x=43+(i%columns)*(gridw+gap); yy=y+34+(i//columns)*141
            d.rounded_rectangle((x,yy,x+gridw,yy+130),12,fill='#221d2d',outline='#3c3348')
            d.rounded_rectangle((x+8,yy+8,x+142,yy+96),8,fill='#15121e')
            d.rounded_rectangle((x+106,yy+29,x+142,yy+65),6,fill='#eee8f1')
            frm=images[key][0]
            large=frm.resize((80,80),Image.Resampling.LANCZOS)
            tiny=frm.resize((24,24),Image.Resampling.LANCZOS)
            im.paste(large,(x+14,yy+12),large)
            im.paste(tiny,(x+112,yy+35),tiny)
            d.text((x+12,yy+108),shapes[key][0],font=font(12,True),fill='#f2e7f5')
            if len(images[key])>1:
                d.text((x+139,yy+110),'ANIM',anchor='ra',font=font(9,True),fill='#fa9acb')
    d.line((43,Y+1,1318,Y+1),fill='#3f3449')
    d.text((43,Y+15),'OSU!LAZER MENU ARROW + ORIGINAL OUTLINE STATES   /   16–96 PX',font=font(12),fill='#bcaad0')
    d.text((1318,Y+15),'MOCHIRA',anchor='ra',font=font(12,True),fill='#f4a6ce')
    im.save(THEME.parent/'Mochira-preview.png',optimize=True)
    # Isolated four-up animated proof at 4x.
    gif=[]
    # GIF viewers often clamp 10 ms delays. Sample every second frame.
    for i in range(0, FRAME_COUNT, 2):
        frame=Image.new('RGB',(584,184),'#19151f')
        g=ImageDraw.Draw(frame)
        for j,(key,bg) in enumerate((('progress','#261e30'),('wait','#261e30'),('progress','#f2eaf5'),('wait','#f2eaf5'))):
            x=12+142*j
            g.rounded_rectangle((x,12,x+132,170),11,fill=bg)
            icon=images[key][i].resize((96,96),Image.Resampling.LANCZOS)
            frame.paste(icon,(x+19,29),icon)
            g.text((x+66,146),'WORKING' if key=='progress' else 'WAIT',anchor='mm',font=font(11,True),fill='#d8c8e1' if j<2 else '#5d4a6c')
        gif.append(frame)
    gif[0].save(THEME.parent/'Mochira-busy.gif',save_all=True,append_images=gif[1:],duration=delays(10, len(gif)),loop=0,optimize=True)

if __name__=='__main__':
    BUILD.mkdir(exist_ok=True)
    if THEME.exists(): shutil.rmtree(THEME)
    dest=THEME/'cursors'
    dest.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(ROOT/'theme/index.theme', THEME/'index.theme')
    im=render()
    for key,(label,_,hot) in shapes.items(): xcursor(im[key],hot,dest/key)
    for alias,key in alias_to.items():
        p=dest/alias
        if not p.is_symlink(): p.symlink_to(key)
        else: assert os.readlink(p)==key
    (BUILD/'aliases.json').write_text(json.dumps(alias_to,ensure_ascii=False,indent=2)+'\n')
    (BUILD/'states.json').write_text(json.dumps({k:{'title':v[0],'hotspot_at_24px':v[2],'frames':len(v[1])} for k,v in shapes.items()},indent=2)+'\n')
    validate(im,dest); draw_preview(im)
