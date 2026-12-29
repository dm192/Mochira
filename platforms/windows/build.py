"""Export the shared artwork without installing it or invoking libXcursor."""
from pathlib import Path
import importlib.util
import shutil
import os
import sys
import json
from resources.generate import generate
import tempfile


ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'dist' / 'Windows'
spec = importlib.util.spec_from_file_location('theme', ROOT / 'theme/source/build.py')
theme = importlib.util.module_from_spec(spec)
spec.loader.exec_module(theme)
sys.path.insert(0, str(ROOT / "motion"))
from winformat import cur, ani, ROLES


def main():
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.mkdir(parents=True)
    generate(os.getenv("MOCHIRA_VERSION","0.0.0-dev"))
    Path("build/states.json").write_text(json.dumps({k:{"frames":len(v[1]),"hotspot_at_24px":v[2]} for k,v in theme.shapes.items()}))
    with tempfile.TemporaryDirectory() as tmp:
        images = theme.render(Path(tmp)/'atlas.svg')
    names = {}
    for key, frames in images.items():
        resources = [cur(frame, theme.shapes[key][2]) for frame in frames]
        animated = len(resources) > 1
        names[key] = key + ('.ani' if animated else '.cur')
        (OUT / names[key]).write_bytes(ani(resources) if animated else resources[0])
    shutil.copyfile(ROOT/'assets/upstream/ATTRIBUTION.txt', OUT/'ATTRIBUTION.txt')
    Path('build/roles.iss').write_text("#define Roles '" + ','.join(names[key] for key in ROLES) + "'\n")
    paths = ','.join('%10%\\Cursors\\Mochira\\' + names[key] for key in ROLES)
    files = list(names.values()) + ['ATTRIBUTION.txt']
    inf = ['[Version]', 'Signature="$Windows NT$"', '', '[DefaultInstall]',
           'CopyFiles=Pointers', 'AddReg=Scheme', '', '[DestinationDirs]',
           'Pointers=10,"Cursors\\Mochira"', '', '[Pointers]', *files, '',
           '[Scheme]', 'HKCU,"Control Panel\\Cursors\\Schemes","Mochira",0x00000000,"' + paths + '"']
    (OUT/'Install.inf').write_bytes(('\r\n'.join(inf)+'\r\n').encode('utf-16'))
    print(OUT)


if __name__ == '__main__':
    main()
