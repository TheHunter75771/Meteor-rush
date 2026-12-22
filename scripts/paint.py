"""Paints light and dark into a kit piece's points: soft shadow in corners and
folds, a tone of its own for every stone, board, tile and leaf, blotches, worn
edges and dirt near the ground.

Roblox multiplies these colors with the part's own Color and keeps its Material,
so one mesh still works in every color and needs no picture. If they are ever
lost on the way into Roblox, a piece just looks plain. Used by
make-village-kit.py and make-villager-kit.py.
"""

import math

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

# Colors are worked out the way they look on screen. Files should hold them as
# amounts of light (a power of 2.2), but importers differ, so this sits between.
POWER = 1.5
RAYS = 14


def blotches(points, size, seed=0):
    """Smooth noise from 0 to 1, about `size` studs from blotch to blotch."""
    p = points / size + seed * 17.3
    cell = np.floor(p).astype(np.int64)
    t = p - cell
    t = t * t * (3 - 2 * t)
    total = np.zeros(len(points))
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                x, y, z = cell[:, 0] + dx, cell[:, 1] + dy, cell[:, 2] + dz
                n = (x * 374761393 + y * 668265263 + z * 2147483647 + seed * 69069) & 0xFFFFFFFF
                n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
                n = ((n ^ (n >> 16)) & 0xFFFF) / 0xFFFF
                weight = np.where(dx, t[:, 0], 1 - t[:, 0]) * np.where(dy, t[:, 1], 1 - t[:, 1]) \
                    * np.where(dz, t[:, 2], 1 - t[:, 2])
                total += n * weight
    return total


def mix(points, size, seed=0):
    """Blotches with finer ones inside them."""
    return (blotches(points, size, seed) * 0.6 + blotches(points, size * 0.41, seed + 1) * 0.28
            + blotches(points, size * 0.17, seed + 2) * 0.12)


def lumps(count, edges):
    """Which separate lump (stone, board, leaf) every point belongs to."""
    label = np.arange(count)
    while True:
        low = np.minimum(label[edges[:, 0]], label[edges[:, 1]])
        new = label.copy()
        np.minimum.at(new, label[edges[:, 0]], low)
        np.minimum.at(new, label[edges[:, 1]], low)
        new = new[new]
        if (new == label).all():
            return np.unique(label, return_inverse=True)[1]
        label = new


def open_sky(points, normals, triangles, reach):
    """How much of its surroundings each point sees, from 0 (deep in a corner) to 1."""
    tree = BVHTree.FromPolygons(points.tolist(), triangles.tolist())
    k = np.arange(RAYS) + 0.5
    height = np.sqrt(1 - k / RAYS * 0.96)
    angle = k * math.pi * (3 - math.sqrt(5))
    flat = np.sqrt(1 - height**2)
    ways = np.stack([flat * np.cos(angle), flat * np.sin(angle), height], axis=1)
    side = np.cross(normals, np.where(np.abs(normals[:, 1:2]) < 0.9, (0.0, 1.0, 0.0), (1.0, 0.0, 0.0)))
    side /= np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-9)
    up = np.cross(normals, side)
    seen = np.ones(len(points))
    lift = min(0.02, reach * 0.04)
    for i, (point, normal, a, b) in enumerate(zip(points, normals, side, up)):
        start = Vector(point + normal * lift)
        blocked = 0.0
        for way in ways[:, :1] * a + ways[:, 1:2] * b + ways[:, 2:] * normal:
            far = tree.ray_cast(start, Vector(way), reach)[3]
            if far is not None:
                blocked += 1 - far / reach
        seen[i] = 1 - blocked / RAYS
    return seen


def paint(mesh, seed, reach=1.2, shadow=0.75, tone=0.08, tint=0.0, blotch=0.1, size=1.6, worn=0.0, dirt=0.0,
          dirt_high=1.0, folds=0.0, extra=None):
    """Writes the colors of one mesh.

    reach: how far away something still shades a point. shadow: how dark corners get.
    tone, tint: how much separate lumps differ in brightness and in warmth.
    blotch, size: stains and how big they are. worn: lighter edges.
    dirt, dirt_high: darker toward the bottom. folds: hollows of a smooth shape get
    darker and its ridges lighter. extra: a function of points and
    normals that returns more colors to multiply with, one row per point.
    """
    count = len(mesh.vertices)
    points = np.zeros(count * 3)
    mesh.vertices.foreach_get("co", points)
    points = points.reshape(-1, 3)
    normals = np.zeros(count * 3)
    mesh.vertices.foreach_get("normal", normals)
    normals = normals.reshape(-1, 3)
    edges = np.zeros(len(mesh.edges) * 2, dtype=np.int64)
    mesh.edges.foreach_get("vertices", edges)
    edges = edges.reshape(-1, 2)
    triangles = np.zeros(len(mesh.polygons) * 3, dtype=np.int64)
    mesh.polygons.foreach_get("vertices", triangles)
    triangles = triangles.reshape(-1, 3)

    light = 1 - shadow * (1 - open_sky(points, normals, triangles, reach)) ** 0.85
    light *= 1 - blotch * (1 - np.clip(mix(points, size, seed) * 1.8 - 0.4, 0, 1))
    if worn:
        # How far a point stands out over its neighbors.
        out = np.zeros(count)
        for a, b in (edges.T, edges[:, ::-1].T):
            way = points[a] - points[b]
            way /= np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-9)
            np.maximum.at(out, a, (way * normals[a]).sum(axis=1))
        light *= 1 - worn + worn * np.clip(out * 2.2, 0, 1)
    if folds:
        bend, near = np.zeros(count), np.zeros(count)
        for a, b in (edges.T, edges[:, ::-1].T):
            way = points[a] - points[b]
            far = np.maximum(np.linalg.norm(way, axis=1), 1e-6)
            np.add.at(bend, a, (way * normals[a]).sum(axis=1) / far)
            np.add.at(near, a, 1)
        bend /= np.maximum(near, 1)
        for _ in range(2):  # even it out, so it follows the folds and not single points
            total = bend.copy()
            np.add.at(total, edges[:, 0], bend[edges[:, 1]])
            np.add.at(total, edges[:, 1], bend[edges[:, 0]])
            bend = total / (near + 1)
        bend = (bend - np.median(bend)) / max(np.percentile(np.abs(bend - np.median(bend)), 90), 1e-6)
        light *= 1 + folds * np.clip(bend, -1.2, 0.8)
    if dirt:
        high = points[:, 1] - points[:, 1].min()
        light *= 1 - dirt * np.clip(1 - high / dirt_high * (0.6 + 0.8 * blotches(points, 0.7, seed + 5)), 0, 1)
    light /= max(np.percentile(light, 70), 0.05)  # so painting doesn't make a piece darker as a whole
    warm = np.zeros(count)
    if tone or tint:
        lump = lumps(count, edges)
        random = np.random.default_rng(seed)
        own = random.random((lump.max() + 1, 2))
        light *= 1 + tone * (0.35 - own[lump, 0])
        warm = (own[lump, 1] * 2 - 1) * tint
    color = light[:, None] * np.stack([1 - np.maximum(-warm, 0), 1 - np.abs(warm) * 0.35, 1 - np.maximum(warm, 0)], axis=1)
    if extra is not None:
        color = color * extra(points, normals)
    color = np.clip(color, 0.04, 1) ** POWER

    layer = mesh.color_attributes.new("Paint", "FLOAT_COLOR", "POINT")
    layer.data.foreach_set("color", np.concatenate([color, np.ones((count, 1))], axis=1).ravel())
    mesh.color_attributes.active_color = layer
