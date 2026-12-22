"""Sculpts and paints the wild animals: one painted GLB per moving piece in
meshes/wildlife, plus src/shared/WildlifePieces.luau with sizes and joints.

    pip install numpy pillow scikit-image fast-simplification xatlas scipy
    python scripts/make-wildlife-kit.py              # everything
    python scripts/make-wildlife-kit.py Deer         # only names starting so

How it works: an animal is one smooth shape, described by formulas (distance
fields). Each piece is cut out of that shape at its joint, with a round end that
hides inside its neighbor, so joints stay closed when they bend. Surface
directions come from the whole animal, so the light runs on across the cuts. The
paint also knows where on the animal every dot is, so fur runs on across them too.

All numbers are studs. X is the animal's right, Y is up and it looks along -Z. A
piece is measured from its joint. The output is the same on every run.
"""

import io
import json
import struct
import sys
from pathlib import Path

import fast_simplification
import numpy as np
import xatlas
from PIL import Image
from skimage.measure import marching_cubes

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "meshes" / "wildlife"
SIZES = ROOT / "src" / "shared" / "WildlifePieces.luau"
MIRROR = np.array([-1.0, 1.0, 1.0])


def vec(*v):
    return np.array(v, float)


# Shapes. Every one takes points (N, 3) and gives the distance to its surface ----------


def ball(center, size, turn=None):
    """An ellipsoid. `turn` is a rotation matrix whose rows are its own axes."""
    center, size = np.array(center, float), np.array(size, float) * np.ones(3)

    def f(p):
        q = p - center
        if turn is not None:
            q = q @ turn.T
        a = np.linalg.norm(q / size, axis=1)
        b = np.linalg.norm(q / size**2, axis=1)
        return a * (a - 1) / np.maximum(b, 1e-6)

    return f


def limb(*stops, flat=1.0):
    """A tube through (x, y, z, radius) stops. `flat` under 1 makes it thinner in X."""
    stops = [np.array(s, float) for s in stops]

    def f(p):
        best = None
        for a, b in zip(stops, stops[1:]):
            d = b[:3] - a[:3]
            t = np.clip((p - a[:3]) @ d / max(d @ d, 1e-9), 0, 1)
            q = p - a[:3] - t[:, None] * d
            q = q * vec(1 / flat, 1, 1)
            r = (np.linalg.norm(q, axis=1) - (a[3] + t * (b[3] - a[3]))) * (flat if flat < 1 else 1)
            best = r if best is None else blend(best, r, 0.03)
        return best

    return f


def blend(a, b, k):
    h = np.maximum(k - np.abs(a - b), 0) / k
    return np.minimum(a, b) - h * h * k / 4


def join(k, *shapes):
    def f(p):
        best = shapes[0](p)
        for s in shapes[1:]:
            best = blend(best, s(p), k)
        return best

    return f


def carve(shape, hole, k):
    return lambda p: -blend(-shape(p), hole(p), k)


def both(shape):
    """The same shape on the left and the right."""
    return lambda p: shape(np.abs(p) * vec(1, 0, 0) + p * vec(0, 1, 1))


def mirrored(shape):
    return lambda p: shape(p * MIRROR)


def moved(shape, offset):
    offset = np.array(offset, float)
    return lambda p: shape(p - offset)


def axes(along, front):
    """Rows: across, along, front. For shapes such as ears that point somewhere."""
    y = np.array(along, float)
    y /= np.linalg.norm(y)
    z = np.array(front, float)
    z -= y * (z @ y)
    z /= np.linalg.norm(z)
    return np.array([np.cross(y, z), y, z])


def cut(shape, joint, toward, radius, tuck=0.03):
    """The part of `shape` beyond a joint, with a round end that hides in its neighbor."""
    joint, toward = np.array(joint, float), np.array(toward, float)
    toward /= np.linalg.norm(toward)

    def f(p):
        plane = -(p - joint) @ toward
        end = np.linalg.norm(p - joint, axis=1) - radius
        inside = shape(p)
        # The hidden end sits a hair lower, so the two skins don't flicker.
        lower = tuck * np.clip(plane / (radius * 0.4), 0, 1)
        return np.maximum(inside + lower, np.minimum(plane, end))

    return f


# Noise ------------------------------------------------------------------------------


def dice(i):
    n = (i[:, 0] * 374761393 + i[:, 1] * 668265263 + i[:, 2] * 2147483647) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def noise(p):
    i = np.floor(p).astype(np.int64)
    f = p - i
    f = f * f * (3 - 2 * f)
    total = np.zeros(len(p))
    for x in (0, 1):
        for y in (0, 1):
            for z in (0, 1):
                w = np.abs(1 - x - f[:, 0]) * np.abs(1 - y - f[:, 1]) * np.abs(1 - z - f[:, 2])
                total += w * dice(i + np.array([x, y, z]))
    return total


def fur(p, flow, long, fine):
    """Streaks along `flow` (one direction per point), about -1 to 1."""
    along = np.sum(p * flow, axis=1, keepdims=True) * flow
    across = p - along
    wave = noise(p * 2.3)[:, None] * 0.12
    a = noise((across + wave) * fine + along * long + 7)
    b = noise((across + wave) * fine * 2.1 + along * long * 1.7 + 31)
    return a * 1.2 + b * 0.8 - 1


# Paint helpers ----------------------------------------------------------------------


def rgb(r, g, b):
    return np.array([r, g, b], float) / 255


def soft(value, low, high):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def over(color, other, amount):
    amount = np.clip(amount, 0, 1)[:, None]
    return color * (1 - amount) + other * amount


def near(p, center, size):
    """1 at the center of an ellipsoid spot, 0 at its edge and outside."""
    return 1 - soft(np.linalg.norm((p - np.array(center, float)) / np.array(size, float), axis=1), 0.55, 1)


# From a shape to a painted piece ------------------------------------------------------


def slope(shape, p, e=0.004):
    g = np.stack([shape(p + d) - shape(p - d) for d in np.eye(3) * e], 1)
    return g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)


def surface(shape, low, high, step, triangles):
    low, high = np.array(low, float), np.array(high, float)
    count = np.ceil((high - low) / step).astype(int) + 1
    grid = np.stack(np.meshgrid(*[low[k] + np.arange(count[k]) * step for k in range(3)], indexing="ij"), -1)
    field = np.concatenate([shape(part) for part in np.array_split(grid.reshape(-1, 3), 40)]).reshape(count)
    assert field[[0, -1]].min() > 0 and field[:, [0, -1]].min() > 0 and field[:, :, [0, -1]].min() > 0, "box too small"
    points, faces, _, _ = marching_cubes(field, 0, spacing=(step,) * 3)
    points = points + low
    if len(faces) > triangles:
        points, faces = fast_simplification.simplify(
            points.astype(np.float32), faces.astype(np.int32), target_count=triangles, agg=4
        )
    points = points.astype(float)
    for _ in range(3):  # back onto the exact surface
        points -= np.clip(shape(points), -step, step)[:, None] * slope(shape, points)
    a, b, c = (points[faces[:, k]] for k in range(3))
    out = np.sum(np.cross(b - a, c - a) * slope(shape, (a + b + c) / 3), axis=1)
    if out.sum() < 0:
        faces = faces[:, ::-1]
    return points, faces


