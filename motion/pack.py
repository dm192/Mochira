"""Untrusted .mochira input boundary. Never unpack using archive paths directly."""

import argparse
import base64
import hashlib
import io
import json
import math
import os
from pathlib import Path, PurePosixPath
import re
import stat
import sys
import tempfile
import zipfile
from PIL import Image
from compiler import ROOT, compile_prepared, prepare, windows_profile, validate

MIB = 1024 * 1024
ROLES = json.loads((ROOT / "roles.json").read_text())["roles"]
VERSION = (0, 3, 0)


def load(data):
    def unique(pairs):
        result = dict(pairs)
        if len(result) != len(pairs):
            raise ValueError("Duplicate JSON key")
        return result

    def number(v):
        n = float(v)
        if not math.isfinite(n):
            raise ValueError("Invalid number")
        return n

    return json.loads(
        data.decode("utf8"), object_pairs_hook=unique, parse_float=number, parse_constant=number
    )


def safe(name):
    if len(name) > 200 or not re.fullmatch(
        r"[A-Za-z0-9][A-Za-z0-9_.-]*(/[A-Za-z0-9][A-Za-z0-9_.-]*)*", name
    ):
        raise ValueError("Unsafe path")
    for part in PurePosixPath(name).parts:
        if part.endswith(".") or re.fullmatch(
            r"(?i)con|prn|aux|nul|com[0-9]|lpt[0-9]", part.split(".")[0]
        ):
            raise ValueError("Reserved path")
    if name not in ("manifest.json", "LICENSE", "ATTRIBUTION.md") and not re.fullmatch(
        r"(cursors|textures|preview)/.+\.png|motions/.+\.json", name
    ):
        raise ValueError("Unexpected file " + name)


def picture(data):
    with Image.open(io.BytesIO(data), formats=["PNG"]) as image:
        if max(image.size) > 2048 or image.is_animated:
            raise ValueError("Expected a single PNG up to 2048px")
        rgba = image.convert("RGBA")
        if not rgba.getbbox():
            raise ValueError("Invisible image")
        return rgba


def png(image):
    data = io.BytesIO()
    image.save(data, "PNG")
    return data.getvalue()


def read(file):
    if Path(file).stat().st_size > 50 * MIB:
        raise ValueError("Archive exceeds 50 MiB")
    files = {}
    dimensions = {}
    seen = set()
    pixels = total = 0
    with zipfile.ZipFile(file) as archive:
        if len(archive.infolist()) > 2048:
            raise ValueError("Too many files")
        for info in archive.infolist():
            name = info.filename
            safe(name)
            key = name.lower()
            if (
                info.orig_filename != name
                or key in seen
                or stat.S_IFMT(info.external_attr >> 16) not in (0, stat.S_IFREG)
                or info.flag_bits & 1
                or info.compress_type not in (0, 8)
                or info.file_size > 16 * MIB
            ):
                raise ValueError("Invalid ZIP entry " + name)
            seen.add(key)
            total += info.file_size
            if total > 200 * MIB:
                raise ValueError("Uncompressed size exceeded")
            data = archive.read(info)
            if name.endswith(".png"):
                image = picture(data)
                dimensions[name] = image.size
                pixels += image.width * image.height
                if pixels > 32 * 1024 * 1024:
                    raise ValueError("Texture memory exceeded")
            else:
                if len(data) > 512 * 1024:
                    raise ValueError("Metadata too large")
                if not data.decode("utf8").strip():
                    raise ValueError("Empty metadata")
                if name.endswith(".json"):
                    load(data)
            files[name] = data
    for key in seen:
        if any(str(p) in seen for p in PurePosixPath(key).parents):
            raise ValueError("Path conflict")
    if not {"manifest.json", "LICENSE", "ATTRIBUTION.md"} <= files.keys():
        raise ValueError("Missing metadata")
    m = load(files["manifest.json"])
    validate("manifest", m)
    if any(m[k].endswith("\n") for k in ("id", "version")):
        raise ValueError("Invalid identity")
    for credit in m.get("attributions", []):
        if credit["path"] not in files:
            raise ValueError("Missing attribution target")
    if ("motion" in m) != (m["type"] != "cursor") or ("cursor" in m) != (m["type"] != "motion"):
        raise ValueError("Manifest type does not match contents")
    roles = m.get("cursor", {})
    if roles and set(roles) != set(ROLES) and m.get("inherit") != "Mochira":
        raise ValueError("Incomplete theme must declare inheritance")

    def require(path, prefix):
        if path not in files or not path.startswith(prefix + "/"):
            raise ValueError("Missing asset " + path)

    frame_count = 0
    for role, item in roles.items():
        if role not in ROLES or ("frames" in item) == ("image" in item):
            raise ValueError("Invalid role " + role)
        sides = set()
        for path in item.get("frames", [item.get("image")]):
            require(path, "cursors")
            frame_count += 1
            if frame_count > 2500:
                raise ValueError("Cursor frame budget exceeded")
            width, height = dimensions[path]
            sides.add(width)
            if width != height or width > 512 or max(item["hotspot"]) >= width or len(sides) != 1:
                raise ValueError("Invalid size or hotspot " + role)
    doc = {}
    if "motion" in m:
        require(m["motion"], "motions")
        doc = load(files[m["motion"]])
    if "motion" in m:
        doc = prepare(doc)
        if "cursorIndex" in doc:
            if tuple(map(int, m.get("minimumAppVersion", "0.0.0").split("."))) < (0, 3, 0):
                raise ValueError("Motion v2 requires minimumAppVersion >= 0.3.0")
            doc["version"] = 2
    profile, timeline = compile_prepared(doc if "motion" in m else dict(version=1, states={}))
    for fx in doc.get("effects", []):
        if fx["type"] == "sprite" and not fx.get("textures"):
            raise ValueError("Sprite requires textures")
        for name in fx.get("textures", []):
            require(name, "textures")
    return m, files, doc, profile, timeline


