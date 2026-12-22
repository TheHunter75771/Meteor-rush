"""Makes the village kit: one GLB per piece in meshes/village, plus
src/server/World/VillagePieces.luau with the size of every piece.

Run it with Blender's Python module (pip install bpy):

    python scripts/make-village-kit.py              # every piece
    python scripts/make-village-kit.py Roof Barrel  # only names starting so

The shape helpers and the exporter come from make-refinery-kit.py. All numbers
are studs. X is right, Y is up and -Z faces the viewer (the street). Every piece
is one mesh with no texture: the game gives it a Roblox material and a color,
so a window is several pieces (wood frame, shutters, flowers). Everything is
seeded by the piece's name, so the files come out the same every time and
unchanged pieces are not uploaded again.
"""

import importlib.util
import math
import random
from pathlib import Path

import bpy  # noqa: F401  first: it makes bmesh and mathutils importable
import numpy as np
from mathutils import Matrix, Vector, noise

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("refinery_kit", HERE / "make-refinery-kit.py")
kit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(kit)
spec = importlib.util.spec_from_file_location("paint", HERE / "paint.py")
paint = importlib.util.module_from_spec(spec)
spec.loader.exec_module(paint)

kit.OUT = HERE.parent / "meshes" / "village"
kit.SIZES = HERE.parent / "src" / "server" / "World" / "VillagePieces.luau"
kit.SOURCE, kit.FOLDER = "make-village-kit.py", "meshes/village"
kit.PIECES = {}
X, Y, Z = kit.X, kit.Y, kit.Z
TAU = math.tau


def piece(build):
    """Registers a piece. Its function gets a mesh and its own random numbers."""
    def run(m):
        build(m, random.Random(build.__name__))
    kit.PIECES[build.__name__] = run
    return build


# --- Shapes ----------------------------------------------------------------------


def turn(x=0.0, y=0.0, z=0.0):
    return (Matrix.Rotation(y, 3, "Y") @ Matrix.Rotation(x, 3, "X") @ Matrix.Rotation(z, 3, "Z"))


def fresh(m):
    """The points added since the last call."""
    new = [v for v in m.bm.verts if not v.tag]
    for v in new:
        v.tag = True
    return new


def stone(m, r, center, size, rough=0.07, bevel=0.14, rot=None):
    """A cut stone: a box with worn edges and corners that aren't quite true."""
    fresh(m)
    m.box(center, size, min(bevel, min(size) * 0.3), rot)
    corners = {}
    center = Vector(center)
    for v in fresh(m):
        off = v.co - center
        key = (off.x > 0, off.y > 0, off.z > 0)
        if key not in corners:
            corners[key] = Vector([r.uniform(-rough, rough) for _ in range(3)])
        v.co += corners[key]


def boulder(m, r, center, size, detail=2, rough=0.22, flat=0.0, scale=1.3):
    """A lump of rock: a ball pushed in and out by noise, with chipped flat faces."""
    center, seed = Vector(center), Vector([r.uniform(-50, 50) for _ in range(3)])
    fresh(m)
    kit.bmesh.ops.create_icosphere(m.bm, subdivisions=detail, radius=1)
    planes = [(Vector([r.uniform(-1, 1) for _ in range(3)]).normalized(), r.uniform(0.72, 0.92)) for _ in range(9)]
    for v in fresh(m):
        p = v.co.copy()
        p *= 1 + rough * noise.noise(p * scale + seed) + rough * 0.4 * noise.noise(p * scale * 2.7 + seed)
        for normal, limit in planes:
            over = p.dot(normal) - limit
            if over > 0:
                p -= normal * over * 0.85
        if flat and p.y < -flat:
            p.y = -flat
        v.co = center + Vector([p[i] * size[i] for i in range(3)])


def timber(m, r, a, b, width, height, up=Y, wear=0.05, steps=5):
    """A hand-cut beam: worn corners and faces that wander a little."""
    a, b = Vector(a), Vector(b)
    along = (b - a).normalized()
    side = along.cross(up)
    if side.length < 1e-4:
        side = along.cross(X)
    side.normalize()
    top = side.cross(along).normalized()
    w, h, c = width / 2, height / 2, min(width, height) * 0.16
    shape = [(-w + c, -h), (w - c, -h), (w, -h + c), (w, h - c), (w - c, h), (-w + c, h), (-w, h - c), (-w, -h + c)]
    rings = []
    for i in range(steps + 1):
        center = a.lerp(b, i / steps)
        ends = i in (0, steps)
        rings.append([m.bm.verts.new(center + side * (u + (0 if ends else r.uniform(-wear, wear)))
                      + top * (v + (0 if ends else r.uniform(-wear, wear)))) for u, v in shape])
    made = [m.bm.faces.new(list(reversed(rings[0]))), m.bm.faces.new(rings[-1])]
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(8):
            made.append(m.bm.faces.new((r0[k], r0[(k + 1) % 8], r1[(k + 1) % 8], r1[k])))
    m.outward(made)


def leaf(m, r, at, normal, size, droop=0.25):
    """One pointed leaf that bends down toward its tip, seen from both sides."""
    normal = Vector(normal).normalized()
    side = normal.orthogonal().normalized()
    side.rotate(Matrix.Rotation(r.uniform(0, TAU), 3, normal))
    out = normal.cross(side)
    at = Vector(at)
    wide, droop = size * r.uniform(0.24, 0.34), droop * r.uniform(0.5, 1.5)
    points = [at - out * size * 0.55]
    for t, w, bend in ((-0.2, 0.9, 0.12), (0.22, 1, 0.08)):
        middle = at + out * size * t + normal * size * bend
        points += [middle - side * wide * w, middle + side * wide * w]
    points.append(at + out * size * 0.7 - normal * size * droop)
    back = [p - normal * size * 0.03 for p in points]
    front = [(0, 1, 2), (1, 3, 4, 2), (3, 5, 4)]
    m.faces(points + back, front + [tuple(6 + k for k in reversed(f)) for f in front])


def leafy(m, r, blobs, count, size, up=0.35):
    """Leaves over the outside of some balls (center, radius)."""
    total = sum(rad ** 2 for _, rad in blobs)
    for center, rad in blobs:
        center = Vector(center)
        for _ in range(int(count * rad ** 2 / total)):
            while True:
                d = Vector([r.uniform(-1, 1) for _ in range(3)])
                if 0.1 < d.length < 1:
                    break
            d.normalize()
            p = center + d * rad * r.uniform(0.86, 1.06)
            if p.y < 0.02 or any((p - Vector(c)).length < q * 0.8 for c, q in blobs):
                continue
            leaf(m, r, p, d + Vector((r.uniform(-0.5, 0.5), up + r.uniform(-0.4, 0.4), r.uniform(-0.5, 0.5))),
                 size * r.uniform(0.75, 1.25))


def bloom(m, r, at, normal, size, petals=5):
    """A small open flower."""
    normal = Vector(normal).normalized()
    side = normal.orthogonal().normalized()
    side.rotate(Matrix.Rotation(r.uniform(0, TAU), 3, normal))
    other = normal.cross(side)
    at = Vector(at)
    for i in range(petals):
        a = (i + r.uniform(-0.12, 0.12)) / petals * TAU
        d, s = side * math.cos(a) + other * math.sin(a), side * -math.sin(a) + other * math.cos(a)
        long, up = size * r.uniform(0.44, 0.52), r.uniform(0.7, 1.3)
        # A rounded petal, cupped along its middle. Only its upper side is ever seen.
        rows = [(0.45, 0.17, 0.1), (0.85, 0.15, 0.19)]
        points = [at] + [at + d * long * t + s * size * w * e + normal * size * h * up * (1.25 if e else 1)
                         for t, w, h in rows for e in (-1, 1)] + [at + d * long + normal * size * 0.15 * up]
        m.faces(points, [(0, 1, 2), (1, 3, 4, 2), (3, 5, 4)])
    ring = [at + (side * math.cos(k / 5 * TAU) + other * math.sin(k / 5 * TAU)) * size * 0.1 + normal * size * 0.06 for k in range(5)]
    m.faces(ring + [at + normal * size * 0.16], [(k, (k + 1) % 5, 5) for k in range(5)])


def plank_field(m, r, width, height, thick, count, z=0.0, gap=0.05, wear=0.03):
    """Upright boards side by side, centered."""
    step = width / count
    for i in range(count):
        x = -width / 2 + step * (i + 0.5)
        m.box((x, r.uniform(-wear, wear) * 2, z + r.uniform(-wear, wear)), (step - gap, height, thick), 0.05)


# --- Building --------------------------------------------------------------------


@piece
def Timber(m, r):  # a beam 8 long along Z, 1 x 1, centered. Stretched to any size
    timber(m, r, (0, 0, -4), (0, 0, 4), 1, 1, wear=0.035, steps=6)


@piece
def Boards(m, r):  # a board wall 8 x 8 x 1 of upright planks, centered. Stretched to any size
    plank_field(m, r, 8, 8, 1, 8, gap=0.12, wear=0.05)


def shingles(m, r, rows, per_row, row_length, width, thick):
    """Roof tiles, down +X and across Z. The top edge is at the origin."""
    for row in range(rows):
        shift = (row % 2) * 0.5
        for i in range(-1 if shift else 0, per_row):
            step = width / per_row
            z0, z1 = max(-width / 2, -width / 2 + (i + shift) * step), min(
                width / 2, -width / 2 + (i + 1 + shift) * step)
            if z1 - z0 < 0.15:
                continue
            x0 = row * row_length - 0.15
            x1 = (row + 1) * row_length + r.uniform(-0.09, 0.12)
            lift0, lift1 = 0.05, 0.27 + r.uniform(-0.04, 0.05)
            g, cut = 0.035, min(0.22, (z1 - z0) * 0.25)
            outline = [(x0, z0 + g, lift0), (x1 - cut, z0 + g, lift1), (x1, z0 + cut + g, lift1),
                       (x1, z1 - cut - g, lift1), (x1 - cut, z1 - g, lift1), (x0, z1 - g, lift0)]
            skew = r.uniform(-0.03, 0.03)
            points = [(x, y + thick + skew * (1 if z > z0 + step / 2 else -1), z) for x, z, y in outline]
            points += [(x, y, z) for x, z, y in outline]
            m.faces(points, [(0, 1, 2, 3, 4, 5)] + [(k, k + 6, k + 7, k + 1) for k in range(5)], False)
            m.bm.faces.ensure_lookup_table()
            m.outward(m.bm.faces[-6:])


def roof_tiles(m, r):
    shingles(m, r, 6, 6, 1.34, 8, 0.16)
    # Faces of an open shape can come out inside out, so point the tops up.
    m.bm.normal_update()
    for face in m.bm.faces:
        if face.normal.y < -0.5:
            face.normal_flip()


@piece
def RoofTiles(m, r):  # 8 down the slope (+X) by 8 across (Z), from the top edge
    roof_tiles(m, r)


@piece
def RoofTilesB(m, r):  # the same patch with other tiles, so roofs don't repeat
    roof_tiles(m, r)


@piece
def RidgeTiles(m, r):  # 8 long along Z: round caps over the ridge, middle of the ridge at the origin
    for i in range(6):
        z = -4 + i * 1.34
        size, tip = 0.72 + r.uniform(-0.03, 0.03), r.uniform(-0.02, 0.02)
        rings = []
        for zz, grow in ((z, 1.12), (z + 0.2, 1.12), (z + 0.22, 1.0), (z + 1.42, 0.94)):
            rings.append([(math.cos(a) * size * grow, math.sin(a) * size * grow * 0.8 + tip, zz)
                          for a in [k / 8 * math.pi for k in range(9)]])
        points = [p for ring in rings for p in ring]
        faces = [(k + j * 9, k + 1 + j * 9, k + 10 + j * 9, k + 9 + j * 9) for j in range(3) for k in range(8)]
        faces += [tuple(range(9)), tuple(reversed(range(27, 36)))]
        m.faces(points, faces, True)


@piece
def WindowFrame(m, r):  # around glass 3.6 wide and 3.6 tall, centered, wall at z = 0
    for x in (-1.95, 1.95):
        timber(m, r, (x, -2, -0.2), (x, 2, -0.2), 0.42, 0.55, X, 0.02, 4)
    timber(m, r, (-2.5, 2.1, -0.24), (2.5, 2.1, -0.24), 0.62, 0.5, Y, 0.02, 4)
    m.box((0, -2.02, -0.42), (4.9, 0.3, 0.95), 0.07)
    m.box((0, -2.28, -0.26), (4.4, 0.24, 0.5), 0.05)
    m.box((0, 0, -0.16), (0.26, 3.8, 0.3), 0.05)
    for x in (-0.95, 0.95):
        for y in (-1.8, 1.82):
            m.box((x, y, -0.12), (1.7, 0.2, 0.24), 0.04)
        for side in (-0.78, 0.78):
            m.box((x + side, 0, -0.12), (0.16, 3.7, 0.24), 0.04)
        for y in (-0.55, 0.65):
            m.box((x, y, -0.1), (1.6, 0.1, 0.14))


@piece
def Shutter(m, r):  # one leaf, 1.5 wide and 4 tall, centered, wall at z = 0
    for x in (-0.64, 0.64):
        m.box((x, 0, -0.17), (0.22, 4, 0.24), 0.04)
    for y in (-1.88, 0, 1.88):
        m.box((0, y, -0.17), (1.1, 0.26, 0.22), 0.04)
    for i in range(7):
        for y0 in (-1.72, 0.2):
            m.box((0, y0 + 0.14 + i * 0.235, -0.16), (1.08, 0.24, 0.05), 0, turn(x=-0.6))
    for y in (-1.4, 1.4):
        m.box((0.62, y, -0.32), (0.4, 0.14, 0.07))


@piece
def FlowerBox(m, r):  # 4.4 wide, hangs under a window, top of the box at the origin, wall at z = 0
    for z in (-0.12, -1.08):
        m.box((0, -0.42, z), (4.4, 0.84, 0.12), 0.04)
    for x in (-2.14, 2.14):
        m.box((x, -0.42, -0.6), (0.12, 0.84, 1), 0.04)
    m.box((0, -0.8, -0.6), (4.2, 0.1, 0.9))
    m.box((0, -0.04, -1.12), (4.6, 0.14, 0.2), 0.04)
    for x in (-1.6, 1.6):
        m.faces([(x - 0.12, -0.85, 0), (x - 0.12, -1.5, 0), (x - 0.12, -0.85, -0.9),
                 (x + 0.12, -0.85, 0), (x + 0.12, -1.5, 0), (x + 0.12, -0.85, -0.9)],
                [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], True)


def box_spots(r, count):
    return [(-2 + i * 4 / (count - 1) + r.uniform(-0.15, 0.15), r.uniform(-0.95, -0.35)) for i in range(count)]


@piece
def BoxLeaves(m, r):  # greenery for a FlowerBox, spilling over the front
    for x, z in box_spots(r, 26):
        for _ in range(7):
            leaf(m, r, (x + r.uniform(-0.3, 0.3), r.uniform(0.05, 0.62), z + r.uniform(-0.25, 0.25)),
                 (r.uniform(-1, 1), 0.7, r.uniform(-1.4, 0.3)), 0.5)
    for _ in range(64):
        x = r.uniform(-2.1, 2.1)
        y = -r.random() ** 1.6 * 1.1
        leaf(m, r, (x, y * (0.6 + 0.4 * math.sin(x * 4)), -1.24 + r.uniform(-0.1, 0.05)),
             (r.uniform(-0.4, 0.4), 0.2, -1), 0.44)


@piece
def BoxBlooms(m, r):  # flowers for a FlowerBox
    for x, z in box_spots(r, 13):
        for _ in range(3):
            bloom(m, r, (x + r.uniform(-0.2, 0.2), r.uniform(0.45, 0.85), z + r.uniform(-0.25, 0.1)),
                  (r.uniform(-0.5, 0.5), 0.8, -0.9), r.uniform(0.32, 0.46))
    for _ in range(12):
        bloom(m, r, (r.uniform(-2, 2), r.uniform(-0.5, 0.1), -1.34), (r.uniform(-0.4, 0.4), 0.3, -1), 0.34)


ARCH = 1.1  # how far the top of a door rises in the middle