def texels(points, normals, uvs, faces, size):
    """Where on the animal every dot of the picture is, and which way it faces."""
    where, facing = np.zeros((size, size, 3)), np.zeros((size, size, 3))
    used = np.zeros((size, size), bool)
    for face in faces:
        a, b, c = uvs[face] * size - 0.5
        low = np.maximum(np.floor(np.minimum(np.minimum(a, b), c)).astype(int) - 1, 0)
        high = np.minimum(np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 2, size)
        area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if abs(area) < 1e-9:
            continue
        x, y = np.meshgrid(np.arange(low[0], high[0]), np.arange(low[1], high[1]))
        v = ((x - a[0]) * (c[1] - a[1]) - (y - a[1]) * (c[0] - a[0])) / area
        w = ((b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0])) / area
        inside = (v > -0.05) & (w > -0.05) & (v + w < 1.05)
        weights = np.stack([1 - v - w, v, w], -1)[inside]
        part = np.s_[low[1] : high[1], low[0] : high[0]]
        where[part][inside] = weights @ points[face]
        facing[part][inside] = weights @ normals[face]
        used[part] |= inside
    return where, facing, used


def spread(picture, used):
    """Paints a little past the seams, so no gaps show."""
    known = used.copy()
    for _ in range(8):
        for axis, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
            shifted, had = np.roll(picture, step, axis), np.roll(known, step, axis)
            fill = had & ~known
            picture[fill] = shifted[fill]
            known = known | fill
    picture[~known] = picture[used].mean(0)
    return picture


def corners(whole, p, n):
    """Soft shadow where the animal is close to itself."""
    dark, start = np.zeros(len(p)), np.minimum(whole(p), 0)
    for k, reach in enumerate((0.06, 0.13, 0.24, 0.4)):
        dark += np.maximum(reach + start - whole(p + n * reach), 0) / reach * 0.62**k
    return 1 - np.clip(dark * 0.42, 0, 0.62)


