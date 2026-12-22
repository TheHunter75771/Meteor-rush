"""Paints the two worlds you see from space on the trip to Vesper.

    python scripts/make-globes.py path/to/earth-blue-marble.jpg

Writes four GLBs for each world to meshes/rocket (EarthTile1 to 4 and VesperTile1
to 4), each with its own 1024 texture, and src/server/World/GlobePieces.luau with
their sizes. Together the four make the side of the ball that the camera sees.

Earth's land and sea are NASA's Blue Marble picture (public domain; the 4096 wide
copy ships with the npm package three-globe). Its clouds, and all of Vesper, are
made here from noise. The sun always stands in the same place in the film, so the
shadows of clouds and craters are painted in.

Needs numpy and Pillow. Every ball has a radius of 1; the game makes it bigger.
"""

import io
import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image

REPO = Path(__file__).resolve().parent.parent
OUT = REPO / "meshes" / "rocket"
SIZES = REPO / "src" / "server" / "World" / "GlobePieces.luau"
SIZE = 1024  # the biggest texture Roblox keeps
GRID = 40  # squares along one side of a tile
EDGE = 3  # pixels each tile paints past its edge, so no seam shows
SUN = np.array([-0.72, 0.42, 0.5])  # where the sun is, seen from the middle of the film's stage
SUN = SUN / np.linalg.norm(SUN)


# Noise ------------------------------------------------------------------------------

rng = np.random.default_rng(5)
TABLE = rng.permutation(4096).astype(np.int64)
SLOPES = rng.normal(0, 1, (4096, 3)).astype(np.float32)
SLOPES /= np.linalg.norm(SLOPES, axis=1, keepdims=True)


def noise(p):
    """Smooth 3D noise, about -1 to 1."""
    base = np.floor(p).astype(np.int64)
    f = (p - base).astype(np.float32)
    s = f * f * f * (f * (f * 6 - 15) + 10)
    out = 0
    for i in range(8):
        c = np.array([i & 1, i >> 1 & 1, i >> 2 & 1])
        k = base + c
        spot = TABLE[(TABLE[(TABLE[k[..., 0] & 4095] + k[..., 1]) & 4095] + k[..., 2]) & 4095]
        weight = np.prod(np.where(c == 1, s, 1 - s), axis=-1)
        out = out + weight * np.sum(SLOPES[spot] * (f - c), axis=-1)
    return out * 1.6


def fractal(p, octaves, gain=0.5):
    total, size = 0, 1.0
    for i in range(octaves):
        total = total + size * noise(p * 2.03**i + i * 17.3)
        size *= gain
    return total