def arch(x, half):
    return ARCH * (1 - (x / half) ** 2)


@piece
def DoorLeaf(m, r):  # planks with a curved top, 3.8 wide, 7 tall in the middle, bottom at the origin
    count, step = 5, 3.8 / 5
    for i in range(count):
        x0, x1 = -1.9 + i * step + 0.025, -1.9 + (i + 1) * step - 0.025
        t0, t1 = 5.9 + arch(x0, 1.9), 5.9 + arch(x1, 1.9)
        z = -0.18 + r.uniform(-0.025, 0.025)
        points = [(x0, 0, z), (x1, 0, z), (x1, t1, z), (x0, t0, z), (x0, 0, 0.1), (x1, 0, 0.1), (x1, t1, 0.1), (x0, t0, 0.1)]
        m.faces(points, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], True)
    for y in (1.1, 5.1):
        m.box((0, y, -0.24), (3.5, 0.5, 0.14), 0.04)


@piece
def DoorFrame(m, r):  # heavy posts and a curved lintel around a DoorLeaf
    for x in (-2.25, 2.25):
        timber(m, r, (x, 0, -0.22), (x, 6.1, -0.22), 0.8, 0.7, X, 0.03, 5)
        stone(m, r, (x, 0.25, -0.24), (0.95, 0.5, 0.95), 0.03, 0.08)
    parts = 9
    for i in range(parts):  # wedge-shaped blocks over the door
        a0, a1 = [-1 + 2 * k / parts for k in (i, i + 1)]
        def edge(t, grow):
            return (t * (2.0 + grow * 0.75), 5.85 + arch(t * 1.9, 1.9) + grow * (0.72 + 0.12 * (1 - t * t)))
        ps = [edge(a0 + 0.012, 0), edge(a1 - 0.012, 0), edge(a1 - 0.012, 1), edge(a0 + 0.012, 1)]
        out = -0.62 if i == parts // 2 else -0.52 + r.uniform(-0.03, 0.03)
        m.faces([(u, v, out) for u, v in ps] + [(u, v, 0.1) for u, v in ps],
                [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], True)


@piece
def DoorIron(m, r):  # strap hinges, studs, a ring handle and a keyhole plate
    for y in (1.1, 5.1):
        m.box((-0.35, y, -0.34), (2.9, 0.22, 0.07), 0.02)
        m.cyl((1.1, y, -0.31), (1.1, y, -0.37), 0.24, 10)
        m.cyl((-1.86, y - 0.28, -0.32), (-1.86, y + 0.28, -0.32), 0.12, 8)
        for i in range(5):
            m.bolt((-1.5 + i * 0.62, y, -0.36), -Z, 0.07, 0.07)
    for y in (2.2, 3.1, 4.0):
        for x in (-1.52, -0.76, 0, 0.76):
            m.bolt((x, y, -0.2), -Z, 0.07, 0.08)
    m.box((1.35, 3.1, -0.24), (0.42, 1.1, 0.08), 0.03)
    ring = [(1.35 + math.cos(a) * 0.3, 2.95 + math.sin(a) * 0.3, -0.42) for a in [k / 12 * TAU for k in range(13)]]
    m.pipe(ring, 0.055, 6)
    m.cyl((1.35, 3.25, -0.24), (1.35, 3.25, -0.48), 0.1, 8)


@piece
def Quoins(m, r):  # corner stones 6 tall. The corner of the wall is at the origin, the wall fills -X and +Z
    y = 0.0
    for i in range(5):
        h = 1.2
        a, b = (2.4, 1.5) if i % 2 == 0 else (1.5, 2.4)
        a, b = a + r.uniform(-0.2, 0.2), b + r.uniform(-0.2, 0.2)
        stone(m, r, (0.22 - a / 2, y + h / 2, b / 2 - 0.22), (a, h - 0.06, b), 0.05, 0.13)
        y += h


def masonry(m, r, width, height, z, depth, course=1.0, long=1.9, bottom=0.0, dome=0.0):
    """Stones laid in uneven rows on a wall. Their faces look towards -Z."""
    rows = max(1, round(height / course))
    h = height / rows
    for row in range(rows):
        x = -width / 2
        while x < width / 2 - 0.05:
            w = long * r.uniform(0.6, 1.25)
            if width / 2 - (x + w) < long * 0.45:
                w = width / 2 - x
            out = r.uniform(0, 0.16)
            stone(m, r, (x + w / 2, bottom + h * (row + 0.5), z + (depth - out) / 2 - depth / 2 + dome),
                  (w - 0.07, h - 0.07, depth + out), 0.045, 0.14)
            x += w


@piece
def StoneBase(m, r):  # a row of footing stones 8 wide and 1 tall, wall at z = 0
    masonry(m, r, 8, 1, 0, 0.7, 1, 1.5)


@piece
def StoneFace(m, r):  # a stone wall face, 8 wide and 8 tall, bottom at the origin, wall at z = 0
    masonry(m, r, 8, 8, 0, 0.5, 1.0, 1.8)


@piece
def StoneWall(m, r):  # a free-standing low wall, 12 long (X), 4 tall, 1.8 deep, with a cap
    for side in (0, math.pi):
        half = kit.Mesh()
        masonry(half, r, 12, 3.4, -0.02, 0.8, 0.85, 1.7)
        spin = turn(y=side)
        copy(m, half, lambda p: spin @ p)
    x = -6.2
    while x < 6.1:
        w = min(r.uniform(1.4, 2.4), 6.2 - x)
        if 6.2 - (x + w) < 0.8:
            w = 6.2 - x
        stone(m, r, (x + w / 2, 3.68, 0), (w - 0.06, 0.55, 2.3), 0.05, 0.14)
        x += w


def copy(m, other, move):
    """Adds another mesh to this one, with every point moved."""
    other.bm.verts.ensure_lookup_table()
    number = {v: i for i, v in enumerate(other.bm.verts)}
    m.faces([move(v.co.copy()) for v in other.bm.verts], [[number[v] for v in f.verts] for f in other.bm.faces])
    other.bm.free()


@piece
def StonePier(m, r):  # a square gate pier, 2.6 x 5 x 2.6, with a cap, bottom at the origin
    for row in range(5):
        y = 0.45 + row * 0.86
        across = row % 2 == 0
        for s in (-1, 1):
            c, size = ((s * 0.65, y, 0), (1.27, 0.82, 2.6)) if across else ((0, y, s * 0.65), (2.6, 0.82, 1.27))
            stone(m, r, c, size, 0.05, 0.13)
    stone(m, r, (0, 4.5, 0), (3.1, 0.42, 3.1), 0.04, 0.12)
    m.revolve([(0, 5.15), (0.9, 5.0), (1.4, 4.7), (0, 4.7)], (0, 0, 0), 4)


@piece
def ChimneyStack(m, r):  # 2.6 x 8 x 2.6, bottom at the origin. Stretched to height
    for row in range(9):
        h = 8 / 9
        across = row % 2 == 0
        cut = r.uniform(-0.25, 0.25)
        for s in (-1, 1):
            size = 1.3 - s * cut
            mid = s * 1.3 - s * size / 2
            c = (mid, h * (row + 0.5), 0) if across else (0, h * (row + 0.5), mid)
            stone(m, r, c, (size - 0.05, h - 0.05, 2.6) if across else (2.6, h - 0.05, size - 0.05), 0.05, 0.12)


@piece
def ChimneyTop(m, r):  # the stepped cap, bottom at the origin
    stone(m, r, (0, 0.2, 0), (3.1, 0.4, 3.1), 0.03, 0.1)
    stone(m, r, (0, 0.6, 0), (3.6, 0.42, 3.6), 0.03, 0.12)
    stone(m, r, (0, 0.98, 0), (3.0, 0.36, 3.0), 0.03, 0.1)


@piece
def ChimneyPot(m, r):  # clay pot, bottom at the origin
    m.revolve([(0, 0), (0.8, 0), (0.8, 0.25), (0.62, 0.35), (0.52, 1.5), (0.7, 1.62), (0.7, 1.9), (0.5, 1.9), (0.45, 1.2), (0, 1.2)], sides=14)


# --- Lights and signs ------------------------------------------------------------


@piece
def Lantern(m, r):  # hangs from the origin, glass goes in the middle at y = -1.55
    m.pipe([(0, 0, 0), (0.12, -0.18, 0), (0, -0.36, 0), (-0.12, -0.18, 0), (0, 0, 0)], 0.035, 5)
    m.revolve([(0, -0.34), (0.16, -0.42), (0.2, -0.6), (0.62, -0.86), (0.72, -1.0), (0.62, -1.02), (0, -1.0)], sides=6)
    for k in range(6):
        a = (k + 0.5) / 6 * TAU
        m.beam((math.cos(a) * 0.52, -1.0, math.sin(a) * 0.52), (math.cos(a) * 0.4, -2.05, math.sin(a) * 0.4), 0.075, 0.075)
    for y, q in ((-1.35, 0.52), (-2.02, 0.44)):
        for k in range(6):
            a, b = (k + 0.5) / 6 * TAU, (k + 1.5) / 6 * TAU
            m.beam((math.cos(a) * q, y, math.sin(a) * q), (math.cos(b) * q, y, math.sin(b) * q), 0.05, 0.05)
    m.revolve([(0, -2.02), (0.5, -2.04), (0.46, -2.16), (0.2, -2.26), (0.1, -2.4), (0, -2.44)], sides=6)


@piece
def LanternGlass(m, r):  # the glowing part of a Lantern, same origin
    m.revolve([(0, -1.02), (0.46, -1.02), (0.35, -2.02), (0, -2.02)], sides=6)


@piece
def LampPost(m, r):  # cast iron street lamp. The arm points to -Z and a Lantern hangs at (0, 10.2, -2.3)
    m.revolve([(0, 0), (1.0, 0), (1.0, 0.35), (0.8, 0.5), (0.72, 1.0), (0.5, 1.25), (0.46, 2.3), (0.58, 2.42),
               (0.58, 2.6), (0.34, 2.8), (0.27, 6), (0.36, 6.1), (0.36, 6.28), (0.24, 6.4), (0.2, 11),
               (0.34, 11.1), (0.34, 11.25), (0.16, 11.45), (0.26, 11.75), (0.12, 12.0), (0, 12.25)], sides=12)
    for k in range(8):
        a = k / 8 * TAU
        m.box((math.cos(a) * 0.48, 1.8, math.sin(a) * 0.48), (0.1, 0.9, 0.1), 0, turn(y=-a))
    m.pipe([(0, 10.7, 0), (0, 10.7, -1.5), (0, 10.55, -2.2), (0, 10.2, -2.3)], 0.12, 8, 0.4, 4)
    curl = []
    for i in range(19):
        t = i / 18
        a = -math.pi / 2 + t * 4.4
        q = 0.75 * (1 - t * 0.72)
        curl.append((0, 9.85 + math.sin(a) * q, -0.95 - math.cos(a) * q))
    m.pipe([(0, 8.6, -0.1), (0, 8.85, -0.6)] + curl, 0.075, 6)


@piece
def SignBracket(m, r):  # wrought iron arm, 5 long to -Z, wall at z = 0
    m.box((0, -0.4, -0.05), (0.5, 2.4, 0.12), 0.04)
    m.pipe([(0, 0.3, 0), (0, 0.3, -5)], 0.1, 7)
    m.revolve([(0, -0.18), (0.16, -0.08), (0.16, 0.08), (0, 0.24)], (0, 0.3, -5.05), 8)
    curl = []
    for i in range(25):
        t = i / 24
        curl.append((0, -1.3 + t * 1.35 + math.sin(t * math.pi) * -0.25, -0.1 - t * 2.9))
    m.pipe(curl, 0.075, 6)
    spiral = [(0, -0.35 + math.sin(a) * (0.5 - a * 0.04), -0.75 - math.cos(a) * (0.5 - a * 0.04)) for a in [k * 0.5 for k in range(20)]]
    m.pipe(spiral, 0.055, 6)
    for z in (-1.6, -4.4):
        m.pipe([(0, 0.3, z), (0, -0.5, z)], 0.05, 6)


@piece
def SignFrame(m, r):  # a moulded frame 10 x 4 around a sign board, centered, facing -Z. Stretched
    for y in (-2, 2):
        timber(m, r, (-5.3, y, -0.1), (5.3, y, -0.1), 0.55, 0.42, Y, 0.02, 7)
    for x in (-5, 5):
        timber(m, r, (x, -2.2, -0.08), (x, 2.2, -0.08), 0.5, 0.42, X, 0.02, 5)


# --- Props -----------------------------------------------------------------------


@piece
def Barrel(m, r):  # staves, 2.5 wide and 3 tall, bottom at the origin
    staves = 14
    def radius(t):
        return 0.98 + 0.27 * math.sin(t * math.pi)
    for k in range(staves):
        a0, a1 = (k + 0.04) / staves * TAU, (k + 0.96) / staves * TAU
        lift, push = r.uniform(-0.03, 0.03), r.uniform(-0.015, 0.02)
        points = []
        for i in range(6):
            t = i / 5
            for q in (radius(t) + push, radius(t) - 0.12):
                for a in (a0, a1):
                    points.append((math.cos(a) * q, t * 3 + (lift if i == 5 else 0), math.sin(a) * q))
        faces = [(0, 1, 3, 2), (20, 22, 23, 21)]
        for i in range(5):
            b = i * 4
            faces += [(b, b + 4, b + 5, b + 1), (b + 2, b + 3, b + 7, b + 6), (b, b + 2, b + 6, b + 4), (b + 1, b + 5, b + 7, b + 3)]
        m.faces(points, faces, True)
    m.cyl((0, 2.62, 0), (0, 2.74, 0), 0.9, 16)


@piece
def BarrelHoops(m, r):  # iron bands for a Barrel, same origin
    for t in (0.08, 0.3, 0.7, 0.92):
        q = 0.98 + 0.27 * math.sin(t * math.pi) + 0.045
        y = t * 3
        m.revolve([(q - 0.12, y - 0.13), (q, y - 0.13), (q, y + 0.13), (q - 0.12, y + 0.13), (q - 0.12, y - 0.13)], sides=20)
        m.bolt((0, y, -q), -Z, 0.07, 0.06)


@piece
def WoodCrate(m, r):  # 2 x 2 x 2, bottom at the origin. Stretched
    for side in range(4):
        spin = turn(y=side * math.pi / 2)
        for i in range(4):
            m.box(spin @ Vector((0, 0.27 + i * 0.487, -0.92)), (1.84, 0.45, 0.08), 0.02, spin)
        for x in (-0.88, 0.88):
            m.box(spin @ Vector((x, 1, -0.98)), (0.24, 2, 0.1), 0.03, spin)
        m.box(spin @ Vector((0, 1, -0.99)), (2.05, 0.22, 0.08), 0.02, spin @ turn(z=math.atan2(1.6, 1.5)))
        for x in (-0.88, 0.88):
            for y in (0.3, 1.7):
                m.bolt(spin @ Vector((x, y, -1.03)), spin @ -Z, 0.05, 0.03)
    for i in range(4):
        m.box((-0.72 + i * 0.48, 1.93, 0), (0.45, 0.08, 1.95), 0.02)


@piece
def Trough(m, r):  # stone planter 8 long, 1.6 tall, 2.4 deep, bottom at the origin
    for z in (-0.95, 0.95):
        x = -4
        while x < 3.95:
            w = min(r.uniform(1.4, 2.3), 4 - x)
            if 4 - x - w < 0.8:
                w = 4 - x
            stone(m, r, (x + w / 2, 0.6, z), (w - 0.05, 1.2, 0.5), 0.04, 0.12)
            x += w
        stone(m, r, (0, 1.38, z), (8.3, 0.32, 0.72), 0.03, 0.1)
    for x in (-3.8, 3.8):
        stone(m, r, (x, 0.6, 0), (0.45, 1.2, 1.5), 0.04, 0.12)
        stone(m, r, (x, 1.38, 0), (0.7, 0.32, 1.3), 0.03, 0.1)
    m.box((0, 1.2, 0), (7.4, 0.2, 1.6))


def trough_spots(r, count):
    return [(r.uniform(-3.5, 3.5), r.uniform(-0.62, 0.62)) for _ in range(count)]


