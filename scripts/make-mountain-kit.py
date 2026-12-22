"""Makes the mountain range around the Earth map: meshes/nature/Range01.glb and on.

The shape is a real one: the Teton Range in Wyoming, from the public domain
elevation data of the U.S. Geological Survey (3DEP), read through the open
"Terrain Tiles" data set on AWS. The east front of the range is bent into a ring
around the map. The colors are painted here from the shape itself: snow where it
can lie, bare rock where it is steep, loose stones under the cliffs, then grass
and forest. No photos or pictures from anywhere else are used.

    pip install numpy scipy pillow fast-simplification
    python3 scripts/make-mountain-kit.py

Writes src/shared/RangePieces.luau as well. EarthMountains puts the pieces up.
"""

import io
import json
import math
import struct
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import fast_simplification
import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "meshes" / "nature"
SIZES = ROOT / "src" / "shared" / "RangePieces.luau"
TILES = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/14/{}/{}.png"

# The map (keep in step with Config.Map.ArenaRadius and EarthShape).
ARENA = 800
INNER = ARENA + 24  # where the meshes begin, hidden inside the foothills
DEPTH = 860  # studs from there to the far side
FALL = math.radians(153)  # the waterfall, whose cliff stays terrain
CANYON = math.radians(225)  # red rock behind the canyon

SEGMENTS = 16
TRIANGLES = 100_000
PIXELS = 1024
PINES = 480
METERS = 6.9  # one pixel of the elevation data
ACROSS = 8.0  # meters in one stud, along the ground
UP = 6.4  # meters in one stud, upwards: a little steeper than life
VALLEY = 2075  # meters above the sea


