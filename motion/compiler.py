"""Compile data once, never evaluate user code during input."""

import json
import math
import struct
from pathlib import Path

from jsonschema import Draft202012Validator

ROOT = Path(__file__).parent
PHASES = ("press", "hold", "drag", "release")
DEFAULT = dict(scale=1, tint=0, opacity=1, rotation=0, x=0, y=0, radius=0, width=0, frame=0)
LIMITS = dict(
    scale=(0.5, 1.5),
    tint=(0, 1),
    opacity=(0, 1),
    rotation=(-360, 360),
    x=(-256, 256),
    y=(-256, 256),
    radius=(0, 256),
    width=(0, 32),
    frame=(0, 127),
)


def validate(kind, value):
    version = 2 if kind == "motion" and isinstance(value, dict) and value.get("version") == 2 else 1
    schema = json.loads((ROOT / "schemas" / f"{kind}-v{version}.json").read_text())
    error = next(Draft202012Validator(schema).iter_errors(value), None)
    if error:
        raise ValueError(f"{kind}{error.json_path}: {error.message[:200]}")


def ease(e, t):
    if isinstance(e, list):

        def cubic(x, y, u):
            return 3 * x * u * (1 - u) ** 2 + 3 * y * u * u * (1 - u) + u**3

        lo, hi = 0.0, 1.0
        for _ in range(20):
            mid = (lo + hi) / 2
            if cubic(e[0], e[2], mid) < t:
                lo = mid
            else:
                hi = mid
        return cubic(e[1], e[3], mid)
    if t == 1:
        return 1
    if e == "outSine":
        return math.sin(t * math.pi / 2)
    if e == "outElastic":
        return 1 if t == 1 else 1 - 2 ** (-10 * t) * math.cos(20 * math.pi * t / 3)
    if e == "outBack":
        return 1 + 2.70158 * (t - 1) ** 3 + 1.70158 * (t - 1) ** 2
    if e == "outBounce":
        for bound, offset, c in [(1, 0, 0), (2, 1.5, 0.75), (2.5, 2.25, 0.9375), (3, 2.625, 0.984375)]:
            if t < bound / 2.75:
                return 7.5625 * (t - offset / 2.75) ** 2 + c
    return 1 - (1 - t) ** {"linear": 1, "outQuad": 2, "outCubic": 3, "outQuint": 5}[e]


def mix(a, b, t):
    if isinstance(a, str):
        return "#" + "".join(
            "%02X" % min(255, max(0, round(int(a[i : i + 2], 16) * (1 - t) + int(b[i : i + 2], 16) * t)))
            for i in (1, 3, 5)
        )
    return a + (b - a) * t


def sample(state, prev, t):
    result = {}
    for prop, initial in prev.items():
        end = state.get(prop, initial)
        value = mix(initial, end, t)
        last = 0
        for key in state.get("tracks", {}).get(prop, []):
            frame = key["time"] / max(1, state.get("duration", 0))
            value = key["value"] if key["value"] != "current" else prev[prop]
            if frame > t:
                value = mix(
                    initial, value, ease(key.get("easing", "linear"), (t - last) / (frame - last))
                )
                break
            initial, last = value, frame
        if prop in LIMITS:
            low, high = LIMITS[prop]
            value = round(max(low, min(high, value)), 5)
        result[prop] = value
    return result


def check_tracks(state):
    for prop, keys in state.get("tracks", {}).items():
        last = -1
        for key in keys:
            v = key["value"]
            valid = (
                isinstance(v, str) and v.startswith("#")
                if prop == "color"
                else isinstance(v, (int, float)) and LIMITS[prop][0] <= v <= LIMITS[prop][1]
            )
            if not (valid or (v == "current" and key["time"] == 0)) or not last < key[
                "time"
            ] <= state.get("duration", 0):
                raise ValueError(f'{prop} at {key["time"]} ms')
            last = key["time"]


def compile_cursor(doc):
    validate("motion", doc)
    effects = doc.get("effects", [])
    for kind, prop, default, limit in [("particles", "count", 24, 256), ("trail", "length", 16, 128)]:
        if sum(x.get(prop, default) for x in effects if x["type"] == kind) > limit:
            raise ValueError(f"{kind} budget exceeded")
    profile = bytearray(b"MOT1")
    timeline = {}
    # Keep the layout synchronized with the native MOT1 readers. Each branch
    # has four 329-byte blocks, followed by no trailing data.
    for mask, button in enumerate(("left", "right", "both"), 1):
        states = dict(doc["states"], **doc.get("branches", {}).get(button, {}))
        for name, state in states.items():
            if ("loop" in state and name not in ("hold", "drag")) or (
                "inherit" in state and name != "drag"
            ):
                raise ValueError(name + ": invalid loop or inheritance")
            check_tracks(state)
        enabled = any(mask & (1 if b == "left" else 2) for b in doc.get("buttons", ["left", "right"]))
        neutral = dict(DEFAULT, color=doc.get("color", "#FF66AA"))
        prev = neutral
        timeline[button] = {}
        for name in (*PHASES, "idle", "cancel"):
            state = states.get(name, {}) if enabled else {}
            if state.get("inherit"):
                state = states.get("hold", {})
            if name in ("release", "cancel"):
                state = dict(neutral, **state)
            duration = state.get("duration", 150 if name == "release" else 0)
            if duration == 0 and "loop" in state:
                raise ValueError("Zero duration loop")
            frames = [sample(state, prev, i / 64 if duration else 1) for i in range(65)]
            if name in ("release", "cancel"):
                frames[-1] = neutral
            if name in PHASES:
                profile.extend(struct.pack("<HBB", duration, state.get("loop", 1), int(enabled)))
                for f in frames:
                    profile.extend(
                        bytes([round(f["scale"] * 100), round(f["tint"] * 255)])
                        + bytes.fromhex(f["color"][1:])
                    )
            timeline[button][name] = dict(duration=duration, loop=state.get("loop", 1), frames=frames)
            if name != "drag":
                prev = frames[-1]
    return bytes(profile), timeline


