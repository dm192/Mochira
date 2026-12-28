#!/usr/bin/env python3
"""Build the native Xcursor theme and a visual catalog. Requires Pillow and Inkscape or librsvg."""
import base64, ctypes, ctypes.util, io, json, math, os, pathlib, shutil, struct, subprocess, tempfile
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
# Twin strokes maintain recognizability on either background.
def fill(d, colour=INK, opacity=.5):
    return (f'<path d="{d}" fill="{colour}" fill-opacity="{opacity}" stroke="#000000" stroke-opacity=".24" stroke-width="2.7" stroke-linejoin="round"/>'
       f'<path d="{d}" fill="none" stroke="{WHITE}" stroke-width="1.55" stroke-linejoin="round"/>')
def line(d, colour=WHITE, width=1.55):
    return (f'<path d="{d}" fill="none" stroke="#000000" stroke-opacity=".39" stroke-width="{width + 1.55}" stroke-linecap="round" stroke-linejoin="round"/>'
       f'<path d="{d}" fill="none" stroke="{colour}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"/>')
def circ(x,y,r):
    return line(f'M{x+r} {y}a{r} {r} 0 1 0 {-2*r} 0a{r} {r} 0 1 0 {2*r} 0')
def rot(s, a, x=12, y=12):
    return f'<g transform="rotate({a} {x} {y})">{s}</g>'
def tr(s, x, y, k=1):
    return f'<g transform="translate({x} {y}) scale({k})">{s}</g>'
def dot(x,y,r=.75,c=PINK):
    return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{c}"/>'
def badge(d):
    return f'<circle cx="17.6" cy="17.6" r="4.65" fill="{INK}" fill-opacity=".73" stroke="#261a2d" stroke-opacity=".52" stroke-width="2.1"/>' + circ(17.6,17.6,4.65) + line(d, PINK, 1.08)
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
hand = fill('M7.3 13.1V5.2c0-1.1.8-1.9 1.8-1.9 1 0 1.8.8 1.8 1.9v5.6c.3-.7.9-1.1 1.6-1.1s1.3.4 1.5 1c.3-.5.8-.8 1.5-.8.8 0 1.4.5 1.7 1.2.3-.3.7-.5 1.2-.5.9 0 1.6.7 1.6 1.7v2c0 2.3-.7 4.5-2.3 5.8-.9.8-2.1 1.2-3.6 1.2-2.2 0-4.1-.9-5.8-2.4l-4-3.9c-.8-.8-.8-1.8-.2-2.5.6-.7 1.6-.8 2.3-.1z')
add(B,'pointer','Link',hand,(9.1,3.3))
beam = line('M7.4 4.6H9c1.5 0 3 .9 3 2.6v9.6c0 1.7-1.5 2.6-3 2.6H7.4m9.2-14.8H15c-1.5 0-3 .9-3 2.6m4.6 12.2H15c-1.5 0-3-.9-3-2.6')
add(B,'text','Text',beam)
add(B,'vertical-text','Vertical text',rot(beam,90))
add(B,'help','Help',short_arrow+badge('M16.05 16.6c0-1.15 2.95-1.15 2.95.1 0 .8-1.45.9-1.45 1.8m.05 1.42h.05'),SHORT)
add(B,'context-menu','Context menu',short_arrow+badge('M15.8 15.6h3.6m-3.6 2h3.6m-3.6 2h3.6'),SHORT)
def loader(x,y,r,a):
    return (f'<circle cx="{x}" cy="{y}" r="{r}" fill="none" stroke="#9386a8" stroke-opacity=".70" stroke-width="1.15"/>'
            +rot(line(f'M{x} {y-r}a{r} {r} 0 1 1 {-r} {r}',WHITE,1.45)+dot(x,y-r,.96),a,x,y))
add(B,'progress','Working',[short_arrow+loader(17.8,17.9,3.65,a) for a in ANGLES],SHORT)
add(B,'wait','Wait',[loader(12,12,7.2,a) for a in ANGLES])
double=fill('M3 12l5.4-4.9v3.55h2.25v2.7H8.4v3.55z M21 12l-5.4 4.9v-3.55h-2.25v-2.7h2.25V7.1z')
for key,label,a in [('ew-resize','Horizontal',0),('ns-resize','Vertical',90),('nwse-resize','Diagonal NW–SE',45),('nesw-resize','Diagonal NE–SW',-45)]:
    add(R,key,label,rot(double,a))
single=fill('M20.3 12l-6.6 5.35v-3.4H5.35v-3.9h8.35v-3.4z')
for key,label,a in [('e-resize','East',0),('se-resize','South-east',45),('s-resize','South',90),('sw-resize','South-west',135),('w-resize','West',180),('nw-resize','North-west',225),('n-resize','North',270),('ne-resize','North-east',315)]:
    add(R,key,label,rot(single,a))
