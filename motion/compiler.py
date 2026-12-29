"""Motion v1. Compile data once, never evaluate user code during input."""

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
    schema = json.loads((ROOT / "schemas" / f"{kind}-v1.json").read_text())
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
            "%02X"
            % min(255, max(0, round(int(a[i : i + 2], 16) * (1 - t) + int(b[i : i + 2], 16) * t)))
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


def compile_motion(doc):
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
                        raise ValueError(f'{button}.{name}.{prop} at {key["time"]} ms')
                    last = key["time"]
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
