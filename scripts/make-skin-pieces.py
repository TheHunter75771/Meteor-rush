#!/usr/bin/env python3
"""Cuts each pickaxe model into three pieces, so skins can color them separately.

    python3 scripts/make-skin-pieces.py meshes/pickaxes meshes/skins

For every <Id>.glb it writes <Id>Grip.glb (the handle and the block on top),
<Id>Head.glb (the two picks) and <Id>Glow.glb (the tips, collars and handle end).
Shared/SkinFinish colors them. Needs numpy.

All three pieces keep the size and middle of the whole pickaxe: each gets two specks,
too small to see, in opposite corners. The game can then place a piece exactly where
the whole model was.
"""

import json
import struct
import sys
from pathlib import Path

import numpy as np

TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def read(path):
    raw = path.read_bytes()
    size = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20 : 20 + size])
    data = raw[20 + size + 8 :]

    def accessor(index):
        a = doc["accessors"][index]
        view = doc["bufferViews"][a["bufferView"]]
        kind, wide = np.dtype(TYPES[a["componentType"]]), WIDTH[a["type"]]
        start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        stride = view.get("byteStride", kind.itemsize * wide)
        if stride == kind.itemsize * wide:
            return np.frombuffer(data, kind, a["count"] * wide, start).reshape(-1, wide)
        rows = [np.frombuffer(data, kind, wide, start + i * stride) for i in range(a["count"])]
        return np.array(rows)

    part = doc["meshes"][0]["primitives"][0]
    points = accessor(part["attributes"]["POSITION"]).astype(float)
    if "NORMAL" in part["attributes"]:
        normals = accessor(part["attributes"]["NORMAL"]).astype(float)
    else:
        normals = np.zeros_like(points)
    return points, normals, accessor(part["indices"]).reshape(-1, 3).astype(int)


def cut(points, normals, faces, axis, at):
    """Slices every triangle that crosses the plane points[:, axis] == at."""
    side = points[:, axis] - at
    side[np.abs(side) < 1e-7] = 0
    over = np.sign(side)[faces]
    crosses = (over.max(1) > 0) & (over.min(1) < 0)
    new_points, new_normals, new_faces = [points], [normals], [faces[~crosses]]
    count, made = len(points), {}

    def between(i, j):
        nonlocal count
        key = (min(i, j), max(i, j))
        if key not in made:
            t = side[key[0]] / (side[key[0]] - side[key[1]])
            new_points.append((points[key[0]] * (1 - t) + points[key[1]] * t)[None])
            normal = normals[key[0]] * (1 - t) + normals[key[1]] * t
            new_normals.append((normal / max(np.linalg.norm(normal), 1e-9))[None])
            made[key] = count
            count += 1
        return made[key]

    for face in faces[crosses]:
        for want in (1, -1):
            ring = []
            for k in range(3):
                i, j = face[k], face[(k + 1) % 3]
                if side[i] * want >= 0:
                    ring.append(i)
                if side[i] * side[j] < 0:
                    ring.append(between(i, j))
            for k in range(1, len(ring) - 1):
                new_faces.append(np.array([[ring[0], ring[k], ring[k + 1]]]))
    return np.vstack(new_points), np.vstack(new_normals), np.vstack(new_faces)


HANDLE_TOP = 0.27  # shares of the pickaxe's height, measured from its middle
HANDLE_END = -0.445
BLOCK = 0.095  # half the width of the block in the middle of the head
TIP = 0.76  # the picks glow past this share of their reach
LOOSE = 0.13  # nothing on the handle is farther from its middle line than this