def build(project, dest):
    project = Path(project)
    if dest.resolve().is_relative_to(project.resolve()):
        raise ValueError("Choose an output outside the project")
    with tempfile.TemporaryDirectory(dir=dest.parent) as td:
        stage = Path(td) / "new.zip"
        with zipfile.ZipFile(stage, "w", zipfile.ZIP_DEFLATED) as z:
            for path in sorted(project.rglob("*")):
                if path.is_symlink():
                    raise ValueError("Links not accepted")
                if not path.is_file() or path.resolve() == dest.resolve():
                    continue
                name = path.relative_to(project).as_posix()
                safe(name)
                if path.stat().st_size > 16 * MIB:
                    raise ValueError(name)
                info = zipfile.ZipInfo(name)
                info.compress_type = zipfile.ZIP_DEFLATED
                z.writestr(info, path.read_bytes())
        m = read(stage)[0]
        os.replace(stage, dest)
        return m


def init(folder, template):
    doc = load((ROOT / "templates" / f"{template}.json").read_bytes())
    (folder / "motions").mkdir(parents=True)
    m = dict(
        formatVersion=1,
        id="local." + template,
        name=doc["name"],
        version="1.0.0",
        author="Creator",
        type="motion",
        motion="motions/default.json",
        license="All rights reserved",
        minimumAppVersion="0.3.0" if doc["version"] == 2 else "0.2.0",
    )
    for path, value in [("manifest.json", m), (m["motion"], doc)]:
        (folder / path).write_text(json.dumps(value, indent=2) + "\n")
    (folder / "LICENSE").write_text(m["license"])
    (folder / "ATTRIBUTION.md").write_text("Mochira Motion template adapted by Creator.")


def preview(file, *, role_thumbnails=False):
    m, files, doc, _, timeline = read(file)
    names = set(name for effect in doc.get("effects", []) for name in effect.get("textures", []))
    cover = None
    if "default" in m.get("cursor", {}):
        item = m["cursor"]["default"]
        cover = item.get("frames", [item.get("image")])[0]
        names.update(item.get("frames", [item.get("image")]))
    images = {}
    for name in sorted(names):
        image = picture(files[name])
        image.thumbnail((128, 128))
        images[name] = base64.b64encode(png(image)).decode()
    if role_thumbnails:
        # First frames only. Reserve the existing 4 MiB budget for playback.
        remaining = (4 << 20) - sum(map(len, images.values()))
        for role in m.get("cursor", {}).values():
            name = role.get("image") or role.get("frames", [None])[0]
            if name and name not in images:
                image = picture(files[name])
                image.thumbnail((64, 64))
                encoded = base64.b64encode(png(image)).decode()
                if len(encoded) <= remaining:
                    images[name] = encoded
                    remaining -= len(encoded)
    return dict(
        manifest=m,
        motion=doc,
        timeline=timeline,
        images=images,
        cover=images.get(cover, ""),
        license=files["LICENSE"].decode(),
        credits=files["ATTRIBUTION.md"].decode(),
    )


