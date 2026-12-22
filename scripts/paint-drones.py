"""Paints the mining drone's model once for every skin.

    python scripts/paint-drones.py work/DroneBody.glb meshes/drones [DroneBee ...]

It takes the model and the -shade.png that scripts/bake-drone.py makes, and writes
DroneBody.glb (no skin) and one GLB per skin, named by its id in Shared/Cosmetics. The
shape stays the same: only the texture changes. Every dot of the texture knows where on
the drone it is, so patterns such as stripes and scales run on across the panels.

Units are studs with the middle of the drone at zero. It looks along -Z.
Needs numpy and Pillow.
"""

import io
import json
import struct
import sys

import numpy as np
from PIL import Image

SIZE = 1024
FINE = SIZE * 2  # painted twice as big, then made smaller for smooth edges
MOTORS = [(-2.37, 0.75, -2.02), (2.37, 0.75, -2.02), (-2.6, 1.55, 2.26), (2.6, 1.55, 2.26)]
DRILL = np.array([0, -1.87, -3.43])  # its tip
DRILL_AXIS = np.array([0, 0.616, 0.788])

source, folder = sys.argv[1:3]
only = sys.argv[3:]


# The model -------------------------------------------------------------------------

raw = open(source, "rb").read()
json_size = struct.unpack("<I", raw[12:16])[0]
gltf = json.loads(raw[20 : 20 + json_size])
blob = raw[28 + json_size :]


def view(index):
    v = gltf["bufferViews"][index]
    start = v.get("byteOffset", 0)
    return blob[start : start + v["byteLength"]]


def read(index):
    a = gltf["accessors"][index]
    kind = {5126: np.float32, 5123: np.uint16, 5125: np.uint32}[a["componentType"]]
    wide = {"VEC3": 3, "VEC2": 2, "SCALAR": 1}[a["type"]]
    return np.frombuffer(view(a["bufferView"]), kind, a["count"] * wide).reshape(-1, wide)


shape = gltf["meshes"][0]["primitives"][0]
points = read(shape["attributes"]["POSITION"])
uvs = read(shape["attributes"]["TEXCOORD_0"])
faces = read(shape["indices"]).reshape(-1, 3).astype(int)
image_view = gltf["images"][0]["bufferView"]
old = Image.open(io.BytesIO(view(image_view))).convert("RGB").resize((FINE, FINE), Image.BICUBIC)
old = np.asarray(old, np.float32) / 255
shade = Image.open(source.replace(".glb", "-shade.png")).convert("L").resize((FINE, FINE), Image.BICUBIC)
shade = np.asarray(shade, np.float32) / 255

# Where on the drone each dot of the texture is.
where = np.zeros((FINE, FINE, 3), np.float32)
used = np.zeros((FINE, FINE), bool)
for face in faces:
    a, b, c = uvs[face] * FINE - 0.5
    low = np.maximum(np.floor(np.minimum(np.minimum(a, b), c)).astype(int) - 2, 0)
    high = np.minimum(np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 3, FINE)
    x, y = np.meshgrid(np.arange(low[0], high[0]), np.arange(low[1], high[1]))
    area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    if abs(area) < 1e-9:
        continue
    v = ((x - a[0]) * (c[1] - a[1]) - (y - a[1]) * (c[0] - a[0])) / area
    w = ((b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0])) / area
    inside = (v > -0.02) & (w > -0.02) & (v + w < 1.02)
    spot = v[..., None] * (points[face[1]] - points[face[0]]) + w[..., None] * (points[face[2]] - points[face[0]])
    part = np.s_[low[1] : high[1], low[0] : high[0]]
    where[part][inside] = (points[face[0]] + spot)[inside]
    used[part] |= inside

P = where[used]
X, Y, Z = P.T
OLD = old[used]
LIGHT = OLD.max(1)
VIVID = LIGHT - OLD.min(1)
SHADE = shade[used]