def split(points, normals, faces):
    """Cuts along the borders, then returns the mesh and each triangle's piece:
    0 = grip (with the block the picks grow from), 1 = head, 2 = glow."""
    low, high = points.min(0), points.max(0)
    tall = high[1] - low[1]
    p = (points - (low + high) / 2) / tall
    reach = p[:, 0].max()

    def away_and_height():
        corners = p[faces]
        return np.hypot(corners[:, :, 0], corners[:, :, 2]).max(1), corners[:, :, 1].mean(1)

    # Collars are the bands where the handle is clearly thicker than usual.
    away, y = away_and_height()
    thick = np.percentile(away[(y > -0.42) & (y < 0.15) & (away < 0.12)], 60)
    edges = np.linspace(HANDLE_END, HANDLE_TOP, 72)
    bands = []
    for a, b in zip(edges, edges[1:]):
        here = (away < LOOSE) & (y >= a) & (y < b)
        if here.any() and np.percentile(away[here], 75) > thick * 1.22:
            if bands and a - bands[-1][1] < 0.012:
                bands[-1][1] = b
            else:
                bands.append([a, b])
    bands = [band for band in bands if 0.015 < band[1] - band[0] < 0.12]

    for axis, at in (
        [(1, HANDLE_END), (1, HANDLE_TOP)]
        + [(1, edge) for band in bands for edge in band]
        + [(0, side * x) for side in (-1, 1) for x in (BLOCK, LOOSE, reach * TIP)]
    ):
        p, normals, faces = cut(p, normals, faces, axis, at)

    middle = p[faces].mean(1)
    x, y = np.abs(middle[:, 0]), middle[:, 1]
    away, _ = away_and_height()
    handle = (y < HANDLE_TOP) & (x < LOOSE)
    piece = np.where(handle | (x < BLOCK), 0, 1)
    piece[x > reach * TIP] = 2
    piece[handle & (y < HANDLE_END)] = 2
    for a, b in bands:
        piece[handle & (y > a) & (y < b)] = 2
    return p * tall + (low + high) / 2, normals, faces, piece


def write(path, points, normals, faces, corners):
    used, flat = np.unique(faces, return_inverse=True)
    v, n, f = points[used], normals[used], flat.reshape(-1, 3)
    low, high = corners
    speck = (high - low).max() * 0.0008
    for corner, inward in ((low, 1), (high, -1)):
        start = len(v)
        steps = np.array([[0, 0, 0], [speck, 0, 0], [0, speck, speck]]) * inward
        v = np.vstack([v, corner + steps])
        n = np.vstack([n, np.tile([0.0, 1.0, 0.0], (3, 1))])
        f = np.vstack([f, [start, start + 1, start + 2]])
    parts = [v.astype("<f4").tobytes(), n.astype("<f4").tobytes(), f.astype("<u4").tobytes()]
    views, at = [], 0
    for i, blob in enumerate(parts):
        views.append({"buffer": 0, "byteOffset": at, "byteLength": len(blob), "target": 34963 if i == 2 else 34962})
        at += len(blob)
    v32 = v.astype("<f4")
    doc = {
        "asset": {"version": "2.0", "generator": "make-skin-pieces.py"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"mesh": 0, "name": path.stem}],
        "meshes": [{"name": path.stem, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1}, "indices": 2}]}],
        "buffers": [{"byteLength": at}],
        "bufferViews": views,
        "accessors": [
            {
                "bufferView": 0,
                "componentType": 5126,
                "count": len(v),
                "type": "VEC3",
                "min": v32.min(0).tolist(),
                "max": v32.max(0).tolist(),
            },
            {"bufferView": 1, "componentType": 5126, "count": len(v), "type": "VEC3"},
            {"bufferView": 2, "componentType": 5125, "count": f.size, "type": "SCALAR"},
        ],
    }
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    body = b"".join(parts)
    total = 12 + 8 + len(text) + 8 + len(body)
    path.write_bytes(
        struct.pack("<4sII", b"glTF", 2, total)
        + struct.pack("<I4s", len(text), b"JSON")
        + text
        + struct.pack("<I4s", len(body), b"BIN\0")
        + body
    )


def main():
    source, target = Path(sys.argv[1]), Path(sys.argv[2])
    target.mkdir(parents=True, exist_ok=True)
    for path in sorted(source.glob("*.glb")):
        points, normals, faces = read(path)
        corners = (points.min(0), points.max(0))
        points, normals, faces, piece = split(points, normals, faces)
        for index, name in enumerate(("Grip", "Head", "Glow")):
            chosen = faces[piece == index]
            assert len(chosen) > 0, f"{path.stem} has no {name}"
            write(target / f"{path.stem}{name}.glb", points, normals, chosen, corners)
        print(path.stem, [int((piece == i).sum()) for i in range(3)])


main()