@piece
def TroughLeaves(m, r):  # greenery for a Trough, same origin
    for x, z in trough_spots(r, 70):
        top = r.uniform(1.6, 2.5)
        for _ in range(5):
            leaf(m, r, (x + r.uniform(-0.3, 0.3), top + r.uniform(-0.4, 0.15), z + r.uniform(-0.3, 0.3)),
                 (r.uniform(-1, 1), 0.8, r.uniform(-1, 1)), 0.62)
    for _ in range(84):
        side = r.choice((-1, 1))
        leaf(m, r, (r.uniform(-3.8, 3.8), 1.65 - r.random() ** 2 * 1.0, side * 1.35), (0, 0.4, side), 0.54)


@piece
def TroughBlooms(m, r):  # flowers for a Trough, same origin
    for x, z in trough_spots(r, 74):
        bloom(m, r, (x, r.uniform(2.35, 2.85), z), (r.uniform(-0.6, 0.6), 1, r.uniform(-0.8, 0.8)), r.uniform(0.4, 0.6))


@piece
def Ivy(m, r):  # climbs 8 tall and 5 wide at the bottom, wall at z = 0
    stems = [(-1.8, 5.2), (-0.6, 7.8), (0.7, 6.6), (1.9, 4.2)]
    for x0, high in stems:
        path, x = [], x0
        steps = int(high / 0.55)
        for i in range(steps + 1):
            path.append((x, i * high / steps, -0.06))
            x += r.uniform(-0.24, 0.24) - x * 0.03
        m.pipe(path, 0.05, 5)
        for px, py, _ in path:
            for _ in range(int(8 * (1.15 - py / (high + 1)))):
                reach = 0.95 * (1.1 - py / (high + 2))
                leaf(m, r, (px + r.gauss(0, reach * 0.6), max(0.1, py + r.uniform(-0.4, 0.5)), -0.14 - r.random() * 0.22),
                     (r.uniform(-0.5, 0.5), 0.45, -1), r.uniform(0.46, 0.72))


@piece
def FlowerStems(m, r):  # a clump of leaves and stems, 3 wide, on the ground
    for _ in range(60):
        a, q = r.uniform(0, TAU), math.sqrt(r.random()) * 1.4
        base = Vector((math.cos(a) * q * 0.7, 0, math.sin(a) * q * 0.7))
        tip = Vector((math.cos(a) * q * 1.25, r.uniform(0.7, 1.4), math.sin(a) * q * 1.25))
        side = (tip - base).cross(Y).normalized() * 0.1 if q > 0.05 else X * 0.1
        mid = base.lerp(tip, 0.55) + Y * 0.22
        points = [base - side, base + side, mid + side * 1.2, tip, mid - side * 1.2]
        m.faces(points + [p - Vector((0.02, 0.02, 0.02)) for p in points], [(0, 1, 2, 3, 4), (9, 8, 7, 6, 5)])
    for _ in range(60):
        a, q = r.uniform(0, TAU), math.sqrt(r.random()) * 1.3
        leaf(m, r, (math.cos(a) * q, r.uniform(0.15, 0.6), math.sin(a) * q), (math.cos(a), 1, math.sin(a)), 0.5)


@piece
def FlowerHeads(m, r):  # flowers for FlowerStems, same origin
    for i in range(15):
        a, q = i * 2.4, math.sqrt((i + 0.5) / 15) * 1.45
        bloom(m, r, (math.cos(a) * q, r.uniform(1.15, 1.65) - q * 0.15, math.sin(a) * q),
              (math.cos(a) * 0.6, 1, math.sin(a) * 0.6), r.uniform(0.46, 0.66), 6)