def digest(file):
    return hashlib.sha256(Path(file).read_bytes()).hexdigest()


def edit_project(archive, destination):
    """Create an editable copy only after validating the whole archive."""
    m, files, doc, _, _ = read(archive)
    if destination.exists():
        raise FileExistsError(destination)
    with tempfile.TemporaryDirectory(dir=destination.parent) as folder:
        stage = Path(folder) / "project"
        # Studio has fixed source paths. Preserve metadata and all credits, and
        # never resolve project files relative to an archive-supplied root.
        source = "motions/default.json"
        if m.get("motion") != source:
            if any(n.casefold() == source for n in files):
                raise ValueError("Conflicting Studio motion path")
            if "motion" in m:
                old = m["motion"]
                files[source] = files.pop(old)
                m["motion"] = source
                for entry in m.get("attributions", []):
                    if entry["path"] == old:
                        entry["path"] = source
            else:
                files[source] = (ROOT / "templates/empty.json").read_bytes()
        files["manifest.json"] = json.dumps(m, indent=2).encode()
        for name, value in files.items():
            safe(name)
            path = stage / name
            path.parent.mkdir(parents=True, exist_ok=True)
            with path.open("xb") as output:
                output.write(value)
        stage.rename(destination)
    return m


def native_windows(data, timeline, doc, files):
    def texture(name):
        if name not in files:
            raise ValueError("Compile sprite layers from a validated .mochira package")
        return picture(files[name]).resize((64, 64), Image.Resampling.LANCZOS).tobytes()

    return windows_profile(data, timeline, doc, texture)


def main():
    cli = argparse.ArgumentParser(prog="mochira-pack")
    cli.add_argument(
        "operation",
        choices=[
            "init",
            "edit",
            "build",
            "validate",
            "preview",
            "inspect",
            "import",
            "compile",
            "export",
            "activate",
            "reset",
            "trial",
            "list",
            "uninstall",
            "raster",
        ],
    )
    cli.add_argument("input", type=Path, nargs="?")
    cli.add_argument("output", type=Path, nargs="?")
    cli.add_argument(
        "--template",
        default="classic",
        choices=[
            "classic",
            "empty",
            "sparkle",
            "ripple",
            "comet",
            "minimal",
            "wave",
            "tail",
            "bloom",
            "burst",
            "bounce",
            "shrink",
        ],
    )
    cli.add_argument("--target", choices=["mot1", "mot2"], default="mot1")
    cli.add_argument("--sha256")
    cli.add_argument("--part", choices=["motion", "cursor", "bundle"], default="bundle")
    args = cli.parse_args()
    op, file = args.operation, args.input
    if op == "edit":
        return edit_project(file, args.output)
    if op == "init":
        init(file, args.template)
        return True
    if op == "build":
        return build(file, args.output or file.with_suffix(".mochira"))
    if op == "compile":
        if file.suffix == ".mochira":
            _, files, doc, data, timeline = read(file)
        else:
            files = {}
            doc = prepare(load(file.read_bytes()))
            data, timeline = compile_prepared(doc)
        if args.target == "mot2":
            data = native_windows(data, timeline, doc, files)
        if args.output:
            args.output.write_bytes(data)
        return timeline
    if op in ("validate", "preview", "inspect"):
        with tempfile.TemporaryDirectory() as td:
            if file.is_dir():
                temp = Path(td) / "pack"
                build(file, temp)
                file = temp
            return preview(file) if op == "preview" else read(file)[0]
    from library import action

    return action(args)


if __name__ == "__main__":
    try:
        print(json.dumps(main(), separators=(",", ":")))
    except Exception as exc:
        sys.exit(str(exc)[:500])
