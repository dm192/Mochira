"""Versioned, user-owned library. Import alone never changes desktop settings."""

import json, os, plistlib, shutil, socket, struct, subprocess, sys, tempfile, time, uuid
from pathlib import Path
from PIL import Image
from pack import ROOT, VERSION, read, digest, picture, png, load

HOME = Path.home()
CONFIG = (
    Path(os.environ["APPDATA"])
    if sys.platform == "win32"
    else (
        HOME / "Library/Application Support"
        if sys.platform == "darwin"
        else Path(os.getenv("XDG_CONFIG_HOME") or HOME / ".config")
    )
) / "mochira"
LIB = CONFIG / "library"
STATE = CONFIG / "active.json"
SERVICE = ROOT.parent
if not (SERVICE / "theme.py").exists() and (SERVICE / "platforms").exists():
    SERVICE = SERVICE / "platforms/linux/control"


def atomic(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as f:
        f.write(data)
    os.replace(f.name, path)


def state():
    return load(STATE.read_bytes()) if STATE.exists() else {}


def store(src, expected):
    LIB.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=LIB) as tmp:
        staged = Path(tmp) / "new"
        if src.stat().st_size > 50 << 20:
            raise ValueError("50 MiB")
        shutil.copyfile(src, staged)
        sha = digest(staged)
        if expected and sha != expected:
            raise ValueError("SHA-256 mismatch")
        m = read(staged)[0]
        if tuple(map(int, m.get("minimumAppVersion", "0.0.0").split("."))) > VERSION:
            raise ValueError("Upgrade Mochira")
        path = LIB / (m["id"] + "@" + m["version"] + ".mochira")
        if path.exists() and digest(path) != sha:
            raise ValueError("Version already occupied")
        os.replace(staged, path)
        return dict(path=str(path), sha256=sha, manifest=m)


def frames(item, files):
    return [picture(files[n]) for n in item.get("frames", [item.get("image")])]


def xcursor(item, files):
    images = frames(item, files)
    chunks = bytearray()
    table = bytearray()
    sizes = (16, 20, 24, 28, 32, 36, 40, 48, 56, 64, 72, 96)
    count = len(sizes) * len(images)
    for n in sizes:
        x, y = (min(n - 1, round(k * n / images[0].width)) for k in item["hotspot"])
        for image in images:
            table += struct.pack("<3I", 0xFFFD0002, n, 16 + 12 * count + len(chunks))
            chunks += struct.pack("<9I", 36, 0xFFFD0002, n, 1, n, n, x, y, item.get("period", 80))
            chunks += (
                image.resize((n, n), Image.Resampling.LANCZOS).convert("RGBa").tobytes("raw", "BGRa")
            )
    return b"Xcur" + struct.pack("<3I", 16, 0x10000, count) + table + chunks


def linux_cursor(m, files, active):
    sys.path.insert(0, str(SERVICE))
    import theme

    current = theme.current()
    if not current:
        raise ValueError("GNOME/KDE required")
    if not m:
        if current[0] == active.get("theme"):
            theme.select(*active["previous"])
        active.pop("previous", None)
        active.pop("theme", None)
        return
    name = "Mochira-" + m["id"] + "-" + m["version"] + "-" + uuid.uuid4().hex[:8]
    target = theme.TARGET.parent / name
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=target.parent) as tmp:
        new = Path(tmp) / name
        if m.get("inherit"):
            shutil.copytree(SERVICE / "Mochira", new, symlinks=True)
        folder = new / "cursors"
        folder.mkdir(parents=True, exist_ok=True)
        (new / "index.theme").write_text("[Icon Theme]\nName=" + name + "\nInherits=default\n")
        for role, item in m["cursor"].items():
            path = folder / role
            path.unlink(missing_ok=True)
            path.write_bytes(xcursor(item, files))
        for alias, role in load((ROOT / "roles.json").read_bytes())["aliases"].items():
            link = folder / alias
            if not link.exists() and not link.is_symlink():
                link.symlink_to(role)
        new.rename(target)
    if current[0] != active.get("theme"):
        active["previous"] = current
    try:
        theme.select(name, current[1])
    except Exception:
        if theme.current() == [name, current[1]]:
            theme.select(*current)
        raise
    active["theme"] = name


