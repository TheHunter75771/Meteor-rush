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
MAX_TRIANGLES = 15000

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


# --- Export ----------------------------------------------------------------------------


def export(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m = Mesh()
    PIECES[name](m)
    bmesh.ops.triangulate(m.bm, faces=m.bm.faces[:])
    mesh = bpy.data.meshes.new(name)
    m.bm.to_mesh(mesh)
    m.bm.free()
    mesh.shade_smooth()
    mesh.set_sharp_from_angle(angle=math.radians(35))
    triangles = len(mesh.polygons)
    if triangles > MAX_TRIANGLES:
        raise SystemExit(f"{name} has {triangles} triangles, over the {MAX_TRIANGLES} limit")
    low = [min(v.co[i] for v in mesh.vertices) for i in range(3)]
    high = [max(v.co[i] for v in mesh.vertices) for i in range(3)]
    thing = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(thing)
    bpy.ops.export_scene.gltf(
        filepath=str(OUT / f"{name}.glb"), export_format="GLB", export_yup=False, export_materials="NONE",
        export_animations=False)
    size = [max(0.05, round(b - a, 3)) for a, b in zip(low, high)]
    middle = [round((a + b) / 2, 3) for a, b in zip(low, high)]
    return size, middle, triangles


def number(value):
    text = f"{value:.3f}".rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


def write_sizes(sizes):
    lines = [
        "--!strict",
        "-- Written by scripts/make-refinery-kit.py. Don't edit by hand.",
        "-- The size of each piece in meshes/refinery, and where its middle is",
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


main()