# Its parts -------------------------------------------------------------------------

def near(value, edge, soft=0.02):
    """1 below the edge, 0 above it, with a soft step."""
    return np.clip((edge - value) / soft + 0.5, 0, 1)


ring_far = np.full(len(P), 9.0)  # how far from the middle of the closest motor
ring_turn = np.zeros(len(P))
ring_high = np.zeros(len(P))
for mx, my, mz in MOTORS:
    far = np.hypot(X - mx, Z - mz)
    closer = far < ring_far
    ring_far = np.where(closer, far, ring_far)
    ring_turn = np.where(closer, np.arctan2(Z - mz, X - mx), ring_turn)
    ring_high = np.where(closer, Y - my, ring_high)
level = np.abs(ring_high) < 0.55
GUARD = level & (ring_far > 0.72) & (ring_far < 1.27)
GUARD_INSIDE = GUARD & (ring_far < 0.9)
HUB = (ring_far < 0.46) & (np.abs(ring_high) < 0.7)
SPOKE = level & (ring_far <= 0.72) & ~HUB

along = (P - DRILL) @ DRILL_AXIS
drill_far = np.linalg.norm(P - DRILL - along[:, None] * DRILL_AXIS, axis=1)
AUGER = (along < 0.98) & (drill_far < 0.5)
HOUSING = ~AUGER & (along < 1.95) & (drill_far < 0.78) & (Y < -0.35)
SKID = (Y < -2.08) & (np.abs(X) > 1)
CORE = ~(GUARD | HUB | SPOKE | AUGER | HOUSING | SKID)
EYE_AT = P[CORE & (OLD[:, 2] > OLD[:, 0] + 0.25) & (Z < -1.8) & (np.abs(X) < 0.7)].mean(0)
eye_far = np.linalg.norm(P - EYE_AT, axis=1)
EYE = CORE & (eye_far < 0.62) & (VIVID > 0.12) & (LIGHT > 0.3) & (Z < -1.7)
PANE = CORE & ~EYE & (OLD[:, 2] > OLD[:, 0] + 0.15)  # small windows on top
DARK = CORE & ~EYE & ~PANE & (LIGHT < 0.42)
SHELL = CORE & ~EYE & ~PANE & ~DARK
print("eye", EYE_AT.round(2), "shell", SHELL.mean().round(2))

# Panel lines, rivets and scratches of the old paint, and shadows in the corners.
detail = np.ones(len(P), np.float32)
detail[SHELL | HOUSING | SKID] = np.clip(LIGHT / 0.86, 0.45, 1.08)[SHELL | HOUSING | SKID]
detail[DARK] = np.clip(0.75 + LIGHT, 0.75, 1.3)[DARK]
corner = 0.5 + 0.5 * np.clip(SHADE * 1.15, 0, 1)


# Paint -----------------------------------------------------------------------------

def rgb(*c):
    return np.array(c, np.float32) / 255


def over(color, mask, paint, strength=1.0):
    amount = (np.asarray(mask, np.float32) * strength)[:, None]
    color += (paint - color) * amount


def stripes(value, count, share=0.5, soft=0.05):
    """1 in the painted bands of a value that goes up by 1 per `1/count`."""
    wave = np.abs((value * count) % 1 - 0.5) * 2
    return near(1 - wave, share, soft)


def spots(places, size, soft=0.03):
    far = np.min([np.linalg.norm(P - np.array(p), axis=1) - r for p, r in places], axis=0)
    return near(far, 0, soft) if size is None else near(far, size, soft)


def scales(across, down, size):
    """Overlapping round scales. Gives the shade inside each, dark at its edge."""
    best = np.zeros(len(P), np.float32)
    row = np.floor(down / size)
    for step in (1, 0, -1):
        r = row + step
        mid_x = (np.round(across / size - (r % 2) / 2) + (r % 2) / 2) * size
        far = np.hypot(across - mid_x, (down - r * size) * 0.8) / size
        best = np.where(far < 0.78, 1 - np.clip((far - 0.45) / 0.33, 0, 1) ** 2, best)
    return best


