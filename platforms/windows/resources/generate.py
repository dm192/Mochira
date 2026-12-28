"""Generate version, native language tables and installation resources."""
import json
from pathlib import Path
import shutil
import subprocess
from PIL import Image

BASE = Path(__file__).resolve().parents[1]
LANGS = {'en':'Default', 'zh-CN':'ChineseSimplified', 'zh-TW':'ChineseTraditional',
         'ja':'Japanese', 'ko':'Korean'}


def icon(name, sizes, small=None):
    svg = Path('assets/branding') / (name+'.svg')
    png = Path('build') / (name+'.png')
    if shutil.which('inkscape'):
        subprocess.run(['inkscape',svg,'-o',png], check=True)
    else:
        import gi
        gi.require_version('Rsvg','2.0')
        gi.require_foreign('cairo')
        import cairo
        from gi.repository import Rsvg
        side = 1024 if name == 'mochira' else 128
        surface = cairo.ImageSurface(cairo.FORMAT_ARGB32,side,side)
        bounds = Rsvg.Rectangle()
        bounds.width = bounds.height = side
        Rsvg.Handle.new_from_file(str(svg)).render_document(cairo.Context(surface),bounds)
        surface.write_to_png(str(png))
    image = Image.open(png).convert('RGBA')
    # Explorer and the installer also display 16–32 px versions of the app icon.
    frames = {}
    for n in sizes:
        frame = small[n] if small and n <= 32 else image.resize((n,n), Image.Resampling.LANCZOS)
        frame.save(f'build/{name}-{n}.png')
        if n <= 256:
            frames[n] = frame
    image.save(png.with_suffix('.ico'), sizes=[f.size for f in frames.values()],
               append_images=list(frames.values()))
    return frames


def generate(version):
    Path('build').mkdir(exist_ok=True)
    small = icon('tray', [16,20,24,32,40,48,64])
    icon('mochira', [16,20,24,32,40,48,64,128,256,512,1024], small)
    # The C enum and every translation row share the first locale’s key order.
    # Keep LANGS in the same order as the tray language IDs.
    loc = [json.loads((BASE/'locales'/f'{tag}.json').read_text(encoding='utf-8')) for tag in LANGS]
    lines = [f'#define VERSION L"{version}"', 'enum { '+', '.join('TXT_'+k for k in loc[0])+' };',
             'static const wchar_t *const text[5]['+str(len(loc[0]))+'] = {']
    for lang in loc:
        lines.append('    {'+', '.join('L'+json.dumps(lang[k],ensure_ascii=False) for k in loc[0])+'},')
    Path('build/text.h').write_text('\n'.join(lines+['};','']),encoding='utf-8')
    strings = ['[CustomMessages]']
    for tag, lang in zip(LANGS,loc):
        for k in ('start','notice','launch','apply','close'):
            strings.append(f'{tag.replace("-","")}.{k}={lang[k]}')
    Path('build/messages.iss').write_text('\n'.join(strings)+'\n',encoding='utf-8-sig')
    numeric = version.split('-')[0]
    Path('build/app.rc').write_text(f'''1 ICON "mochira.ico"
2 ICON "tray.ico"
1 VERSIONINFO
 FILEVERSION {numeric.replace(".",",")},0
 PRODUCTVERSION {numeric.replace(".",",")},0
 FILEOS 0x40004
 FILETYPE 1
 BEGIN
 BLOCK "StringFileInfo"
 BEGIN
 BLOCK "040904B0"
 BEGIN
 VALUE "FileDescription", "Mochira"
 VALUE "ProductName", "Mochira"
 VALUE "CompanyName", "Malsa (dm192) and contributors"
 VALUE "OriginalFilename", "Mochira.exe"
 VALUE "FileVersion", "{version}"
 VALUE "ProductVersion", "{version}"
 END
 END
 BLOCK "VarFileInfo"
 BEGIN
 VALUE "Translation", 0x409, 1200
 END
 END
''',encoding='ascii')