def step(low, high, x):
    t = np.clip((x - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


# The part of the ball that is painted -----------------------------------------------


def frame(axis):
    """Two directions square to the axis: right and up."""
    axis = axis / np.linalg.norm(axis)
    right = np.cross([0, 1, 0], axis)
    right /= np.linalg.norm(right)
    return axis, right, np.cross(axis, right)


def directions(u, v, axis, reach):
    """Points on the ball. u and v are -1 to 1, `reach` is how many degrees 1 is."""
    axis, right, up = frame(axis)
    far = np.sqrt(u * u + v * v)
    angle = np.radians(reach) * far
    side = np.where(far > 1e-6, np.sin(angle) / np.maximum(far, 1e-6), np.radians(reach))
    return (
        np.cos(angle)[..., None] * axis + (side * u)[..., None] * right + (side * v)[..., None] * up
    ).astype(np.float32)


def shift(p, amount):
    """The same points moved a little toward the sun, along the ground."""
    q = p + SUN.astype(np.float32) * amount
    return q / np.linalg.norm(q, axis=-1, keepdims=True)


# Earth ------------------------------------------------------------------------------

MARBLE = None
EARTH_AXIS = np.array([0.0, 0.80, 0.60])  # up and toward the camera: only its top shows
EARTH_VIEW = (-76.0, 24.0)  # the longitude and latitude in the middle: the Caribbean and Florida


def clouds(p):
    drift = np.stack([noise(p * 2.2 + 3), noise(p * 2.2 + 31), noise(p * 2.2 + 57)], -1)
    q = p + drift * 0.16
    # A hurricane and two weaker storms turn the clouds around them.
    axis, right, up = frame(EARTH_AXIS)
    for x, y, size, turn in ((0.3, 0.06, 0.1, 4.2), (-0.5, 0.42, 0.24, 1.9), (0.3, 0.62, 0.22, 2.1)):
        eye = axis + right * x + up * y
        eye = eye / np.linalg.norm(eye)
        away = np.linalg.norm(p - eye, axis=-1)
        a = turn * np.exp(-((away / size) ** 2) * 1.6)
        c, s = np.cos(a)[..., None], np.sin(a)[..., None]
        q = eye + (q - eye) * c + np.cross(eye, q - eye) * s
    big = fractal(q * np.array([3.4, 6.0, 3.4]) + 9, 8, 0.6)
    wide = noise(p * 2.6 + 80)
    thick = step(0.02, 0.62, big + 0.42 * wide)
    puffs = step(0.12, 0.6, fractal(p * 30 + 4, 4, 0.6)) * step(-0.5, 0.35, wide + 0.4 * big)
    return np.clip(thick + 0.42 * puffs * (1 - thick), 0, 1)


def earth(p):
    axis, right, up = frame(EARTH_AXIS)
    # Turn the ball so the chosen place is in the middle.
    lon, lat = np.radians(EARTH_VIEW[0]), np.radians(EARTH_VIEW[1])
    a, b, c = p @ right, p @ up, p @ axis
    y = c * np.sin(lat) + b * np.cos(lat)
    depth = c * np.cos(lat) - b * np.sin(lat)
    longitude = (np.arctan2(a, depth) + lon + np.pi) / (2 * np.pi) % 1
    latitude = 0.5 - np.arcsin(np.clip(y, -1, 1)) / np.pi
    h, w = MARBLE.shape[:2]
    x, z = longitude * w - 0.5, np.clip(latitude * h - 0.5, 0, h - 1.001)
    i, j = np.floor(x).astype(int), np.floor(z).astype(int)
    fx, fz = (x - i)[..., None], (z - j)[..., None]
    i0, i1 = i % w, (i + 1) % w
    land = (MARBLE[j, i0] * (1 - fx) + MARBLE[j, i1] * fx) * (1 - fz)
    land += (MARBLE[j + 1, i0] * (1 - fx) + MARBLE[j + 1, i1] * fx) * fz
    land = land**0.86 * np.array([1.05, 1.06, 1.08])  # the picture is rather dark
    sky = clouds(p)
    shadow = clouds(shift(p, 0.009))
    color = land * (1 - 0.5 * shadow * (1 - sky))[..., None]
    lit = 0.80 + 0.2 * step(-0.25, 0.25, sky - clouds(shift(p, 0.006)) + 0.12)
    color = color * (1 - sky[..., None]) + (np.array([0.95, 0.97, 1.0]) * lit[..., None]) * sky[..., None]
    # Air makes everything paler and bluer toward the rim that the camera sees.
    rim = step(0.985, 0.62, p @ axis)[..., None]
    return color * (1 - 0.42 * rim) + np.array([0.40, 0.62, 0.95]) * 0.42 * rim


# Vesper -----------------------------------------------------------------------------

VESPER_AXIS = np.array([0.0, 0.0, 1.0])  # straight at the camera


def holes():
    found = []
    for _ in range(420):
        d = rng.normal(0, 1, 3)
        d[2] = abs(d[2]) * 1.2
        d /= np.linalg.norm(d)
        found.append((d, 0.012 + 0.15 * rng.random() ** 5))
    return found


HOLES = holes()


def height(p):
    """How high Vesper's ground is, and how fresh (pale) the dust there is."""
    rough = np.stack([noise(p * 3 + 5), noise(p * 3 + 25), noise(p * 3 + 45)], -1)
    q = p + rough * 0.1
    high = fractal(q * 2.4 + 2, 9, 0.53) * 0.030
    ridge = 1 - np.abs(noise(q * 5.2 + 70))
    high += 0.018 * step(0.72, 1, ridge) * step(-0.1, 0.4, noise(p * 1.9 + 90))
    pale = np.zeros(p.shape[:-1], np.float32)
    for hole, size in HOLES:
        away = np.linalg.norm(p - hole, axis=-1) / size
        near = away < 7
        if not near.any():
            continue
        x = away[near]
        wobble = 1 + 0.09 * noise(p[near] * (5 / size) ** 0.8)
        x = x * wobble
        bowl = np.where(x < 1, (np.minimum(x * x, 1) - 1) * 0.16, 0)
        floor = np.maximum(bowl, -0.11)
        rim = 0.055 * np.exp(-(((x - 1.03) / 0.16) ** 2)) + 0.02 * np.exp(-np.maximum(x - 1, 0) * 2.4) * (x > 1)
        peak = 0.05 * np.exp(-((x / 0.17) ** 2)) * (size > 0.07)
        high[near] += (floor + rim + peak) * size
        if int(size * 1e5) % 5 == 0:  # the young ones threw out bright rays
            d = p[near] - hole
            _, right, up = frame(hole)
            turn = np.arctan2(d @ up, d @ right)
            rays = 0.5 + 0.5 * np.sin(turn * 11 + 3 * np.sin(turn * 3 + size * 900))
            pale[near] += np.exp(-np.maximum(x - 0.9, 0) * 0.75) * (0.35 + 0.65 * rays) * (x > 0.85) * 0.55
    return high, pale


def vesper(p):
    high, pale = height(p)
    slope = (height(shift(p, 0.0035))[0] - high) / 0.0035
    lit = np.clip(1 - 1.35 * slope, 0.35, 1.75)
    plains = step(-0.25, 0.3, fractal(p * 1.7 + 40, 5))
    dust = step(-0.4, 0.5, fractal(p * 4.4 + 12, 6))
    color = np.array([0.25, 0.25, 0.29]) * (1 - plains[..., None]) + np.array([0.55, 0.54, 0.57]) * plains[..., None]
    color = color * (0.78 + 0.4 * dust)[..., None]
    rust = step(0.1, 0.6, fractal(p * 2.6 + 66, 4))[..., None]
    color = color * (1 - 0.4 * rust) + np.array([0.44, 0.38, 0.43]) * 0.4 * rust
    moss = (step(0.0, 0.5, fractal(p * 3.4 + 52, 7, 0.6)) * step(0.35, -0.15, high / 0.03))[..., None]
    color = color * (1 - 0.6 * moss) + np.array([0.20, 0.36, 0.33]) * (0.7 + 0.5 * dust)[..., None] * 0.6 * moss
    color = color + np.clip(pale, 0, 1)[..., None] * np.array([0.30, 0.28, 0.31])
    color = color * lit[..., None]
    # Glowing rivers run through the lowlands and gather in lakes.
    vein = np.abs(fractal(p * 3.1 + 21, 6, 0.55))
    low = step(0.3, -0.2, high / 0.03) * step(0.05, 0.5, noise(p * 2.1 + 33) + 0.3)
    river = step(0.034, 0.012, vein) * low
    glow = step(0.12, 0.0, vein) * low * 0.35
    teal = np.array([0.20, 0.92, 0.90])
    color = color * (1 - river[..., None]) + teal * river[..., None] + teal * glow[..., None] * 0.35
    rim = step(0.7, 0.05, p @ VESPER_AXIS)[..., None]
    return color * (1 - 0.35 * rim) + np.array([0.46, 0.46, 0.66]) * 0.35 * rim


# Files --------------------------------------------------------------------------------


def write(name, points, normals, uvs, faces, picture):
    data = io.BytesIO()
    picture.save(data, "JPEG", quality=93, subsampling=0)
    chunks = [
        points.astype("<f4").tobytes(),
        normals.astype("<f4").tobytes(),
        uvs.astype("<f4").tobytes(),
        faces.astype("<u2").tobytes(),
        data.getvalue(),
    ]
    blob, views = b"", []
    for i, chunk in enumerate(chunks):
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(chunk)})
        if i < 4:
            views[-1]["target"] = 34963 if i == 3 else 34962
        blob += chunk + b"\0" * (-len(chunk) % 4)
    low, high = points.min(0).tolist(), points.max(0).tolist()
    accessors = [
        {"bufferView": 0, "componentType": 5126, "count": len(points), "type": "VEC3", "min": low, "max": high},
        {"bufferView": 1, "componentType": 5126, "count": len(points), "type": "VEC3"},
        {"bufferView": 2, "componentType": 5126, "count": len(points), "type": "VEC2"},
        {"bufferView": 3, "componentType": 5123, "count": faces.size, "type": "SCALAR"},
    ]
    gltf = {
        "asset": {"version": "2.0", "generator": "make-globes.py"},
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
            {"name": name, "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0, "roughnessFactor": 1}}
        ],
        "textures": [{"source": 0, "sampler": 0}],
        "samplers": [{"wrapS": 33071, "wrapT": 33071}],
        "images": [{"bufferView": 4, "mimeType": "image/jpeg", "name": name}],
        "accessors": accessors,
        "bufferViews": views,
        "buffers": [{"byteLength": len(blob)}],
    }
    text = json.dumps(gltf, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(OUT / f"{name}.glb", "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)))
        f.write(struct.pack("<I4s", len(text), b"JSON") + text)
        f.write(struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def globe(name, paint, axis, reach):
    lines = []
    for tile, (x0, y0) in enumerate(((-1, 0), (0, 0), (-1, -1), (0, -1)), 1):
        # Pixels go from the top left; the outer EDGE pixels lie past the tile.
        inner = SIZE - 2 * EDGE
        across = x0 + (np.arange(SIZE) + 0.5 - EDGE) / inner
        down = y0 + 1 - (np.arange(SIZE) + 0.5 - EDGE) / inner
        u, v = np.meshgrid(across, down)
        color = np.clip(paint(directions(u, v, axis, reach)), 0, 1)
        picture = Image.fromarray((color * 255).astype(np.uint8))

        k = np.linspace(0, 1, GRID + 1)
        gu, gv = np.meshgrid(k, k)
        points = directions(x0 + gu, y0 + gv, axis, reach).reshape(-1, 3)
        uvs = np.stack([EDGE + gu * inner, SIZE - EDGE - gv * inner], -1).reshape(-1, 2) / SIZE
        faces = []
        for j in range(GRID):
            for i in range(GRID):
                corner = [(x0 + k[i + a]) ** 2 + (y0 + k[j + b]) ** 2 for a in (0, 1) for b in (0, 1)]
                if min(corner) > 1:
                    continue
                n = j * (GRID + 1) + i
                faces += [(n, n + 1, n + GRID + 2), (n, n + GRID + 2, n + GRID + 1)]
        faces = np.array(faces)
        used, faces = np.unique(faces, return_inverse=True)
        points, uvs, faces = points[used], uvs[used], faces.reshape(-1, 3)
        write(f"{name}{tile}", points, points, uvs, faces, picture)
        low, high = points.min(0), points.max(0)
        size, middle = high - low, (high + low) / 2

        def vector(q):
            return "Vector3.new(" + ", ".join(f"{n:.5f}".rstrip("0").rstrip(".") for n in q) + ")"

        lines.append(f"\t{name}{tile} = {{ Size = {vector(size)}, Middle = {vector(middle)} }},")
        print(name, tile, len(faces), "triangles")
    return lines


if __name__ == "__main__":
    MARBLE = np.asarray(Image.open(sys.argv[1]).convert("RGB"), np.float32) / 255
    rows = globe("EarthTile", earth, EARTH_AXIS, 66)
    rows += globe("VesperTile", vesper, VESPER_AXIS, 96)
    SIZES.write_text(
        "\n".join(
            [
                "--!strict",
                "-- Written by scripts/make-globes.py. Don't edit by hand.",
                "-- The size of each painted piece of a ball with a radius of 1 stud, and where its",
                "-- middle is measured from the middle of the ball.",
                "",
                "export type GlobePiece = { Size: Vector3, Middle: Vector3 }",
                "",
                "return {",
                *rows,
                "} :: { [string]: GlobePiece }",
                "",
            ]
        )
    )
