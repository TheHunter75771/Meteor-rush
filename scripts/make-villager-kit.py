"""Makes the villager kit: one GLB per body part, face, hairstyle, garment and
tool in meshes/villagers, plus src/shared/VillagerPieces.luau with their sizes.

Run it with Blender's Python module (pip install bpy):

    python scripts/make-villager-kit.py            # every piece
    python scripts/make-villager-kit.py Hair Torso # only names starting so

All numbers are studs. X is a villager's right, Y is up and they face -Z. People
are soft shapes, so each piece is a formula for "how far is this point from the
surface" built from blended balls and rounded sticks. The formula is turned into
a mesh, then thinned out to a triangle budget. Clothes reuse the formula of the
body under them, so they always fit.

Every piece is one mesh with no texture: the game gives it a color and material.
It is measured from the joint it turns around (see Rig in src/client/Villager.luau).
The same script always makes the same files, so unchanged pieces aren't uploaded
again.
"""

import importlib.util
import math
import random
from pathlib import Path

import bpy  # first: it makes bmesh and mathutils importable
import numpy as np

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("refinery_kit", HERE / "make-refinery-kit.py")
kit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(kit)
spec = importlib.util.spec_from_file_location("paint", HERE / "paint.py")
paint = importlib.util.module_from_spec(spec)
spec.loader.exec_module(paint)

kit.OUT = HERE.parent / "meshes" / "villagers"
kit.SIZES = HERE.parent / "src" / "shared" / "VillagerPieces.luau"
kit.SOURCE, kit.FOLDER = "make-villager-kit.py", "meshes/villagers"
kit.PIECES = {}
kit.SHARP_ANGLE = 62
TAU = math.tau
DETAIL = 0.62  # share of each piece's triangle budget to use. Lower is faster on phones


# --- Formulas ------------------------------------------------------------------
# p is an array of points. Each returns the distance to the surface, negative inside.


def ball(p, center, radii):
    q = p - np.array(center)
    if np.isscalar(radii):
        return np.linalg.norm(q, axis=1) - radii
    r = np.array(radii)
    near = np.linalg.norm(q / r, axis=1)
    return near * (near - 1) / np.maximum(np.linalg.norm(q / r**2, axis=1), 1e-6)


def stick(p, a, b, ra, rb=None):
    """A rounded stick from a to b, ra thick at a and rb at b."""
    rb = ra if rb is None else rb
    a, b = np.array(a, float), np.array(b, float)
    ab = b - a
    t = np.clip((p - a) @ ab / max(ab @ ab, 1e-9), 0, 1)
    return np.linalg.norm(p - a - t[:, None] * ab, axis=1) - (ra + (rb - ra) * t)


def path(p, points, radii):
    """Sticks end to end. radii: one number per point."""
    d = np.full(len(p), 9.0)
    for a, b, ra, rb in zip(points, points[1:], radii, radii[1:]):
        d = np.minimum(d, stick(p, a, b, ra, rb))
    return d


def block(p, center, size, corner=0.03):
    q = np.abs(p - np.array(center)) - (np.array(size) / 2 - corner)
    return np.linalg.norm(np.maximum(q, 0), axis=1) + np.minimum(q.max(axis=1), 0) - corner


def join(a, b, k=0.08):
    """Both shapes, melted together over about k studs."""
    h = np.maximum(k - np.abs(a - b), 0) / k
    return np.minimum(a, b) - h * h * k / 4


def both(a, b, k=0.0):
    """Only where the two shapes overlap."""
    return np.maximum(a, b) if k <= 0 else -join(-a, -b, k)


def cut(a, b, k=0.0):
    """The first shape with the second taken out."""
    return both(a, -b, k)


def ripple(p, size):
    """Soft bumps from -1 to 1, about `size` studs apart."""
    q = p * (TAU / size)
    x, y, z = q[:, 0], q[:, 1], q[:, 2]
    return (np.sin(x + 1.7 * np.sin(y * 0.61 + 0.4)) * np.cos(y * 0.83 + 1.3 * np.sin(z * 0.57))
            + np.sin(z * 0.91 + 1.1 * np.sin(x * 0.67 + 2.1))) / 2


def swing(p, x):
    """The points turned around the X axis by -x, to tilt a shape by x."""
    c, s = math.cos(-x), math.sin(-x)
    return np.stack([p[:, 0], c * p[:, 1] - s * p[:, 2], s * p[:, 1] + c * p[:, 2]], axis=1)


# --- Formula to mesh --------------------------------------------------------------


def surface(shape, low, high, step):
    """Points and four-sided faces around the inside of `shape` ("surface nets")."""
    axes = [np.arange(a, b + step, step) for a, b in zip(low, high)]
    grid = np.stack(np.meshgrid(*axes, indexing="ij"), axis=-1)
    size = grid.shape[:3]
    value = shape(grid.reshape(-1, 3)).reshape(size)
    inside = value < 0
    if inside[0].any() or inside[-1].any() or inside[:, 0].any() or inside[:, -1].any() \
            or inside[:, :, 0].any() or inside[:, :, -1].any():
        raise SystemExit("the shape sticks out of its box")

    def corner(array, c):
        return array[tuple(slice(o, n - 1 + o) for o, n in zip(c, array.shape[:3]))]

    total = np.zeros([n - 1 for n in size] + [3])
    count = np.zeros([n - 1 for n in size])
    corners = [(x, y, z) for x in (0, 1) for y in (0, 1) for z in (0, 1)]
    for a in corners:
        for axis in range(3):
            if a[axis]:
                continue
            b = tuple(1 if i == axis else n for i, n in enumerate(a))
            va, vb = corner(value, a), corner(value, b)
            crossing = (va < 0) != (vb < 0)
            t = np.where(crossing, va / np.where(crossing, va - vb, 1), 0)
            for i in range(3):
                total[..., i] += crossing * (t if i == axis else a[i])
            count += crossing
    used = count > 0
    number = np.full(used.shape, -1)
    number[used] = np.arange(used.sum())
    points = (np.argwhere(used) + total[used] / count[used][:, None]) * step + np.array([a[0] for a in axes])

    faces = []
    for axis in range(3):
        u, v = [(1, 2), (2, 0), (0, 1)][axis]
        ahead = [slice(None)] * 3
        behind = [slice(None)] * 3
        ahead[axis], behind[axis] = slice(1, None), slice(None, -1)
        a, b = inside[tuple(behind)], inside[tuple(ahead)]
        for leaving in (True, False):
            at = np.argwhere(a & ~b if leaving else ~a & b)
            if len(at) == 0:
                continue
            du, dv = np.eye(3, dtype=int)[u], np.eye(3, dtype=int)[v]
            quad = [at - du - dv, at - dv, at, at - du]
            quad = np.stack([number[tuple(q.T)] for q in quad], axis=1)
            faces.append(quad if leaving else quad[:, ::-1])
    faces = np.concatenate(faces)

    # Two small steps onto the exact surface, which sharpens the detail.
    for _ in range(2):
        d, e = shape(points), step * 0.2
        slope = np.stack([shape(points + e * n) - shape(points - e * n) for n in np.eye(3)], axis=1) / (2 * e)
        move = slope * (d / np.maximum((slope**2).sum(axis=1), 0.25))[:, None]
        far = np.linalg.norm(move, axis=1, keepdims=True)
        points = points - move * np.minimum(1, step * 0.4 / np.maximum(far, 1e-9))
    return points, faces