def write(name, points, normals, uvs, faces, picture):
    data = io.BytesIO()
    Image.fromarray((np.clip(picture, 0, 1) * 255).astype(np.uint8)).save(data, "PNG")
    parts = [
        points.astype("<f4").tobytes(),
        normals.astype("<f4").tobytes(),
        uvs.astype("<f4").tobytes(),
        faces.astype("<u2").tobytes(),
        data.getvalue(),
    ]
    views, body = [], b""
    for part in parts:
        views.append({"buffer": 0, "byteOffset": len(body), "byteLength": len(part)})
        body += part + b"\0" * (-len(part) % 4)
    count = len(points)
    low, high = points.astype("<f4").min(0).tolist(), points.astype("<f4").max(0).tolist()
    text = json.dumps(
        {
            "asset": {"version": "2.0", "generator": "make-wildlife-kit.py"},
            "scene": 0,
            "scenes": [{"nodes": [0]}],
            "nodes": [{"mesh": 0, "name": name}],
            "meshes": [
                {
                    "name": name,
                    "primitives": [
                        {"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}
                    ],
                }
            ],
            "materials": [
                {
                    "name": name,
                    "pbrMetallicRoughness": {
                        "baseColorTexture": {"index": 0},
                        "metallicFactor": 0,
                        "roughnessFactor": 0.9,
                    },
                }
            ],
            "textures": [{"source": 0}],
            "images": [{"bufferView": 4, "mimeType": "image/png", "name": name}],
            "accessors": [
                {"bufferView": 0, "componentType": 5126, "count": count, "type": "VEC3", "min": low, "max": high},
                {"bufferView": 1, "componentType": 5126, "count": count, "type": "VEC3"},
                {"bufferView": 2, "componentType": 5126, "count": count, "type": "VEC2"},
                {"bufferView": 3, "componentType": 5123, "count": faces.size, "type": "SCALAR"},
            ],
            "bufferViews": views,
            "buffers": [{"byteLength": len(body)}],
        },
        separators=(",", ":"),
    ).encode()
    text += b" " * (-len(text) % 4)
    OUT.mkdir(parents=True, exist_ok=True)
    with open(OUT / f"{name}.glb", "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(body)))
        f.write(struct.pack("<I4s", len(text), b"JSON") + text)
        f.write(struct.pack("<I4s", len(body), b"BIN\0") + body)
    return (np.array(high) - low), (np.array(high) + low) / 2


PIECES: dict = {}  # name -> how to make it


def piece(name, shape, whole, joint, low, high, step, triangles, pixels, paints, deep=0.015):
    """`deep` is how far under the skin of the whole animal a spot counts as hidden.
    `paints` is {ending: paint}: one painted copy per ending, all with the same shape."""
    PIECES[name] = (shape, whole, joint, low, high, step, triangles, pixels, paints, deep)


def make(name):
    shape, whole, joint, low, high, step, triangles, pixels, paints, deep = PIECES[name]
    joint = np.array(joint, float)
    points, faces = surface(shape, low, high, step, triangles)
    normals = slope(whole, points)
    hidden = whole(points) < -deep  # rounded ends inside the neighbor
    normals[hidden] = slope(shape, points[hidden])
    chart, pack = xatlas.ChartOptions(), xatlas.PackOptions()
    chart.max_iterations = 4
    pack.resolution, pack.padding = pixels, 3
    atlas = xatlas.Atlas()
    atlas.add_mesh(points.astype(np.float32), faces.astype(np.uint32), normals.astype(np.float32))
    atlas.generate(chart, pack)
    old, faces, uvs = atlas[0]
    points, normals = points[old], normals[old]
    where, facing, used = texels(points, normals, uvs, faces.astype(int), pixels * 2)
    p, n = where[used], facing[used]
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    # Ends that hide inside the neighbor show when a joint bends, so no shadow there.
    under = soft(-whole(p), deep * 0.3, deep)
    shade = (corners(whole, p, n) * (1 - under) + corners(shape, p, n) * under)[:, None]
    made = {}
    for ending, paint in paints.items():
        picture = np.zeros(where.shape)
        picture[used] = paint(p, n) * shade
        picture = spread(picture, used)
        picture = picture.reshape(pixels, 2, pixels, 2, 3).mean((1, 3))
        size, middle = write(name + ending, points - joint, normals, uvs, faces, picture)
        made[name + ending] = (size, middle)
    print(f"{name}: {len(faces)} triangles, {len(paints)} painted")
    return made


# The deer ---------------------------------------------------------------------------

DEER = {  # joint positions of the standing animal
    "Neck": (0, 3.2, -1.0),
    "Nape": (0, 3.98, -1.51),
    "Head": (0, 4.72, -1.93),
    "Ear": (0.17, 5.02, -1.93),
    "Tail": (0, 3.48, 1.55),
    "Arm": (0.27, 2.72, -0.92),
    "Cannon": (0.27, 1.24, -0.96),
    "Thigh": (0.27, 3.1, 1.02),
    "Shank": (0.28, 2.28, 0.78),
    "Foot": (0.28, 1.5, 1.42),
}


def deer_shapes():
    torso = join(
        0.24,
        ball((0, 2.95, -0.5), (0.49, 0.78, 0.95)),
        ball((0, 3.0, 0.4), (0.47, 0.64, 0.95)),
        ball((0, 3.2, 1.05), (0.4, 0.5, 0.56)),
        limb((0, 3.42, -0.95, 0.24), (0, 3.36, 0.1, 0.22), (0, 3.45, 1.0, 0.2)),
        ball((0, 2.72, -1.12), (0.28, 0.42, 0.34)),
        both(ball((0.25, 2.95, -0.85), (0.2, 0.56, 0.4))),
        both(ball((0.22, 3.05, 1.05), (0.2, 0.52, 0.48))),
    )
    neck = limb((0, 3.18, -0.95, 0.44), (0, 3.72, -1.36, 0.32), (0, 4.3, -1.7, 0.235), (0, 4.8, -1.95, 0.205))
    skull = join(
        0.09,
        ball((0, 4.93, -2.08), (0.225, 0.235, 0.33)),
        limb((0, 4.88, -2.25, 0.185), (0, 4.76, -2.62, 0.142), (0, 4.665, -2.93, 0.118)),
        limb((0, 4.74, -2.12, 0.14), (0, 4.615, -2.55, 0.1), (0, 4.55, -2.89, 0.078)),
        both(ball((0.1, 4.79, -2.2), (0.1, 0.15, 0.22))),
        both(limb((0.15, 5.03, -2.17, 0.05), (0.165, 5.03, -2.36, 0.045))),
        ball((0, 4.69, -2.99), (0.09, 0.062, 0.06)),
    )
    eyes = both(ball((0.178, 4.945, -2.32), (0.052, 0.068, 0.08)))
    head = join(0.015, skull, eyes)
    head = carve(head, both(ball((0.062, 4.685, -3.06), (0.022, 0.02, 0.03))), 0.02)
    head = carve(head, both(limb((0.1, 4.6, -2.92, 0.006), (0.13, 4.63, -2.66, 0.004))), 0.02)
    lean = vec(0.62, 0.72, 0.28)
    turn = axes(lean, (0.75, -0.35, -0.7))
    base = np.array(DEER["Ear"])
    along = lean / np.linalg.norm(lean)
    leaf = join(
        0.05, ball(base + along * 0.4, (0.165, 0.4, 0.07), turn), limb((*base, 0.075), (*(base + along * 0.2), 0.07))
    )
    ear = carve(leaf, ball(base + along * 0.42 + turn[2] * 0.075, (0.115, 0.31, 0.075), turn), 0.03)
    arm = join(
        0.08,
        ball((0.27, 2.62, -0.92), (0.17, 0.5, 0.31)),
        limb(
            (0.27, 2.55, -0.92, 0.2),
            (0.27, 2.05, -0.92, 0.145),
            (0.27, 1.55, -0.96, 0.1),
            (0.27, 1.24, -0.97, 0.092),
            flat=0.88,
        ),
        ball((0.27, 1.24, -0.985), (0.09, 0.12, 0.1)),
    )

    def hoof(x, z):
        toe = join(
            0.02,
            limb((x - 0.034, 0.12, z - 0.09, 0.046), (x - 0.03, 0.03, z - 0.17, 0.045)),
            limb((x + 0.034, 0.12, z - 0.09, 0.046), (x + 0.03, 0.03, z - 0.17, 0.045)),
            limb((x, 0.13, z - 0.06, 0.062), (x, 0.04, z - 0.05, 0.06)),
        )
        return lambda p: np.maximum(toe(p), -p[:, 1])

    cannon = join(
        0.05,
        limb(
            (0.27, 1.26, -0.965, 0.085),
            (0.27, 1.05, -0.95, 0.066),
            (0.27, 0.5, -0.94, 0.06),
            (0.27, 0.36, -0.94, 0.075),
            (0.27, 0.17, -1.03, 0.068),
        ),
        both(ball((0.27, 0.32, -0.875), (0.055, 0.05, 0.04))),
        hoof(0.27, -0.97),
    )
    thigh = join(
        0.1,
        ball((0.27, 2.98, 1.05), (0.2, 0.58, 0.47), axes((0, 0.94, 0.3), (0, -0.3, 0.94))),
        limb((0.27, 2.75, 0.95, 0.27), (0.28, 2.28, 0.8, 0.17), flat=0.8),
    )
    shank = join(
        0.05,
        limb(
            (0.28, 2.3, 0.82, 0.2),
            (0.28, 2.02, 0.99, 0.155),
            (0.28, 1.68, 1.27, 0.086),
            (0.28, 1.5, 1.42, 0.08),
            flat=0.85,
        ),
        limb((0.28, 2.1, 1.08, 0.1), (0.28, 1.6, 1.5, 0.045)),
    )
    foot = join(
        0.05,
        limb(
            (0.28, 1.5, 1.41, 0.084),
            (0.28, 1.3, 1.4, 0.07),
            (0.28, 0.5, 1.32, 0.06),
            (0.28, 0.36, 1.31, 0.075),
            (0.28, 0.17, 1.22, 0.064),
        ),
        limb((0.28, 1.6, 1.52, 0.05), (0.28, 1.35, 1.45, 0.05)),
        hoof(0.28, 1.28),
    )
    x, y, z = DEER["Tail"]
    tail = join(
        0.08,
        limb(
            (x, y, z, 0.1), (x, y - 0.3, z + 0.12, 0.15), (x, y - 0.62, z + 0.15, 0.13), (x, y - 0.88, z + 0.13, 0.05)
        ),
    )
    return dict(
        torso=torso,
        neck=neck,
        head=head,
        ear=ear,
        arm=arm,
        cannon=cannon,
        thigh=thigh,
        shank=shank,
        foot=foot,
        tail=tail,
    )


def deer_coat(spots):
    """Colors of the whole deer by place, so every piece agrees with its neighbors."""
    top, side, pale = rgb(92, 72, 54), rgb(142, 110, 80), rgb(182, 152, 120)
    white, black = rgb(240, 232, 216), rgb(26, 21, 20)

    def paint(p, n, part):
        x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
        q = np.stack([x, y, z], 1)
        # How far up the neck a dot is: 0 on the trunk, 1 where the head begins.
        rise = (
            soft((p - np.array(DEER["Neck"])) @ vec(0, 0.8, -0.6), -0.1, 0.7)
            if part in ("Body", "Neck", "Head")
            else np.zeros(len(p))
        )
        flow = np.tile(vec(0, -0.25, 0.97), (len(p), 1)) * (1 - rise[:, None]) + vec(0, -0.8, 0.6) * rise[:, None]
        flow /= np.linalg.norm(flow, axis=1, keepdims=True)
        if part in ("Arm", "Cannon", "Thigh", "Shank", "Foot", "Tail"):
            flow = np.tile(vec(0, -1, 0.1), (len(p), 1))
        elif part == "Head":
            flow = np.tile(vec(0, 0.25, 0.97), (len(p), 1))
        hair = fur(p, flow, 3.2, 30)
        blotch = noise(p * 1.7 + 5) - 0.5
        c = np.tile(side, (len(p), 1))
        if part in ("Body", "Thigh", "Arm", "Neck"):
            trunk = 1 - rise
            high = y + blotch * 0.35 + hair * 0.06
            c = over(c, pale, (1 - soft(high, 2.45, 2.95)) * trunk)
            c = over(c, top, soft(high, 3.25, 3.62) * 0.85 * trunk)
            under = soft(-n[:, 1] + hair * 0.12, 0.35, 0.8) * (1 - soft(y, 2.75, 3.0))
            if part == "Body":
                c = over(c, white, under * 0.95)
                # White between the hind legs and under the tail.
                c = over(
                    c, white, soft(z + hair * 0.05, 1.42, 1.52) * (1 - soft(x, 0.13, 0.26)) * (1 - soft(y, 3.3, 3.5))
                )
                c = over(c, white, near(p, (0, 2.55, -1.42), (0.22, 0.3, 0.2)) * 0.5)
            if spots and part in ("Body", "Thigh"):
                for row, height in enumerate((3.42, 3.2, 2.95)):
                    step = 0.27
                    k = np.round((z + row * 0.13) / step)
                    wobble = np.sin(k * 12.9 + row * 4.1)
                    away = np.hypot(z + row * 0.13 - (k + wobble * 0.16) * step, y - height - wobble * 0.05)
                    c = over(c, white, (1 - soft(away + hair * 0.01, 0.045, 0.075)) * 0.9 * (x > 0.1))
        if part in ("Arm", "Cannon", "Thigh", "Shank", "Foot"):
            low = side * 0.93 + pale * 0.07
            c = over(c, low, 1 - soft(y, 1.9, 2.5))
            if part in ("Arm", "Thigh"):  # paler on the inside
                c = over(c, white, soft(-n[:, 0] * np.sign(p[:, 0]), 0.3, 0.9) * 0.45)
            c = over(c, black, (1 - soft(y + hair * 0.012, 0.115, 0.15)) * 0.95)
        if part in ("Body", "Neck", "Head"):
            back = soft(n[:, 2] * 0.6 + n[:, 1] * 0.5 + hair * 0.1, 0.1, 0.7)
            c = over(c, top, back * 0.7 * rise * soft(z, -2.2, -1.95))
            c = over(c, pale, soft(-n[:, 2] + hair * 0.1, 0.35, 0.9) * 0.6 * rise * soft(z, -2.3, -2.0))
            c = over(c, white, near(p, (0, 4.45, -2.05), (0.2, 0.36, 0.3)))
            c = over(c, white, near(p, (0, 3.2, -1.45), (0.2, 0.3, 0.2)) * 0.45)
        if part == "Head":
            c = over(c, top, near(p, (0, 5.12, -2.2), (0.2, 0.2, 0.42)) * 0.85)
            c = over(c, top, near(p, (0, 4.9, -2.65), (0.09, 0.14, 0.4)) * 0.7)
            c = over(c, white, soft(-n[:, 1] + hair * 0.1, 0.3, 0.75) * (1 - soft(y, 4.72, 4.85)))
            c = over(c, white, near(q, (0.17, 4.94, -2.33), (0.13, 0.13, 0.15)) * 0.7)
            c = over(c, white, near(p, (0, 4.66, -2.83), (0.2, 0.17, 0.13)) * 0.85)
            c = over(c, rgb(52, 36, 28), near(p, (0, 4.74, -2.86), (0.13, 0.07, 0.1)) * 0.5)
        shine = 1 + hair[:, None] * 0.2 + blotch[:, None] * 0.14
        c = c * shine
        if part == "Head":
            line = np.abs(y - (4.6 + (z + 2.92) * 0.115)) - 0.006
            c = over(c, black, (1 - soft(line, 0, 0.012)) * (z < -2.62) * (x > 0.03) * 0.8)
            c = over(c, black, soft(-z - np.abs(y - 4.69) * 0.35, 2.955, 2.975) * soft(y, 4.61, 4.63))
            eye = np.linalg.norm((q - vec(0.178, 4.945, -2.32)) / vec(0.052, 0.068, 0.08), axis=1)
            c = over(c, black, 1 - soft(eye, 1.12, 1.35))
            c = over(c, rgb(58, 34, 22), (1 - soft(eye, 1.0, 1.06)) * 0.8)
            c = over(c, black, 1 - soft(np.hypot(y - 4.945, (z + 2.33) * 0.7), 0.026, 0.034))
            c = over(
                c, rgb(250, 250, 255), 1 - soft(np.linalg.norm(q - vec(0.225, 4.972, -2.345), axis=1), 0.008, 0.014)
            )
        return c

    return paint


def deer_ear(p, n):
    base, lean = np.array(DEER["Ear"]), vec(0.62, 0.72, 0.28)
    q = p.copy()
    turn = axes(lean, (0.75, -0.35, -0.7))
    far = (q - base) @ turn.T
    hair = fur(q, np.tile(turn[1], (len(q), 1)), 3, 34)
    c = np.tile(rgb(122, 96, 72), (len(q), 1))
    inner = soft(n @ turn[2], 0.1, 0.5) * (
        1
        - soft(
            np.abs(far[:, 0])
            / np.maximum(0.15 * np.sqrt(np.clip(far[:, 1] * (0.8 - far[:, 1]) * 6.25, 0.01, 1)), 0.02),
            0.65,
            0.95,
        )
    )
    c = over(c, rgb(226, 206, 190), inner)
    c = over(c, rgb(188, 142, 124), inner * near(far, (0, 0.3, 0), (0.07, 0.3, 0.3)) * 0.7)
    c = over(c, rgb(58, 42, 34), soft(far[:, 1], 0.66, 0.8) * 0.8)
    return c * (1 + hair[:, None] * 0.14)


def deer_tail(p, n):
    hair = fur(p, np.tile(vec(0, -1, 0.1), (len(p), 1)), 3, 26)
    c = np.tile(rgb(128, 98, 72), (len(p), 1))
    c = over(c, rgb(78, 60, 46), (1 - soft(p[:, 1], 2.62, 3.1)) * 0.6)
    c = over(c, rgb(250, 246, 238), 1 - soft(n[:, 2] + hair * 0.15, 0.0, 0.35))
    return c * (1 + hair[:, None] * 0.12)


def antler(side):
    """One side of a buck's antlers, measured in the deer's own place."""
    main = [
        (0.1, 5.1, -2.02, 0.055),
        (0.2, 5.4, -1.9, 0.045),
        (0.5, 5.8, -1.86, 0.04),
        (0.66, 6.12, -2.1, 0.034),
        (0.6, 6.3, -2.42, 0.026),
        (0.5, 6.34, -2.66, 0.012),
    ]
    tines = [
        [(0.17, 5.34, -1.93, 0.034), (0.16, 5.52, -2.1, 0.027), (0.15, 5.7, -2.16, 0.01)],
        [(0.5, 5.8, -1.86, 0.034), (0.52, 6.1, -1.76, 0.028), (0.5, 6.4, -1.74, 0.01)],
        [(0.66, 6.11, -2.1, 0.03), (0.68, 6.36, -2.05, 0.024), (0.66, 6.6, -2.06, 0.009)],
        [(0.6, 6.3, -2.42, 0.024), (0.62, 6.48, -2.42, 0.018), (0.61, 6.62, -2.44, 0.008)],
    ]
    return join(0.03, limb(*main), *(limb(*t) for t in tines), ball((0.1, 5.1, -2.02), (0.075, 0.045, 0.075)))


def antler_paint(p, n):
    c = np.tile(rgb(142, 108, 74), (len(p), 1))
    c = over(c, rgb(92, 66, 46), 1 - soft(p[:, 1], 5.1, 5.6))
    c = over(c, rgb(226, 208, 176), soft(p[:, 1] - np.abs(p[:, 0]) * 0.2, 6.1, 6.45))
    return c * (1 + fur(p, np.tile(vec(0.3, 0.9, 0), (len(p), 1)), 4, 40)[:, None] * 0.13)


def deer():
    s = deer_shapes()
    j = DEER
    trunk = join(0.2, s["torso"], s["neck"])
    axis = join(0.06, trunk, s["head"])
    fore = both(join(0.03, s["arm"], s["cannon"]))
    hind = both(join(0.04, s["thigh"], join(0.03, s["shank"], s["foot"])))
    whole = join(0.16, axis, fore, hind)
    coat, fawn = deer_coat(False), deer_coat(True)

    def painted(part):
        return lambda p, n: coat(p, n, part)

    def spotted(part):
        return lambda p, n: fawn(p, n, part)

    nape_way, head_way = vec(0, 0.85, -0.53), vec(0, 0.45, -0.9)

    def zone(own, joint, size):
        """Only what belongs to a piece, so it takes no slice of its neighbor along."""
        near_joint = ball(j[joint], size)
        return lambda p: np.minimum(own(p), near_joint(p)) - 0.05

    def between(start, start_way, start_size, end, end_way, end_size):
        """A piece with a round end at both of its joints."""
        near_end = cut(axis, j[start], start_way, start_size)
        far_end = cut(axis, j[end], -end_way, end_size)
        return lambda p: np.maximum(near_end(p), far_end(p))

    # The body keeps a round collar that the neck turns in.
    collar = ball(np.array(j["Neck"]) + vec(0, -0.05, 0.08), 0.6)
    body = lambda p: np.minimum(s["torso"](p), np.maximum(trunk(p) + 0.02, collar(p)))  # noqa: E731
    piece(
        "DeerBody",
        body,
        whole,
        (0, 3, 0),
        (-0.8, 2, -1.8),
        (0.8, 4.2, 1.9),
        0.045,
        2200,
        512,
        {"": painted("Body"), "Fawn": spotted("Body")},
    )
    upper = cut(axis, j["Nape"], -nape_way, 0.3)
    own_neck = zone(s["neck"], "Neck", 0.4)
    neck = lambda p: np.maximum(np.maximum(upper(p), own_neck(p)), -(p - np.array(j["Neck"])) @ vec(0, 0.6, -0.8) - 0.3)  # noqa: E731
    piece(
        "DeerNeck", neck, whole, j["Neck"], (-0.7, 2.4, -2.1), (0.7, 4.5, -0.3), 0.035, 800, 256, {"": painted("Neck")}
    )
    nape = between("Nape", nape_way, 0.3, "Head", head_way, 0.215)
    piece(
        "DeerNape", nape, whole, j["Nape"], (-0.5, 3.5, -2.4), (0.5, 5.2, -1.0), 0.03, 700, 256, {"": painted("Neck")}
    )
    skull, own_head = cut(axis, j["Head"], head_way, 0.215), zone(s["head"], "Head", 0.2)
    piece(
        "DeerHead",
        lambda p: np.maximum(skull(p), own_head(p)),
        whole,
        j["Head"],
        (-0.4, 4.3, -3.25),
        (0.4, 5.35, -1.6),
        0.02,
        2600,
        512,
        {"": painted("Head")},
    )
    ear = s["ear"]
    low, high = (-0.05, 4.8, -2.3), (0.95, 5.9, -1.4)
    piece("DeerEarRight", ear, join(0.05, ear, whole), j["Ear"], low, high, 0.02, 500, 128, {"": deer_ear})
    x, y, z = j["Ear"]
    left = lambda p, n: deer_ear(p * MIRROR, n * MIRROR)
    piece(
        "DeerEarLeft",
        mirrored(ear),
        mirrored(join(0.05, ear, whole)),
        (-x, y, z),
        (-0.95, 4.8, -2.3),
        (0.05, 5.9, -1.4),
        0.02,
        500,
        128,
        {"": left},
    )
    piece(
        "DeerTail",
        s["tail"],
        join(0.05, s["tail"], s["torso"]),
        j["Tail"],
        (-0.3, 2.4, 1.3),
        (0.3, 3.8, 2.0),
        0.03,
        600,
        128,
        {"": deer_tail},
    )
    for end, flip in (("Right", 1), ("Left", -1)):
        turn = (lambda f: f) if flip == 1 else mirrored
        side = vec(flip, 1, 1)

        def box(a, b):
            xs = sorted((a[0] * flip, b[0] * flip))
            return (xs[0], a[1], a[2]), (xs[1], b[1], b[2])

        arm = lambda p, t=turn: np.maximum(t(s["arm"])(p), -(p[:, 1] - 1.24) - 0.06)
        piece(
            "DeerArm" + end,
            arm,
            whole,
            np.array(j["Arm"]) * side,
            *box((-0.05, 0.9, -1.5), (0.65, 3.4, -0.4)),
            0.03,
            700,
            256,
            {"": painted("Arm")},
            deep=0.09,
        )
        piece(
            "DeerThigh" + end,
            turn(s["thigh"]),
            whole,
            np.array(j["Thigh"]) * side,
            *box((-0.05, 1.9, 0.3), (0.65, 3.8, 1.8)),
            0.035,
            700,
            256,
            {"": painted("Thigh")},
            deep=0.09,
        )
    piece(
        "DeerCannon",
        cut(join(0.03, s["arm"], s["cannon"]), j["Cannon"], (0, -1, 0), 0.098),
        join(0.03, s["arm"], s["cannon"]),
        j["Cannon"],
        (0.05, -0.1, -1.4),
        (0.5, 1.5, -0.7),
        0.02,
        700,
        256,
        {"": painted("Cannon")},
    )
    lower = join(0.03, s["shank"], s["foot"])
    piece(
        "DeerShank",
        lambda p: np.maximum(s["shank"](p), (p - np.array(j["Foot"])) @ vec(0, -0.98, 0.1) - 0.06),
        join(0.04, lower, s["thigh"]),
        j["Shank"],
        (0.0, 1.2, 0.4),
        (0.56, 2.6, 1.85),
        0.025,
        600,
        256,
        {"": painted("Shank")},
    )
    piece(
        "DeerFoot",
        cut(lower, j["Foot"], (0, -1, -0.15), 0.09),
        lower,
        j["Foot"],
        (0.05, -0.1, 0.9),
        (0.5, 1.8, 1.8),
        0.02,
        700,
        256,
        {"": painted("Foot")},
    )
    horn = both(antler(1))
    piece(
        "DeerAntlers",
        horn,
        horn,
        j["Head"],
        (-0.85, 4.95, -2.8),
        (0.85, 6.75, -1.6),
        0.018,
        1800,
        128,
        {"": antler_paint},
    )


# The rabbit -------------------------------------------------------------------------

RABBIT = {
    "Chest": (0, 0.66, 0.0),
    "Head": (0, 0.98, -0.66),
    "Ear": (0.075, 1.19, -0.7),
    "Tail": (0, 0.72, 0.9),
    "Arm": (0.15, 0.5, -0.5),
    "Thigh": (0.27, 0.6, 0.45),
    "Foot": (0.29, 0.15, 0.68),
}
RABBIT_EAR = vec(0.2, 0.95, 0.24)


def rabbit_shapes():
    trunk = join(
        0.2,
        ball((0, 0.71, 0.4), (0.37, 0.47, 0.54)),
        ball((0, 0.62, -0.05), (0.32, 0.38, 0.5)),
        ball((0, 0.62, -0.42), (0.27, 0.34, 0.32)),
        limb((0, 0.74, -0.45, 0.24), (0, 0.97, -0.7, 0.17)),
    )
    head = join(
        0.08,
        ball((0, 1.04, -0.84), (0.185, 0.2, 0.25)),
        ball((0, 0.97, -1.01), (0.125, 0.125, 0.14)),
        both(ball((0.055, 0.935, -1.09), (0.06, 0.055, 0.06))),
        both(ball((0.09, 0.97, -0.88), (0.1, 0.12, 0.14))),
        limb((0, 1.17, -0.86, 0.08), (0, 1.07, -1.07, 0.06)),
    )
    head = join(0.012, head, both(ball((0.158, 1.08, -0.92), (0.036, 0.047, 0.05))))
    base = np.array(RABBIT["Ear"])
    along = RABBIT_EAR / np.linalg.norm(RABBIT_EAR)
    turn = axes(along, (0.5, 0, -0.85))
    ear = join(
        0.04,
        ball(base + along * 0.36, (0.095, 0.34, 0.045), turn),
        limb((*(base - along * 0.03), 0.055), (*(base + along * 0.16), 0.05)),
    )
    ear = carve(ear, ball(base + along * 0.38 + turn[2] * 0.05, (0.064, 0.27, 0.05), turn), 0.02)
    x = 0.15
    arm = join(
        0.04,
        limb((x, 0.52, -0.5, 0.14), (x, 0.24, -0.54, 0.075), (x, 0.09, -0.6, 0.062), (x, 0.055, -0.72, 0.06)),
        limb((x - 0.03, 0.045, -0.74, 0.035), (x + 0.03, 0.045, -0.74, 0.035)),
    )
    thigh = join(
        0.08,
        ball((0.27, 0.5, 0.4), (0.17, 0.37, 0.4), axes((0, 0.94, -0.33), (0, 0.33, 0.94))),
        limb((0.29, 0.34, 0.5, 0.14), (0.29, 0.17, 0.66, 0.09)),
    )
    foot = join(
        0.04,
        limb((0.29, 0.14, 0.7, 0.085), (0.29, 0.08, 0.5, 0.08), (0.29, 0.065, 0.1, 0.075), (0.29, 0.055, -0.02, 0.06)),
    )
    flat = lambda f: lambda p: np.maximum(f(p), 0.004 - p[:, 1])  # noqa: E731
    tail = join(0.05, ball((0, 0.8, 0.98), (0.15, 0.17, 0.13)), ball((0, 0.9, 0.96), (0.1, 0.1, 0.08)))
    return dict(trunk=trunk, head=head, ear=ear, arm=flat(arm), thigh=thigh, foot=flat(foot), tail=tail)


def rabbit_coat(top, side, pale):
    white, black = rgb(238, 232, 222), rgb(24, 20, 20)

    def paint(p, n, part):
        x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
        q = np.stack([x, y, z], 1)
        flow = np.tile(vec(0, -0.3, 0.95), (len(p), 1))
        if part in ("Arm", "Foot"):
            flow = np.tile(vec(0, -0.6, -0.8), (len(p), 1))
        hair = fur(p, flow, 6, 52)
        speck = noise(p * vec(1, 1, 0.6) * 62) - 0.5
        high = y + hair * 0.04
        c = np.tile(side, (len(p), 1))
        c = over(c, top, soft(high, 0.75, 1.1) * 0.8)
        c = over(c, black, np.clip(speck * 2.2, 0, 1) * soft(high, 0.6, 1.0) * 0.4)
        c = over(c, pale, 1 - soft(high, 0.3, 0.6))
        if part in ("Trunk", "Arm", "Foot", "Thigh"):
            c = over(c, white, soft(-n[:, 1] + hair * 0.1, 0.3, 0.8) * 0.9)
        if part == "Trunk":
            c = over(c, rgb(176, 116, 70), near(p, (0, 1.05, -0.52), (0.22, 0.17, 0.2)) * 0.55)  # the rusty nape
            c = over(c, white, near(p, (0, 0.62, 0.95), (0.18, 0.25, 0.16)))
        if part in ("Arm", "Foot"):
            c = over(np.tile(side, (len(p), 1)), pale * 1.05, (1 - soft(high, 0.1, 0.42)) * 0.8)
        c = c * (1 + hair[:, None] * 0.22)
        if part == "Head":
            c = over(c, white, soft(-n[:, 1] + hair * 0.1, 0.35, 0.8) * (1 - soft(y, 0.92, 1.0)))
            c = over(c, white, near(q, (0.05, 0.93, -1.12), (0.1, 0.075, 0.09)) * 0.75)
            c = over(c, white, near(q, (0.155, 1.08, -0.92), (0.075, 0.085, 0.085)) * 0.45)
            nose = np.abs(y - 0.985) + x * 0.75
            c = over(c, rgb(104, 82, 78), (1 - soft(nose, 0.026, 0.038)) * (z < -1.08))
            c = over(
                c,
                black,
                (1 - soft(np.abs(x - np.clip(0.955 - y, 0, 0.05) * 0.8), 0.003, 0.009))
                * (z < -1.08)
                * (y < 0.965)
                * (y > 0.9)
                * 0.6,
            )
            eye = np.linalg.norm((q - vec(0.158, 1.08, -0.92)) / vec(0.036, 0.047, 0.05), axis=1)
            c = over(c, black, 1 - soft(eye, 1.06, 1.25))
            c = over(c, rgb(44, 26, 18), (1 - soft(eye, 0.95, 1.03)) * 0.8)
            c = over(c, black, 1 - soft(np.hypot(y - 1.08, z + 0.925), 0.03, 0.037))
            c = over(c, rgb(250, 250, 255), 1 - soft(np.linalg.norm(q - vec(0.192, 1.1, -0.94), axis=1), 0.008, 0.013))
        return c

    def ear(p, n):
        base = np.array(RABBIT["Ear"])
        turn = axes(RABBIT_EAR, (0.5, 0, -0.85))
        far = (p - base) @ turn.T
        hair = fur(p, np.tile(turn[1], (len(p), 1)), 5, 50)
        c = np.tile(side * 0.7 + top * 0.3, (len(p), 1))
        width = 0.095 * np.sqrt(np.clip(1 - ((far[:, 1] - 0.36) / 0.34) ** 2, 0.02, 1))
        inner = soft(n @ turn[2], 0.1, 0.5) * (1 - soft(np.abs(far[:, 0]) / width, 0.6, 0.95))
        c = over(c, rgb(222, 176, 160), inner)
        c = over(c, black, soft(far[:, 1], 0.6, 0.71) * 0.7)
        return c * (1 + hair[:, None] * 0.16)

    def tail(p, n):
        hair = fur(p, np.tile(vec(0, 0.6, 0.8), (len(p), 1)), 8, 40)
        c = over(np.tile(white * 1.03, (len(p), 1)), side, soft(-n[:, 2] + n[:, 1] * 0.4 + hair * 0.2, 0.45, 0.9))
        return c * (1 + hair[:, None] * 0.12)

    return paint, ear, tail


def rabbit():
    s, j = rabbit_shapes(), RABBIT
    axis = join(0.06, s["trunk"], s["head"])
    whole = join(0.08, axis, both(join(0.04, s["thigh"], s["foot"])), both(s["arm"]))
    coats = {
        "Brown": rabbit_coat(rgb(98, 78, 60), rgb(146, 120, 92), rgb(190, 166, 136)),
        "Gray": rabbit_coat(rgb(82, 80, 80), rgb(132, 128, 124), rgb(180, 174, 168)),
    }

    def fur_of(part):
        return {name: (lambda p, n, c=c: c[0](p, n, part)) for name, c in coats.items()}

    ahead, up = vec(0, 0, -1), vec(0, 0.35, -0.94)
    piece(
        "RabbitRump",
        cut(s["trunk"], j["Chest"], -ahead, 0.38),
        whole,
        j["Chest"],
        (-0.5, 0.1, -0.6),
        (0.5, 1.4, 1.1),
        0.025,
        1100,
        256,
        fur_of("Trunk"),
    )
    piece(
        "RabbitChest",
        cut(s["trunk"], j["Chest"], ahead, 0.38),
        whole,
        j["Chest"],
        (-0.5, 0.1, -1.1),
        (0.5, 1.4, 0.5),
        0.025,
        900,
        256,
        fur_of("Trunk"),
    )
    skull, near_joint = cut(axis, j["Head"], up, 0.17), ball(j["Head"], 0.16)
    own_head = lambda p: np.minimum(s["head"](p), near_joint(p)) - 0.035  # noqa: E731
    piece(
        "RabbitHead",
        lambda p: np.maximum(skull(p), own_head(p)),
        whole,
        j["Head"],
        (-0.35, 0.65, -1.3),
        (0.35, 1.4, -0.4),
        0.014,
        1500,
        256,
        fur_of("Head"),
    )
    ear, near_ear = s["ear"], join(0.03, s["ear"], whole)
    x, y, z = j["Ear"]
    piece(
        "RabbitEarRight",
        ear,
        near_ear,
        (x, y, z),
        (-0.1, 1.05, -0.9),
        (0.4, 2.1, -0.35),
        0.014,
        350,
        128,
        {k: c[1] for k, c in coats.items()},
    )
    piece(
        "RabbitEarLeft",
        mirrored(ear),
        mirrored(near_ear),
        (-x, y, z),
        (-0.4, 1.05, -0.9),
        (0.1, 2.1, -0.35),
        0.014,
        350,
        128,
        {k: (lambda p, n, c=c: c[1](p * MIRROR, n * MIRROR)) for k, c in coats.items()},
    )
    piece(
        "RabbitTail",
        s["tail"],
        s["tail"],
        j["Tail"],
        (-0.25, 0.5, 0.7),
        (0.25, 1.15, 1.25),
        0.02,
        300,
        128,
        {k: c[2] for k, c in coats.items()},
    )
    x, y, z = j["Arm"]
    piece(
        "RabbitArmRight",
        s["arm"],
        whole,
        (x, y, z),
        (-0.05, -0.05, -0.9),
        (0.35, 0.75, -0.25),
        0.016,
        500,
        128,
        fur_of("Arm"),
        deep=0.06,
    )
    piece(
        "RabbitArmLeft",
        mirrored(s["arm"]),
        whole,
        (-x, y, z),
        (-0.35, -0.05, -0.9),
        (0.05, 0.75, -0.25),
        0.016,
        500,
        128,
        fur_of("Arm"),
        deep=0.06,
    )
    x, y, z = j["Thigh"]
    piece(
        "RabbitThighRight",
        s["thigh"],
        whole,
        (x, y, z),
        (0.0, -0.05, -0.2),
        (0.55, 1.0, 1.0),
        0.022,
        500,
        128,
        fur_of("Thigh"),
        deep=0.06,
    )
    piece(
        "RabbitThighLeft",
        mirrored(s["thigh"]),
        whole,
        (-x, y, z),
        (-0.55, -0.05, -0.2),
        (0.0, 1.0, 1.0),
        0.022,
        500,
        128,
        fur_of("Thigh"),
        deep=0.06,
    )
    piece(
        "RabbitFoot",
        s["foot"],
        s["foot"],
        j["Foot"],
        (0.1, -0.05, -0.2),
        (0.5, 0.35, 0.9),
        0.016,
        400,
        128,
        fur_of("Foot"),
    )


# Fish, butterflies and tumbleweed -----------------------------------------------------


def fish():
    body = join(
        0.08,
        ball((0, 0, -0.15), (0.2, 0.36, 0.78)),
        limb((0, 0.0, 0.2, 0.2), (0, 0.01, 0.95, 0.085), flat=0.7),
        ball((0, -0.02, -0.72), (0.13, 0.2, 0.26)),
    )
    fins = [
        ball((0, 0.4, 0.02), (0.022, 0.2, 0.26), axes((0, 0.9, 0.42), (0, -0.42, 0.9))),
        ball((0, -0.32, 0.45), (0.022, 0.17, 0.14), axes((0, -0.8, 0.6), (0, -0.6, -0.8))),
    ]
    side = both(ball((0.25, -0.17, -0.32), (0.12, 0.02, 0.17), axes((0.35, 0.9, 0), (0.55, -0.2, 0.8))))
    whole = join(0.03, body, *fins, side)
    whole = join(0.01, whole, both(ball((0.13, 0.06, -0.72), (0.03, 0.05, 0.05))))
    fan = join(
        0.04,
        limb((0, 0.01, 0.86, 0.07), (0, 0.01, 1.05, 0.05), flat=0.5),
        ball((0, 0.2, 1.2), (0.02, 0.27, 0.13), axes((0, 0.86, 0.5), (0, -0.5, 0.86))),
        ball((0, -0.18, 1.2), (0.02, 0.27, 0.13), axes((0, -0.86, 0.5), (0, 0.5, 0.86))),
    )

    def scales(p):
        row = np.round(p[:, 1] / 0.05)
        a = p[:, 2] / 0.06 + (row % 2) * 0.5
        return np.hypot(a - np.round(a), p[:, 1] / 0.05 - row)

    def finish(p, c, fin):
        x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
        thin = (x < 0.035) & ((y > 0.3) | (y < -0.3) | (z > 1.02)) | (x > 0.21)
        rays = 0.5 + 0.5 * np.sin(np.arctan2(y - 0.05, z - (0.7 if fin is None else 0.95)) * 46)
        c = c * (1 - 0.22 * soft(scales(p), 0.35, 0.6)[:, None] * ~thin[:, None])
        c = np.where(thin[:, None], c * (0.72 + 0.3 * rays[:, None]), c)
        gill = np.abs(np.hypot(y * 0.85, z + 0.72) - 0.28)
        c = over(c, c * 0.45, (1 - soft(gill, 0.008, 0.025)) * (z > -0.7) * (np.abs(y) < 0.2))
        eye = np.hypot(y - 0.06, z + 0.72)
        c = over(c, rgb(214, 186, 92), (1 - soft(eye, 0.05, 0.056)) * (x > 0.08))
        c = over(c, rgb(12, 12, 14), (1 - soft(eye, 0.03, 0.036)) * (x > 0.08))
        return over(
            c, rgb(50, 40, 40), (1 - soft(np.abs(y + 0.06 + (z + 0.9) * 0.2), 0.004, 0.012)) * (z < -0.84) * 0.7
        )

    def trout(p, n):
        y = p[:, 1] + (noise(p * 6) - 0.5) * 0.08
        c = np.tile(rgb(168, 160, 122), (len(p), 1))
        c = over(c, rgb(84, 92, 58), soft(y, 0.0, 0.2))
        c = over(c, rgb(232, 226, 208), 1 - soft(y, -0.22, -0.06))
        c = over(c, rgb(206, 116, 112), (1 - soft(np.abs(y + 0.01), 0.03, 0.09)) * 0.65)
        q = np.stack([np.sign(p[:, 0]) * 3, p[:, 1] * 17, p[:, 2] * 17], 1)
        return finish(p, over(c, rgb(38, 36, 30), soft(noise(q), 0.72, 0.8) * soft(y, -0.05, 0.05)), None)

    def koi(p, n):
        blot = noise(p * vec(1.5, 2.4, 2.6) + 11) + 0.25 * noise(p * 7)
        c = over(np.tile(rgb(244, 236, 224), (len(p), 1)), rgb(232, 104, 34), soft(blot + p[:, 1] * 0.5, 0.52, 0.62))
        return finish(p, c, None)

    piece(
        "FishBody",
        whole,
        whole,
        (0, 0, 0),
        (-0.45, -0.7, -1.15),
        (0.45, 0.75, 1.15),
        0.017,
        1500,
        256,
        {"Trout": trout, "Koi": koi},
    )
    piece(
        "FishTail",
        fan,
        fan,
        (0, 0, 0.9),
        (-0.12, -0.6, 0.7),
        (0.12, 0.62, 1.5),
        0.013,
        400,
        128,
        {"Trout": trout, "Koi": koi},
    )


def butterfly():
    def outline(p):
        """Distance to the edge of the wing seen from above, and to its two halves."""
        flat = p * vec(1, 0, 1)
        fore = ball((0.3, 0, -0.17), (0.17, 1, 0.36), axes((0, 1, 0), (0.72, 0, -0.7)))(flat)
        hind = ball((0.23, 0, 0.17), (0.2, 1, 0.25), axes((0, 1, 0), (0.5, 0, 0.86)))(flat)
        root = limb((0.0, 0, -0.08, 0.03), (0.0, 0, 0.1, 0.03), (0.15, 0, 0.0, 0.08))(flat)
        return blend(blend(fore, hind, 0.02), root, 0.04), fore, hind

    def wing(p):
        return np.maximum(outline(p)[0], np.abs(p[:, 1]) - 0.011)

    def paint(main, second, edge, dots):
        def f(p, n):
            rim, fore, hind = outline(p)
            x, z = p[:, 0], p[:, 2]
            c = over(np.tile(main, (len(p), 1)), second, soft(np.hypot(x, z), 0.05, 0.5))
            angle = np.arctan2(z - 0.02, x + 0.05)
            vein = np.abs(np.sin(angle * 7.5)) * np.hypot(x + 0.05, z)
            c = over(c, edge, (1 - soft(vein, 0.006, 0.02)) * 0.85)
            c = over(c, edge, (1 - soft(np.abs(fore - hind), 0.004, 0.014)) * 0.6)
            c = over(c, edge, soft(rim, -0.075, -0.05))
            ring = np.abs(rim + 0.03)
            c = over(c, dots, (1 - soft(np.hypot(ring, (np.abs((angle * 9) % 1 - 0.5)) * 0.06), 0.011, 0.018)))
            return c * (0.93 + 0.14 * noise(p * 60)[:, None])

        return f

    ink = rgb(28, 22, 22)
    piece(
        "ButterflyWing",
        wing,
        wing,
        (0, 0, 0),
        (-0.08, -0.05, -0.62),
        (0.68, 0.05, 0.52),
        0.011,
        260,
        128,
        {
            "Monarch": paint(rgb(240, 142, 36), rgb(226, 100, 22), ink, rgb(250, 244, 230)),
            "Blue": paint(rgb(88, 168, 240), rgb(48, 98, 214), rgb(18, 22, 44), rgb(226, 238, 255)),
            "Yellow": paint(rgb(250, 230, 110), rgb(244, 206, 66), rgb(44, 36, 26), rgb(120, 160, 220)),
        },
    )
    body = join(
        0.02,
        limb((0, 0, -0.16, 0.035), (0, 0, -0.04, 0.045), (0, 0, 0.05, 0.03), (0, -0.01, 0.3, 0.022)),
        ball((0, 0, -0.2), 0.034),
        both(limb((0.012, 0.015, -0.22, 0.007), (0.09, 0.07, -0.4, 0.007), (0.1, 0.075, -0.42, 0.013))),
    )
    piece(
        "ButterflyBody",
        body,
        body,
        (0, 0, 0),
        (-0.15, -0.08, -0.47),
        (0.15, 0.12, 0.35),
        0.0075,
        500,
        128,
        {"": lambda p, n: rgb(46, 38, 34) * (0.8 + 0.5 * noise(p * 50)[:, None])},
    )


def tumbleweed():
    r = np.random.default_rng(7)
    twigs = []
    for k in range(46):
        out = r.normal(size=3)
        out /= np.linalg.norm(out)
        side = np.cross(out, r.normal(size=3))
        side /= np.linalg.norm(side)
        size, bend, thick = r.uniform(0.6, 0.97), r.uniform(1.2, 2.6), r.uniform(0.026, 0.036)
        stops = []
        for i in range(8):
            a = bend * i / 7
            at = (out * np.cos(a) + side * np.sin(a)) * size * (0.25 + 0.75 * min(1, i / 2.5)) + r.normal(
                size=3
            ) * 0.035
            stops.append((*at, thick * (1.25 - i / 12)))
        twigs.append(limb(*stops))
    whole = join(0.02, *twigs)
    piece(
        "Tumbleweed",
        whole,
        whole,
        (0, 0, 0),
        (-1.15,) * 3,
        (1.15,) * 3,
        0.024,
        7000,
        128,
        {
            "": lambda p, n: (
                over(
                    np.tile(rgb(186, 150, 98), (len(p), 1)),
                    rgb(120, 90, 58),
                    1 - soft(np.linalg.norm(p, axis=1), 0.3, 0.9),
                )
                * (0.8 + 0.4 * noise(p * 9)[:, None])
            )
        },
    )


def main():
    only = sys.argv[1:]
    for animal in (deer, rabbit, fish, butterfly, tumbleweed):
        animal()
    lines = [
        "--!strict",
        "-- Written by scripts/make-wildlife-kit.py. Don't edit by hand.",
        "-- The pieces in meshes/wildlife: their size, where their middle is measured",
        "-- from their joint, and where that joint is on the standing animal.",
        "",
        "export type Piece = { Size: Vector3, Middle: Vector3, Joint: Vector3 }",
        "",
        "return {",
    ]

    def v3(v):
        return "Vector3.new(" + ", ".join(f"{round(float(x), 3) + 0:g}" for x in v) + ")"

    for name in PIECES:
        if only and not any(name.startswith(o) for o in only):
            continue
        for made, (size, middle) in sorted(make(name).items()):
            lines += [
                f"\t{made} = {{",
                f"\t\tSize = {v3(size)},",
                f"\t\tMiddle = {v3(middle)},",
                f"\t\tJoint = {v3(PIECES[name][2])},",
                "\t},",
            ]
    if not only:  # a part of the animals would leave the rest out of the list
        SIZES.write_text("\n".join([*lines, "} :: { [string]: Piece }"]) + "\n")


if __name__ == "__main__":
    main()