turn_y = np.arctan2(X, -Z)  # around the body, 0 at the front
seed = np.random.default_rng(7)


def base(body, trim, frame, glow, auger=None, guard=None, eye=None):
    color = np.tile(body, (len(P), 1)).astype(np.float32)
    over(color, DARK | SPOKE, frame)
    over(color, HUB, frame)
    over(color, HUB & (ring_high > 0.3), trim)
    over(color, GUARD, trim if guard is None else guard)
    over(color, GUARD_INSIDE, frame)
    over(color, AUGER, rgb(214, 220, 230) if auger is None else auger)
    over(color, AUGER & (LIGHT < 0.45), frame)
    over(color, HOUSING & ((LIGHT < 0.42) | (VIVID > 0.35)), trim)
    over(color, HOUSING & (LIGHT < 0.2), frame)
    over(color, SKID, trim)
    over(color, PANE, glow)
    lens = glow if eye is None else eye
    over(color, EYE, lens)
    # The eye: a bright middle, then a darker rim.
    over(color, EYE, lens * 0.42, np.clip((eye_far - 0.2) / 0.3, 0, 1))
    over(color, EYE & (eye_far < 0.2), rgb(255, 255, 255), 0.75)
    return color


def band(color, height, wide, paint):
    over(color, SHELL, paint, near(np.abs(Y - height), wide))


def default():
    white, teal, dark = rgb(240, 243, 248), rgb(24, 174, 190), rgb(50, 54, 66)
    yellow, black = rgb(255, 198, 36), rgb(34, 34, 40)
    c = base(white, teal, dark, rgb(90, 232, 255), auger=rgb(255, 150, 50), guard=white)
    # Clean hazard stripes around the propeller guards.
    outside = GUARD & (ring_far > 1.02) & (np.abs(ring_high) < 0.24)
    over(c, outside, yellow)
    over(c, outside, black, stripes(ring_turn / (2 * np.pi) + ring_high * 0.09, 18, 0.5, 0.08))
    over(c, GUARD & ~GUARD_INSIDE & (ring_high > 0.27), teal)
    over(c, SHELL & (Y < 0.32), teal)
    band(c, 0.4, 0.035, dark)
    over(c, SHELL & (np.abs(X) < 0.52) & (Y > 1.2) & (Z > -1.3), teal)
    over(c, SHELL & (np.abs(np.abs(X) - 0.52) < 0.03) & (Y > 1.2) & (Z > -1.3), dark)
    over(c, HOUSING & (LIGHT > 0.6), rgb(255, 170, 50))
    return c


def bee():
    yellow, black = rgb(255, 196, 30), rgb(40, 34, 34)
    c = base(yellow, black, black, rgb(255, 236, 140), guard=yellow, auger=rgb(90, 84, 84), eye=rgb(120, 220, 255))
    over(c, SHELL, rgb(255, 224, 110), np.clip((Y - 1.2) / 1.6, 0, 0.6))
    over(c, SHELL & (Z > -1.15), black, stripes((Z + 0.1) / 0.95, 1, 0.46, 0.05))
    over(c, SHELL & (Y < -0.1) & (Z < -1.15), black)
    over(c, GUARD & ~GUARD_INSIDE, black, stripes(ring_turn / (2 * np.pi), 8, 0.5, 0.06))
    return c


