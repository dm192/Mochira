"""No desktop access. Compile templates and exercise the archive trust boundary."""

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "motion"))
import pack
import library
from compiler import compile_motion


class Motion(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.folder = Path(tmp.name)
        self.project = self.folder / "project"
        self.file = self.folder / "demo.mochira"
        pack.init(self.project, "classic")
        pack.build(self.project, self.file)

    def test_edit_copy(self):
        draft = self.folder / "second"
        pack.edit_project(self.file, draft)
        self.assertEqual((draft / "LICENSE").read_bytes(), (self.project / "LICENSE").read_bytes())
        with self.assertRaises(FileExistsError):
            pack.edit_project(self.file, draft)
        self.assertEqual(pack.build(draft, self.folder / "copy.mochira"), pack.read(self.file)[0])

    def test_layers(self):
        from compiler import prepare

        project = self.folder / "layers"
        pack.init(project, "bloom")
        source = project / "motions/default.json"
        doc = pack.load(source.read_bytes())
        layer = doc["layers"][0]
        layer.update(delay=80, tracks={"opacity": [{"time": 210, "value": 0.5}]})
        self.assertEqual(prepare(doc)["effects"][0]["samples"][32]["opacity"], 0.5)
        (project / "textures").mkdir()
        Image.new("RGBA", (8, 8), (12, 24, 72, 140)).save(project / "textures/s.png")
        doc["layers"].append(dict(type="sprite", textures=["textures/s.png"]))
        source.write_text(json.dumps(doc))
        archive = self.folder / "layers.mochira"
        pack.build(project, archive)
        m, files, prepared, base, timeline = pack.read(archive)
        self.assertEqual(m["minimumAppVersion"], "0.3.0")
        self.assertEqual(base, compile_motion(doc)[0])
        self.assertEqual(base, pack.read(self.file)[3])
        self.assertEqual(prepared["cursorIndex"], 1)
        self.assertEqual(pack.preview(archive)["motion"]["version"], 2)
        native = pack.native_windows(base, timeline, prepared, files)
        self.assertTrue(native.startswith(b"MOT2" + base))
        exe = self.folder / "layers-test"
        subprocess.run(["cc", ROOT / "tests/layers.c", "-o", exe, "-lm"], check=True)
        subprocess.run([exe], input=native, check=True)
        before = source.read_bytes()
        pack.edit_project(archive, self.folder / "import")
        self.assertEqual((self.folder / "import/motions/default.json").read_bytes(), before)

    def test_layer_constraints(self):
        base = dict(version=2, layers=[dict(type="particles", count=180)])
        for layer in [
            dict(type="particles", count=80),
            dict(type="script"),
            dict(type="sprite", textures=["t"] * 33),
            dict(type="trail", duration=0),
            dict(type="ripple", duration=10, tracks={"opacity": [dict(time=11, value=1)]}),
        ]:
            with self.assertRaises(ValueError):
                compile_motion(dict(base, layers=base["layers"] + [layer]))
        with self.assertRaises(ValueError):
            compile_motion(dict(version=2, layers=[dict(type="cursor", states={})] * 2))
        with self.assertRaises(ValueError):
            compile_motion(dict(version=2, layers=[dict(type="ripple")] * 9))
        self.assertEqual(
            compile_motion(dict(version=2, layers=[dict(type="particles", hidden=True)]))[0],
            compile_motion(dict(version=1, states={}))[0],
        )

    def test_profiles(self):
        for path in (ROOT / "motion/templates").glob("*.json"):
            profile, timeline = compile_motion(pack.load(path.read_bytes()))
            self.assertEqual(len(profile), 3952)
            self.assertEqual(timeline["both"]["release"]["frames"][-1]["scale"], 1)
        profile = pack.read(self.file)[3]
        exe = self.folder / "test"
        subprocess.run(["cc", ROOT / "tests/motion.c", "-lm", "-o", exe], check=True)
        subprocess.run([exe], input=profile, check=True)

    def test_patched_readers(self):
        # Compile just the fixed-size readers so this runs without a desktop
        # or distribution-specific compositor development headers.
        patches = list(
            (ROOT / "platforms/linux/compositors").glob("*/patches/*/ubuntu/*/0002-motion.patch")
        )
        self.assertEqual(len(patches), 6)
        for patch in patches:
            added = "\n".join(x[1:] for x in patch.read_text().splitlines() if x.startswith("+"))
            start = added.index("/* MOT1:")
            end = added.index("\n}", added.index("motion_step(")) + 2
            cpp = "kwin" in patch.parts
            src = self.folder / ("sample.cpp" if cpp else "sample.c")
            src.write_text("#include <assert.h>\n#include <stdio.h>\n" + added[start:end] + """
int main(void) {
    static MochiraMotion m;
    assert(fread(m.table,1,3952,stdin)==3952);
    motion_begin(&m, 1, 0,0,1,0);
    assert(motion_step(&m,1,0,0,0)&&m.scale==1);
    assert(motion_step(&m,1,900,0,0)&&m.scale==.9f);
    assert(motion_step(&m,1,930,5,9)&&m.dragging);
    motion_begin(&m, 0, 5,9,m.scale,m.tint);
    assert(motion_step(&m,0,0,5,9)&&m.scale==.9f);
    assert(!motion_step(&m,0,500,5,9)&&m.scale==1);
}
""")
            exe = self.folder / "sample"
            subprocess.run(
                ["c++" if cpp else "cc", "-Wall", "-Wextra", "-Werror", src, "-o", exe], check=True
            )
            subprocess.run([exe], input=pack.read(self.file)[3], check=True)

    def test_bad_input(self):
        for name in [
            "../file",
            "/tmp/file",
            "cursors/con.png",
            "cursors/one.exe",
            "cursors/one.png/../../file",
            "MANIFEST.json",
        ]:
            with self.subTest(name=name), self.assertRaises(ValueError):
                pack.safe(name)
        with self.assertRaises(ValueError):
            pack.load(b'{"x":1,"x":2}')
        for doc in [
            {"version": 1, "states": {}, "eval": "alert()"},
            {
                "version": 1,
                "states": {"press": {"duration": 10, "tracks": {"scale": [{"time": 11, "value": 0.7}]}}},
            },
            {"version": 1, "states": {}, "effects": [{"type": "particles", "count": 170}] * 2},
        ]:
            with self.assertRaises(ValueError):
                compile_motion(doc)
        with zipfile.ZipFile(self.file, "a") as z:
            info = zipfile.ZipInfo("cursors/link.png")
            info.external_attr = 0o120777 << 16
            z.writestr(info, b"LICENSE")
        with self.assertRaises(ValueError):
            pack.read(self.file)

    def test_bundle(self):
        p = self.project / "manifest.json"
        m = pack.load(p.read_bytes())
        item = dict(image="cursors/main.png", hotspot=[3, 4])
        m.update(type="bundle", inherit="Mochira", cursor={"default": item})
        (self.project / "cursors").mkdir()
        Image.new("RGBA", (32, 32), "red").save(self.project / item["image"])
        p.write_text(json.dumps(m))
        pack.build(self.project, self.file)
        files = pack.read(self.file)[1]
        self.assertTrue(library.xcursor(item, files).startswith(b"Xcur"))
        self.assertTrue(pack.preview(self.file)["cover"])
        item["hotspot"][0] = 32
        p.write_text(json.dumps(m))
        before = pack.digest(self.file)
        with self.assertRaises(ValueError):
            pack.build(self.project, self.file)
        self.assertEqual(pack.digest(self.file), before)

    def test_immutable(self):
        from unittest.mock import patch

        with patch.object(library, "LIB", self.folder / "lib"):
            with self.assertRaises(ValueError):
                library.store(self.file, "a" * 64)
            result = library.store(self.file, pack.digest(self.file))
            (self.project / "LICENSE").write_text("Changed")
            pack.build(self.project, self.file)
            with self.assertRaises(ValueError):
                library.store(self.file, None)
            self.assertNotEqual(result["sha256"], pack.digest(self.file))


if __name__ == "__main__":
    unittest.main()