def carve(m, shape, low, high, step, triangles, hide=None):
    """Adds a formula's surface to the mesh, thinned out to a share of `triangles`.
    Faces deep inside `hide` (the body under a garment) are left out."""
    if isinstance(m, list):  # only the formula was asked for (see shape_of)
        m.append(shape)
        return
    triangles *= DETAIL
    points, faces = surface(shape, low, high, step)
    if hide is not None:
        faces = faces[hide(points[faces].mean(axis=1)) > -0.02]
        kept = np.unique(faces)
        number = np.zeros(len(points), int)
        number[kept] = np.arange(len(kept))
        points, faces = points[kept], number[faces]
    mesh = bpy.data.meshes.new("shape")
    mesh.from_pydata(points.tolist(), [], faces.tolist())
    thing = bpy.data.objects.new("shape", mesh)
    bpy.context.scene.collection.objects.link(thing)
    thing.modifiers.new("triangles", "TRIANGULATE")
    if len(faces) * 2 > triangles:
        thin = thing.modifiers.new("thin", "DECIMATE")
        thin.ratio = triangles / (len(faces) * 2)
    done = bpy.data.meshes.new_from_object(thing.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    done.validate()  # thinning can leave doubled faces
    m.bm.from_mesh(done)
    bpy.data.objects.remove(thing)  # or it would be exported too


def piece(build):
    """Registers a piece. Its function gets a mesh and its own random numbers."""
    def run(m):
        build(m, random.Random(build.__name__))
    kit.PIECES[build.__name__] = run
    return build


def shape_of(name):
    """The formula of a piece that is made with one carve()."""
    caught = []
    kit.PIECES[name](caught)
    return caught[0]


# --- Lying on a surface: seams, stripes, stitches and small dots -----------------------------


def slope_at(shape, points):
    e = 0.004
    slope = np.stack([shape(points + e * n) - shape(points - e * n) for n in np.eye(3)], axis=1)
    return slope / np.maximum(np.linalg.norm(slope, axis=1, keepdims=True), 1e-9)


def cast(shape, starts, way, far=1.0):
    """Where rays from outside first meet the surface. Rays that miss give nan."""
    starts, way = np.array(starts, float), np.array(way, float)
    way = np.broadcast_to(way, starts.shape)
    t = np.linspace(0, far, 260)
    points = starts[:, None, :] + way[:, None, :] * t[None, :, None]
    inside = shape(points.reshape(-1, 3)).reshape(len(starts), -1) < 0
    found = points[np.arange(len(starts)), np.argmax(inside, axis=1)]
    found[~inside.any(axis=1)] = np.nan
    return found


def around(shape, y, angles, far=1.3, center=(0, 0)):
    """Points on the surface at height y, seen from the middle. Angle 0 is the front."""
    way = np.stack([np.sin(angles), 0 * angles, -np.cos(angles)], axis=1)
    y = np.broadcast_to(y, angles.shape)
    start = np.stack([0 * angles + center[0], y, 0 * angles + center[1]], axis=1) + way * far
    return cast(shape, start, -way, far)


def facing(shape, xs, ys, back=False):
    """Points on the front (or back) of the surface at each x, y."""
    xs, ys = np.broadcast_arrays(np.array(xs, float), np.array(ys, float))
    s = 1 if back else -1
    return cast(shape, np.stack([xs, ys, 0 * xs + s * 1.3], axis=1), (0, 0, -s), 1.3)


def even(line, gap):
    """The same line with points `gap` apart."""
    line = np.array(line, float)
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    count = max(2, int(round(along[-1] / gap)) + 1)
    return np.stack([np.interp(np.linspace(0, along[-1], count), along, line[:, i]) for i in range(3)], axis=1)


def ribbon(m, shape, line, wide, lift=0.014, gap=0.06, dash=None, flat=False):
    """A thin raised band along a line on the surface. dash=(on, off) makes stitches,
    flat=True is for printed stripes: fewer triangles, no edges."""
    line = np.array(line, float)
    runs, run = [], []
    for point in line:
        if np.isnan(point).any():
            runs.append(run)
            run = []
        else:
            run.append(point)
    for run in [*runs, run]:
        if len(run) < 2:
            continue
        if dash:
            fine = even(run, dash[0] / 2)
            every = max(3, int(round(sum(dash) / (dash[0] / 2))))
            strips = [fine[[i, i + 2]] for i in range(0, len(fine) - 2, every)]
        else:
            strips = [even(run, gap)]
        for strip in strips:
            out = slope_at(shape, strip)
            along = np.gradient(strip, axis=0)
            side = np.cross(out, along)
            side /= np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-9)
            points = []
            profile = ((-0.5, lift), (0.5, lift)) if flat else ((-0.5, -0.012), (-0.32, lift), (0.32, lift), (0.5, -0.012))
            for s, up in profile:
                edge_line = strip + side * wide * s
                n = slope_at(shape, edge_line)
                edge_line = edge_line - n * np.clip(shape(edge_line), -0.05, 0.05)[:, None] + n * up
                points.append(edge_line)
            count = len(strip)
            faces = [(a * count + k, a * count + k + 1, (a + 1) * count + k + 1, (a + 1) * count + k)
                     for a in range(len(profile) - 1) for k in range(count - 1)]
            whole = np.concatenate(points)
            a, b, c = (whole[faces[(count - 1) // 2][i]] for i in (0, 1, 2))
            if np.dot(np.cross(b - a, c - a), out[(count - 1) // 2]) < 0:
                faces = [face[::-1] for face in faces]
            m.faces(whole.tolist(), faces)


def dot(m, at, out, wide, high, sides=8):
    """A small round bump."""
    out = kit.Vector(out)
    m.revolve([(0, high), (wide * 0.6, high * 0.8), (wide, 0), (wide, -0.012), (0, -0.012)], at, sides, out)


def spot(m, shape, at, wide, sides=8):
    """A flat printed dot on the surface."""
    out = slope_at(shape, np.array([at]))[0]
    side = np.cross(out, (0.3, 1, 0.2))
    side /= np.linalg.norm(side)
    up = np.cross(side, out)
    turns = np.arange(sides) / sides * TAU
    rim = np.array(at) + np.outer(np.cos(turns), side) * wide + np.outer(np.sin(turns), up) * wide
    rim = rim - out * shape(rim)[:, None] + out * 0.012
    points = [np.array(at) + out * 0.014, *rim]
    faces = [(0, k + 1, (k + 1) % sides + 1) for k in range(sides)]
    if np.dot(np.cross(rim[0] - at, rim[1] - at), out) < 0:
        faces = [face[::-1] for face in faces]
    m.faces([p.tolist() for p in points], faces)


def named(name):
    def wrap(build):
        build.__name__ = name
        return piece(build)
    return wrap


# --- Body: measured from the hips, the shoulders and the knees and elbows ------------------


def torso_man(p):
    d = ball(p, (0, 1.06, -0.02), (0.68, 0.6, 0.43))
    d = join(d, ball(p, (0, 0.42, -0.03), (0.57, 0.6, 0.41)), 0.25)
    d = join(d, stick(p, (-0.56, 1.4, 0.03), (0.56, 1.4, 0.03), 0.23), 0.22)
    d = join(d, stick(p, (0, 1.4, 0.04), (0, 1.72, 0.03), 0.3, 0.24), 0.14)
    return join(d, ball(p, (0, -0.02, 0), (0.6, 0.3, 0.44)), 0.2)


def torso_woman(p):
    d = ball(p, (0, 1.12, 0), (0.56, 0.52, 0.36))
    for s in (-1, 1):
        d = join(d, ball(p, (s * 0.2, 1.05, -0.2), (0.25, 0.27, 0.24)), 0.16)
    d = join(d, ball(p, (0, 0.5, 0), (0.45, 0.6, 0.34)), 0.2)
    d = join(d, stick(p, (-0.5, 1.4, 0.03), (0.5, 1.4, 0.03), 0.19), 0.2)
    d = join(d, stick(p, (0, 1.4, 0.04), (0, 1.72, 0.03), 0.26, 0.21), 0.14)
    return join(d, ball(p, (0, -0.02, 0), (0.58, 0.3, 0.44)), 0.22)


def shirt(p, torso):
    x, y, z = p.T
    # Cloth gathers above the belt and pulls across from the shoulders.
    low = np.exp(-(((y - 0.16) / 0.26) ** 2))
    angle = np.arctan2(x, -z)
    d = torso(p) - 0.022 * low * (0.5 + 0.5 * np.sin(angle * 11 + 2 * np.sin(y * 4)))
    d = d - 0.018 * np.sin((y * 0.9 + np.abs(x) * 1.5) * 7 + ripple(p, 0.9)) * (1 - low) - 0.012 * ripple(p, 0.45)
    # The strip down the front that holds the buttons.
    strip = np.exp(-((x / 0.075) ** 4)) * (z < 0) * (y < 1.6)
    d = d - 0.018 * strip
    d = both(d, np.maximum(y - 1.66, -y), 0.04)
    for s in (-1, 1):  # armholes
        d = join(d, ball(p, (s * 0.7, 1.4, 0.02), 0.2), 0.08) if torso is torso_man else d
    return d


@piece
def TorsoMan(m, r):
    carve(m, lambda p: shirt(p, torso_man), (-1.1, -0.5, -0.7), (1.1, 1.9, 0.7), 0.028, 2400)


@piece
def TorsoWoman(m, r):
    carve(m, lambda p: shirt(p, torso_woman), (-1.0, -0.5, -0.7), (1.0, 1.9, 0.7), 0.028, 2400)


def collar(torso):
    def shape(p):
        x, y, z = p.T
        ring = np.hypot(x / 1.0, (z - 0.02) / 0.95)
        d = np.maximum(np.abs(ring - 0.3 - (1.8 - y) * 0.16) - 0.045, np.abs(y - 1.7) - 0.11)
        for s in (-1, 1):  # the two points
            q = p - np.array((s * 0.15, 1.6, -0.36))
            across = q[:, 0] * s
            flap = np.maximum(np.abs(across + q[:, 1] * 0.25) - 0.13 - q[:, 1] * 0.55, np.abs(q[:, 1]) - 0.15)
            d = join(d, both(flap, np.abs(torso(p) - 0.05) - 0.035), 0.03)
        return cut(d, both(np.abs(x) - 0.05 - (1.74 - y) * 0.35, z), 0.03) - 0.01
    return shape


@piece
def Collar(m, r):
    carve(m, collar(torso_man), (-0.6, 1.2, -0.7), (0.6, 2.0, 0.6), 0.02, 1500)


@piece
def Buttons(m, r):
    for y in (0.3, 0.62, 0.94, 1.26):
        at = np.array([[0, y, -z] for z in np.linspace(0.2, 0.7, 200)])
        z = at[np.argmin(np.abs(torso_man(at) - 0.03)), 2]
        m.revolve([(0, 0.018), (0.024, 0.02), (0.034, 0.034), (0.046, 0.032), (0.052, 0.016), (0.05, -0.02), (0, -0.02)], (0, y, z), 12, -kit.Z)


def hips(p):
    d = ball(p, (0, -0.02, 0), (0.6, 0.34, 0.44))
    for s in (-1, 1):
        d = join(d, stick(p, (s * 0.33, -0.05, 0), (s * 0.33, -0.3, 0), 0.31), 0.14)
    d = d - 0.012 * ripple(p, 0.4)
    return both(d, p[:, 1] - 0.16, 0.03)


@piece
def Hips(m, r):
    carve(m, hips, (-0.9, -0.8, -0.7), (0.9, 0.4, 0.7), 0.035, 700)


@piece
def Thigh(m, r):
    def shape(p):
        y = p[:, 1]
        d = stick(p, (0, 0, 0), (0, -1.05, 0), 0.31, 0.225)
        crease = np.exp(-(((y + 0.95) / 0.22) ** 2)) * (p[:, 2] > -0.1)
        return d - 0.008 * np.sin(y * 24 + 4 * p[:, 0] + 2 * p[:, 2]) * crease - 0.009 * ripple(p, 0.6)
    carve(m, shape, (-0.5, -1.45, -0.5), (0.5, 0.45, 0.5), 0.026, 900)


@piece
def Shin(m, r):  # loose trouser leg with a turned-up end
    def shape(p):
        y = p[:, 1]
        d = join(stick(p, (0, 0, 0), (0, -1.0, 0), 0.225, 0.2), ball(p, (0, -0.35, 0.05), (0.21, 0.35, 0.23)), 0.1)
        low = np.exp(-(((y + 0.72) / 0.2) ** 2))
        d = d - 0.011 * np.sin(y * 24 + 5 * p[:, 0] + 3 * p[:, 2]) * low - 0.009 * ripple(p, 0.6)
        d = both(d, -y - 0.96, 0.03)
        ring = np.hypot(p[:, 0], p[:, 2])
        return join(d, both(np.abs(ring - 0.2) - 0.045, np.abs(y + 0.9) - 0.08, 0.03), 0.015)
    carve(m, shape, (-0.45, -1.2, -0.45), (0.45, 0.4, 0.5), 0.025, 1000)


@piece
def Boot(m, r):  # from the ankle, 0.35 above the ground
    def shape(p):
        x, y, z = p.T
        d = stick(p, (0, 0.2, 0.02), (0, -0.05, 0.02), 0.185, 0.19)
        foot = stick(p, (0, -0.15, 0.08), (0, -0.19, -0.38), 0.19, 0.17)
        d = join(d, foot, 0.16)
        d = join(d, ball(p, (0, -0.15, -0.36), (0.2, 0.19, 0.22)), 0.1)
        d = both(d, y - 0.24, 0.02)
        d = join(d, both(np.abs(np.hypot(x, z - 0.02) - 0.19) - 0.035, np.abs(y - 0.2) - 0.05, 0.02), 0.01)
        for k in range(4):  # laces
            at = 0.1 - k * 0.075
            d = join(d, stick(p, (-0.08, at, -0.15 - k * 0.055), (0.08, at - 0.02, -0.15 - k * 0.055), 0.028), 0.015)
        d = both(d, -y - 0.3)
        # The sole sticks out a little all round, with a heel.
        sole = np.maximum(both(foot, ball(p, (0, -0.15, -0.14), (0.25, 9, 0.5))) - 0.035, np.abs(y + 0.3) - 0.05)
        gap = both(np.abs(z - 0.04) - 0.05, y + 0.31)
        return join(d, cut(sole, gap), 0.01)
    carve(m, shape, (-0.4, -0.45, -0.8), (0.4, 0.4, 0.45), 0.02, 1700)


@piece
def UpperArm(m, r):  # a full sleeve
    def shape(p):
        y = p[:, 1]
        d = join(ball(p, (0, -0.03, 0), (0.215, 0.23, 0.235)), stick(p, (0, -0.1, 0), (0, -0.78, 0), 0.2, 0.175), 0.1)
        low = np.exp(-(((y + 0.62) / 0.2) ** 2))
        d = d - 0.008 * np.sin(y * 26 - 5 * p[:, 0] + 3 * p[:, 2]) * low
        return d - 0.012 * np.sin(np.arctan2(p[:, 0], p[:, 2]) * 8) * np.exp(-(((y - 0.02) / 0.15) ** 2)) \
            - 0.008 * ripple(p, 0.5)
    carve(m, shape, (-0.4, -1.1, -0.4), (0.4, 0.35, 0.4), 0.024, 900)


@piece
def Sleeve(m, r):  # the lower half, buttoned at the wrist
    def shape(p):
        y = p[:, 1]
        d = join(stick(p, (0, 0, 0), (0, -0.5, 0), 0.175, 0.185), stick(p, (0, -0.5, 0), (0, -0.68, 0), 0.18, 0.13), 0.1)
        low = np.exp(-(((y + 0.5) / 0.14) ** 2))
        d = d - 0.016 * np.sin(np.arctan2(p[:, 0], p[:, 2]) * 9) * low - 0.008 * ripple(p, 0.5)
        cuff = both(np.abs(np.hypot(p[:, 0], p[:, 2]) - 0.12) - 0.04, np.abs(y + 0.68) - 0.07, 0.02)
        return join(both(d, -y - 0.7, 0.02), cuff, 0.01)
    carve(m, shape, (-0.35, -0.95, -0.35), (0.35, 0.3, 0.35), 0.022, 900)


@piece
def SleeveRoll(m, r):  # a rolled-up sleeve just below the elbow
    def shape(p):
        ring, y = np.hypot(p[:, 0], p[:, 2]), p[:, 1]
        d = np.full(len(p), 9.0)
        for k, wide in ((0.02, 0.175), (-0.06, 0.18), (-0.14, 0.17)):
            tilt = y + 0.03 * np.sin(np.arctan2(p[:, 0], p[:, 2]) + k * 30)
            d = join(d, np.hypot(ring - wide, tilt - k) - 0.05, 0.02)
        return join(d, ball(p, (0, 0, 0), 0.175), 0.03) - 0.008 * ripple(p, 0.2)
    carve(m, shape, (-0.35, -0.32, -0.35), (0.35, 0.3, 0.35), 0.02, 800)


@piece
def Forearm(m, r):  # bare
    def shape(p):
        d = join(stick(p, (0, 0, 0), (0, -0.74, 0), 0.14, 0.088), ball(p, (0, -0.2, 0.01), (0.155, 0.27, 0.16)), 0.08)
        d = join(d, ball(p, (0.075, -0.18, -0.06), (0.09, 0.24, 0.09)), 0.05)
        d = join(d, ball(p, (0, -0.69, 0.055), 0.045), 0.04)  # the wrist bone
        for x in (-0.02, 0.025):  # tendons inside the wrist
            d = join(d, stick(p, (x, -0.35, -0.11), (x, -0.72, -0.07), 0.012), 0.035)
        return d
    carve(m, shape, (-0.3, -1.0, -0.3), (0.3, 0.3, 0.3), 0.02, 500)


def fingers(curl):
    """Points and thicknesses of each finger of a right hand, the thumb last."""
    made = []
    for z, long, thick in ((-0.1, 0.25, 1), (-0.033, 0.285, 1.05), (0.035, 0.265, 1), (0.1, 0.205, 0.88)):
        at, angle = np.array((0.0, -0.265 - 0.012 * (1 - (z / 0.1) ** 2), z)), 0.12
        points, reach = [at], (0.42, 0.33, 0.27)
        for part, bend in zip(reach, (0.2 + curl * 1.1, 0.25 + curl * 1.25, 0.2 + curl * 0.9)):
            angle += bend
            at = at + long * part * np.array((-math.sin(angle), -math.cos(angle), (z * 0.4) * (1 - curl)))
            points.append(at)
        made.append((points, [k * thick for k in (0.038, 0.036, 0.034, 0.028)]))
    thumb = [(-0.02, -0.07, -0.1), (-0.06, -0.15, -0.19 + curl * 0.01), (-0.085 - curl * 0.035, -0.225, -0.205 + curl * 0.03),
             (-0.1 - curl * 0.075, -0.285, -0.19 + curl * 0.045)]
    made.append(([np.array(p) for p in thumb], [0.058, 0.046, 0.043, 0.032]))
    return made


def hand(side, curl):
    """From the wrist, fingers down, palm facing the body. curl: 0 open, 1 fist."""
    made = fingers(curl)

    def shape(p):
        p = p * np.array((side, 1, 1))  # made as a right hand; the body is toward -X
        d = stick(p, (0, 0.06, 0), (0, -0.05, 0), 0.092, 0.08)
        d = join(d, block(p, (0, -0.17, 0), (0.12, 0.23, 0.255), 0.055), 0.08)
        d = join(d, ball(p, (-0.035, -0.12, -0.085), (0.05, 0.09, 0.065)), 0.04)  # the heel of the thumb
        each = np.full(len(p), 9.0)
        for points, radii in made[:4]:
            one = path(p, points, radii)
            for joint in points[1:3]:
                one = join(one, ball(p, joint, radii[1] * 1.12), 0.012)
            each = join(each, one, 0.005)  # hardly melted, so the gaps between fingers stay
            d = join(d, ball(p, points[0] + (0.028, 0.008, 0), 0.034), 0.03)  # knuckles
        d = join(d, each, 0.02)
        for (points, _), k in zip(made[:4], range(4)):  # tendons on the back of the hand
            d = join(d, stick(p, (0.045, -0.08, points[0][2] * 0.5), points[0] + (0.034, 0.02, 0), 0.012, 0.02), 0.03)
        return join(d, path(p, *made[4]), 0.03)
    return shape


for grip, curl in (("Open", 0.12), ("Grip", 1.0)):
    for letter, side in (("L", -1), ("R", 1)):
        @named(f"Hand{grip}{letter}")
        def _(m, r, shape=hand(side, curl)):
            carve(m, shape, (-0.35, -0.65, -0.35), (0.35, 0.22, 0.35), 0.0115, 2100)

        @named(f"TrimNails{grip}{letter}")
        def _(m, r, side=side, curl=curl):
            for i, (points, radii) in enumerate(fingers(curl)):
                a, b = points[-2], points[-1]
                along = (b - a) / np.linalg.norm(b - a)
                out = np.cross(along, (0, 0, 1)) if i < 4 else np.array((0.75, 0.1, -0.65))
                out = out - along * (out @ along)
                out /= np.linalg.norm(out)
                if i < 4 and out[0] < 0 and curl < 0.5:
                    out = -out
                across = np.cross(along, out)
                rows = []
                for t, wide in ((-0.75, 0.62), (0.1, 0.72), (0.75, 0.6)):
                    for u, up in ((-1, 0.72), (-0.5, 0.98), (0.5, 0.98), (1, 0.72)):
                        rows.append(b + radii[-1] * (along * (t + 0.1) + across * u * wide + out * (up + 0.1 - 0.12 * max(0, t))))
                rows = [(p[0] * side, p[1], p[2]) for p in rows]
                faces = [(k * 4 + j, k * 4 + j + 1, k * 4 + j + 5, k * 4 + j + 4) for k in range(2) for j in range(3)]
                one, two, three = (np.array(rows[k]) for k in faces[1][:3])
                if np.dot(np.cross(two - one, three - one), out * (side, 1, 1)) < 0:
                    faces = [face[::-1] for face in faces]
                m.faces(rows, faces)


# --- Heads: measured from the bottom of the neck ----------------------------------------------

EYE_X, EYE_Y, EYE_SIZE = 0.19, 0.785, np.array((0.106, 0.108, 0.1))
SKULL, SKULL_SIZE = np.array((0, 0.97, 0.07)), np.array((0.5, 0.5, 0.56))


def skull(p):
    return ball(p, SKULL, SKULL_SIZE)


def head(p, jaw=0.0, cheek=0.0, nose=1.0, brow=0.0, old=False, features=True):
    d = join(skull(p), ball(p, (0, 0.66, -0.1), (0.405 + jaw * 0.6 + cheek * 0.3, 0.4, 0.41)), 0.2)
    d = join(d, ball(p, (0, 0.4 - jaw * 0.3, -0.29 - jaw * 0.2), (0.17 + jaw, 0.13, 0.14)), 0.15)
    if jaw > 0:
        for s in (-1, 1):
            d = join(d, ball(p, (s * 0.29, 0.47, -0.05), 0.13), 0.14)
    for s in (-1, 1):
        d = join(d, ball(p, (s * 0.25, 0.6, -0.3), 0.14 + cheek), 0.12)
        d = join(d, ball(p, (s * 0.2, 0.935, -0.38), (0.17, 0.06 + brow, 0.1 + brow)), 0.08)
    neck = stick(p, (0, -0.25, 0.06), (0, 0.45, 0.08), 0.235 + jaw * 0.4, 0.2 + jaw * 0.5)
    d = join(d, neck, 0.12)
    if not features:
        return d
    for s in (-1, 1):
        eye = np.array((s * EYE_X, EYE_Y, EYE_Z))
        d = cut(d, ball(p, eye + (0, 0, -0.06), EYE_SIZE * (1.12, 1.0, 1.0)), 0.07)
        d = join(d, ball(p, eye, EYE_SIZE * 0.93), 0.01)
        lid = ball(p, eye, EYE_SIZE + 0.022)
        slope = p[:, 1] - eye[1] - (0.046 if old else 0.06) + (p[:, 0] - eye[0]) * s * (0.12 if old else 0.0) + 2.6 * (p[:, 0] - eye[0]) ** 2
        d = join(d, both(lid, -slope, 0.012), 0.025)  # upper lid
        d = join(d, both(lid + 0.004, p[:, 1] - eye[1] + 0.066, 0.02), 0.02)  # lower lid
        bag = path(p, [eye + (-s * 0.07, -0.115, -0.06), eye + (0, -0.143, -0.07), eye + (s * 0.085, -0.11, -0.035)], (0.012, 0.016, 0.01))
        d = cut(d, bag + (0.006 if old else 0.022), 0.04)  # the crease under the eye
        fold = path(p, [eye + (-s * 0.09, 0.08, -0.07), eye + (0, 0.115, -0.085), eye + (s * 0.1, 0.07, -0.04)], (0.008, 0.012, 0.008))
        d = cut(d, fold, 0.02)  # and over the lid
        # Ears: a rim around a hollow.
        q = swing(p - np.array((s * 0.485, 0.74, 0.06)), 0.15)
        ear = ball(q, (s * 0.03, 0, 0), (0.06, 0.155, 0.105))
        ear = cut(ear, ball(q, (s * 0.085, 0.02, -0.005), (0.055, 0.105, 0.07)), 0.02)
        ear = join(ear, path(q, [(s * 0.045, 0.075, 0.03), (s * 0.055, 0.0, 0.04), (s * 0.05, -0.07, 0.0)], (0.012, 0.018, 0.016)), 0.015)
        ear = join(ear, ball(q, (s * 0.05, -0.01, -0.065), (0.022, 0.035, 0.022)), 0.015)
        ear = join(ear, ball(q, (s * 0.04, -0.13, -0.035), (0.03, 0.04, 0.04)), 0.02)  # the lobe
        d = join(d, ear, 0.05)
    tip = -0.585 - 0.03 * nose
    d = join(d, path(p, [(0, 0.86, -0.43), (0, 0.76, -0.52), (0, 0.665, tip)], (0.045, 0.05 * nose, 0.075 * nose)), 0.07)
    for s in (-1, 1):
        d = join(d, ball(p, (s * 0.062 * nose, 0.65, tip + 0.065), 0.05 * nose), 0.03)
        d = cut(d, ball(p, (s * 0.04 * nose, 0.592, tip + 0.055), (0.024 * nose, 0.03, 0.034)), 0.008)
        wing = path(p, [(s * 0.1 * nose, 0.7, tip + 0.075), (s * 0.122 * nose, 0.65, tip + 0.1), (s * 0.1 * nose, 0.605, tip + 0.1)], (0.008, 0.01, 0.007))
        d = cut(d, wing, 0.025)  # the crease beside the nostril
        d = join(d, ball(p, (s * 0.3, 0.665, -0.33), (0.1, 0.055, 0.07)), 0.07)  # cheekbones
    # Around the mouth: a dent under the nose, corners, and the fold above the chin.
    d = d - 0.014 * np.exp(-(((p[:, 0]) / 0.17) ** 2 + ((p[:, 1] - 0.52) / 0.075) ** 2)) * (p[:, 2] < -0.2)
    d = d + 0.018 * np.exp(-((p[:, 0] / 0.14) ** 2 + ((p[:, 1] - 0.435) / 0.03) ** 2)) * (p[:, 2] < -0.2)
    groove = np.exp(-((p[:, 0] / 0.022) ** 2 + ((p[:, 1] - 0.565) / 0.035) ** 2)) * (p[:, 2] < -0.2)
    d = d + 0.012 * groove
    for s in (-1, 1):  # the cords of the neck, and the hollow between them
        d = join(d, stick(p, (s * 0.17, 0.3, -0.03), (s * 0.05, -0.2, -0.14), 0.035, 0.03), 0.06)
    if jaw > 0.03:
        d = join(d, ball(p, (0, 0.12, -0.17 - jaw * 0.4), (0.045, 0.06, 0.05)), 0.05)  # Adam's apple
        d = cut(d, stick(p, (0, 0.3, -0.5 - jaw), (0, 0.4, -0.5 - jaw), 0.012), 0.04)  # a dent in the chin
    if jaw > 0.03:
        for s in (-1, 1):
            line = path(p, [(s * 0.14, 0.64, -0.5), (s * 0.205, 0.56, -0.45), (s * 0.215, 0.5, -0.41)], (0.012, 0.014, 0.008))
            d = cut(d, line + 0.014, 0.07)
    if old:
        for s in (-1, 1):  # smile lines and forehead lines
            line = path(p, [(s * 0.13, 0.65, -0.5), (s * 0.2, 0.55, -0.46), (s * 0.21, 0.47, -0.42)], (0.02, 0.02, 0.015))
            d = cut(d, line + 0.006, 0.05)
            for up in (-0.045, 0.0, 0.05):  # crow's feet
                line = path(p, [(s * 0.32, 0.79 + up * 0.3, -0.37), (s * 0.4, 0.8 + up, -0.29)], (0.01, 0.008))
                d = cut(d, line, 0.022)
        lines = np.sin(p[:, 1] * 62 + 2 * np.abs(p[:, 0])) * np.exp(-(((p[:, 1] - 1.12) / 0.09) ** 2))
        d = d + 0.011 * lines * (p[:, 2] < -0.25) * np.exp(-((p[:, 0] / 0.26) ** 4))
    return d


def front(shape, x, y):
    """How far forward (-Z) the surface is at x, y."""
    z = np.linspace(-0.85, 0, 1200)
    d = shape(np.stack([np.full(1200, x), np.full(1200, y), z], axis=1))
    return z[np.argmax(d < 0)]


# All heads share the same eyes, so one set of eye pieces fits every face.
EYE_Z = front(lambda p: head(p, features=False), EYE_X, EYE_Y) + 0.06

HEADS = {
    "HeadMan": dict(jaw=0.05, nose=1.12, brow=0.02),
    "HeadBroad": dict(jaw=0.075, cheek=0.02, nose=1.3, brow=0.03),
    "HeadWoman": dict(jaw=0.0, cheek=0.015, nose=0.86),
    "HeadChild": dict(jaw=0.0, cheek=0.05, nose=0.72),
    "HeadOld": dict(jaw=0.02, nose=1.2, brow=0.02, old=True),
}

for head_name, features in HEADS.items():
    @named(head_name)
    def _(m, r, features=features):
        carve(m, lambda p: head(p, **features), (-0.75, -0.6, -0.85), (0.75, 1.6, 0.8), 0.0165, 6000)


def eyes(m, shape, triangles):
    for s in (-1, 1):
        eye = np.array((s * EYE_X, EYE_Y, EYE_Z))
        low, high = eye - 0.17, eye + 0.17
        carve(m, lambda p: shape(p - eye, s), low, high, 0.009, triangles // 2, lambda p: 0.03 - (p[:, 2] - eye[2]))


def eye_dome(m, size, lift, rings, sides, inner=0.0, spokes=0.0):
    """A smooth round patch on the front of both eyes, `size` studs wide from its middle."""
    for s in (-1, 1):
        eye, radii = np.array((s * EYE_X, EYE_Y, EYE_Z)), EYE_SIZE + lift
        points, faces = [], []
        for k in range(rings + 1):
            for j in range(sides):
                a = j / sides * TAU
                if size is None:  # the whole front half
                    t = k / rings * 1.62
                    q = np.array((math.sin(t) * math.cos(a), math.sin(t) * math.sin(a), -math.cos(t)))
                else:
                    far = inner + (size - inner) * k / rings
                    far += spokes * (1 if j % 2 else -1) * (k == 0)
                    x, y = (far * math.cos(a) - s * 0.012) / radii[0], (far * math.sin(a) + 0.004) / radii[1]
                    q = np.array((x, y, -math.sqrt(max(0, 1 - x * x - y * y))))
                points.append(eye + q * radii)
        for k in range(rings):
            for j in range(sides):
                a, b = k * sides + j, k * sides + (j + 1) % sides
                if k == 0 and inner == 0:
                    faces.append((a, b + sides, a + sides))
                else:
                    faces.append((a, b, b + sides, a + sides))
        m.faces([p.tolist() for p in points], faces)


@piece
def EyeWhites(m, r):
    eye_dome(m, None, 0, 6, 20)


@piece
def Iris(m, r):
    eye_dome(m, 0.07, 0.006, 2, 24)


@piece
def TrimIris(m, r):  # the dark edge of the iris and the thin streaks in it
    eye_dome(m, 0.072, 0.0085, 1, 24, 0.061, 0.003)


@piece
def Pupils(m, r):
    eye_dome(m, 0.034, 0.011, 1, 20)


@piece
def EyeShine(m, r):  # the small light spot that makes eyes look alive
    for s in (-1, 1):
        x, y = s * EYE_X + 0.022, EYE_Y + 0.024
        flat = 1 - (0.022 / EYE_SIZE[0]) ** 2 - (0.024 / EYE_SIZE[1]) ** 2
        m.revolve([(0, 0.009), (0.012, 0.007), (0.0175, 0.001), (0.0175, -0.01), (0, -0.01)],
                  (x, y, EYE_Z - EYE_SIZE[2] * math.sqrt(flat) - 0.006), 8, -kit.Z)


@piece
def Lashes(m, r):  # a dark line along the upper lid, for women and children
    def shape(q, s):
        slope = q[:, 1] - 0.058 + 2.6 * q[:, 0] ** 2 - 0.35 * np.clip(q[:, 0] * s - 0.07, 0, 1)
        return both(both(ball(q, (0, 0, 0), EYE_SIZE + 0.036), np.abs(slope) - 0.0125, 0.006), q[:, 2] + 0.03)
    eyes(m, shape, 420)


@piece
def Eyelids(m, r):  # shut, shown for a moment when they blink
    eyes(m, lambda q, s: both(ball(q, (0, 0, 0), EYE_SIZE + 0.018), q[:, 2]), 300)


def on_face(points, lift, features):
    shape = lambda p: head(p, **features)
    return [(x, y, front(shape, x, y) - lift) for x, y in points]


def brows(m, features, thick, line):
    shape = lambda p: head(p, **features)
    for s in (-1, 1):
        middle = even([(s * x, y, 0) for x, y in line], 0.017)
        count = len(middle)
        for i in range(count):  # one small hair after another
            t = i / (count - 1)
            for up in (-0.55, 0, 0.55):
                full = thick * (0.8 + 0.5 * math.sin(math.pi * min(1, t * 1.3 + 0.12))) * (1 - 0.45 * t)
                x, y = middle[i][0], middle[i][1] + up * full
                lean = 0.6 - 0.95 * t - up * 0.5  # hairs point up near the nose and outward after it
                long = thick * 1.9
                ends = [(x, y), (x + s * long * math.cos(lean), y + long * math.sin(lean) * 0.7)]
                points = [kit.Vector((px, py, front(shape, px, py) - back)) for (px, py), back in zip(ends, (0.002, 0.014))]
                m.cyl(points[0], points[1], thick * 0.36, 4, thick * 0.1, False)


@piece
def Brows(m, r):
    brows(m, HEADS["HeadWoman"], 0.024, [(0.095, 1.014), (0.17, 1.034), (0.25, 1.024), (0.33, 0.976)])


@piece
def BrowsThick(m, r):
    brows(m, HEADS["HeadMan"], 0.037, [(0.09, 0.998), (0.17, 1.02), (0.255, 1.012), (0.34, 0.962)])


def mouth(m, wide, features):
    line = [(wide * k / 4, 0.484 + 0.08 * (k / 4) ** 2) for k in range(-4, 5)]
    upper = on_face([(x, y + 0.012) for x, y in line], -0.012, features)
    lower = on_face([(x * 0.8, y - 0.022) for x, y in line], -0.01, features)

    def shape(p):
        top = path(p, upper, (0.01, 0.018, 0.023, 0.026, 0.021, 0.026, 0.023, 0.018, 0.01))
        return np.minimum(top, path(p, lower, (0.008, 0.018, 0.026, 0.031, 0.033, 0.031, 0.026, 0.018, 0.008)))
    carve(m, shape, (-0.25, 0.4, -0.7), (0.25, 0.62, -0.25), 0.0095, 620)


@piece
def Mouth(m, r):
    mouth(m, 0.145, HEADS["HeadWoman"])


@piece
def MouthWide(m, r):
    mouth(m, 0.17, HEADS["HeadMan"])


@piece
def TrimMouthLine(m, r):  # the dark line between the lips
    shape = shape_of("Mouth")
    line = np.array([(0.135 * k / 7, 0.478 + 0.078 * (k / 7) ** 2) for k in range(-7, 8)])
    ribbon(m, shape, facing(shape, line[:, 0], line[:, 1] + 0.004), 0.011, 0.006, 0.02)


@piece
def TrimFreckles(m, r):
    shape = shape_of("HeadChild")
    for s in (-1, 1):
        for _ in range(11):
            x, y = s * r.uniform(0.09, 0.3), r.uniform(0.6, 0.69)
            at = facing(shape, [x], [y])
            spot(m, shape, at[0], r.uniform(0.007, 0.012), 6)


# --- Hair -----------------------------------------------------------------------------------------


def scalp(across, down, lift=0.0, crown=(0.0, 0.25)):
    """A point on the skull: `down` radians from the crown, turned `across` from the
    face (0) toward the right ear (pi / 2). `crown` leans the starting point."""
    d = np.array((math.sin(down) * math.sin(across), math.cos(down), -math.sin(down) * math.cos(across)))
    tilt = crown[1]
    d = np.array((d[0], d[1] * math.cos(tilt) - d[2] * math.sin(tilt), d[1] * math.sin(tilt) + d[2] * math.cos(tilt)))
    d = d + np.array((crown[0], 0, 0)) * (1 - down / math.pi)
    d /= np.linalg.norm(d)
    return SKULL + d * (1 / np.linalg.norm(d / SKULL_SIZE) + lift)


def locks(r, count, length, thick, lift=0.045, twist=0.25, hang=None, curl=0.0, crown=(0.0, 0.25), wild=0.03):
    """Many tapered locks that run from the crown down the skull. length(across)
    says how far each goes; hang(across) how many studs it then falls."""
    made = []
    for layer in range(2):
        for i in range(count):
            across = (i + 0.5 * layer + r.uniform(-0.2, 0.2)) / count * TAU
            far = length(across) * (1 if layer == 0 else 0.68) * r.uniform(0.93, 1.05)
            steps, points = 6, []
            for k in range(steps + 1):
                t = k / steps
                side = across + twist * t * t + curl * math.sin(t * 9 + i)
                up = lift + layer * 0.035 + math.sin(t * math.pi) * 0.035 + r.uniform(-wild, wild) * t
                points.append(scalp(side, 0.12 + far * t, up, crown))
            drop = hang(across) if hang else 0
            if drop > 0:
                last, out = points[-1], points[-1] - SKULL
                out = np.array((out[0], 0, out[2])) / max(np.hypot(out[0], out[2]), 1e-6)
                fall = drop * r.uniform(0.88, 1.08) * (1 if layer == 0 else 0.8)
                for k in range(1, 5):
                    t = k / 4
                    points.append(last + out * (0.05 * math.sin(t * 3) + curl * 0.3 * math.sin(t * 8 + i))
                                  + np.array((0, -fall * t, 0)) + out * -0.05 * t * t)
            n = len(points)
            size = thick * r.uniform(0.85, 1.15)
            radii = [size * (0.75 + 0.45 * math.sin(math.pi * min(1, k / (n - 1) * 1.15))) for k in range(n)]
            radii[-1] = size * 0.22
            made.append((points, radii))
    return made


def hair_shape(made, base=0.03, below=None):
    """Locks over a thin cap, so no skin shows between them."""
    ends = [(np.array(points), np.array(radii)) for points, radii in made]

    def shape(p):
        d = np.full(len(p), 9.0)
        for points, radii in ends:
            low, high = points.min(axis=0) - 0.25, points.max(axis=0) + 0.25
            near = ((p > low) & (p < high)).all(axis=1)
            if near.any():
                d[near] = join(d[near], path(p[near], points, radii), 0.022)
        if below is not None:
            d = join(d, both(skull(p) - base, below(p), 0.04), 0.03)
        return d
    return shape


def edge(face, side, back):
    """How far down from the crown hair grows: at the face, over the ears, at the nape."""
    def length(across):
        c = math.cos(across)
        if c > 0:
            return side + (face - side) * c**1.5
        return side + (back - side) * (-c) ** 0.8
    return length


def hairline(front_y, back_y, ear=0.86):
    """Below this the cap under the locks stops. It runs from the forehead over the ears to the nape."""
    def shape(p):
        z = p[:, 2]
        t = np.clip((z + 0.42) / 0.5, 0, 1)
        u = np.clip((z - 0.12) / 0.2, 0, 1)
        return (front_y + 0.07 * (1 - t) + (ear - front_y) * t + (back_y - ear) * u) - p[:, 1]
    return shape


def do_hair(m, r, made, below, triangles, low=(-0.85, 0.1, -0.85), high=(0.85, 1.85, 1.0), more=None, step=0.023):
    shape = hair_shape(made, below=below)
    whole = shape if more is None else (lambda p: join(shape(p), more(p), 0.03))
    carve(m, whole, low, high, step, triangles, lambda p: head(p, features=False))


@piece
def HairShort(m, r):  # combed to one side
    made = locks(r, 20, edge(1.0, 1.35, 2.0), 0.082, lift=0.03, twist=0.5, crown=(0.22, 0.3))
    do_hair(m, r, made, hairline(1.27, 0.52), 3000)


@piece
def HairQuiff(m, r):  # short sides, tall front brushed back
    made = locks(r, 20, edge(0.75, 1.3, 1.95), 0.07, lift=0.02, twist=0.2)
    for i in range(9):
        x = (i - 4) * 0.085
        points = [(x, 1.33 - abs(x) * 0.15, -0.42), (x * 1.05, 1.5 - abs(x) * 0.25, -0.47 + r.uniform(-0.03, 0.03)),
                  (x * 1.02 + 0.03, 1.62 - abs(x) * 0.3, -0.3), (x + 0.05, 1.6 - abs(x) * 0.3, -0.02), (x + 0.05, 1.52, 0.2)]
        made.append((points, (0.05, 0.085, 0.095, 0.08, 0.02)))
    do_hair(m, r, made, hairline(1.2, 0.55), 3000)


@piece
def HairMop(m, r):  # a child's messy fringe
    made = locks(r, 22, edge(1.0, 1.6, 2.05), 0.085, lift=0.055, twist=0.35, wild=0.04, crown=(-0.1, 0.35))
    do_hair(m, r, made, hairline(1.2, 0.5), 3000)


def curls(r, count, reach, size, lift):
    spots = []
    for i in range(count):  # evenly over the skull
        down = math.acos(1 - 2 * (i + 0.5) / count)
        across = i * 2.39996 + r.uniform(-0.15, 0.15)
        turned = (across + math.pi) % TAU - math.pi
        if down < reach(turned):
            spots.append((scalp(turned, down, lift + r.uniform(-0.02, 0.03)), size * r.uniform(0.85, 1.2), r.uniform(0, 9)))

    def shape(p):
        d = np.full(len(p), 9.0)
        for at, radius, turn in spots:
            q = p - at
            near = (np.abs(q) < radius + 0.25).all(axis=1)
            q = q[near]
            wave = 0.016 * np.sin(np.linalg.norm(q, axis=1) * 60 + 3 * np.arctan2(q[:, 0], q[:, 1] + q[:, 2]) + turn)
            d[near] = join(d[near], np.linalg.norm(q, axis=1) - radius + wave, 0.02)
        return d
    return shape


@piece
def HairCurly(m, r):
    shape = curls(r, 150, edge(1.02, 1.5, 2.05), 0.115, 0.05)
    do_hair(m, r, [], hairline(1.22, 0.5), 6000, more=shape)


@piece
def HairPuff(m, r):  # big round curls
    shape = curls(r, 170, edge(1.0, 1.6, 2.1), 0.15, 0.16)
    do_hair(m, r, [], hairline(1.22, 0.5), 6800, (-1, 0.1, -0.95), (1, 2, 1.1), shape)


def parted(r, thick, hang, back, count=24, lift=0.035):
    """Two sides falling from a parting."""
    return locks(r, count, edge(0.95, 1.5, back), thick, lift=lift, twist=0.0, hang=hang, crown=(0.16, 0.05))


@piece
def HairLong(m, r):  # over the shoulders
    def hang(across):
        return 0.95 if math.cos(across) < 0.25 else 0.0
    made = parted(r, 0.09, hang, 1.7, 26)
    for s in (-1, 1):  # strands that frame the face
        made.append(([(s * 0.1, 1.42, -0.42), (s * 0.36, 1.25, -0.4), (s * 0.5, 0.95, -0.27), (s * 0.53, 0.6, -0.2),
                      (s * 0.5, 0.25, -0.17), (s * 0.44, 0.05, -0.2)], (0.05, 0.085, 0.09, 0.085, 0.07, 0.02)))
    do_hair(m, r, made, hairline(1.27, 0.3), 3800, (-0.9, -0.55, -0.85), (0.9, 1.75, 1.0))


@piece
def HairBob(m, r):  # to the chin, with a fringe
    made = locks(r, 26, edge(1.24, 1.55, 1.75), 0.088, lift=0.045, twist=0.0,
                 hang=lambda a: 0.42 if math.cos(a) < 0.35 else 0.0, crown=(0.0, 0.1), wild=0.02)
    do_hair(m, r, made, hairline(1.2, 0.4), 3600, (-0.9, 0.0, -0.85), (0.9, 1.75, 1.0))


def pulled_back(r, to, count=17):
    """Hair combed from the hairline to a knot at `to`."""
    made, to = [], np.array(to)
    for layer in range(2):
        for i in range(count):
            across = (i + 0.5 * layer) / count * TAU
            start = scalp(across, edge(0.98, 1.42, 2.15)(across), 0.015, (0, 0.15))
            points = []
            for k in range(7):
                t = k / 6
                q = start * (1 - t) + to * t - SKULL
                far = 1 / np.linalg.norm(q / np.linalg.norm(q) / SKULL_SIZE)
                q = q / np.linalg.norm(q) * (far + 0.03 + 0.03 * math.sin(t * math.pi) + layer * 0.012)
                points.append(SKULL + q)
            made.append((points, (0.03, 0.065, 0.078, 0.078, 0.07, 0.06, 0.05)))
    return made


@piece
def HairBun(m, r):
    at = np.array((0, 1.42, 0.55))

    def bun(p):
        q = p - at
        turn = np.arctan2(q[:, 0], q[:, 1] - q[:, 2])
        return ball(q, (0, 0, 0), (0.25, 0.23, 0.23)) - 0.02 * np.sin(turn * 5 + np.linalg.norm(q, axis=1) * 22)
    do_hair(m, r, pulled_back(r, (0, 1.36, 0.47)), hairline(1.26, 0.45), 3400, more=bun)


def braid(p, points, size):
    """Three strands woven around a line."""
    points = np.array(points, float)
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))])
    count = 34
    line = np.stack([np.interp(np.linspace(0, along[-1], count), along, points[:, i]) for i in range(3)], axis=1)
    d = np.full(len(p), 9.0)
    for strand in range(3):
        turn = np.linspace(0, along[-1] * 9.5, count) + strand * TAU / 3
        shrink = np.linspace(1, 0.72, count)
        at = line + np.stack([np.sin(turn) * size * 0.62 * shrink, 0 * turn, np.sin(turn * 2) * size * 0.32 * shrink], axis=1)
        d = join(d, path(p, at, size * 0.62 * shrink), 0.012)
    tail = line[-1]
    return join(d, stick(p, tail, tail + np.array((0, -size * 2, 0)), size * 0.75, size * 0.2), 0.02)


@piece
def HairBraid(m, r):  # one braid down the back
    line = [(0, 0.75, 0.62), (0, 0.45, 0.62), (0, 0.1, 0.58), (0, -0.35, 0.6), (0, -0.75, 0.6)]
    do_hair(m, r, pulled_back(r, (0, 0.78, 0.6)), hairline(1.26, 0.45), 4200, (-0.85, -1.15, -0.85), (0.85, 1.75, 1.0),
            lambda p: braid(p, line, 0.13))


@piece
def HairPigtails(m, r):  # a child's two braids
    made = parted(r, 0.08, None, 1.95, 22)

    def tails(p):
        d = np.full(len(p), 9.0)
        for s in (-1, 1):
            line = [(s * 0.5, 0.72, 0.16), (s * 0.63, 0.55, 0.12), (s * 0.64, 0.25, 0.06), (s * 0.6, -0.05, 0.0)]
            d = np.minimum(d, braid(p, line, 0.1))
        return d
    do_hair(m, r, made, hairline(1.26, 0.45), 4000, (-0.95, -0.45, -0.85), (0.95, 1.75, 1.0), tails)


@piece
def HairPonytail(m, r):
    def tail(p):
        d = np.full(len(p), 9.0)
        for i in range(9):
            a = i / 9 * TAU
            x, z = math.cos(a) * 0.09, math.sin(a) * 0.09
            line = [(x * 0.6, 1.24 + z * 0.4, 0.58), (x * 1.2, 1.24 + z, 0.8), (x * 1.5, 0.95, 0.92 + z),
                    (x * 1.4, 0.55, 0.88 + z), (x * 0.8 + 0.03, 0.2, 0.78 + z * 0.5)]
            d = join(d, path(p, line, (0.05, 0.08, 0.09, 0.075, 0.015)), 0.02)
        return d
    do_hair(m, r, pulled_back(r, (0, 1.22, 0.58)), hairline(1.26, 0.45), 3600, (-0.85, 0.0, -0.85), (0.85, 1.75, 1.2), tail)


@piece
def HairRing(m, r):  # bald on top, for elders
    made = []
    for layer in range(3):
        for i in range(18):
            across = math.pi + (i / 17 - 0.5) * 3.7
            points = [scalp(across + 0.05 * k, 1.28 + layer * 0.2 + k * 0.13, 0.03 + 0.02 * math.sin(k), (0, 0.12)) for k in range(4)]
            made.append((points, (0.04, 0.075, 0.075, 0.03)))
    do_hair(m, r, made, None, 2600)


def beard(m, r, rows, long, thick, triangles, moustache=True, low=-0.2):
    made = []
    shape = lambda p: head(p, **HEADS["HeadMan"])
    for row in range(rows):
        count = 21 - row
        for i in range(count):
            x = (i / (count - 1) - 0.5) * 2
            angle = x * (1.32 - row * 0.2)
            y = 0.62 - row * 0.105 - (1 - abs(x) ** 2) * 0.17
            reach = np.linspace(0.75, 0.05, 700)
            ray = np.stack([np.sin(angle) * reach, np.full(700, y), -np.cos(angle) * reach], axis=1)
            at = ray[np.argmax(shape(ray) < 0)]
            out = np.array((math.sin(angle), 0, -math.cos(angle)))
            drop = long * (1 - 0.55 * x * x) * r.uniform(0.85, 1.1)
            points = [at, at + out * thick * 0.45 + (0, -drop * 0.35, 0), at + out * thick * 0.25 + (-x * 0.05, -drop * 0.75, 0),
                      at + (-x * 0.1 + r.uniform(-0.02, 0.02), -drop, 0)]
            made.append((points, (thick * 0.6, thick, thick * 0.85, thick * 0.2)))
    if moustache:
        for s in (-1, 1):
            for k in range(3):
                y = 0.585 - k * 0.014
                points = on_face([(s * 0.02, y), (s * 0.09, y - 0.005), (s * 0.17, y - 0.04 - k * 0.012), (s * 0.22, y - 0.1)], 0.012, HEADS["HeadMan"])
                made.append((points, (0.03, 0.045, 0.036, 0.012)))
    hair = hair_shape(made)
    carve(m, hair, (-0.7, low, -0.95), (0.7, 0.95, 0.4), 0.0165, triangles, shape)


@piece
def BeardShort(m, r):
    beard(m, r, 4, 0.2, 0.046, 3800)


@piece
def BeardLong(m, r):
    beard(m, r, 5, 0.52, 0.056, 4400, low=-0.5)


@piece
def Moustache(m, r):
    beard(m, r, 0, 0, 0, 900)


# --- Hats: fit over HairShort, HairBraid, HairLong and HairRing ------------------------------------------


HAT_AT, HAT_TILT = np.array((0, 1.24, 0.08)), 0.1


def hat_dome(q):
    x, y, z = q.T
    dome = ball(q, (0, 0.02, 0), (0.66, 0.6, 0.7))
    return cut(both(dome, -y - 0.06), ball(q, (0, 0.85, 0), (0.3, 0.32, 0.5)), 0.12)


def on_hat(q):
    """From the hat's own directions to the head's."""
    return swing(q, -HAT_TILT) + HAT_AT


@piece
def HatStraw(m, r):  # sewn from rows of flat straw braid, like a real one
    def crown(p):
        q = swing(p - HAT_AT, HAT_TILT)
        angle = np.arctan2(q[:, 0], q[:, 2])
        row = np.abs(np.sin(q[:, 1] * 42)) ** 0.6
        return hat_dome(q) - 0.02 * row - 0.007 * np.sin(angle * 44 + np.floor(q[:, 1] * 42 / math.pi) * 1.6)
    carve(m, crown, (-0.9, 1.0, -0.95), (0.9, 2.05, 1.1), 0.022, 2300, lambda p: skull(p) - 0.02)

    rows, sides = 8, 46
    for side in (1, -1):  # the top and the bottom of the brim
        points, faces, rings = [], [], []
        for k in range(rows):  # each row laps over the next
            a, b = 0.6 + k * 0.066, 0.6 + (k + 1) * 0.066
            rings += [(a, 0.034), (b, 0.012)] if side > 0 else [(a, -0.012 - 0.01 * (k % 2))]
        if side < 0:
            rings.append((b, 0))
        for k, (ring, up) in enumerate(rings):
            for j in range(sides):
                angle = j / sides * TAU
                braid = 0.006 * (1 if (j + (k // 2 if side > 0 else k)) % 2 else -1)
                far = ring + (0.014 * math.sin(angle * 7) + 0.008 * math.sin(angle * 17 + 1)) * (k == len(rings) - 1)
                droop = -0.12 * max(0, (ring - 0.6) / 0.6) ** 2 + 0.05 * math.sin(angle * 2 + 0.6) * max(0, ring - 0.6)
                edge_up = 0 if k == len(rings) - 1 else up + braid
                points.append((math.sin(angle) * far, droop + edge_up, math.cos(angle) * far * 1.03))
        for k in range(len(rings) - 1):
            for j in range(sides):
                a, b = k * sides + j, k * sides + (j + 1) % sides
                face = (a, a + sides, b + sides, b)
                faces.append(face if side > 0 else face[::-1])
        m.faces(on_hat(np.array(points)).tolist(), faces)
    for i in range(16):  # loose straws at the rim
        angle, lean = r.uniform(0, TAU), r.uniform(-0.6, 0.6)
        way = np.array((math.sin(angle + lean), r.uniform(-0.25, 0.15), math.cos(angle + lean)))
        start = np.array((math.sin(angle) * 1.09, -0.08, math.cos(angle) * 1.11))
        ends = on_hat(np.stack([start, start + way * r.uniform(0.05, 0.12)]))
        m.cyl(ends[0].tolist(), ends[1].tolist(), 0.007, 3, 0.004)


@piece
def TrimStraw(m, r):  # darker lines where the rows of the crown are sewn together
    dome = lambda p: hat_dome(swing(p - HAT_AT, HAT_TILT)) - 0.018
    angles = np.linspace(0, TAU, 41)
    for y in (0.25, 0.32, 0.385, 0.445, 0.5):
        found = around(lambda q: hat_dome(q) - 0.018, y, angles, 1.0)
        ribbon(m, dome, on_hat(found), 0.014, 0.012, 0.09, flat=True)


@piece
def TrimFeather(m, r):  # tucked into the hat band
    base, tip = np.array((0.6, 0.1, -0.12)), np.array((0.78, 0.78, 0.42))
    line = [base * (1 - t) + tip * t + np.array((0.1 * math.sin(t * math.pi), 0, 0)) for t in np.linspace(0, 1, 13)]
    m.pipe([tuple(p) for p in on_hat(np.array(line))[::3]], 0.012, 5)
    along = (tip - base) / np.linalg.norm(tip - base)
    across = np.cross(along, (1, 0, 0))
    across /= np.linalg.norm(across)
    points = []
    for k, at in enumerate(line[3:]):
        wide = 0.095 * math.sin(math.pi * min(1, (k + 1.2) / 10.6)) ** 0.6 + 0.01 * (k % 2)
        points += [at - across * wide - along * 0.05, at + (0.014, 0, 0), at + across * wide - along * 0.05]
    points = on_hat(np.array(points)).tolist()
    faces = [(k * 3 + j, k * 3 + j + 1, k * 3 + j + 4, k * 3 + j + 3) for k in range(9) for j in range(2)]
    m.faces(points, faces)
    m.faces([(p[0] - 0.004, p[1], p[2]) for p in points], [face[::-1] for face in faces])


@piece
def HatBand(m, r):  # the ribbon on the straw hat
    def shape(p):
        q = swing(p - np.array((0, 1.24, 0.08)), 0.1)
        dome = ball(q, (0, 0.02, 0), (0.66, 0.6, 0.7)) - 0.04 - 0.006 * np.sin(q[:, 1] * 60)
        return both(dome, np.abs(q[:, 1] - 0.13) - 0.075, 0.02)
    carve(m, shape, (-0.85, 1.1, -0.85), (0.85, 1.65, 1.0), 0.022, 1100, lambda p: skull(p) - 0.1)


@piece
def HatCap(m, r):  # flat cap
    def shape(p):
        q = p - np.array((0, 1.24, 0.06))
        x, y, z = q.T
        d = ball(q, (0, 0.13, 0.03), (0.7, 0.36, 0.72))
        d = join(d, ball(q, (0, 0.12, -0.32), (0.55, 0.18, 0.38)), 0.12)
        d = both(d, -y - 0.06, 0.05)
        for k in range(6):  # seams that meet at the button
            a = k / 6 * math.pi
            d = d + 0.014 * np.exp(-(((x * math.cos(a) + z * math.sin(a)) / 0.02) ** 2)) * (y > 0.05)
        d = join(d, ball(q, (0, 0.495, 0.03), (0.06, 0.035, 0.06)), 0.01)
        peak = np.maximum(np.abs(y + 0.02 + 0.35 * (np.clip(-z - 0.5, 0, 1) + x * x * 0.35)) - 0.035, ball(q, (0, 0, -0.45), (0.5, 9, 0.46)))
        return join(d, peak, 0.03) - 0.008 * ripple(p, 0.3)
    carve(m, shape, (-0.9, 0.85, -1.05), (0.9, 1.85, 1.0), 0.023, 2400, lambda p: skull(p) - 0.02)


@piece
def HatBaker(m, r):  # tall band, puffy top
    def shape(p):
        q = p - np.array((0, 1.28, 0.08))
        x, y, z = q.T
        angle, ring = np.arctan2(x, z), np.hypot(x, z)
        band = np.maximum(np.abs(ring - 0.6) - 0.04, np.abs(y - 0.1) - 0.15)
        puff = ball(q, (0.04, 0.5, 0.03), (0.76, 0.32, 0.76))
        puff = puff - 0.045 * np.sin(angle * 11 + np.sin(angle * 3)) * np.clip(1.2 - y, 0, 1) * np.clip(ring * 2, 0, 1)
        return join(band, puff, 0.06)
    carve(m, shape, (-1.05, 1.0, -1.05), (1.05, 2.3, 1.1), 0.032, 1800, lambda p: skull(p) - 0.02)


@piece
def Kerchief(m, r):  # tied at the back of the neck
    def shape(p):
        x, y, z = p.T
        d = both(skull(p) - 0.175 - 0.012 * np.sin((y - z * 0.6) * 24 + 2 * np.abs(x)), 1.24 - 0.62 * np.clip(z + 0.42, 0, 0.75) - y, 0.03)
        d = join(d, ball(p, (0, 0.7, 0.66), (0.1, 0.08, 0.08)), 0.03)
        for s in (-1, 1):
            d = join(d, path(p, [(0, 0.69, 0.68), (s * 0.12, 0.52, 0.72), (s * 0.17, 0.3, 0.68)], (0.05, 0.075, 0.03)), 0.02)
        return d
    carve(m, shape, (-0.85, 0.15, -0.85), (0.85, 1.75, 0.95), 0.023, 2400, lambda p: skull(p) - 0.03)


# --- Clothes -----------------------------------------------------------------------------------------------------


def vest(torso, shoulder):
    def shape(p):
        x, y, z = p.T
        d = both(torso(p) - 0.065 - 0.01 * ripple(p, 0.5), -y - 0.09, 0.02)
        opening = np.abs(x) - 0.12 - 0.3 * np.clip(y - 0.7, 0, 1) + 0.2 * np.clip(0.2 - y, 0, 1)
        d = cut(d, both(opening, z), 0.03)
        for s in (-1, 1):
            d = cut(d, stick(p, (s * shoulder, 1.32, 0.02), (s * (shoulder + 0.6), 1.32, 0.02), 0.31), 0.02)
        return cut(d, ball(p, (0, 1.78, -0.02), (0.37, 0.3, 0.37)), 0.02)
    return shape


@piece
def VestMan(m, r):
    carve(m, vest(torso_man, 0.78), (-1, -0.3, -0.75), (1, 1.9, 0.75), 0.032, 1500, torso_man)


@piece
def VestWoman(m, r):  # a laced bodice
    def shape(p):
        x, y, z = p.T
        d = both(vest(torso_woman, 0.66)(p), y - 1.25 + 0.25 * np.exp(-((x / 0.3) ** 2)) * (z < 0), 0.02)
        d = both(d, 0.01 - y, 0.02)  # ends under the waistband of the skirt
        for k in range(4):
            at = 0.25 + k * 0.17
            lace = np.maximum(np.abs(np.abs(x) * 0.5 + y - at - 0.05) - 0.022, np.abs(x) - 0.16)
            d = np.minimum(d, both(both(lace, np.abs(torso_woman(p) - 0.055) - 0.025), z))
        return d
    carve(m, shape, (-0.95, -0.3, -0.75), (0.95, 1.9, 0.75), 0.028, 1700, torso_woman)


def belt_line(p, lift):
    return ball(p * np.array((1, 0, 1)), (0, 0, 0), (0.62 + lift, 1, 0.465 + lift))


@piece
def Belt(m, r):
    def shape(p):
        d = both(belt_line(p, 0.055), np.abs(p[:, 1] - 0.06) - 0.095, 0.02)
        return join(d, both(both(belt_line(p, 0.075), np.abs(p[:, 0] - 0.2) - 0.035), np.abs(p[:, 1] - 0.06) - 0.1), 0.01)
    carve(m, shape, (-0.8, -0.2, -0.65), (0.8, 0.3, 0.65), 0.026, 420, lambda p: belt_line(p, -0.04))


@piece
def Buckle(m, r):
    for s in (-1, 1):
        m.box((s * 0.1, 0.06, -0.545), (0.035, 0.22, 0.05), 0.012)
        m.box((0, 0.06 + s * 0.095, -0.545), (0.23, 0.035, 0.05), 0.012)
    m.box((0.04, 0.06, -0.56), (0.14, 0.025, 0.03), 0.008)


@piece
def Suspenders(m, r):
    def shape(p):
        x, y, z = p.T
        lean = np.where(z < 0, 0.3 + 0.03 * np.sin(y * 2), 0.3 * np.clip(y / 1.2, 0, 1) + 0.03)
        strap = np.abs(np.abs(x) - lean) - 0.055
        return both(both(torso_man(p) - 0.075, strap, 0.015), 0.02 - y)
    carve(m, shape, (-0.7, -0.1, -0.7), (0.7, 1.95, 0.7), 0.026, 900, lambda p: torso_man(p) - 0.01)


def apron_bib(p):
    x, y, z = p.T
    d = both(torso_man(p) - 0.085 - 0.012 * ripple(p, 0.6), np.abs(x) - 0.4 - 0.07 * np.clip(0.6 - y, 0, 1), 0.03)
    d = both(both(d, z), np.maximum(y - 1.22, -y - 0.05), 0.03)
    strap = both(both(torso_man(p) - 0.08, np.abs(np.abs(x) - 0.31 + 0.06 * np.clip(y - 1.2, 0, 1)) - 0.045), 1.15 - y)
    pocket = both(both(torso_man(p) - 0.11, np.abs(x) - 0.2, 0.02), np.abs(y - 0.72) - 0.15)
    return np.minimum(np.minimum(d, strap), both(pocket, z))


@piece
def ApronBib(m, r):
    carve(m, apron_bib, (-0.75, -0.2, -0.75), (0.75, 1.95, 0.65), 0.022, 2200, lambda p: torso_man(p) - 0.03)


@piece
def ApronShort(m, r):  # hangs from the waist over trousers
    def shape(p):
        x, y, z = p.T
        bend = -0.515 + 0.55 * x * x - 0.05 * np.clip(-y, 0, 1) - 0.03 * np.sin(x * 14 + np.sin(y * 3)) * np.clip(-y, 0.1, 1)
        panel = np.maximum(np.abs(z - bend) - 0.03, np.abs(x) - 0.52 - 0.05 * np.clip(-y, 0, 1))
        panel = both(panel, np.abs(y + 0.45) - 0.55, 0.02)
        ties = both(belt_line(p, 0.055), np.abs(y - 0.06) - 0.06, 0.02)
        return join(panel, ties, 0.02)
    carve(m, shape, (-0.85, -1.15, -0.85), (0.85, 0.3, 0.7), 0.023, 1600, lambda p: belt_line(p, -0.03))


def skirt(p, lift=0.0):
    x, y, z = p.T
    t = np.clip((0.12 - y) / 2.1, 0, 1)
    ring, angle = np.hypot(x / 1.0, z / 0.84), np.arctan2(x, z)
    wide = 0.55 + 0.42 * t**0.75 + 0.05 * t
    pleat = 0.045 * np.sin(angle * 13 + 0.8 * np.sin(y * 2 + angle * 2)) * (0.35 + 0.65 * t)
    return (ring - wide - pleat - lift) * 0.8


@piece
def Skirt(m, r):  # to the ankles, open at the bottom
    def shape(p):
        y = p[:, 1]
        d = both(skirt(p), np.maximum(y - 0.12, -y - 1.95 - 0.02 * np.sin(np.arctan2(p[:, 0], p[:, 2]) * 5)), 0.03)
        hem = both(skirt(p, 0.02), np.abs(y + 1.82) - 0.03, 0.02)
        band = both(belt_line(p, 0.042), np.abs(y - 0.045) - 0.1, 0.02)  # covers where the shirt or bodice ends
        return cut(join(join(d, hem, 0.01), band, 0.015), np.maximum(skirt(p, -0.09), y + 1.0), 0.02)
    carve(m, shape, (-1.25, -2.15, -1.1), (1.25, 0.3, 1.1), 0.033, 3000)


@piece
def ApronLong(m, r):  # over the skirt
    def shape(p):
        x, y, z = p.T
        d = both(both(skirt(p, 0.05), z), np.abs(x) - 0.42 - 0.12 * np.clip(-y / 1.6, 0, 1), 0.03)
        d = both(d, np.maximum(y - 0.13, -y - 1.55), 0.03)
        ties = both(skirt(p * np.array((1, 0, 1)), 0.06), np.abs(y - 0.06) - 0.07, 0.02)
        return join(d, ties, 0.015)
    carve(m, shape, (-0.85, -1.75, -1.1), (0.85, 0.3, 0.75), 0.027, 2000, lambda p: skirt(p, 0.01))


@piece
def Scarf(m, r):
    def shape(p):
        x, y, z = p.T
        ring, angle = np.hypot(x, (z - 0.02) / 0.95), np.arctan2(x, z)
        d = np.full(len(p), 9.0)
        for k, wide, thick in ((1.64, 0.36, 0.105), (1.76, 0.33, 0.1)):
            wave = k + 0.05 * np.sin(angle + k * 9) + (0.05 * z)
            d = join(d, np.hypot(ring - wide, (y - wave) * 0.85) - thick - 0.014 * np.sin(angle * 3 + (y - wave) * 45), 0.025)
        tail = path(p, [(0.16, 1.62, -0.42), (0.2, 1.35, -0.52), (0.19, 1.05, -0.51), (0.22, 0.75, -0.48)], (0.1, 0.12, 0.125, 0.13))
        tail = both(tail, 0.8 - y, 0.02)
        front_only = np.abs(z + 0.5 - 0.09 * np.clip(y - 1.4, 0, 1)) - 0.05 - 0.012 * np.sin(x * 60)
        return join(d, both(tail, front_only, 0.03), 0.04)
    carve(m, shape, (-0.7, 0.6, -0.75), (0.7, 2.05, 0.65), 0.026, 1700, lambda p: torso_woman(p) - 0.0)


def shawl_hem(p):
    """How high the bottom edge of the shawl is: long at the back, two points in front."""
    x, z = np.abs(p[:, 0]), p[:, 2]
    front = 0.66 + 0.45 * np.sqrt((x - 0.2) ** 2 + 0.006)
    back = 0.35 + 0.7 * np.sqrt(x**2 + 0.01)
    t = np.clip(z / 0.3 + 0.5, 0, 1)
    return front + (back - front) * t * t * (3 - 2 * t)


@piece
def Shawl(m, r):  # over the shoulders, for elders
    def shape(p):
        x, y, z = p.T
        body = np.minimum(torso_man(p), torso_woman(p) - 0.01)
        body = join(body, stick(p, (-0.72, 1.36, 0.02), (0.72, 1.36, 0.02), 0.25), 0.15)
        hem = shawl_hem(p)
        # Folds run around the shoulders and get flatter toward the hem, so its edge stays clean.
        wave = 0.022 * np.sin((y + np.abs(x) * 0.8) * 16 + ripple(p, 0.8)) * np.clip((y - hem) / 0.35, 0.1, 1)
        d = both(body - 0.075 - wave, hem - y, 0.03)
        d = cut(d, ball(p, (0, 1.86, -0.05), (0.34, 0.32, 0.34)), 0.03)
        d = cut(d, both(np.abs(x) - 0.02 - 0.32 * np.clip(y - 1.12, 0, 1), z), 0.02)
        return join(d, ball(p, (0, 1.1, -0.53), (0.09, 0.08, 0.06)), 0.03)
    carve(m, shape, (-1.2, 0.2, -0.8), (1.2, 1.95, 0.8), 0.03, 3000, lambda p: torso_man(p) - 0.03)


@piece
def SatchelStrap(m, r):
    def shape(p):
        x, y, z = p.T
        line = np.abs(x * 0.86 + (y - 0.75) * 0.62) - 0.06  # left shoulder to right hip
        return both(both(torso_man(p) - 0.1, line, 0.015), np.maximum(-y - 0.1, y - 1.75))
    carve(m, shape, (-0.95, -0.2, -0.75), (0.95, 1.9, 0.75), 0.027, 700, lambda p: torso_man(p) - 0.03)


@piece
def Satchel(m, r):  # on the right hip
    def shape(p):
        q = p - np.array((0.78, -0.22, 0.05))
        x, y, z = q.T
        d = block(q, (0, 0, 0), (0.24, 0.5, 0.62), 0.07) - 0.012 * ripple(p, 0.35)
        flap = both(block(q, (0.03, 0.06, 0), (0.26, 0.44, 0.67), 0.06), -(y + 0.06 + 0.25 * z * z), 0.02)
        d = np.minimum(d, flap)
        d = np.minimum(d, block(q, (0.15, -0.08, 0), (0.05, 0.2, 0.08), 0.015))
        return join(d, stick(q, (-0.02, 0.2, -0.24), (-0.02, 0.36, -0.12), 0.04), 0.02)
    carve(m, shape, (0.45, -0.7, -0.5), (1.15, 0.3, 0.6), 0.024, 900)


# --- Trims: thin extras in a second color. The game leaves out any that isn't uploaded -------
# They lie on the clothes above, and are only drawn up close.

SMALL = (0.045, 0.032)  # a stitch and the gap after it


def upright(m, shape, xs, ys, wide, dash=None, both_sides=True):
    for x in xs:
        for back in (False, True) if both_sides else (False,):
            ribbon(m, shape, facing(shape, x, ys, back), wide, 0.014, 0.1, dash, dash is None)


def rings(m, shape, heights, wide, dash=None, far=1.3, tilt=0.0, count=40):
    angles = np.linspace(0, TAU, count + 1)
    for y in heights:
        ribbon(m, shape, around(shape, y + tilt * np.sin(angles), angles, far), wide, 0.014, 0.1, dash, dash is None)


def limb_lines(m, shape, turns, ys, wide, dash=None):
    for a in turns:
        ribbon(m, shape, around(shape, ys, 0 * ys + a, 0.44), wide, 0.014, 0.1, dash, dash is None)


for body, side_x in (("Man", 0.6), ("Woman", 0.46)):
    lines = [s * (0.13 + 0.115 * k) for s in (-1, 1) for k in range(int((side_x - 0.13) / 0.115) + 1)]

    @named("TrimStripe" + body)
    def _(m, r, body=body, lines=lines):
        shape = shape_of("Torso" + body)
        upright(m, shape, lines, np.linspace(0.02, 1.62, 24), 0.026)

    @named("TrimCheck" + body)
    def _(m, r, body=body):
        rings(m, shape_of("Torso" + body), np.arange(0.15, 1.4, 0.16), 0.03)

    @named("TrimSeam" + body)
    def _(m, r, body=body):  # stitches beside the buttons, over the shoulders and across the back
        shape = shape_of("Torso" + body)
        upright(m, shape, (-0.062, 0.062), np.linspace(0.02, 1.5, 24), 0.011, SMALL, False)
        ribbon(m, shape, facing(shape, np.linspace(-0.6, 0.6, 24), 1.22, True), 0.011, dash=SMALL)
        for s in (-1, 1):
            ribbon(m, shape, facing(shape, s * np.linspace(0.2, 0.62, 10), np.linspace(1.42, 1.36, 10)), 0.011, dash=SMALL)

for limb, low, high in (("UpperArm", -0.76, 0.0), ("Sleeve", -0.56, 0.02)):
    @named("TrimStripe" + limb)
    def _(m, r, limb=limb, low=low, high=high):
        limb_lines(m, shape_of(limb), np.arange(9) / 9 * TAU, np.linspace(low, high, 9), 0.024)

    @named("TrimCheck" + limb)
    def _(m, r, limb=limb, low=low, high=high):
        rings(m, shape_of(limb), np.arange(low + 0.06, high, 0.16), 0.028, far=0.44, count=18)


@piece
def TrimPocket(m, r):  # a buttoned pocket on the chest
    shape = shape_of("TorsoMan")
    middle, half = -0.32, 0.135

    def pocket(p):
        x, y, z = p.T
        point = 0.86 + np.abs(x - middle) * 0.35
        flat = np.maximum(np.maximum(np.abs(x - middle) - half, y - 1.17), point - y - 0.02)
        body = both(both(shape(p) - 0.024, flat, 0.012), z)
        flap = np.maximum(np.maximum(np.abs(x - middle) - half - 0.012, y - 1.2), 1.07 - np.abs(x - middle) * -0.3 - 0.03 - y)
        return np.minimum(body, both(both(shape(p) - 0.042, flap, 0.012), z))
    carve(m, pocket, (-0.52, 0.76, -0.75), (-0.12, 1.28, 0.1), 0.0115, 700, shape)


@piece
def TrimPocketStitch(m, r):
    shape = shape_of("TorsoMan")
    lifted = lambda p: shape(p) - 0.024
    line = even([(-0.44, 1.03, 0), (-0.435, 0.905, 0), (-0.32, 0.862, 0), (-0.205, 0.905, 0), (-0.2, 1.03, 0)], 0.03)
    ribbon(m, lifted, facing(lifted, line[:, 0], line[:, 1]), 0.01, 0.01, dash=(0.03, 0.022))
    lifted = lambda p: shape(p) - 0.042
    at = facing(lifted, [-0.32], [1.1])
    dot(m, at[0].tolist(), slope_at(lifted, at)[0].tolist(), 0.03, 0.02, 12)


@piece
def TrimHips(m, r):  # pocket edges, the fly and the back pockets
    shape = shape_of("Hips")
    for s in (-1, 1):
        t = np.linspace(0, 1, 12)
        line = facing(shape, s * (0.27 + 0.2 * t**0.6), 0.1 - 0.24 * t**1.6)
        ribbon(m, shape, line, 0.012, dash=SMALL)
        ribbon(m, shape, line - (s * 0.03, 0.02, 0), 0.012, dash=SMALL)
        x, y = [0.16, 0.16, 0.29, 0.42, 0.42, 0.16], [0.02, -0.2, -0.26, -0.2, 0.02, 0.02]
        line = even([(s * a, b, 0) for a, b in zip(x, y)], 0.04)
        ribbon(m, shape, facing(shape, line[:, 0], line[:, 1], True), 0.012, dash=SMALL)
    ribbon(m, shape, facing(shape, [0.07] * 8 + [0.05, 0.02], [*np.linspace(0.12, -0.12, 8), -0.16, -0.18]), 0.012, dash=SMALL)


@piece
def TrimThigh(m, r):  # the seam down the outside, stitched twice
    limb_lines(m, shape_of("Thigh"), (-1.63, -1.51, 1.51, 1.63), np.linspace(-1.05, 0.02, 14), 0.012, SMALL)


@piece
def TrimShin(m, r):
    shape = shape_of("Shin")
    limb_lines(m, shape, (-1.65, -1.49, 1.49, 1.65), np.linspace(-0.8, 0.05, 12), 0.012, SMALL)
    rings(m, shape, (-0.845,), 0.012, SMALL, 0.44, count=22)


def knee_patch(p):
    shape = shape_of("Thigh")(p)
    x, y, z = p.T
    return both(both(shape - 0.02, np.maximum(np.abs(x + 0.02) - 0.13, np.abs(y + 0.84 + x * 0.12) - 0.13) , 0.02), z)


@piece
def TrimPatch(m, r):  # a mended knee
    carve(m, knee_patch, (-0.3, -1.15, -0.5), (0.25, -0.55, 0.1), 0.014, 420, shape_of("Thigh"))


@piece
def TrimPatchStitch(m, r):  # big, uneven stitches over its edge
    shape = lambda p: shape_of("Thigh")(p) - 0.02
    for k in range(20):
        t, side = (k % 5 + 0.5) / 5 * 2 - 1, k // 5
        x, y = [(t, 1), (1, t), (t, -1), (-1, t)][side]
        dx, dy = [(0, 1), (1, 0), (0, 1), (1, 0)][side]
        turn = r.uniform(-0.25, 0.25)
        at = np.array((x * 0.12 - 0.02, y * 0.12 - 0.84))
        way = np.array((dx + dy * turn, dy + dx * turn)) * 0.032
        ends = np.stack([at - way, at, at + way])
        ribbon(m, shape, facing(shape, ends[:, 0], ends[:, 1]), 0.016, 0.012, 0.03)


@piece
def TrimSole(m, r):  # the thick welt and sole of a boot, with a heel
    shape = shape_of("Boot")
    outline = around(shape, -0.24, np.arange(28) / 28 * TAU, 0.75, (0, -0.14))
    middle = np.array((0, 0, -0.14))
    levels = [(1.02, -0.222), (1.13, -0.228), (1.15, -0.25), (1.12, -0.268), (1.14, -0.285), (1.12, -0.352)]
    points = []
    for wide, y in levels:
        for at in outline:
            q = (at - middle) * (wide, 0, wide) + middle
            points.append((q[0], y + (0.035 if y < -0.34 and -0.12 < q[2] < 0.02 else 0), q[2]))
    n = len(outline)
    faces = [(k * n + j, k * n + (j + 1) % n, (k + 1) * n + (j + 1) % n, (k + 1) * n + j) for k in range(len(levels) - 1) for j in range(n)]
    faces.append(tuple((len(levels) - 1) * n + j for j in range(n)))
    m.faces(points, faces, True)


@piece
def TrimLaces(m, r):  # crossed over the tongue and tied in a bow
    shape = shape_of("Boot")

    def on(x, y):
        at = cast(shape, [(x, y + 0.42, -0.95)], np.array((0, -0.42, 0.95)) / 1.0387, 1.3)[0]
        return at + slope_at(shape, at[None])[0] * 0.008
    ys = [0.17, 0.1, 0.03, -0.035, -0.095]
    for a, b in zip(ys, ys[1:]):
        for s in (-1, 1):
            m.pipe([tuple(on(s * x, a + (b - a) * t)) for x, t in ((0.085, 0), (0, 0.5), (-0.085, 1))], 0.0125, 4)
    for y in ys:
        for s in (-1, 1):
            at = on(s * 0.09, y)
            spot(m, shape, at, 0.018, 6)
    knot = on(0, 0.18) + (0, 0.0, -0.02)
    m.revolve([(0, -0.02), (0.022, 0), (0, 0.02)], tuple(knot), 8)
    for s in (-1, 1):
        m.pipe([tuple(knot + q) for q in ((0, 0, 0), (s * 0.06, 0.035, -0.02), (s * 0.115, 0.01, -0.01), (s * 0.07, -0.02, -0.02), (0, 0, 0))], 0.0105, 4)
        m.pipe([tuple(knot + q) for q in ((0, 0, 0), (s * 0.04, -0.05, -0.02), (s * 0.06, -0.11, -0.015))], 0.0105, 4)


@piece
def TrimCuff(m, r):  # the button on a sleeve
    shape = shape_of("Sleeve")
    rings(m, shape, (-0.645, -0.725), 0.01, (0.03, 0.022), 0.44, count=20)
    at = around(shape, -0.68, np.array([2.2]), 0.44)
    dot(m, at[0].tolist(), slope_at(shape, at)[0].tolist(), 0.03, 0.02, 12)


def bib_line(m, lift_shape):
    ys = np.linspace(0.02, 1.17, 20)
    for s in (-1, 1):
        ribbon(m, lift_shape, facing(lift_shape, s * (0.365 + 0.07 * np.clip(0.6 - ys, 0, 1)), ys), 0.013, dash=SMALL)
    ribbon(m, lift_shape, facing(lift_shape, np.linspace(-0.36, 0.36, 16), 1.175), 0.013, dash=SMALL)


@piece
def TrimBib(m, r):  # stitches round the bib and its pocket
    shape = shape_of("ApronBib")
    bib_line(m, shape)
    for y in (0.835, 0.8):
        ribbon(m, shape, facing(shape, np.linspace(-0.18, 0.18, 10), y), 0.012, dash=SMALL)
    for x in (-0.175, 0.0, 0.175):
        ribbon(m, shape, facing(shape, x, np.linspace(0.6, 0.78 if x == 0 else 0.84, 8)), 0.012, dash=SMALL)
    ribbon(m, shape, facing(shape, np.linspace(-0.17, 0.17, 10), 0.6), 0.012, dash=SMALL)


@piece
def TrimRivets(m, r):  # brass, at the corners of a bib and its pocket
    shape = shape_of("ApronBib")
    for x, y in ((-0.335, 1.12), (0.335, 1.12), (-0.15, 0.82), (0.15, 0.82), (-0.38, 0.1), (0.38, 0.1)):
        at = facing(shape, [x], [y])
        m.revolve([(0, 0.02), (0.014, 0.02), (0.018, 0.011), (0.031, 0.01), (0.036, -0.012), (0, -0.012)], at[0].tolist(), 12,
                  kit.Vector(slope_at(shape, at)[0]))


@piece
def TrimApronShort(m, r):  # two bands above the hem and stitched edges
    shape = shape_of("ApronShort")
    xs = np.linspace(-0.535, 0.535, 26)
    for y, wide in ((-0.8, 0.05), (-0.88, 0.02)):
        ribbon(m, shape, facing(shape, xs, y), wide)
    for s in (-1, 1):
        ys = np.linspace(-0.95, -0.02, 16)
        ribbon(m, shape, facing(shape, s * (0.49 + 0.05 * np.clip(-ys, 0, 1)), ys), 0.013, dash=SMALL)


@piece
def TrimApronLong(m, r):
    shape = shape_of("ApronLong")
    for y, wide in ((-1.28, 0.06), (-1.38, 0.022), (-1.2, 0.022)):
        ribbon(m, shape, facing(shape, np.linspace(-0.51, 0.51, 26), y), wide)
    for s in (-1, 1):
        ys = np.linspace(-1.5, 0.0, 24)
        ribbon(m, shape, facing(shape, s * (0.39 + 0.12 * np.clip(-ys / 1.6, 0, 1)), ys), 0.013, dash=SMALL)
    for s in (-1, 1):  # two pockets
        line = even([(s * 0.1, -0.3, 0), (s * 0.1, -0.56, 0), (s * 0.34, -0.56, 0), (s * 0.34, -0.3, 0), (s * 0.1, -0.3, 0)], 0.04)
        ribbon(m, shape, facing(shape, line[:, 0], line[:, 1]), 0.014, dash=SMALL)


@piece
def TrimSkirt(m, r):  # bands above the hem
    shape = shape_of("Skirt")
    for y, wide in ((-1.56, 0.075), (-1.47, 0.022), (-1.65, 0.022)):
        angles = np.linspace(0, TAU, 111)
        ribbon(m, shape, around(shape, y, angles), wide, 0.014, 0.055, flat=True)


@piece
def TrimPetticoat(m, r):  # a scalloped white edge under the skirt
    points, faces, n = [], [], 104
    for k, (y, lift) in enumerate(((-1.8, -0.06), (-1.98, -0.045), (-2.04, -0.04))):
        for j in range(n):
            a = j / n * TAU
            t = (0.12 - y) / 2.1
            ring = 0.55 + 0.42 * min(1, t) ** 0.75 + 0.05 * t + 0.045 * math.sin(a * 13 + 0.8 * math.sin(y * 2 + a * 2)) + lift
            down = 0.03 * abs(math.sin(j / 4 * math.pi)) if k == 2 else 0
            points.append((math.sin(a) * ring, y - down, math.cos(a) * ring * 0.84))
    faces = [(k * n + j, (k + 1) * n + j, (k + 1) * n + (j + 1) % n, k * n + (j + 1) % n) for k in range(2) for j in range(n)]
    m.faces(points, faces)
    m.faces([(x * 0.985, y, z * 0.985) for x, y, z in points], [face[::-1] for face in faces])


@piece
def TrimVestMan(m, r):  # piping round the opening, stitched pocket slits and buttons
    shape = shape_of("VestMan")
    ys = np.linspace(-0.04, 1.4, 26)
    edge_x = 0.12 + 0.3 * np.clip(ys - 0.7, 0, 1) - 0.2 * np.clip(0.2 - ys, 0, 1) + 0.035
    for s in (-1, 1):
        ribbon(m, shape, facing(shape, s * edge_x, ys), 0.03)
        ribbon(m, shape, facing(shape, s * np.linspace(0.27, 0.47, 7), 0.42 + 0.03 * np.linspace(-1, 1, 7)), 0.035)
    ribbon(m, shape, around(shape, 0.0, np.linspace(0.45, TAU - 0.45, 40)), 0.013, dash=SMALL)


@piece
def TrimVestButtons(m, r):  # brass buttons and a watch chain
    shape = shape_of("VestMan")
    spots = [(0.2, y) for y in (0.22, 0.44, 0.66)] + [(-0.2, y) for y in (0.22, 0.44, 0.66)]
    for x, y in spots:
        at = facing(shape, [x], [y])
        m.revolve([(0, 0.026), (0.02, 0.024), (0.028, 0.032), (0.038, 0.024), (0.042, -0.01), (0, -0.01)], at[0].tolist(), 12,
                  kit.Vector(slope_at(shape, at)[0]))
    t = np.linspace(0, 1, 15)
    chain = facing(shape, 0.2 + 0.2 * t, 0.44 - 0.02 * t)
    chain[:, 1] -= 0.09 * np.sin(math.pi * t)
    chain = chain + slope_at(shape, chain) * 0.03
    for k, (a, b) in enumerate(zip(chain, chain[1:])):
        m.cyl(tuple(a), tuple(b), 0.013 if k % 2 else 0.007, 5)


@piece
def TrimBraces(m, r):  # the metal clips of the suspenders
    shape = shape_of("Suspenders")
    for s in (-1, 1):
        for y, high in ((0.15, 0.1), (1.0, 0.075)):
            x = s * (0.3 + 0.03 * math.sin(y * 2))
            at = facing(shape, [x], [y])[0]
            out = kit.Vector(slope_at(shape, at[None])[0])
            turn = (-kit.Z).rotation_difference(out).to_matrix()
            for dx, dy, wide, tall in ((0, high / 2, 0.15, 0.02), (0, -high / 2, 0.15, 0.02), (0.065, 0, 0.02, high), (-0.065, 0, 0.02, high)):
                m.box(kit.Vector(at) + turn @ kit.Vector((dx, dy, -0.008)), (wide, tall, 0.03), 0.006, turn)


@piece
def TrimScarf(m, r):  # stripes across the hanging end, and its fringe
    shape = shape_of("Scarf")
    for y in (0.9, 0.98, 1.06):
        ribbon(m, shape, facing(shape, np.linspace(0.09, 0.32, 9), y), 0.03)
    for k in range(9):
        x = 0.11 + k * 0.026
        at = facing(shape, [x], [0.83])[0]
        if not np.isnan(at).any():
            m.pipe([tuple(at + (0, 0, 0.03)), (x + r.uniform(-0.01, 0.01), 0.76, at[2] + 0.03), (x + r.uniform(-0.02, 0.02), 0.69, at[2] + 0.035)], 0.011, 4)


@piece
def TrimShawl(m, r):  # a border with stitches, and tassels
    shape = shape_of("Shawl")
    angles = np.linspace(0, TAU, 73)
    for up, wide in ((0.1, 0.04), (0.17, 0.018)):
        line = []
        for a in angles:
            ys = np.linspace(0.3, 1.5, 121)
            found = around(shape, ys, 0 * ys + a, 1.4)
            over = found[:, 1] - shawl_hem(found) - up
            good = np.flatnonzero((over[:-1] < 0) & (over[1:] >= 0))  # where the line crosses this angle
            if len(good):
                k = good[0]
                line.append(found[k] + (found[k + 1] - found[k]) * over[k] / (over[k] - over[k + 1]))
            else:
                line.append([np.nan] * 3)
        line = np.array(line)
        for i in range(1, len(line)):  # breaks where the edge jumps
            if not np.isnan(line[i - 1]).any() and np.linalg.norm(line[i] - line[i - 1]) > 0.3:
                line[i] = np.nan
        ribbon(m, shape, line, wide)
        if up == 0.1:
            for at in line[::2]:
                if not np.isnan(at).any():
                    x, y, z = at
                    m.pipe([(x, y - 0.08, z), (x * 1.01, y - 0.17, z * 1.01), (x * 1.01 + r.uniform(-0.02, 0.02), y - 0.26, z * 1.0)], 0.014, 4)


@piece
def TrimKerchief(m, r):  # white dots
    shape = shape_of("Kerchief")
    for i in range(150):
        down = math.acos(1 - 1.25 * (i + 0.5) / 150)
        across = i * 2.39996
        way = np.array((math.sin(down) * math.sin(across), math.cos(down), -math.sin(down) * math.cos(across)))
        at = cast(shape, [SKULL + way * 1.1], -way, 0.6)
        if np.isnan(at).any() or skull(at)[0] < 0.1:
            continue
        spot(m, shape, at[0], 0.019)


@piece
def TrimCap(m, r):  # a herringbone of short stripes
    shape = shape_of("HatCap")
    for i in range(130):
        down, across = math.acos(1 - 1.0 * (i + 0.5) / 130), i * 2.39996
        way = np.array((math.sin(down) * math.sin(across), math.cos(down), -math.sin(down) * math.cos(across)))
        middle = np.array((0, 1.2, 0.08))
        side = np.cross(way, (0, 1, 0))
        side /= max(np.linalg.norm(side), 1e-6)
        slant = side * (0.03 if i % 2 else -0.03) + np.cross(side, way) * 0.035
        ends = cast(shape, np.stack([middle + way * 1.2 + slant * k for k in (-1, 0, 1)]), -way, 0.9)
        ribbon(m, shape, ends, 0.013, 0.008, 0.045)


@piece
def TrimSatchel(m, r):  # stitched edges
    shape = shape_of("Satchel")
    line = even([(0, -0.27, -0.27), (0, -0.05, -0.28), (0, 0.0, -0.28), (0, 0.0, -0.28)], 0.04)
    yz = even([(0, -0.02, -0.25), (0, -0.25, -0.25), (0, -0.27, 0.0), (0, -0.25, 0.34), (0, -0.02, 0.34)], 0.04)
    at = cast(shape, yz * (0, 1, 1) + (1.4, 0, 0), (-1.0, 0, 0), 0.6)
    ribbon(m, shape, at, 0.013, dash=SMALL)


@piece
def TrimSatchelBuckle(m, r):
    for s in (-1, 1):
        m.box((0.965, -0.3 + s * 0.04, 0.05), (0.03, 0.014, 0.12), 0.005)
        m.box((0.965, -0.3, 0.05 + s * 0.055), (0.03, 0.09, 0.014), 0.005)


@piece
def TrimBeltLoops(m, r):  # and the holes of the belt, as small studs
    for a in (0.75, 1.9, 2.75, 3.53, 4.38, 5.53):
        x, z = math.sin(a) * 0.685, -math.cos(a) * 0.53
        turn = kit.Matrix.Rotation(-a, 3, "Y")
        m.box((x, 0.06, z), (0.05, 0.25, 0.035), 0.008, turn)


@piece
def TrimEarrings(m, r):
    for s in (-1, 1):
        middle = kit.Vector((s * 0.535, 0.545, 0.03))
        m.pipe([middle + kit.Vector((0, math.cos(k / 14 * TAU) * 0.05, math.sin(k / 14 * TAU) * 0.05)) for k in range(15)], 0.009, 6)


@piece
def TrimNecklace(m, r):  # beads round the neck
    shape = lambda p: torso_woman(p) - 0.035
    angles = np.linspace(-1.05, 1.05, 21)
    for i, a in enumerate(angles):
        at = around(shape, np.array([1.36 + 0.2 * abs(a / 1.05) ** 1.6]), np.array([a]), 0.9)[0]
        if not np.isnan(at).any():
            size = 0.026 + 0.012 * math.cos(a)
            m.revolve([(0, -size), (size * 0.8, -size * 0.6), (size, 0), (size * 0.8, size * 0.6), (0, size)], tuple(at), 6)


# --- Tools: held at the origin, pointing away along -Z --------------------------------------------------------------------


def bent_staff(m, r, start, end, thick, sides=8):
    points = [(r.uniform(-0.02, 0.02), r.uniform(-0.02, 0.02), start + (end - start) * k / 6) for k in range(7)]
    m.pipe(points, thick, sides)
    for z in (start, end):
        m.revolve([(0, -thick * 0.6), (thick * 0.8, -thick * 0.4), (thick * 1.05, 0), (thick * 0.8, thick * 0.4), (0, thick * 0.6)],
                  (0, 0, z), sides, kit.Z)


@piece
def Staff(m, r):  # hoe and broom handle
    bent_staff(m, r, 0.4, -3.2, 0.075)


@piece
def HoeBlade(m, r):
    m.cyl((0, 0, -2.9), (0, 0, -3.32), 0.11, 10)
    m.pipe([(0, 0, -3.25), (0, -0.06, -3.5), (0, -0.28, -3.54)], 0.05, 8, 0.1)
    m.faces([(-0.24, -0.25, -3.51), (0.24, -0.25, -3.51), (0.42, -0.95, -3.35), (-0.42, -0.95, -3.35),
             (-0.24, -0.25, -3.57), (0.24, -0.25, -3.57), (0.42, -0.95, -3.38), (-0.42, -0.95, -3.38)],
            [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], True)


@piece
def BroomStraw(m, r):
    for i in range(70):
        a, far = r.uniform(0, TAU), math.sqrt(r.random())
        x, y = math.cos(a) * far, math.sin(a) * far
        long = r.uniform(1.15, 1.35)
        m.pipe([(x * 0.1, y * 0.1, -2.85), (x * 0.2, y * 0.17, -3.3), (x * 0.52, y * 0.26, -3. - long)], 0.035, 4)


@piece
def BroomTies(m, r):
    for z in (-3.02, -3.12, -3.35):
        wide = 0.17 if z > -3.2 else 0.25
        m.pipe([(math.cos(k / 14 * TAU) * wide, math.sin(k / 14 * TAU) * wide * 0.85, z) for k in range(15)], 0.035, 6)


@piece
def Rod(m, r):  # bamboo: a bump at every joint, thinner toward the tip. The game adds the cork and the reel
    def middle(z):  # sags a little near the tip
        return -0.14 * max(0.0, (-z - 4.2) / 2) ** 1.5

    m.cyl((0, 0, 0.72), (0, 0, 0.62), 0.085, 12)
    joints = [0.64, -0.7, -1.45, -2.15, -2.8, -3.4, -3.95, -4.45, -4.9, -5.3, -5.65, -5.95, -6.2]
    for a, b in zip(joints, joints[1:]):
        thick = 0.05 * (1 + b / 8.2)
        m.pipe([(0, middle(a), a), (0, middle((a + b) / 2), (a + b) / 2), (0, middle(b), b)], thick, 8)
        m.cyl((0, middle(b), b + 0.022), (0, middle(b), b - 0.022), thick * 1.35, 8)
    for z, wide in ((-1.6, 0.085), (-2.95, 0.07), (-4.1, 0.058), (-5.1, 0.046), (-6.16, 0.036)):
        ring = [(math.cos(k / 10 * TAU) * wide, middle(z) - 0.035 - wide + math.sin(k / 10 * TAU) * wide, z) for k in range(11)]
        m.pipe(ring, 0.012, 5)
    m.box((0, -0.09, -0.62), (0.05, 0.12, 0.1), 0.01)  # holds the reel


@piece
def HammerHandle(m, r):
    bent_staff(m, r, 0.35, -1.45, 0.07)


@piece
def HammerHead(m, r):
    m.box((0, 0.02, -1.35), (0.3, 0.42, 0.3), 0.05)
    m.revolve([(0, -0.46), (0.16, -0.46), (0.19, -0.42), (0.19, -0.26), (0.14, -0.2), (0, -0.2)], (0, 0.02, -1.35), 14)
    m.faces([(-0.14, 0.2, -1.49), (0.14, 0.2, -1.49), (0.14, 0.2, -1.21), (-0.14, 0.2, -1.21), (-0.14, 0.55, -1.36), (0.14, 0.55, -1.36)],
            [(0, 1, 2, 3), (0, 4, 5, 1), (2, 5, 4, 3), (1, 5, 2), (3, 4, 0)], True)


@piece
def Mug(m, r):  # the grip runs through its handle; the cup stands in front of the fist
    m.revolve([(0, -0.24), (0.19, -0.24), (0.21, -0.2), (0.19, -0.1), (0.19, 0.14), (0.215, 0.22), (0.17, 0.22), (0.16, 0.1), (0, 0.1)],
              (0, 0, -0.36), 16)
    m.pipe([(0, 0.13, -0.19), (0, 0.13, 0.02), (0, -0.13, 0.02), (0, -0.13, -0.19)], 0.035, 8, 0.07)


@piece
def MugFoam(m, r):
    carve(m, lambda p: join(ball(p, (0, 0.17, -0.36), (0.175, 0.09, 0.175)), ball(p, (0.05, 0.25, -0.4), 0.06), 0.04)
          - 0.012 * ripple(p, 0.12), (-0.3, 0, -0.65), (0.3, 0.4, -0.1), 0.02, 260)


@piece
def HandBasket(m, r):  # hangs from the fist: the handle is at the origin
    rows, around = 6, 22
    for row in range(rows):
        t = row / (rows - 1)
        y, wide = -1.12 + t * 0.44, 0.36 + 0.12 * t**0.7
        points = []
        for k in range(around + 1):
            a = k / around * TAU
            bump = 0.022 * (1 if (k + row) % 2 else -1)
            points.append((math.cos(a) * (wide + bump), y, math.sin(a) * (wide + bump) * 1.35))
        m.pipe(points, 0.04 if row < rows - 1 else 0.055, 5)
    for k in range(around // 2):
        a = k / (around // 2) * TAU
        m.pipe([(math.cos(a) * 0.36, -1.14, math.sin(a) * 0.36 * 1.35), (math.cos(a) * 0.48, -0.68, math.sin(a) * 0.48 * 1.35)], 0.025, 5)
    m.revolve([(0, -0.03), (0.37, -0.03), (0.37, 0.03), (0, 0.03)], (0, -1.13, 0), 16)
    for x in (-0.02, 0.02):
        m.pipe([(x, -0.7 + 0.72 * math.sin(k / 12 * math.pi), math.cos(k / 12 * math.pi) * 0.64) for k in range(13)], 0.035, 6)


@piece
def BasketGoods(m, r):  # apples
    for i in range(11):
        a, far = i * 2.4, 0.09 * math.sqrt(i)
        at = (math.cos(a) * far, -0.72 + 0.1 * (1 - far * 2.5) + r.uniform(-0.02, 0.02), math.sin(a) * far * 1.4)
        m.revolve([(0, -0.1), (0.07, -0.09), (0.125, 0), (0.1, 0.09), (0.03, 0.1), (0, 0.07)], at, 9)


# --- Light, blush and wear (see paint.py) ------------------------------------------------


def near(p, at, size):
    """1 at a point, fading to 0 about `size` studs away. The same on both sides of the body."""
    q = (np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], axis=1) - np.array(at)) / np.array(size)
    return np.exp(-(q**2).sum(axis=1))


def tinted(amount, color):
    return 1 - np.clip(amount, 0, 1)[:, None] * (1 - np.array(color))


RED, SHADE, GOLD, BEARD = (0.97, 0.7, 0.66), (0.8, 0.66, 0.68), (1, 0.95, 0.84), (0.66, 0.66, 0.7)


def face(man, old):
    def skin(p, n):
        warm = 0.75 * near(p, (0.27, 0.63, -0.34), (0.15, 0.13, 0.25)) + 0.6 * near(p, (0, 0.665, -0.6), (0.09, 0.07, 0.1))
        warm += 0.7 * near(p, (0.53, 0.74, 0.06), (0.06, 0.2, 0.2)) + 0.3 * near(p, (0, 0.36, -0.42), (0.12, 0.08, 0.12))
        warm += 0.35 * near(p, (0, 0.47, -0.45), (0.17, 0.07, 0.14))
        dark = (0.75 if old else 0.45) * near(p, (EYE_X, EYE_Y - 0.13, EYE_Z), (0.1, 0.045, 0.14))
        dark += 0.55 * near(p, (EYE_X, EYE_Y + 0.1, EYE_Z), (0.12, 0.05, 0.14))
        dark += 0.4 * np.clip(0.42 - p[:, 1], 0, 0.3) / 0.3 * (p[:, 2] < 0.2)  # under the chin
        color = tinted(warm, RED) * tinted(dark, SHADE) * tinted(0.6 * near(p, (0, 1.12, -0.4), (0.3, 0.16, 0.3)), GOLD)
        if man:
            jaw = np.clip((0.62 - p[:, 1]) / 0.12, 0, 1) * np.clip((p[:, 1] - 0.22) / 0.12, 0, 1) * np.clip((0.02 - p[:, 2]) / 0.2, 0, 1)
            jaw *= 1 - near(p, (0, 0.47, -0.47), (0.1, 0.035, 0.1))
            color = color * tinted(jaw * (0.55 + 0.3 * paint.blotches(p, 0.045)), BEARD)
        if old:  # age spots
            color = color * tinted(0.8 * np.clip(paint.blotches(p, 0.09, 4) * 5 - 3.9, 0, 1), (0.78, 0.68, 0.6))
        return color
    return skin


def hand_skin(p, n):
    joints = np.clip((-0.24 - p[:, 1]) / 0.1, 0, 1) * 0.35 + 0.4 * near(p, (0.05, -0.27, 0), (0.05, 0.05, 0.2))
    return tinted(joints, RED)


def strands(p, n):
    """Thin light and dark lines from the crown down."""
    way = np.stack([np.arctan2(p[:, 0], p[:, 2] - 0.05) * 7, p[:, 1] * 1.1, np.hypot(p[:, 0], p[:, 2]) * 2], axis=1)
    lines = 0.6 * paint.blotches(way, 0.55, 3) + 0.4 * paint.blotches(way, 0.23, 9)
    light = 0.62 + 0.46 * np.clip(lines * 1.7 - 0.35, 0, 1)
    return light[:, None] * tinted(np.clip(lines - 0.5, 0, 0.5), (1, 0.9, 0.75))


def eye_white(p, n):  # the lid shades the top of the eye, and the corners are pink
    lid = np.clip((p[:, 1] - EYE_Y - 0.01) / 0.05, 0, 1) * 0.5
    side = np.clip((np.abs(np.abs(p[:, 0]) - EYE_X) - 0.04) / 0.05, 0, 1) * 0.5
    return tinted(lid, (0.55, 0.55, 0.62)) * tinted(side, (0.95, 0.72, 0.68))


def iris(p, n):  # darker under the lid and lighter below, like light falling through it
    return (0.62 + 0.38 * np.clip((EYE_Y + 0.035 - p[:, 1]) / 0.07, 0, 1))[:, None] * np.ones((1, 3))


SKIN = dict(reach=0.3, shadow=0.6, tone=0, blotch=0.05, size=0.12, folds=0.07)
CLOTH = dict(reach=0.4, shadow=0.7, tone=0, blotch=0.2, size=0.42, folds=0.24)
LEATHER = dict(reach=0.25, shadow=0.7, tone=0.05, blotch=0.34, size=0.16, folds=0.22)
HAIR = dict(reach=0.35, shadow=0.75, tone=0.08, blotch=0.05, size=0.3, folds=0.2, extra=strands)
FLAT = dict(reach=0.1, shadow=0.2, tone=0.08, blotch=0.16, size=0.2)
WOOD = dict(reach=0.2, shadow=0.7, tone=0.2, tint=0.05, blotch=0.3, size=0.2)
PAINTS = [
    (("EyeShine", "Pupils", "Lashes", "TrimIris"), None),
    (("EyeWhites",), dict(FLAT, shadow=0, tone=0, blotch=0, extra=eye_white)),
    (("Iris",), dict(FLAT, shadow=0, tone=0, blotch=0, extra=iris)),
    (("HeadMan", "HeadBroad"), dict(SKIN, extra=face(True, False))),
    (("HeadOld",), dict(SKIN, extra=face(False, True), blotch=0.1)),
    (("Head",), dict(SKIN, extra=face(False, False))),
    (("HandOpen", "HandGrip"), dict(SKIN, reach=0.09, extra=hand_skin)),
    (("Forearm",), SKIN),
    (("Hair", "Beard", "Moustache"), HAIR),
    (("TrimSole", "TrimBuckle", "Buckle"), FLAT),
    (("Boot",), dict(LEATHER, dirt=0.35, dirt_high=0.3)),
    (("Belt", "Satchel", "Suspenders"), LEATHER),
    (("Skirt", "Shin", "ApronLong"), dict(CLOTH, dirt=0.32, dirt_high=0.45)),
    (("Trim",), FLAT),
    (("Basket", "HandBasket", "Staff", "Broom", "Hammer", "Mug", "HatStraw", "Hoe"), WOOD),
]


def color(name, mesh):
    style = next((style for starts, style in PAINTS if name.startswith(starts)), CLOTH)
    if style is None:
        return False
    paint.paint(mesh, sum(map(ord, name)), **style)
    return True


kit.PAINT = color


if __name__ == "__main__":
    kit.main()