@piece
def Wheat(m, r):  # a patch of ripe wheat, 4 wide (X), 2 deep and 3 tall, on the ground
    for i in range(44):
        base = Vector(((i % 11 - 5) * 0.37 + r.uniform(-0.14, 0.14), -0.2, (i // 11 - 1.5) * 0.5 + r.uniform(-0.2, 0.2)))
        lean = Vector((r.uniform(-0.35, 0.35), 0, r.uniform(-0.35, 0.35)))
        neck = base + lean * 0.6 + Y * r.uniform(2.0, 2.6)
        tip = neck + lean * 0.7 + Y * 0.75
        a = r.uniform(0, TAU)
        side = Vector((math.cos(a), 0, math.sin(a)))
        other = side.cross(Y)
        stalk = [base - side * 0.05, base + side * 0.05, neck + side * 0.03, neck - side * 0.03]
        m.faces(stalk + [p + other * 0.02 for p in stalk], [(0, 1, 2, 3), (7, 6, 5, 4)])
        belly = neck.lerp(tip, 0.4)
        ring = [belly + side * 0.13, belly + other * 0.13, belly - side * 0.13, belly - other * 0.13]
        m.faces([neck, *ring, tip], [f for k in range(4) for f in ((0, 1 + k, 1 + (k + 1) % 4), (5, 1 + (k + 1) % 4, 1 + k))])
        leaf(m, r, base.lerp(neck, r.uniform(0.3, 0.7)), (side.x, 0.6, side.z), 0.6)


@piece
def Fence(m, r):  # 6 long along Z from the origin to -Z, one post at the origin, two split rails
    timber(m, r, (0, -0.4, 0), (0, 3.5, 0), 0.55, 0.6, X, 0.06, 5)
    m.revolve([(0, 3.72), (0.34, 3.5), (0, 3.48)], sides=6)
    for y in (1.15, 2.55):
        timber(m, r, (0, y + r.uniform(-0.08, 0.08), 0.35), (0.04, y + r.uniform(-0.08, 0.08), -6.35), 0.24, 0.46, Y, 0.06, 7)


@piece
def Bench(m, r):  # wooden seat and back, 6 wide, on the ground. The sitter faces -Z
    for i in range(4):
        m.box((0, 1.52, -0.8 + i * 0.5), (6, 0.18, 0.44), 0.05, turn(x=-0.04))
    for i in range(3):
        y = 2.2 + i * 0.56
        m.box((0, y, 1.02 + i * 0.12), (6, 0.46, 0.16), 0.05, turn(x=0.2))


@piece
def BenchIron(m, r):  # cast iron ends for a Bench, same origin
    for x in (-2.7, 2.7):
        m.pipe([(x, 0, -1.0), (x, 1.36, -0.85), (x, 1.36, 0.9), (x, 0, 1.2)], 0.12, 7, 0.35, 4)
        m.pipe([(x, 1.3, 0.85), (x, 3.7, 1.42)], 0.11, 7)
        m.pipe([(x, 1.4, -0.85), (x, 2.55, -0.9), (x, 2.6, 1.05)], 0.1, 7, 0.4, 4)
        m.pipe([(x, 0.3, -0.92), (x, 0.75, 0), (x, 0.3, 1.1)], 0.07, 6, 0.5, 5)


@piece
def CartBody(m, r):  # hand cart 4.4 wide, 6 long, handles to -Z, on the ground
    for i in range(5):
        m.box((-1.72 + i * 0.86, 2, 0), (0.82, 0.18, 6), 0.03)
    for x in (-1.5, 1.5):
        timber(m, r, (x, 1.75, 3), (x, 1.45, -6.8), 0.3, 0.36, Y, 0.03, 8)
        m.box((x, 0.85, -2.8), (0.24, 1.7, 0.24), 0.04)
    for side in (-1, 1):
        for y in (2.45, 3.05, 3.65):
            m.box((side * 2.2, y, 0), (0.14, 0.48, 6.1), 0.03, turn(z=-side * 0.14))
        for z in (-2.6, 0, 2.6):
            m.box((side * 2.36, 2.95, z), (0.16, 2.1, 0.32), 0.03, turn(z=-side * 0.14))
        for y in (2.45, 3.05, 3.65):
            m.box((0, y, side * 2.95), (4.5, 0.48, 0.14), 0.03)
    m.cyl((-2.7, 1.72, 0.6), (2.7, 1.72, 0.6), 0.14, 8)


@piece
def Wheel(m, r):  # spoked cart wheel, 3.4 across, turns around X, centered
    m.revolve([(1.42, -0.15), (1.7, -0.15), (1.7, 0.15), (1.42, 0.15), (1.42, -0.15)], sides=28, axis=X)
    m.cyl((-0.32, 0, 0), (0.32, 0, 0), 0.32, 12)
    m.cyl((-0.42, 0, 0), (0.42, 0, 0), 0.14, 8)
    for k in range(10):
        a = k / 10 * TAU
        d = Vector((0, math.cos(a), math.sin(a)))
        m.beam(d * 0.25, d * 1.48, 0.13, 0.17, X)


def cloth(m, width, points, sag=0.0, across=6, thick=0.06, scallop=0.0):
    """A strip of cloth. `points` are (y, z) from the top edge to the front edge."""
    top, bottom, n = [], [], len(points)
    for j, (y, z) in enumerate(points):
        for i in range(across + 1):
            u = i / across
            drop = sag * 4 * u * (1 - u) * math.sin(j / (n - 1) * math.pi)
            if scallop and j == n - 1:
                drop -= -scallop * math.sin(u * math.pi)
            top.append((-width / 2 + u * width, y - drop, z))
            bottom.append((-width / 2 + u * width, y - drop - thick, z + 0.02))
    w, offset = across + 1, len(top)
    faces = []
    for j in range(n - 1):
        for i in range(across):
            a, b, c, d = j * w + i, j * w + i + 1, (j + 1) * w + i + 1, (j + 1) * w + i
            faces += [(a, b, c, d), (d + offset, c + offset, b + offset, a + offset)]
        for i, flip in ((0, False), (across, True)):
            a, d = j * w + i, (j + 1) * w + i
            q = (a, d, d + offset, a + offset)
            faces.append(q[::-1] if flip else q)
    for i in range(across):
        a, b = (n - 1) * w + i, (n - 1) * w + i + 1
        faces.append((a, b, b + offset, a + offset))
        faces.append((i + 1, i, i + offset, i + 1 + offset))
    m.faces(top + bottom, faces, True)


@piece
def AwningStripe(m, r):  # 2.6 wide, from the wall at the origin out to -Z and down, with a scalloped edge
    cloth(m, 2.6, [(0, 0), (-0.32, -0.9), (-0.68, -1.8), (-0.98, -2.7), (-1.18, -3.5), (-1.32, -3.68), (-1.9, -3.74)],
          0.1, 8, 0.07, 0.32)


@piece
def StallStripe(m, r):  # one side of a market stall roof, 2.5 wide, ridge at the origin, falls to -Z
    cloth(m, 2.5, [(0, 0), (-0.55, -0.9), (-0.98, -1.8), (-1.3, -2.7), (-1.52, -3.5), (-1.68, -3.66), (-2.3, -3.72)],
          0.12, 8, 0.07, 0.32)


@piece
def StallFrame(m, r):  # posts, counter and shelf for a stall 9 wide, customers at -Z, on the ground
    for x in (-4.2, 4.2):
        for z in (-2.4, 2.4):
            timber(m, r, (x, 0, z), (x, 8.2, z), 0.42, 0.42, X, 0.03, 6)
        timber(m, r, (x, 8.1, -2.8), (x, 8.1, 2.8), 0.32, 0.36, Y, 0.02, 4)
        timber(m, r, (x, 8, 0), (x, 9.6, 0), 0.3, 0.3, X, 0.02, 3)
        timber(m, r, (x, 6.6, -2.3), (x, 8, -1.1), 0.22, 0.26, Y, 0.02, 3)
        timber(m, r, (x - math.copysign(0.1, x), 6.7, -2.4), (x - math.copysign(1.4, x), 8, -2.4), 0.22, 0.26, Y, 0.02, 3)
    timber(m, r, (-4.7, 9.6, 0), (4.7, 9.6, 0), 0.3, 0.34, Y, 0.02, 6)
    for z in (-2.5, 2.5):
        timber(m, r, (-4.6, 8.1, z), (4.6, 8.1, z), 0.28, 0.32, Y, 0.02, 6)
    for i in range(5):
        m.box((0, 3.1, -2.25 + i * 0.86), (9.2, 0.2, 0.82), 0.04)
    for i in range(12):
        m.box((-4.1 + i * 0.745, 1.65, -2.28), (0.7, 2.7, 0.14), 0.03)
    m.box((0, 2.86, -2.5), (9.4, 0.36, 0.2), 0.05)


@piece
def Tray(m, r):  # shallow wooden box 2.5 x 3, goods sit in it at y = 0.3
    m.box((0, 0.06, 0), (2.4, 0.1, 2.9))
    for z in (-1.45, 1.45):
        m.box((0, 0.3, z), (2.5, 0.52, 0.12), 0.03)
    for x in (-1.2, 1.2):
        m.box((x, 0.3, 0), (0.12, 0.52, 2.9), 0.03)


@piece
def FruitHeap(m, r):  # round fruit piled in a Tray, same origin
    for layer, (nx, nz, y) in enumerate(((4, 5, 0.42), (3, 4, 0.8), (2, 2, 1.14))):
        for i in range(nx):
            for j in range(nz):
                q = r.uniform(0.25, 0.31)
                at = ((i - (nx - 1) / 2) * 0.55 + r.uniform(-0.04, 0.04), y, (j - (nz - 1) / 2) * 0.55 + r.uniform(-0.04, 0.04))
                m.revolve([(0, -q * 0.9), (q * 0.7, -q * 0.7), (q, 0), (q * 0.75, q * 0.72), (q * 0.3, q * 0.92), (0, q * 0.72)], at, 8)


@piece
def BreadHeap(m, r):  # loaves in a Tray, same origin
    for row in range(3):
        for i in range(4 if row < 2 else 3):
            x, z = (i - 1.5) * 0.56 if row < 2 else (i - 1) * 0.56, (row - 0.5) * 1.3 if row < 2 else 0
            y = 0.42 if row < 2 else 0.86
            fresh(m)
            m.revolve([(0, -0.62), (0.2, -0.54), (0.27, -0.25), (0.28, 0.25), (0.2, 0.54), (0, 0.62)], (x, y, z), 9, Z)
            for v in fresh(m):
                if v.co.y < y - 0.12:
                    v.co.y = y - 0.12
            for k in range(3):
                m.box((x, y + 0.26, z - 0.28 + k * 0.28), (0.3, 0.05, 0.06), 0, turn(y=0.5))


@piece
def Basket(m, r):  # woven, 2.3 wide and 1.7 tall, on the ground
    posts = 16
    def q(t):
        return 0.8 + 0.32 * t ** 0.8
    for row in range(9):
        t = row / 8
        ring = []
        for k in range(posts * 2 + 1):
            wave = 0.05 * (1 if (k + row) % 2 == 0 else -1)
            a = k / (posts * 2) * TAU
            ring.append((math.cos(a) * (q(t) + wave), 0.12 + t * 1.4, math.sin(a) * (q(t) + wave)))
        m.pipe(ring, 0.095, 5)
    rim = [(math.cos(a) * 1.15, 1.64, math.sin(a) * 1.15) for a in [k / 24 * TAU for k in range(25)]]
    m.pipe(rim, 0.13, 6)
    m.cyl((0, 0.05, 0), (0, 0.2, 0), 0.8, 14)


@piece
def Pumpkin(m, r):  # 1.6 wide, centered
    segs, rings = 24, 8
    points = []
    for j in range(rings + 1):
        v = j / rings * math.pi
        for k in range(segs):
            a = k / segs * TAU
            q = math.sin(v) * (0.8 - 0.09 * abs(math.cos(a * 4)) ** 3)
            points.append((math.cos(a) * q, math.cos(v) * 0.58 - (0.14 if j == 0 else 0), math.sin(a) * q))
    m.faces(points, [(j * segs + k, (j + 1) * segs + k, (j + 1) * segs + (k + 1) % segs, j * segs + (k + 1) % segs)
                     for j in range(rings) for k in range(segs)], True)
    kit.bmesh.ops.remove_doubles(m.bm, verts=m.bm.verts[:], dist=0.001)
    m.pipe([(0, 0.35, 0), (0.03, 0.65, 0), (0.16, 0.85, 0.05)], 0.1, 6)


@piece
def Cabbage(m, r):  # 1.6 wide, centered
    m.revolve([(0, -0.5), (0.4, -0.38), (0.52, 0), (0.38, 0.38), (0, 0.5)], sides=10)
    for ring, (count, out, tip) in enumerate(((6, 0.5, 0.5), (8, 0.62, 0.3), (9, 0.78, 0.05))):
        for k in range(count):
            a = (k + ring * 0.5) / count * TAU + r.uniform(-0.1, 0.1)
            d, s = Vector((math.cos(a), 0, math.sin(a))), Vector((-math.sin(a), 0, math.cos(a)))
            w = 0.36
            pts = [d * 0.2 - Y * 0.45, d * out * 0.85 + s * w - Y * 0.15, d * out + s * w * 0.8 + Y * tip * 0.6,
                   d * (out + 0.08) + Y * tip, d * out - s * w * 0.8 + Y * tip * 0.6, d * out * 0.85 - s * w - Y * 0.15]
            m.faces(pts + [p - d * 0.04 for p in pts], [(0, 1, 2, 3, 4, 5), (11, 10, 9, 8, 7, 6)])


@piece
def HayBale(m, r):  # 4.2 x 3 x 3, centered, tied twice
    stone(m, r, (0, 0, 0), (4.1, 2.9, 2.9), 0.08, 0.3)
    for _ in range(420):
        axis, side = r.randrange(3), r.choice((-1, 1))
        half = [2.05, 1.45, 1.45]
        p = [r.uniform(-h, h) * 0.94 for h in half]
        p[axis] = side * (half[axis] + 0.02)
        d = Vector([r.uniform(-1, 1) if i != axis else r.uniform(-0.25, 0.25) for i in range(3)]).normalized()
        m.beam(p, Vector(p) + d * r.uniform(0.4, 0.9), 0.05, 0.05)
    for x in (-0.95, 0.95):
        for s in (-1, 1):
            m.box((x, s * 1.5, 0), (0.09, 0.07, 3.05))
            m.box((x, 0, s * 1.5), (0.09, 3.05, 0.07))


@piece
def Firewood(m, r):  # split logs stacked 6 long (X), 3 tall, 2.4 deep, wall at z = 0
    y, row = 0.32, 0
    while y < 3:
        x = -2.75 + (row % 2) * 0.32
        while x < 2.8:
            q = r.uniform(0.26, 0.34)
            sides = r.choice((6, 7, 8))
            z0 = -2.3 + r.uniform(-0.15, 0.15)
            m.cyl((x, y, z0), (x, y, -0.1), q, sides)
            x += q * 2 + 0.03
        y += 0.52
        row += 1


@piece
def LogSeat(m, r):  # a log 6 long along X, 1.7 thick, lying on the ground
    rings = []
    for i in range(9):
        x = -3 + i * 0.75
        rings.append([(x, 0.85 + math.sin(a) * q, math.cos(a) * q) for a, q in
                      [(k / 14 * TAU, 0.86 + 0.07 * noise.noise(Vector((x * 0.4, k * 0.9, 3)))) for k in range(14)]])
    points = [p for ring in rings for p in ring]
    faces = [(j * 14 + k, j * 14 + (k + 1) % 14, (j + 1) * 14 + (k + 1) % 14, (j + 1) * 14 + k) for j in range(8) for k in range(14)]
    m.faces(points, faces + [tuple(range(14)), tuple(range(112, 126))], True)
    m.cyl((1.1, 1.2, -0.5), (1.3, 1.9, -1.1), 0.22, 7, 0.17)


@piece
def Sack(m, r):  # a full sack 2 wide and 2.6 tall, bottom at the origin
    fresh(m)
    m.revolve([(0, 0.02), (0.7, 0.04), (1.0, 0.5), (1.02, 1.1), (0.86, 1.65), (0.42, 2.0), (0.26, 2.12),
               (0.42, 2.36), (0.55, 2.6), (0.3, 2.5), (0, 2.3)], sides=16)
    for v in fresh(m):
        q = 1 + 0.12 * noise.noise(v.co * 1.6 + Vector((9, 2, 4)))
        v.co.x, v.co.z = v.co.x * q, v.co.z * q * 0.9
    rope = [(math.cos(a) * 0.3, 2.12, math.sin(a) * 0.28) for a in [k / 12 * TAU for k in range(13)]]
    m.pipe(rope, 0.06, 5)


# --- Stonework -------------------------------------------------------------------


@piece
def FountainRim(m, r):  # the wall around the pool, 40 across, on the ground
    count = 32
    for k in range(count):
        a = (k + 0.5) / count * TAU
        rot = turn(y=-a)
        d = Vector((math.cos(a), 0, math.sin(a)))
        stone(m, r, d * 18.5 + Y * 0.95, (1.5, 1.9, 3.55), 0.05, 0.14, rot)
        stone(m, r, d * 18.5 + Y * 2.12, (2.3, 0.5, 3.68), 0.03, 0.16, rot)


@piece
def FountainBowl(m, r):  # a carved bowl on a stem, 4 across and 3.6 tall, on the ground
    m.revolve([(0, 0), (1.3, 0), (1.3, 0.3), (0.95, 0.5), (0.5, 0.9), (0.42, 1.6), (0.62, 1.85), (0.62, 2.0), (0.5, 2.1),
               (1.2, 2.45), (1.85, 3.0), (2.0, 3.45), (2.05, 3.6), (1.85, 3.6), (1.7, 3.3), (0, 3.1)], sides=24)


@piece
def Pedestal(m, r):  # moulded stone block for the monument, 12 wide and 6 tall, bottom at the origin
    def square(profile):
        points = [(x * half, y, z * half) for half, y in profile for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        n = len(profile)
        m.faces(points, [(j * 4 + k, j * 4 + (k + 1) % 4, j * 4 + 4 + (k + 1) % 4, j * 4 + 4 + k) for j in range(n - 1) for k in range(4)]
                + [(3, 2, 1, 0), tuple(range(n * 4 - 4, n * 4))], True)
    square([(7.1, 0), (7.1, 0.6), (6.7, 0.75), (6.7, 1.0), (6.2, 1.25), (6, 1.3), (6, 4.8), (6.25, 4.9), (6.5, 5.2),
            (6.9, 5.35), (6.9, 5.8), (6.6, 6)])
    for x in (-1, 1):
        for z in (-1, 1):
            m.box((x * 5.7, 3.05, z * 5.7), (0.9, 3.5, 0.9), 0.12)


@piece
def Meteor(m, r):  # the village's own meteor, 12 across, centered, with craters
    seed = Vector((3, 7, 1))
    kit.bmesh.ops.create_icosphere(m.bm, subdivisions=5, radius=1)
    pits = [(Vector([r.uniform(-1, 1) for _ in range(3)]).normalized(), r.uniform(0.18, 0.42)) for _ in range(17)]
    for v in m.bm.verts:
        d = v.co.normalized()
        q = 1 + 0.3 * noise.noise(d * 1.1 + seed) + 0.1 * noise.noise(d * 3.1 + seed) + 0.04 * noise.noise(d * 8 + seed)
        for pit, wide in pits:
            t = (d - pit).length / wide
            if t < 1:
                q -= wide * 0.4 * (1 - t * t)
            elif t < 1.35:
                q += wide * 0.1 * math.sin((t - 1) / 0.35 * math.pi)
        v.co = d * q * Vector((6, 5.6, 6)).length / 1.732


@piece
def MeteorShard(m, r):  # a crystal 1 wide and 3 long, pointing to -Z, base at the origin
    shape = [(math.cos(k / 6 * TAU) * 0.5, math.sin(k / 6 * TAU) * 0.42) for k in range(6)]
    points = [(x, y, 0) for x, y in shape] + [(x * 0.86, y * 0.86, -2.1) for x, y in shape] + [(0.08, 0.05, -3)]
    m.faces(points, [tuple(range(6))] + [(k, (k + 1) % 6, 6 + (k + 1) % 6, 6 + k) for k in range(6)]
            + [(6 + k, 6 + (k + 1) % 6, 12) for k in range(6)], True)


@piece
def PavingRing(m, r):  # a 15 degree slice of the square's cobbles, 20 to 52 from the middle, around -Z
    rows, inner, outer = 20, 20.2, 52
    step = (outer - inner) / rows
    half = math.radians(7.5)
    for row in range(rows):
        q0, q1 = inner + row * step, inner + (row + 1) * step
        mid = (q0 + q1) / 2
        count = max(2, round(mid * half * 2 / 2.1))
        cuts = [0.0] + [(k + r.uniform(-0.16, 0.16)) / count for k in range(1, count)] + [1.0]
        for t0, t1 in zip(cuts, cuts[1:]):
            g = 0.075 / mid
            a0, a1 = -half + t0 * 2 * half + g, -half + t1 * 2 * half - g
            lift = r.uniform(-0.05, 0.06)
            def at(q, a, y):
                return (math.sin(a) * q, y, -math.cos(a) * q)
            e, ea = 0.17, 0.17 / mid
            low = [at(q0 + 0.07, a0, 0), at(q0 + 0.07, a1, 0), at(q1 - 0.07, a1, 0), at(q1 - 0.07, a0, 0)]
            high = [at(q0 + 0.07 + e, a0 + ea, 0.34 + lift), at(q0 + 0.07 + e, a1 - ea, 0.34 + lift),
                    at(q1 - 0.07 - e, a1 - ea, 0.34 + lift), at(q1 - 0.07 - e, a0 + ea, 0.34 + lift)]
            m.faces(low + high, [(4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])
            m.bm.faces.ensure_lookup_table()
    m.bm.normal_update()
    for face in m.bm.faces:
        if face.normal.y < 0:
            face.normal_flip()


def road_stones(m, r, width, length):
    """Cobbles laid across a road that runs along Z, with ragged edges."""
    z = -length / 2
    row = 0
    rows = round(length / 1.5)
    deep = length / rows
    for row in range(rows):
        z0 = -length / 2 + row * deep
        x = -width / 2 + r.uniform(-0.5, 0.35)
        end = width / 2 + r.uniform(-0.35, 0.5)
        while x < end - 0.3:
            w = min(r.uniform(1.2, 2.2), end - x)
            if end - x - w < 0.8:
                w = end - x
            lift, e, g = r.uniform(-0.05, 0.06), 0.17, 0.07
            low = [(x + g, 0, z0 + g), (x + w - g, 0, z0 + g), (x + w - g, 0, z0 + deep - g), (x + g, 0, z0 + deep - g)]
            jig = [r.uniform(0, 0.08) for _ in range(4)]
            high = [(x + g + e + jig[0], 0.34 + lift, z0 + g + e), (x + w - g - e - jig[1], 0.34 + lift, z0 + g + e + jig[2]),
                    (x + w - g - e, 0.34 + lift, z0 + deep - g - e - jig[3]), (x + g + e, 0.34 + lift, z0 + deep - g - e)]
            m.faces(low + high, [(7, 6, 5, 4), (4, 5, 1, 0), (5, 6, 2, 1), (6, 7, 3, 2), (7, 4, 0, 3)])
            x += w


@piece
def RoadStones(m, r):  # 14 wide (X) and 12 long (Z), bottom at the origin
    road_stones(m, r, 14, 12)


@piece
def RoadStonesB(m, r):  # the same with other stones
    road_stones(m, r, 14, 12)


@piece
def EdgeStones(m, r):  # rough stones along the side of a road, 12 long (Z)
    z = -6.0
    while z < 5.9:
        d = min(r.uniform(0.9, 1.9), 6 - z)
        if 6 - z - d < 0.6:
            d = 6 - z
        boulder(m, r, (r.uniform(-0.12, 0.12), 0.08, z + d / 2), (r.uniform(0.42, 0.6), r.uniform(0.38, 0.6), d * 0.53), 2, 0.15)
        z += d


# --- Landmarks -------------------------------------------------------------------


@piece
def MillSail(m, r):  # one windmill arm with its lattice, 15 tall from the hub at the origin, facing -Z
    timber(m, r, (0, 0, 0), (0, 15, 0), 0.6, 0.5, X, 0.03, 8)
    for i in range(11):
        y = 3.4 + i * 1.12
        m.box((1.75, y, -0.16 - 0.1), (3.9, 0.16, 0.16), 0.03, turn(y=0.16))
    for x in (1.3, 2.5, 3.6):
        m.box((x, 9, -0.2 - x * 0.12 + 0.24), (0.16, 11.6, 0.16), 0.03)


@piece
def MillCloth(m, r):  # the sail cloth on a MillSail, same origin
    n, k = 14, 5
    points = []
    for j in range(n + 1):
        for i in range(k + 1):
            u, v = i / k, j / n
            belly = 0.3 * math.sin(v * n / 2 * math.pi) ** 2 * math.sin(u * math.pi)
            points.append((0.35 + u * 3.2, 3.5 + v * 11, -0.02 + -u * 0.46 - belly * 0.5 + 0.32))
    w = k + 1
    front = [(j * w + i, j * w + i + 1, (j + 1) * w + i + 1, (j + 1) * w + i) for j in range(n) for i in range(k)]
    offset = len(points)
    back = [tuple(offset + q for q in reversed(f)) for f in front]
    m.faces(points + [(x, y, z + 0.06) for x, y, z in points], front + back)


@piece
def SpireTiles(m, r):  # one side of a four-sided spire: 18 wide at the bottom, 14 tall, leaning back to +Z
    rows = 13
    for row in range(rows):
        t0, t1 = row / rows, (row + 1) / rows
        half = 9 * (1 - t0) + 0.15
        count = max(1, round(half * 2 / 1.5))
        shift = 0.5 if row % 2 else 0
        for i in range(-1 if shift else 0, count):
            step = half * 2 / count
            x0, x1 = max(-half, -half + (i + shift) * step) + 0.03, min(half, -half + (i + 1 + shift) * step) - 0.03
            if x1 - x0 < 0.2:
                continue
            tilt = r.uniform(-0.04, 0.05)
            y0, y1 = 14 * t0 - 0.06 + r.uniform(-0.06, 0.06), 14 * t1 + 0.1
            z0, z1 = 9 * t0 - 0.34 - tilt, 9 * t1 - 0.08
            shrink = min(0.0 + (y1 - y0) / 14 * 9, half)
            lim = 9 * (1 - t1) + 0.12
            xa, xb = max(x0, -lim), min(x1, lim)
            if xb < xa:
                xa = xb = (xa + xb) / 2
            points = [(x0, y0, z0), (x1, y0, z0), (xb, y1, z1), (xa, y1, z1), (x0, y0, z0 + 0.22), (x1, y0, z0 + 0.22)]
            m.faces(points, [(0, 3, 2, 1), (0, 1, 5, 4)])


@piece
def ConeTiles(m, r):  # round tiled cap for the windmill, 15 across and 9 tall, bottom at the origin
    rows = 10
    def q(t):
        return 7.5 * (1 - t) ** 0.86 + 0.2
    for row in range(rows):
        t0, t1 = row / rows, (row + 1) / rows
        count = max(7, round(q(t0) * TAU / 1.7))
        for k in range(count):
            a0, a1 = (k + 0.5 * (row % 2) + 0.03) / count * TAU, (k + 0.5 * (row % 2) + 0.97) / count * TAU
            out = 0.26 + r.uniform(-0.04, 0.05)
            y0, y1 = 9 * t0 - 0.06 + r.uniform(-0.06, 0.05), 9 * t1 + 0.1
            low, high = q(t0) + out, q(t1) + 0.06
            points = [(math.cos(a0) * low, y0, math.sin(a0) * low), (math.cos(a1) * low, y0, math.sin(a1) * low),
                      (math.cos(a1) * high, y1, math.sin(a1) * high), (math.cos(a0) * high, y1, math.sin(a0) * high),
                      (math.cos(a0) * (low - 0.24), y0, math.sin(a0) * (low - 0.24)), (math.cos(a1) * (low - 0.24), y0, math.sin(a1) * (low - 0.24))]
            m.faces(points, [(0, 3, 2, 1), (0, 1, 5, 4)])


@piece
def TowerStones(m, r):  # a ring of round tower wall 17 across and 5 tall, bottom at the origin. Stretched
    for row in range(5):
        count = 26
        shift = r.random()
        for k in range(count):
            a = (k + shift) / count * TAU
            d = Vector((math.cos(a), 0, math.sin(a)))
            stone(m, r, d * (8.3 + r.uniform(0, 0.12)) + Y * (0.5 + row), (0.7, 0.94, 17 * math.pi / count - 0.07), 0.05, 0.14, turn(y=-a))


@piece
def Bell(m, r):  # 4.4 across and 4 tall, hangs from the origin
    m.revolve([(0, 0), (0.3, 0), (0.35, -0.35), (0.95, -0.5), (1.2, -0.9), (1.3, -1.9), (1.55, -2.8), (2.05, -3.5), (2.2, -3.75),
               (2.1, -3.95), (1.9, -3.8), (1.2, -2.6), (0, -1.2)], sides=28)
    for y, q in ((-1.0, 1.24), (-2.9, 1.6)):
        m.pipe([(math.cos(a) * q, y, math.sin(a) * q) for a in [k / 28 * TAU for k in range(29)]], 0.06, 5)
    m.revolve([(0, -3.4), (0.4, -3.7), (0.4, -4.1), (0, -4.35)], sides=10)


@piece
def ClockRim(m, r):  # moulded ring 7.4 across facing -Z, wall at z = 0
    m.revolve([(3.1, 0), (3.1, 0.2), (3.3, 0.42), (3.55, 0.5), (3.75, 0.3), (3.75, 0)], sides=40, axis=-Z)
    for h in range(12):
        a = h / 12 * TAU
        long = 0.75 if h % 3 == 0 else 0.42
        m.box((math.sin(a) * (2.95 - long / 2), math.cos(a) * (2.95 - long / 2), -0.34), (0.2 if h % 3 == 0 else 0.13, long, 0.1), 0, turn(z=-a))


# --- Animals ---------------------------------------------------------------------


@piece
def SheepWool(m, r):  # facing -Z, on the ground
    blobs = [((0, 2.35, 0.1), 1.2), ((0, 2.45, 1.0), 1.05), ((0, 2.5, -0.8), 1.0), ((0, 3.2, -1.7), 0.55)]
    for center, rad in blobs:
        kit.bmesh.ops.create_icosphere(m.bm, subdivisions=2, radius=rad * 0.95, matrix=Matrix.Translation(center))
    for center, rad in blobs:
        for k in range(int(26 * rad * rad)):
            y = 1 - 2 * (k + 0.5) / int(26 * rad * rad)
            a = k * 2.39996
            q = math.sqrt(1 - y * y)
            d = Vector((q * math.cos(a), y, q * math.sin(a)))
            p = Vector(center) + d * rad * 0.94
            if any((p - Vector(c)).length < w * 0.85 for c, w in blobs):
                continue
            kit.bmesh.ops.create_icosphere(m.bm, subdivisions=2, radius=rad * r.uniform(0.3, 0.4), matrix=Matrix.Translation(p))


@piece
def SheepSkin(m, r):  # face, ears and legs for SheepWool, same origin
    m.revolve([(0, -0.75), (0.24, -0.7), (0.36, -0.4), (0.44, 0.1), (0.4, 0.5), (0, 0.6)], (0, 2.95, -2.35), 10, Vector((0, 0.45, 1)).normalized())
    for s in (-1, 1):
        m.revolve([(0, -0.45), (0.15, -0.2), (0.17, 0.1), (0, 0.45)], (s * 0.72, 3.15, -1.95), 7, Vector((s, -0.35, 0.1)).normalized())
        for z in (-0.95, 1.05):
            m.pipe([(s * 0.55, 1.9, z), (s * 0.55, 1.0, z + 0.06), (s * 0.55, 0.12, z)], 0.17, 8)
            m.cyl((s * 0.55, 0, z - 0.04), (s * 0.55, 0.24, z - 0.02), 0.24, 8, 0.19)


@piece
def Duck(m, r):  # facing -Z, floats with the water at y = 0
    profile = [(0, -1.0), (0.3, -0.88), (0.52, -0.4), (0.56, 0.1), (0.42, 0.6), (0.2, 0.95), (0, 1.2)]
    fresh(m)
    m.revolve(profile, (0, 0.25, 0), 14, Z)
    for v in fresh(m):
        v.co.y = 0.25 + (v.co.y - 0.25) * 0.8 + max(0, v.co.z - 0.3) * 0.45
    m.pipe([(0, 0.35, -0.62), (0, 0.8, -0.85), (0, 1.15, -0.82)], 0.21, 10)
    m.revolve([(0, -0.34), (0.24, -0.22), (0.31, 0), (0.24, 0.24), (0, 0.33)], (0, 1.22, -0.92), 12, Z)
    for s in (-1, 1):
        m.revolve([(0, -0.62), (0.16, -0.4), (0.3, 0), (0.2, 0.45), (0, 0.9)], (s * 0.42, 0.42, 0.1), 8, Vector((0, 0.12, 1)).normalized())


@piece
def DuckBill(m, r):  # same origin as Duck
    m.box((0, 1.14, -1.32), (0.3, 0.1, 0.42), 0.04, turn(x=0.1))
    m.box((0, 1.05, -1.28), (0.24, 0.07, 0.34), 0.03, turn(x=0.1))


# --- The meteor in the square --------------------------------------------------------

PITS_SEED = Vector((3, 7, 1))


def meteor_pits():
    r = random.Random("Meteor")
    return [(Vector([r.uniform(-1, 1) for _ in range(3)]).normalized(), r.uniform(0.18, 0.42)) for _ in range(17)]


def meteor_surface(d, pits, fine=True):
    """How far the monument's rock reaches in direction d."""
    seed = PITS_SEED
    q = 1 + 0.3 * noise.noise(d * 1.1 + seed) + 0.1 * noise.noise(d * 3.1 + seed)
    if fine:
        q += 0.05 * noise.noise(d * 8 + seed) + 0.022 * noise.noise(d * 19 + seed)
        q += 0.035 * abs(noise.noise(d * 5 + seed * 2))
    for pit, wide in pits:
        t = (d - pit).length / wide
        if t < 1:
            q -= wide * 0.42 * (1 - t * t)
        elif t < 1.35:
            q += wide * 0.13 * math.sin((t - 1) / 0.35 * math.pi)
    return q * 5.87


def meteor_half(m, sign):
    # Two halves, so each can have a fine surface and stay under the triangle limit.
    pits = meteor_pits()
    kit.bmesh.ops.create_icosphere(m.bm, subdivisions=6, radius=1)
    gone = [f for f in m.bm.faces if f.calc_center_median().y * sign <= 0]
    kit.bmesh.ops.delete(m.bm, geom=gone, context="FACES")
    for v in m.bm.verts:
        d = v.co.normalized()
        v.co = d * meteor_surface(d, pits)


@piece
def MeteorTop(m, r):  # upper half of the big meteor, 12 across, middle of the rock at the origin
    meteor_half(m, 1)


@piece
def MeteorBottom(m, r):  # lower half, same origin
    meteor_half(m, -1)


@piece
def MeteorCracks(m, r):  # glowing cracks that run over MeteorTop and MeteorBottom, same origin
    pits = meteor_pits()

    def crack(d, heading, length, width, branches):
        points, widths = [], []
        steps = int(length / 0.055)
        for i in range(steps + 1):
            points.append(d * (meteor_surface(d, pits) + 0.02))
            widths.append(width * (1 - i / steps) ** 0.7 * r.uniform(0.7, 1.25) + 0.015)
            heading = (heading - d * heading.dot(d)).normalized()
            heading.rotate(Matrix.Rotation(r.uniform(-0.65, 0.65), 3, d))
            if branches and i > 2 and r.random() < 0.16:
                side = heading.copy()
                side.rotate(Matrix.Rotation(r.choice((-1, 1)) * r.uniform(0.6, 1.1), 3, d))
                crack(d.copy(), side, length * 0.4, width * 0.6, branches - 1)
            d = (d + heading * 0.055).normalized()
        rings = []
        for i, p in enumerate(points):
            ahead = (points[min(i + 1, steps)] - points[max(i - 1, 0)]).normalized()
            up = p.normalized()
            side = ahead.cross(up).normalized()
            rings.append([m.bm.verts.new(p + side * widths[i]), m.bm.verts.new(p + up * 0.05), m.bm.verts.new(p - side * widths[i]), m.bm.verts.new(p - up * 0.12)])
        made = [m.bm.faces.new(rings[0]), m.bm.faces.new(list(reversed(rings[-1])))]
        for a, b in zip(rings, rings[1:]):
            for k in range(4):
                made.append(m.bm.faces.new((a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k])))
        m.outward(made)

    for i in range(15):
        y = 1 - (i + 0.5) / 7.5
        a = i * 2.4
        flat = math.sqrt(1 - y * y)
        d = Vector((math.cos(a) * flat, y, math.sin(a) * flat))
        crack(d, d.orthogonal(), r.uniform(0.8, 1.5), 0.13, 2)


def crystal(m, base, out, radius, length, sides=6):
    out = Vector(out).normalized()
    side = out.orthogonal().normalized()
    other = out.cross(side)
    ring = lambda q, h: [Vector(base) + out * h + (side * math.cos(k / sides * TAU) + other * math.sin(k / sides * TAU)) * q for k in range(sides)]
    points = ring(radius * 0.8, 0) + ring(radius, length * 0.55) + ring(radius * 0.7, length * 0.8) + [Vector(base) + out * length]
    n = sides
    m.faces(points, [tuple(range(n))]
            + [(j * n + k, j * n + (k + 1) % n, j * n + n + (k + 1) % n, j * n + n + k) for j in range(2) for k in range(n)]
            + [(2 * n + k, 2 * n + (k + 1) % n, 3 * n) for k in range(n)], True)


@piece
def MeteorCrystals(m, r):  # crystal clusters growing out of the pits, same origin as MeteorTop
    pits = meteor_pits()
    for pit, wide in pits[:12]:
        for i in range(r.randint(5, 8)):
            lean = Vector([r.uniform(-1, 1) for _ in range(3)])
            lean -= pit * lean.dot(pit)
            d = (pit + lean * wide * 0.45).normalized()
            size = r.uniform(0.6, 1.25) * wide * 4.6 * (1.25 if i == 0 else 0.8)
            crystal(m, d * (meteor_surface(d, pits) - 0.3), pit + lean * 0.55, size * 0.17, size + 0.3)


@piece
def MeteorDebris(m, r):  # broken rock floating in a ring around the meteor, 10 from the middle
    for i in range(22):
        a = i / 22 * TAU + r.uniform(-0.1, 0.1)
        far = r.uniform(8.8, 10.6)
        size = r.uniform(0.25, 0.95) if i % 4 else r.uniform(0.9, 1.3)
        boulder(m, r, (math.cos(a) * far, r.uniform(-0.8, 0.8), math.sin(a) * far),
                [size * r.uniform(0.7, 1.1) for _ in range(3)], 2, 0.3)


@piece
def MeteorRing(m, r):  # bronze ring around the meteor, 21 across and flat, with stars on it
    sides = 72
    shape = [(-0.22, -0.4), (0.22, -0.4), (0.22, -0.28), (0.1, -0.22), (0.1, 0.22), (0.22, 0.28), (0.22, 0.4), (-0.22, 0.4)]
    points = [Vector((math.cos(k / sides * TAU) * (10.5 + u), v, math.sin(k / sides * TAU) * (10.5 + u))) for k in range(sides) for u, v in shape]
    n = len(shape)
    m.faces(points, [(k * n + j, k * n + (j + 1) % n, (k + 1) % sides * n + (j + 1) % n, (k + 1) % sides * n + j)
                     for k in range(sides) for j in range(n)], True)
    for i in range(24):
        a = i / 24 * TAU
        out = Vector((math.cos(a), 0, math.sin(a)))
        if i % 3:
            m.bolt(out * 10.6, out, 0.12, 0.12)
            continue
        along = Vector((-math.sin(a), 0, math.cos(a)))
        tips = [out * 10.72 + (along * math.cos(k / 8 * TAU) + Y * math.sin(k / 8 * TAU)) * (0.85 if k % 2 == 0 else 0.3) for k in range(8)]
        m.faces(tips + [out * 11.02, out * 10.5], [f for k in range(8) for f in ((k, (k + 1) % 8, 8), ((k + 1) % 8, k, 9))], True)


@piece
def MonumentClaw(m, r):  # iron claw that holds the meteor: foot at the origin, curls up and in to -Z
    path = [((0, 0, 0), 1.5, 1.3), ((0, 1.0, 0.55), 1.05, 1.2), ((0, 2.6, 0.95), 0.9, 1.1), ((0, 4.3, 0.85), 0.8, 0.95),
            ((0, 5.8, 0.3), 0.66, 0.8), ((0, 7.0, -0.5), 0.5, 0.6), ((0, 7.9, -1.5), 0.14, 0.16)]
    rings = []
    for i, (p, w, h) in enumerate(path):
        p = Vector(p)
        ahead = (Vector(path[min(i + 1, len(path) - 1)][0]) - Vector(path[max(i - 1, 0)][0])).normalized()
        up = X.cross(ahead)
        c = 0.28
        shape = [(-w / 2 + c * w, -h / 2), (w / 2 - c * w, -h / 2), (w / 2, 0), (w / 2 - c * w, h / 2), (-w / 2 + c * w, h / 2), (-w / 2, 0)]
        rings.append([m.bm.verts.new(p + X * u + up * v) for u, v in shape])
    made = [m.bm.faces.new(rings[0]), m.bm.faces.new(list(reversed(rings[-1])))]
    for a, b in zip(rings, rings[1:]):
        for k in range(6):
            made.append(m.bm.faces.new((a[k], a[(k + 1) % 6], b[(k + 1) % 6], b[k])))
    m.outward(made)
    m.box((0, 0.15, 0), (2.3, 0.5, 2.2), 0.12)
    for x in (-0.85, 0.85):
        for z in (-0.8, 0.8):
            m.bolt((x, 0.4, z), Y, 0.17, 0.16)
    for y, z, w in ((1.6, 0.72, 1.16), (3.5, 0.92, 1.02), (5.1, 0.58, 0.88)):
        m.box((0, y, z), (w + 0.1, 0.34, 1.32 - y * 0.05), 0.07)
        for s in (-1, 1):
            m.bolt((s * (w / 2 + 0.04), y, z), (s, 0, 0), 0.12, 0.1)


@piece
def StarPlaque(m, r):  # a carved eight-pointed star 5 across, lying flat, bottom at the origin
    tips = []
    for k in range(16):
        far = 2.5 if k % 4 == 0 else 1.7 if k % 2 == 0 else 0.75
        tips.append(Vector((math.cos(k / 16 * TAU) * far, 0, math.sin(k / 16 * TAU) * far)))
    m.faces(tips + [Vector((0, 0.3, 0)), Vector((0, -0.05, 0))],
            [f for k in range(16) for f in ((k, (k + 1) % 16, 16), ((k + 1) % 16, k, 17))], True)


# --- Pickaxes ------------------------------------------------------------------------
# Three pieces each, all measured from the middle of the handle: the handle runs
# along Y from -1.6 to 1.6, the head sits at y = 1.5 with its points along Z.


def pick_blade(m, r, reach, thick, tall, drop, side, rough=0.0, steps=9, curve=1.7, low=0.0, sharp=0.04):
    """One curved point of a pick head, from the socket out to a tip at z = side * reach."""
    rings = []
    for i in range(steps + 1):
        t = i / steps
        fade = (1 - t) ** 0.75
        w, h = thick * fade + sharp, tall * fade + sharp
        p = Vector((0, 1.5 - drop * t ** curve - low * fade, side * (0.12 + (reach - 0.12) * t)))
        shape = [(0, -h / 2), (w / 2, -h * 0.12), (w * 0.38, h * 0.4), (0, h / 2), (-w * 0.38, h * 0.4), (-w / 2, -h * 0.12)]
        jig = lambda: r.uniform(-rough, rough) * fade
        rings.append([m.bm.verts.new(p + Vector((u + jig(), v + jig(), jig()))) for u, v in shape])
    made = [m.bm.faces.new(rings[0]), m.bm.faces.new(list(reversed(rings[-1])))]
    for a, b in zip(rings, rings[1:]):
        for k in range(6):
            made.append(m.bm.faces.new((a[k], a[(k + 1) % 6], b[(k + 1) % 6], b[k])))
    m.outward(made)


def pick_handle(m, r, sides=8, waist=0.13, foot=0.19):
    m.revolve([(0, -1.68), (foot * 0.8, -1.68), (foot, -1.56), (waist, -1.2), (waist * 1.08, -0.3), (waist, 0.6), (waist * 1.15, 1.3), (waist, 1.86), (0, 1.86)], sides=sides)


def pick_wrap(m, low, high, radius, turns, thick=0.045):
    points = [(math.cos(k / 8 * TAU) * radius, low + (high - low) * k / (turns * 8), math.sin(k / 8 * TAU) * radius) for k in range(turns * 8 + 1)]
    m.pipe(points, thick, 5)


@piece
def SteelPickGrip(m, r):
    pick_handle(m, r)
    pick_wrap(m, -1.45, -0.45, 0.15, 9)


@piece
def SteelPickHead(m, r):
    pick_blade(m, r, 2.35, 0.42, 0.56, 0.85, 1)
    pick_blade(m, r, 2.35, 0.42, 0.56, 0.85, -1)
    m.box((0, 1.5, 0), (0.56, 0.72, 0.74), 0.07)
    m.box((0, 1.08, 0), (0.42, 0.24, 0.42), 0.05)
    for s in (-1, 1):
        m.box((s * 0.29, 1.5, 0), (0.06, 0.4, 0.42), 0.02)
        for z in (-0.25, 0.25):
            m.bolt((s * 0.27, 1.5 + z * 0.9, z), (s, 0, 0), 0.05, 0.07)


@piece
def SteelPickGlow(m, r):  # the polished trim: collar rings, end cap
    for y in (0.92, 1.95):
        m.revolve([(0.12, -0.05), (0.27, -0.05), (0.27, 0.05), (0.12, 0.05)], (0, y, 0), 10)
    m.revolve([(0, -0.14), (0.2, -0.1), (0.25, 0), (0.2, 0.1), (0, 0.12)], (0, -1.7, 0), 10)


@piece
def ObsidianPickGrip(m, r):
    pick_handle(m, r, 6, 0.14, 0.17)
    pick_wrap(m, 0.7, 1.15, 0.17, 5, 0.06)
    pick_wrap(m, -1.35, -0.7, 0.16, 5, 0.05)


@piece
def ObsidianPickHead(m, r):  # knapped volcanic glass
    for s in (-1, 1):
        pick_blade(m, r, 2.4, 0.46, 0.78, 0.8, s, 0.09, 7, 1.5)
        for i in range(3):
            crystal(m, (0, 1.62 - i * 0.05, s * (0.35 + i * 0.42)), (r.uniform(-0.35, 0.35), 1, s * 0.6), 0.13 - i * 0.02, 0.62 - i * 0.1, 4)
    boulder(m, r, (0, 1.5, 0), (0.36, 0.46, 0.46), 2, 0.35)


@piece
def ObsidianPickGlow(m, r):  # violet veins and a gem in the end of the handle
    for s in (-1, 1):
        for x in (-1, 1):
            points = [Vector((x * (0.235 * (1 - t) ** 0.75 + 0.015), 1.48 - 0.8 * t ** 1.5 + r.uniform(-0.05, 0.05), s * (0.3 + 2.0 * t))) for t in [i / 7 for i in range(7)]]
            m.pipe(points, 0.035, 4)
    crystal(m, (0, -1.6, 0), (0, -1, 0), 0.17, 0.42)


@piece
def MagmaPickGrip(m, r):
    pick_handle(m, r, 7, 0.15, 0.2)
    for y in (-1.45, -0.95, -0.45, 0.05):
        m.revolve([(0.1, -0.09), (0.21, -0.07), (0.21, 0.07), (0.1, 0.09)], (0, y, 0), 7)


@piece
def MagmaPickHead(m, r):  # plates of black rock with gaps the lava shows through
    for s in (-1, 1):
        for i in range(6):
            t = (i + 0.45) / 6
            fade = (1 - t) ** 0.7
            boulder(m, r, (0, 1.52 - 0.85 * t ** 1.7, s * (0.2 + 2.1 * t)), (0.33 * fade + 0.06, 0.42 * fade + 0.07, 0.2), 2, 0.3)
    boulder(m, r, (0, 1.5, 0), (0.43, 0.5, 0.26), 2, 0.3)
    for s in (-1, 1):
        crystal(m, (0, 1.8, s * 0.22), (0, 1, s * 0.5), 0.14, 0.55, 5)


@piece
def MagmaPickGlow(m, r):  # the lava inside
    for s in (-1, 1):
        pick_blade(m, r, 2.35, 0.5, 0.66, 0.85, s)
    m.revolve([(0, -0.16), (0.16, -0.12), (0.2, 0), (0.16, 0.12), (0, 0.16)], (0, -1.72, 0), 8)
    for y in (-1.2, -0.7, -0.2):
        m.revolve([(0.1, -0.04), (0.175, -0.03), (0.175, 0.03), (0.1, 0.04)], (0, y, 0), 7)


@piece
def FrostPickGrip(m, r):
    pick_handle(m, r, 6, 0.13, 0.16)
    pick_wrap(m, -1.4, 0.7, 0.14, 6, 0.04)


@piece
def FrostPickHead(m, r):  # long blades of ice with icicles under them
    for s in (-1, 1):
        pick_blade(m, r, 2.65, 0.4, 0.7, 0.7, s, 0.03, 8, 1.9)
        for i in range(4):
            t = 0.12 + i * 0.17
            y = 1.5 - 0.7 * t ** 1.9
            crystal(m, (0, y - 0.1, s * (0.12 + 2.5 * t)), (0, -1, s * 0.12), 0.09, 0.62 - i * 0.09, 5)
            crystal(m, (0, y + 0.1, s * (0.2 + 2.5 * t)), (r.uniform(-0.3, 0.3), 1, s * 0.55), 0.11, 0.7 - i * 0.12, 6)
    crystal(m, (0, 1.4, 0), (0, 1, 0), 0.26, 1.15)


@piece
def FrostPickGlow(m, r):  # snow-white edges and a six-armed snowflake on each side
    for x in (-1, 1):
        for k in range(6):
            a = k / 6 * TAU
            d = Vector((0, math.sin(a), math.cos(a)))
            c = Vector((x * 0.27, 1.45, 0))
            m.beam(c, c + d * 0.5, 0.06, 0.06, X)
            for turned in (-0.6, 0.6):
                e = Vector((0, math.sin(a + turned), math.cos(a + turned)))
                m.beam(c + d * 0.28, c + d * 0.28 + e * 0.17, 0.045, 0.045, X)
    crystal(m, (0, -1.6, 0), (0, -1, 0), 0.16, 0.5)


@piece
def VoidPickGrip(m, r):
    # Two thin rods that twist around each other.
    for s in (0, math.pi):
        m.pipe([(math.cos(s + k * 0.33) * 0.1, -1.6 + k * 0.1, math.sin(s + k * 0.33) * 0.1) for k in range(29)], 0.085, 6)
    for y in (-1.62, 1.15):
        m.revolve([(0, -0.12), (0.2, -0.12), (0.26, 0), (0.2, 0.12), (0, 0.12)], (0, y, 0), 8)


@piece
def VoidPickHead(m, r):  # two crescents held apart around an open middle
    for s in (-1, 1):
        rings = []
        for i in range(15):
            a = -0.95 + i / 14 * 2.5
            fade = math.sin((i + 0.35) / 14.7 * math.pi) ** 0.7
            c = Vector((0, 1.62 + math.sin(a) * 0.72 - 0.45 * (1 - math.sin(a)) * 0.5, s * (0.62 + (1 - math.sin(a)) * 0.92)))
            out = Vector((0, math.cos(a), s * math.sin(a) * 0.8 + s * 0.35)).normalized()
            w, h = 0.2 * fade + 0.02, 0.34 * fade + 0.02
            rings.append([m.bm.verts.new(c + X * w), m.bm.verts.new(c + out * h), m.bm.verts.new(c - X * w), m.bm.verts.new(c - out * h)])
        made = [m.bm.faces.new(rings[0]), m.bm.faces.new(list(reversed(rings[-1])))]
        for a, b in zip(rings, rings[1:]):
            for k in range(4):
                made.append(m.bm.faces.new((a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k])))
        m.outward(made)
        m.beam((0, 1.2, 0), (0, 1.45, s * 0.85), 0.16, 0.2)
        crystal(m, (0, 1.95, s * 0.75), (0, 1, s * 0.3), 0.12, 0.6, 4)


@piece
def VoidPickGlow(m, r):  # an orb in the open middle, with a tilted ring
    m.revolve([(0, -0.3), (0.17, -0.25), (0.28, -0.1), (0.28, 0.1), (0.17, 0.25), (0, 0.3)], (0, 1.78, 0), 12)
    tilt = turn(x=0.45, z=0.35)
    m.pipe([Vector((0, 1.78, 0)) + tilt @ Vector((math.cos(k / 20 * TAU) * 0.46, 0, math.sin(k / 20 * TAU) * 0.46)) for k in range(21)], 0.03, 5)
    for s in (-1, 1):
        for y in (-0.9, 0.0):
            crystal(m, (0, y, s * 0.12), (0, 0.4, s), 0.07, 0.26, 4)


@piece
def StarforgedPickGrip(m, r):
    pick_handle(m, r, 12, 0.13, 0.16)
    pick_wrap(m, -1.4, -0.3, 0.145, 10, 0.035)
    m.revolve([(0.1, -0.2), (0.3, -0.1), (0.2, 0.05), (0.28, 0.2), (0.1, 0.22)], (0, 1.0, 0), 12)


@piece
def StarforgedPickHead(m, r):  # layered golden wings
    for s in (-1, 1):
        pick_blade(m, r, 2.75, 0.36, 0.5, 0.9, s, 0, 12, 1.6)
        for i in range(3):
            root = Vector((0, 1.62 + i * 0.05, s * (0.25 + i * 0.12)))
            tip = Vector((0, 1.85 + i * 0.26, s * (2.0 - i * 0.42)))
            mid = root.lerp(tip, 0.45)
            w, h = 0.13 - i * 0.02, 0.17
            points = [root, mid + X * w, mid + Y * h, mid - X * w, mid - Y * h, tip]
            m.faces(points, [f for k in range(4) for f in ((0, 1 + k, 1 + (k + 1) % 4), (5, 1 + (k + 1) % 4, 1 + k))], True)
    m.revolve([(0, -0.27), (0.34, -0.27), (0.42, -0.18), (0.42, 0.18), (0.34, 0.27), (0, 0.27)], (0, 1.55, 0), 16, X)


@piece
def StarforgedPickGlow(m, r):  # a star on each side, bright edges, a star core in the pommel
    for x in (-1, 1):
        tips = [Vector((x * 0.27, 1.55 + math.sin(k / 16 * TAU) * f, math.cos(k / 16 * TAU) * f)) for k in range(16)
                for f in ((0.62 if k % 4 == 0 else 0.38 if k % 2 == 0 else 0.15),)]
        m.faces(tips + [Vector((x * 0.4, 1.55, 0)), Vector((x * 0.2, 1.55, 0))],
                [f for k in range(16) for f in ((k, (k + 1) % 16, 16), ((k + 1) % 16, k, 17))], True)
    for s in (-1, 1):
        pick_blade(m, r, 2.82, 0.09, 0.16, 0.92, s, 0, 12, 1.6, 0.22)
    for d in (X, -X, Z, -Z, -Y):
        crystal(m, (0, -1.72, 0), d, 0.09, 0.34, 4)
    crystal(m, (0, 1.85, 0), Y, 0.13, 0.75, 4)


# --- Inside the shops ------------------------------------------------------------


@piece
def WallJars(m, r):  # three clay jars and a jug on a shelf, 3 wide (X), 1.6 tall, bottom at the origin
    shapes = [
        (-1.05, 0.46, [(0, 0), (0.6, 0), (0.95, 0.3), (1, 0.62), (0.7, 0.9), (0.62, 1), (0.74, 1.08), (0.6, 1.1), (0, 1.02)], 1.15),
        (-0.1, 0.36, [(0, 0), (0.7, 0), (1, 0.2), (1, 0.8), (0.86, 0.9), (1.04, 0.92), (1.04, 1.04), (0.3, 1.08), (0.24, 1.18), (0, 1.2)], 1.05),
        (0.8, 0.4, [(0, 0), (0.6, 0), (0.98, 0.26), (0.9, 0.52), (0.5, 0.78), (0.46, 0.95), (0.62, 1.04), (0.46, 1.05), (0, 0.96)], 1.4),
    ]
    for x, wide, profile, tall in shapes:
        z = r.uniform(-0.14, 0.14)
        m.revolve([(q * wide, h * tall) for q, h in profile], (x, 0, z), 14)
    m.pipe([(1.0, 1.3, 0), (1.34, 1.22, 0), (1.36, 0.85, 0), (1.12, 0.6, 0)], 0.055, 6, 0.12, 3)


@piece
def Books(m, r):  # old books standing on a shelf, 3 wide (X), spines to -Z, bottom at the origin
    x = -1.45
    while x < 0.95:
        wide, tall, deep = r.uniform(0.2, 0.36), r.uniform(1.05, 1.5), r.uniform(0.85, 1.05)
        for side in (-1, 1):
            m.box((x + wide / 2 + side * (wide / 2 - 0.03), tall / 2, 0), (0.05, tall, deep), 0.015)
        m.box((x + wide / 2, tall / 2, -deep / 2 + 0.03), (wide, tall, 0.06), 0.02)
        m.box((x + wide / 2, tall / 2, 0.03), (wide - 0.09, tall - 0.12, deep - 0.1), 0)
        for h in (0.2, 0.5, 0.8):
            m.box((x + wide / 2, tall * h, -deep / 2), (wide + 0.02, 0.05, 0.05), 0)
        x += wide + 0.015
    for i in range(2):  # and two lying down
        m.box((1.2, 0.12 + i * 0.24, r.uniform(-0.05, 0.05)), (0.75, 0.2, 1.0), 0.03, turn(y=0.12 - i * 0.3))


@piece
def ClothBolts(m, r):  # five rolls of cloth stacked 3-2, 3 long along X, bottom at the origin
    for i, (y, z) in enumerate(((0.36, -0.75), (0.36, 0), (0.36, 0.75), (0.98, -0.38), (0.98, 0.37))):
        shift, turned = r.uniform(-0.14, 0.14), r.uniform(0, TAU)
        outline = []
        for k in range(18):
            a = k / 18 * TAU
            outline.append((math.cos(a + turned) * (0.36 + (0.035 if k == 0 else 0)), math.sin(a + turned) * 0.36))
        m.extrude(outline, 3, lambda u, v, w, y=y, z=z, shift=shift: Vector((w + shift, y + v, z + u)))
        for end in (-1, 1):  # the roll's end: a wooden core and rings of cloth
            x = end * 1.5 + shift
            m.cyl((x - end * 0.05, y, z), (x + end * 0.16, y, z), 0.09, 8)
            for q in (0.19, 0.28):
                ring = [(x + end * 0.01, y + math.cos(k / 14 * TAU) * q, z + math.sin(k / 14 * TAU) * q) for k in range(15)]
                m.pipe(ring, 0.022, 4)


@piece
def FoldedCloth(m, r):  # four folded cloths, 2.2 x 1.6, 1.1 tall, bottom at the origin
    y = 0.0
    for i in range(4):
        w, d, h = r.uniform(1.95, 2.2), r.uniform(1.4, 1.6), r.uniform(0.24, 0.3)
        rot = turn(y=r.uniform(-0.09, 0.09))
        for layer in range(3):
            m.box((0, y + h * (layer + 0.5) / 3, 0.03 * layer), (w - 0.05 * layer, h / 3 - 0.012, d - 0.04 * layer), 0.035, rot)
        m.box((0, y + h / 2, -d / 2 + 0.02), (w, h - 0.02, 0.12), 0.055, rot)
        y += h


@piece
def RopeCoil(m, r):  # hangs from a peg at the origin, 1.5 wide and 2.2 tall, wall at z = 0
    for i in range(6):
        w, h = 0.58 + r.uniform(-0.08, 0.08), 0.9 + r.uniform(-0.1, 0.1)
        z = -0.12 - i * 0.075
        m.pipe([(math.sin(k / 22 * TAU) * w * (0.75 + 0.25 * math.sin(k / 44 * TAU)), -0.95 + math.cos(k / 22 * TAU) * h, z)
                for k in range(23)], 0.075, 6)
    for i in range(5):
        a = -1.25 - i * 0.11
        m.pipe([(math.cos(k / 10 * TAU) * 0.13 + 0.55, a, -0.32 + math.sin(k / 10 * TAU) * 0.32) for k in range(11)], 0.06, 5)
    m.cyl((0, 0, 0), (0, 0.04, -0.75), 0.09, 8)


TOOLS = (-2.2, -1.1, 0.0, 1.1, 2.2)


@piece
def ToolRail(m, r):  # a wall rail 6 wide with the wooden handles of five hanging tools, rail at the origin, wall at z = 0
    timber(m, r, (-3, 0, -0.14), (3, 0, -0.14), 0.42, 0.24, Z, 0.02)
    for i, x in enumerate(TOOLS):
        m.cyl((x, 0.02, -0.2), (x, 0.08, -0.55), 0.06, 6)
        long = (2.2, 1.2, 2.5, 1.0, 2.0)[i]
        if i in (0, 2, 4):  # hammers and an axe hang head up
            m.pipe([(x, 0.05, -0.42), (x + r.uniform(-0.04, 0.04), -long * 0.5, -0.4), (x, -long, -0.38)], 0.095, 8)
        else:  # chisels and files hang by the handle
            m.revolve([(0, 0), (0.1, 0.02), (0.13, 0.3), (0.1, 0.55), (0.14, 0.72), (0, 0.8)], (x, -0.85, -0.42), 8)


@piece
def ToolHeads(m, r):  # the iron of the tools on a ToolRail, same origin
    m.box((TOOLS[0], 0.16, -0.42), (1.05, 0.38, 0.38), 0.06)
    m.box((TOOLS[4], 0.14, -0.42), (0.7, 0.5, 0.5), 0.08)
    points = [(-0.1, 0.32), (0.1, 0.32), (0.5, 0.5), (0.62, 0.1), (0.5, -0.3), (0.1, -0.06), (-0.1, -0.06)]
    m.faces([(TOOLS[2] + x, y, -0.42 + d) for d in (-0.09, 0.09) for x, y in points],
            [tuple(range(7)), tuple(range(13, 6, -1))] + [(k, (k + 1) % 7, 7 + (k + 1) % 7, 7 + k) for k in range(7)], True)
    m.box((TOOLS[1], -1.35, -0.42), (0.16, 1.05, 0.08), 0.02)
    m.box((TOOLS[3], -1.25, -0.42), (0.26, 0.85, 0.06), 0.02)
    # Tongs between the last two.
    for s in (-1, 1):
        m.pipe([(1.65 + s * 0.05, 0.02, -0.42), (1.65 + s * 0.24, -1.2, -0.42), (1.65 - s * 0.05, -1.55, -0.42 + s * 0.05),
                (1.65 - s * 0.2, -1.85, -0.42), (1.65 - s * 0.03, -2.15, -0.42)], 0.05, 6, 0.1, 2)


@piece
def Ingots(m, r):  # cast bars stacked 3-2-1, 1.9 long along Z, bottom at the origin
    for layer in range(3):
        for i in range(3 - layer):
            x, y = (i - (2 - layer) / 2) * 0.66, layer * 0.4
            rot, z = r.uniform(-0.05, 0.05), r.uniform(-0.08, 0.08)
            low, high = [], []
            for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                for ring, w, d, h in ((low, 0.31, 0.95, 0.01), (high, 0.22, 0.84, 0.38)):
                    px, pz = sx * w, sz * d
                    ring.append((x + px * math.cos(rot) - pz * math.sin(rot), y + h, z + px * math.sin(rot) + pz * math.cos(rot)))
            m.faces(low + high, [(0, 1, 2, 3), (4, 7, 6, 5)] + [(k, 4 + k, 4 + (k + 1) % 4, (k + 1) % 4) for k in range(4)], True)


@piece
def GemHeap(m, r):  # cut crystals and rough lumps in a heap, 2.4 across, bottom at the origin
    for i in range(16):
        a, q = i * 2.4, math.sqrt((i + 0.5) / 16) * 0.95
        at = Vector((math.cos(a) * q, 0.18 + (1 - q) * 0.45, math.sin(a) * q))
        lean = Vector((math.cos(a) * q * 0.9, 0.9, math.sin(a) * q * 0.9)).normalized()
        crystal(m, at - lean * 0.2, lean, r.uniform(0.13, 0.22), r.uniform(0.55, 0.95), 6)


@piece
def Shard(m, r):  # one fine crystal with two small ones at its foot, 2.4 tall, bottom at the origin
    crystal(m, (0, -0.05, 0), (0.05, 1, 0.03), 0.42, 2.4, 6)
    crystal(m, (0.2, -0.05, -0.1), (0.62, 1, -0.3), 0.23, 1.25, 6)
    crystal(m, (-0.18, -0.05, 0.05), (-0.5, 1, 0.3), 0.19, 0.95, 6)


@piece
def CoinHeap(m, r):  # stacks and loose coins, 1.5 across, bottom at the origin
    for x, z, count in ((-0.42, 0.1, 7), (0.02, -0.25, 5), (0.1, 0.3, 9), (0.5, 0.02, 4)):
        for i in range(count):
            off = r.uniform(-0.025, 0.025), r.uniform(-0.025, 0.025)
            m.cyl((x + off[0], i * 0.075, z + off[1]), (x + off[0], i * 0.075 + 0.066, z + off[1]), 0.19, 12)
    for i in range(9):
        a, q = r.uniform(0, TAU), r.uniform(0.55, 0.78)
        at = Vector((math.cos(a) * q, 0.04, math.sin(a) * q))
        lean = Vector((r.uniform(-0.12, 0.12), 1, r.uniform(-0.12, 0.12))).normalized()
        m.cyl(at - lean * 0.03, at + lean * 0.03, 0.19, 12)


@piece
def Ledger(m, r):  # an open book, 1.9 wide, read from +Z, bottom at the origin
    for s in (-1, 1):
        page = [(0, 0.13), (0.12, 0.26), (0.38, 0.27), (0.7, 0.19), (0.9, 0.13), (0.9, 0.06), (0, 0.06)]
        m.extrude([(s * x, y) for x, y in page], 1.25, lambda u, v, w: Vector((u, v, w)))
        m.box((s * 0.48, 0.03, 0), (0.96, 0.05, 1.35), 0.015)
    m.pipe([(0.02, 0.24, 0.6), (0.05, 0.27, 0), (0.03, 0.2, -0.62), (0.08, 0.05, -0.85)], 0.03, 5)


@piece
def Scales(m, r):  # a merchant's balance, 2.2 wide and 2.1 tall, bottom at the origin
    m.revolve([(0, 0), (0.55, 0), (0.55, 0.08), (0.2, 0.2), (0.09, 0.35), (0.07, 1.0), (0.12, 1.08), (0.06, 1.2), (0.05, 1.8),
               (0.11, 1.9), (0.09, 2.02), (0, 2.1)], sides=14)
    tilt = 0.1
    m.pipe([(-0.95, 1.72 - tilt, 0), (0, 1.8, 0), (0.95, 1.72 + tilt, 0)], 0.05, 6)
    for s in (-1, 1):
        top = Vector((s * 0.95, 1.72 + s * tilt, 0))
        dish = top - Y * 1.0
        for k in range(3):
            a = k / 3 * TAU
            m.cyl(top, dish + Vector((math.cos(a) * 0.4, 0.06, math.sin(a) * 0.4)), 0.014, 4)
        m.revolve([(0, -0.08), (0.26, -0.04), (0.42, 0.08), (0.38, 0.08), (0.22, 0), (0, -0.03)], dish, 14)


@piece
def Cog(m, r):  # a cast gear 2 across and 0.3 thick, wall at z = 0, centered
    teeth, outline = 14, []
    for i in range(teeth):
        for part, q in ((0.0, 0.84), (0.22, 0.84), (0.32, 1.0), (0.6, 1.0), (0.7, 0.84)):
            a = (i + part) / teeth * TAU
            outline.append((math.cos(a) * q, math.sin(a) * q))
    n, hole = len(outline), 0.62
    inner = [(math.cos(math.atan2(y, x)) * hole, math.sin(math.atan2(y, x)) * hole) for x, y in outline]
    points = [(x, y, z) for z in (-0.32, -0.06) for loop in (outline, inner) for x, y in loop]
    faces = []
    for k in range(n):
        j = (k + 1) % n
        faces += [(k, j, n + j, n + k), (2 * n + j, 2 * n + k, 3 * n + k, 3 * n + j), (j, k, 2 * n + k, 2 * n + j),
                  (n + k, n + j, 3 * n + j, 3 * n + k)]
    m.faces(points, faces, True)
    for i in range(5):
        a = i / 5 * TAU + 0.3
        d = Vector((math.cos(a), math.sin(a), 0))
        m.beam(d * 0.12 - Z * 0.18, d * 0.66 - Z * 0.18, 0.15, 0.13, Z)
    m.revolve([(0, -0.4), (0.14, -0.4), (0.24, -0.34), (0.24, 0), (0, 0)], sides=14, axis=Z)


@piece
def Trophy(m, r):  # a two-handled cup, 2.6 tall, bottom at the origin
    m.revolve([(0, 0), (0.62, 0), (0.62, 0.16), (0.5, 0.24), (0.44, 0.42), (0.2, 0.56), (0.13, 0.8), (0.2, 0.92), (0.13, 1.02),
               (0.32, 1.2), (0.66, 1.5), (0.8, 1.95), (0.84, 2.4), (0.95, 2.52), (0.93, 2.6), (0.8, 2.56), (0.72, 2.0), (0.5, 1.5),
               (0, 1.35)], sides=22)
    for s in (-1, 1):
        m.pipe([(s * 0.84, 2.3, 0), (s * 1.3, 2.36, 0), (s * 1.42, 1.95, 0), (s * 1.1, 1.55, 0), (s * 0.62, 1.45, 0)], 0.075, 7, 0.22, 4)
    for k in range(5):  # a raised star on the front and back
        for z in (-1, 1):
            a = k / 5 * TAU + math.pi / 2
            m.beam((0, 1.96, z * 0.79), (math.cos(a) * 0.26, 1.96 + math.sin(a) * 0.26, z * 0.79), 0.09, 0.09, Z)


@piece
def Curtain(m, r):  # pleated velvet drawn to one side, 5 wide at the top (origin, +X), 9 long, wall at z = 0
    across, down = 40, 18
    points = []
    for back in (0, 1):
        for j in range(down + 1):
            t = j / down
            # Gathered by a cord two thirds of the way down, then loose again.
            pinch = 1 - 0.62 * math.exp(-((t - 0.66) / 0.17) ** 2) - 0.12 * t
            for i in range(across + 1):
                u = i / across
                fold = math.sin(u * TAU * 7 + math.sin(t * 3) * 0.6)
                depth = 0.2 + 0.1 * t
                points.append((u * 5 * pinch, -t * 9 + 0.12 * math.sin(u * 9) * t, -0.4 - fold * depth + back * 0.05))
    n = across + 1
    half = n * (down + 1)
    front = [(j * n + i, j * n + i + 1, (j + 1) * n + i + 1, (j + 1) * n + i) for j in range(down) for i in range(across)]
    m.faces(points, front + [tuple(half + k for k in reversed(f)) for f in front])
    m.pipe([(-0.1, -5.95, -0.3), (0.3, -5.9, -0.86), (1.0, -5.75, -0.9), (1.75, -5.55, -0.8), (2.15, -5.4, -0.2)], 0.09, 6)


# Notices on a board: middle X and Y, width, height, lean.
NOTICES = [(-3.3, 1.9, 2.0, 2.6, 0.05), (-0.9, 2.2, 1.7, 2.1, -0.07), (1.4, 1.8, 2.2, 2.9, 0.02), (3.6, 2.2, 1.5, 1.9, -0.04),
           (-3.4, -1.5, 1.7, 2.3, -0.05), (-1.2, -1.2, 2.2, 2.8, 0.04), (1.3, -1.9, 1.6, 2.0, 0.08), (3.4, -1.0, 1.8, 2.7, -0.03)]


def on_notice(i, u, v, lift=0.0):
    """A point on notice i, u across and v up from its middle. The lower half curls off the board."""
    x, y, w, h, lean = NOTICES[i]
    curl = 1.0 * max(0, 0.5 - v / h - 0.55) ** 2
    return Vector((x + u * math.cos(lean) - v * math.sin(lean), y + u * math.sin(lean) + v * math.cos(lean),
                   -0.05 - (i % 3) * 0.03 - curl - lift))


@piece
def Papers(m, r):  # notices pinned to a board, 9 wide and 7 tall, centered, wall at z = 0
    for i, (_, _, w, h, _) in enumerate(NOTICES):
        points = [on_notice(i, s * w, h / 2 - k / 6 * h, -0.02 * back) for back in (0, 1) for k in range(7) for s in (-0.5, 0.5)]
        front = [(k * 2, k * 2 + 1, k * 2 + 3, k * 2 + 2) for k in range(6)]
        m.faces(points, front + [tuple(14 + q for q in reversed(f)) for f in front])


@piece
def PaperInk(m, r):  # headings, lines of writing and small drawings on the Papers, same origin
    def stroke(i, u, v, wide, tall):
        m.faces([on_notice(i, u + p * wide, v + q * tall, 0.012) for p, q in ((-0.5, 0.5), (0.5, 0.5), (0.5, -0.5), (-0.5, -0.5))], [(0, 1, 2, 3)])

    def line(i, points, wide):
        for (a, b), (c, d) in zip(points, points[1:]):
            along = Vector((c - a, d - b, 0)).normalized() * wide / 2
            m.faces([on_notice(i, x + sx * along.y, y - sx * along.x, 0.012) for x, y, sx in ((a, b, -1), (a, b, 1), (c, d, 1), (c, d, -1))],
                    [(3, 2, 1, 0)])

    def writing(i, w, h, top, bottom, left=-0.39, wide=0.78):
        v = h * top
        while v > h * bottom:
            long = w * wide * r.uniform(0.55, 1)
            stroke(i, long / 2 + w * left, v, long, h * 0.02)
            v -= h * 0.07

    for i, (_, _, w, h, _) in enumerate(NOTICES):
        kind = ("news", "wanted", "map", "list", "meteor", "news", "sale", "map")[i]
        if kind == "news":  # a heading and two columns
            stroke(i, 0, h * 0.35, w * 0.8, h * 0.11)
            writing(i, w, h, 0.22, -0.42, -0.42, 0.38)
            writing(i, w, h, 0.22, -0.42, 0.04, 0.38)
        elif kind == "wanted":  # big letters over a portrait
            stroke(i, 0, h * 0.36, w * 0.82, h * 0.12)
            line(i, [(-w * 0.3, h * 0.24), (w * 0.3, h * 0.24), (w * 0.3, -h * 0.2), (-w * 0.3, -h * 0.2), (-w * 0.3, h * 0.24)], 0.04)
            for k in range(7):  # head and shoulders
                t = (k + 0.5) / 7 * 2 - 1
                stroke(i, 0, h * (0.09 + t * 0.09), w * 0.24 * math.sqrt(1 - t * t), h * 0.03)
                stroke(i, 0, h * (-0.05 - k * 0.02), w * (0.12 + 0.34 * math.sin((k + 1) / 7 * 1.5)), h * 0.022)
            stroke(i, 0, -h * 0.31, w * 0.6, h * 0.09)
        elif kind == "map":  # hills, a dotted path and a cross
            for x, y in ((-0.25, 0.3), (-0.05, 0.34), (0.22, 0.26), (-0.3, -0.12), (0.3, -0.05)):
                line(i, [(w * (x - 0.1), h * (y - 0.05)), (w * x, h * (y + 0.05)), (w * (x + 0.1), h * (y - 0.05))], 0.05)
            for k in range(11):
                t = k / 10
                stroke(i, w * (-0.3 + 0.55 * t + 0.1 * math.sin(t * 7)), h * (-0.38 + 0.5 * t), w * 0.045, w * 0.045)
            x, y, q = w * 0.28, h * 0.17, w * 0.07
            line(i, [(x - q, y - q), (x + q, y + q)], 0.07)
            line(i, [(x - q, y + q), (x + q, y - q)], 0.07)
        elif kind == "list":  # a heading and boxes to tick
            stroke(i, -w * 0.1, h * 0.36, w * 0.5, h * 0.09)
            for k in range(6):
                y, q = h * (0.22 - k * 0.11), w * 0.045
                line(i, [(-w * 0.34 - q, y - q), (-w * 0.34 + q, y - q), (-w * 0.34 + q, y + q), (-w * 0.34 - q, y + q), (-w * 0.34 - q, y - q)], 0.025)
                long = w * r.uniform(0.3, 0.58)
                stroke(i, long / 2 - w * 0.22, y, long, h * 0.026)
        elif kind == "sale":  # few words, large
            for y, long, tall in ((0.3, 0.8, 0.14), (0.08, 0.5, 0.08), (-0.1, 0.7, 0.14), (-0.32, 0.4, 0.05)):
                stroke(i, 0, h * y, w * long, h * tall)
        else:  # a falling meteor with its trail
            stroke(i, 0, h * 0.38, w * 0.66, h * 0.08)
            for k in range(6):
                t = (k + 0.5) / 6 * 2 - 1
                stroke(i, -w * 0.12, h * 0.02 + t * w * 0.17, w * 0.34 * math.sqrt(1 - t * t), w * 0.06)
            for k in range(3):
                line(i, [(w * (-0.02 + k * 0.05), h * 0.02 + w * (0.17 - k * 0.09)), (w * (0.28 + k * 0.05), h * 0.02 + w * (0.44 - k * 0.11))], 0.06)
            writing(i, w, h, -0.2, -0.42)
        m.revolve([(0, -0.1), (0.05, -0.08), (0.07, -0.03), (0, 0)], on_notice(i, 0, h * 0.46), 8, Z)


def festoon(t):
    """A point on the sagging cable of a light string, 22 long along X."""
    return Vector(((t - 0.5) * 22, -2.4 * (1 - (2 * t - 1) ** 2), 0))


@piece
def LightCable(m, r):  # a sagging cable with 9 lamp holders, 22 along X, ends level with the origin
    m.pipe([festoon(k / 24) for k in range(25)], 0.045, 5)
    for i in range(9):
        p = festoon((i + 0.5) / 9)
        m.revolve([(0, 0.05), (0.09, 0.03), (0.11, -0.1), (0.09, -0.24), (0, -0.24)], p, 8)


@piece
def LightBulbs(m, r):  # the bulbs of a LightCable, same origin
    for i in range(9):
        p = festoon((i + 0.5) / 9) - Y * 0.22
        m.revolve([(0, 0), (0.08, 0), (0.12, -0.12), (0.2, -0.28), (0.18, -0.42), (0.09, -0.5), (0, -0.52)], p, 10)


# --- Age --------------------------------------------------------------------------


def hole(a, seed):
    """The ragged outline of a spot without plaster: how far it reaches in direction a."""
    d = Vector((math.cos(a), math.sin(a), 0))
    q = 1 + noise.noise(d * 1.3 + Vector((seed, 0, 0))) * 0.75 + noise.noise(d * 4 + Vector((0, seed, 0))) * 0.34
    return Vector((d.x * 2.55 * q, d.y * 1.75 * q, 0))


for letter, seed in (("", 3.1), ("B", 12.4), ("C", 27.9)):
    def bricks(m, r, seed=seed):  # bricks where the plaster fell off, about 5 wide and 3.4 tall, centered, wall at z = 0
        for row in range(-7, 8):
            y, x = row * 0.38, -4.2 + (0.45 if row % 2 else 0)
            while x < 4.2:
                wide = r.uniform(0.78, 0.92)
                middle = Vector((x + wide / 2, y, 0))
                edge = hole(math.atan2(middle.y / 1.75, middle.x / 2.55), seed)
                if middle.length < edge.length * 1.04:
                    deep = r.uniform(-0.05, 0.03) + (0.07 if r.random() < 0.12 else 0)
                    stone(m, r, (middle.x, y, -0.03 + deep), (wide - 0.06, 0.32, 0.2), 0.025, 0.035)
                x += wide

    bricks.__name__ = "BareBricks" + letter
    piece(bricks)

    def rim(m, r, seed=seed):  # the broken edge of the plaster around the bricks, same origin
        count, inner, outer = 84, [], []
        for k in range(count):
            a = k / count * TAU
            edge = hole(a, seed)
            chip = noise.noise(Vector((math.cos(a) * 9, math.sin(a) * 9, seed)))
            inner.append(edge * (0.97 + 0.12 * chip + r.uniform(-0.025, 0.025)))
            outer.append(edge * 1.05 + edge.normalized() * (0.34 + 0.2 * noise.noise(Vector((math.cos(a) * 3, math.sin(a) * 3, seed)))))
        points = [p + Z * 0.02 for p in inner] + [p + Z * -0.17 for p in inner] + [p + Z * 0.015 for p in outer]
        faces = []
        for k in range(count):
            j = (k + 1) % count
            faces += [(count + k, count + j, count * 2 + j, count * 2 + k), (k, j, count + j, count + k)]
        m.faces(points, faces)

    rim.__name__ = "PlasterEdge" + letter
    piece(rim)


def crack(m, r, at, angle, long, wide, forks):
    """A thin dark crack that wanders, gets thinner and splits."""
    steps, points = max(3, int(long / 0.22)), []
    x, y = at
    for k in range(steps + 1):
        t = k / steps
        w = wide * (1 - t) ** 0.7 * r.uniform(0.6, 1.2) + 0.006
        points += [(x - math.sin(angle) * w, y + math.cos(angle) * w, -0.022), (x + math.sin(angle) * w, y - math.cos(angle) * w, -0.022)]
        if forks and k and r.random() < 0.26:
            crack(m, r, (x, y), angle + r.choice((-1, 1)) * r.uniform(0.5, 1.0), long * (1 - t) * 0.6, wide * (1 - t) * 0.8, forks - 1)
        step = angle + r.uniform(-0.7, 0.7)
        x, y = x + math.cos(step) * long / steps, y + math.sin(step) * long / steps
    m.faces(points, [(k * 2 + 2, k * 2 + 3, k * 2 + 1, k * 2) for k in range(steps)])


@piece
def Cracks(m, r):  # cracks in plaster, from the origin about 4 up and to the right (+X), wall at z = 0
    crack(m, r, (0, 0), 0.9, 4.2, 0.045, 2)
    crack(m, r, (0, 0), 0.25, 2.2, 0.03, 1)
    crack(m, r, (0, 0), 1.9, 1.4, 0.025, 1)


def damp_sheet(m, r, width, low, high, z, columns):
    """A flat sheet with a softly uneven top edge that meets its neighbors at the same height."""
    seed = r.uniform(0, 90)
    points = []
    for i in range(columns + 1):
        t = i / columns
        n = noise.noise(Vector((t * 3.2, seed, 0))) * 0.9 + noise.noise(Vector((t * 11, seed, 3))) * 0.16
        blend = math.sin(t * math.pi) ** 0.5
        top = low + (high - low) * max(0.05, 0.5 + n * blend)
        x = (t - 0.5) * width
        points += [(x, 0, z), (x, top, z)]
    m.faces(points, [(i * 2, i * 2 + 1, i * 2 + 3, i * 2 + 2) for i in range(columns)])


@piece
def Damp(m, r):  # a stain along the foot of a wall, 8 wide, up to 3 tall, in layers that fade out upward, wall at z = 0
    for i in range(7):
        low = 1.9 - i * 0.26
        damp_sheet(m, r, 8, low, low + 1.0 - i * 0.08, -0.02 - i * 0.008, 24)


def plaster(m, r):  # weathered plaster, 20 wide, 10 tall, up from the origin, wall at z = 0 (all its detail is painted)
    across, up = 72, 32
    points = [((i / across - 0.5) * 20, j / up * 10, -0.04) for j in range(up + 1) for i in range(across + 1)]
    row = across + 1
    m.faces(points, [(j * row + i, (j + 1) * row + i, (j + 1) * row + i + 1, j * row + i + 1)
                     for j in range(up) for i in range(across)])


@piece
def PlasterLow(m, r):  # a ground floor: splashed and damp at the foot
    plaster(m, r)


@piece
def PlasterHigh(m, r):  # an upper floor
    plaster(m, r)


@piece
def Streaks(m, r):  # rain streaks under a sill or a beam, 4 wide, hang 3.4 down from the origin, wall at z = 0
    for i in range(13):
        x = r.uniform(-1.9, 1.9)
        long, wide = r.uniform(0.9, 3.4), r.uniform(0.07, 0.24)
        points = []
        for k in range(7):
            t = k / 6
            w = wide * (1 - t ** 2.2) + 0.01
            shift = 0.05 * math.sin(t * 5 + i)
            points += [(x - w + shift, -t * long, -0.02 - i * 0.002), (x + w + shift, -t * long, -0.02 - i * 0.002)]
        m.faces(points, [(k * 2, k * 2 + 1, k * 2 + 3, k * 2 + 2) for k in range(6)])


@piece
def RoofMoss(m, r):  # clumps of moss for a roof slope, 6 down the slope (+X) by 6 across (Z), slope at y = 0
    for _ in range(26):
        a, q = r.uniform(0, TAU), math.sqrt(r.random())
        x, z = 1.2 + math.cos(a) * q * 2.6 + 1.6, math.sin(a) * q * 2.8
        size = r.uniform(0.28, 0.75) * (1.15 - q * 0.6)
        fresh(m)
        kit.bmesh.ops.create_icosphere(m.bm, subdivisions=1, radius=1)
        seed = Vector((r.uniform(-9, 9), r.uniform(-9, 9), 0))
        for v in fresh(m):
            p = v.co * (1 + 0.45 * noise.noise(v.co * 1.7 + seed))
            v.co = Vector((x + p.x * size * 1.25, max(-0.05, p.y * size * 0.34 + 0.04), z + p.z * size))


# --- Light and dark (see paint.py) ---------------------------------------------------
# The first line whose start fits a piece's name is used. None: glowing or see-through.

STONE = dict(tone=0.24, tint=0.07, blotch=0.22, size=1.1, worn=0.16)
WOOD = dict(tone=0.24, tint=0.07, blotch=0.2, size=0.8, worn=0.14, reach=0.9)
TILES = dict(tone=0.34, tint=0.1, blotch=0.22, size=2.2, worn=0.1, reach=0.8)
LEAVES = dict(tone=0.42, tint=0.16, blotch=0.12, size=0.6, reach=0.9, shadow=0.95)
PETALS = dict(tone=0.26, tint=0.1, blotch=0.1, size=0.5, reach=0.6, shadow=0.85)
CLOTH = dict(tone=0.12, tint=0.04, blotch=0.16, size=0.9, reach=0.8)
METAL = dict(tone=0.12, blotch=0.26, size=0.5, worn=0.2, reach=0.7)
FOOD = dict(tone=0.24, tint=0.14, blotch=0.16, size=0.3, reach=0.6)
def weathered(low):
    """Stains for a sheet of plaster. Both ends of a sheet look the same, so sheets join up."""
    def stains(points, normals):
        x, y = points[:, 0], points[:, 1]
        # Bending the sheet into a ring makes its two ends meet.
        turn = x / 20 * math.tau
        ring = np.stack([np.sin(turn) * 3.2, y, np.cos(turn) * 3.2], axis=1)
        seed = 3 if low else 8
        light = 1 - 0.15 * np.clip(paint.mix(ring, 2.6, seed) * 2.2 - 0.75, 0, 1)
        light *= 0.95 + 0.06 * paint.blotches(ring, 0.8, seed + 4) + 0.04 * paint.blotches(ring, 0.33, seed + 5)
        # Rain runs down from the beam above, in narrow lines of different lengths.
        run = paint.blotches(ring * (3.6, 0.12, 3.6), 1.0, seed + 7)
        light *= 1 - 0.19 * np.clip(run * 3 - 1.6, 0, 1) * np.clip((y - 2.5) / 7, 0, 1)
        light *= 1 - 0.15 * np.clip((y - 9) / 1, 0, 1)  # soot and shade under the beam
        warm = 0.07 * paint.blotches(ring, 3.4, seed + 11)
        if low:
            edge = 1.0 + 2.6 * paint.mix(ring, 1.9, seed + 13)
            wet = np.clip((edge - y) / 1.1, 0, 1) * (0.75 + 0.5 * paint.blotches(ring, 0.6, seed + 17))
            light *= 1 - 0.2 * wet
            warm += 0.08 * wet
        return light[:, None] * np.stack([1 + 0 * warm, 1 - warm * 0.4, 1 - warm], axis=1)
    return stains


PAINTS = [
    (("LanternGlass", "LightBulbs", "MeteorCracks", "MeteorCrystals", "SteelPickGlow", "ObsidianPickGlow",
      "MagmaPickGlow", "FrostPickGlow", "VoidPickGlow", "StarforgedPickGlow", "Damp", "Streaks", "PaperInk", "Cracks"), None),
    (("BenchIron", "DoorIron", "BarrelHoops", "ToolHeads", "Ingots", "Coin", "Scales", "Cog", "Trophy", "Bell",
      "Lantern"), METAL),
    (("Awning", "StallStripe", "MillCloth", "Curtain", "Sack", "RopeCoil", "Sheep"), CLOTH),
    (("RoofMoss", "BoxLeaves", "TroughLeaves", "Ivy", "FlowerStems", "Wheat", "HayBale"), LEAVES),
    (("BoxBlooms", "TroughBlooms", "FlowerHeads"), PETALS),
    (("RoofTiles", "RidgeTiles", "SpireTiles", "ConeTiles"), TILES),
    (("RoadStones", "EdgeStones", "PavingRing"), dict(STONE, tone=0.36, tint=0.1, blotch=0.26, size=1.6, reach=0.7)),
    (("StoneBase", "StoneFace", "StonePier", "TowerStones", "StoneWall"), dict(STONE, dirt=0.3, dirt_high=1.6)),
    (("Chimney", "BareBricks", "Quoins"), dict(STONE, tone=0.32, tint=0.12)),
    (("Fountain", "Pedestal", "Meteor", "MonumentClaw"), dict(STONE, size=2.4, reach=1.8)),
    (("Boards", "Timber", "Window", "Shutter", "Door", "Barrel", "WoodCrate", "Trough", "Fence", "Bench", "Cart",
      "Wheel", "Stall", "Tray", "Sign", "Tool", "Firewood", "LogSeat", "Basket", "LampPost", "MillSail"), WOOD),
    (("FruitHeap", "BreadHeap", "Pumpkin", "Cabbage", "Books", "WallJars", "ClothBolts", "FoldedCloth", "GemHeap"),
     FOOD),
    (("PlasterLow",), dict(shadow=0, tone=0, blotch=0, extra=weathered(True))),
    (("PlasterHigh",), dict(shadow=0, tone=0, blotch=0, extra=weathered(False))),
    (("Papers",), dict(tone=0.34, tint=0.07, blotch=0.3, size=0.7, reach=0.4)),
]


def color(name, mesh):
    style = next((style for starts, style in PAINTS if name.startswith(starts)), CLOTH)
    if style is None:
        return False
    paint.paint(mesh, sum(map(ord, name)), **style)
    if style in (LEAVES, PETALS) and name != "RoofMoss":
        soften(mesh, name == "Ivy")
    return True


def soften(mesh, on_wall):
    """Lights a clump of leaves as one round, soft shape instead of as hundreds of flat facets."""
    points = [v.co.copy() for v in mesh.vertices]
    low = min(p.y for p in points)
    middle = sum(p.z for p in points) / len(points)
    normals = []
    for p, v in zip(points, mesh.vertices):
        if on_wall:
            out = Vector((noise.noise(p * 0.9) * 1.2, 0.5 + noise.noise(p * 0.9 + X * 9) * 1.2, -1))
        else:
            out = Vector((p.x * 0.12, p.y - low + 0.5, p.z - middle))
        own = v.normal if v.normal.dot(out) > 0 else -v.normal
        normals.append((out.normalized() * 0.68 + own * 0.32).normalized())
    mesh.normals_split_custom_set_from_vertices(normals)


kit.PAINT = color


if __name__ == "__main__":
    kit.main()