def rescue():
    white, red = rgb(247, 249, 252), rgb(224, 36, 40)
    c = base(white, red, rgb(66, 72, 88), rgb(120, 205, 255), guard=red, auger=rgb(255, 196, 60))
    over(c, SHELL & (Y < 0.2), red)
    # A blue and white checkered belt, as on an ambulance.
    belt = SHELL & (np.abs(Y - 0.48) < 0.24)
    over(c, belt, rgb(255, 255, 255))
    check = (np.floor(turn_y / (2 * np.pi) * 40) + np.floor((Y - 0.24) / 0.24)) % 2 == 0
    over(c, belt & check, rgb(32, 96, 210))
    over(c, GUARD & ~GUARD_INSIDE & (np.abs(ring_high) < 0.12), white)
    over(c, HOUSING & (LIGHT > 0.6), white)
    return c


def ladybug():
    red, black = rgb(228, 30, 36), rgb(36, 30, 34)
    c = base(red, black, black, rgb(255, 250, 240), guard=red, auger=rgb(120, 116, 122), eye=rgb(150, 240, 255))
    over(c, SHELL & (Y < 0.35), black)
    over(c, SHELL & (Z < -1.3), black)
    for side in (-1, 1):
        cheek = np.linalg.norm(P - np.array([side * 1.15, 1.45, -1.55]), axis=1)
        over(c, SHELL, rgb(255, 255, 255), near(cheek, 0.34))
    over(c, SHELL & (Y > 0.35), black, near(np.abs(X), 0.05))
    places = [((s * x, y, z), r) for s in (-1, 1) for x, y, z, r in (
        (0.75, 2.05, -0.75, 0.32), (1.55, 1.2, -0.5, 0.36), (0.72, 2.1, 0.25, 0.36),
        (1.5, 1.2, 0.55, 0.32), (0.55, 1.55, 1.15, 0.28))]
    over(c, SHELL & (Z > -1.3), black, spots(places, None))
    beads = np.abs((ring_turn / (2 * np.pi) * 8) % 1 - 0.5) * 2 * np.pi * 1.15 / 8
    over(c, GUARD & ~GUARD_INSIDE, black, near(np.hypot(beads, ring_high), 0.19))
    return c


def shark():
    top, pale, deep = rgb(78, 112, 144), rgb(232, 238, 243), rgb(44, 60, 82)
    c = base(top, deep, deep, rgb(255, 226, 90), guard=top, auger=rgb(236, 240, 244))
    wave = 0.62 + 0.08 * np.sin(turn_y * 5)
    over(c, SHELL, deep, np.clip((Y - 1.1) / 1.5, 0, 0.75))
    over(c, SHELL, pale, near(Y - wave, 0, 0.06))
    # Tiger stripes down its flanks.
    bend = Z + 0.2 * np.sin(Y * 5)
    over(c, SHELL & (Z > -1.1), deep, stripes(bend / 0.55, 1, 0.34, 0.12) * near(-Y, -0.95, 0.5) * 0.85)
    over(c, GUARD & (ring_high < -0.02) & ~GUARD_INSIDE, pale)
    over(c, HOUSING & (LIGHT > 0.55), pale)
    # The mouth, under the eye.
    mouth = SHELL & (Z < -1.1) & (Y > 0.1) & (Y < 0.56 - 0.06 * np.abs(X))
    over(c, mouth, rgb(150, 34, 52))
    tooth = np.abs((X * 5) % 1 - 0.5) * 2
    bite = (Y - 0.1) / 0.44
    over(c, mouth & ((bite > 0.45 + 0.5 * tooth) | (bite < 0.5 * (1 - tooth))), rgb(255, 255, 255))
    return c


