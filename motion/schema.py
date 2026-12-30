"""Generate the offline JSON Schemas and bundled editable examples."""

import json
from pathlib import Path

ROOT = Path(__file__).parent
STATES = ("press", "hold", "drag", "release", "idle", "cancel")
EASING = ["linear", "outSine", "outQuad", "outCubic", "outQuint", "outBack", "outElastic", "outBounce"]


def obj(props, required=()):
    return dict(type="object", properties=props, required=list(required), additionalProperties=False)


def number(low, high, integer=False):
    return dict(type="integer" if integer else "number", minimum=low, maximum=high)


def array(item, n, minimum=1):
    return dict(type="array", items=item, minItems=minimum, maxItems=n)


def save(path, data):
    (ROOT / path).write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf8")


text = dict(type="string", minLength=1, maxLength=128)
color = dict(type="string", pattern="^#[0-9a-fA-F]{6}$")
time = number(0, 10000, True)
ranges = {
    "scale": (0.5, 1.5),
    "tint": (0, 1),
    "opacity": (0, 1),
    "rotation": (-360, 360),
    "x": (-256, 256),
    "y": (-256, 256),
    "radius": (0, 256),
    "width": (0, 32),
    "frame": (0, 127),
}
frame = obj(
    dict(
        time=time,
        value={"anyOf": [number(-360, 360), {"const": "current"}, color]},
        easing={"oneOf": [{"enum": EASING}, array(number(0, 1), 4, 4)]},
    ),
    ["time", "value"],
)
props = {k: number(*bounds) for k, bounds in ranges.items()}
props["color"] = color
state = obj(
    dict(
        **props,
        duration=time,
        inherit={"enum": ["hold"]},
        loop=number(0, 255, True),
        tracks=obj({k: array({"$ref": "#/$defs/key"}, 128) for k in props})
    )
)
states = obj({k: {"$ref": "#/$defs/state"} for k in STATES})
effect = obj(
    dict(
        type={"enum": ["ripple", "particles", "trail", "sprite"]},
        color=color,
        count=number(1, 256, True),
        length=number(1, 128, True),
        speed=number(0, 512),
        direction=number(-360, 360),
        life=number(1, 5000, True),
        seed=number(0, 65535, True),
        spacing=number(1, 64),
        decay=number(0, 1),
        radius=number(1, 256),
        width=number(1, 32),
        textures=array(text, 128),
    ),
    ["type"],
)
motion = obj(
    {
        "$schema": text,
        "version": {"const": 1},
        "name": text,
        "color": color,
        "buttons": dict(**array({"enum": ["left", "right"]}, 2), uniqueItems=True),
        "states": states,
        "branches": obj({k: states for k in ["left", "right", "both"]}),
        "effects": array(effect, 8, 0),
    },
    ["version", "states"],
)
motion["$defs"] = dict(key=frame, state=state)
cursor = obj(
    dict(
        image=text,
        frames=array(text, 128),
        hotspot=array(number(0, 511), 2, 2),
        period=number(16, 10000, True),
    ),
    ["hotspot"],
)
manifest = obj(
    dict(
        formatVersion={"const": 1},
        id=dict(type="string", pattern="^[a-z][a-z0-9-]{0,30}([.][a-z][a-z0-9-]{0,30}){1,3}$"),
        name=text,
        version=dict(type="string", pattern="^(0|[1-9][0-9]{0,4})([.](0|[1-9][0-9]{0,4})){2}$"),
        type={"enum": ["cursor", "motion", "bundle"]},
        author=text,
        license=text,
        minimumAppVersion=dict(type="string", pattern="^[0-9]{1,5}([.][0-9]{1,5}){2}$"),
        description=dict(
            type="object", maxProperties=10, additionalProperties=dict(type="string", maxLength=2048)
        ),
        names=dict(type="object", maxProperties=10, additionalProperties=text),
        tags=array(text, 12, 0),
        inherit={"const": "Mochira"},
        cursor=dict(type="object", minProperties=1, maxProperties=49, additionalProperties=cursor),
        motion=text,
        attributions=array(
            obj(
                dict(path=text, author=text, license=text, source=text, changes=text),
                ["path", "author", "license"],
            ),
            128,
            0,
        ),
    ),
    ["formatVersion", "id", "name", "version", "type", "author", "license"],
)
for name, value in [("motion", motion), ("manifest", manifest)]:
    value["$schema"] = "https://json-schema.org/draft/2020-12/schema"
    save("schemas/" + name + "-v1.json", value)
classic = dict(
    version=1,
    name="Classic Bounce",
    color="#FF66AA",
    buttons=["left", "right"],
    states={
        "press": dict(
            duration=800,
            tracks={
                k: [dict(time=0, value=a), dict(time=800, value=b, easing="outQuint")]
                for k, a, b in [("scale", 1, 0.9), ("tint", 0, 1)]
            },
        ),
        "hold": dict(scale=0.9, tint=1),
        "drag": dict(inherit="hold"),
        "release": dict(
            duration=500,
            tracks={
                k: [dict(time=0, value="current"), dict(time=500, value=b, easing=e)]
                for k, b, e in [("scale", 1, "outElastic"), ("tint", 0, "outQuint")]
            },
        ),
    },
)
save("templates/classic.json", classic)
for name, kind in [("ripple", "ripple"), ("sparkle", "particles"), ("comet", "trail")]:
    save("templates/" + name + ".json", dict(classic, name=name.title(), effects=[dict(type=kind)]))
save(
    "templates/minimal.json",
    dict(
        version=1,
        name="Minimal",
        states=dict(press=dict(duration=120, tint=0.5), release=dict(duration=160)),
    ),
)
save("templates/empty.json", dict(version=1, name="Empty", states={}))

# Layer order defines back-to-front compositing. The cursor layer owns
# the original branch state machine so it can be projected to MOT1.
common = dict(name=text, hidden={"type": "boolean"}, locked={"type": "boolean"})
cursor = obj(
    dict(**common, type={"const": "cursor"}, states=states, branches=motion["properties"]["branches"]),
    ["type", "states"],
)
fx = obj(
    {
        **effect["properties"],
        **common,
        "trigger": {"enum": list(STATES)},
        "delay": time,
        "duration": number(1, 10000, True),
        "buttons": array({"enum": ["left", "right", "both"]}, 3),
        "tracks": state["properties"]["tracks"],
    },
    ["type"],
)
v2 = obj(
    dict(
        **{k: motion["properties"][k] for k in ("$schema", "name", "color", "buttons")},
        version={"const": 2},
        layers=array({"oneOf": [cursor, fx]}, 9)
    ),
    ["version", "layers"],
)
v2["$schema"] = motion["$schema"]
v2["$defs"] = motion["$defs"]
save("schemas/motion-v2.json", v2)
ring = dict(type="ripple", trigger="press", duration=420, radius=76, width=3)
burst = dict(type="particles", trigger="release", duration=600, count=16, seed=7)
trail = dict(type="trail", trigger="drag", duration=1200, length=16)
for key, layers in {
    "shrink": [
        dict(
            type="cursor",
            states={"press": dict(duration=140, scale=0.88, tint=0.7), "release": dict(duration=180)},
        )
    ],
    "bounce": [dict(type="cursor", states=classic["states"])],
    "wave": [ring],
    "burst": [burst],
    "tail": [trail],
    "bloom": [ring, dict(type="cursor", states=classic["states"]), trail, burst],
}.items():
    save("templates/" + key + ".json", dict(version=2, name=key.title(), layers=layers))
