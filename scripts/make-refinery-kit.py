"""Makes the refinery warehouse kit: one GLB per piece in meshes/refinery, plus
src/server/World/KitPieces.luau with the size of every piece.

Run it with Blender's Python module (pip install bpy):

    python scripts/make-refinery-kit.py             # every piece
    python scripts/make-refinery-kit.py Truss Belt  # only names starting so

All numbers are studs. X is right, Y is up and Z points to the back of the
plot, the same as the game. Every piece is one mesh with no texture: the game
gives it a Roblox material and color. Roblox allows 20,000 triangles a mesh.
"""

import math
import random
import sys
from pathlib import Path

import bpy  # first: it makes bmesh and mathutils importable
import bmesh
from mathutils import Matrix, Vector

REPO = Path(__file__).resolve().parent.parent
OUT = REPO / "meshes" / "refinery"
SIZES = REPO / "src" / "server" / "World" / "KitPieces.luau"
SOURCE, FOLDER = "make-refinery-kit.py", "meshes/refinery"
MAX_TRIANGLES = 15000
SHARP_ANGLE = 35  # degrees: edges sharper than this keep a hard corner

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


class Mesh:
    """Collects simple shapes into one mesh."""

    def __init__(self):
        self.bm = bmesh.new()

    def faces(self, points, faces, closed=False):
        """Adds faces by point number. `closed` shapes get their outsides worked out."""
        verts = [self.bm.verts.new(p) for p in points]
        made = [self.bm.faces.new([verts[i] for i in face]) for face in faces]
        if closed:
            self.outward(made)

    def outward(self, faces):
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)

    def box(self, center, size, bevel=0.0, rot=None):
        rot = rot or Matrix.Identity(3)
        half = [n / 2 for n in size]
        bevel = min(bevel, min(half) * 0.8)
        signs = [(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
        if bevel <= 0:
            number = {corner: i for i, corner in enumerate(signs)}
            points = [[c * h for c, h in zip(corner, half)] for corner in signs]
            faces = []
            for axis in range(3):
                for s in (-1, 1):
                    faces.append([number[c] for c in self.around(axis, s)])
        else:
            # Three points per corner, one on each side it touches.
            number, points = {}, []
            for corner in signs:
                for axis in range(3):
                    number[corner, axis] = len(points)
                    points.append([c * (h if k == axis else h - bevel)
                                   for k, (c, h) in enumerate(zip(corner, half))])
            faces = [[number[corner, axis] for axis in range(3)] for corner in signs]
            for axis in range(3):
                for s in (-1, 1):
                    faces.append([number[c, axis] for c in self.around(axis, s)])
                a, b = [k for k in range(3) if k != axis]
                for corner in signs:
                    if corner[axis] < 0:
                        far = tuple(-c if k == axis else c for k, c in enumerate(corner))
                        faces.append([number[corner, a], number[far, a], number[far, b], number[corner, b]])
        center = Vector(center)
        self.faces([center + rot @ Vector(p) for p in points], faces, True)

    @staticmethod
    def around(axis, sign):
        """The four corners of one side of a cube, in order."""
        corners = []
        for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            corner = [u, v]
            corner.insert(axis, sign)
            corners.append(tuple(corner))
        return corners

    def beam(self, a, b, width, height, up=Y):
        """A square bar from a to b. `height` is measured along `up`."""
        a, b = Vector(a), Vector(b)
        along = (b - a).normalized()
        side = along.cross(up)
        if side.length < 1e-4:
            side = along.cross(X)
        side.normalize()
        top = side.cross(along).normalized()
        rot = Matrix((side, top, -along)).transposed()
        self.box((a + b) / 2, (width, height, (b - a).length), 0, rot)

    def cyl(self, a, b, radius, sides=12, radius2=None, caps=True):
        a, b = Vector(a), Vector(b)
        rot = Z.rotation_difference(b - a).to_matrix().to_4x4()
        bmesh.ops.create_cone(
            self.bm, cap_ends=caps, segments=sides, radius1=radius,
            radius2=radius if radius2 is None else radius2, depth=(b - a).length,
            matrix=Matrix.Translation((a + b) / 2) @ rot)

    def bolt(self, at, normal, radius=0.13, height=0.12):
        at, normal = Vector(at), Vector(normal).normalized()
        self.cyl(at, at + normal * height, radius, 6)

    def pipe(self, points, radius, sides=10, bend=0.0, steps=5):
        """A round tube through the points, with rounded corners."""
        points = [Vector(p) for p in points]
        path = [points[0]]
        for i in range(1, len(points) - 1):
            p, a, b = points[i], points[i - 1], points[i + 1]
            if bend <= 0:
                path.append(p)
                continue
            start, end = p + (a - p).normalized() * bend, p + (b - p).normalized() * bend
            for s in range(steps + 1):
                t = s / steps
                path.append(start * (1 - t) ** 2 + p * 2 * t * (1 - t) + end * t * t)
        path.append(points[-1])
        rings, normal = [], None
        for i, p in enumerate(path):
            ahead = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
            ahead.normalize()
            if normal is None:
                normal = ahead.orthogonal().normalized()
            else:
                normal = (normal - ahead * normal.dot(ahead)).normalized()
            other = ahead.cross(normal)
            rings.append([self.bm.verts.new(p + (normal * math.cos(k / sides * math.tau)
                          + other * math.sin(k / sides * math.tau)) * radius) for k in range(sides)])
        made = [self.bm.faces.new(list(reversed(rings[0]))), self.bm.faces.new(rings[-1])]
        for r0, r1 in zip(rings, rings[1:]):
            for k in range(sides):
                made.append(self.bm.faces.new((r0[k], r0[(k + 1) % sides], r1[(k + 1) % sides], r1[k])))
        self.outward(made)

    def extrude(self, outline, length, place):
        """Pushes a closed 2D outline along `length`, centered. place(u, v, w) -> point."""
        n = len(outline)
        points = [place(u, v, w) for w in (-length / 2, length / 2) for u, v in outline]
        sides = [(k, (k + 1) % n, n + (k + 1) % n, n + k) for k in range(n)]
        self.faces(points, sides + [tuple(reversed(range(n))), tuple(range(n, 2 * n))], True)

    def revolve(self, profile, center=(0, 0, 0), sides=20, axis=Y):
        """Spins a list of (radius, height) around an axis. Ends should touch radius 0."""
        rot = Y.rotation_difference(axis).to_matrix()
        center = Vector(center)
        rings = []
        for r, h in profile:
            if r < 1e-5:
                rings.append([self.bm.verts.new(center + rot @ Vector((0, h, 0)))])
            else:
                rings.append([self.bm.verts.new(center + rot @ Vector(
                    (r * math.cos(k / sides * math.tau), h, r * math.sin(k / sides * math.tau))))
                    for k in range(sides)])
        made = []
        for a, b in zip(rings, rings[1:]):
            for k in range(sides):
                j = (k + 1) % sides
                ring = [a[k % len(a)], a[j % len(a)], b[j % len(b)], b[k % len(b)]]
                ring = list(dict.fromkeys(ring))
                if len(ring) >= 3:
                    made.append(self.bm.faces.new(ring))
        self.outward(made)


PIECES = {}
PAINT = None  # a kit can set a function here that colors a mesh's points, see paint.py


def piece(build):
    PIECES[build.__name__] = build
    return build


def sheet_outline(width, pitch, depth, thickness):
    """The zigzag cross-section of ribbed steel, as a closed outline."""
    top = []
    count = round(width / pitch)
    for i in range(count):
        x = -width / 2 + i * pitch
        top += [(x, -depth), (x + pitch * 0.3, -depth), (x + pitch * 0.45, depth), (x + pitch * 0.85, depth)]
    top.append((width / 2, -depth))
    return top + [(x, d - thickness) for x, d in reversed(top)]


# --- Walls and roof ------------------------------------------------------------


@piece
def WallSheet(m):  # 10 wide, 14 tall, middle of the sheet at the origin
    m.extrude(sheet_outline(10, 1.25, 0.24, 0.1), 14, lambda u, v, w: (u, w, v))
    for y in (-6.5, -2.2, 2.2, 6.5):
        for i in range(8):
            x = -5 + i * 1.25 + 0.81
            m.cyl((x, y, 0.23), (x, y, 0.27), 0.12, 8)
            m.bolt((x, y, 0.26), Z, 0.07, 0.07)
            m.cyl((x - 0.63, y, -0.33), (x - 0.63, y, -0.37), 0.12, 8)
    m.box((0, -6.93, 0.02), (10, 0.14, 0.66))
    m.box((0, 6.93, 0.02), (10, 0.14, 0.66))


@piece
def GableSheet(m):  # the whole 100 x 8 triangle under the roof, bottom at the origin
    pitch, depth = 1.25, 0.24

    def top(x):
        return max(0.02, 8 * (1 - abs(x) / 50))

    line = []
    for i in range(80):
        x = -50 + i * pitch
        line += [(x, -depth), (x + pitch * 0.3, -depth), (x + pitch * 0.45, depth), (x + pitch * 0.85, depth)]
    line.append((50, -depth))
    for (x0, z0), (x1, z1) in zip(line, line[1:]):
        for offset, flip in ((0, False), (-0.1, True)):
            quad = [(x0, 0, z0 + offset), (x1, 0, z1 + offset), (x1, top(x1), z1 + offset), (x0, top(x0), z0 + offset)]
            m.faces(quad, [(3, 2, 1, 0)] if flip else [(0, 1, 2, 3)])
    for side in (-1, 1):  # flashing under the roof edge
        m.beam((side * 50, 0.1, 0), (0, 8.1, 0), 0.9, 0.3)
        for i in range(24):
            x = side * (1 + i * 2)
            m.bolt((x, top(x) - 0.15, 0.4), Z, 0.08, 0.1)
    m.box((0, 0.12, 0), (100, 0.24, 0.72))


@piece
def RoofPanel(m):  # 25.4 along the slope (X), 20 along the hall (Z)
    m.box((0, 0, 0), (25.4, 0.14, 20))
    for i in range(11):
        z = -10 + i * 2
        z = max(-9.94, min(9.94, z))
        m.box((0, 0.24, z), (25.4, 0.36, 0.12))
        m.box((0, 0.44, z), (25.4, 0.1, 0.24))
        for k in range(5):
            m.box((-10.4 + k * 5.2, 0.16, z), (0.5, 0.22, 0.42))
    for i in range(10):  # shallow stiffening ribs between the seams
        m.box((0, 0.09, -9 + i * 2), (25.4, 0.08, 0.3))


@piece
def RoofSkylight(m):  # same footprint as RoofPanel, with a 16 x 12 window
    for z in (-8, 8):
        m.box((0, 0, z), (25.4, 0.14, 4))
    for x in (-10.35, 10.35):
        m.box((x, 0, 0), (4.7, 0.14, 12))
    for i in range(11):
        z = max(-9.94, min(9.94, -10 + i * 2))
        spans = [(0, 25.4)] if abs(z) >= 6 else [(-10.35, 4.7), (10.35, 4.7)]
        for x, w in spans:
            m.box((x, 0.24, z), (w, 0.36, 0.12))
            m.box((x, 0.44, z), (w, 0.1, 0.24))
    for z in (-6, 6):
        m.box((0, 0.35, z), (16.6, 0.9, 0.35), 0.05)
    for x in (-8.1, 8.1):
        m.box((x, 0.35, 0), (0.35, 0.9, 12.3), 0.05)
    for x in (-4, 0, 4):
        m.box((x, 0.62, 0), (0.24, 0.26, 12))
    m.box((0, 0.6, 0), (16, 0.2, 0.24))
    for x in (-8, -4, 0, 4, 8):
        for z in (-6, 6):
            m.bolt((x, 0.8, z), Y, 0.1, 0.08)


@piece
def RidgeVent(m):  # 20 long along Z, sits on the ridge line
    slope = 8 / 50
    for side in (-1, 1):
        m.beam((0, 0.35, 0), (side * 3.4, 0.35 - 3.4 * slope, 0), 20, 0.12)
        m.box((side * 1.5, 1.2, 0), (0.12, 0.2, 20))
        for i in range(4):
            m.box((side * 1.62, 0.55 + i * 0.4, 0), (0.55, 0.07, 19.8), 0,
                  Matrix.Rotation(side * -0.7, 3, "Z"))
        for i in range(6):
            m.box((side * 1.5, 1.1, -9.9 + i * 3.96), (0.25, 1.9, 0.2))
        m.beam((0, 2.75, 0), (side * 2.5, 2.05, 0), 20, 0.12)
        m.box((side * 2.5, 1.95, 0), (0.1, 0.3, 20))
    for z in (-9.95, 9.95):
        m.box((0, 1.2, z), (3, 1.9, 0.1))


@piece
def WindowBay(m):  # 20 wide, 6 tall frame around the glass, centered
    m.box((0, 2.8, 0), (20, 0.4, 1.0), 0.05)
    m.box((0, -2.75, 0), (20, 0.5, 1.2), 0.05)
    m.box((0, -2.95, 0), (20, 0.14, 1.7))
    for x in (-9.8, 9.8):
        m.box((x, 0, 0), (0.4, 5.4, 1.0), 0.05)
    for i in range(1, 10):
        heavy = i % 5 == 0
        m.box((-10 + i * 2, 0, 0), (0.36 if heavy else 0.16, 5.3, 0.7 if heavy else 0.34))
    for y in (-0.9, 0.95):
        m.box((0, y, 0), (19.6, 0.16, 0.34))
    for x in (-5, 5):  # opening sashes with latches and stays
        for y in (-0.9, 0.95):
            m.box((x, y, 0), (4.1, 0.28, 0.6))
        for s in (-2, 2):
            m.box((x + s, 0.02, 0), (0.28, 2.1, 0.6))
        m.box((x, -0.85, 0.4), (0.7, 0.16, 0.2))
        m.box((x, -0.85, -0.4), (0.7, 0.16, 0.2))
    for i in range(11):
        for z, n in ((0.5, Z), (-0.5, -Z)):
            m.bolt((-9.5 + i * 1.9, 2.8, z), n, 0.08, 0.07)


@piece
def Gutter(m):  # 20 long along Z. The wall is on the -X side
    outline = []
    for i in range(9):
        a = math.pi + i / 8 * math.pi
        outline.append((0.65 * math.cos(a), 0.65 * math.sin(a)))
    outline += [(0.75, 0.05), (0.75, 0.14), (0.58, 0.14)]
    for i in range(9):
        a = math.tau - i / 8 * math.pi
        outline.append((0.55 * math.cos(a), 0.55 * math.sin(a)))
    outline += [(-0.55, 0.3), (-0.65, 0.3)]
    m.extrude(outline, 20, lambda u, v, w: (u, v, -w))
    for i in range(7):
        z = -9.6 + i * 3.2
        m.box((-0.02, 0.1, z), (1.4, 0.08, 0.2))
        m.box((-0.7, -0.3, z), (0.1, 1.1, 0.24))
        m.pipe([(-0.68, -0.8, z), (0, -0.74, z), (0.7, -0.1, z)], 0.06, 6, 0.4, 3)
    for z in (-9.95, 9.95):
        m.cyl((0, 0, z - 0.05), (0, 0, z + 0.05), 0.68, 16)


@piece
def Downpipe(m):  # 34 tall from the ground. The wall is on the -X side
    m.pipe([(0.9, 34, 0), (0.9, 32.6, 0), (0, 31, 0), (0, 1.2, 0), (1.3, 0.4, 0)], 0.42, 12, 0.8, 5)
    for y in (3, 9, 15, 21, 27, 30.5):
        m.cyl((0, y - 0.16, 0), (0, y + 0.16, 0), 0.52, 12)
        m.box((-0.5, y, 0), (0.6, 0.26, 1.5))
        for z in (-0.6, 0.6):
            m.bolt((-0.24, y, z), X, 0.09, 0.1)
    for y in (12, 24):
        m.cyl((0, y - 0.35, 0), (0, y + 0.35, 0), 0.48, 12)
    m.revolve([(0, 34.1), (0.75, 34.1), (0.75, 33.7), (0.42, 33.1), (0, 33.1)], (0.9, 0, 0), 12)


# --- Steel frame -----------------------------------------------------------------


def i_beam(m, a, b, depth, width, flange, web, up):
    a, b, up = Vector(a), Vector(b), Vector(up)
    for side in (-1, 1):
        shift = up * side * (depth - flange) / 2
        m.beam(a + shift, b + shift, width, flange, up)
    m.beam(a, b, web, depth - flange * 1.5, up)


@piece
def Truss(m):  # one whole roof frame, 100 wide, eave line at the origin
    bottom = -2.4

    def top(x):
        return 8 * (1 - abs(x) / 50) - 0.75

    for z in (-0.3, 0.3):
        for side in (-1, 1):
            m.beam((side * 49.4, top(49.4), z), (0, top(0), z), 0.36, 0.7)
        m.box((0, bottom, z), (98.4, 0.6, 0.36))
    steps = [i * 6.15 for i in range(9)]
    for side in (-1, 1):
        for i, x in enumerate(steps):
            m.beam((side * x, bottom, 0), (side * x, top(x), 0), 0.3, 0.3, X)
            if i < 8:
                after = steps[i + 1]
                low, high = (x, after) if i % 2 == 0 else (after, x)
                for z in (-0.32, 0.32):
                    m.beam((side * low, bottom, z), (side * high, top(high), z), 0.12, 0.42, X)
            for y in (bottom + 0.35, top(x) - 0.3):
                m.box((side * x, y, 0), (1.9, 1.3, 0.14), 0.02)
                if i == 0 and side > 0:
                    continue
                for dx in (-0.6, 0, 0.6):
                    for z in (-1, 1):
                        m.bolt((side * x + dx, y, z * 0.48), Z * z, 0.12, 0.14)
        m.box((side * 49.2, -1.4, 0), (1.4, 2.6, 1.7), 0.04)
    for x in (-24.6, 24.6):  # splice plates
        for z in (-1, 1):
            m.box((x, bottom, z * 0.52), (3.2, 0.5, 0.1))
            for k in range(6):
                m.bolt((x - 1.25 + k * 0.5, bottom, z * 0.56), Z * z, 0.1, 0.1)


@piece
def Column(m):  # 33 tall, foot at the origin, flanges face X
    m.box((0, 0.12, 0), (3.2, 0.24, 3.0), 0.04)
    i_beam(m, (0, 0.2, 0), (0, 33, 0), 1.7, 1.5, 0.2, 0.16, X)
    for x in (-1.25, 1.25):
        for z in (-1.1, 1.1):
            m.cyl((x, 0.24, z), (x, 0.8, z), 0.1, 8)
            m.cyl((x, 0.24, z), (x, 0.3, z), 0.24, 10)
            m.bolt((x, 0.3, z), Y, 0.18, 0.2)
    for side in (-1, 1):
        m.faces([(side * 0.85, 0.24, -0.07), (side * 1.5, 0.24, -0.07), (side * 0.85, 1.7, -0.07),
                 (side * 0.85, 0.24, 0.07), (side * 1.5, 0.24, 0.07), (side * 0.85, 1.7, 0.07)],
                [(0, 2, 1), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)], True)
        for y in (1.8, 13, 20, 26.5, 32.7):
            m.box((0, y, side * 0.42), (1.3, 0.14, 0.66))
        m.box((side * 0.9, 16.5, 0), (0.12, 3.6, 1.4))
        for k in range(5):
            for z in (-0.45, 0.45):
                m.bolt((side * 0.95, 15.1 + k * 0.7, z), X * side, 0.11, 0.13)
    m.box((0, 33.05, 0), (2.4, 0.2, 2.0), 0.03)


@piece
def Girt(m):  # wall rail, a 20 long C-channel along Z. The wall is on the -X side
    c = [(-0.4, -0.45), (0.4, -0.45), (0.4, -0.2), (0.3, -0.2), (0.3, -0.35), (-0.3, -0.35),
         (-0.3, 0.35), (0.3, 0.35), (0.3, 0.2), (0.4, 0.2), (0.4, 0.45), (-0.4, 0.45)]
    m.extrude(c, 19.6, lambda u, v, w: (u, v, -w))
    for z in (-9.3, 9.3):
        m.box((0.05, 0, z), (0.6, 1.3, 0.12))
        for y in (-0.2, 0.2):
            m.bolt((-0.28, y, z * 0.97), X, 0.09, 0.12)


@piece
def Purlin(m):  # roof rail, a 20 long Z-section along Z
    s = [(-0.45, 0.5), (-0.45, 0.3), (-0.36, 0.3), (-0.36, 0.41), (-0.05, 0.41), (-0.05, -0.5), (0.45, -0.5),
         (0.45, -0.3), (0.36, -0.3), (0.36, -0.41), (0.05, -0.41), (0.05, 0.5)]
    m.extrude(s, 20, lambda u, v, w: (u, v, w))
    for z in (-9.6, 9.6):
        m.box((0.12, -0.05, z), (0.12, 0.9, 0.5))
        for y in (-0.2, 0.15):
            m.bolt((0.17, y, z), X, 0.08, 0.1)


@piece
def CrossBrace(m):  # rods with turnbuckles across a 20 x 14 bay, in the YZ plane
    for side in (-1, 1):
        a, b = Vector((side * 0.12, -6.6, side * -9.4)), Vector((side * 0.12, 6.6, side * 9.4))
        m.cyl(a, b, 0.1, 8)
        way = (b - a).normalized()
        mid = a + (b - a) * 0.36
        for off in (-0.13, 0.13):
            m.beam(mid - way + X * off, mid + way + X * off, 0.08, 0.22)
        for end in (-1, 1):
            m.cyl(mid + way * end, mid + way * (end + 0.25), 0.2, 8)
        for p in (a, b):
            m.box(p, (0.14, 1.2, 1.0), 0.02)
            m.bolt(p + X * side * 0.05, X * side, 0.16, 0.16)


# --- Doors ------------------------------------------------------------------------


@piece
def DoorFrame(m):  # roll-up door for a 22 x 20 opening. Floor level at the origin, inside is +Z
    for side in (-1, 1):
        x = side * 11.35
        m.box((x, 10, 0), (0.7, 20, 1.3), 0.05)
        m.box((side * 10.95, 10, 0.35), (0.14, 20, 0.6))
        m.box((side * 10.95, 10, -0.2), (0.14, 20, 0.14))
        for i in range(10):
            for z, n in ((0.65, Z), (-0.65, -Z)):
                m.bolt((x, 1 + i * 2, z), n, 0.1, 0.09)
        m.box((x, 21.2, 1.7), (0.3, 3.2, 3.0), 0.1)
    m.box((0, 20.35, 0), (23.4, 0.7, 1.3), 0.05)
    hood = [(0.2, 20.0), (2.4, 20.0), (3.0, 20.6), (3.0, 22.0), (2.2, 22.8), (0.2, 22.8)]
    m.extrude(hood, 22.4, lambda u, v, w: (w, v, u))
    for x in (-7.4, 0, 7.4):
        m.extrude([(z + (0.08 if z > 1 else 0), y + (0.08 if y > 21 else -0.04)) for z, y in hood], 0.3,
                  lambda u, v, w, x=x: (w + x, v, u))
    m.box((12.3, 21.6, 1.8), (1.4, 1.5, 1.8), 0.12)  # motor and gearbox
    m.cyl((12.4, 20.9, 1.8), (12.4, 19.4, 1.8), 0.55, 14)
    for i in range(5):
        m.cyl((12.4, 20.6 - i * 0.24, 1.8), (12.4, 20.5 - i * 0.24, 1.8), 0.66, 14)
    for z in (1.5, 2.1):  # hand chain
        m.cyl((12.95, 20.9, z), (12.95, 4.5, z), 0.05, 6)
    m.box((12.5, 5.6, 0.8), (0.9, 1.5, 0.5), 0.05)  # push-button box
    m.pipe([(12.5, 6.3, 0.8), (12.5, 18.4, 0.8), (12.4, 19.6, 1.4)], 0.08, 6, 0.4, 3)
    for k in range(3):
        m.cyl((12.5, 5.15 + k * 0.42, 1.05), (12.5, 5.15 + k * 0.42, 1.15), 0.14, 10)


@piece
def DoorCurtain(m):  # the rolled-up door, 21.8 wide, hangs 3 below the origin
    outline = []
    for i in range(6):
        y = -i * 0.45
        outline += [(-0.06, y), (0.12, y - 0.1), (0.16, y - 0.22), (0.12, y - 0.34), (-0.06, y - 0.44)]
    back = [(u - 0.1, v) for u, v in reversed(outline)]
    m.extrude(outline + back, 21.8, lambda u, v, w: (w, v, u))
    m.box((0, -2.85, 0), (21.8, 0.36, 0.5), 0.05)
    for x in (-6, 6):
        m.pipe([(x - 0.5, -2.8, -0.2), (x - 0.5, -2.8, -0.6), (x + 0.5, -2.8, -0.6), (x + 0.5, -2.8, -0.2)],
               0.07, 6, 0.15, 3)


@piece
def ManDoor(m):  # small steel door, 4.4 x 8, floor level at the origin, outside is -Z
    for x in (-2.1, 2.1):
        m.box((x, 4, 0), (0.4, 8, 0.9), 0.04)
    m.box((0, 7.85, 0), (4.6, 0.4, 0.9), 0.04)
    m.box((0, 0.08, 0), (4.4, 0.16, 1.2))
    m.box((0, 3.9, 0), (3.8, 7.5, 0.7), 0.03)
    for z in (-0.38, 0.38):
        m.box((0, 0.8, z), (3.3, 1.1, 0.06))
        for x in (-0.95, 0.95):
            m.box((x, 5.9, z), (0.14, 2.0, 0.12))
        for y in (4.9, 6.9):
            m.box((0, y, z), (2.04, 0.14, 0.12))
        m.box((-1.4, 3.7, z), (0.4, 0.9, 0.1))
        m.pipe([(-1.4, 3.7, z), (-1.4, 3.7, z * 1.7), (-0.7, 3.7, z * 1.7)], 0.07, 6, 0.1, 2)
    for y in (1.2, 3.9, 6.6):
        m.cyl((1.9, y - 0.3, -0.42), (1.9, y + 0.3, -0.42), 0.09, 8)
    m.box((0.6, 7.3, 0.5), (1.3, 0.35, 0.35), 0.04)
    m.beam((0, 7.3, 0.7), (1.3, 7.6, 0.62), 0.08, 0.16)
    m.box((0, 8.6, -0.9), (5.2, 0.12, 1.9))
    for x in (-2.3, 2.3):
        m.beam((x, 7.9, -0.35), (x, 8.55, -1.7), 0.12, 0.12)


# --- On the walls and roof -----------------------------------------------------------


@piece
def VentBase(m):  # roof ventilator base, stands on the origin
    m.box((0, 0.1, 0), (3.6, 0.2, 3.6), 0.03)
    m.revolve([(0, 0.2), (1.45, 0.2), (1.1, 1.0), (1.1, 1.9), (1.25, 1.9), (1.25, 2.1), (0, 2.1)], (0, 0, 0), 24)
    for x in (-1.5, 1.5):
        for z in (-1.5, 0, 1.5):
            m.bolt((x, 0.2, z), Y, 0.1, 0.09)


@piece
def VentTurbine(m):  # the ball that turns on a VentBase, centered
    count = 18
    for k in range(count):
        a = k / count * math.tau
        points, faces = [], []
        for i in range(7):
            t = -1 + i / 3
            r = 0.75 + 0.75 * math.sqrt(max(0, 1 - t * t))
            y = t * 1.05
            points += [(r * math.cos(a), y, r * math.sin(a)),
                       ((r - 0.22) * math.cos(a + 0.3), y, (r - 0.22) * math.sin(a + 0.3))]
        for i in range(6):
            j = i * 2
            faces += [(j, j + 1, j + 3, j + 2)]
        m.faces(points, faces)
        m.faces(points, [tuple(reversed(f)) for f in faces])
    m.revolve([(0, 1.2), (0.5, 1.15), (0.95, 1.02), (0.95, 0.95), (0, 0.95)], (0, 0, 0), 20)
    m.revolve([(0, -0.95), (0.95, -0.95), (0.95, -1.05), (0, -1.05)], (0, 0, 0), 20)


@piece
def ExhaustFan(m):  # wall fan housing 5 x 5, outside is -Z
    for s in (-1, 1):
        m.box((s * 2.35, 0, 0), (0.3, 5, 1.6), 0.04)
        m.box((0, s * 2.35, 0), (5, 0.3, 1.6), 0.04)
    for i in range(7):  # half open shutters outside
        m.box((0, -1.95 + i * 0.65, -0.75), (4.4, 0.06, 0.62), 0, Matrix.Rotation(0.75, 3, "X"))
    for r in (0.7, 1.25, 1.8, 2.2):  # round wire guard inside
        ring = [(r * math.cos(k / 24 * math.tau), r * math.sin(k / 24 * math.tau), 0.72) for k in range(25)]
        m.pipe(ring, 0.04, 5)
    for k in range(8):
        a = k / 8 * math.tau
        m.beam((0.3 * math.cos(a), 0.3 * math.sin(a), 0.74), (2.25 * math.cos(a), 2.25 * math.sin(a), 0.74), 0.06, 0.06)
    m.cyl((0, 0, 0.1), (0, 0, 0.75), 0.42, 14)
    for x in (-2.35, 2.35):
        for y in (-2.1, 0, 2.1):
            m.bolt((x, y, 0.8), Z, 0.09, 0.08)


@piece
def FanBlades(m):  # 5 twisted blades, 4 across, turns around Z
    m.cyl((0, 0, -0.25), (0, 0, 0.25), 0.4, 14)
    for k in range(5):
        a = k / 5 * math.tau
        points = []
        for r, w, twist in ((0.35, 0.35, 0.8), (1.0, 0.6, 0.6), (1.6, 0.75, 0.45), (2.0, 0.6, 0.35)):
            for s in (-1, 1):
                b = a + s * w / r / 2 * 0.9
                points.append((r * math.cos(b), r * math.sin(b), s * w * 0.5 * math.tan(twist) * 0.5))
        quads = [(0, 1, 3, 2), (2, 3, 5, 4), (4, 5, 7, 6)]
        m.faces(points, quads)
        m.faces([(x, y, z - 0.05) for x, y, z in points], [tuple(reversed(q)) for q in quads])


@piece
def WallLamp(m):  # gooseneck lamp. The wall is at the origin on the -X side
    m.cyl((0, 0, 0), (0.15, 0, 0), 0.45, 14)
    m.pipe([(0.1, 0, 0), (0.7, 0, 0), (0.7, 1.7, 0), (3, 1.7, 0), (3, 0.7, 0)], 0.1, 8, 0.6, 5)
    m.revolve([(0, 0.9), (0.32, 0.9), (0.36, 0.45), (0.7, 0.2), (1.35, -0.25), (1.45, -0.45), (1.38, -0.45),
               (1.28, -0.28), (0.6, 0.08), (0, 0.12)], (3, 0, 0), 20)


@piece
def PowerBox(m):  # electrical cabinet, 5 wide, 6.5 tall. The wall is on the +Z side
    m.box((0, 3.6, 0), (5, 6.2, 1.8), 0.08)
    m.box((0, 0.25, 0), (4.6, 0.5, 1.5))
    m.box((0, 6.8, -0.15), (5.4, 0.16, 2.3), 0.03)
    for x in (-1.24, 1.24):
        m.box((x, 3.6, -0.93), (2.3, 5.7, 0.1), 0.03)
        for i in range(6):
            m.box((x, 1.3 + i * 0.2, -1.0), (1.5, 0.08, 0.1), 0, Matrix.Rotation(0.5, 3, "X"))
        for y in (1.4, 3.6, 5.8):
            m.cyl((x * 1.92, y - 0.22, -0.95), (x * 1.92, y + 0.22, -0.95), 0.08, 8)
    m.box((0.32, 3.6, -1.02), (0.22, 0.9, 0.12))
    m.beam((0.32, 3.75, -1.15), (0.32, 3.2, -1.2), 0.1, 0.14, Z)
    for x, r in ((-1.6, 0.26), (-0.9, 0.18), (0.4, 0.26), (1.5, 0.18)):
        m.cyl((x, 6.8, 0.35), (x, 11, 0.35), r, 10)
        m.cyl((x, 6.85, 0.35), (x, 7.15, 0.35), r * 1.4, 6)
    for y in (8.4, 10.4):
        m.box((0, y, 0.5), (4.2, 0.18, 0.16))


@piece
def CageLadder(m):  # 38 tall roof ladder with a safety cage. The wall is on the +Z side
    for x in (-0.9, 0.9):
        m.box((x, 19, 0), (0.14, 38, 0.36))
        for i in range(8):
            m.box((x, 2 + i * 4.8, 0.5), (0.12, 0.3, 1.0))
    for i in range(37):
        m.cyl((-0.9, 1 + i, 0), (0.9, 1 + i, 0), 0.07, 6)

    def hoop(y):
        points = [(-0.9, y, 0)]
        for k in range(9):
            a = math.pi + k / 8 * math.pi
            points.append((1.3 * math.cos(a), y, -1.3 + 1.3 * math.sin(a)))
        return points + [(0.9, y, 0)]

    for i in range(10):
        p = hoop(8 + i * 3.3)
        for a, b in zip(p, p[1:]):
            m.beam(a, b, 0.06, 0.3)
    for k in (1, 3, 5, 7, 9):
        x, _, z = hoop(0)[k]
        m.box((x, 22.85, z), (0.16, 29.9, 0.1))


@piece
def Bollard(m):  # 4 tall steel post, foot at the origin
    m.cyl((0, 0, 0), (0, 0.14, 0), 0.95, 20)
    m.revolve([(0, 0.1), (0.5, 0.1), (0.5, 3.6), (0.46, 3.8), (0.3, 3.96), (0, 4.02)], (0, 0, 0), 20)
    m.cyl((0, 0.14, 0), (0, 0.3, 0), 0.62, 20)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        m.bolt((0.76 * math.cos(a), 0.14, 0.76 * math.sin(a)), Y, 0.12, 0.14)


@piece
def HighBay(m):  # hanging warehouse lamp, hook at the origin
    m.pipe([(0, 0, 0), (0, -0.5, 0)], 0.08, 6)
    m.box((0, -0.75, 0), (0.7, 0.5, 0.7), 0.06)
    m.cyl((0, -1.0, 0), (0, -2.2, 0), 0.62, 16)
    for k in range(16):
        a = k / 16 * math.tau
        m.box((0.75 * math.cos(a), -1.6, 0.75 * math.sin(a)), (0.4, 1.1, 0.06), 0, Matrix.Rotation(-a, 3, "Y"))
    m.revolve([(0, -2.1), (0.7, -2.1), (1.2, -2.6), (2.0, -3.7), (2.15, -3.75), (2.15, -3.95), (2.0, -3.95),
               (1.1, -2.75), (0.6, -2.3), (0, -2.3)], (0, 0, 0), 28)
    m.pipe([(0.35, -0.8, 0), (0.9, -0.9, 0), (0.9, -1.6, 0), (0.62, -1.7, 0)], 0.06, 6, 0.2, 3)


@piece
def Chimney(m):  # 50 tall steel stack, foot at the origin
    m.box((0, 0.6, 0), (7.4, 1.2, 7.4), 0.1)
    m.cyl((0, 1.2, 0), (0, 1.5, 0), 3.0, 28)
    r = 2.1
    m.revolve([(0, 1.4), (r, 1.4), (r, 48.6), (r + 0.14, 48.6), (r + 0.14, 49), (r - 0.2, 49), (r - 0.2, 46), (0, 46)],
              (0, 0, 0), 28)
    for k in range(12):
        a = k / 12 * math.tau
        c, s = math.cos(a), math.sin(a)
        m.box((c * 2.5, 2.3, s * 2.5), (0.9, 1.6, 0.12), 0, Matrix.Rotation(-a, 3, "Y"))
        m.bolt((2.75 * math.cos(a + 0.26), 1.5, 2.75 * math.sin(a + 0.26)), Y, 0.16, 0.26)
    for y in (11, 21, 31, 41):
        m.cyl((0, y - 0.24, 0), (0, y + 0.24, 0), r + 0.32, 28)
        for k in range(16):
            a = k / 16 * math.tau
            m.bolt((2.28 * math.cos(a), y + 0.24, 2.28 * math.sin(a)), Y, 0.09, 0.1)
    for x in (-0.6, 0.6):
        m.box((x, 25, -r - 0.7), (0.12, 47, 0.24))
        for y in (4, 12, 20, 28, 36, 44):
            m.box((x, y, -r - 0.3), (0.1, 0.2, 0.9))
    for i in range(46):
        m.cyl((-0.6, 2 + i, -r - 0.7), (0.6, 2 + i, -r - 0.7), 0.06, 5)
    m.revolve([(0, 50.6), (2.7, 49.9), (2.7, 49.8), (0, 50.3)], (0, 0, 0), 28)
    for k in range(4):
        a = k / 4 * math.tau + 0.4
        m.beam((2.05 * math.cos(a), 48.6, 2.05 * math.sin(a)), (2.05 * math.cos(a), 50.1, 2.05 * math.sin(a)), 0.12, 0.12, X)


# --- Belt ---------------------------------------------------------------------------


@piece
def BeltFrame(m):  # an 11 long stretch of conveyor along Z. Belt surface is 3 above the origin
    for side in (-1, 1):
        x = side * 3.42
        rail = [(0, -0.65), (0.34, -0.65), (0.34, -0.53), (0.12, -0.53), (0.12, 0.53), (0.34, 0.53), (0.34, 0.65),
                (0, 0.65)]
        if side < 0:
            rail = [(-u, v) for u, v in reversed(rail)]
        m.extrude(rail, 11, lambda u, v, w, x=x: (x + u, 2.75 + v, w))
        m.box((side * 3.2, 3.5, 0), (0.12, 0.5, 11))  # skirt that keeps ore on the belt
        for i in range(6):
            z = -4.6 + i * 1.84
            m.box((x + side * 0.16, 2.75, z), (0.12, 0.7, 0.5))
            m.bolt((x + side * 0.2, 2.85, z), X * side, 0.12, 0.14)
        for z in (-3.6, 3.6):
            m.box((x + side * 0.05, 1.1, z), (0.32, 2.1, 0.6), 0.03)
            m.box((x + side * 0.1, 0.08, z), (1.1, 0.16, 1.3), 0.02)
            for dz in (-0.45, 0.45):
                m.bolt((x + side * 0.45, 0.16, z + dz), Y, 0.1, 0.14)
        m.beam((x, 0.4, -3.6), (x, 2.0, 0), 0.12, 0.26)
        m.beam((x, 0.4, 3.6), (x, 2.0, 0), 0.12, 0.26)
    for z in (-3.6, 3.6):
        m.box((0, 0.7, z), (6.8, 0.3, 0.3))
        m.beam((-3.3, 0.8, z), (3.3, 2.1, z), 0.12, 0.24)


@piece
def BeltRollers(m):  # the rollers that go with a BeltFrame
    for i in range(6):
        z = -4.6 + i * 1.84
        m.revolve([(0, -3.0), (0.3, -3.0), (0.36, -2.9), (0.36, 2.9), (0.3, 3.0), (0, 3.0)], (0, 1.92, z), 14, X)
        m.cyl((-3.4, 1.92, z), (3.4, 1.92, z), 0.1, 8)
    for z in (-2.8, 2.8):
        m.cyl((-3.0, 1.1, z), (3.0, 1.1, z), 0.28, 12)


@piece
def BeltDrive(m):  # drum, gearbox and motor at the end of the belt, drum center at the origin
    m.revolve([(0, -3.2), (0.62, -3.2), (0.7, -3.1), (0.7, 3.1), (0.62, 3.2), (0, 3.2)], (0, 0, 0), 24, X)
    m.cyl((-3.9, 0, 0), (4.6, 0, 0), 0.22, 12)
    for side in (-1, 1):
        m.box((side * 3.65, 0, 0), (0.5, 0.9, 1.1), 0.08)
        m.cyl((side * 3.35, 0, 0), (side * 4.0, 0, 0), 0.36, 14)
        for z in (-0.4, 0.4):
            m.bolt((side * 3.9, 0.25, z), X * side, 0.08, 0.1)
    m.box((4.9, 0, 0), (1.2, 1.5, 1.5), 0.12)
    m.cyl((4.9, 0, 0.7), (4.9, 0, 1.1), 0.62, 18)
    m.cyl((4.9, 0, 1.1), (4.9, 0, 3.1), 0.55, 18)
    for k in range(18):
        a = k / 18 * math.tau
        m.box((4.9 + 0.6 * math.cos(a), 0.6 * math.sin(a), 2.0), (0.24, 0.05, 1.6), 0, Matrix.Rotation(a, 3, "Z"))
    m.cyl((4.9, 0, 3.05), (4.9, 0, 3.45), 0.66, 18)
    m.box((4.9, 0.75, 2.0), (0.6, 0.35, 0.7), 0.05)
    m.box((4.9, -1.5, 1.2), (1.6, 1.6, 3.4), 0.05)


# --- Yard ----------------------------------------------------------------------------


@piece
def FencePanel(m):  # chain-link fence, 10 wide, 7 tall, along X
    for x in (-5, 5):
        m.cyl((x, 0, 0), (x, 7.1, 0), 0.16, 10)
        m.cyl((x, 7.1, 0), (x, 7.25, 0), 0.2, 10, 0.08)
    for y in (0.35, 6.85):
        m.cyl((-5, y, 0), (5, y, 0), 0.1, 8)
    low, high, gap = 0.35, 6.85, 0.5
    tall = high - low
    k = -5 - tall + gap / 2
    while k < 5:
        x0, x1 = max(-5, k), min(5, k + tall)
        if x1 - x0 > 0.2:
            for flip in (1, -1):
                m.cyl((flip * x0, low + x0 - k, 0.02 * flip), (flip * x1, low + x1 - k, 0.02 * flip), 0.03, 3, None, False)
        k += gap


@piece
def GateLeaf(m):  # sliding gate, 15 wide, 7 tall, along X, on wheels
    for x in (-7.4, 0, 7.4):
        m.box((x, 3.7, 0), (0.24, 6.4, 0.24), 0.03)
    for y in (0.6, 6.8):
        m.box((0, y, 0), (15, 0.26, 0.26), 0.03)
    for x in (-7.4, 0):
        m.beam((x, 0.7, 0), (x + 7.4, 6.7, 0), 0.1, 0.16)
    for i in range(29):
        x = -7 + i * 0.5
        m.cyl((x, 0.6, 0), (x, 6.8, 0), 0.05, 6)
    for x in (-6, 6):
        m.cyl((x, 0.3, -0.12), (x, 0.3, 0.12), 0.32, 16)
        m.box((x, 0.5, 0), (0.7, 0.3, 0.4))
    m.box((7.4, 3.4, -0.2), (0.5, 0.9, 0.3), 0.04)


@piece
def DrainGrate(m):  # trench drain, 10 long along X, top just above the origin
    for z in (-0.6, 0.6):
        m.box((0, 0.03, z), (10, 0.1, 0.16))
    for i in range(41):
        m.box((-4.95 + i * 0.2475, 0.02, 0), (0.09, 0.08, 1.1))


def blob(m, rng, radius, stretch=1.0, center=(0, 0), points=22):
    phase = [rng.uniform(0, math.tau) for _ in range(4)]
    ring = []
    for k in range(points):
        a = k / points * math.tau
        r = radius * (1 + 0.2 * math.sin(2 * a + phase[0]) + 0.13 * math.sin(3 * a + phase[1])
                      + 0.09 * math.sin(5 * a + phase[2]) + 0.05 * math.sin(9 * a + phase[3]))
        ring.append((center[0] + r * math.cos(a) * stretch, 0, center[1] + r * math.sin(a)))
    m.extrude([(x, z) for x, _, z in ring], 0.02, lambda u, v, w: (u, 0.01 + w, v))


@piece
def Stain(m):  # an oil stain with drips, about 6 across, flat on the floor
    rng = random.Random(4)
    blob(m, rng, 2.1, 1.25)
    for _ in range(11):
        a, d = rng.uniform(0, math.tau), rng.uniform(2.6, 3.6)
        blob(m, rng, rng.uniform(0.08, 0.32), 1, (d * 1.1 * math.cos(a), d * math.sin(a)), 10)


@piece
def Crack(m):  # a branching crack in the concrete, about 10 long
    rng = random.Random(9)

    def run(x, z, heading, count, width):
        for i in range(count):
            step = rng.uniform(0.4, 0.8)
            turn = heading + rng.uniform(-0.7, 0.7)
            nx, nz = x + math.cos(turn) * step, z + math.sin(turn) * step
            w = width * (1 - i / count * 0.8)
            m.beam((x, 0.01, z), (nx, 0.01, nz), w, 0.02)
            x, z = nx, nz
            if width > 0.06 and rng.random() < 0.24:
                run(x, z, heading + rng.choice((-1, 1)) * rng.uniform(0.6, 1.1), 5, width * 0.6)

    run(-5, 0, 0, 17, 0.1)


@piece
def TireMarks(m):  # two tire tracks, 18 long along Z, flat on the floor
    for x in (-2.6, 2.6):
        for i in range(72):
            z = -9 + i * 0.25
            bend = 0.35 * math.sin(z * 0.22)
            for s in (-0.42, 0, 0.42):
                m.box((x + bend + s, 0.01, z + abs(s) * 0.3), (0.34, 0.02, 0.15), 0,
                      Matrix.Rotation(s * 0.9, 3, "Y"))


# --- Machines -------------------------------------------------------------------------
# Each stands on the origin with the belt running through it along Z.


def plate_bolts(m, x, y0, y1, z0, z1, gap=1.2, side=1):
    """Bolts around the edge of a plate that faces X."""
    ny, nz = max(1, round((y1 - y0) / gap)), max(1, round((z1 - z0) / gap))
    spots = [(y0 + (y1 - y0) * i / ny, z) for i in range(ny + 1) for z in (z0, z1)]
    spots += [(y, z0 + (z1 - z0) * i / nz) for i in range(1, nz) for y in (y0, y1)]
    for y, z in spots:
        m.bolt((x, y, z), X * side, 0.11, 0.11)


@piece
def HopperShell(m):  # square funnel, 12.4 wide at the rim (y 12.6), throat at y 6.4
    def ring(half, y):
        return [(-half, y, -half), (half, y, -half), (half, y, half), (-half, y, half)]

    points = ring(2.2, 6.6) + ring(6, 12.4) + ring(5.8, 12.4) + ring(2.0, 6.6)
    faces = []
    for a, b in ((0, 4), (4, 8), (8, 12), (12, 0)):
        for k in range(4):
            j = (k + 1) % 4
            faces.append((a + k, a + j, b + j, b + k))
    m.faces(points, faces, True)
    for s in (-1, 1):
        for y, half, w in ((12.4, 6.05, 0.7), (9.6, 4.25, 0.35), (6.6, 2.3, 0.6)):
            m.box((s * half, y, 0), (w, 0.35, half * 2 + w), 0.03)
            m.box((0, y, s * half), (half * 2 + w, 0.35, w), 0.03)
        for k in (-1, 0, 1):  # ribs down each side
            m.beam((s * 6.05, 12.3, k * 3.6), (s * 2.3, 6.7, k * 1.35), 0.16, 0.5, X)
            m.beam((k * 3.6, 12.3, s * 6.05), (k * 1.35, 6.7, s * 2.3), 0.16, 0.5, Z)
        for k in range(9):
            m.bolt((s * 6.1, 12.57, -5.6 + k * 1.4), Y, 0.13, 0.13)
            m.bolt((-5.6 + k * 1.4, 12.57, s * 6.1), Y, 0.13, 0.13)
    m.box((0, 5.9, 0), (4.8, 1.3, 4.8), 0.08)  # gate box and slide
    m.box((2.9, 5.9, 0), (1.6, 0.35, 3.4), 0.04)
    m.cyl((3.6, 5.9, 0), (4.4, 5.9, 0), 0.24, 10)


@piece
def HopperFrame(m):  # legs, braces and a service walkway for the hopper
    for x in (-5.9, 5.9):
        for z in (-5.2, 5.2):
            i_beam(m, (x, 0.2, z), (x, 12.1, z), 0.95, 0.95, 0.14, 0.12, X)
            m.box((x, 0.12, z), (1.8, 0.24, 1.8), 0.03)
            for dx in (-0.65, 0.65):
                for dz in (-0.65, 0.65):
                    m.bolt((x + dx, 0.24, z + dz), Y, 0.13, 0.2)
        m.beam((x, 4.6, -5.2), (x, 4.6, 5.2), 0.3, 0.55)
        m.beam((x, 0.8, -5.0), (x, 4.4, 5.0), 0.14, 0.34, X)
        m.beam((x, 0.8, 5.0), (x, 4.4, -5.0), 0.14, 0.34, X)
        for z in (-4.9, 4.9):
            m.beam((x, 8.2, z), (x * 0.75, 10.2, z * 0.75), 0.2, 0.3)
        m.box((x, 2.6, 0), (0.18, 0.9, 0.9), 0.02)
    for z in (-5.2, 5.2):
        m.beam((-5.9, 8.4, z), (5.9, 8.4, z), 0.3, 0.55)
    # Walkway and handrail along the +X side, with a ladder.
    m.box((7.6, 8.4, 0), (2.6, 0.16, 11.6))
    for i in range(24):
        m.box((7.6, 8.5, -5.6 + i * 0.487), (2.5, 0.06, 0.1))
    for z in (-5.7, -1.9, 1.9, 5.7):
        m.box((8.8, 9.95, z), (0.14, 2.9, 0.14))
        m.beam((6.2, 6.6, z), (8.6, 8.3, z), 0.14, 0.2)
    for y in (9.9, 11.3):
        m.cyl((8.8, y, -5.7), (8.8, y, 5.7), 0.09, 8)
    m.box((8.85, 8.7, 0), (0.06, 0.5, 11.5))
    for z in (-5.6, -4.2):
        m.box((9.1, 5.3, z), (0.16, 10.6, 0.16))
    for i in range(9):
        m.cyl((9.1, 0.9 + i, -5.6), (9.1, 0.9 + i, -4.2), 0.07, 6)


@piece
def OreChute(m):  # tube from the roof. Its mouth is at the origin, 14 tall
    m.revolve([(1.9, 0), (2.7, 0), (2.7, 0.4), (2.2, 1.6), (2.2, 14), (0, 14)], (0, 0, 0), 28)
    m.revolve([(1.9, 0), (1.9, 0.6), (0, 0.6)], (0, 0, 0), 28)
    for y in (4.4, 9.2):
        m.cyl((0, y - 0.22, 0), (0, y + 0.22, 0), 2.62, 28)
        for k in range(16):
            a = k / 16 * math.tau
            m.bolt((2.42 * math.cos(a), y + 0.22, 2.42 * math.sin(a)), Y, 0.11, 0.12)
    for k in range(4):
        a = k / 4 * math.tau + 0.4
        m.beam((2.3 * math.cos(a), 9.4, 2.3 * math.sin(a)), (5.4 * math.cos(a), 13.8, 5.4 * math.sin(a)), 0.14, 0.14)
    m.box((0, 6.8, -2.3), (1.6, 2.2, 0.3), 0.05)


@piece
def Silo(m):  # 6.4 across, 19 tall storage silo on legs
    r = 3.2
    wall = [(0, 2.6), (0.7, 2.6), (0.7, 3.2), (r, 6.2)]
    for i in range(12):
        y = 6.2 + i * 0.9
        wall += [(r, y + 0.2), (r + 0.09, y + 0.45), (r, y + 0.7)]
    wall += [(r, 17), (r + 0.12, 17.05), (0.9, 18.6), (0.9, 19), (0, 19)]
    m.revolve(wall, (0, 0, 0), 32)
    for k in range(6):
        a = k / 6 * math.tau
        c, s = math.cos(a), math.sin(a)
        m.beam((c * 3.1, 0.1, s * 3.1), (c * 3.1, 7.6, s * 3.1), 0.5, 0.5, X)
        m.box((c * 3.1, 0.1, s * 3.1), (1.2, 0.2, 1.2), 0.02)
        b = (k + 1) / 6 * math.tau
        m.beam((c * 3.1, 0.8, s * 3.1), (math.cos(b) * 3.1, 4.6, math.sin(b) * 3.1), 0.14, 0.2)
        m.beam((c * 3.1, 5.0, s * 3.1), (math.cos(b) * 3.1, 5.0, math.sin(b) * 3.1), 0.3, 0.3)
    for y in (6.3, 11.6, 16.9):
        m.cyl((0, y - 0.14, 0), (0, y + 0.14, 0), r + 0.2, 32)
    m.cyl((0, 1.7, 0), (0, 2.7, 0), 0.55, 14)
    for x in (-0.6, 0.6):
        m.box((x, 9.6, -r - 0.5), (0.12, 17.6, 0.2))
    for i in range(17):
        m.cyl((-0.6, 1.4 + i, -r - 0.5), (0.6, 1.4 + i, -r - 0.5), 0.06, 5)
    for k in range(16):
        a = k / 16 * math.tau
        m.cyl((3.1 * math.cos(a), 17.0, 3.1 * math.sin(a)), (3.1 * math.cos(a), 18.3, 3.1 * math.sin(a)), 0.05, 5)
    ring = [(3.1 * math.cos(k / 24 * math.tau), 18.3, 3.1 * math.sin(k / 24 * math.tau)) for k in range(25)]
    m.pipe(ring, 0.07, 6)


@piece
def CrusherBody(m):  # 17 wide, 11 long, 13 tall. The belt tunnel is 8.6 wide, 7.4 tall
    for s in (-1, 1):
        x = s * 6.3
        m.box((x, 5.6, 0), (3.6, 10.4, 10), 0.15)
        m.box((x + s * 0.2, 0.4, 0), (4.6, 0.8, 11), 0.08)
        for z in (-4.7, -2.4, 2.4, 4.7):  # heavy ribs
            m.box((x + s * 1.95, 5.4, z), (0.5, 9.4, 0.4), 0.05)
        for y in (2.2, 8.9):
            m.box((x + s * 1.95, y, 0), (0.36, 0.4, 9.8), 0.05)
        m.box((x + s * 1.86, 4.4, 0), (0.2, 2.8, 3.6), 0.04)  # bolted hatch
        plate_bolts(m, x + s * 1.96, 3.3, 5.5, -1.5, 1.5, 0.75, s)
        m.pipe([(x + s * 1.95, 4.4, -0.7), (x + s * 2.4, 4.4, -0.7), (x + s * 2.4, 4.4, 0.7), (x + s * 1.95, 4.4, 0.7)],
               0.08, 6, 0.15, 3)
        for dz in (-2.3, 2.3):  # bearing blocks for the rollers
            m.box((x + s * 1.9, 7.1, dz), (0.9, 1.7, 1.9), 0.12)
            m.cyl((x + s * 2.2, 7.1, dz), (x + s * 2.7, 7.1, dz), 0.55, 18)
            for dy in (-0.62, 0.62):
                for d in (-0.7, 0.7):
                    m.bolt((x + s * 2.35, 7.1 + dy, dz + d), X * s, 0.11, 0.12)
    m.box((0, 11.4, 0), (16.8, 2.0, 10.6), 0.18)
    m.box((0, 9.3, 4.9), (9.2, 2.6, 0.5), 0.06)
    m.box((0, 9.3, -4.9), (9.2, 2.6, 0.5), 0.06)
    for z in (-5.35, 5.35):
        for x in (-7.2, -3.6, 0, 3.6, 7.2):
            m.box((x, 11.4, z), (0.4, 1.9, 0.25), 0.03)
    m.box((0, 12.5, 0), (17.2, 0.3, 11), 0.05)
    for x in range(-8, 9, 2):
        for z in (-5.2, 5.2):
            m.bolt((x, 12.65, z), Y, 0.14, 0.14)
    for x in (-8.2, 8.2):  # lifting eyes
        for z in (-4.2, 4.2):
            m.pipe([(x, 12.6, z - 0.4), (x, 13.4, z - 0.4), (x, 13.4, z + 0.4), (x, 12.6, z + 0.4)], 0.12, 6, 0.35, 4)


@piece
def CrusherRoller(m):  # toothed roller along X, 7.6 long, turns around its middle
    m.cyl((-4.4, 0, 0), (4.4, 0, 0), 0.4, 14)
    m.cyl((-3.8, 0, 0), (3.8, 0, 0), 1.5, 24)
    for row in range(8):
        for k in range(8):
            a = (k + (row % 2) * 0.5) / 8 * math.tau
            out = Vector((0, math.cos(a), math.sin(a)))
            at = Vector((-3.3 + row * 0.943, 0, 0)) + out * 1.4
            m.cyl(at, at + out * 0.72, 0.42, 4, 0.12)


@piece
def Flywheel(m):  # 4.4 across, turns around X
    ring = [(2.2, -0.35), (2.2, 0.35), (1.8, 0.35), (1.8, -0.35), (2.2, -0.35)]
    m.revolve(ring, (0, 0, 0), 32, X)
    m.cyl((-0.5, 0, 0), (0.5, 0, 0), 0.5, 18)
    m.cyl((-0.7, 0, 0), (0.7, 0, 0), 0.22, 10)
    for k in range(6):
        a = k / 6 * math.tau
        m.beam((0, 0.4 * math.cos(a), 0.4 * math.sin(a)), (0, 1.9 * math.cos(a), 1.9 * math.sin(a)), 0.3, 0.34, X)


@piece
def MotorUnit(m):  # finned electric motor along Z, 3 wide, 4 long, stands on the origin
    m.box((0, 0.15, 0), (2.6, 0.3, 3.4), 0.04)
    for z in (-1.1, 1.1):
        m.box((0, 0.6, z), (1.7, 0.8, 0.4), 0.05)
    m.cyl((0, 1.5, -1.5), (0, 1.5, 1.5), 0.95, 20)
    for k in range(24):
        a = k / 24 * math.tau
        m.box((1.05 * math.cos(a), 1.5 + 1.05 * math.sin(a), 0), (0.3, 0.07, 2.6), 0, Matrix.Rotation(a, 3, "Z"))
    m.revolve([(0, -1.9), (0.7, -1.9), (1.05, -1.6), (1.05, -1.4), (0, -1.4)], (0, 1.5, 0), 20, Z)
    m.revolve([(1.18, 1.4), (1.18, 2.1), (1.08, 2.1), (1.08, 1.4), (1.18, 1.4)], (0, 1.5, 0), 20, Z)
    m.box((0.75, 2.6, 0), (0.9, 0.5, 1.1), 0.06)
    m.pipe([(0.75, 2.6, 0.5), (0.75, 2.6, 1.1), (1.25, 2.6, 1.1), (1.25, 0.2, 1.1)], 0.09, 6, 0.3, 3)
    m.cyl((0, 1.5, -2.2), (0, 1.5, -1.8), 0.24, 10)


def arch(half, spring, rise, count=10):
    return [(half * math.cos(math.pi * k / count), spring + rise * math.sin(math.pi * k / count))
            for k in range(count + 1)]


@piece
def SmelterBody(m):  # brick furnace, 16 wide, 11 long, 13 tall, with an arched tunnel
    inner = [(4.4, 0)] + arch(4.4, 4.6, 3.4) + [(-4.4, 0)]
    outer = [(-7.8, 0), (-7.8, 10.4), (-6.0, 12.6), (6.0, 12.6), (7.8, 10.4), (7.8, 0)]
    m.extrude(inner + outer, 10.6, lambda u, v, w: (u, v, w))
    for z in (-5.4, 5.4):  # brick arch rings around both mouths
        for k in range(13):
            a = math.pi * (k + 0.5) / 13
            m.box((4.95 * math.cos(a), 4.6 + 3.95 * math.sin(a), z), (1.0, 0.95, 0.55), 0.06,
                  Matrix.Rotation(a, 3, "Z"))
        for s in (-1, 1):
            for i in range(4):
                m.box((s * 4.95, 0.62 + i * 1.12, z), (1.05, 1.02, 0.55), 0.06)
    for s in (-1, 1):  # stepped footing
        m.box((s * 6.3, 0.35, 0), (3.8, 0.7, 11.4), 0.06)


@piece
def SmelterFrame(m):  # the steel that holds the furnace together
    for z in (-4.6, -2.6, 2.6, 4.6):
        for s in (-1, 1):
            i_beam(m, (s * 8.2, 0, z), (s * 8.2, 11, z), 0.7, 0.6, 0.12, 0.1, X)
            m.beam((s * 8.1, 10.7, z), (s * 6.0, 13.1, z), 0.5, 0.4)
            m.bolt((s * 8.55, 9.6, z), X * s, 0.22, 0.3)
        m.beam((-6.1, 13.0, z), (6.1, 13.0, z), 0.5, 0.4)
    for s in (-1, 1):
        for y in (1.6, 9.2):
            m.box((s * 8.0, y, 0), (0.24, 0.6, 10.4), 0.03)
        for z in (-4.6, 4.6):
            m.box((s * 8.2, 0.12, z), (1.5, 0.24, 1.4), 0.03)
    for x in (-5.4, 5.4):
        m.beam((x, 13.25, -5.2), (x, 13.25, 5.2), 0.4, 0.3)
    for z in (-5.75, 5.75):  # heat shields over the mouths
        m.box((0, 9.5, z), (10.6, 0.3, 0.8), 0.04)
        for x in (-4.8, 0, 4.8):
            m.box((x, 10.2, z * 0.98), (0.3, 1.6, 0.3), 0.03)
    for s in (-1, 1):  # gas line with burners feeding each side
        m.pipe([(s * 8.9, 2.4, -5), (s * 8.9, 2.4, 5)], 0.2, 10)
        for z in (-3.3, 3.3):
            m.pipe([(s * 8.9, 2.4, z), (s * 8.9, 3.5, z), (s * 7.8, 3.5, z)], 0.13, 8, 0.4, 4)
            m.cyl((s * 8.9, 2.75, z - 0.35), (s * 8.9, 2.75, z + 0.35), 0.1, 8)


@piece
def FurnaceDoor(m):  # round furnace hatch, 4.4 across, faces +X, hinge on -Z
    m.revolve([(1.6, 0), (2.2, 0), (2.2, 0.35), (2.05, 0.5), (1.6, 0.5), (1.6, 0)], (0, 0, 0), 28, X)
    for k in range(12):
        a = k / 12 * math.tau
        m.bolt((0.48, 1.88 * math.cos(a), 1.88 * math.sin(a)), X, 0.12, 0.14)
    for i in range(-3, 4):
        h = math.sqrt(1.7 ** 2 - (i * 0.46) ** 2)
        m.box((0.3, 0, i * 0.46), (0.22, h * 2, 0.16))
    m.box((0.34, 0, 0), (0.24, 0.24, 3.4))
    m.cyl((0.35, -0.9, -2.4), (0.35, 0.9, -2.4), 0.2, 10)
    for y in (-0.6, 0.6):
        m.box((0.35, y, -2.15), (0.3, 0.4, 0.6), 0.04)
    m.pipe([(0.4, 0, 2.0), (0.9, 0, 2.4), (0.9, 0, 3.1)], 0.1, 8, 0.2, 3)


@piece
def Crucible(m):  # ladle of molten metal with its cradle, stands on the origin
    m.revolve([(0, 0.6), (1.9, 0.6), (2.2, 0.9), (2.75, 4.2), (2.95, 4.2), (2.95, 4.6), (2.45, 4.6), (2.3, 3.6),
               (0, 3.6)], (0, 0, 0), 28)
    for y in (1.6, 3.2):
        r = 2.2 + (y - 0.9) / 3.3 * 0.55 + 0.12
        m.cyl((0, y - 0.16, 0), (0, y + 0.16, 0), r, 28)
    for s in (-1, 1):
        m.cyl((s * 2.5, 2.6, 0), (s * 3.5, 2.6, 0), 0.4, 14)
        m.box((s * 3.4, 1.5, 0), (0.5, 3.0, 1.5), 0.06)
        m.box((s * 3.4, 0.12, 0), (1.4, 0.24, 2.4), 0.03)
        m.beam((s * 3.4, 0.2, 1.1), (s * 3.4, 2.2, 0.4), 0.2, 0.2)
        m.beam((s * 3.4, 0.2, -1.1), (s * 3.4, 2.2, -0.4), 0.2, 0.2)
    m.faces([(-0.6, 4.6, 2.5), (0.6, 4.6, 2.5), (0, 4.5, 3.5), (0, 3.7, 2.65)],
            [(0, 1, 2), (0, 2, 3), (1, 3, 2), (0, 3, 1)], True)


@piece
def FumeHood(m):  # square hood, 11 wide, bottom at the origin, 6.4 tall, opens into a duct
    def ring(hx, hz, y):
        return [(-hx, y, -hz), (hx, y, -hz), (hx, y, hz), (-hx, y, hz)]

    points = ring(5.5, 4.4, 0) + ring(5.5, 4.4, 0.9) + ring(1.5, 1.5, 4.6) + ring(1.3, 1.3, 4.6) \
        + ring(5.3, 4.2, 0.8) + ring(5.3, 4.2, 0)
    faces = []
    for a in range(0, 24, 4):
        b = (a + 4) % 24
        faces += [(a + k, a + (k + 1) % 4, b + (k + 1) % 4, b + k) for k in range(4)]
    m.faces(points, faces, True)
    m.cyl((0, 4.5, 0), (0, 6.4, 0), 1.5, 24)
    m.cyl((0, 4.6, 0), (0, 4.9, 0), 1.9, 24)
    for s in (-1, 1):
        m.box((s * 5.5, 0.45, 0), (0.25, 0.3, 9), 0.03)
        m.box((0, 0.45, s * 4.4), (11.2, 0.3, 0.25), 0.03)
        m.beam((s * 5.4, 0.9, 4.3), (s * 1.5, 4.6, 1.5), 0.16, 0.16)
        m.beam((s * 5.4, 0.9, -4.3), (s * 1.5, 4.6, -1.5), 0.16, 0.16)


@piece
def DuctStraight(m):  # round duct along Z, 10 long, 3 across
    m.cyl((0, 0, -5), (0, 0, 5), 1.4, 24)
    for i in range(9):
        z = -4 + i
        m.cyl((0, 0, z - 0.05), (0, 0, z + 0.05), 1.46, 24)
    for z in (-4.88, 4.88):
        m.cyl((0, 0, z - 0.12), (0, 0, z + 0.12), 1.72, 24)
        for k in range(12):
            a = k / 12 * math.tau
            m.bolt((1.58 * math.cos(a), 1.58 * math.sin(a), z - math.copysign(0.12, z)),
                   Z * -math.copysign(1, z), 0.07, 0.09)


@piece
def DuctElbow(m):  # joins a duct from below (-Y) to one going back (+Z), corner at the origin
    path = [(0, -3, 0)]
    for k in range(7):
        a = k / 6 * math.pi / 2
        path.append((0, -2.2 + 2.2 * math.sin(a), 2.2 - 2.2 * math.cos(a)))
    path.append((0, 0, 3))
    m.pipe(path, 1.4, 24)
    for a, b in zip(path[1:-1], path[2:]):
        way = (Vector(b) - Vector(a)).normalized()
        m.cyl(Vector(a) - way * 0.06, Vector(a) + way * 0.06, 1.48, 24)
    m.cyl((0, -3, 0), (0, -2.76, 0), 1.72, 24)
    m.cyl((0, 0, 2.76), (0, 0, 3), 1.72, 24)


@piece
def Burner(m):  # gas burner, stands on the origin, 3.6 tall
    m.cyl((0, 0, 0), (0, 0.25, 0), 1.0, 20)
    m.revolve([(0, 0.2), (0.6, 0.2), (0.6, 2.0), (0.85, 2.3), (0.95, 3.4), (0.75, 3.4), (0.65, 2.6), (0, 2.6)],
              (0, 0, 0), 20)
    for y in (0.8, 1.6):
        m.cyl((0, y - 0.08, 0), (0, y + 0.08, 0), 0.74, 20)
    m.pipe([(0.5, 1.2, 0), (1.3, 1.2, 0), (1.3, 0.1, 0)], 0.16, 8, 0.4, 4)
    m.cyl((1.1, 1.2, 0.1), (1.1, 1.2, 0.6), 0.07, 6)
    m.revolve([(0.36, 0.56), (0.46, 0.56), (0.46, 0.66), (0.36, 0.66), (0.36, 0.56)], (1.1, 1.2, 0), 16, Z)
    for k in range(6):
        a = k / 6 * math.tau
        m.bolt((0.8 * math.cos(a), 0.25, 0.8 * math.sin(a)), Y, 0.09, 0.1)


@piece
def PolisherBody(m):  # clean steel cabinet, 16 wide, 10.4 long, 10.4 tall
    for s in (-1, 1):
        x = s * 6.1
        m.box((x, 4.7, 0), (3.6, 7.8, 9.6), 0.3)
        for z in (-3.9, 3.9):
            m.box((x, 0.4, z), (2.8, 0.8, 0.9), 0.08)
        for z in (-2.35, 2.35):  # doors with handles
            m.box((x + s * 1.82, 4.4, z), (0.16, 5.6, 4.2), 0.05)
            m.box((x + s * 1.98, 4.6, z * 0.35), (0.22, 1.5, 0.22), 0.04)
            for y in (2.2, 6.6):
                m.cyl((x + s * 1.9, y - 0.25, z * 1.86), (x + s * 1.9, y + 0.25, z * 1.86), 0.12, 8)
            for i in range(5):
                m.box((x + s * 1.92, 2.3 + i * 0.26, z), (0.12, 0.1, 2.4))
    hood = [(-8.1, 7.6)] + [(8.1 * math.cos(math.pi * (1 - k / 14)) if 0 < k < 14 else 8.1 * (-1 if k == 0 else 1),
                             8.0 + 2.3 * math.sin(math.pi * k / 14)) for k in range(15)] + [(8.1, 7.6)]
    m.extrude(hood, 10.2, lambda u, v, w: (u, v, w))
    for z in (-5.0, -1.7, 1.7, 5.0):
        band = [(x * 1.012, y + (0.1 if y > 7.7 else 0)) for x, y in hood]
        m.extrude(band, 0.3, lambda u, v, w, z=z: (u, v, z + w))
    for z in (-4.95, 4.95):  # splash curtain rail and strips over the belt
        m.box((0, 7.3, z), (8.8, 0.3, 0.3), 0.04)
        for i in range(11):
            m.box((-4 + i * 0.8, 6.1, z), (0.7, 2.3, 0.06))


@piece
def BrushRoller(m):  # soft brush roller along X, 7.4 long, turns around its middle
    m.cyl((-4.4, 0, 0), (4.4, 0, 0), 0.24, 10)
    m.cyl((-3.7, 0, 0), (3.7, 0, 0), 0.7, 16)
    for row in range(15):
        for k in range(14):
            a = (k + row * 0.35) / 14 * math.tau
            out = Vector((0, math.cos(a), math.sin(a)))
            at = Vector((-3.5 + row * 0.5, 0, 0)) + out * 0.62
            m.cyl(at, at + out * 0.75, 0.13, 4, 0.2)


@piece
def TankFrame(m):  # caps, bands and gauge for a glass water tank 3.4 across, 5.4 tall
    m.revolve([(0, 0), (1.9, 0), (1.9, 0.5), (1.75, 0.6), (0, 0.6)], (0, 0, 0), 24)
    m.revolve([(0, 4.6), (1.75, 4.6), (1.9, 4.7), (1.9, 5.0), (1.2, 5.4), (0, 5.5)], (0, 0, 0), 24)
    for k in range(6):
        a = k / 6 * math.tau
        m.cyl((1.8 * math.cos(a), 0.3, 1.8 * math.sin(a)), (1.8 * math.cos(a), 4.9, 1.8 * math.sin(a)), 0.09, 8)
        m.bolt((1.8 * math.cos(a), 4.95, 1.8 * math.sin(a)), Y, 0.15, 0.16)
    m.cyl((0, 5.4, 0), (0, 5.9, 0), 0.4, 14)
    m.pipe([(0, 5.8, 0), (0, 6.5, 0), (0, 6.5, 2.4), (0, 0.4, 2.4)], 0.18, 10, 0.5, 4)


@piece
def PumpSkid(m):  # pump, motor, filter and pipework on a base, 6 long along Z
    m.box((0, 0.2, 0), (3, 0.4, 6), 0.05)
    m.revolve([(0, -0.5), (0.9, -0.5), (1.05, -0.3), (1.05, 0.3), (0.9, 0.5), (0, 0.5)], (0, 1.5, 1.6), 22, X)
    m.cyl((0, 1.5, 1.6), (0.9, 1.5, 1.6), 0.4, 14)
    m.cyl((-0.4, 1.5, 1.6), (-2.0, 1.5, 1.6), 0.1, 8)
    m.cyl((0, 1.3, -2.4), (0, 1.3, 0.2), 0.7, 18)
    for k in range(16):
        a = k / 16 * math.tau
        m.box((0.78 * math.cos(a), 1.3 + 0.78 * math.sin(a), -1.1), (0.22, 0.05, 2.0), 0, Matrix.Rotation(a, 3, "Z"))
    m.cyl((0, 1.3, 0.2), (0, 1.3, 1.1), 0.2, 10)
    m.pipe([(0, 2.4, 1.6), (0, 4.2, 1.6), (0, 4.2, -1.4), (0, 2.2, -1.4)], 0.26, 12, 0.7, 5)
    m.pipe([(0.9, 1.5, 1.6), (1.5, 1.5, 1.6), (1.5, 0.6, 1.6), (1.5, 0.6, 3.4)], 0.24, 12, 0.4, 4)
    for y, z in ((3.0, 1.6), (4.2, 0.1)):
        axis = Y if y < 4 else Z
        at = Vector((0, y, z))
        m.cyl(at - axis * 0.12, at + axis * 0.12, 0.46, 14)
    m.cyl((0, 4.2, 0.8), (0, 5.0, 0.8), 0.08, 8)
    m.revolve([(0.4, 4.95), (0.52, 4.95), (0.52, 5.07), (0.4, 5.07), (0.4, 4.95)], (0, 0, 0.8), 18)
    m.box((0, 5.0, 0.8), (0.9, 0.08, 0.1))


@piece
def Gauge(m):  # pressure gauge, 1.1 across, faces +X, pipe behind it
    m.revolve([(0, 0.05), (0.42, 0.05), (0.46, 0.22), (0.55, 0.22), (0.55, -0.1), (0, -0.1)], (0, 0, 0), 20, X)
    m.beam((0.14, -0.1, -0.08), (0.14, 0.3, 0.24), 0.05, 0.05)
    m.pipe([(-0.05, 0, 0), (-0.05, -0.75, 0), (-0.4, -0.9, 0)], 0.08, 6, 0.2, 3)


@piece
def VaultBody(m):  # armored coin vault, 15 wide, 10 tall, 7.6 long. The mouth is on +Z
    for s in (-1, 1):
        for z in (-3.5, 3.5):
            m.box((s * 7.1, 5, z), (0.9, 10, 0.9), 0.12)
        for z in (-1.4, 1.4):
            m.box((s * 7.25, 5, z), (0.5, 9.2, 0.5), 0.05)
        for y in (0.5, 5, 9.5):
            m.box((s * 7.2, y, 0), (0.7, 1.0, 7.4), 0.08)
            for k in range(7):
                m.bolt((s * 7.55, y, -3 + k), X * s, 0.15, 0.13)
    for y in (0.5, 9.5):
        for z in (-3.55, 3.55):
            m.box((0, y, z), (14, 1.0, 0.7), 0.08)
            for k in range(13):
                m.bolt((-6 + k, y, z + math.copysign(0.35, z)), Z * math.copysign(1, z), 0.15, 0.13)
    m.box((0, 10.1, 0), (15.4, 0.4, 7.8), 0.1)
    for x in (-3.9, 3.9):  # frame of the belt mouth
        m.box((x, 4.6, 3.7), (0.7, 4.8, 0.8), 0.08)
    m.box((0, 7.2, 3.7), (8.5, 0.8, 0.8), 0.08)
    m.box((0, 7.9, 4.2), (8.8, 0.2, 1.6), 0.04, Matrix.Rotation(0.3, 3, "X"))
    for x in (-5.6, 5.6):  # cooling slots on top
        for k in range(6):
            m.box((x, 10.36, -2.5 + k), (2.2, 0.16, 0.3), 0.03)


@piece
def VaultDoor(m):  # round safe door, 8 across, faces +X, hinge on +Z
    m.revolve([(0, 0), (4.0, 0), (4.0, 0.5), (3.6, 0.7), (3.3, 0.7), (3.3, 0.45), (2.9, 0.45), (2.9, 0.95), (2.6, 1.1),
               (0, 1.1)], (0, 0, 0), 40, X)
    for k in range(12):
        a = k / 12 * math.tau
        c, s = math.cos(a), math.sin(a)
        m.cyl((0.75, 2.45 * c, 2.45 * s), (0.75, 3.5 * c, 3.5 * s), 0.2, 10)
        m.bolt((0.5, 3.75 * math.cos(a + 0.26), 3.75 * math.sin(a + 0.26)), X, 0.16, 0.2)
        m.bolt((1.1, 2.25 * c, 2.25 * s), X, 0.12, 0.12)
    m.revolve([(0, 1.1), (1.5, 1.1), (1.4, 1.3), (0, 1.3)], (0, 0, 0), 28, X)
    m.cyl((0.4, -2.6, 4.2), (0.4, 2.6, 4.2), 0.42, 16)
    for y in (-1.7, 1.7):
        m.box((0.6, y, 3.4), (0.7, 1.1, 1.8), 0.1)


@piece
def VaultWheel(m):  # five-spoke handle of the vault door, turns around X
    m.revolve([(1.2, 0.25), (1.38, 0.25), (1.38, 0.45), (1.2, 0.45), (1.2, 0.25)], (0, 0, 0), 28, X)
    m.cyl((0, 0, 0), (0.6, 0, 0), 0.34, 16)
    for k in range(5):
        a = k / 5 * math.tau
        out = Vector((0, math.cos(a), math.sin(a)))
        m.cyl(X * 0.35, X * 0.35 + out * 1.9, 0.11, 8)
        m.cyl(X * 0.35 + out * 1.8, X * 0.35 + out * 2.15, 0.2, 10)


@piece
def CoinStack(m):  # messy piles of coins, about 4 across, on the floor
    rng = random.Random(3)
    for x, z, count in ((0, 0, 13), (1.35, 0.4, 8), (-1.2, 0.7, 10), (0.4, -1.4, 6), (-1.1, -0.9, 4), (1.5, -1.0, 3)):
        for i in range(count):
            dx, dz = rng.uniform(-0.07, 0.07), rng.uniform(-0.07, 0.07)
            y = i * 0.17
            m.cyl((x + dx, y, z + dz), (x + dx, y + 0.13, z + dz), 0.62, 16)
    for _ in range(7):
        a, d = rng.uniform(0, math.tau), rng.uniform(2.0, 2.7)
        x, z = d * math.cos(a), d * math.sin(a)
        m.cyl((x, 0.01, z), (x + 0.02, 0.14, z), 0.62, 16)


@piece
def Console(m):  # upgrade desk, 5 wide, 8 tall. The player stands on the -Z side
    m.box((0, 0.2, 0.1), (4.8, 0.4, 2.8), 0.08)
    side = [(1.2, 0.3), (1.2, 7.4), (0.7, 7.6), (0.15, 7.5), (0.55, 3.9), (-1.1, 3.1), (-1.1, 2.7), (-0.6, 0.3)]
    for s in (-1, 1):
        m.extrude(side, 0.24, lambda u, v, w, s=s: (s * 2.5 + w, v, u))
    body = [(1.05, 0.4), (1.05, 7.2), (0.6, 7.2), (0.82, 3.8), (-0.95, 2.95), (-0.95, 2.75), (-0.45, 0.4)]
    m.extrude(body, 4.8, lambda u, v, w: (w, v, u))
    for i in range(5):
        m.box((0, 0.9 + i * 0.3, -0.62 - i * 0.055), (3.2, 0.12, 0.14))
    tilt = Matrix.Rotation(-0.45, 3, "X")
    for k in range(6):
        m.cyl((-1.7 + k * 0.5, 3.25, -0.55), (-1.7 + k * 0.5, 3.42, -0.63), 0.15, 10)
    m.box((1.6, 3.4, -0.35), (0.9, 0.3, 0.7), 0.05, tilt)
    m.cyl((1.6, 3.5, -0.4), (1.6, 4.0, -0.6), 0.1, 8)
    m.revolve([(0, 0), (0.18, 0.02), (0.2, 0.18), (0, 0.3)], (1.6, 3.95, -0.6), 12)
    m.box((0, 7.55, 0.65), (5.2, 0.24, 1.3), 0.05)
    for x in (-1.8, 1.8):
        m.pipe([(x, 1.2, 1.1), (x, 1.2, 1.7), (x, 0.2, 1.7)], 0.12, 8, 0.3, 3)


# --- Storage -----------------------------------------------------------------------------


@piece
def RackFrame(m):  # one bay of pallet racking, 10 long along X, 4.4 deep, 18 tall, foot at the origin
    for x in (-5, 5):
        for z in (-2, 2):
            m.box((x, 9, z), (0.32, 18, 0.3))
            m.box((x, 0.06, z), (0.8, 0.12, 0.7), 0.02)
            m.bolt((x + (0.28 if x < 0 else -0.28), 0.12, z), Y, 0.08, 0.1)
            for y in range(1, 18):  # the row of slots
                m.box((x, y, z * 1.08), (0.12, 0.4, 0.04))
        for i in range(6):
            y = 0.6 + i * 2.9
            m.beam((x, y, -2), (x, y, 2), 0.14, 0.14)
            a, b = (-2, 2) if i % 2 == 0 else (2, -2)
            m.beam((x, y, a), (x, y + 2.9, b), 0.14, 0.14)


@piece
def RackBeams(m):  # the three pairs of beams and mesh decks of a RackFrame
    for y in (5.6, 11.2, 16.8):
        for z in (-2, 2):
            m.box((0, y, z), (9.7, 0.6, 0.2), 0.03)
            for side in (-1, 1):
                m.box((side * 4.8, y, z * 1.02), (0.14, 1.0, 0.4))
                for dy in (-0.25, 0.25):
                    m.bolt((side * 4.62, y + dy, z * 1.05), Z * (1 if z > 0 else -1), 0.07, 0.08)
        for k in range(25):
            x = -4.7 + k * 9.4 / 24
            m.box((x, y + 0.33, 0), (0.06, 0.06, 4.1))
        for k in range(7):
            m.box((0, y + 0.29, -1.8 + k * 0.6), (9.6, 0.05, 0.05))


@piece
def Pallet(m):  # wooden pallet, 4.2 x 3.9, 0.62 tall, foot at the origin
    for k in range(7):
        m.box((-1.83 + k * 0.61, 0.55, 0), (0.46, 0.12, 3.9), 0.02)
    for z in (-1.7, 0, 1.7):
        m.box((0, 0.43, z), (4.2, 0.12, 0.4))
        for x in (-1.85, 0, 1.85):
            m.box((x, 0.26, z), (0.5, 0.26, 0.42))
        m.box((0, 0.06, z), (4.2, 0.12, 0.42))


@piece
def Cartons(m):  # cardboard boxes stacked on a pallet, 4 wide, 3.9 tall
    rng = random.Random(4)
    for layer in range(3):
        for i in range(3 if layer < 2 else 2):
            for k in range(2):
                x = -1.3 + i * 1.3 + rng.uniform(-0.04, 0.04)
                z = -0.92 + k * 1.84 + rng.uniform(-0.04, 0.04)
                y = 0.65 + layer * 1.3
                rot = Matrix.Rotation(rng.uniform(-0.04, 0.04), 3, "Y")
                m.box((x, y, z), (1.24, 1.26, 1.76), 0.03, rot)
                m.box((x, y + 0.635, z), (0.2, 0.02, 1.76), 0, rot)
                m.box((x, y + 0.3, z + (0.885 if k else -0.885)), (0.2, 0.66, 0.02), 0, rot)


@piece
def Crate(m):  # planked wooden crate, 3.8 x 3.2 x 3.6, foot at the origin
    m.box((0, 1.6, 0), (3.5, 3.0, 3.3))
    for axis, reach in ((0, 1.78), (2, 1.68)):
        for side in (-1, 1):
            def at(u, y, out=0.0):
                return (side * (reach + out), y, u) if axis == 0 else (u, y, side * (reach + out))

            def size(w, h, d):
                return (d, h, w) if axis == 0 else (w, h, d)
            for k in range(5):
                m.box(at(0, 0.32 + k * 0.64), size(3.4, 0.58, 0.08), 0.02)
            for u in (-1.6, 1.6):
                m.box(at(u, 1.6, 0.09), size(0.42, 3.2, 0.12), 0.02)
            m.beam(at(-1.4, 0.4, 0.09), at(1.4, 2.8, 0.09), *((0.1, 0.4) if axis == 0 else (0.1, 0.4)))
            for u in (-1.6, 1.6):
                for y in (0.3, 1.6, 2.9):
                    m.bolt(at(u, y, 0.15), (X if axis == 0 else Z) * side, 0.05, 0.04)
    for k in range(6):
        m.box((-1.5 + k * 0.6, 3.14, 0), (0.55, 0.1, 3.5), 0.02)


@piece
def SteelBin(m):  # open ribbed steel bin, 4 x 3 x 3.7, foot at the origin
    for side in (-1, 1):
        m.box((side * 1.95, 1.75, 0), (0.1, 2.5, 3.7))
        m.box((0, 1.75, side * 1.8), (4, 2.5, 0.1))
        m.box((side * 1.98, 2.95, 0), (0.24, 0.2, 3.9), 0.04)
        m.box((0, 2.95, side * 1.83), (4.1, 0.2, 0.24), 0.04)
        for k in range(5):
            m.box((side * 2.03, 1.7, -1.4 + k * 0.7), (0.12, 2.3, 0.2))
            m.box((-1.5 + k * 0.75, 1.7, side * 1.88), (0.2, 2.3, 0.12))
        for z in (-1.6, 1.6):
            m.box((side * 1.75, 0.25, z), (0.4, 0.5, 0.4))
        m.box((side * 0.9, 1.9, -1.93), (0.08, 0.5, 0.1))
    m.box((0, 0.55, 0), (3.9, 0.12, 3.6))


@piece
def OreHeap(m):  # loose rocks that fill a SteelBin, sits at the origin
    rng = random.Random(9)
    for i in range(46):
        x, z = rng.uniform(-1.6, 1.6), rng.uniform(-1.45, 1.45)
        y = 1.75 + 0.75 * (1 - (x * x + z * z) / 5) + rng.uniform(-0.12, 0.12)
        r = rng.uniform(0.3, 0.52)
        rot = Matrix.Rotation(rng.uniform(0, 3), 3, "Y") @ Matrix.Rotation(rng.uniform(0, 3), 3, "X")
        m.box((x, y, z), (r * 1.5, r * 1.2, r * 1.35), r * 0.4, rot)


@piece
def IngotStack(m):  # 4 layers of cast bars, 3.8 x 2.1 x 3.6, foot at the origin
    outline = [(-0.42, 0), (0.42, 0), (0.3, 0.46), (-0.3, 0.46)]
    for layer in range(4):
        y = layer * 0.52
        across = layer % 2 == 0
        for k in range(4 if layer < 3 else 3):
            for half in (-1, 1):
                u, w = -1.38 + k * 0.92 + (0.46 if layer == 3 else 0), half * 0.92
                if across:
                    m.extrude(outline, 1.7, lambda a, b, c, u=u, w=w, y=y: (u + a, y + b, w + c))
                else:
                    m.extrude(outline, 1.7, lambda a, b, c, u=u, w=w, y=y: (w + c, y + b, u + a))


@piece
def Drums(m):  # four steel barrels, 3.9 x 3.3 x 3.9, foot at the origin
    for x in (-0.98, 0.98):
        for z in (-0.98, 0.98):
            m.revolve([(0, 0.05), (0.88, 0.05), (0.95, 0), (0.95, 0.12), (0.9, 0.16), (0.9, 1.05), (0.95, 1.1), (0.95, 1.2),
                       (0.9, 1.25), (0.9, 2.05), (0.95, 2.1), (0.95, 2.2), (0.9, 2.25), (0.9, 3.1), (0.95, 3.14),
                       (0.95, 3.26), (0.88, 3.26), (0.88, 3.18), (0, 3.18)], (x, 0, z), 18)
            m.cyl((x + 0.45, 3.18, z), (x + 0.45, 3.27, z), 0.16, 8)
            m.cyl((x - 0.5, 3.18, z), (x - 0.5, 3.24, z), 0.1, 8)


@piece
def Sacks(m):  # bags stacked crosswise, 3.9 x 2.7 x 3.6, foot at the origin
    rng = random.Random(3)
    for layer in range(4):
        for i in range(3 if layer % 2 == 0 else 2):
            for k in range(2 if layer % 2 == 0 else 3):
                y = 0.34 + layer * 0.64
                rot = Matrix.Rotation(rng.uniform(-0.06, 0.06), 3, "Y")
                if layer % 2 == 0:
                    at, size = (-1.28 + i * 1.28, y, -0.9 + k * 1.8), (1.26, 0.68, 1.78)
                else:
                    at, size = (-0.95 + i * 1.9, y, -1.2 + k * 1.2), (1.86, 0.68, 1.2)
                m.box(at, size, 0.24, rot)


@piece
def CableReel(m):  # wooden drum of cable lying on its rims, 4.4 across, axis along X, foot at the origin
    for side in (-1, 1):
        m.revolve([(0, -0.14), (2.2, -0.14), (2.2, 0.14), (0, 0.14)], (side * 1.3, 2.2, 0), 28, X)
        for k in range(6):
            a = k * math.tau / 6
            m.bolt((side * 1.44, 2.2 + math.cos(a) * 0.8, math.sin(a) * 0.8), X * side, 0.1, 0.1)
        m.cyl((side * 1.4, 2.2, 0), (side * 1.5, 2.2, 0), 0.4, 12)


@piece
def CableWound(m):  # the cable on a CableReel
    profile = [(0, -1.15)]
    for k in range(12):
        x = -1.15 + k * 2.3 / 12
        profile += [(1.52, x), (1.64, x + 0.05), (1.64, x + 0.14), (1.52, x + 0.19)]
    m.revolve(profile + [(1.52, 1.15), (0, 1.15)], (0, 2.2, 0), 24, X)


# --- Forklift and crane ----------------------------------------------------------------------


@piece
def ForkliftBody(m):  # painted body, front (forks) toward -Z, foot at the origin
    m.box((0, 1.5, 0.6), (3.4, 1.3, 5.4), 0.18)
    m.box((0, 2.5, 2.4), (3.4, 2.1, 2.2), 0.4)
    m.box((0, 2.35, 0.7), (2.6, 0.8, 1.8), 0.12)
    m.box((0, 2.4, -1.7), (3.0, 1.0, 0.5), 0.1)
    for side in (-1, 1):
        m.box((side * 1.5, 2.25, -1.6), (0.7, 0.3, 1.9), 0.1)
        m.box((side * 1.5, 1.9, 2.0), (0.8, 0.5, 2.0), 0.12)
        for k in range(4):
            m.box((side * 1.72, 2.4 + k * 0.24, 2.4), (0.06, 0.1, 1.3))


@piece
def ForkliftCage(m):  # roof cage, mast, forks, seat and wheel arches of a ForkliftBody
    for side in (-1, 1):
        m.pipe([(side * 1.45, 2.4, -1.7), (side * 1.4, 6.6, -1.1), (side * 1.4, 6.6, 1.9), (side * 1.45, 3.4, 2.5)],
               0.13, 8, 0.5, 4)
        m.box((side * 0.85, 4.1, -2.5), (0.28, 7.6, 0.4))
        m.box((side * 0.6, 4.3, -2.35), (0.2, 7.0, 0.3))
        m.box((side * 0.8, 0.32, -4.2), (0.5, 0.16, 3.6), 0.04)
        m.box((side * 0.8, 1.2, -2.84), (0.5, 1.9, 0.16))
        m.pipe([(side * 1.1, 2.0, -2.3), (side * 1.1, 4.4, -1.6)], 0.12, 8)
    for k in range(7):
        m.box((0, 6.62, -0.9 + k * 0.45), (2.8, 0.1, 0.14))
    for y in (0.8, 1.9, 2.8):
        m.box((0, y, -2.72), (2.6, 0.28, 0.14))
    for k in range(5):
        m.box((-1.1 + k * 0.55, 3.5, -2.72), (0.1, 1.6, 0.1))
    for y in (2.2, 5, 7.8):
        m.box((0, y, -2.5), (1.9, 0.3, 0.3))
    m.cyl((0, 1, -2.4), (0, 6.5, -2.4), 0.16, 10)
    m.box((0, 3.0, 0.8), (1.6, 0.4, 1.5), 0.12)
    m.box((0, 3.9, 1.5), (1.6, 1.6, 0.35), 0.14, Matrix.Rotation(-0.15, 3, "X"))
    m.cyl((0, 2.4, -1.3), (0, 3.7, -0.7), 0.08, 8)
    ring = [(0.5 * math.cos(k / 14 * math.tau), 3.72 + 0.2 * math.sin(k / 14 * math.tau),
             -0.68 + 0.46 * math.sin(k / 14 * math.tau)) for k in range(15)]
    m.pipe(ring, 0.06, 6)
    m.beam((-0.45, 3.72, -0.68), (0.45, 3.72, -0.68), 0.08, 0.06)


@piece
def ForkliftWheels(m):
    for side in (-1, 1):
        for z, r in ((-1.6, 0.95), (2.3, 0.75)):
            m.revolve([(0, -0.3), (r * 0.5, -0.3), (r * 0.55, -0.2), (r * 0.6, -0.36), (r * 0.9, -0.36), (r, -0.25),
                       (r, 0.25), (r * 0.9, 0.36), (r * 0.6, 0.36), (r * 0.55, 0.2), (r * 0.5, 0.3), (0, 0.3)],
                      (side * 1.55, r, z), 22, X)
            for k in range(14):
                a = k / 14 * math.tau
                m.box((side * 1.55, r + math.cos(a) * r, z + math.sin(a) * r), (0.6, 0.1, 0.16), 0,
                      Matrix.Rotation(a, 3, "X"))


@piece
def CraneGirder(m):  # overhead crane bridge, 31 long along X, top about 1 above the origin
    for z in (-1.1, 1.1):
        i_beam(m, (-15.2, 0, z), (15.2, 0, z), 1.9, 0.9, 0.18, 0.14, Y)
        for k in range(14):
            x = -14 + k * 28 / 13
            m.box((x, 0, z), (0.12, 1.5, 0.8))
        m.box((0, 1.02, z), (30, 0.16, 0.24))
    for side in (-1, 1):  # end trucks that roll on the runway
        m.box((side * 15, -0.2, 0), (1.1, 1.3, 6.4), 0.1)
        for z in (-2.5, 2.5):
            m.cyl((side * 15 - 0.4, -0.75, z), (side * 15 + 0.4, -0.75, z), 0.5, 16)
            m.box((side * 15, -0.2, z * 1.32), (0.7, 0.7, 0.3), 0.05)
        m.box((side * 13.9, 0.3, 2.2), (1.2, 0.9, 1.1), 0.1)
        m.cyl((side * 13.9, 0.3, 2.7), (side * 13.9, 0.3, 4.0), 0.42, 14)


@piece
def CraneTrolley(m):  # hoist that rides on a CraneGirder, same height as its origin
    m.box((0, 1.3, 0), (3.2, 0.3, 3.0), 0.05)
    for x in (-1.1, 1.1):
        for z in (-1.1, 1.1):
            m.cyl((x, 1.2, z - 0.15), (x, 1.2, z + 0.15), 0.3, 12)
    profile = [(0, -1.1), (0.75, -1.1), (0.75, -0.9)]
    for k in range(10):
        profile += [(0.6, -0.85 + k * 0.17), (0.52, -0.77 + k * 0.17)]
    m.revolve(profile + [(0.75, 0.9), (0.75, 1.1), (0, 1.1)], (0, 0.3, 0), 18, X)
    m.box((1.5, 0.4, 0), (0.7, 1.5, 1.3), 0.12)
    m.box((-1.45, 0.3, 0), (0.5, 1.3, 1.1), 0.1)
    for side in (-1, 1):
        m.box((side * 1.2, 0.8, 0), (0.12, 1.0, 1.0))


@piece
def CraneHook(m):  # cables, block, hook and slings. Top at the origin, the load hangs 4.6 below
    for x in (-0.4, 0.4):
        for z in (-0.12, 0.12):
            m.cyl((x, 0.3, z), (x, -2, z), 0.045, 6)
    m.box((0, -2.2, 0), (1.3, 0.9, 0.5), 0.14)
    m.cyl((-0.2, -2.1, -0.32), (-0.2, -2.1, 0.32), 0.3, 14)
    m.pipe([(0, -2.6, 0), (0, -2.95, 0), (0.32, -3.15, 0), (0.28, -3.5, 0), (0, -3.6, 0), (-0.28, -3.45, 0),
            (-0.3, -3.25, 0)], 0.1, 8, 0.12, 3)
    for x in (-1.5, 1.5):
        for z in (-1.4, 1.4):
            m.cyl((0, -3.5, 0), (x, -4.7, z), 0.05, 6)


@piece
def CraneRail(m):  # runway beam, 20 long along Z, top at the origin
    i_beam(m, (0, -0.8, -10), (0, -0.8, 10), 1.4, 0.8, 0.16, 0.12, Y)
    m.box((0, -0.05, 0), (0.24, 0.14, 20))
    for z in (-9.8, -5, 0, 5, 9.8):
        m.box((0, -0.8, z), (0.7, 1.1, 0.12))
    for side in (-1, 1):
        for z in (-9.2, -9.6, 9.2, 9.6):
            m.bolt((side * 0.28, -1.36, z), Y, 0.07, 0.1)


# --- Upper walkways -----------------------------------------------------------------------------


@piece
def WalkGrating(m):  # 10 long along Z, 5 wide steel grating, top at the origin
    for side in (-1, 1):
        m.box((side * 2.4, -0.3, 0), (0.18, 0.6, 10))
        m.box((side * 2.25, -0.55, 0), (0.4, 0.1, 10))
    for k in range(34):
        m.box((0, -0.12, -4.85 + k * 9.7 / 33), (4.7, 0.2, 0.05))
    for k in range(13):
        m.box((-2.1 + k * 0.35, -0.04, 0), (0.05, 0.07, 10))
    for z in (-4.9, 0, 4.9):
        m.box((0, -0.45, z), (4.7, 0.4, 0.16))


@piece
def WalkRail(m):  # 10 long safety rail along Z, foot at the origin
    for z in (-4.9, -1.65, 1.65, 4.9):
        m.cyl((0, 0, z), (0, 3.4, z), 0.09, 8)
        m.box((0, 0.1, z), (0.3, 0.2, 0.3), 0.03)
    for y in (1.75, 3.4):
        m.cyl((0, y, -5), (0, y, 5), 0.1, 8)
    m.box((0, 0.35, 0), (0.06, 0.5, 10))


@piece
def WalkBracket(m):  # holds a walkway up. The wall is on the +X side, top at the origin
    m.box((0, -0.2, 0), (5, 0.4, 0.3))
    m.beam((-2.1, -0.4, 0), (2.4, -4.6, 0), 0.24, 0.34)
    m.box((2.45, -2.6, 0), (0.14, 5.2, 0.8))
    for y in (-0.6, -2.4, -4.6):
        for z in (-0.25, 0.25):
            m.bolt((2.38, y, z), X * -1, 0.08, 0.1)


@piece
def Stairs(m):  # 14 up and 18 along. The top step ends at the origin, the foot is toward +Z
    for side in (-1, 1):
        m.beam((side * 2.3, -0.5, 0), (side * 2.3, -14.1, 17.6), 0.2, 1.0)
        for lift in (1.75, 3.4):
            m.pipe([(side * 2.3, lift, 0), (side * 2.3, lift - 14, 18)], 0.09, 8)
        for k in range(6):
            z = 0.3 + k * 3.45
            m.cyl((side * 2.3, -z * 14 / 18, z), (side * 2.3, 3.4 - z * 14 / 18, z), 0.08, 8)
    for k in range(20):
        y, z = -0.7 * (k + 0.5), 0.9 * (k + 0.5)
        m.box((0, y, z), (4.4, 0.12, 0.95))
        m.box((0, y + 0.02, z + 0.46), (4.4, 0.18, 0.08))


# --- Pipes, cables and power --------------------------------------------------------------------------


def flange(m, at, axis, radius):
    at, axis = Vector(at), Vector(axis)
    for s in (-0.09, 0.09):
        m.cyl(at + axis * (s - 0.07), at + axis * (s + 0.07), radius * 1.55, 16)
    side = axis.orthogonal().normalized()
    for k in range(6):
        d = Matrix.Rotation(k / 6 * math.tau, 3, axis) @ side
        m.cyl(at + d * radius * 1.3 - axis * 0.22, at + d * radius * 1.3 + axis * 0.22, radius * 0.11 + 0.02, 6)


@piece
def PipeRun(m):  # one 20 long pipe along Z with flanges and clamps. The wall is 1.2 away on the +X side
    m.cyl((0, 0, -10), (0, 0, 10), 0.42, 16)
    for z in (-9.7, 0.2, 9.7):
        flange(m, (0, 0, z), Z, 0.42)
    for z in (-6, 5):
        m.box((0.75, -0.55, z), (1.0, 0.16, 0.4))
        m.box((1.15, -0.6, z), (0.12, 1.4, 0.6))
        ring = [(math.cos(a) * 0.46, math.sin(a) * 0.46, z) for a in
                [math.pi * (k / 8) for k in range(9)]]
        m.pipe(ring, 0.06, 6)


@piece
def PipeDrop(m):  # a pipe from the origin (heading +Z) that turns down 11 to the floor
    m.pipe([(0, 0, 0), (0, 0, 2.4), (0, -11, 2.4)], 0.42, 14, 1.1, 6)
    flange(m, (0, 0, 0.3), Z, 0.42)
    flange(m, (0, -3.5, 2.4), Y, 0.42)
    flange(m, (0, -10.8, 2.4), Y, 0.42)


@piece
def ValveBody(m):  # sits on a pipe that runs along Z, 1.8 long. Stem toward -X
    m.revolve([(0, -0.9), (0.42, -0.9), (0.45, -0.5), (0.72, -0.25), (0.72, 0.25), (0.45, 0.5), (0.42, 0.9), (0, 0.9)],
              (0, 0, 0), 16, Z)
    for z in (-0.85, 0.85):
        flange(m, (0, 0, z), Z, 0.42)
    m.cyl((0, 0, 0), (-0.95, 0, 0), 0.42, 12)
    m.cyl((-0.9, 0, 0), (-1.05, 0, 0), 0.58, 12)
    m.cyl((-1, 0, 0), (-1.75, 0, 0), 0.09, 8)


@piece
def ValveWheel(m):  # hand wheel, turns around X, 1.7 across
    ring = [(0, 0.8 * math.cos(k / 20 * math.tau), 0.8 * math.sin(k / 20 * math.tau)) for k in range(21)]
    m.pipe(ring, 0.09, 8)
    for k in range(5):
        a = k / 5 * math.tau
        m.cyl((0, 0, 0), (0, 0.8 * math.cos(a), 0.8 * math.sin(a)), 0.06, 6)
    m.cyl((-0.12, 0, 0), (0.12, 0, 0), 0.18, 10)


@piece
def CableTray(m):  # ladder tray, 20 long along Z, 1.8 wide, with brackets toward the +X wall
    for side in (-1, 1):
        m.box((side * 0.9, 0, 0), (0.08, 0.44, 20))
    for k in range(27):
        m.box((0, -0.16, -9.75 + k * 0.75), (1.8, 0.08, 0.16))
    for z in (-7.5, -2.5, 2.5, 7.5):
        m.box((0.35, -0.3, z), (2.4, 0.16, 0.22))
        m.beam((-0.6, -0.36, z), (1.5, -1.5, z), 0.12, 0.14)


@piece
def CableBundle(m):  # the wires in a CableTray
    rng = random.Random(12)
    for k in range(7):
        x = -0.68 + k * 0.225
        points = [(x + rng.uniform(-0.07, 0.07), 0.0 + rng.uniform(-0.04, 0.1), -10 + i * 2.5) for i in range(9)]
        m.pipe(points, rng.uniform(0.07, 0.12), 6)


@piece
def AirTank(m):  # compressor with a lying tank, 7 long along X, foot at the origin
    m.revolve([(0, -3.2), (0.7, -3.1), (1.25, -2.7), (1.4, -2.2), (1.4, 2.2), (1.25, 2.7), (0.7, 3.1), (0, 3.2)],
              (0, 2.1, 0), 22, X)
    for x in (-2, 2):
        m.cyl((x - 0.08, 2.1, 0), (x + 0.08, 2.1, 0), 1.47, 22)
        for z in (-0.9, 0.9):
            m.beam((x, 1.2, z), (x, 0.05, z * 1.3), 0.5, 0.12)
        m.box((x, 0.07, 0), (0.8, 0.14, 3))
    m.box((0, 3.55, 0), (4.2, 0.16, 2.2))
    m.cyl((-1.9, 4.4, 0), (-0.3, 4.4, 0), 0.75, 16)
    for k in range(7):
        m.cyl((-1.8 + k * 0.22, 4.4, 0), (-1.74 + k * 0.22, 4.4, 0), 0.86, 16)
    m.box((1.2, 4.2, 0), (1.3, 1.2, 1.3), 0.12)
    for z in (-0.3, 0.3):
        for k in range(5):
            m.box((1.2, 4.95 + k * 0.17, z * 1.1), (1.0, 0.07, 0.56))
    m.revolve([(0, -0.12), (1.0, -0.12), (1.0, 0.12), (0, 0.12)], (1.2, 4.4, -1.05), 20, Z)
    m.pipe([(1.8, 5.3, 0.3), (2.6, 5.3, 0.3), (2.6, 3.3, 0.3)], 0.12, 8, 0.4, 4)
    m.pipe([(3.1, 2.1, 0), (3.9, 2.1, 0), (3.9, 4, 0)], 0.12, 8, 0.4, 4)


@piece
def DuctGrille(m):  # square vent with slats, 2.2 wide, faces -Y at the origin
    for side in (-1, 1):
        m.box((side * 1.05, 0.15, 0), (0.16, 0.5, 2.2))
        m.box((0, 0.15, side * 1.05), (2.2, 0.5, 0.16))
    for k in range(7):
        m.box((0, 0.1, -0.84 + k * 0.28), (2, 0.05, 0.26), 0, Matrix.Rotation(0.6, 3, "X"))


# --- Workshop and office ----------------------------------------------------------------------------------


@piece
def Workbench(m):  # 9 wide, 3.1 tall, 3 deep, back toward +Z, foot at the origin
    m.box((0, 2.95, 0), (9, 0.3, 3), 0.05)
    for x in (-4.2, 4.2):
        for z in (-1.25, 1.25):
            m.box((x, 1.4, z), (0.32, 2.8, 0.32))
    m.box((0, 0.6, 0.1), (8.4, 0.14, 2.5))
    for z in (-1.25, 1.25):
        m.box((0, 2.6, z), (8.4, 0.36, 0.14))
    m.box((2.7, 1.9, -0.1), (2.6, 1.7, 2.5), 0.05)
    for y in (1.35, 1.9, 2.45):
        m.box((2.7, y, -1.38), (2.4, 0.46, 0.08), 0.02)
        m.pipe([(2.2, y, -1.4), (2.2, y, -1.56), (3.2, y, -1.56), (3.2, y, -1.4)], 0.04, 6)


@piece
def BenchTools(m):  # vise, toolbox, wrenches and cans. Goes on a Workbench at the same spot
    m.box((-3.6, 3.3, -0.9), (0.9, 0.4, 1.1), 0.05)  # vise
    m.box((-3.6, 3.8, -0.6), (1.2, 0.7, 0.35), 0.05)
    m.box((-3.6, 3.8, -1.25), (1.2, 0.7, 0.35), 0.05)
    m.cyl((-3.6, 3.65, -0.5), (-3.6, 3.65, -2.0), 0.1, 8)
    m.cyl((-4.05, 3.65, -1.95), (-3.15, 3.65, -1.95), 0.05, 6)
    m.box((0.2, 3.5, 0.5), (1.9, 0.8, 0.9), 0.08)  # toolbox
    m.pipe([(-0.4, 3.9, 0.5), (-0.4, 4.25, 0.5), (0.8, 4.25, 0.5), (0.8, 3.9, 0.5)], 0.06, 6, 0.15, 3)
    for i, x in enumerate((1.9, 2.4, 2.9)):  # wrenches lying down
        m.beam((x, 3.14, -0.9), (x + 0.2, 3.14, 0.1 + i * 0.1), 0.14, 0.06)
        m.cyl((x, 3.1, -0.95), (x, 3.18, -0.95), 0.17, 6)
        m.cyl((x + 0.2, 3.1, 0.15 + i * 0.1), (x + 0.2, 3.18, 0.15 + i * 0.1), 0.15, 8)
    for x, r, h in ((3.6, 0.28, 0.8), (4.1, 0.2, 0.6), (3.75, 0.22, 0.5)):
        z = 0.9 if x != 3.75 else 0.3
        m.cyl((x, 3.1, z), (x, 3.1 + h, z), r, 14)
        m.cyl((x, 3.1 + h, z), (x, 3.18 + h, z), r * 0.6, 10)
    m.beam((-2.0, 3.16, -0.4), (-1.1, 3.16, 0.3), 0.12, 0.1)  # hammer
    m.box((-1.05, 3.24, 0.34), (0.3, 0.26, 0.8), 0.04, Matrix.Rotation(0.66, 3, "Y"))


@piece
def ToolWall(m):  # tools hanging on a board, 8 x 3.6, centered. The wall is on the +Z side
    def wrench(x, y, length):
        m.beam((x, y, 0), (x, y - length, 0), 0.16, 0.08, Z)
        for end in (y, y - length):
            m.cyl((x, end, -0.05), (x, end, 0.05), 0.2, 6)
    for k in range(6):
        wrench(-3.6 + k * 0.42, 1.5, 0.9 + k * 0.16)
    for k in range(5):  # screwdrivers
        x = -0.7 + k * 0.32
        m.cyl((x, 1.5, 0), (x, 0.9, 0), 0.1, 8)
        m.cyl((x, 0.9, 0), (x, 0.2, 0), 0.035, 6)
    for x, y in ((1.5, 1.5), (2.2, 1.5)):  # hammers
        m.beam((x, y, 0), (x, y - 1.5, 0), 0.12, 0.12, Z)
        m.box((x, y, 0), (0.7, 0.26, 0.24), 0.04)
    m.faces([(-3.7, -0.5, -0.03), (-3.7, -1.2, -0.03), (-1.3, -0.95, -0.03), (-1.3, -0.7, -0.03),
             (-3.7, -0.5, 0.03), (-3.7, -1.2, 0.03), (-1.3, -0.95, 0.03), (-1.3, -0.7, 0.03)],
            [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], True)  # saw
    m.box((-3.75, -0.85, 0), (0.5, 0.7, 0.14), 0.05)
    for k, r in enumerate((0.55, 0.4)):  # coils of hose and wire
        x = 3.2
        for turn in range(3):
            ring = [(x + math.cos(a) * (r + turn * 0.02), 0.7 - k * 1.5 + math.sin(a) * (r + turn * 0.02),
                     -0.05 - turn * 0.1) for a in [i / 16 * math.tau for i in range(17)]]
            m.pipe(ring, 0.05, 6)
    for x in (-0.6, 0.3, 1.2):  # clamps
        m.beam((x, -0.3, 0), (x, -1.6, 0), 0.1, 0.1, Z)
        m.box((x + 0.25, -0.35, 0), (0.5, 0.12, 0.12))
        m.box((x + 0.25, -1.1, 0), (0.5, 0.12, 0.12))
        m.cyl((x + 0.4, -1.1, 0), (x + 0.4, -0.7, 0), 0.05, 6)


@piece
def ToolChest(m):  # rolling drawer cabinet, 3.6 wide, 4.6 tall, back toward +Z
    m.box((0, 2.4, 0), (3.6, 3.7, 1.9), 0.06)
    m.box((0, 4.32, 0), (3.7, 0.16, 2.0), 0.05)
    y = 0.9
    for h in (0.9, 0.7, 0.55, 0.45, 0.4, 0.35):
        m.box((0, y + h / 2 - 0.1, -0.97), (3.3, h - 0.08, 0.1), 0.02)
        m.box((0, y + h - 0.26, -1.05), (2.8, 0.1, 0.14))
        y += h
    for x in (-1.4, 1.4):
        for z in (-0.65, 0.65):
            m.cyl((x - 0.12, 0.28, z), (x + 0.12, 0.28, z), 0.28, 12)
    m.pipe([(1.8, 3.4, -0.6), (2.1, 3.4, -0.6), (2.1, 3.4, 0.6), (1.8, 3.4, 0.6)], 0.06, 6)


@piece
def Lockers(m):  # four steel lockers, 6.4 wide, 7 tall, back toward +Z
    m.box((0, 3.6, 0), (6.4, 6.8, 1.7), 0.03)
    m.box((0, 0.15, 0), (6.2, 0.3, 1.5))
    for k in range(4):
        x = -2.4 + k * 1.6
        m.box((x, 3.6, -0.87), (1.48, 6.5, 0.08), 0.02)
        for i in range(4):
            for y in (5.7, 1.2):
                m.box((x, y + i * 0.2, -0.93), (0.8, 0.07, 0.06), 0, Matrix.Rotation(0.5, 3, "X"))
        m.box((x + 0.5, 3.7, -0.97), (0.14, 0.6, 0.12), 0.02)
        m.box((x, 5.2, -0.92), (0.5, 0.24, 0.03))


@piece
def Extinguisher(m):  # on a hook, 2.4 tall, bottom at the origin. The wall is on the +Z side
    m.revolve([(0, 0), (0.32, 0), (0.36, 0.06), (0.36, 1.5), (0.28, 1.72), (0.12, 1.84), (0.12, 2.0), (0, 2.0)],
              (0, 0, 0), 16)
    m.box((0, 2.1, -0.05), (0.16, 0.2, 0.5))
    m.beam((0, 2.2, 0.1), (0, 2.4, -0.55), 0.12, 0.06)
    m.pipe([(0.1, 2.0, 0), (0.5, 1.9, 0), (0.48, 0.7, -0.1)], 0.05, 6, 0.2, 4)
    m.box((0, 1.2, 0.42), (0.3, 1.2, 0.08))


@piece
def OfficeDesk(m):  # 7 wide, 3 tall, 3.2 deep, the sitter is on the -Z side
    m.box((0, 2.92, 0), (7, 0.18, 3.2), 0.04)
    for side in (-1, 1):
        m.box((side * 2.6, 1.42, 0.1), (1.6, 2.8, 2.7), 0.04)
        for y, h in ((0.8, 1.3), (1.8, 0.6), (2.45, 0.6)):
            m.box((side * 2.6, y, -1.28), (1.45, h - 0.08, 0.08), 0.02)
            m.box((side * 2.6, y + h * 0.2, -1.36), (0.6, 0.08, 0.1))
    m.box((0, 1.9, 1.3), (3.8, 1.8, 0.1))


@piece
def OfficeChair(m):  # faces +Z, foot at the origin
    for k in range(5):
        a = k / 5 * math.tau
        tip = Vector((math.sin(a) * 1.05, 0.28, math.cos(a) * 1.05))
        m.beam((0, 0.42, 0), tip, 0.18, 0.14)
        m.cyl(tip + Vector((-0.08, -0.13, 0)), tip + Vector((0.08, -0.13, 0)), 0.15, 8)
    m.cyl((0, 0.4, 0), (0, 1.75, 0), 0.12, 10)
    m.box((0, 1.95, 0), (1.9, 0.4, 1.8), 0.16)
    m.box((0, 3.4, -0.95), (1.7, 2.0, 0.32), 0.14, Matrix.Rotation(-0.12, 3, "X"))
    m.beam((0, 1.9, -0.75), (0, 3.0, -1.12), 0.3, 0.1)
    for side in (-1, 1):
        m.pipe([(side * 0.9, 1.95, 0), (side * 1.12, 2.1, 0), (side * 1.12, 2.85, 0)], 0.07, 6)
        m.box((side * 1.12, 2.9, 0.05), (0.26, 0.12, 1.1), 0.05)


@piece
def FileCabinet(m):  # 1.9 wide, 4.8 tall, back toward +Z
    m.box((0, 2.4, 0), (1.9, 4.8, 2.3), 0.04)
    for k in range(4):
        y = 0.68 + k * 1.16
        m.box((0, y, -1.18), (1.7, 1.06, 0.08), 0.03)
        m.box((0, y + 0.15, -1.28), (0.6, 0.1, 0.14))
        m.box((0, y + 0.36, -1.23), (0.5, 0.22, 0.03))


@piece
def Sofa(m):  # 6.4 wide, faces -Z, foot at the origin
    m.box((0, 0.75, 0.1), (6.2, 0.9, 2.6), 0.15)
    for side in (-1, 1):
        m.box((side * 1.4, 1.4, -0.15), (2.7, 0.6, 2.2), 0.2)
        m.box((side * 1.4, 2.4, 1.0), (2.7, 1.8, 0.7), 0.25, Matrix.Rotation(0.14, 3, "X"))
        m.box((side * 3.05, 1.35, 0.1), (0.6, 1.9, 2.7), 0.22)
        for z in (-0.9, 1.1):
            m.box((side * 2.8, 0.15, z), (0.24, 0.3, 0.24))


@piece
def VentPipes(m):  # bundle of three conduits up a wall, 14 tall, foot at the origin. The wall is on the +Z side
    for k, x in enumerate((-0.5, 0, 0.5)):
        m.pipe([(x, 0, -0.2), (x, 10 + k, -0.2), (x + 1.5, 11.5 + k, -0.2), (x + 1.5, 14, -0.2)], 0.12, 8, 0.4, 3)
    for y in (1.5, 5, 8.5):
        m.box((0, y, -0.05), (1.6, 0.24, 0.1))
        for x in (-0.7, 0.7):
            m.bolt((x, y, -0.1), Z * -1, 0.06, 0.06)
    m.box((0, 3, -0.3), (1.8, 1.4, 0.6), 0.05)


# --- Outside fittings -----------------------------------------------------------------------


@piece
def Canopy(m):  # steel roof over a door, 24 wide, 7 out. The wall is on the +Z side, top edge at the origin
    slope = 0.16
    outline = sheet_outline(24, 1.5, 0.14, 0.08)
    m.extrude(outline, 7, lambda u, v, w: (u, v + (w - 3.5) * slope, w - 3.5))
    for z in (-0.3, -3.5, -6.7):
        m.box((0, -0.35 + z * slope, z), (24, 0.3, 0.24))
    for x in (-11.6, -7, 7, 11.6):
        m.beam((x, -0.5, 0), (x, -0.5 - 6.9 * slope, -6.9), 0.24, 0.5)
        m.box((x, -0.5, -0.1), (0.8, 1.2, 0.2), 0.03)
    for x in (-7, 7):  # tie rods up to the wall
        m.cyl((x, -0.2 - 6 * slope, -6), (x, 4.4, -0.2), 0.09, 8)
        m.box((x, 4.4, -0.1), (0.8, 0.8, 0.2), 0.03)
        for dx in (-0.24, 0.24):
            for dy in (-0.24, 0.24):
                m.bolt((x + dx, 4.4 + dy, -0.2), Z * -1, 0.07, 0.08)
    y = -7.1 * slope
    for a, b in (((0, y - 0.35, -7.45), (24.2, 0.1, 0.7)), ((0, y - 0.1, -7.8), (24.2, 0.6, 0.1)),
                 ((0, y - 0.1, -7.1), (24.2, 0.6, 0.1))):  # gutter
        m.box(a, b)
    for x in (-7.5, 0, 7.5):  # lamp cans under the roof
        m.cyl((x, -1.0, -3.5), (x, -1.45, -3.5), 0.75, 16, 0.95)


@piece
def RoofUnit(m):  # air handler, 8 x 4.6 x 5.4 on legs, foot at the origin
    for x in (-3.4, 3.4):
        m.box((x, 0.5, 0), (0.4, 2.4, 5))
    m.box((0, 3.3, 0), (8, 3.2, 5), 0.1)
    m.box((0, 4.95, 0), (8.2, 0.2, 5.2), 0.05)
    for x in (-2.1, 1.9):
        m.revolve([(1.35, 5.0), (1.6, 5.0), (1.6, 5.6), (1.35, 5.6), (1.35, 5.0)], (x, 0, 0), 22)
        for k in range(9):
            m.box((x, 5.55, -1.2 + k * 0.3), (2 * math.sqrt(max(0.05, 1.4 ** 2 - (-1.2 + k * 0.3) ** 2)), 0.05, 0.06))
        for k in range(5):
            m.box((x, 5.2, 0), (2.5, 0.06, 0.4), 0, Matrix.Rotation(k * math.pi / 5, 3, "Y"))
    for side in (-1, 1):
        for k in range(9):
            m.box((-1.9, 2.1 + k * 0.28, side * 2.53), (3.4, 0.06, 0.16), 0, Matrix.Rotation(side * 0.6, 3, "X"))
        m.box((2.2, 3.3, side * 2.53), (2.8, 2.5, 0.08), 0.02)
        m.box((3.3, 3.3, side * 2.62), (0.12, 0.6, 0.12))
    m.box((-5.3, 3.3, 0), (2.8, 1.9, 2.6), 0.08)
    m.box((-6.4, 1.4, 0), (1.9, 3.6, 2.6), 0.08)
    m.pipe([(4, 2.4, 1.2), (5, 2.4, 1.2), (5, -0.6, 1.2)], 0.16, 8, 0.4, 3)


@piece
def WallUnit(m):  # air conditioner on brackets, 4.4 x 3.2 x 1.9. The wall is on the +Z side, middle at the origin
    m.box((0, 0, -1.3), (4.4, 3.2, 1.7), 0.12)
    m.revolve([(1.15, 0), (1.35, 0), (1.35, 0.12), (1.15, 0.12), (1.15, 0)], (-0.65, 0, -2.13), 22, Z * -1)
    for r in (0.3, 0.6, 0.9):
        m.revolve([(r, 0), (r + 0.05, 0), (r + 0.05, 0.08), (r, 0.08), (r, 0)], (-0.65, 0, -2.15), 18, Z * -1)
    for k in range(4):
        m.beam((-0.65 + math.cos(k * math.pi / 4) * 1.2, math.sin(k * math.pi / 4) * 1.2, -2.2),
               (-0.65 - math.cos(k * math.pi / 4) * 1.2, -math.sin(k * math.pi / 4) * 1.2, -2.2), 0.05, 0.05, Z)
    for k in range(9):
        m.box((1.45, -1.2 + k * 0.3, -2.17), (1.1, 0.08, 0.08))
    for x in (-1.7, 1.7):
        m.box((x, -1.7, -1.1), (0.24, 0.2, 2.2))
        m.beam((x, -1.8, -1.9), (x, -3.1, -0.05), 0.16, 0.16)
        m.box((x, -2.4, -0.05), (0.4, 1.8, 0.1))
    m.pipe([(2.1, -0.9, -0.9), (2.7, -0.9, -0.9), (2.7, -3.4, -0.5), (2.7, -3.4, 0)], 0.1, 8, 0.3, 3)
    m.pipe([(2.1, -0.5, -0.9), (2.95, -0.5, -0.9), (2.95, -3.7, -0.5), (2.95, -3.7, 0)], 0.07, 8, 0.3, 3)


@piece
def VendingBody(m):  # vending machine cabinet, front toward -Z, foot at the origin, 4 wide and 7.6 tall
    m.box((0, 3.95, 1.25), (4, 7.1, 0.2), 0.03)
    for x, wide in ((1.9, 0.2), (-1.4, 1.2)):  # side wall, and the thick control side
        m.box((x, 3.95, 0), (wide, 7.1, 2.5), 0.06)
    m.box((0, 7.0, 0), (4, 1.0, 2.5), 0.08)
    m.box((0, 1.25, 0), (4, 1.7, 2.5), 0.08)
    m.box((0, 0.3, 0.05), (3.7, 0.3, 2.2))
    for x in (-1.6, 1.6):
        for z in (-0.9, 1.0):
            m.cyl((x, 0, z), (x, 0.3, z), 0.16, 10)
    for y in (2.1, 6.5):  # rim around the window
        m.box((0.5, y, -1.27), (2.8, 0.12, 0.1), 0.03)
    for x in (-0.82, 1.84):
        m.box((x, 4.3, -1.27), (0.12, 4.5, 0.1), 0.03)
    for k in range(9):  # cooling slots on both sides
        for x in (-2.01, 2.01):
            m.box((x, 0.9 + k * 0.14, 0.5), (0.05, 0.05, 1.1))


@piece
def VendingTrays(m):  # five trays with wire spirals, placed with a VendingBody
    for row in range(5):
        y = 2.3 + row * 0.84
        m.box((0.5, y, -0.05), (2.55, 0.06, 1.9))
        m.box((0.5, y + 0.02, -1.02), (2.55, 0.2, 0.06), 0.02)
        for k in range(4):
            x = -0.43 + k * 0.62
            coil = [(x + 0.24 * math.cos(a / 8 * math.tau), y + 0.3 + 0.24 * math.sin(a / 8 * math.tau),
                     -0.95 + a / 32 * 1.5) for a in range(33)]
            m.pipe(coil, 0.018, 4)


@piece
def VendingTrim(m):  # keypad, coin slot, card reader, hatch and lock of a VendingBody
    m.box((-1.4, 4.9, -1.28), (0.8, 0.44, 0.08), 0.03)
    for row in range(4):
        for k in range(3):
            m.box((-1.62 + k * 0.22, 4.45 - row * 0.2, -1.29), (0.16, 0.14, 0.1), 0.03)
    m.box((-1.4, 3.35, -1.32), (0.6, 0.5, 0.16), 0.05)
    m.box((-1.4, 3.2, -1.42), (0.42, 0.05, 0.08))
    m.box((-1.4, 2.75, -1.28), (0.36, 0.36, 0.08), 0.04)
    m.box((-1.4, 2.75, -1.34), (0.05, 0.22, 0.06))
    m.box((-1.4, 2.2, -1.28), (0.5, 0.4, 0.08), 0.05)
    m.cyl((-1.82, 3.9, -1.22), (-1.82, 3.9, -1.34), 0.1, 14)
    m.box((0.5, 1.3, -1.27), (2.5, 0.95, 0.08), 0.03)
    m.box((0.5, 1.28, -1.33), (2.2, 0.7, 0.08), 0.05)
    m.box((0.5, 1.56, -1.4), (1.5, 0.07, 0.1), 0.02)


@piece
def SodaCan(m):  # drink can, 0.62 tall, foot at the origin
    m.revolve([(0, 0.03), (0.13, 0.03), (0.15, 0), (0.2, 0.06), (0.2, 0.52), (0.155, 0.59), (0.165, 0.62),
               (0.145, 0.62), (0.14, 0.59), (0, 0.59)], (0, 0, 0), 20)
    m.box((0, 0.6, -0.03), (0.07, 0.02, 0.14))


@piece
def SnackBag(m):  # puffed bag with crimped ends, 0.7 tall, foot at the origin
    rows = []
    for j in range(9):
        t = j / 8
        puff = 0.13 * math.sin(math.pi * t) ** 0.6 if 0 < j < 8 else 0
        rows.append((0.06 + t * 0.58, puff + 0.012, 0.25 - 0.03 * math.sin(math.pi * t)))
    points, faces = [], []
    around = 16
    for y, deep, wide in rows:
        for k in range(around):
            a = k / around * math.tau
            c, s = math.cos(a), math.sin(a)
            points.append((math.copysign(abs(c) ** 0.6, c) * wide, y, s * deep))
    for j in range(8):
        for k in range(around):
            n = (k + 1) % around
            faces.append((j * around + k, (j + 1) * around + k, (j + 1) * around + n, j * around + n))
    faces.append(tuple(range(around)))
    faces.append(tuple(reversed(range(8 * around, 9 * around))))
    m.faces([Vector(p) for p in points], faces, True)
    for y in (0.035, 0.665):
        for k in range(12):
            m.box((-0.231 + k * 0.042, y, 0), (0.03, 0.07, 0.035))
        m.box((0, y, 0), (0.5, 0.07, 0.02))


@piece
def WasherBody(m):  # ore washer, 16 wide, 10 long, 13 tall: spray tunnel with a turning drum housing on top
    for s in (-1, 1):
        x = s * 6.2
        m.box((x, 4.3, 0), (3.4, 7.4, 9), 0.25)
        m.box((x, 0.35, 0), (4.2, 0.7, 9.8), 0.08)
        for z in (-3.6, 0, 3.6):  # ribs and bolted panels
            m.box((x + s * 1.75, 4.3, z), (0.3, 7, 0.35), 0.05)
        for z in (-1.8, 1.8):
            m.box((x + s * 1.72, 5.2, z), (0.14, 3.2, 2.6), 0.05)
            plate_bolts(m, x + s * 1.78, 3.9, 6.5, z - 1.05, z + 1.05, 0.7, s)
            for i in range(4):
                m.box((x + s * 1.78, 1.6 + i * 0.3, z), (0.16, 0.12, 2.2))
    # The drum housing lies across the belt.
    m.box((0, 8.3, 0), (15.6, 0.7, 9.2), 0.12)
    m.revolve([(0, -6.6), (2.9, -6.6), (3.3, -6.2), (3.3, 6.2), (2.9, 6.6), (0, 6.6)], (0, 10.3, 0), 28, X)
    for x in (-6.0, -3.0, 0, 3.0, 6.0):
        m.revolve([(3.3, -0.16), (3.55, -0.16), (3.55, 0.16), (3.3, 0.16)], (x, 10.3, 0), 28, X)
    for s in (-1, 1):  # round end caps with bolts
        m.revolve([(0, 0), (1.5, 0), (1.5, 0.25), (0.5, 0.35), (0.5, 0.8), (0, 0.8)], (s * 6.6, 10.3, 0), 20, X * s)
        for k in range(12):
            a = k / 12 * math.tau
            m.bolt((s * 6.62, 10.3 + math.cos(a) * 2.35, math.sin(a) * 2.35), X * s, 0.14, 0.16)
        for z in (-2.6, 2.6):  # saddles
            m.beam((s * 5, 8.5, z * 1.3), (s * 5, 10.2, z * 1.08), 0.6, 0.5)
    for z in (-4.6, 4.6):  # splash strips over the belt
        m.box((0, 7.7, z), (8.8, 0.4, 0.4), 0.05)
        for i in range(11):
            m.box((-4 + i * 0.8, 6.3, z), (0.7, 2.4, 0.06))


@piece
def WasherPipes(m):  # spray pipes of a WasherBody: a header on each side, with risers and nozzles
    for s in (-1, 1):
        m.cyl((s * 8.5, 7.6, -4.2), (s * 8.5, 7.6, 4.2), 0.3, 14)
        for z in (-4.2, 4.2):
            m.revolve([(0, -0.1), (0.5, -0.1), (0.5, 0.1), (0, 0.1)], (s * 8.5, 7.6, z), 14, Z)
        for z in (-3, 0, 3):
            m.pipe([(s * 8.5, 7.6, z), (s * 8.5, 9.4, z), (s * 6.4, 13.2, z), (s * 1.5, 14.2, z)], 0.17, 10, 1.2, 5)
            m.cyl((s * 8.5, 8.1, z), (s * 8.5, 8.6, z), 0.3, 10)
        m.pipe([(s * 8.5, 7.6, 3.4), (s * 9.4, 7.6, 3.4), (s * 9.4, 0.3, 3.4)], 0.24, 10, 0.6, 5)
        m.revolve([(0.12, -0.05), (0.62, -0.05), (0.62, 0.05), (0.12, 0.05), (0.12, -0.05)], (s * 9.75, 4.2, 3.4), 16, X)
        m.cyl((s * 9.4, 4.2, 3.4), (s * 9.85, 4.2, 3.4), 0.13, 8)
    for z in (-3, 0, 3):
        m.cyl((-1.5, 14.2, z), (1.5, 14.2, z), 0.17, 10)


@piece
def PressBody(m):  # four-post hydraulic press over the belt, 15 wide, 10 long, 18 tall
    for sx in (-1, 1):
        for sz in (-1, 1):
            x, z = sx * 5.8, sz * 3.3
            m.box((x, 0.5, z), (2.6, 1.0, 2.6), 0.12)
            m.cyl((x, 1, z), (x, 14.4, z), 0.75, 20)
            for y in (1.1, 13.0):
                m.revolve([(0, 0), (1.15, 0), (1.15, 0.7), (0.75, 0.9), (0, 0.9)], (x, y, z), 6)
            m.revolve([(0, 0), (1.0, 0), (1.0, 0.7), (0, 0.7)], (x, 17.1, z), 6)
            for dx in (-0.95, 0.95):
                for dz in (-0.95, 0.95):
                    m.bolt((x + dx, 1, z + dz), Y, 0.14, 0.16)
        m.box((sx * 5.8, 1.7, 0), (1.6, 2.2, 4.4), 0.1)
        for k in range(4):
            m.box((sx * 6.62, 1.1 + k * 0.4, 0), (0.12, 0.14, 3.4))
    # The heavy crown that holds the cylinder.
    m.box((0, 15.5, 0), (14.6, 3.2, 9.2), 0.3)
    m.box((0, 17.2, 0), (9, 0.5, 6), 0.1)
    for z in (-4.65, 4.65):
        for x in (-6, -3, 3, 6):
            m.box((x, 15.5, z), (0.4, 2.8, 0.3), 0.05)
    m.revolve([(0, 0), (2.1, 0), (2.1, 2.0), (1.8, 2.3), (0.7, 2.3), (0.7, 2.9), (0, 2.9)], (0, 17.4, 0), 24)
    for k in range(10):
        a = k / 10 * math.tau
        m.bolt((math.cos(a) * 1.75, 19.6, math.sin(a) * 1.75), Y, 0.14, 0.2)
    for s in (-1, 1):  # hoses from the cylinder down the back posts
        m.pipe([(s * 0.5, 20.1, 0), (s * 0.5, 21, 0), (s * 4.4, 20.4, 2), (s * 7.2, 18.2, 3.3), (s * 7.2, 3, 3.3)],
               0.18, 8, 1.2, 5)
    m.box((0, 1.0, 0), (6.6, 0.5, 6.4), 0.08)  # anvil under the belt


@piece
def PressHead(m):  # moving block of a PressBody. The origin is the middle of its stamping face
    m.box((0, 1.5, 0), (13.4, 1.6, 8.6), 0.2)
    m.box((0, 0.35, 0), (5.6, 0.7, 5.6), 0.1)
    m.cyl((0, 2.2, 0), (0, 6.4, 0), 1.2, 22)
    m.revolve([(0, 0), (1.7, 0), (1.7, 0.5), (1.2, 0.7), (0, 0.7)], (0, 2.3, 0), 22)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.revolve([(0.78, -1.1), (1.2, -1.1), (1.2, 1.1), (0.78, 1.1), (0.78, -1.1)], (sx * 5.8, 1.5, sz * 3.3), 20)
        for z in (-3.5, 0, 3.5):
            m.beam((sx * 1.6, 2.6, z * 0.4), (sx * 4.6, 2.3, z * 0.6), 0.4, 0.6)


@piece
def SorterBody(m):  # ore sorter over the belt, 15.6 wide, 8.4 long: magnet belt on top, a chute on each side
    for s in (-1, 1):
        x = s * 6.2
        m.box((x, 0.35, 0), (4.0, 0.7, 8.4), 0.08)
        m.box((x, 4.1, 0), (3.2, 7.0, 7.6), 0.22)
        for z in (-3.2, 0, 3.2):
            m.box((x + s * 1.66, 4.1, z), (0.3, 6.6, 0.34), 0.05)
        for z in (-1.6, 1.6):  # doors with handles and vents
            m.box((x + s * 1.64, 4.8, z), (0.14, 3.6, 2.4), 0.05)
            plate_bolts(m, x + s * 1.7, 3.3, 6.3, z - 0.98, z + 0.98, 0.7, s)
            m.cyl((x + s * 1.85, 4.3, z + 0.7), (x + s * 1.85, 5.3, z + 0.7), 0.08, 8)
            for i in range(5):
                m.box((x + s * 1.7, 1.4 + i * 0.28, z), (0.16, 0.12, 2.0))
        # The chute that drops rich ore into the bin.
        top, low = Vector((s * 7.4, 9.2, -0.6)), Vector((s * 9.6, 4.3, -0.6))
        m.beam(top, low, 2.4, 0.16, Z.cross(low - top))
        for z in (-1.2, 1.2):
            m.beam(top + Vector((s * 0.3, 0.45, z)), low + Vector((s * 0.3, 0.45, z)), 0.14, 0.9, Z.cross(low - top))
        for t in (0.25, 0.75):
            p = top.lerp(low, t)
            m.box((p.x + s * 0.1, p.y, -0.6), (0.3, 0.3, 2.9), 0.04)
        m.beam((s * 8.0, 2.6, -0.6), (s * 9.0, 5.5, -0.6), 0.24, 0.24)
        # Bearing blocks that carry the two drums.
        for z in (-2.3, 2.3):
            m.box((s * 5.3, 9.9, z), (0.8, 2.8, 1.5), 0.12)
            m.revolve([(0, 0), (0.75, 0), (0.75, 0.3), (0.35, 0.42), (0, 0.42)], (s * 5.7, 10.6, z), 18, X * s)
            for a in range(4):
                b = a / 4 * math.tau + math.pi / 4
                m.bolt((s * 5.98, 10.6 + math.cos(b) * 0.55, z + math.sin(b) * 0.55), X * s, 0.08, 0.1)
        m.box((s * 5.3, 12.3, 0), (0.7, 0.4, 6.2), 0.08)
        m.box((s * 5.3, 11.7, 0), (0.4, 1.2, 0.6), 0.05)
        # Junction box and cables.
        m.box((s * 7.0, 8.9, 2.4), (1.2, 1.7, 1.7), 0.08)
        for k in range(3):
            m.pipe([(s * 7.0, 9.7, 1.9 + k * 0.5), (s * 7.0, 11 + k * 0.2, 1.9 + k * 0.5),
                    (s * 5.3, 11.2 + k * 0.2, 1.2 + k * 0.3)], 0.09, 7, 0.5, 4)
    m.box((0, 8.1, 0), (15.4, 0.7, 7.8), 0.12)  # deck across the belt
    for z in (-3.95, 3.95):
        for i in range(15):
            m.bolt((-6.6 + i * 0.94, 8.1, z), Z * (1 if z > 0 else -1), 0.12, 0.1)
        # Scanner bar over each end of the belt.
        m.box((0, 7.35, z), (8.6, 0.7, 0.7), 0.12)
        for i in range(6):
            m.cyl((-3.25 + i * 1.3, 7.05, z), (-3.25 + i * 1.3, 6.75, z), 0.26, 12, 0.34)
    m.box((0, 12.3, 0), (10.8, 0.36, 0.7), 0.06)
    for x in (-3, 0, 3):  # magnets hung inside the loop
        m.box((x, 10.6, 0), (2.4, 1.3, 2.0), 0.12)
        for i in range(5):
            m.box((x - 0.9 + i * 0.45, 10.6, 0), (0.12, 1.42, 2.12))
        m.cyl((x, 11.2, 0), (x, 12.2, 0), 0.14, 8)


@piece
def SorterLoop(m):  # rubber belt around the two drums of a SorterBody, with ridges
    path = []
    for k in range(13):
        a = k / 12 * math.pi
        path.append((2.3 + math.sin(a) * 1.34, 10.6 + math.cos(a) * 1.34))
    for k in range(13):
        a = math.pi + k / 12 * math.pi
        path.append((-2.3 + math.sin(a) * 1.34, 10.6 + math.cos(a) * 1.34))
    n = len(path)
    for k in range(n):
        (z0, y0), (z1, y1) = path[k], path[(k + 1) % n]
        m.beam((0, y0, z0), (0, y1, z1), 8.8, 0.14, (0, (y0 + y1) / 2 - 10.6, 0) if abs(z1 - z0) > 2 else (0, y0 - 10.6, z0 - math.copysign(2.3, z0)))
    for z in (-1.8, -0.9, 0, 0.9, 1.8):
        for s in (-1, 1):
            for x in (-1, 1):
                m.beam((0, 10.6 + s * 1.5, z + 0.3 * s), (x * 4.3, 10.6 + s * 1.5, z - 0.3 * s), 0.16, 0.18)


@piece
def SorterDrum(m):  # ribbed drum along X, 9.4 long, turns around X
    m.revolve([(0, -4.7), (0.3, -4.7), (0.3, -4.5), (1.22, -4.5), (1.22, 4.5), (0.3, 4.5), (0.3, 4.7), (0, 4.7)],
              (0, 0, 0), 26, X)
    for s in (-1, 1):
        for k in range(5):
            a = k / 5 * math.tau
            m.beam((s * 4.55, math.cos(a) * 0.3, math.sin(a) * 0.3), (s * 4.55, math.cos(a) * 1.15, math.sin(a) * 1.15),
                   0.14, 0.2, X)


@piece
def SorterBin(m):  # open steel bin for rich ore, 2.8 wide, 3.4 long, 2.6 tall, on skids
    for z in (-1.2, 1.2):
        m.box((0, 0.15, z), (2.8, 0.3, 0.4), 0.05)
    m.box((0, 0.4, 0), (2.6, 0.2, 3.2), 0.03)
    for s in (-1, 1):
        m.beam((s * 1.2, 0.4, 0), (s * 1.38, 2.5, 0), 3.3, 0.12, X)
        m.beam((0, 0.4, s * 1.5), (0, 2.5, s * 1.66), 2.6, 0.12, Z)
        m.box((s * 1.42, 2.5, 0), (0.24, 0.22, 3.6), 0.05)
        m.box((0, 2.5, s * 1.7), (2.9, 0.22, 0.24), 0.05)
        for z in (-1.1, 0, 1.1):
            m.beam((s * 1.3, 0.5, z), (s * 1.48, 2.4, z), 0.2, 0.14, X)
        m.pipe([(s * 0.5, 1.5, 1.62), (s * 0.5, 1.5, 1.95), (s * 0.5, 2.1, 2.0), (s * 0.5, 2.1, 1.66)], 0.07, 6, 0.12, 3)


@piece
def SorterNuggets(m):  # heap of rough nuggets, 2.4 x 3 x 1.1 tall, flat side at the origin
    rng = random.Random(77)
    m.revolve([(0, 0), (1.0, 0), (0.7, 0.45), (0.3, 0.7), (0, 0.75)], (0, 0, 0), 12)
    for i in range(46):
        a, r = rng.random() * math.tau, math.sqrt(rng.random())
        x, z = math.cos(a) * r * 1.02, math.sin(a) * r * 1.3
        size = rng.uniform(0.2, 0.36)
        rot = Matrix.Rotation(rng.random() * 6, 3, "X") @ Matrix.Rotation(rng.random() * 6, 3, "Y")
        m.box((x, 0.1 + (1 - r) * 0.8, z), (size * 1.3, size, size * 1.1), size * 0.3, rot)


@piece
def BeltMotorBody(m):  # belt drive station, 15 wide, 7 long: gearboxes on both sides and a deck for motors
    for s in (-1, 1):
        x = s * 5.9
        m.box((x, 0.3, 0), (4.2, 0.6, 7.0), 0.08)
        m.box((x, 3.9, 0), (3.0, 6.8, 6.0), 0.3)
        for z in (-2.2, 2.2):
            m.box((x + s * 1.52, 3.9, z), (0.28, 6.2, 0.4), 0.05)
            for y in (1.0, 6.8):
                m.bolt((x + s * 1.66, y, z), X * s, 0.16, 0.14)
        # Bearings for the flywheel and the sprocket.
        for y, z, r in ((3.2, -1.0, 0.95), (6.2, 1.5, 0.6)):
            m.revolve([(0, 0), (r, 0), (r, 0.3), (r * 0.6, 0.5), (0, 0.5)], (s * 7.4, y, z), 20, X * s)
            for k in range(6):
                a = k / 6 * math.tau
                m.bolt((s * 7.68, y + math.cos(a) * r * 0.78, z + math.sin(a) * r * 0.78), X * s, 0.08, 0.1)
        # Oil filler, sight glass and drain pipe.
        m.cyl((s * 6.9, 7.2, -2.4), (s * 6.9, 7.6, -2.4), 0.3, 12)
        m.pipe([(s * 7.4, 1.2, 2.6), (s * 8.0, 1.2, 2.6), (s * 8.0, 0.2, 2.6)], 0.14, 8, 0.3, 4)
        for z in (-2.9, 2.9):
            for dx in (-1.7, 1.7):
                m.bolt((x + dx, 0.6, z), Y, 0.16, 0.16)
        for z in (-2.6, 2.6):  # gussets up to the deck
            m.beam((s * 4.5, 6.4, z), (s * 3.2, 8.3, z), 0.3, 0.4)
    # Motor deck with a toe board and rail posts.
    m.box((0, 8.6, 0), (15.6, 0.5, 6.6), 0.08)
    for z in (-3.2, 3.2):
        m.box((0, 9.0, z), (15.6, 0.5, 0.12), 0.03)
        for i in range(9):
            m.box((-7.2 + i * 1.8, 8.3, z), (0.3, 0.9, 0.3), 0.04)
    for z in (-1.0, 1.0):
        m.box((0, 8.2, z), (9, 0.4, 0.5), 0.05)
    # Rollers that grip the belt from below.
    for z in (-2.4, 0, 2.4):
        m.cyl((-4.2, 2.1, z), (4.2, 2.1, z), 0.42, 16)
    m.box((0, 0.7, 0), (7.6, 0.4, 5.8), 0.05)


@piece
def DriveSprocket(m):  # toothed wheel, 2 across, turns around X
    m.revolve([(0, -0.18), (0.82, -0.18), (0.82, 0.18), (0, 0.18)], (0, 0, 0), 28, X)
    m.cyl((-0.42, 0, 0), (0.42, 0, 0), 0.3, 12)
    for k in range(14):
        a = k / 14 * math.tau
        m.box((0, math.cos(a) * 0.9, math.sin(a) * 0.9), (0.22, 0.26, 0.2), 0.05, Matrix.Rotation(a, 3, "X"))
    for k in range(5):
        a = k / 5 * math.tau
        m.cyl((-0.24, math.cos(a) * 0.52, math.sin(a) * 0.52), (0.24, math.cos(a) * 0.52, math.sin(a) * 0.52), 0.13, 8)


@piece
def DriveChain(m):  # roller chain between a hub (0, 0) and a DriveSprocket at y 3, z 2.5
    a, b, ra, rb = Vector((0, 0, 0)), Vector((0, 3, 2.5)), 0.62, 1.0
    along = (b - a).normalized()
    side = X.cross(along)
    points = []
    for s, first, last in ((1, (a, ra), (b, rb)), (-1, (b, rb), (a, ra))):
        p, q = first[0] + side * s * first[1], last[0] + side * s * last[1]
        points += [p.lerp(q, i / 11) for i in range(11)]
        c, r = last
        turn = along if last[0] == b else -along
        for k in range(8 if r == rb else 5):
            t = k / (8 if r == rb else 5) * math.pi
            points.append(c + (side * s * math.cos(t) + turn * math.sin(t)) * r)
    n = len(points)
    for k in range(n):
        p, q = points[k], points[(k + 1) % n]
        if (q - p).length < 1e-3:
            continue
        for x in (-0.13, 0.13):
            m.beam(p + X * x, q + X * x, 0.06, 0.2, X.cross(q - p))
        m.cyl(p - X * 0.18, p + X * 0.18, 0.08, 6)


@piece
def EngineBody(m):  # Overdrive engine on a stand over the belt, 16 wide, 7 long, 14 tall
    for s in (-1, 1):
        for z in (-2.7, 2.7):
            x = s * 6.0
            m.box((x, 0.25, z), (2.2, 0.5, 1.6), 0.08)
            m.box((x, 3.9, z), (0.9, 7.0, 0.9), 0.08)
            for dx in (-0.8, 0.8):
                m.bolt((x + dx, 0.5, z), Y, 0.15, 0.16)
            m.beam((x, 5.4, z), (s * 4.6, 7.2, z), 0.4, 0.4)
        m.beam((s * 6.0, 1.0, -2.6), (s * 6.0, 6.6, 2.6), 0.3, 0.3)
        m.beam((s * 6.0, 1.0, 2.6), (s * 6.0, 6.6, -2.6), 0.3, 0.3)
        m.revolve([(0, -0.25), (0.6, -0.25), (0.6, 0.25), (0, 0.25)], (s * 6.0, 3.8, 0), 14, X)
        m.box((s * 7.5, 0.9, 0), (1.9, 0.3, 5.6), 0.05)  # tank rack
        m.box((s * 6.9, 5.2, 0), (0.3, 0.4, 5.6), 0.05)
    m.box((0, 7.6, 0), (15.4, 0.8, 6.6), 0.1)
    for z in (-3.35, 3.35):
        for i in range(13):
            m.bolt((-6.6 + i * 1.1, 7.6, z), Z * (1 if z > 0 else -1), 0.13, 0.1)
    # Sump and crankcase.
    m.box((0, 8.5, 0), (10.6, 1.0, 3.6), 0.3)
    m.box((0, 9.6, 0), (11.2, 1.6, 4.4), 0.3)
    for i in range(6):
        m.box((-5 + i * 2, 9.6, 0), (0.3, 1.8, 4.7), 0.05)
    # Two rows of five finned cylinders in a V.
    for s in (-1, 1):
        lean = Vector((0, math.cos(math.radians(38)), s * math.sin(math.radians(38))))
        rot = Matrix.Rotation(s * math.radians(38), 3, "X")
        foot = Vector((0, 9.9, s * 0.7))
        for i in range(5):
            c = foot + X * (-4 + i * 2)
            m.cyl(c + lean * 0.6, c + lean * 3.0, 0.68, 16)
            for f in range(6):
                at = c + lean * (1.0 + f * 0.34)
                m.cyl(at - lean * 0.05, at + lean * 0.05, 0.92, 18)
            m.bolt(c + lean * 3.75, lean, 0.16, 0.5)
        m.box(foot + lean * 3.25, (10.4, 0.7, 1.9), 0.15, rot)
        m.box(foot + lean * 3.7, (9.8, 0.35, 1.3), 0.12, rot)
        # Fuel rail along the inside.
        rail = foot + lean * 3.1 + Vector((0, 0.2, -s * 1.15))
        m.cyl(rail - X * 5.2, rail + X * 5.2, 0.15, 10)
    # Intake between the rows.
    m.box((0, 12.4, 0), (8.6, 0.9, 1.4), 0.25)
    for x in (-2.6, 2.6):
        m.revolve([(0.3, 0), (0.7, 0), (0.55, 0.5), (0.85, 1.1), (0.75, 1.1), (0.4, 0.5), (0.3, 0)], (x, 12.8, 0), 20)
    # Round housings at both ends for the turbines.
    for s in (-1, 1):
        m.revolve([(1.45, -0.6), (1.75, -0.6), (1.9, 0), (1.75, 0.7), (1.45, 0.7), (1.45, -0.6)], (s * 6.5, 10.0, 0), 28, X)
        m.box((s * 6.5, 8.2, 0), (1.0, 0.8, 2.2), 0.1)
        for k in range(8):
            a = k / 8 * math.tau
            m.bolt((s * 7.15, 10 + math.cos(a) * 1.6, math.sin(a) * 1.6), X * s, 0.1, 0.12)


@piece
def EnginePipes(m):  # exhaust of an EngineBody: five pipes on each side into a collector and an upright stack
    for s in (-1, 1):
        for i in range(5):
            x = -4 + i * 2
            m.pipe([(x, 12.0, s * 2.7), (x, 11.6, s * 3.5), (x + 0.5, 9.4, s * 3.5)], 0.24, 10, 0.5, 5)
            m.cyl((x, 12.05, s * 2.55), (x, 11.95, s * 2.8), 0.36, 12)
        m.cyl((-4.2, 9.3, s * 3.5), (5.4, 9.3, s * 3.5), 0.42, 14)
        side = s * 1.0
        m.pipe([(5.2 * side if side > 0 else -4.0, 9.3, s * 3.5), (side * 7.4, 9.3, s * 3.3), (side * 7.4, 16.4, s * 3.0)],
               0.42, 14, 1.2, 6)
        m.revolve([(0.45, 0), (0.62, 0.1), (0.62, 1.4), (0.45, 1.5), (0.45, 0)], (side * 7.4, 13.4, s * 3.08), 16)
        m.revolve([(0.4, -0.1), (0.56, -0.1), (0.72, 0.5), (0.62, 0.5), (0.4, -0.1)], (side * 7.4, 16.4, s * 3.0), 16)


@piece
def TurbineFan(m):  # turbine wheel, 2.7 across, turns around X
    m.revolve([(0, -0.4), (0.45, -0.3), (0.5, 0.2), (0.25, 0.6), (0, 0.7)], (0, 0, 0), 18, X)
    for k in range(12):
        a = k / 12 * math.tau
        out = Vector((0, math.cos(a), math.sin(a)))
        rot = Matrix.Rotation(a, 3, "X") @ Matrix.Rotation(math.radians(38), 3, "Y")
        m.box(out * 0.88, (0.08, 0.95, 0.5), 0, rot)


@piece
def BoostTank(m):  # gas tank with a valve, 1.5 across, 5 tall, foot at the origin
    m.revolve([(0, 0), (0.66, 0), (0.74, 0.15), (0.74, 3.6), (0.6, 4.05), (0.25, 4.25), (0.25, 4.5), (0, 4.5)], (0, 0, 0), 22)
    for y in (0.7, 3.2):
        m.revolve([(0.7, -0.12), (0.8, -0.12), (0.8, 0.12), (0.7, 0.12), (0.7, -0.12)], (0, y, 0), 22)
    m.cyl((0, 4.5, 0), (0, 4.95, 0), 0.12, 8)
    m.revolve([(0, -0.05), (0.32, -0.05), (0.32, 0.05), (0, 0.05)], (0, 4.95, 0), 12)
    m.pipe([(0, 4.62, 0), (-0.45, 4.62, 0), (-0.45, 5.6, 0)], 0.08, 7, 0.2, 3)


@piece
def LevelBoard(m):  # frame for a display 8 x 5, on two posts. Its face looks toward -Z, foot at the origin
    for s in (-1, 1):
        m.box((s * 3.6, 0.1, 0.35), (1.1, 0.2, 1.5), 0.05)
        for z in (-0.15, 0.85):
            m.bolt((s * 3.6, 0.2, z), Y, 0.1, 0.12)
        m.box((s * 3.6, 4.4, 0.4), (0.4, 8.6, 0.36), 0.06)
        m.beam((s * 3.6, 0.2, 0.95), (s * 3.6, 2.4, 0.5), 0.14, 0.24)
        m.box((s * 4.12, 6.2, 0), (0.3, 5.4, 0.7), 0.08)
        for y in (3.65, 8.75):
            m.box((s * 3.9, y, -0.05), (0.9, 0.42, 0.75), 0.08)
            m.bolt((s * 4.0, y, -0.42), Z * -1, 0.11, 0.1)
    for y in (3.62, 8.78):
        m.box((0, y, 0), (8.3, 0.3, 0.7), 0.08)
    m.box((0, 6.2, 0.18), (8.2, 5.0, 0.16), 0.03)
    for y in (4.6, 7.8):
        m.box((0, y, 0.36), (7.6, 0.3, 0.22), 0.04)
    # The back: ribs, a fuse box and the cable that feeds the display.
    for x in (-2.6, 0, 2.6):
        m.box((x, 6.2, 0.32), (0.22, 4.7, 0.16), 0.03)
    m.beam((-3.5, 4.0, 0.3), (-0.1, 8.3, 0.3), 0.14, 0.1, Z)
    m.beam((3.5, 4.0, 0.3), (0.1, 8.3, 0.3), 0.14, 0.1, Z)
    m.box((1.3, 6.1, 0.55), (1.7, 2.2, 0.55), 0.06)
    m.box((1.3, 6.1, 0.86), (1.5, 2.0, 0.08), 0.03)
    for i in range(4):
        m.box((1.3, 5.45 + i * 0.16, 0.91), (1.0, 0.06, 0.05))
    m.cyl((1.85, 6.5, 0.9), (1.85, 6.5, 1.0), 0.1, 8)
    m.pipe([(1.3, 5.0, 0.6), (1.3, 4.1, 0.6), (3.3, 4.0, 0.72), (3.3, 0.2, 0.72)], 0.1, 7, 0.4, 4)
    for i in range(5):
        m.box((-1.3, 5.0 + i * 0.5, 0.31), (1.8, 0.1, 0.12))
    for x in (-2.4, 2.4):  # small lamps that light the face
        m.pipe([(x, 8.9, 0.1), (x, 9.5, 0), (x, 9.6, -1.0)], 0.07, 6, 0.3, 4)
        m.revolve([(0.08, 0.1), (0.2, 0.05), (0.42, -0.28), (0.36, -0.28), (0.08, 0)], (x, 9.55, -1.0), 14)


@piece
def ButtonPad(m):  # step-on button housing, 5.4 square, 0.35 tall, with a hole for the plate
    for s in (-1, 1):
        m.box((s * 2.45, 0.17, 0), (0.5, 0.34, 5.4), 0.1)
        m.box((0, 0.17, s * 2.45), (4.6, 0.34, 0.5), 0.1)
        for z in (-2.45, -0.8, 0.8, 2.45):
            m.bolt((s * 2.45, 0.32, z), Y, 0.13, 0.08)
        for x in (-0.8, 0.8):
            m.bolt((x, 0.32, s * 2.45), Y, 0.13, 0.08)
    m.box((0, 0.05, 0), (4.6, 0.1, 4.6))


@piece
def Crystal(m):  # cut gem, 2.6 tall, points up, middle at the origin
    m.revolve([(0, -1.3), (0.62, -0.35), (0.72, 0.25), (0.4, 0.95), (0, 1.3)], (0, 0, 0), 6)


# --- Export ----------------------------------------------------------------------------


# --- More detail ----------------------------------------------------------------


@piece
def BeltCord(m):  # emergency-stop cords along both sides of a BeltFrame, 11 long, on short posts
    for s in (-1, 1):
        x = s * 3.86
        for z in (-5.2, 0, 5.2):
            m.beam((x, 2.6, z), (x, 4.75, z), 0.12, 0.16)
            m.box((x, 2.7, z), (0.2, 0.4, 0.4), 0.03)
            m.pipe([(x, 4.75, z - 0.12), (x, 4.95, z), (x, 4.75, z + 0.12)], 0.035, 5, 0.06, 2)
        m.cyl((x, 4.78, -5.5), (x, 4.78, 5.5), 0.05, 6)
        m.box((x, 4.3, 2.6), (0.34, 0.8, 0.6), 0.05)  # switch box the cord runs through
        m.cyl((x + s * 0.17, 4.35, 2.6), (x + s * 0.26, 4.35, 2.6), 0.1, 8)
        m.cyl((x + s * 0.26, 4.35, 2.6), (x + s * 0.36, 4.35, 2.6), 0.19, 12)


@piece
def BeltConduit(m):  # cables, boxes and sensors on both sides of a BeltFrame, 11 long
    for s in (-1, 1):
        x = s * 3.98
        m.cyl((x, 1.75, -5.5), (x, 1.75, 5.5), 0.09, 8)
        m.cyl((x, 1.5, -5.5), (x, 1.5, 5.5), 0.06, 7)
        for z in (-4.4, -1.4, 1.5, 4.4):
            m.box((x - s * 0.06, 1.63, z), (0.3, 0.5, 0.14), 0.02)
        m.box((x, 1.65, -2.9), (0.4, 0.8, 0.9), 0.05)  # junction box
        for y in (1.35, 1.95):
            for z in (-3.22, -2.58):
                m.bolt((x + s * 0.2, y, z), X * s, 0.05, 0.05)
        m.pipe([(x, 2.0, -2.9), (x, 2.5, -2.9), (s * 3.66, 2.7, -2.9)], 0.06, 6, 0.2, 3)
        # A light sensor that looks across the belt.
        m.beam((s * 3.8, 2.9, -2), (s * 3.8, 4.1, -2), 0.14, 0.1)
        m.box((s * 3.76, 4.15, -2), (0.4, 0.34, 0.26), 0.04)
        m.cyl((s * 3.56, 4.15, -2), (s * 3.48, 4.15, -2), 0.1, 10)
        m.pipe([(x, 1.75, -1.2), (x + s * 0.1, 2.6, -1.4), (s * 3.9, 3.9, -2)], 0.035, 5, 0.3, 3)
        for z in (0.6, 3.0):  # grease points
            m.cyl((s * 3.78, 2.3, z), (s * 3.98, 2.3, z), 0.07, 6)


@piece
def ControlCabinet(m):  # electrical cabinet, 3.4 wide, 6.6 tall, 1.7 deep. Front toward -Z, foot at the origin
    m.box((0, 0.2, 0), (3.3, 0.4, 1.6), 0.04)
    m.box((0, 3.5, 0), (3.4, 6.2, 1.7), 0.08)
    m.box((0, 6.68, -0.05), (3.6, 0.16, 1.9), 0.04)
    for s in (-1, 1):
        x = s * 0.83
        m.box((x, 3.5, -0.88), (1.56, 5.8, 0.08), 0.03)
        for y in (1.2, 3.5, 5.8):
            m.cyl((s * 1.62, y - 0.2, -0.9), (s * 1.62, y + 0.2, -0.9), 0.07, 8)
        for i in range(5):
            m.box((x, 0.95 + i * 0.17, -0.94), (1.0, 0.06, 0.08), 0, Matrix.Rotation(0.5, 3, "X"))
        for i in range(6):  # side vents
            m.box((s * 1.72, 4.6 + i * 0.2, 0), (0.08, 0.07, 1.1))
    m.box((0.2, 3.4, -0.98), (0.12, 0.7, 0.14), 0.03)
    # Meter, switches and a big main switch on the doors.
    m.box((-0.83, 5.2, -0.94), (1.1, 0.8, 0.08), 0.03)
    for i in range(3):
        for y in (4.1, 4.45):
            m.cyl((-1.2 + i * 0.37, y, -0.92), (-1.2 + i * 0.37, y, -1.03), 0.1, 10)
    m.cyl((0.95, 4.9, -0.92), (0.95, 4.9, -1.0), 0.36, 18)
    m.box((0.95, 4.9, -1.08), (0.14, 0.62, 0.16), 0.03)
    # Pipes out of the top that bend down to the floor behind.
    for x in (-1.1, -0.6, -0.1):
        m.cyl((x, 6.7, 0.3), (x, 6.95, 0.3), 0.18, 8)
        m.pipe([(x, 6.8, 0.3), (x, 7.7, 0.3), (x, 7.7, 1.15), (x, 0, 1.15)], 0.11, 8, 0.4, 4)
    for y in (2, 5):
        m.box((-0.6, y, 1.12), (1.5, 0.12, 0.3), 0.02)


@piece
def BeaconLamp(m):  # foot and cage of a warning light, 1.5 tall. Its lens stands inside, from y 0.42 to 1.2
    m.revolve([(0, 0), (0.55, 0), (0.55, 0.12), (0.34, 0.2), (0.34, 0.42), (0, 0.42)], sides=16)
    for k in range(4):
        a = (k + 0.5) / 4 * math.tau
        x, z = math.cos(a) * 0.42, math.sin(a) * 0.42
        m.pipe([(x, 0.3, z), (x, 1.25, z), (0, 1.45, 0)], 0.035, 5, 0.2, 3)
        m.bolt((math.cos(a) * 0.45, 0.1, math.sin(a) * 0.45), Y, 0.05, 0.06)
    m.revolve([(0.4, 0.85), (0.47, 0.85), (0.47, 0.91), (0.4, 0.91), (0.4, 0.85)], sides=16)


@piece
def AnchorPlate(m):  # footing that waits for a steel column: 4 square plate with threaded rods
    m.box((0, 0.1, 0), (4.4, 0.2, 4.2), 0.06)
    m.box((0, 0.26, 0), (3.2, 0.14, 3.0), 0.03)
    for x in (-1.25, 1.25):
        for z in (-1.1, 1.1):
            m.cyl((x, 0.2, z), (x, 1.35, z), 0.1, 8)
            for k in range(6):
                m.cyl((x, 0.62 + k * 0.12, z), (x, 0.67 + k * 0.12, z), 0.125, 8)
            m.cyl((x, 0.33, z), (x, 0.39, z), 0.26, 10)
            m.bolt((x, 0.39, z), Y, 0.2, 0.2)


@piece
def FloorHatch(m):  # steel lid over a cable trench, 6 by 4, almost flat
    m.box((0, 0.03, 0), (6.3, 0.06, 4.3))
    for s in (-1, 1):
        m.box((s * 1.5, 0.09, 0), (2.92, 0.08, 3.9), 0.02)
        for z in (-1.4, 1.4):
            m.cyl((s * 2.98, 0.13, z - 0.3), (s * 2.98, 0.13, z + 0.3), 0.08, 8)
        for z in (-0.5, 0.5):  # lift handles
            m.pipe([(s * 0.35, 0.12, z - 0.25), (s * 0.35, 0.2, z - 0.2), (s * 0.35, 0.2, z + 0.2), (s * 0.35, 0.12, z + 0.25)],
                   0.03, 5)
        for i in range(8):  # raised tread
            for k in range(6):
                turn = 0.75 if (i + k) % 2 else -0.75
                m.box((s * 1.5 - 1.2 + i * 0.35, 0.14, -1.6 + k * 0.62), (0.26, 0.03, 0.07), 0,
                      Matrix.Rotation(turn, 3, "Y"))


@piece
def BeamStack(m):  # I-beams stacked on timbers, 18 long along Z, 6 wide, 3.6 tall
    rng = random.Random(4)
    for z in (-6, 0, 6):
        m.box((0, 0.25, z), (6.4, 0.5, 0.6), 0.04)
        m.box((0, 1.95, z), (5.6, 0.24, 0.5), 0.03)
    for row, (count, y) in enumerate(((4, 0.5), (3, 2.07))):
        for i in range(count):
            x = (i - (count - 1) / 2) * 1.5 + rng.uniform(-0.06, 0.06)
            shift = rng.uniform(-0.5, 0.5)
            i_beam(m, (x, y + 0.65, -9 + shift), (x, y + 0.65, 9 + shift), 1.3, 0.95, 0.16, 0.14, Y)
    for z in (-4.5, 4.5):  # straps
        for a, b in (((-3.1, 0.5), (-2.35, 3.45)), ((-2.35, 3.45), (2.35, 3.45)), ((2.35, 3.45), (3.1, 0.5))):
            m.beam((a[0], a[1], z), (b[0], b[1], z), 0.3, 0.05, Z)


@piece
def Barricade(m):  # folding work barrier, 6 wide, 3.8 tall, foot at the origin
    for s in (-1, 1):
        for lean in (-1, 1):
            m.beam((s * 2.6, 0, lean * 0.95), (s * 2.6, 3.7, lean * 0.12), 0.16, 0.22)
        m.beam((s * 2.6, 1.1, -0.68), (s * 2.6, 1.1, 0.68), 0.1, 0.1)
        m.cyl((s * 2.6 - 0.16, 3.6, 0), (s * 2.6 + 0.16, 3.6, 0), 0.09, 8)
    for lean in (-1, 1):
        for y in (1.75, 3.05):
            z = lean * (0.95 - y / 3.7 * 0.83 + 0.14)
            m.box((0, y, z), (6, 0.85, 0.1), 0.03)
            for s in (-1, 1):
                m.bolt((s * 2.6, y, z + lean * 0.05), Z * lean, 0.1, 0.06)


@piece
def SiteLight(m):  # work lights on a tripod, 10 tall, shine toward -Z
    for k in range(3):
        a = k / 3 * math.tau + 0.5
        m.beam((0, 3.4, 0), (math.cos(a) * 2.1, 0.05, math.sin(a) * 2.1), 0.14, 0.14)
        m.beam((0, 1.3, 0), (math.cos(a) * 1.3, 1.3, math.sin(a) * 1.3), 0.08, 0.08)
        m.box((math.cos(a) * 2.1, 0.05, math.sin(a) * 2.1), (0.4, 0.1, 0.4), 0.02)
    m.cyl((0, 1.1, 0), (0, 5.6, 0), 0.16, 10)
    m.cyl((0, 5.4, 0), (0, 9.2, 0), 0.1, 10)
    m.cyl((0, 5.3, 0), (0, 5.7, 0), 0.24, 10)
    m.box((0, 9.1, 0), (3.6, 0.16, 0.16), 0.02)
    for x in (-1.25, 1.25):
        m.box((x, 9.1, -0.45), (1.8, 1.3, 0.5), 0.08)
        for i in range(5):  # cooling ribs
            m.box((x - 0.6 + i * 0.3, 9.1, -0.12), (0.06, 1.1, 0.22))
        for y in (8.55, 9.65):
            m.box((x, y, -0.76), (1.8, 0.1, 0.16))
        m.box((x, 9.1, -0.85), (0.05, 1.1, 0.05))
    m.pipe([(0.2, 8.9, 0.1), (0.5, 6, 0.3), (0.3, 3, 0.4), (1.2, 0.1, 0.9), (2.8, 0.08, 1.6)], 0.06, 6, 0.6, 4)


@piece
def WrapMachine(m):  # pallet wrapper: turntable at the origin (5 across) and a mast 9.5 tall behind it (+Z)
    m.revolve([(0, 0), (2.7, 0), (2.7, 0.2), (2.55, 0.42), (0, 0.42)], sides=32)
    for k in range(12):
        a = k / 12 * math.tau
        m.bolt((math.cos(a) * 2.3, 0.42, math.sin(a) * 2.3), Y, 0.08, 0.05)
    m.box((0, 0.16, 3.1), (2.6, 0.32, 3.2), 0.05)
    m.box((0, 5.0, 4.0), (1.3, 9.4, 1.1), 0.1)
    for x in (-0.45, 0.45):
        m.box((x, 5.2, 3.4), (0.16, 8.4, 0.14))
    m.box((0, 9.85, 4.0), (1.6, 0.5, 1.5), 0.1)
    # The carriage with its roll of film.
    m.box((0, 3.9, 3.25), (1.5, 2.4, 0.3), 0.05)
    for y in (2.8, 5.0):
        m.box((0.2, y, 2.9), (1.2, 0.14, 0.9), 0.03)
    m.cyl((0.2, 2.86, 2.85), (0.2, 4.94, 2.85), 0.42, 18)
    m.cyl((-0.42, 2.86, 2.75), (-0.42, 4.94, 2.75), 0.12, 10)
    # Control box.
    m.box((1.15, 5.4, 4.0), (0.9, 1.9, 1.0), 0.08)
    m.box((1.15, 5.8, 3.46), (0.66, 0.6, 0.06))
    for i in range(4):
        m.cyl((0.93 + (i % 2) * 0.44, 5.2 - i // 2 * 0.34, 3.5), (0.93 + (i % 2) * 0.44, 5.2 - i // 2 * 0.34, 3.4), 0.1, 10)


@piece
def PalletJack(m):  # hand pallet truck, forks toward -Z, 3 wide, 4.4 tall
    for x in (-0.75, 0.75):
        m.box((x, 0.42, -1.9), (0.66, 0.2, 5), 0.05)
        m.box((x, 0.4, -4.45), (0.4, 0.12, 0.4), 0.04)
        for z in (-3.7, -3.3):
            m.cyl((x - 0.22, 0.17, z), (x + 0.22, 0.17, z), 0.17, 12)
    m.box((0, 0.75, 0.75), (2.2, 0.75, 0.5), 0.08)
    m.box((0, 0.9, 1.1), (1.0, 0.5, 0.6), 0.06)
    m.cyl((0, 0.5, 1.4), (0, 1.9, 1.4), 0.3, 14)
    for x in (-0.34, 0.34):
        m.cyl((x - 0.18, 0.34, 1.4), (x + 0.18, 0.34, 1.4), 0.34, 18)
    m.beam((0, 1.5, 1.45), (0, 3.7, 2.2), 0.16, 0.22)
    m.pipe([(0, 3.6, 2.17), (-0.55, 3.8, 2.25), (-0.55, 4.35, 2.42), (0.55, 4.35, 2.42), (0.55, 3.8, 2.25), (0, 3.6, 2.17)],
           0.08, 7, 0.15, 3)
    m.beam((0.12, 3.8, 2.24), (0.3, 4.2, 2.36), 0.05, 0.07)


@piece
def ColumnKit(m):  # power boxes, pipe and a coiled hose for the inner face of a column. The column is on the +Z side
    m.cyl((-0.45, 0.3, -0.12), (-0.45, 17, -0.12), 0.1, 8)
    m.cyl((-0.2, 5, -0.1), (-0.2, 17, -0.1), 0.07, 7)
    for y in (2.2, 8, 11, 14, 16.6):
        m.box((-0.33, y, -0.06), (0.7, 0.14, 0.22), 0.02)
    m.box((-0.1, 5.6, -0.25), (1.25, 1.7, 0.5), 0.06)  # breaker box
    m.box((-0.1, 5.6, -0.52), (1.05, 1.5, 0.06), 0.02)
    m.box((0.3, 5.6, -0.6), (0.12, 0.4, 0.12), 0.02)
    m.box((-0.45, 3.5, -0.2), (0.6, 0.9, 0.4), 0.04)  # sockets
    for y in (3.3, 3.7):
        m.cyl((-0.45, y, -0.4), (-0.45, y, -0.5), 0.16, 12)
    m.box((0.5, 7.5, -0.3), (0.12, 0.12, 0.6))  # hook with the hose
    for i in range(4):
        r = 0.72 + (i % 2) * 0.08
        ring = [(0.5 + math.sin(k / 18 * math.tau) * r * 0.75, 6.75 + math.cos(k / 18 * math.tau) * r - i * 0.03,
                 -0.16 - i * 0.12) for k in range(19)]
        m.pipe(ring, 0.06, 6)
    m.pipe([(0.55, 6.0, -0.5), (0.7, 4.9, -0.45), (0.6, 4.3, -0.35)], 0.06, 6, 0.4, 3)
    m.cyl((0.6, 4.35, -0.36), (0.6, 3.95, -0.33), 0.1, 8)


@piece
def HoseReel(m):  # fire hose in an open frame, 3 across. The wall is on the +Z side, middle at the origin
    m.box((0, 0, -0.05), (0.7, 3.2, 0.1), 0.03)
    m.cyl((0, 0, 0), (0, 0, -1.25), 0.16, 12)
    for z in (-0.3, -1.1):
        m.revolve([(1.3, -0.05), (1.5, -0.05), (1.5, 0.05), (1.3, 0.05), (1.3, -0.05)], (0, 0, z), 26, Z)
        for k in range(5):
            a = k / 5 * math.tau
            m.beam((0, 0, z), (math.cos(a) * 1.35, math.sin(a) * 1.35, z), 0.12, 0.06, Z)
    for ring in range(3):
        for i in range(4):
            r = 0.65 + ring * 0.2
            m.revolve([(r - 0.09, -0.08), (r + 0.09, -0.08), (r + 0.09, 0.08), (r - 0.09, 0.08), (r - 0.09, -0.08)],
                      (0, 0, -0.43 - i * 0.18), 22, Z)
    m.pipe([(1.05, -0.3, -0.7), (1.1, -1.9, -0.75), (0.7, -2.6, -0.6), (0.35, -1.7, -0.4)], 0.09, 7, 0.5, 4)
    m.cyl((0.35, -1.75, -0.4), (0.3, -1.0, -0.3), 0.14, 10, 0.07)
    m.pipe([(0, 0, -0.15), (-1.0, -0.4, -0.15), (-1.0, -4.5, -0.15)], 0.12, 8, 0.4, 4)
    m.revolve([(0.1, -0.05), (0.36, -0.05), (0.36, 0.05), (0.1, 0.05), (0.1, -0.05)], (-1.0, -2.4, -0.5), 14, Z)


@piece
def EyeWash(m):  # emergency shower and eye wash, 9 tall, foot at the origin. Front toward -Z
    m.revolve([(0, 0), (0.8, 0), (0.8, 0.12), (0.25, 0.25), (0, 0.25)], sides=18)
    m.cyl((0, 0.2, 0), (0, 8.6, 0), 0.16, 12)
    m.pipe([(0, 8.4, 0), (0, 8.8, 0), (0, 8.8, -1.6), (0, 8.3, -1.6)], 0.13, 10, 0.3, 4)
    m.revolve([(0, 0.35), (0.2, 0.3), (0.75, 0), (0.75, -0.08), (0, -0.08)], (0, 8.1, -1.6), 20)
    m.pipe([(0, 3.6, 0), (0, 3.6, -0.8)], 0.12, 8)
    m.revolve([(0, -0.3), (0.3, -0.3), (0.95, 0.12), (0.95, 0.2), (0.85, 0.2), (0.25, -0.18), (0, -0.18)], (0, 3.7, -1.1), 22)
    for x in (-0.3, 0.3):
        m.cyl((x, 3.5, -1.1), (x, 4.0, -1.1), 0.08, 8)
        m.revolve([(0, 0), (0.17, 0), (0.17, 0.1), (0, 0.1)], (x, 4.0, -1.1), 10)
    m.beam((0.15, 8.6, -0.7), (0.9, 8.6, -0.7), 0.08, 0.08)
    m.cyl((0.9, 8.6, -0.7), (0.9, 6.2, -0.7), 0.035, 5)
    m.pipe([(0.55, 5.7, -0.7), (1.25, 5.7, -0.7), (0.9, 6.25, -0.7), (0.55, 5.7, -0.7)], 0.05, 6)
    m.box((0, 6.4, -0.2), (1.5, 1.5, 0.08), 0.02)


@piece
def Dumpster(m):  # open steel waste skip, 8 long (X), 4.6 deep, 4.2 tall
    side = [(-2.0, 0.35), (1.9, 0.35), (2.3, 4.0), (-2.3, 4.0)]
    for x in (-3.95, 3.95):  # end walls
        m.extrude(side, 0.14, lambda u, v, w, x=x: (x + w, v, u))
    m.beam((0, 0.35, -2.0), (0, 4.0, -2.3), 7.9, 0.12, Z)
    m.beam((0, 0.35, 1.9), (0, 4.0, 2.3), 7.9, 0.12, Z)
    m.box((0, 0.4, 0), (7.9, 0.14, 3.9))
    for z in (-2.32, 2.32):
        m.box((0, 4.02, z), (8.3, 0.24, 0.26), 0.04)
    for x in (-4.02, 4.02):
        m.box((x, 4.02, 0), (0.26, 0.24, 4.7), 0.04)
        for z in (-1.1, 1.1):
            m.box((x * 1.01, 2.1, z), (0.16, 3.4, 0.3), 0.03)
        m.cyl((x, 2.6, 0), (x * 1.12, 2.6, 0), 0.26, 12)
    for i in range(5):  # ribs
        x = -3.2 + i * 1.6
        m.beam((x, 0.5, -2.1), (x, 3.9, -2.4), 0.24, 0.14, Z)
        m.beam((x, 0.5, 2.0), (x, 3.9, 2.4), 0.24, 0.14, Z)
    for x in (-3, 3):
        m.box((x, 0.14, 0), (0.4, 0.28, 3.6), 0.04)
    rng = random.Random(9)
    for i in range(16):  # scrap that sticks out
        at = Vector((rng.uniform(-3.2, 3.2), rng.uniform(3.2, 4.1), rng.uniform(-1.5, 1.5)))
        turn = Matrix.Rotation(rng.uniform(0, 3), 3, "Y") @ Matrix.Rotation(rng.uniform(-0.6, 0.6), 3, "X")
        m.box(at, (rng.uniform(0.6, 2.2), rng.uniform(0.15, 0.6), rng.uniform(0.5, 1.6)), 0.04, turn)
    m.box((0, 2.9, 0), (7.6, 0.3, 3.9))


@piece
def GasCage(m):  # wire cage for gas bottles, 6 wide, 2.6 deep, 6.6 tall. Front toward -Z
    m.box((0, 0.15, 0), (6.2, 0.3, 2.8), 0.05)
    m.box((0, 6.55, 0), (6.4, 0.14, 3.0), 0.03)
    for x in (-3, 0, 3):
        for z in (-1.3, 1.3):
            m.box((x, 3.4, z), (0.18, 6.3, 0.18))
    for y in (2.3, 4.4):
        for z in (-1.3, 1.3):
            m.box((0, y, z), (6, 0.12, 0.1))
        for x in (-3, 3):
            m.box((x, y, 0), (0.1, 0.12, 2.6))
    for i in range(23):
        x = -2.75 + i * 0.25
        for z in (-1.3, 1.3):
            m.cyl((x, 0.3, z), (x, 6.5, z), 0.025, 4)
    for i in range(9):
        for x in (-3, 3):
            m.cyl((x, 0.3, -1.05 + i * 0.26), (x, 6.5, -1.05 + i * 0.26), 0.025, 4)
    m.box((0.2, 3.4, -1.42), (0.3, 0.5, 0.16), 0.04)


@piece
def GasBottles(m):  # the eight bottles that go in a GasCage
    for i in range(4):
        for k, z in enumerate((-0.55, 0.55)):
            x = -2.2 + i * 1.45 + k * 0.1
            m.revolve([(0, 0.3), (0.48, 0.3), (0.5, 0.4), (0.5, 4.3), (0.4, 4.75), (0.16, 4.95), (0.16, 5.2), (0, 5.2)],
                      (x, 0, z), 16)
            m.cyl((x, 5.2, z), (x, 5.55, z), 0.09, 8)
            m.cyl((x - 0.2, 5.45, z), (x + 0.2, 5.45, z), 0.07, 8)
            m.revolve([(0, 5.55), (0.18, 5.55), (0.18, 5.62), (0, 5.62)], (x, 0, z), 8)


@piece
def LadleCart(m):  # pouring ladle on a rail cart, 4 wide, 5.6 tall, foot at the origin. The melt is 1.35 across at y 4.6
    m.box((0, 0.75, 0), (3.6, 0.3, 3.2), 0.05)
    for x in (-1.5, 1.5):
        for z in (-1.2, 1.2):
            m.cyl((x - 0.16, 0.42, z), (x + 0.16, 0.42, z), 0.42, 16)
        m.beam((x, 0.8, -0.7), (x, 3.7, 0), 0.24, 0.3)
        m.beam((x, 0.8, 0.7), (x, 3.7, 0), 0.24, 0.3)
        m.cyl((x * 0.8, 3.7, 0), (x * 1.24, 3.7, 0), 0.26, 14)
    m.revolve([(0, 1.5), (0.95, 1.5), (1.1, 1.65), (1.45, 4.9), (1.52, 4.9), (1.52, 5.05), (1.35, 5.05), (1.3, 4.5), (0, 4.5)],
              sides=24)
    for y in (2.4, 3.7):
        r = 1.1 + (y - 1.65) * 0.107
        m.revolve([(r, -0.12), (r + 0.14, -0.12), (r + 0.14, 0.12), (r, 0.12), (r, -0.12)], (0, y, 0), 24)
    m.box((0, 4.9, -1.5), (0.7, 0.3, 0.6), 0.08)  # spout
    m.revolve([(0.75, -0.06), (0.88, -0.06), (0.88, 0.06), (0.75, 0.06), (0.75, -0.06)], (2.05, 3.7, 0), 18, X)  # tilt wheel
    for k in range(3):
        a = k / 3 * math.tau
        m.beam((2.05, 3.7, 0), (2.05, 3.7 + math.cos(a) * 0.8, math.sin(a) * 0.8), 0.07, 0.1, X)


@piece
def FurnaceTools(m):  # rack of long tools, 4 wide, 7.4 tall, foot at the origin. Leans back toward +Z
    for x in (-1.9, 1.9):
        m.box((x, 0.1, 0), (0.4, 0.2, 2.0), 0.04)
        m.box((x, 3.0, 0.5), (0.2, 6, 0.2), 0.03)
        m.beam((x, 0.2, -0.8), (x, 3.2, 0.5), 0.12, 0.16)
    m.box((0, 5.6, 0.36), (4, 0.24, 0.3), 0.03)
    m.box((0, 0.6, -0.3), (3.9, 0.16, 0.7), 0.03)
    for i in range(5):
        x = -1.5 + i * 0.75
        top = 7.2 - (i % 2) * 0.5
        m.cyl((x, 0.7, -0.35), (x, top, 0.32), 0.07, 8)
        at = Vector((x, top, 0.32))
        if i % 3 == 0:  # rake
            m.box(at, (0.9, 0.14, 0.14))
            for k in range(4):
                m.box(at + Vector((-0.38 + k * 0.25, 0.22, 0)), (0.08, 0.4, 0.08))
        elif i % 3 == 1:  # ladle
            m.revolve([(0, -0.2), (0.3, -0.12), (0.42, 0.2), (0.36, 0.2), (0.24, -0.06), (0, -0.12)], at, 14)
        else:  # hook
            m.pipe([at, at + Vector((0, 0.45, 0)), at + Vector((0.4, 0.45, 0)), at + Vector((0.4, 0.1, 0))], 0.07, 6, 0.15, 3)
    m.revolve([(0, 0), (0.5, 0), (0.62, 1.1), (0.55, 1.1), (0.45, 0.1), (0, 0.1)], (1.1, 0.02, -0.9), 16)  # bucket


# The parts that work on the ore, out on the open belt in front of each machine.
# Their origin is on the floor under the middle of the belt (its surface is at y 3),
# unless the comment says otherwise.


def work_foot(m, x, z, width=1.5):
    """A bolted base plate for something that stands beside the belt."""
    m.box((x, 0.12, z), (width, 0.24, width), 0.04)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.bolt((x + sx * width * 0.36, 0.24, z + sz * width * 0.36), Y)


@piece
def JawFrame(m):  # low stands with rams for the JawPlates, 15 wide, 4.9 tall, so the rock stays in view
    for s in (-1, 1):
        work_foot(m, s * 6, 0, 2.2)
        for z in (-0.6, 0.6):
            m.beam((s * 6.7, 0.2, z), (s * 5.7, 3.4, z), 0.35, 0.5)
            m.beam((s * 5.2, 0.2, z), (s * 5.7, 3.4, z), 0.3, 0.4)
        m.box((s * 6, 3.5, 0), (2.6, 0.35, 1.4), 0.06)
        # The ram: a barrel with bands and two hoses.
        m.cyl((s * 4.9, 4.25, 0), (s * 7.4, 4.25, 0), 0.5, 20)
        for x in (4.9, 5.7, 6.5, 7.3):
            m.revolve([(0.45, -0.12), (0.64, -0.12), (0.64, 0.12), (0.45, 0.12), (0.45, -0.12)], (s * x, 4.25, 0), 20, X)
        for z in (-0.25, 0.25):
            m.pipe([(s * 7.3, 4.25, z), (s * 7.8, 4.25, z), (s * 7.8, 0.5, z), (s * 6.9, 0.3, z)], 0.1, 8, 0.3, 4)


@piece
def JawPlate(m):  # toothed jaw, 2.9 long along Z and 2.3 tall. The origin is the middle of its teeth, it backs toward +X
    m.box((0.75, 0, 0), (0.6, 2.3, 2.9), 0.08)
    m.box((1.15, 0, 0), (0.3, 1.5, 2.1), 0.06)
    m.cyl((1.2, 0, 0), (4.3, 0, 0), 0.36, 14)
    for k in range(6):
        z = -1.2 + k * 0.48
        reach = 0 if k % 2 == 0 else 0.12
        m.extrude([(z - 0.24, 0.5), (z, reach), (z + 0.24, 0.5)], 2.2, lambda u, v, w: Vector((v, w, u)))
    for y in (-0.8, 0.8):
        for z in (-1.15, 1.15):
            m.bolt((1.05, y, z), X, 0.14)


@piece
def WashArch(m):  # shower over the belt, 11 wide, 8.4 tall: three rings of nozzles and the brush motors
    for z in (-1.7, 0, 1.7):
        m.pipe([(-4.9, 0.2, z), (-4.9, 7.9, z), (4.9, 7.9, z), (4.9, 0.2, z)], 0.2, 10, 1.4, 6)
        for x in (-2.4, -1.2, 0, 1.2, 2.4):
            m.cyl((x, 7.75, z), (x, 7.3, z), 0.14, 8)
            m.cyl((x, 7.3, z), (x, 7.0, z), 0.14, 10, 0.3)
        for s in (-1, 1):
            m.cyl((s * 4.8, 6.0, z), (s * 4.3, 5.8, z), 0.12, 8, 0.22)
    for s in (-1, 1):
        m.box((s * 4.9, 0.15, 0), (1.3, 0.3, 4.6), 0.05)
        m.beam((s * 4.9, 5.0, -1.8), (s * 4.9, 5.0, 1.8), 0.3, 0.3)
        # Motor over each brush.
        m.box((s * 4.0, 6.5, 0), (1.9, 0.22, 0.9), 0.04)
        m.cyl((s * 3.3, 6.5, 0), (s * 3.3, 7.4, 0), 0.4, 14)
    m.cyl((-4.9, 8.2, -1.7), (-4.9, 8.2, 1.7), 0.14, 8)


@piece
def MagnetGantry(m):  # crane frame across the belt, 25 wide, 11.4 tall. The MagnetHead rides between its two beams
    for s in (-1, 1):
        for z in (-0.95, 0.95):
            work_foot(m, s * 12, z, 1.1)
            m.box((s * 12, 5.3, z), (0.55, 10.2, 0.4), 0.05)
        for y in (1.2, 4.2, 7.2):
            m.beam((s * 12, y, -0.9), (s * 12, y + 2.4, 0.9), 0.16, 0.24)
        m.box((s * 12, 10.6, 0), (0.9, 0.8, 2.6), 0.08)
        m.beam((s * 12, 7.8, 0), (s * 9.6, 10.2, 0), 0.3, 0.3)
    for z in (-0.95, 0.95):
        m.box((0, 10.75, z), (24, 0.7, 0.22), 0.04)
        for y in (10.42, 11.08):
            m.box((0, y, z), (24, 0.12, 0.55))
        for k in range(16):
            m.box((-11.2 + k * 1.493, 10.75, z), (0.12, 0.6, 0.45))
    for k in range(20):  # cable that folds along the top
        m.box((-11 + k * 1.16, 11.3, 1.1), (0.95, 0.24, 0.3), 0.03)


@piece
def MagnetHead(m):  # magnet on a mast, 9.6 tall. The origin is the middle of the magnet's face
    m.revolve([(0, 0), (1.25, 0), (1.35, 0.15), (1.35, 0.75), (1.05, 1.05), (0, 1.05)], sides=26)
    m.revolve([(1.3, 0.3), (1.48, 0.3), (1.48, 0.6), (1.3, 0.6), (1.3, 0.3)], sides=26)
    for k in range(6):
        a = k / 6 * math.tau
        m.bolt((0.8 * math.cos(a), 1.02, 0.8 * math.sin(a)), Y, 0.12)
    m.cyl((0, 1, 0), (0, 1.6, 0), 0.5, 14, 0.3)
    m.box((0, 5.4, 0), (0.5, 7.8, 0.5), 0.06)
    for k in range(18):  # rack for the lifting gear
        m.box((0.3, 1.9 + k * 0.4, 0), (0.14, 0.2, 0.36))
    m.pipe([(0.7, 0.95, 0.3), (0.7, 1.6, 0.45), (0.1, 2.2, 0.4), (0.1, 9, 0.4)], 0.08, 6, 0.3, 3)


@piece
def MagnetTrolley(m):  # cart that carries the MagnetHead along the gantry. The origin is where its mast goes through
    for z in (-0.62, 0.62):
        m.box((0, 0, z), (2.4, 0.5, 0.16), 0.04)
    for x in (-1.1, 1.1):
        m.box((x, 0, 0), (0.2, 0.5, 1.3), 0.03)
    m.box((0, 0.75, 0.0), (2.2, 0.16, 2.6), 0.03)
    for x in (-0.8, 0.8):
        for z in (-1.0, 1.0):
            m.cyl((x, 0.52, z - 0.14), (x, 0.52, z + 0.14), 0.26, 12)
    m.cyl((-0.9, 1.15, -0.75), (0.5, 1.15, -0.75), 0.36, 14)
    m.box((0.75, 1.1, -0.75), (0.5, 0.6, 0.7), 0.05)
    m.box((0, 0.98, 0.85), (1.2, 0.4, 0.5), 0.04)


@piece
def TorchStand(m):  # two blowtorches on each side that point at the ore, 13 wide, 6 tall
    for s in (-1, 1):
        m.box((s * 5.6, 0.15, 0), (1.5, 0.3, 4.2), 0.05)
        m.box((s * 5.9, 1.5, 0), (0.5, 2.6, 1.2), 0.06)
        for z in (-1.2, 1.2):
            m.beam((s * 5.9, 2.4, 0), (s * 5.6, 4.7, z), 0.26, 0.26)
            back, tip = Vector((s * 6.2, 5.3, z)), Vector((s * 3.3, 4.1, z * 0.7))
            along = (tip - back).normalized()
            m.cyl(back, back + along * 1.3, 0.42, 14)
            m.cyl(back + along * 1.3, back + along * 2.1, 0.42, 14, 0.24)
            m.cyl(back + along * 2.1, tip, 0.26, 14, 0.4)
            for k in range(3):
                at = back + along * (0.25 + k * 0.4)
                m.cyl(at, at + along * 0.12, 0.5, 14)
            m.pipe([back, back + Vector((s * 0.6, 0, 0)), (s * 6.8, 0.6, z), (s * 6.1, 0.4, z)], 0.12, 8, 0.5, 4)
        # Gas bottles behind them.
        for z in (-0.5, 0.5):
            m.revolve([(0, 0.3), (0.42, 0.3), (0.42, 1.9), (0.2, 2.3), (0.12, 2.6), (0, 2.6)], (s * 7.6, 0, z), 14)
        m.box((s * 7.6, 0.15, 0), (1.3, 0.3, 2.2), 0.04)


@piece
def GateFrame(m):  # rails for the FurnaceGate with counterweights and a hoist, 11 wide, 12.6 tall
    for s in (-1, 1):
        work_foot(m, s * 4.75, 0, 0.95)
        m.box((s * 4.75, 6.2, 0), (0.24, 12, 0.7), 0.03)
        for z in (-0.32, 0.32):
            m.box((s * 4.5, 6.2, z), (0.5, 12, 0.12))
        for y in range(1, 12):
            m.box((s * 4.95, y, 0), (0.2, 0.14, 0.6))
        m.box((s * 5.3, 7.6, 0), (0.55, 2.4, 0.6), 0.05)
        m.cyl((s * 5.3, 8.8, 0), (s * 5.3, 12.0, 0), 0.05, 6)
        m.cyl((s * 4.4, 12.1, 0), (s * 5.4, 12.1, 0), 0.42, 14)
    m.box((0, 12.1, 0), (8.8, 0.5, 0.6), 0.05)
    m.cyl((-1.2, 12.5, 0), (1.2, 12.5, 0), 0.4, 14)


@piece
def FurnaceGate(m):  # heavy iron gate of the smelter, 8.7 wide, 4.4 tall. The origin is the middle of its lower edge
    m.box((0, 2.2, 0), (8.6, 4.4, 0.36), 0.05)
    for y in (0.35, 1.55, 2.85, 4.05):
        m.box((0, y, 0), (8.6, 0.42, 0.62), 0.05)
    for x in (-3.9, -1.95, 0, 1.95, 3.9):
        m.box((x, 2.2, 0), (0.36, 4.3, 0.56), 0.05)
        for y in (0.35, 1.55, 2.85, 4.05):
            for z in (-1, 1):
                m.bolt((x, y, z * 0.31), (0, 0, z), 0.13)
    for x in (-2.6, 2.6):  # chains up to the hoist
        for k in range(5):
            flat = k % 2 == 0
            m.box((x, 4.6 + k * 0.32, 0), (0.3 if flat else 0.1, 0.4, 0.1 if flat else 0.3), 0.03)


@piece
def CoilTower(m):  # lightning coil, 7.4 tall, foot at the origin. The ball on top is added in the game
    m.box((0, 0.2, 0), (1.9, 0.4, 1.9), 0.06)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.bolt((sx * 0.75, 0.4, sz * 0.75), Y, 0.14)
    m.cyl((0, 0.4, 0), (0, 1.3, 0), 0.8, 20, 0.62)
    for k in range(6):  # white insulator discs
        m.revolve([(0.3, 0), (0.78, 0.06), (0.78, 0.16), (0.3, 0.3), (0.3, 0)], (0, 1.35 + k * 0.32, 0), 20)
    m.cyl((0, 1.3, 0), (0, 6.4, 0), 0.3, 14)
    turns, points = 9, []  # copper winding
    for k in range(turns * 10 + 1):
        a = k / 10 * math.tau
        points.append((0.56 * math.cos(a), 3.5 + k / (turns * 10) * 2.5, 0.56 * math.sin(a)))
    m.pipe(points, 0.12, 6)
    m.revolve([(0.75, -0.18), (0.95, 0), (0.75, 0.18), (0.55, 0), (0.75, -0.18)], (0, 6.3, 0), 22)


@piece
def BuffFrame(m):  # portal with two slides for the BuffArms, 11 wide, 10.2 tall. Its legs stand clear of the wheels
    for s in (-1, 1):
        for z in (-3.3, 3.3):
            work_foot(m, s * 4.9, z, 1.0)
            m.box((s * 4.9, 4.7, z), (0.45, 9.2, 0.45), 0.06)
            m.beam((s * 4.9, 7.6, z), (s * 4.9, 9.1, z * 0.55), 0.2, 0.24)
        m.box((s * 4.9, 9.3, 0), (0.7, 0.5, 7.2), 0.06)
    for z in (-1.7, 1.7):
        m.box((0, 9.3, z), (9.8, 0.6, 0.5), 0.06)
        m.box((0, 9.3, z), (1.7, 1.7, 0.9), 0.08)
        m.cyl((0, 10.1, z), (0, 10.5, z), 0.4, 12)
    m.pipe([(-4.9, 9.6, 0), (-2, 9.9, 0), (0, 10.3, -1.5)], 0.1, 6, 0.4, 3)


@piece
def BuffArm(m):  # fork that holds a BuffWheel. The origin is the middle of the wheel, the slide goes up 7
    for s in (-1, 1):
        m.box((s * 1.75, 0.75, 0), (0.24, 2.3, 0.6), 0.04)
        m.cyl((s * 1.6, 0, 0), (s * 2.05, 0, 0), 0.4, 14)
    m.box((0, 1.95, 0), (3.8, 0.34, 0.8), 0.05)
    m.box((0, 4.5, 0), (0.7, 5.0, 0.5), 0.06)
    m.cyl((2.0, 0, 0), (2.9, 0, 0), 0.5, 16)  # motor on one side
    for k in range(4):
        m.cyl((2.15 + k * 0.2, 0, 0), (2.22 + k * 0.2, 0, 0), 0.58, 16)
    m.pipe([(2.9, 0.2, 0), (3.3, 0.6, 0), (2.6, 2.4, 0), (0.6, 3.0, 0.2)], 0.09, 6, 0.4, 3)


@piece
def BuffWheel(m):  # fluffy polishing wheel, 2.7 across, 3 wide, turns around X
    m.cyl((-1.65, 0, 0), (1.65, 0, 0), 0.2, 10)
    for ring in range(6):
        x = -1.25 + ring * 0.5
        outline = []
        for k in range(36):
            a = (k + (ring % 2) * 0.5) / 36 * math.tau
            r = 1.36 if k % 2 == 0 else 1.2
            outline.append((r * math.cos(a), r * math.sin(a)))
        m.extrude(outline, 0.4, lambda u, v, w, x=x: Vector((x + w, u, v)))
    for s in (-1, 1):
        m.cyl((s * 1.4, 0, 0), (s * 1.56, 0, 0), 0.7, 18)


@piece
def StampFrame(m):  # forge hammer frame over the belt, 13 wide, 13.1 tall. Open at the sides, so the blow is easy to see
    for s in (-1, 1):
        for z in (-2.6, 2.6):
            work_foot(m, s * 5.4, z, 1.5)
            m.box((s * 5.4, 4.8, z), (0.95, 9.4, 0.85), 0.1)
            for y in (1.4, 4.2, 7):
                m.box((s * 5.4, y, z), (1.2, 0.3, 1.1), 0.05)
        m.box((s * 5.3, 9.6, 0), (1.5, 1.0, 6.2), 0.12)
        m.box((s * 4.75, 8.0, 0), (0.3, 3.6, 1.3), 0.04)  # guide rail
    m.box((0, 10.1, 0), (12.8, 1.6, 2.9), 0.18)
    m.cyl((0, 10.6, 0), (0, 13.0, 0), 1.25, 24)
    for y in (11.1, 12.1, 12.95):
        m.revolve([(1.2, -0.14), (1.5, -0.14), (1.5, 0.14), (1.2, 0.14), (1.2, -0.14)], (0, y, 0), 24)
    for s in (-1, 1):
        m.pipe([(s * 1.2, 12.5, 0), (s * 3.2, 12.5, 0), (s * 3.2, 10.8, 0)], 0.2, 10, 0.6, 5)
        for x in (3.9, 5.5):
            for z in (-1, 1):
                m.bolt((s * x, 10.9, z), Y, 0.2, 0.2)


@piece
def StampHead(m):  # the hammer, 8.9 wide with its guides, 8.4 tall. The origin is the middle of its striking face
    m.box((0, 0.45, 0), (3.8, 0.9, 2.9), 0.1)
    m.box((0, 1.6, 0), (4.6, 1.5, 3.3), 0.16)
    m.box((0, 1.6, 0), (8.9, 0.8, 1.2), 0.08)
    for x in (-1.5, 1.5):
        for z in (-1.66, 1.66):
            m.bolt((x, 1.6, z), (0, 0, 1 if z > 0 else -1), 0.2, 0.16)
    m.revolve([(0, 2.3), (1.1, 2.3), (1.1, 2.7), (0.7, 3.0), (0, 3.0)], sides=22)
    m.cyl((0, 2.6, 0), (0, 8.4, 0), 0.62, 20)


@piece
def GripStand(m):  # gearboxes that carry the four GripWheels, 14 wide, 7.4 tall. Low, so the wheels stay in view
    for s in (-1, 1):
        m.box((s * 5.6, 0.15, 0), (1.9, 0.3, 6.0), 0.05)
        m.box((s * 5.7, 1.6, 0), (1.1, 2.8, 4.4), 0.12)
        for y in (0.8, 1.3, 1.8, 2.3):  # cooling ribs
            m.box((s * 6.35, y, 0), (0.3, 0.16, 3.9))
        for z in (-1, 1):
            m.box((s * 5.4, 3.2, z * 2.75), (0.5, 6.1, 0.4), 0.05)
            m.box((s * 4.2, 6.1, z * 2.2), (2.9, 0.5, 1.5), 0.08)
            m.cyl((s * 2.95, 6.3, z * 1.75), (s * 2.95, 7.1, z * 1.75), 0.5, 16)
            m.cyl((s * 2.95, 7.1, z * 1.75), (s * 2.95, 7.25, z * 1.75), 0.64, 16)
            m.cyl((s * 2.95, 5.2, z * 1.75), (s * 2.95, 5.9, z * 1.75), 0.3, 12)
        m.cyl((s * 3.4, 6.75, -1.75), (s * 3.4, 6.75, 1.75), 0.14, 8)


@piece
def GripWheel(m):  # rubber drive wheel, 3.2 across, 1.8 wide, turns around X
    m.revolve([(0.6, -0.8), (1.3, -0.9), (1.45, -0.7), (1.45, 0.7), (1.3, 0.9), (0.6, 0.8), (0.6, -0.8)], sides=28, axis=X)
    for k in range(20):
        a = k / 20 * math.tau
        rot = Matrix.Rotation(a, 3, "X")
        m.box(rot @ Vector((0, 1.5, 0)), (1.5, 0.2, 0.22), 0, rot)
    m.cyl((-0.7, 0, 0), (0.7, 0, 0), 0.62, 20)
    for s in (-1, 1):
        for k in range(5):
            a = k / 5 * math.tau
            m.bolt((s * 0.7, 0.4 * math.cos(a), 0.4 * math.sin(a)), (s, 0, 0), 0.09)
    m.cyl((-1.0, 0, 0), (1.0, 0, 0), 0.22, 12)


def export(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m = Mesh()
    PIECES[name](m)
    bmesh.ops.triangulate(m.bm, faces=m.bm.faces[:])
    mesh = bpy.data.meshes.new(name)
    m.bm.to_mesh(mesh)
    m.bm.free()
    mesh.shade_smooth()
    mesh.set_sharp_from_angle(angle=math.radians(SHARP_ANGLE))
    triangles = len(mesh.polygons)
    if triangles > MAX_TRIANGLES:
        raise SystemExit(f"{name} has {triangles} triangles, over the {MAX_TRIANGLES} limit")
    low = [min(v.co[i] for v in mesh.vertices) for i in range(3)]
    high = [max(v.co[i] for v in mesh.vertices) for i in range(3)]
    thing = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(thing)
    painted = PAINT is not None and PAINT(name, mesh)
    options = dict(export_vertex_color="ACTIVE") if painted else {}
    bpy.ops.export_scene.gltf(
        filepath=str(OUT / f"{name}.glb"), export_format="GLB", export_yup=False, export_materials="NONE",
        export_animations=False, **options)
    size = [max(0.05, round(b - a, 3)) for a, b in zip(low, high)]
    middle = [round((a + b) / 2, 3) for a, b in zip(low, high)]
    return size, middle, triangles


def number(value):
    text = f"{value:.3f}".rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


def write_sizes(sizes):
    lines = [
        "--!strict",
        f"-- Written by scripts/{SOURCE}. Don't edit by hand.",
        f"-- The size of each piece in {FOLDER}, and where its middle is",
        "-- measured from the point it is placed by.",
        "",
        "export type KitPiece = { Size: Vector3, Middle: Vector3 }",
        "",
        "return {",
    ]
    for name in sorted(sizes):
        size, middle = sizes[name]
        vec = lambda v: f"Vector3.new({', '.join(number(n) for n in v)})"
        lines.append(f"\t{name} = {{ Size = {vec(size)}, Middle = {vec(middle)} }},")
    lines.append("} :: { [string]: KitPiece }")
    SIZES.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")


def main():
    wanted = sys.argv[1:]
    OUT.mkdir(parents=True, exist_ok=True)
    sizes = {}
    for name in PIECES:
        if wanted and not any(name.startswith(w) for w in wanted):
            continue
        size, middle, triangles = export(name)
        sizes[name] = (size, middle)
        print(f"KIT {name}: {triangles} triangles, {' x '.join(number(n) for n in size)}")
    if not wanted:
        write_sizes(sizes)


if __name__ == "__main__":
    main()