add(R,'col-resize','Column',rot(double,0)+line('M12 3.8v2.7m0 11v2.7',PINK,1.1))
add(R,'row-resize','Row',rot(double,90)+line('M3.8 12h2.7m11 0h2.7',PINK,1.1))
add(D,'grab','Open hand',fill('M7.8 13.1 5.8 11c-.7-.7-1.7-.6-2.3 0-.5.6-.5 1.6.1 2.3l3.7 5c1.4 2 3 3 5.5 3 4 0 6.6-3 6.6-6.6V9.4c0-.9-.6-1.6-1.4-1.6-.7 0-1.2.4-1.5.9V6.3c0-1-.7-1.7-1.6-1.7-.8 0-1.4.4-1.6 1V4.3c0-1-.7-1.7-1.6-1.7s-1.6.7-1.6 1.7v1.8c-.3-.5-.8-.8-1.4-.8-.9 0-1.6.7-1.6 1.6z'))
add(D,'grabbing','Closed hand',fill('M4.5 12.9c-.5-.8-.2-1.8.6-2.2s1.8-.2 2.3.6l.9 1.2V8.9c0-1 .7-1.8 1.7-1.8.6 0 1.3.4 1.5 1 .3-.7.9-1.1 1.7-1.1.7 0 1.3.4 1.6 1 .3-.4.8-.6 1.3-.6.9 0 1.5.5 1.7 1.3.2-.2.6-.3.9-.3.9 0 1.6.7 1.6 1.7v4.2c0 4-2.5 6.6-6.3 6.6-2.6 0-4.4-1.1-6-3.2z','#512c49',.82)+line('M9.3 12.3h6.5',PINK,1.12))
four=fill('M12 2.4l3.3 3.8h-2.1v3.15h-2.4V6.2H8.7z')
move=''.join(rot(four,a) for a in (0,90,180,270))+dot(12,12,.74,WHITE)
add(D,'move','Move',move)
add(D,'copy','Copy',short_arrow+badge('M15.5 17.6h4.2m-2.1-2.1v4.2'),SHORT)
add(D,'alias','Shortcut',short_arrow+badge('M15.5 19.3v-1.5c0-.8.6-1.3 1.4-1.3h2.5m-1.2-1.15 1.2 1.15-1.2 1.15'),SHORT)
add(D,'dnd-move','Drop: move',short_arrow+badge('M15.5 17.6h4.2m-2.1-2.1v4.2m-2.1-2.1.8-.8m-.8.8.8.8m3.4-.8-.8-.8m.8.8-.8.8'),SHORT)
deny= circ(12,12,7.5)+line('M7.5 7.5l9 9',PINK,1.7)
add(D,'not-allowed','Not allowed',deny)
add(D,'no-drop','Drop: blocked',short_arrow+badge('M15.8 15.8l3.6 3.6'),SHORT)
cross=line('M12 3.6v5.55m0 5.7v5.55M3.6 12h5.55m5.7 0h5.55')
add(T,'crosshair','Crosshair',cross)
add(T,'cell','Cell select',line('M12 4v16M4 12h16',WHITE,1.55)+circ(12,12,3))
for k,l,mark in [('zoom-in','Zoom in','M6.6 9.2h5.2m-2.6-2.6v5.2'),('zoom-out','Zoom out','M6.6 9.2h5.2')]:
    add(T,k,l,circ(9.2,9.2,5.55)+line('M13.2 13.2l6.3 6.3',WHITE,2.1)+line(mark,PINK,1.2),(9.2,9.2))
add(T,'color-picker','Eyedropper',fill('M3.3 20.4l1.4-4.65 8.7-8.7 2.4 2.4-8.6 8.75z M12.4 6.05l3.1-3.1a2.55 2.55 0 0 1 3.6 3.6L16 9.65z')+dot(3.3,20.4,.65),(3.3,20.4))
add(T,'pencil','Pencil',fill('m3.4 20.6 1.1-4.1 11-11 3 3-11 11z m12.3-15.3 1.65-1.65a1.25 1.25 0 0 1 1.75 0l1.25 1.25a1.25 1.25 0 0 1 0 1.75L18.7 8.3z')+dot(3.4,20.6,.65),(3.4,20.6))
add(T,'X_cursor','Unavailable',fill('M5.2 3.9 12 10.6l6.8-6.7 1.3 1.3-6.7 6.8 6.7 6.8-1.3 1.3-6.8-6.7-6.8 6.7-1.3-1.3 6.7-6.8-6.7-6.8z'))
add(T,'none','Hidden','')
scroll_edge=fill('M12 2.5l2.85 3.7h-5.7z')
add(S,'all-scroll','Free scroll',circ(12,12,4)+''.join(rot(scroll_edge,a) for a in (0,90,180,270)))
add(S,'ew-scroll','Horizontal scroll',circ(12,12,4)+rot(scroll_edge,90)+rot(scroll_edge,270))
add(S,'ns-scroll','Vertical scroll',circ(12,12,4)+scroll_edge+rot(scroll_edge,180))
for key,label,a in [('n-scroll','Scroll N',0),('ne-scroll','Scroll NE',45),('e-scroll','Scroll E',90),('se-scroll','Scroll SE',135),('s-scroll','Scroll S',180),('sw-scroll','Scroll SW',225),('w-scroll','Scroll W',270),('nw-scroll','Scroll NW',315)]:
    add(S,key,label,circ(12,12,3.65)+rot(scroll_edge,a))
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