def prepare(doc):
    """Resolve editor flags once. Never mutate the source document on import."""
    if isinstance(doc, dict) and "cursorIndex" in doc:
        raise ValueError("cursorIndex is reserved for compiled previews")
    if not isinstance(doc, dict) or doc.get("version") != 2:
        return doc
    validate("motion", doc)
    cursors = [x for x in doc["layers"] if x["type"] == "cursor"]
    effects = [x for x in doc["layers"] if x["type"] != "cursor"]
    if len(cursors) > 1 or len(effects) > 8:
        raise ValueError("At most one cursor and eight effect layers")
    if sum(len(x.get("textures", [])) for x in effects) > 32:
        raise ValueError("Sprite frame budget exceeded")
    result = dict(version=1, states={}, **{k: doc[k] for k in ("name", "color", "buttons") if k in doc})
    for layer in cursors:
        if not layer.get("hidden"):
            result.update(states=layer["states"], branches=layer.get("branches", {}))
    resolved = []
    order = None
    for layer in doc["layers"]:
        if layer["type"] == "cursor":
            order = len(resolved)
            continue
        if layer.get("hidden"):
            continue
        fx = dict(layer)
        fx.setdefault("duration", 500)
        fx.setdefault("trigger", "drag" if fx["type"] == "trail" else "press")
        fx.setdefault("delay", 0)
        fx.setdefault("buttons", ["left", "right", "both"])
        duration = fx["duration"]
        # Validate key times, types and ranges with the same code as cursor tracks.
        state = dict(duration=duration, tracks=fx.pop("tracks", {}))
        check_tracks(state)
        start = dict(
            DEFAULT, color=fx.get("color", doc.get("color", "#FF66AA")), width=fx.get("width", 3)
        )
        state.update(
            radius=fx.get("radius", 76), opacity=0, frame=max(0, len(fx.get("textures", [])) - 1)
        )
        fx["samples"] = [sample(state, start, i / 64) for i in range(65)]
        resolved.append(fx)
    return dict(result, effects=resolved, cursorIndex=len(resolved) if order is None else order)


def compile_motion(doc):
    return compile_prepared(prepare(doc))


def compile_prepared(doc):
    if "cursorIndex" not in doc:
        return compile_cursor(doc)
    cursor = {k: v for k, v in doc.items() if k not in ("cursorIndex", "effects")}
    # Reuse v1 aggregate budgets without passing v2-only keys to its validator.
    cursor["version"] = 1
    cursor["effects"] = [
        {k: v for k, v in fx.items() if k in ("type", "count", "length", "textures")}
        for fx in doc["effects"]
    ]
    return compile_cursor(cursor)


def windows_profile(base, timeline, prepared, texture):
    """MOT2 = MOT1 projection + sampled transforms + bounded RGBA atlas."""
    if "cursorIndex" not in prepared:
        return base

    def frame(f):
        return struct.pack(
            "<5h8B",
            *(round(f[k]) for k in ("x", "y", "rotation", "radius", "width")),
            round(f["scale"] * 100),
            round(f["opacity"] * 255),
            *bytes.fromhex(f["color"][1:]),
            round(f["frame"]),
            round(f["tint"] * 255),
            0,
        )

    layers = prepared["effects"]
    atlas = []
    body = bytearray()
    for branch in ("left", "right", "both"):
        for phase in PHASES:
            for f in timeline[branch][phase]["frames"]:
                body.extend(frame(f))
    for fx in layers:
        paths = fx.get("textures", [])
        buttons = sum(
            bit for key, bit in [("left", 1), ("right", 2), ("both", 4)] if key in fx["buttons"]
        )
        body.extend(
            struct.pack(
                "<4B5H2B",
                ("ripple", "particles", "trail", "sprite").index(fx["type"]),
                (*PHASES, "idle", "cancel").index(fx["trigger"]),
                buttons,
                len(paths),
                fx["delay"],
                fx["duration"],
                fx.get("count", 24),
                fx.get("length", 16),
                fx.get("seed", 7),
                len(atlas),
                0,
            )
        )
        for f in fx["samples"]:
            body.extend(frame(f))
        atlas.extend(texture(path) for path in paths)
    return (
        b"MOT2"
        + base
        + bytes([len(layers), prepared["cursorIndex"], len(atlas), 0])
        + body
        + b"".join(atlas)
    )