def dragon():
    green, dark, gold = rgb(40, 160, 84), rgb(18, 74, 50), rgb(246, 196, 62)
    c = base(green, gold, rgb(26, 58, 46), rgb(255, 120, 40), guard=green, auger=rgb(255, 214, 110), eye=rgb(255, 170, 30))
    plate = scales(turn_y * 1.7, Y + Z * 0.15, 0.3)
    over(c, SHELL, dark, 1 - plate)
    over(c, SHELL, rgb(120, 226, 110), np.clip(plate - 0.6, 0, 1) * np.clip((Y - 0.6) / 1.6, 0, 0.75))
    # Wide gold plates on the belly.
    belly = SHELL & (Y < 0.28)
    over(c, belly, gold)
    over(c, belly, rgb(166, 110, 36), stripes(Z / 0.32, 1, 0.2, 0.15))
    ring_plate = scales(ring_turn * 1.15, ring_high, 0.24)
    over(c, GUARD & ~GUARD_INSIDE, dark, 1 - ring_plate)
    over(c, GUARD & (ring_high > 0.27), gold)
    over(c, HOUSING & (LIGHT > 0.55), rgb(200, 74, 34))
    slit = np.hypot(P[:, 0] / 0.09, (Y - EYE_AT[1]) / 0.42)
    over(c, EYE, rgb(255, 170, 30))
    over(c, EYE, rgb(196, 50, 10), np.clip((eye_far - 0.25) / 0.25, 0, 1))
    over(c, EYE, rgb(26, 10, 8), near(slit, 1, 0.1))
    return c


def ufo():
    silver, purple, green = rgb(198, 206, 224), rgb(120, 62, 214), rgb(130, 255, 90)
    c = base(silver, purple, rgb(66, 58, 100), green, guard=purple, auger=rgb(150, 255, 120))
    over(c, SHELL, rgb(236, 240, 250), np.clip((Y - 1.3) / 1.0, 0, 0.8))
    over(c, SHELL & (Y < 0.25), purple)
    band(c, 0.3, 0.05, green)
    band(c, 1.62, 0.05, green)
    dots = np.hypot(((turn_y / (2 * np.pi) * 20) % 1 - 0.5) * 2 * np.pi * 1.7 / 20, Y - 0.02)
    over(c, SHELL, rgb(255, 130, 236), near(dots, 0.1))
    lamp = np.hypot(((ring_turn / (2 * np.pi) * 10) % 1 - 0.5) * 2 * np.pi * 1.15 / 10, ring_high)
    over(c, GUARD & ~GUARD_INSIDE, green, near(lamp, 0.13))
    over(c, GUARD & (ring_high > 0.27), silver)
    return c


def comet():
    night, violet, ice, blue = rgb(24, 24, 84), rgb(110, 54, 190), rgb(206, 246, 255), rgb(70, 190, 255)
    c = base(night, blue, rgb(22, 20, 58), rgb(190, 240, 255), guard=night, auger=ice)
    # A nebula, then stars, then an icy tail that streams back.
    cloud = sum(np.sin(X * a + Y * b + Z * d + e) for a, b, d, e in (
        (2.1, 1.3, 1.7, 0), (-1.2, 2.9, 0.8, 2), (3.1, -1.1, 2.3, 4), (0.7, 2.2, -2.9, 1))) / 4
    sky = SHELL | GUARD | HOUSING
    over(c, sky, violet, np.clip(cloud * 1.6 + 0.15, 0, 0.85))
    over(c, sky, rgb(236, 90, 200), np.clip(cloud * 2.4 - 0.75, 0, 0.7))
    lines = np.sin(turn_y * 9 + np.sin(Z * 2.2) * 0.8)
    over(c, SHELL, blue, np.clip((Z + 0.1) / 1.6, 0, 1) * np.clip(lines * 1.6, 0, 1))
    over(c, SHELL, ice, np.clip((Z - 0.5) / 1.0, 0, 1) * np.clip(lines * 2 - 0.7, 0, 1))
    pick = P[seed.choice(np.flatnonzero(sky), 190, replace=False)]
    for i, star in enumerate(pick):
        far = np.abs(P - star)
        size = 0.028 + 0.03 * (i % 5 == 0) + 0.012 * (i % 3)
        # Four points: thin along each axis.
        reach = np.sort(far, axis=1)
        glint = reach[:, 2] * 0.35 + reach[:, 1] * 1.6 + reach[:, 0] * 0.6
        over(c, sky, rgb(255, 255, 255), near(glint, size, 0.012))
    over(c, GUARD & (ring_high > 0.27), blue)
    over(c, GUARD & (np.abs(ring_high) < 0.05) & ~GUARD_INSIDE, ice)
    return c