def smooth(low, high, x):
    t = np.clip((x - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return a + (b - a) * t


def elevation():
    """The real range, in meters. North is up; the front of the range faces east."""
    x0, x1, y0, y1 = 3139, 3159, 5960, 5986

    def tile(at):
        for attempt in range(4):
            try:
                data = urllib.request.urlopen(TILES.format(*at), timeout=30).read()
                break
            except OSError:
                if attempt == 3:
                    raise
        rgb = np.asarray(Image.open(io.BytesIO(data)).convert("RGB")).astype(np.float32)
        return at, rgb[..., 0] * 256 + rgb[..., 1] + rgb[..., 2] / 256 - 32768

    land = np.zeros(((y1 - y0 + 1) * 256, (x1 - x0 + 1) * 256), np.float32)
    places = [(x, y) for x in range(x0, x1 + 1) for y in range(y0, y1 + 1)]
    with ThreadPoolExecutor(16) as pool:
        for (x, y), part in pool.map(tile, places):
            row, col = (y - y0) * 256, (x - x0) * 256
            land[row : row + 256, col : col + 256] = part
    return land


# Foot of the mountains, from north to south: (row, column) in pixels.
FRONT = np.array(
    [(240, 3790), (800, 3710), (1240, 3570), (1760, 3420), (2240, 3450), (2760, 3420), (3200, 3330), (3600, 3310),
     (4040, 3130), (4400, 3080), (4840, 2960), (5040, 2640), (5400, 2570), (5760, 2450), (6240, 2240), (6720, 2000)]
)  # fmt: skip
NORTH, SOUTH = 420, 6300
START = math.radians(300)  # the two ends meet here, and the highest peaks stand by the lake


class Range:
    """Height and pictures of the ring at (angle, studs outwards from INNER)."""

    def __init__(self):
        self.land = elevation()
        rows = np.arange(self.land.shape[0])
        self.front = ndimage.gaussian_filter1d(np.interp(rows, FRONT[:, 0], FRONT[:, 1]), 130)

    def rows_cols(self, angle, out):
        # Once around the map; the two ends of the range blend.
        turn = np.mod(angle - START, math.tau) / math.tau
        row = NORTH + turn * (SOUTH - NORTH)
        front = np.interp(row, np.arange(len(self.front)), self.front)
        return turn, row, front - (out - 14) * ACROSS / METERS

    def sample(self, picture, angle, out, order=1):
        turn, row, col = self.rows_cols(angle, out)
        value = ndimage.map_coordinates(picture, [row, col], order=order, mode="nearest")
        # Past the southern end, fade over to the land north of the start.
        late = smooth(0.955, 1, turn)
        if np.any(late > 0):
            other = row - (SOUTH - NORTH)
            col2 = np.interp(np.maximum(other, 0), np.arange(len(self.front)), self.front)
            col2 = col2 - (out - 14) * ACROSS / METERS
            before = ndimage.map_coordinates(picture, [np.maximum(other, 0), col2], order=order, mode="nearest")
            value = mix(value, before, late)
        return value

    def height(self, angle, out):
        h = (self.sample(self.land, angle, out) - VALLEY) / UP
        # The valley floor in front never drops under the foothills.
        base = -7 + 25 * smooth(0, 70, out) + 34 * smooth(60, 420, out) + 95 * smooth(520, 830, out)
        # Distant peaks close every valley, so no flat edge shows against the sky.
        peaks = 75 * noise(angle, 0 * out, 150, 41) + 34 * noise(angle, out, 52, 42) + 12 * noise(angle, out, 17, 43)
        base = base + (50 + peaks) * smooth(430, 760, out)
        h = np.where(h > base, h, base + (h - base) * 0.04)
        h = mix(base, h, smooth(6, 60, out))
        # Behind the waterfall the land stands back for the cliff and the cave.
        away = np.abs(np.mod(angle - FALL + math.pi, math.tau) - math.pi) * (INNER + out)
        # Behind it a high ridge of the same range is brought to the front, so it ends
        # in cliffs: buttresses with clefts between them, and a few broken ledges.
        ridge = (self.sample(self.land, angle - FALL + math.radians(122.5), out + 150) - VALLEY) / UP
        ridge = np.maximum(ridge * 0.8, 40 + 0.15 * out) + 9 * noise(angle, out, 44, 34)
        cleft = np.abs(noise(angle, out * 0.5, 46, 31)) ** 0.8 * 24 + np.abs(noise(angle, out * 0.7, 15, 32)) * 9
        rise = np.clip((out + 8 - cleft) / 46, 0, 1)
        step = rise * 3 + 0.9 * noise(angle, out * 0.5, 38, 33)
        ledge = (np.floor(step) + smooth(0.1, 0.8, step - np.floor(step)) - step) / 3
        rise = np.clip(rise + 0.8 * ledge * smooth(0, 0.3, rise) * smooth(1, 0.8, rise), 0, 1)
        cliff = ridge * rise + 4 * noise(angle, out, 10, 35) * smooth(0.02, 0.2, rise)
        beside = 1 - smooth(110, 260, away + 20 * noise(angle, out, 60, 36))
        h = np.maximum(h, mix(-7, cliff, beside))
        near = 1 - smooth(20, 36, away)
        h = mix(h, mix(-40, h, smooth(78, 104, out)), near)
        return h


FIELDS: dict = {}


def noise(angle, out, size, seed):
    """Smooth random values about -1 to 1, with bumps `size` studs wide. They go all
    the way around the ring, so neighboring pictures fit together."""
    length = math.tau * (INNER + 200)
    repeats = max(1, round(length / (size / 3 * 1024)))
    cell = length / repeats / 1024
    if (size, seed) not in FIELDS:
        field = np.random.default_rng(seed).standard_normal((1024, 1024))
        field = ndimage.gaussian_filter(field, size / cell / 2, mode="wrap")
        FIELDS[size, seed] = field / (field.std() * 2)
    where = [out / cell, angle / math.tau * repeats * 1024]
    return ndimage.map_coordinates(FIELDS[size, seed], where, order=1, mode="grid-wrap")


def color(*rgb):
    return np.array(rgb, float) / 255


def paint(kit, angle, out, step_a, step_r, seed):
    """The picture for a grid of places. `step_a`, `step_r`: studs between pixels."""
    h = kit.height(angle, out)
    shape = h.shape
    dr = np.gradient(h, axis=0) / step_r
    # A row of the picture climbs and falls a little, so take that out of the slope across.
    drift = np.gradient(out, axis=1)
    da = (np.gradient(h, axis=1) - dr * drift) / step_a
    slope = np.hypot(dr, da) * UP / ACROSS * 1.02  # of the real mountain
    wide = ndimage.gaussian_filter(h, (34, 22))
    middle = ndimage.gaussian_filter(h, (11, 7))
    fine = ndimage.gaussian_filter(h, 2)
    hollow = np.clip((wide - h) / 11, -1, 1)  # 1 in gullies, -1 on ridges
    crease = np.clip((middle - h) / 3.2, -1, 1)
    scratch = np.clip((fine - h) / 0.9, -1, 1)
    n1 = noise(angle, out, 46, 1)
    # On cliffs the grain follows the rock face, or it would be drawn out into streaks.
    face = smooth(0.8, 1.7, slope)
    n2, n3, n4 = (mix(noise(angle, out, size, k), noise(angle, h + 200, size, k), face) for size, k in ((11, 2), (2.6, 3), (0.8, 4)))

    red = 1 - smooth(0.62, 0.86, np.abs(np.mod(angle - CANYON + math.pi, math.tau) - math.pi))
    rock = mix(color(120, 114, 108), color(96, 93, 92), smooth(-0.6, 0.8, n1 + n2 * 0.5)[..., None])
    # Bands of darker and paler stone, tilted a little.
    layer = np.sin((h + 7 * n1 + angle * 260) * 0.42) * 0.5 + np.sin((h + 5 * n1) * 1.13 + 1.3) * 0.5
    rock = rock * (1 + 0.1 * layer + 0.1 * n2 + 0.08 * n3 + 0.06 * n4)[..., None]
    # Cracks: thin dark lines where two fields of noise cross zero.
    for size, seed_, deep in ((15, 51, 0.34), (6, 52, 0.24)):
        line_ = np.abs(noise(angle, (h + 200) * 0.55, size, seed_) + 0.25 * n3)
        rock = rock * (1 - deep * smooth(0.13, 0.02, line_) * smooth(0.55, 1.2, slope))[..., None]
    rock = rock * (1 + 0.1 * n3 * face + 0.09 * n4 * face)[..., None]
    # Beside the waterfall the stone is dark, like the wet cliff it falls from.
    wet = 1 - smooth(45, 210, np.abs(np.mod(angle - FALL + math.pi, math.tau) - math.pi) * (INNER + out) + out * 0.5 + 30 * n1)
    rock = rock * mix(np.ones(3), np.array([0.8, 0.84, 0.88]), wet[..., None])
    # It is as rough as that cliff, too: pits and lumps one to three studs wide.
    rock = rock * (1 + wet * (0.12 * n3 + 0.12 * n4))[..., None]
    warm = mix(color(158, 88, 60), color(186, 126, 90), smooth(-0.2, 0.5, layer + n2 * 0.4)[..., None])
    warm = warm * (1 + 0.1 * n2 + 0.1 * n3)[..., None]
    rock = mix(rock, warm, (red * (1 - smooth(95, 175, h + 14 * n1)))[..., None])
    look = rock

    # Loose stones lie at the foot of the cliffs, in the hollows.
    loose = (1 - smooth(0.72, 0.86, slope + 0.06 * n2)) * smooth(0.3, 0.45, slope) * smooth(-0.15, 0.3, hollow + n2 * 0.2)
    gravel = mix(color(146, 140, 131), color(176, 118, 86), red[..., None]) * (1 + 0.07 * n3 + 0.12 * n4)[..., None]
    look = mix(look, gravel, (loose * 0.85)[..., None])

    # Grass and low plants on ground that holds soil.
    line = 118 + 16 * n1 + 9 * n2 + 12 * hollow  # no trees above this
    soil = (1 - smooth(0.7, 0.84, slope + 0.1 * n2 + 0.05 * n3)) * (1 - smooth(line + 4, line + 34, h)) * (1 - 0.8 * red)
    green = mix(color(82, 96, 54), color(112, 110, 72), smooth(-0.4, 0.7, n2 + h / 160 - 0.4)[..., None])
    look = mix(look, green * (1 + 0.1 * n3 + 0.1 * n4)[..., None], soil[..., None])

    # Forest: many small crowns, each lit on top and dark at its foot.
    rng = np.random.default_rng(seed + 9)
    crowns = np.zeros(shape)
    for size, share in ((3.4, 0.010), (2.4, 0.022)):
        dots = (rng.random(shape) < share).astype(float) * rng.uniform(0.6, 1, shape)
        crowns = np.maximum(crowns, ndimage.gaussian_filter(dots, size * 0.5) * size**2 * 1.55)
    dense = (1 - smooth(0.74, 1.0, slope + 0.1 * n2)) * (1 - smooth(line - 16, line + 6, h))
    dense = dense * smooth(-0.2, 0.02, n1 * 0.35 + n2 * 0.6 + n3 * 0.2 + 0.36) * (1 - 0.92 * red)
    trees = np.clip(crowns * 1.7, 0, 1)
    wood = mix(color(30, 41, 29), color(72, 94, 56), np.clip(crowns * 0.9 + 0.12 * n4, 0, 1)[..., None])
    look = mix(look, wood, (dense * mix(0.72, 1, trees))[..., None])

    # Snow stays where it is not too steep: high up everywhere, lower down only in
    # hollows and gullies. Its edge is sharp, broken by ledges.
    keeps = 1.02 - slope * 0.92 + 0.42 * hollow + 0.3 * crease + 0.12 * n2 + 0.08 * n3
    high = smooth(105, 200, h + 14 * n1)
    snow = smooth(0.0, 0.07, keeps - mix(0.95, -0.02, high)) * smooth(96, 124, h + 10 * n2)
    white = color(232, 238, 246) * (1 - 0.06 * np.clip(hollow, 0, 1) + 0.02 * n3)[..., None]
    look = mix(look, white, snow[..., None])

    # Relief finer than the mesh, and soft shadow in hollows and cracks.
    sharp_r = np.gradient(h - middle, axis=0) / step_r
    sharp_a = (np.gradient(h - middle, axis=1) - sharp_r * drift) / step_a
    relief = np.clip(sharp_r * -0.34 + sharp_a * 0.3, -0.34, 0.34)
    dark = 1 - 0.2 * np.clip(hollow, 0, 1) - 0.2 * np.clip(crease, 0, 1) - 0.12 * np.clip(scratch, 0, 1)
    bright = 1 + 0.1 * np.clip(-crease, 0, 1) + 0.06 * np.clip(-scratch, 0, 1)
    # Sheer cliffs are streaked by water, not by shadow.
    look = look * mix(dark * bright * (1 + relief), 1.08 + 0.4 * relief, 0.88 * smooth(1.0, 1.9, slope))[..., None]
    return np.clip(look, 0, 1)


def pines(kit, count):
    """Where real trees stand on the lower slopes. They get smaller farther out, which
    makes the mountains look bigger."""
    rng = np.random.default_rng(12)
    found = []
    while len(found) < count:
        angle = rng.uniform(0, math.tau, 400)
        out = 26 + 230 * rng.random(400) ** 1.6
        h, e = kit.height(angle, out), 4
        dr = (kit.height(angle, out + e) - kit.height(angle, out - e)) / (2 * e)
        da = (kit.height(angle + e / 900, out) - kit.height(angle - e / 900, out)) / (2 * e)
        grove = noise(angle, out, 46, 1) * 0.6 + noise(angle, out, 11, 2) * 0.6 > 0.16
        dry = np.abs(np.mod(angle - CANYON + math.pi, math.tau) - math.pi) < 0.72
        fall = np.abs(np.mod(angle - FALL + math.pi, math.tau) - math.pi) * 860 < 150
        good = grove & ~dry & ~fall & (np.hypot(dr, da) < 0.95) & (h > 6) & (h < 95)
        for a, o, y in zip(angle[good], out[good], h[good]):
            size = rng.uniform(12, 19) * (1 - 0.45 * o / 256)
            found.append((math.cos(a) * (INNER + o), y - 0.8, math.sin(a) * (INNER + o), size))
    return found[:count]


def seen(kit, angles, outs, h):
    """Which places of the ring anyone inside the map can see."""
    a, o = np.meshgrid(angles, outs)
    x, z = np.cos(a) * (INNER + o), np.sin(a) * (INNER + o)
    visible = np.zeros(h.shape, bool)
    around = np.concatenate([h, h[:, :1]], 1)

    def ground(px, pz):
        r = np.hypot(px, pz) - INNER
        col = np.mod(np.arctan2(pz, px), math.tau) / math.tau * len(angles)
        row = np.interp(r, outs, np.arange(len(outs)))
        up = ndimage.map_coordinates(around, [row, col], order=1, mode="nearest")
        return np.where(r < 0, -50, up)

    eyes = [(0, 0)] + [(math.cos(t) * r, math.sin(t) * r) for r, n in ((420, 8), (770, 20)) for t in np.arange(n) / n * math.tau]
    for ex, ez in eyes:
        clear = ~visible
        px, pz, py = x[clear], z[clear], h[clear] + 2
        open_ = np.ones(px.shape, bool)
        for t in np.linspace(0.015, 0.75, 56) ** 1.25:
            open_ &= ground(px + (ex - px) * t, pz + (ez - pz) * t) < py + (70 - py) * t
        spot = np.zeros(h.shape, bool)
        spot[clear] = open_
        visible |= spot
    return ndimage.binary_dilation(visible, iterations=3)


def write(name, points, normals, uvs, faces, picture):
    data = io.BytesIO()
    # A few steps fewer per color make the file half as big and can't be seen.
    pixels = (np.clip(picture, 0, 1) * 63 + 0.5).astype(np.uint8) * 4
    Image.fromarray(pixels).save(data, "PNG")
    low, high = points.min(0), points.max(0)
    middle = (low + high) / 2
    points = (points - middle).astype("<f4")
    parts = [
        points.tobytes(),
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
    triangle = {"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}
    surface = {"baseColorTexture": {"index": 0}, "metallicFactor": 0, "roughnessFactor": 1}
    text = json.dumps(
        {
            "asset": {"version": "2.0", "generator": "make-mountain-kit.py"},
            "scene": 0,
            "scenes": [{"nodes": [0]}],
            "nodes": [{"mesh": 0, "name": name}],
            "meshes": [{"name": name, "primitives": [triangle]}],
            "materials": [{"name": name, "pbrMetallicRoughness": surface}],
            "textures": [{"source": 0}],
            "images": [{"bufferView": 4, "mimeType": "image/png", "name": name}],
            "accessors": [
                {
                    "bufferView": 0,
                    "componentType": 5126,
                    "count": count,
                    "type": "VEC3",
                    "min": points.min(0).tolist(),
                    "max": points.max(0).tolist(),
                },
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
    with open(OUT / f"{name}.glb", "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(body)))
        f.write(struct.pack("<I4s", len(text), b"JSON") + text)
        f.write(struct.pack("<I4s", len(body), b"BIN\0") + body)
    return high - low, middle, len(data.getvalue())


def main():
    kit = Range()
    # A fine sheet around the whole ring, without what nobody can see.
    around, deep = 2048, 230
    angles = np.arange(around) / around * math.tau
    outs = np.linspace(0, 1, deep) ** 1.25 * DEPTH
    a, o = np.meshgrid(angles, outs)
    h = kit.height(a, o)
    show = seen(kit, angles, outs, h)
    points = np.stack([np.cos(a) * (INNER + o), h, np.sin(a) * (INNER + o)], -1).reshape(-1, 3)
    i = np.arange(deep * around).reshape(deep, around)
    j = np.roll(i, -1, 1)
    keep = (show & np.roll(show, -1, 1))[:-1] & (show & np.roll(show, -1, 1))[1:]
    a0, a1, b0, b1 = i[:-1][keep], j[:-1][keep], i[1:][keep], j[1:][keep]
    faces = np.concatenate([np.stack([a0, a1, b1], 1), np.stack([a0, b1, b0], 1)])
    used, faces = np.unique(faces, return_inverse=True)
    faces = faces.reshape(-1, 3)
    points = points[used]
    print(f"{show.mean():.0%} of the range can be seen, {len(faces)} triangles")
    points, faces = points.astype(np.float32), faces.astype(np.int32)
    for _ in range(8):  # it stops early on a sheet this ragged, so go again
        if len(faces) <= TRIANGLES * 1.02:
            break
        points, faces = fast_simplification.simplify(points, faces, target_count=TRIANGLES, agg=8)
    # Around the inner edge, long triangles can cut across the bend. Leave them out.
    edges = np.concatenate([(points[faces[:, i]] + points[faces[:, i - 1]]) / 2 for i in range(3)])
    faces = faces[(np.hypot(edges[:, 0], edges[:, 2]) > INNER - 5).reshape(3, -1).all(0)]
    # Every triangle must face up (and so towards the map).
    normal = np.cross(points[faces[:, 1]] - points[faces[:, 0]], points[faces[:, 2]] - points[faces[:, 0]])
    faces[normal[:, 1] < 0] = faces[normal[:, 1] < 0][:, ::-1]

    def place(p):
        return np.mod(np.arctan2(p[:, 2], p[:, 0]), math.tau), np.hypot(p[:, 0], p[:, 2]) - INNER

    angle, out = place(points)
    e = 2.5
    out = np.clip(out, 0, DEPTH)
    across = (kit.height(angle + e / (INNER + out), out) - kit.height(angle - e / (INNER + out), out)) / (2 * e)
    away = (kit.height(angle, out + e) - kit.height(angle, out - e)) / (2 * e)
    ca, sa = np.cos(angle), np.sin(angle)
    normals = np.stack([-away * ca + across * sa, np.ones(len(ca)), -away * sa - across * ca], 1)
    normals /= np.linalg.norm(normals, axis=1, keepdims=True)

    # Cliffs get hard edges: each steep triangle faces its own way.
    flat = np.cross(points[faces[:, 1]] - points[faces[:, 0]], points[faces[:, 2]] - points[faces[:, 0]])
    flat /= np.maximum(np.linalg.norm(flat, axis=1, keepdims=True), 1e-9)
    hard = smooth(0.86, 0.66, flat[:, 1])[:, None] * 0.75
    corner = faces.reshape(-1)
    split = np.repeat(hard[:, 0] > 0.02, 3)
    own = mix(normals[corner], np.repeat(flat, 3, 0), np.repeat(hard, 3, 0))
    own /= np.linalg.norm(own, axis=1, keepdims=True)
    fresh = np.arange(split.sum()) + len(points)
    points, normals = np.concatenate([points, points[corner[split]]]), np.concatenate([normals, own[split]])
    angle, out = np.concatenate([angle, angle[corner[split]]]), np.concatenate([out, out[corner[split]]])
    corner = corner.copy()
    corner[split] = fresh
    faces = corner.reshape(-1, 3)

    # Down the picture, pixels are shared out by the length of the slope itself, at every
    # angle, or steep rock would be stretched into streaks. Near slopes get the most.
    line = np.linspace(0, DEPTH, 860)
    aa, oo = np.meshgrid(angles, line)
    steep = np.hypot(np.gradient(kit.height(aa, oo), line, axis=0), 1)
    steep = ndimage.gaussian_filter(steep, (2, 3), mode=("nearest", "wrap")) / (1 + line[:, None] / 120)
    long = np.concatenate([np.zeros((1, around)), np.cumsum((steep[1:] + steep[:-1]) / 2, 0)])
    long /= long[-1]

    def down(angle, out):
        """How far down the picture a place is, from 0 to 1."""
        where = [out / DEPTH * (len(line) - 1), np.mod(angle, math.tau) / math.tau * around]
        table = np.concatenate([long, long[:, :1]], 1)
        return ndimage.map_coordinates(table, where, order=1, mode="nearest")

    wide = math.tau / SEGMENTS
    middle_angle = angle[faces[:, 0]]
    segment = np.floor(middle_angle / wide).astype(int) % SEGMENTS
    margin = 0.05
    lines = [
        "--!strict",
        "-- Written by scripts/make-mountain-kit.py. Don't edit by hand.",
        "-- The mountains around Earth: the size of each piece in meshes/nature and where",
        "-- its middle is, measured from the middle of the map.",
        "",
        "export type RangePiece = { Size: Vector3, Middle: Vector3 }",
        "",
        "local pieces: { [string]: RangePiece } = {",
    ]
    for s in range(SEGMENTS):
        mine = faces[segment == s]
        used, local = np.unique(mine, return_inverse=True)
        local = local.reshape(-1, 3)
        turn = np.mod(angle[used] - (s + 0.5) * wide + math.pi, math.tau) - math.pi
        u = 0.5 + turn / (wide * (1 + 2 * margin))
        v = down(angle[used], out[used])
        grid_u = (np.arange(PIXELS) + 0.5) / PIXELS
        grid_a = (s + 0.5) * wide + (grid_u - 0.5) * wide * (1 + 2 * margin)
        pa = np.broadcast_to(grid_a, (PIXELS, PIXELS))
        columns = [np.interp(grid_u, down(np.full(len(line), at), line), line) for at in grid_a]
        po = np.stack(columns, 1)
        step_a = (INNER + po) * wide * (1 + 2 * margin) / PIXELS
        step_r = np.maximum(np.gradient(po, axis=0), 1e-3)
        picture = paint(kit, pa, po, step_a, step_r, 100 + s * 20)
        name = f"Range{s + 1:02}"
        size, middle, weight = write(name, points[used], normals[used], np.stack([u, v], 1), local, picture)
        print(name, len(local), "triangles", np.round(size), f"{weight / 1e6:.1f} MB picture")
        size, middle = (", ".join(f"{x:.3f}" for x in values) for values in (size, middle))
        lines.append(f"\t{name} = {{ Size = Vector3.new({size}), Middle = Vector3.new({middle}) }},")
    lines += ["}", "", "-- Pines on the lower slopes: x, y, z and height, one after the other.", "local pines = {"]
    for tree in pines(kit, PINES):
        lines.append("\t" + ", ".join(f"{x:.1f}" for x in tree) + ",")
    lines += ["}", "", "return { Pieces = pieces, Pines = pines }"]
    SIZES.write_text("\n".join(lines) + "\n")


if __name__ == "__main__":
    main()