def windows_cursor(m, files, active):
    import winreg, ctypes
    from winformat import cur, ani, ROLES

    keys = "Arrow Help AppStarting Wait Crosshair IBeam NWPen No SizeNS SizeWE SizeNWSE SizeNESW SizeAll UpArrow Hand Pin Person".split()
    with winreg.OpenKey(
        winreg.HKEY_CURRENT_USER, r"Control Panel\Cursors", 0, winreg.KEY_READ | winreg.KEY_SET_VALUE
    ) as reg:

        def value(key):
            try:
                return list(winreg.QueryValueEx(reg, key))
            except FileNotFoundError:
                return None

        old = {k: value(k) for k in keys}
        previous = active.get("previous", old)
        if any(old[k] != v for k, v in active.get("theme", {}).items()):
            raise ValueError("Cursor settings changed externally")
        new = dict(previous)
        if m:
            folder = CONFIG / "themes" / uuid.uuid4().hex
            folder.mkdir(parents=True)
            for key, role in zip(keys, ROLES):
                item = m["cursor"].get(role)
                if not item:
                    built = next(
                        (
                            SERVICE / (role + ext)
                            for ext in [".cur", ".ani"]
                            if (SERVICE / (role + ext)).exists()
                        ),
                        None,
                    )
                    if built:
                        new[key] = [str(built), winreg.REG_SZ]
                    continue
                images = frames(item, files)
                hot = [x * 24 / images[0].width for x in item["hotspot"]]
                icons = [cur(img, hot) for img in images]
                path = folder / (role + (".cur" if len(icons) == 1 else ".ani"))
                path.write_bytes(
                    icons[0]
                    if len(icons) == 1
                    else ani(icons, max(1, round(item.get("period", 80) * 0.06)))
                )
                new[key] = [str(path), winreg.REG_SZ]

        def update(values):
            for key, v in values.items():
                if v:
                    winreg.SetValueEx(reg, key, 0, v[1], v[0])
                elif value(key) != None:
                    winreg.DeleteValue(reg, key)
            if not ctypes.windll.user32.SystemParametersInfoW(0x57, 0, None, 2):
                raise OSError("SPI_SETCURSORS")

        try:
            update(new)
        except Exception:
            update(old)
            raise
        if m:
            active.update(theme=new, previous=previous)
        else:
            active.pop("theme", None)
            active.pop("previous", None)


def mac_cursor(m, files, active):
    if m:
        source = SERVICE / "MochiraService.app/Contents/Resources/Cursors.plist"
        catalog = plistlib.loads(source.read_bytes())
        for key, item in m["cursor"].items():
            if key not in catalog["assets"]:
                continue
            imgs = frames(item, files)
            if len(imgs) > 24:
                raise ValueError("macOS supports up to 24 frames")
            strips = []
            for size in (24, 48, 120):
                strip = Image.new("RGBA", (size, size * len(imgs)))
                for i, img in enumerate(imgs):
                    strip.paste(img.resize((size, size)), (0, i * size))
                strips.append(png(strip))
            x, y = [v * 24 / imgs[0].width for v in item["hotspot"]]
            catalog["assets"][key] = dict(
                x=x,
                y=y,
                frames=len(imgs),
                duration=item.get("period", 80) / 1000 if len(imgs) > 1 else 0,
                images=strips,
            )
        atomic(CONFIG / "community.plist", plistlib.dumps(catalog, fmt=plistlib.FMT_BINARY))
    with socket.socket(socket.AF_UNIX) as sock:
        sock.settimeout(5)
        sock.connect(str(Path(tempfile.gettempdir()) / "mochira-v1.sock"))
        sock.sendall(
            (json.dumps(dict(v=1, id=1, op="community" if m else "restore", args={})) + "\n").encode()
        )
        reply = json.loads(sock.makefile().readline())
        if reply.get("error"):
            raise ValueError(reply["error"])