def phoenix():
    red, orange, gold, pale = rgb(196, 22, 20), rgb(244, 92, 10), rgb(255, 178, 30), rgb(255, 226, 120)
    c = base(red, gold, rgb(110, 34, 30), rgb(255, 250, 190), guard=gold, auger=gold, eye=rgb(255, 214, 70))
    # Feathers that run from pale gold at the face to red at the tail.
    back = np.clip((Z + 1.9) / 3.2, 0, 1)
    over(c, SHELL, gold, near(back, 0.22, 0.35))
    over(c, SHELL, orange, np.clip(1 - np.abs(back - 0.4) / 0.22, 0, 1))
    feather = scales(turn_y * 1.7, -Z * 0.8 + Y * 0.35, 0.36)
    over(c, SHELL, rgb(120, 8, 20), (1 - feather) * 0.85)
    over(c, SHELL, pale, np.clip(feather - 0.8, 0, 1) * near(back, 0.5, 0.6))
    over(c, SHELL, gold, near(np.abs(Y - 0.42), 0.07))
    flame = 0.1 * np.sin(ring_turn * 9) + 0.06 * np.sin(ring_turn * 17 + 1)
    over(c, GUARD & ~GUARD_INSIDE, orange, near(ring_high - flame, 0.02, 0.05))
    over(c, GUARD & ~GUARD_INSIDE, red, near(ring_high - flame, -0.14, 0.05))
    over(c, HOUSING & (LIGHT > 0.55), orange)
    return c


PAINTS = {
    "DroneBody": default,
    "DroneBee": bee,
    "DroneRescue": rescue,
    "DroneLadybug": ladybug,
    "DroneShark": shark,
    "DroneDragon": dragon,
    "DroneUfo": ufo,
    "DroneComet": comet,
    "DronePhoenix": phoenix,
}


# Writing ---------------------------------------------------------------------------

def smooth_out(picture, known):
    """Spreads the paint a little past the seams, so no gaps show."""
    for _ in range(10):
        for axis, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
            moved, had = np.roll(picture, step, axis), np.roll(known, step, axis)
            fill = had & ~known
            picture[fill] = moved[fill]
            known = known | fill
    return picture


def save(name, color):
    picture = np.zeros((FINE, FINE, 3), np.float32)
    lit = color * (detail * corner)[:, None]
    lit = np.where((EYE | PANE)[:, None], color, lit)
    picture[used] = np.clip(lit, 0, 1)
    picture = smooth_out(picture, used.copy())
    out = Image.fromarray((picture * 255).astype(np.uint8)).resize((SIZE, SIZE), Image.BOX)
    data = io.BytesIO()
    out.save(data, "JPEG", quality=92, subsampling=0)
    # The same model with the new picture as its last piece of data.
    made = json.loads(json.dumps(gltf))
    parts, start = [], 0
    for i, v in enumerate(made["bufferViews"]):
        piece = data.getvalue() if i == image_view else view(i)
        v["byteOffset"], v["byteLength"] = start, len(piece)
        piece += b"\0" * (-len(piece) % 4)
        parts.append(piece)
        start += len(piece)
    made["buffers"][0]["byteLength"] = start
    made["images"][0].update(mimeType="image/jpeg", name=name)
    made["nodes"][0]["name"] = made["meshes"][0]["name"] = name
    text = json.dumps(made, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    body = b"".join(parts)
    with open(f"{folder}/{name}.glb", "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(body)))
        f.write(struct.pack("<I4s", len(text), b"JSON") + text)
        f.write(struct.pack("<I4s", len(body), b"BIN\0") + body)
    print(name, "done")


for name, paint in PAINTS.items():
    if not only or name in only:
        save(name, paint())
