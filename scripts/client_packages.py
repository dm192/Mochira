"""Inspect host-built desktop bundles before staging them for GitHub Releases."""

import platform
import plistlib
import shutil
import subprocess
import sys
import tarfile
import tempfile
import zipfile
from pathlib import Path

from build import version

root = Path(__file__).resolve().parents[1] / "dist"
preview = root / "preview"
out = root / "clients"


def check(ok, message):
    if not ok:
        raise SystemExit(message)


def main(v):
    out.mkdir(exist_ok=True)
    system = platform.system().lower()
    base = f"Mochira-{v}-{system}-preview"

    def stage(extension, suffix):
        path = preview / (base + extension)
        check(path.stat().st_size > 0, path.name)
        shutil.copyfile(path, out / f"Mochira-Client-{v}-{system}-{suffix}")

    if system == "linux":
        with tempfile.TemporaryDirectory() as temp:
            subprocess.run(["dpkg-deb", "-x", preview / (base + ".deb"), temp], check=True)
            entry = (Path(temp) / "usr/share/applications/mochira.desktop").read_text()
            check(
                "x-scheme-handler/mochira;" in entry and "Exec=/opt/mochira/mochira %u" in entry,
                "URI handler",
            )
            with tarfile.open(preview / (base + ".tar.gz")) as archive:
                for name in ["mochira", "mochiractl", "mochirad", "motion/pack.py", "lib/libapp.so"]:
                    check((Path(temp) / "opt/mochira" / name).is_file(), name)
                    check(archive.getmember("Mochira/" + name).size, name)
        stage(".deb", "amd64.deb")
        stage(".tar.gz", "amd64.tar.gz")
    elif system == "windows":
        with zipfile.ZipFile(preview / (base + ".zip")) as archive:
            check(not archive.testzip(), "Broken ZIP")
            for name in ["Mochira.exe", "MochiraCtl.exe", "MochiraService.exe", "motion/pack.py"]:
                check(archive.getinfo("Mochira/" + name).file_size, name)
        with (preview / (base + "-Setup.exe")).open("rb") as f:
            check(f.read(2) == b"MZ", "Windows installer")
        stage("-Setup.exe", "x64-Setup.exe")
        stage(".zip", "x64.zip")
    elif system == "darwin":
        base = f"Mochira-{v}-macos-preview"
        system = "macos"
        contents = preview / "Mochira.app/Contents"
        info = plistlib.loads((contents / "Info.plist").read_bytes())
        check("mochira" in info["CFBundleURLTypes"][0]["CFBundleURLSchemes"], "URI scheme")
        check((contents / "Helpers/motion/pack.py").is_file(), "Pack tool")
        subprocess.run(["hdiutil", "verify", preview / (base + ".dmg")], check=True)
        # A universal Flutter executable can still contain a single-architecture service.
        arches = {"arm64", "x86_64"}
        for binary in [
            "MacOS/Mochira",
            "Helpers/MochiraService.app/Contents/MacOS/Mochira",
            "Frameworks/App.framework/App",
        ]:
            arches.intersection_update(
                subprocess.check_output(["lipo", "-archs", contents / binary], text=True).split()
            )
        check(arches, "Incompatible macOS architectures")
        arch = "universal" if len(arches) == 2 else "arm64" if "arm64" in arches else "x64"
        stage(".dmg", arch + ".dmg")
    else:
        raise SystemExit("Unknown desktop platform")


if __name__ == "__main__":
    main(version(sys.argv[1]))