def apply(part, path, active):
    if path:
        m, files, doc, data, timeline = read(Path(path))
        if part not in m:
            raise ValueError("Missing " + part)
    else:
        m, files, data = None, {}, b""
    if part == "cursor":
        {"win32": windows_cursor, "darwin": mac_cursor}.get(sys.platform, linux_cursor)(m, files, active)
    elif sys.platform.startswith("linux"):
        subprocess.run(
            [SERVICE / "mochiractl", "set-profile" if data else "reset-profile"],
            input=data,
            check=True,
            stdout=subprocess.PIPE,
            timeout=6,
        )
    elif sys.platform == "win32":
        from pack import native_windows

        profile = CONFIG / "profile.bin"
        old = profile.read_bytes() if profile.exists() else None
        if data:
            atomic(profile, native_windows(data, timeline, doc, files))
        else:
            profile.unlink(missing_ok=True)
        try:
            subprocess.run(
                [SERVICE / "MochiraCtl.exe", "reload"], check=True, timeout=6, stdout=subprocess.PIPE
            )
        except Exception:
            if old is None:
                profile.unlink(missing_ok=True)
            else:
                atomic(profile, old)
            subprocess.run([SERVICE / "MochiraCtl.exe", "reload"], timeout=6, stdout=subprocess.PIPE)
            raise
    elif data:
        atomic(CONFIG / "profile.bin", data)
    else:
        (CONFIG / "profile.bin").unlink(missing_ok=True)
    active[part] = path


def action(args):
    op, file = args.operation, args.input
    if op == "raster":
        data = file.read_bytes()
        if file.suffix.lower() == ".svg":
            # Accept a tiny SVG subset only. Re-serialize the parsed tree so
            # the rasterizer never sees XML directives or external resources.
            import xml.etree.ElementTree as ET

            if len(data) > 2 << 20 or "<!" in data.decode("utf8"):
                raise ValueError("SVG declarations disallowed")
            tree = ET.fromstring(data.decode("utf8"))
            for element in tree.iter():
                if element.tag.split("}")[-1] not in (
                    "svg",
                    "g",
                    "path",
                    "rect",
                    "circle",
                    "polygon",
                    "ellipse",
                    "line",
                    "polyline",
                ) or any(
                    k.endswith(("href", "style")) or "url" in v.lower()
                    for k, v in element.attrib.items()
                ):
                    raise ValueError("Only self-contained SVG paths and shapes")
            ET.register_namespace("", "http://www.w3.org/2000/svg")
            svg = ET.tostring(tree, encoding="utf8")
            if sys.platform.startswith("linux"):
                import gi, cairo

                gi.require_version("Rsvg", "2.0")
                from gi.repository import Rsvg
                import io

                surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, 128, 128)
                rect = Rsvg.Rectangle()
                rect.width = rect.height = 128
                Rsvg.Handle.new_from_data(svg).render_document(cairo.Context(surface), rect)
                buf = io.BytesIO()
                surface.write_to_png(buf)
                data = buf.getvalue()
            else:
                import resvg_py

                data = resvg_py.svg_to_bytes(svg_string=svg.decode(), width=128, height=128)
        atomic(args.output, png(picture(data)))
        return True
    if op == "import":
        return store(file, args.sha256)
    if op == "trial" and args.part != "motion":
        raise ValueError("Trial supports --part motion")
    active = state()
    if op == "list":
        return dict(
            active=active,
            items=[dict(path=str(p), manifest=read(p)[0]) for p in sorted(LIB.glob("*.mochira"))],
        )
    if op == "reset":
        parts = [k for k in ("motion", "cursor") if active.get(k) and args.part in ("bundle", k)]
        path = None
    else:
        if file.resolve().parent != LIB.resolve() or file.suffix != ".mochira" or file.is_symlink():
            raise ValueError("Import first")
        if op == "uninstall":
            if str(file.resolve()) in active.values():
                raise ValueError("Active version")
            file.unlink()
            return True
        if op == "export":
            with args.output.open("xb") as out:
                out.write(file.read_bytes())
            return True
        m = read(file)[0]
        parts = [k for k in ("motion", "cursor") if k in m] if args.part == "bundle" else [args.part]
        path = str(file.resolve())
    before = active.copy()
    changed = []
    try:
        for k in parts:
            apply(k, path, active)
            changed.append(k)
        # A cursor change during a trial must not cancel animation restoration.
        if "motion" in changed:
            active["revision"] = uuid.uuid4().hex
        atomic(STATE, json.dumps(active).encode())
    except Exception:
        for k in reversed(changed):
            apply(k, before.get(k), active)
        raise
    if op == "trial":
        time.sleep(30)
        current = state()
        if current.get("revision") == active.get("revision"):
            active = current
            for k in changed:
                apply(k, before.get(k), active)
            atomic(STATE, json.dumps(active).encode())
    return active
