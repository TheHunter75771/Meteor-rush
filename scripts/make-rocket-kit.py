"""Makes the rocket kit: one GLB per piece in meshes/rocket, plus
src/server/World/RocketPieces.luau with the size of every piece.

Run it with Blender's Python module (pip install bpy):

    python scripts/make-rocket-kit.py              # every piece
    python scripts/make-rocket-kit.py Hull Engine  # only names starting so

The shape helpers and the exporter come from make-refinery-kit.py. All numbers
are studs. X is right (the launch tower's side), Y is up and -Z faces the
entrance of the launch site. Every piece is one mesh with no texture: the game
gives it a Roblox material and a color, so the rocket is several pieces
(white shell, red bands, dark trim). Everything is seeded by the piece's name,
so the files come out the same every time.
"""

import importlib.util
import math
import random
from pathlib import Path

import bpy  # noqa: F401  first: it makes bmesh and mathutils importable
import bmesh
from mathutils import Matrix, Vector, noise

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("village_kit", HERE / "make-village-kit.py")
village = importlib.util.module_from_spec(spec)
spec.loader.exec_module(village)
kit, stone = village.kit, village.stone

kit.OUT = HERE.parent / "meshes" / "rocket"
kit.SIZES = HERE.parent / "src" / "server" / "World" / "RocketPieces.luau"
kit.SOURCE, kit.FOLDER = "make-rocket-kit.py", "meshes/rocket"
kit.PIECES = {}
X, Y, Z = kit.X, kit.Y, kit.Z
TAU = math.tau

ROUND = 48  # sides of the rocket's body
BODY = 5.0  # its radius


def piece(build):
    """Registers a piece. Its function gets a mesh and its own random numbers."""
    def run(m):
        build(m, random.Random(build.__name__))
    kit.PIECES[build.__name__] = run
    return build


def spot(angle, radius, y):
    """A point around the Y axis. Angle 0 is +X, 90 is +Z."""
    a = math.radians(angle)
    return Vector((math.cos(a) * radius, y, math.sin(a) * radius))


def facing(angle):
    """Turns a box so its Z side looks away from the Y axis at this angle."""
    return Matrix.Rotation(math.radians(90 - angle), 3, "Y")


def ring(m, inner, outer, low, high, sides=ROUND, center=(0, 0, 0)):
    m.revolve([(inner, low), (outer, low), (outer, high), (inner, high), (inner, low)], center, sides)


def band(m, radius, low, high, thick=0.1, edge=0.05, sides=ROUND):
    """A strap around the body with sloped edges."""
    r = radius
    m.revolve([(r - 0.1, low), (r + thick - edge, low), (r + thick, low + edge), (r + thick, high - edge),
               (r + thick - edge, high), (r - 0.1, high), (r - 0.1, low)], sides=sides)


def rivets(m, radius, y, count, size=0.07, start=0.0):
    for i in range(count):
        a = start + i / count * 360
        m.bolt(spot(a, radius - 0.02, y), spot(a, 1, 0), size, 0.07)


# --- The body: 46 tall, stands on the engine section ------------------------------


@piece
def HullShell(m, r):
    profile = [(0, 0), (BODY - 0.25, 0), (BODY - 0.25, 0.5), (BODY, 0.7)]
    for y in (7.5, 15, 22.5, 30, 37.5):  # a groove where two plates meet
        profile += [(BODY, y - 0.12), (BODY - 0.09, y - 0.05), (BODY - 0.09, y + 0.05), (BODY, y + 0.12)]
    profile += [(BODY, 45.3), (BODY - 0.25, 45.5), (BODY - 0.25, 46), (0, 46)]
    m.revolve(profile, sides=ROUND)
    for y in (7.5, 15, 22.5, 30, 37.5):
        for off in (-0.45, 0.45):
            rivets(m, BODY, y + off, 48)
    for i in range(6):  # upright plate seams, moved over on every plate
        y = 0.9 + i * 7.5
        for k in range(4):
            a = 22 + k * 90 + (i % 2) * 45
            m.box(spot(a, BODY + 0.01, y + 3.3), (0.32, 6.2, 0.08), 0.03, facing(a))


@piece
def HullBands(m, r):
    for low, high in ((1.6, 3.6), (31.2, 32.0), (32.6, 36.4), (43.2, 44.6)):
        band(m, BODY, low, high)
    for a in (90, 270):  # long stripes up the front and back
        for k in range(-3, 4):
            b = a + k * 4
            m.box(spot(b, BODY + 0.03, 17.4), (0.37, 24.6, 0.12), 0.03, facing(b))


@piece
def HullTrim(m, r):
    for a in (38, 218):  # cable ducts running up the side, held by straps
        m.box(spot(a, BODY + 0.24, 22.5), (0.95, 40, 0.62), 0.18, facing(a))
        for i in range(14):
            y = 3.6 + i * 2.95
            m.box(spot(a, BODY + 0.28, y), (1.5, 0.3, 0.72), 0.06, facing(a))
            for s in (-0.62, 0.62):
                m.bolt(spot(a, BODY + 0.6, y) + facing(a) @ Vector((s, 0, 0)), spot(a, 1, 0), 0.07, 0.07)
    for a in (0, 142, 322):  # service panels with a vent and handles
        for y in (11.2, 26.4):
            rot = facing(a)
            m.box(spot(a, BODY + 0.02, y), (2.4, 3.2, 0.24), 0.07, rot)
            for k in range(5):
                tilt = rot @ Matrix.Rotation(0.6, 3, "X")
                m.box(spot(a, BODY + 0.16, y - 0.9 + k * 0.32), (1.7, 0.08, 0.3), 0, tilt)
            m.box(spot(a, BODY + 0.24, y + 1.1), (0.9, 0.14, 0.2), 0.04, rot)
            for sx in (-1.03, 1.03):
                for sy in (-1.4, 1.4):
                    m.bolt(spot(a, BODY + 0.13, y + sy) + rot @ Vector((sx, 0, 0)), spot(a, 1, 0), 0.08, 0.07)
    for i in range(34):  # rungs up the left side
        y = 4.4 + i * 1.2
        foot = [spot(180 + s, BODY - 0.05, y) for s in (-7, 7)]
        out = [spot(180 + s, BODY + 0.42, y) for s in (-7, 7)]
        m.pipe([foot[0], out[0], out[1], foot[1]], 0.07, 6, 0.12, 2)
    for a in (45, 135, 225, 315):  # small steering jets near the top
        rot = facing(a)
        m.box(spot(a, BODY + 0.2, 40.4), (1.5, 1.5, 0.6), 0.14, rot)
        for d in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0)):
            d = rot @ Vector(d)
            at = spot(a, BODY + 0.3, 40.4)
            m.cyl(at + d * 0.6, at + d * 1.15, 0.12, 10, 0.27)


# --- Engine section: 14 tall, nozzles at the bottom -------------------------------


@piece
def EngineSkirt(m, r):
    m.revolve([(0, 5.4), (6.1, 5.4), (6.2, 5.6), (6.2, 6.3), (6.05, 6.4), (BODY + 0.3, 11.4), (BODY, 12.2),
               (BODY, 13.6), (BODY - 0.25, 13.8), (0, 13.8)], sides=ROUND)
    for i in range(24):  # stiffening ribs down the flare
        a = i * 15 + 7.5
        m.beam(spot(a, 6.12, 6.5), spot(a, BODY + 0.36, 11.4), 0.22, 0.22, spot(a, 1, 0))
    rivets(m, 6.2, 5.95, 48, 0.08)
    rivets(m, BODY, 12.7, 48)


@piece
def EngineBands(m, r):
    ring(m, 5.6, 6.32, 5.2, 5.55)
    band(m, BODY, 12.95, 13.45)
    for a in (45, 135, 225, 315):  # access hatches between the fins
        rot = facing(a) @ Matrix.Rotation(-0.13, 3, "X")
        m.box(spot(a, 5.82, 8.8), (1.9, 2.4, 0.3), 0.08, rot)


@piece
def EngineFins(m, r):
    # Seen from the side: u is away from the rocket, v is up. The tips hang
    # past the launch mount's ring.
    outline = [(4.7, 13.4), (5.3, 13.2), (10.9, 6.4), (11.4, 1.6), (10.9, 1.2), (8.1, 5.0), (7.7, 5.7), (5.4, 5.8)]
    for a in (0, 90, 180, 270):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        m.extrude(outline, 0.5, lambda u, v, w: (c * u - s * w, v, s * u + c * w))
        for t in (0.25, 0.5, 0.75):  # raised ribs on both faces
            foot, tip = Vector((5.6, 11.8 - t * 5.4)), Vector((10.4 + t * 0.4, 7.0 - t * 4.2))
            for side in (-0.27, 0.27):
                p = [Vector((c * u - s * side, v, s * u + c * side)) for u, v in (foot, tip)]
                m.beam(p[0], p[1], 0.14, 0.18)


@piece
def EngineBells(m, r):
    spots = [(0, 0)] + [(math.cos(k * TAU / 4 + TAU / 8) * 3.35, math.sin(k * TAU / 4 + TAU / 8) * 3.35)
                        for k in range(4)]
    for x, z in spots:
        m.revolve([(0, 2.6), (0.5, 2.6), (0.95, 1.4), (1.42, 0), (1.56, 0), (1.56, 0.16), (1.4, 0.3), (1.2, 0.95),
                   (1.24, 1.08), (1.08, 1.35), (0.78, 2.3), (0.62, 3.0), (0.95, 3.5), (0.95, 4.4), (0.6, 4.6),
                   (0.6, 5.6), (0, 5.6)], (x, 0, z), 24)
        m.pipe([(x + 0.95, 5.5, z), (x + 1.3, 3.9, z), (x + 0.75, 2.3, z)], 0.13, 8, 0.4, 3)
        m.pipe([(x - 0.7, 5.5, z - 0.5), (x - 1.2, 4.0, z - 0.6), (x - 0.7, 2.6, z - 0.2)], 0.1, 8, 0.4, 3)
        for k in range(12):  # cooling ribs
            a = k * 30
            m.beam(Vector((x, 0, z)) + spot(a, 1.42, 0.35), Vector((x, 0, z)) + spot(a, 0.8, 2.25), 0.07, 0.07)
    ring(m, 2.3, 2.7, 4.6, 5.0, 24)


# --- Crew capsule and nose: 18 tall, with a spike ------------------------------------


def nose(h):
    """Radius of the capsule at a height."""
    if h <= 1.2:
        return BODY
    t = (h - 1.2) / 16.8
    return max(0.05, BODY * math.sqrt(max(0, 1 - t ** 2.1)) * (1 - 0.12 * t))


def slope(h):
    """How far the capsule's side leans back at a height (radians)."""
    return math.atan2(nose(h - 0.05) - nose(h + 0.05), 0.1)


WINDOWS = ((270, 9.0, 1.15), (225, 8.4, 0.8), (315, 8.4, 0.8), (180, 9.0, 1.0), (90, 9.0, 1.0))


@piece
def CapsuleShell(m, r):
    heights = [0.0, 0.6, 1.2] + [1.2 + 13.8 * (i / 22) for i in range(1, 23)]
    m.revolve([(0, 0)] + [(nose(h), h) for h in heights] + [(0, 15.0)], sides=ROUND)
    for y in (4.2, 12.2):
        rivets(m, nose(y), y, 40)


@piece
def CapsuleTip(m, r):
    heights = [15.0 + 2.9 * (i / 8) for i in range(9)]
    m.revolve([(0, 15.0), (nose(15) + 0.08, 14.9)] + [(nose(h) + 0.08, h) for h in heights] + [(0, 18)], sides=ROUND)
    m.cyl((0, 17.7, 0), (0, 22.6, 0), 0.22, 12, 0.06)
    m.revolve([(0, 19.0), (0.42, 19.3), (0.42, 19.5), (0, 19.8)], sides=14)
    band(m, BODY, 0.2, 1.1)
    band(m, nose(11.6) + 0.02, 11.3, 11.8)


@piece
def CapsuleTrim(m, r):
    for a, h, size in WINDOWS:  # window frames
        out = (spot(a, 1, 0) * math.cos(slope(h)) + Y * math.sin(slope(h))).normalized()
        at = spot(a, nose(h), h)
        m.revolve([(size, -0.35), (size + 0.34, -0.35), (size + 0.34, 0.14), (size + 0.22, 0.26), (size, 0.26),
                   (size, -0.35)], at, 28, out)
        side = out.cross(Y).normalized()
        up = side.cross(out).normalized()
        for k in range(10):
            b = k / 10 * TAU
            m.bolt(at + (side * math.cos(b) + up * math.sin(b)) * (size + 0.17) + out * 0.24, out, 0.06, 0.06)
    # The hatch on the tower's side: a frame, a door and its wheel.
    lean = Matrix.Rotation(slope(5.8), 3, "Z")
    at = spot(0, nose(5.8), 5.8)
    for y in (-2.75, 2.75):
        m.box(at + lean @ Vector((0.02, y, 0)), (0.6, 0.4, 3.9), 0.1, lean)
    for z in (-1.75, 1.75):
        m.box(at + lean @ Vector((0.02, 0, z)), (0.6, 5.2, 0.4), 0.1, lean)
    m.box(at + lean @ Vector((-0.02, 0, 0)), (0.3, 5.1, 3.1), 0.08, lean)
    out = lean @ X
    m.cyl(at + out * 0.1, at + out * 0.5, 0.18, 10)
    m.revolve([(0.55, -0.07), (0.7, -0.07), (0.7, 0.07), (0.55, 0.07), (0.55, -0.07)], at + out * 0.45, 20, out)
    for k in range(3):
        d = lean @ Vector((0, math.cos(k * TAU / 6), math.sin(k * TAU / 6)))
        m.beam(at + out * 0.45 - d * 0.6, at + out * 0.45 + d * 0.6, 0.1, 0.1)
    for y in (-1.6, 0, 1.6):
        m.box(at + lean @ Vector((0.3, y, 1.5)), (0.3, 0.5, 0.5), 0.06, lean)


@piece
def CapsuleGlass(m, r):
    for a, h, size in WINDOWS:
        out = (spot(a, 1, 0) * math.cos(slope(h)) + Y * math.sin(slope(h))).normalized()
        m.revolve([(0, -0.3), (size, -0.3), (size, 0.02), (size * 0.6, 0.14), (0, 0.18)], spot(a, nose(h), h), 28, out)


# --- Launch tower: 12 x 12, sections 11.5 tall ------------------------------------------

RISE, HALF = 11.5, 6.0


@piece
def TowerSection(m, r):  # from y 0 to 11.5; the ladder is on the +X side
    posts = [(x, z) for x in (-HALF + 0.5, HALF - 0.5) for z in (-HALF + 0.5, HALF - 0.5)]
    for x, z in posts:
        for w, d in ((1.0, 0.22), (0.22, 1.0)):
            m.box((x, RISE / 2, z), (w, RISE, d), 0.03)
        for y in (0.5, RISE - 0.5):
            for s in (-0.3, 0.3):
                for f in (-1, 1):
                    m.bolt((x + s, y, z + f * 0.11), Z * f, 0.09, 0.08)
    e = HALF - 0.5
    for y in (0.25, RISE / 2):
        for s in (-1, 1):
            m.box((0, y, s * e), (11, 0.5 if y < 1 else 0.36, 0.3), 0.04)
            m.box((s * e, y, 0), (0.3, 0.5 if y < 1 else 0.36, 11), 0.04)
    half = RISE / 2
    for low in (0.4, half + 0.2):  # crossed braces on the front, back and rocket side
        high = low + half - 0.6
        for s in (-1, 1):
            m.beam((-e, low, s * e), (e, high, s * e), 0.26, 0.26, Z)
            m.beam((e, low, s * e), (-e, high, s * e), 0.26, 0.26, Z)
        m.beam((-e, low, -e), (-e, high, e), 0.26, 0.26, X)
        m.beam((-e, low, e), (-e, high, -e), 0.26, 0.26, X)
        for s in (-1, 1):
            m.box((0, (low + high) / 2, s * e), (1.1, 1.1, 0.42), 0.05)
        m.box((-e, (low + high) / 2, 0), (0.42, 1.1, 1.1), 0.05)


@piece
def TowerFloor(m, r):  # a steel grating with its top at the origin
    for i in range(23):
        m.box((-5.5 + i * 0.5, -0.12, 0), (0.09, 0.24, 11.4))
    for i in range(8):
        m.box((0, -0.16, -5.25 + i * 1.5), (11.4, 0.16, 0.1))
    for s in (-1, 1):
        m.box((0, -0.2, s * 5.75), (11.8, 0.42, 0.22))
        m.box((s * 5.75, -0.2, 0), (0.22, 0.42, 11.8))
        m.box((0, -0.35, s * 2), (11.4, 0.4, 0.3))


@piece
def TowerRail(m, r):  # 11.6 long along X, stands on the origin
    for i in range(5):
        x = -5.7 + i * 2.85
        m.cyl((x, 0, 0), (x, 3.4, 0), 0.1, 8)
        m.box((x, 0.06, 0), (0.42, 0.12, 0.42), 0.03)
    for y in (1.8, 3.4):
        m.pipe([(-5.75, y, 0), (5.75, y, 0)], 0.1, 8)
    m.box((0, 0.3, 0), (11.5, 0.5, 0.08))


@piece
def TowerLadder(m, r):  # one section, 11.5 tall; climb it from +X, origin on the tower's face
    for z in (-0.9, 0.9):
        m.box((0.9, RISE / 2, z), (0.3, RISE, 0.14), 0.03)
        for y in (2, 9.5):
            m.box((0.4, y, z), (0.9, 0.24, 0.14))
    for i in range(10):
        m.cyl((0.9, 0.6 + i * 1.15, -0.9), (0.9, 0.6 + i * 1.15, 0.9), 0.08, 8)
    for y in (2.9, 6.7, 10.5):  # the cage around the climber
        points = [Vector((0.9 + math.sin(k / 10 * math.pi) * 3.4, y, -math.cos(k / 10 * math.pi) * 1.9))
                  for k in range(11)]
        for a, b in zip(points, points[1:]):
            m.beam(a, b, 0.08, 0.32)
    for k in (2, 4, 6, 8):
        x, z = 0.9 + math.sin(k / 10 * math.pi) * 3.4, -math.cos(k / 10 * math.pi) * 1.9
        m.box((x, RISE / 2 + 0.95, z), (0.12, RISE - 1.9, 0.12))


@piece
def CraneMast(m, r):  # stands on the top floor
    for x in (-5.5, 5.5):
        for z in (-5.5, 5.5):
            m.beam((x, 0, z), (x * 0.36, 13, z * 0.36), 0.5, 0.5)
    for y, k in ((4.4, 0.785), (8.8, 0.57)):
        e = 5.5 * k
        for s in (-1, 1):
            m.beam((-e, y, s * e), (e, y, s * e), 0.26, 0.26)
            m.beam((s * e, y, -e), (s * e, y, e), 0.26, 0.26)
    m.box((0, 13.2, 0), (5, 0.6, 5), 0.08)
    m.revolve([(0, 13.5), (1.7, 13.5), (1.7, 14.1), (1.3, 14.3), (0, 14.3)], sides=20)


@piece
def CraneJib(m, r):  # three long bars with zigzag bracing, reaching to -X; same origin as the mast
    a, b = -36, 14
    for y, z in ((14.7, -1.1), (14.7, 1.1), (17.0, 0)):
        m.beam((a, y, z), (b, y, z), 0.3, 0.3)
    n = 25
    for i in range(n):
        x0, x1 = a + (b - a) * i / n, a + (b - a) * (i + 1) / n
        mid = (x0 + x1) / 2
        for z in (-1.1, 1.1):
            m.beam((x0, 14.7, z), (mid, 17.0, 0), 0.13, 0.13)
            m.beam((mid, 17.0, 0), (x1, 14.7, z), 0.13, 0.13)
        m.beam((x0, 14.7, -1.1), (x1, 14.7, 1.1), 0.1, 0.1)
    m.box((11.6, 13.4, 0), (3.6, 2.6, 2.6), 0.12)  # counterweights
    for i in range(3):
        m.box((10.4 + i * 1.2, 13.4, 0), (0.1, 2.75, 2.75))
    m.box((1.2, 15.6, 2.3), (2.6, 2.8, 2.2), 0.14)  # driver's cab
    m.box((-28, 14.2, 0), (2.4, 0.6, 2.6), 0.08)  # trolley, rope and hook
    for z in (-0.5, 0.5):
        m.cyl((-28, 14, z), (-28, 10.2, z * 0.4), 0.06, 6)
    m.box((-28, 9.8, 0), (0.8, 1.0, 0.7), 0.12)
    m.pipe([(-28, 9.4, 0), (-28, 8.7, 0), (-27.5, 8.3, 0), (-27.3, 8.8, 0)], 0.14, 8, 0.2, 3)


@piece
def ArmBridge(m, r):  # from the tower (x 0) to the rocket (x -16.6), floor top at the origin
    long = 11.4
    for i in range(24):
        m.box((-0.25 - i * long / 24, -0.1, 0), (0.09, 0.2, 4.6))
    for z in (-2.3, 2.3):
        m.box((-long / 2, -0.25, z), (long, 0.55, 0.3), 0.04)
        m.box((-long / 2, 7.6, z), (long, 0.36, 0.3), 0.04)
        m.box((-long / 2, 3.4, z), (long, 0.18, 0.18), 0.03)
        for i in range(5):
            x = -0.2 - i * (long - 0.4) / 4
            m.box((x, 3.7, z), (0.26, 7.6, 0.26), 0.03)
        for i in range(4):
            x0, x1 = -0.2 - i * (long - 0.4) / 4, -0.2 - (i + 1) * (long - 0.4) / 4
            low, high = (3.4, 7.5) if i % 2 else (7.5, 3.4)
            m.beam((x0, low, z), (x1, high, z), 0.16, 0.16, Z)
    for i in range(5):
        x = -0.2 - i * (long - 0.4) / 4
        m.box((x, 7.7, 0), (0.24, 0.24, 4.6))
    m.beam((0, -7, 0), (-7.4, -0.5, 0), 0.5, 0.5)  # the strut underneath
    m.box((-7.4, -0.55, 0), (0.7, 0.4, 4.7), 0.05)


@piece
def ArmRoom(m, r):  # the white room at the rocket's hatch, same origin as ArmBridge
    x0, x1 = -11.4, -16.2
    mid, long = (x0 + x1) / 2, x0 - x1
    m.box((mid, -0.2, 0), (long, 0.4, 6.6), 0.06)
    m.box((mid, 8.2, 0), (long + 0.4, 0.4, 7.0), 0.1)
    for z in (-3.15, 3.15):
        for low, high in ((0, 3.2), (6.0, 8.0)):
            m.box((mid, (low + high) / 2, z), (long, high - low, 0.3), 0.05)
        for x in (x0 - 0.4, x1 + 0.4):
            m.box((x, 4.6, z), (0.8, 2.8, 0.3), 0.05)
    for z in (-2.75, 2.75):
        m.box((x0 - 0.15, 4, z), (0.3, 8, 1.0), 0.05)
    # A folded rubber collar that seals against the capsule.
    for i in range(3):
        x = x1 - 0.12 - i * 0.26
        for y in (-0.1, 7.9):
            m.box((x, y, 0), (0.16, 0.5 + (i % 2) * 0.2, 5.6), 0.04)
        for z in (-2.7, 2.7):
            m.box((x, 3.9, z), (0.16, 8, 0.5 + (i % 2) * 0.2), 0.04)


@piece
def TowerFooting(m, r):  # concrete feet and base, top at y 0.8
    m.box((0, 0.2, 0), (14.4, 1.2, 14.4), 0.14)
    for x in (-5.5, 5.5):
        for z in (-5.5, 5.5):
            m.box((x, 0.75, z), (2.4, 0.5, 2.4), 0.1)
    m.box((8.4, 0, 0), (3.4, 0.8, 4), 0.1)


# --- Pad ------------------------------------------------------------------------------------

PAD, TOP, TRENCH = 20.0, 3.0, 4.0  # half width, height, half width of the flame trench


def octagon(size):
    k = size * math.tan(math.pi / 8)
    return [(size, -k), (size, k), (k, size), (-k, size), (-size, k), (-size, -k), (-k, -size), (k, -size)]


def clip(points, axis, limit, keep):
    """Cuts a polygon with an upright or level line and keeps one side."""
    out = []
    for i, a in enumerate(points):
        b = points[(i + 1) % len(points)]
        ina, inb = (a[axis] - limit) * keep >= 0, (b[axis] - limit) * keep >= 0
        if ina:
            out.append(a)
        if ina != inb:
            t = (limit - a[axis]) / (b[axis] - a[axis])
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return out


def slab(m, outline, low, high):
    m.extrude(outline, high - low, lambda u, v, w: (u, (low + high) / 2 + w, v))


@piece
def PadSlab(m, r):  # an octagon with a trench from the middle to the back
    shape = octagon(PAD)
    parts = [clip(shape, 0, TRENCH, 1), clip(shape, 0, -TRENCH, -1),
             clip(clip(clip(shape, 0, TRENCH, -1), 0, -TRENCH, 1), 1, -7, -1)]
    for part in parts:
        slab(m, part, -1, TOP - 0.25)
    inner = octagon(PAD - 0.25)
    for part in (clip(inner, 0, TRENCH + 0.12, 1), clip(inner, 0, -TRENCH - 0.12, -1),
                 clip(clip(clip(inner, 0, TRENCH + 0.12, -1), 0, -TRENCH - 0.12, 1), 1, -7.12, -1)):
        slab(m, part, TOP - 0.25, TOP)
    slab(m, clip(clip(clip(shape, 0, TRENCH, -1), 0, -TRENCH, 1), 1, -7, 1), -1, 0.3)
    for i in range(3):  # front steps
        m.box((0, 0.35 + i * 0.95 - 0.7, -PAD - 3.6 + i * 1.5), (11, 1.4, 1.7 + 0.2 * i), 0.06)
    for s in (-1, 1):
        m.box((s * 5.9, 1.1, -PAD - 2), (0.9, 2.9, 4.8), 0.12)
    for a in range(8):  # buttresses at the corners
        p = spot(a * 45 + 22.5, PAD / math.cos(math.pi / 8) - 0.1, 0.9)
        m.box(p, (1.5, 3.4, 1.3), 0.12, facing(a * 45 + 22.5))


@piece
def PadSteel(m, r):  # edges of the trench, a railing round the back and drain covers
    for s in (-1, 1):
        m.box((s * (TRENCH + 0.12), TOP - 0.2, 6.2), (0.5, 0.6, 26.8), 0.06)
        for i in range(12):
            m.bolt((s * (TRENCH + 0.2), TOP + 0.08, -6 + i * 2.3), Y, 0.12, 0.08)
    m.box((0, TOP - 0.2, -7.1), (8.6, 0.6, 0.5), 0.06)
    path = [(-19.4, 8), (-19.4, -7.7), (-7.7, -19.4)]
    for s in (-1, 1):
        for (ax, az), (bx, bz) in zip(path, path[1:]):
            a, b = Vector((ax * s, TOP, az)), Vector((bx * s, TOP, bz))
            n = max(2, round((b - a).length / 3.2))
            for i in range(n + 1):
                p = a.lerp(b, i / n)
                m.cyl(p, p + Y * 3.4, 0.12, 8)
                m.box(p + Y * 0.06, (0.5, 0.14, 0.5), 0.03)
            for y in (1.8, 3.4):
                m.pipe([a + Y * y, b + Y * y], 0.11, 8)
    for x in (-13, 13):
        for z in (-9, 6):
            m.box((x, TOP + 0.02, z), (3, 0.12, 1.6), 0.03)
            for i in range(9):
                m.box((x - 1.2 + i * 0.3, TOP + 0.1, z), (0.1, 0.08, 1.4))


@piece
def PadPaint(m, r):  # yellow warning marks, a hair above the concrete
    y = TOP + 0.015
    for i in range(48):  # broken circle around the rocket
        a = i * 7.5
        p = spot(a, 13.6, y)
        if abs(p.x) > TRENCH + 0.8 or p.z < -8:
            if i % 4 != 3:
                m.box(p, (1.75, 0.05, 0.55), 0, facing(a))
    for s in (-1, 1):  # slanted bars along the trench
        for i in range(12):
            m.box((s * (TRENCH + 1.25), y, -5.2 + i * 2.0), (1.3, 0.05, 0.6), 0, Matrix.Rotation(s * 0.6, 3, "Y"))
    for x in (-3.6, -1.2, 1.2, 3.6):  # top of the steps
        m.box((x, y, -18.9), (1.5, 0.05, 0.6), 0, Matrix.Rotation(0.5, 3, "Y"))


@piece
def PadMount(m, r):  # the ring that holds the rocket, 8 above the pad's top (its origin)
    ring(m, 5.5, 7.4, 7.1, 8.0, 40)
    ring(m, 5.3, 7.6, 7.85, 8.02, 40)
    for a in (45, 135, 225, 315):
        out = spot(a, 1, 0)
        side = Vector((-out.z, 0, out.x))
        foot, head = out * 10.2, out * 6.8 + Y * 7.2
        for s in (-1, 1):
            m.beam(foot + side * s * 1.5 + Y * 0.3, head + side * s * 0.9, 0.8, 0.8, out)
        for t in (0.25, 0.55, 0.82):
            p = foot.lerp(head, t)
            w = 1.5 - 0.6 * t
            m.beam(p - side * w, p + side * w, 0.4, 0.4)
        m.beam(foot - side * 1.4 + Y * 0.4, foot.lerp(head, 0.55) + side * 1.1, 0.26, 0.26, out)
        m.beam(foot + side * 1.4 + Y * 0.4, foot.lerp(head, 0.55) - side * 1.1, 0.26, 0.26, out)
        m.box(foot + Y * 0.2, (4.6, 0.4, 2.6), 0.08, facing(a))
        for s in (-1.9, 1.9):
            for d in (-0.9, 0.9):
                m.bolt(foot + side * s + out * d + Y * 0.4, Y, 0.2, 0.2)
        # A clamp that holds the rocket down until launch.
        at = out * 7.5 + Y * 8.2
        m.box(at, (1.5, 1.1, 1.3), 0.14, facing(a))
        m.beam(at + Y * 0.3 - out * 0.2, out * 6.25 + Y * 8.9, 0.8, 0.45, out)
        m.cyl(at - side * 0.95 + Y * 0.1, at + side * 0.95 + Y * 0.1, 0.24, 10)
    for i in range(24):
        a = i * 15 + 7.5
        m.bolt(spot(a, 7.0, 8.0), Y, 0.14, 0.12)


@piece
def PadDeflector(m, r):  # turns the engine fire out along the trench
    n, back = 9, []
    for i in range(n + 1):
        t = i / n
        back.append((-6.6 + 13.5 * t, 0.3 + 5.4 * (1 - t) ** 2.4))
    outline = [(-6.9, 0.2)] + [(z, y) for z, y in back] + [(6.9, 0.2)]
    m.extrude(outline, 7.6, lambda u, v, w: (w, v, u))
    for s in (-3.0, -1.5, 0, 1.5, 3.0):
        for (z0, y0), (z1, y1) in zip(back, back[1:]):
            m.beam((s, y0 + 0.05, z0), (s, y1 + 0.05, z1), 0.16, 0.16)


# --- Fuel -------------------------------------------------------------------------------------


@piece
def TankShell(m, r):  # an upright tank, 21 tall
    profile = [(0, 2.6)]
    profile += [(4 * math.sin(k / 8 * math.pi / 2), 4.6 - 2.0 * math.cos(k / 8 * math.pi / 2)) for k in range(1, 9)]
    profile += [(4 * math.cos(k / 8 * math.pi / 2), 18.6 + 2.0 * math.sin(k / 8 * math.pi / 2)) for k in range(0, 8)]
    m.revolve(profile + [(0, 20.6)], sides=40)
    for y in (4.7, 9.3, 13.9, 18.5):
        band(m, 4, y - 0.1, y + 0.1, 0.07, 0.03, 40)
    for y in (7, 11.6, 16.2):
        rivets(m, 4, y, 30, 0.06)


@piece
def TankSteel(m, r):  # legs, ladder, pipes and valves of the same tank
    for a in (45, 135, 225, 315):
        m.beam(spot(a, 4.4, 0), spot(a, 4.0, 7.2), 0.7, 0.7, spot(a, 1, 0))
        m.box(spot(a, 4.4, 0.15), (1.6, 0.3, 1.6), 0.05, facing(a))
        m.beam(spot(a, 4.35, 0.8), spot(a + 90, 4.1, 5.6), 0.2, 0.2)
        m.beam(spot(a + 90, 4.35, 0.8), spot(a, 4.1, 5.6), 0.2, 0.2)
    for z in (-0.8, 0.8):
        m.box((-4.7, 10.8, z), (0.16, 20.4, 0.24), 0.03)
    for i in range(17):
        m.cyl((-4.7, 1.2 + i * 1.18, -0.8), (-4.7, 1.2 + i * 1.18, 0.8), 0.07, 6)
    for k in range(16):  # railing around the top
        a = k * 22.5
        p = spot(a, 3.4, 18.9)
        m.cyl(p, p + Y * 2.7, 0.07, 6)
        q = spot(a + 22.5, 3.4, 18.9)
        for y in (1.5, 2.7):
            m.cyl(p + Y * y, q + Y * y, 0.07, 6)
    m.pipe([(0, 2.8, 0), (0, 1.3, 0), (-6.2, 1.3, 0)], 0.36, 12, 0.7, 5)
    m.cyl((-3, 1.3, 0), (-2.7, 1.3, 0), 0.62, 14)
    m.cyl((-4.6, 1.3, 0), (-4.3, 1.3, 0), 0.62, 14)
    m.cyl((-3.65, 1.3, 0), (-3.65, 2.5, 0), 0.12, 8)
    ring(m, 0.42, 0.56, 2.45, 2.6, 18, (-3.65, 0, 0))
    m.beam((-4.15, 2.52, 0), (-3.15, 2.52, 0), 0.1, 0.1)
    m.pipe([(0, 20.4, 0), (0, 21.6, 0), (1.2, 21.6, 0), (1.2, 21.0, 0)], 0.18, 8, 0.3, 3)


@piece
def FuelLine(m, r):  # from the tanks to the pad's edge; origin is the pad's middle on the ground
    for z in (14, 25):
        m.pipe([(28, 1.3, z), (24.5, 1.3, z), (24.5, 1.3, 11)] if z == 25 else [(28, 1.3, z), (24.5, 1.3, z)],
               0.36, 12, 0.9, 5)
    m.pipe([(24.5, 1.3, 14), (24.5, 1.3, 10), (21.0, 1.3, 10)], 0.42, 12, 0.9, 5)
    for x, z in ((24.5, 22), (24.5, 17.5), (22.4, 10)):
        m.box((x, 0.4, z), (1.2, 0.9, 1.0), 0.08)
        m.box((x, 1.3, z), (1.1, 1.1, 0.3) if z > 12 else (0.3, 1.1, 1.1), 0.06)
    m.box((20.8, 1.4, 10), (0.9, 1.7, 1.7), 0.12)  # pump
    m.cyl((20.8, 2.2, 10), (20.8, 3.0, 10), 0.5, 14)


@piece
def PadLine(m, r):  # carries the fuel on over the pad and up to the engines
    m.pipe([(20.6, 1.4, 10), (19.0, 1.4, 10), (19.0, 3.7, 10), (12, 3.7, 10), (10.6, 3.7, 3), (7.2, 3.7, 1.2),
            (7.2, 10.2, 1.2)], 0.34, 12, 0.8, 5)
    for p in ((16, 10), (12.6, 10), (11.0, 5)):
        m.box((p[0], 3.25, p[1]), (0.9, 0.5, 0.9), 0.06)
    m.box((7.2, 7, 1.2), (1.0, 0.4, 1.0), 0.06)


# --- Wiring ---------------------------------------------------------------------------------------


@piece
def FloodMast(m, r):  # 30 tall; the lamps look toward -Z
    m.box((0, 0.35, 0), (4, 0.9, 4), 0.14)
    for x in (-1, 1):
        for z in (-1, 1):
            m.beam((x * 1.2, 0.8, z * 1.2), (x * 0.55, 26, z * 0.55), 0.24, 0.24)
    for i in range(10):
        y0, y1 = 0.9 + i * 2.5, 0.9 + (i + 1) * 2.5
        w0, w1 = 1.2 - 0.65 * y0 / 26, 1.2 - 0.65 * y1 / 26
        flip = 1 if i % 2 else -1
        for s in (-1, 1):
            m.beam((-w0 * flip, y0, s * w0), (w1 * flip, y1, s * w1), 0.13, 0.13)
            m.beam((s * w0, y0, -w0 * flip), (s * w1, y1, w1 * flip), 0.13, 0.13)
    m.box((0, 26.2, 0), (7.4, 0.4, 2.0), 0.06)
    tilt = Matrix.Rotation(-0.45, 3, "X")
    for y in (27.6, 30.0):
        m.box((0, y, 0.2), (7.4, 0.24, 0.24), 0.04)
        for x in (-2.5, 0, 2.5):
            at = Vector((x, y, -0.35))
            m.box(at, (2.0, 1.9, 0.7), 0.16, tilt)
            for k in range(5):
                m.box(at + tilt @ Vector((-0.8 + k * 0.4, 0, 0.5)), (0.1, 1.5, 0.4), 0, tilt)
    for x in (-3.4, 3.4):
        m.box((x, 28.4, 0.2), (0.24, 4.2, 0.24), 0.04)
    m.box((1.5, 4, -1.2), (1.2, 1.8, 0.6), 0.08)


@piece
def FloodLens(m, r):  # the glowing faces of the same lamps
    tilt = Matrix.Rotation(-0.45, 3, "X")
    for y in (27.6, 30.0):
        for x in (-2.5, 0, 2.5):
            m.box(Vector((x, y, -0.35)) + tilt @ Vector((0, 0, -0.38)), (1.6, 1.5, 0.1), 0.04, tilt)


@piece
def CableRun(m, r):  # 12 long along Z: a tray with five cables, on the ground
    m.box((0, 0.12, 0), (2.4, 0.12, 12))
    for s in (-1.2, 1.2):
        m.box((s, 0.35, 0), (0.1, 0.6, 12))
    for i in range(6):
        m.box((0, 0.1, -5 + i * 2), (2.7, 0.2, 0.3))
    for k, rad in enumerate((0.2, 0.15, 0.22, 0.14, 0.18)):
        x = -0.85 + k * 0.42
        m.pipe([(x + r.uniform(-0.07, 0.07), 0.2 + rad, -6 + i * 2) if 0 < i < 6 else (x, 0.2 + rad, -6 + i * 2)
                for i in range(7)], rad, 8)


@piece
def PowerBank(m, r):  # three switch cabinets on a plinth, doors toward -Z
    m.box((0, 0.25, 0), (9.6, 0.7, 3.4), 0.1)
    for i in range(3):
        x = -3 + i * 3
        m.box((x, 3.6, 0), (2.9, 6.2, 2.6), 0.1)
        m.box((x, 3.6, -1.32), (2.5, 5.6, 0.12), 0.04)
        for k in range(6):
            m.box((x, 1.4 + k * 0.24, -1.42), (1.7, 0.09, 0.12))
        m.box((x + 0.95, 3.6, -1.46), (0.18, 0.9, 0.2), 0.05)
        m.cyl((x - 0.5, 5.3, -1.34), (x - 0.5, 5.3, -1.5), 0.4, 16)
        m.pipe([(x, 6.6, 0.4), (x, 7.7, 0.4), (x, 7.7, 2.2), (x, 0.3, 2.2)], 0.26, 10, 0.5, 4)
    m.box((0, 6.85, 0), (9.4, 0.24, 3.0), 0.05)


@piece
def Umbilicals(m, r):  # hoses from the tower to the rocket; origin is the pad's middle on the ground
    for y, a, sag in ((26, 14, 2.6), (39, -14, 3.0), (52, 14, 2.4)):
        hull = spot(a, BODY + 0.2, y - 1)
        m.box(spot(a, BODY + 0.25, y - 1), (2.2, 2.4, 0.7), 0.1, facing(a))
        z = hull.z
        m.box((22.2, y + 1.5, z), (1.2, 2.4, 3.2), 0.1)
        for k in range(3):
            off = (k - 1) * 0.75
            start, end = Vector((21.7, y + 1.5, z + off)), hull + Vector((0.3, 0, off * 0.8))
            points = []
            for i in range(13):
                t = i / 12
                p = start.lerp(end, t)
                p.y -= math.sin(t * math.pi) * (sag + k * 0.35)
                points.append(p)
            m.pipe(points, 0.26 if k == 1 else 0.19, 8)


# --- Control building (18 x 14, door toward -Z) -------------------------------------------------------


@piece
def HutWalls(m, r):  # concrete panels with openings for a wide window and a door
    h = 9.0
    m.box((0, 0.2, 0), (19.4, 1.0, 15.4), 0.12)
    m.box((0, h / 2 + 0.6, 6.7), (18, h, 0.7), 0.06)
    for s in (-1, 1):
        for z in (-4.6, 0, 4.6):
            m.box((s * 8.7, h / 2 + 0.6, z), (0.7, h, 4.5), 0.08)
    m.box((-1.6, 1.8, -6.7), (14.8, 2.4, 0.7), 0.06)  # under the window
    m.box((0, 8.6, -6.7), (18, 2.0, 0.7), 0.06)
    for x, w in ((-8.5, 1.0), (3.3, 1.0), (8.5, 1.0)):
        m.box((x, 5.1, -6.7), (w, 9.0, 0.72), 0.06)
    m.box((0, 0.1, -8.4), (18, 0.4, 2.2), 0.06)


@piece
def HutRoof(m, r):  # a flat roof with a raised edge
    m.box((0, 9.85, 0), (20, 0.6, 16), 0.1)
    for s in (-1, 1):
        m.box((0, 10.4, s * 7.7), (20, 1.0, 0.6), 0.1)
        m.box((s * 9.7, 10.4, 0), (0.6, 1.0, 16), 0.1)
    m.box((5, 11.2, 3), (4, 2.2, 3.4), 0.14)
    for i in range(6):
        m.box((5, 10.6 + i * 0.28, 1.24), (3.2, 0.1, 0.2))
    m.revolve([(0, 12.3), (1.2, 12.3), (1.2, 12.6), (0, 12.6)], (5, 0, 3), 20)


@piece
def HutTrim(m, r):  # window bars, door frame, door and a canopy
    for y in (3.05, 7.55):
        m.box((-2.6, y, -6.75), (11, 0.24, 0.9), 0.04)
    for i in range(5):
        m.box((-8 + i * 2.7, 5.3, -6.75), (0.22, 4.5, 0.6), 0.04)
    m.box((5.9, 7.5, -6.8), (4.5, 0.4, 0.9), 0.05)
    for x in (3.9, 7.9):
        m.box((x, 4.0, -6.8), (0.4, 7.2, 0.9), 0.05)
    # The door stands open against the wall.
    m.box((8.6, 3.9, -8.7), (0.3, 6.6, 3.6), 0.05)
    m.cyl((8.2, 3.7, -10.1), (9.0, 3.7, -10.1), 0.14, 8)
    m.box((5.9, 8.3, -8.6), (6.6, 0.3, 4.0), 0.08)
    for x in (3.2, 8.6):
        m.beam((x, 9.4, -7), (x, 8.4, -10.3), 0.12, 0.12)


@piece
def HutDesk(m, r):  # a long control desk facing the window
    m.box((0, 2.9, 0), (11, 0.24, 3.2), 0.06)
    for x in (-5.2, 0, 5.2):
        m.box((x, 1.4, 0.2), (0.3, 2.8, 2.6), 0.04)
    lean = Matrix.Rotation(-0.5, 3, "X")
    m.box((0, 3.4, -0.9), (10.8, 1.2, 0.3), 0.05, lean)
    for i in range(22):  # knobs and switches
        x = -5 + i * 0.476
        p = Vector((x, 3.35 + (i % 3) * 0.2, -0.72 - (i % 3) * 0.1))
        m.cyl(p, p + Vector((0, 0.1, 0.22)), 0.1, 8)
    for x in (-3.8, 0, 3.8):
        m.box((x, 5.0, -1.0), (3.2, 2.3, 0.4), 0.1)
        m.box((x, 3.6, -1.0), (0.4, 0.8, 0.3))
    m.cyl((5.0, 3.0, 0.9), (5.0, 3.5, 0.9), 0.24, 12)


@piece
def Dish(m, r):  # looks along -Z and up; origin where it meets its stand
    out = Vector((0, 0.7, -1)).normalized()
    bowl = [(0, 0.5)] + [(k * 0.5, 0.5 + (k * 0.5) ** 2 * 0.075) for k in range(1, 11)]
    back = [(p, h - 0.18) for p, h in reversed(bowl)]
    m.revolve(bowl + back, sides=36, axis=out)
    side = X
    up = side.cross(out).normalized()
    for k in range(3):
        a = k / 3 * TAU
        p = (side * math.cos(a) + up * math.sin(a)) * 4.4 + out * 1.95
        m.cyl(p, out * 5.4, 0.09, 6)
    m.cyl(out * 5.1, out * 6.1, 0.42, 12, 0.25)
    for k in range(12):
        a = k / 12 * TAU
        d = side * math.cos(a) + up * math.sin(a)
        m.beam(out * 0.2 + d * 0.5, d * 4.6 + out * 1.75, 0.1, 0.22, out)


@piece
def DishStand(m, r):
    m.cyl((0, 0, 0), (0, 0.3, 0), 1.5, 20)
    m.cyl((0, 0.3, 0), (0, 3.4, 0), 0.6, 16, 0.5)
    m.box((0, 3.7, 0), (1.9, 1.3, 1.5), 0.2)
    for s in (-1.05, 1.05):
        m.cyl((s - 0.15, 4.0, 0), (s + 0.15, 4.0, 0), 0.65, 16)
    for k in range(8):
        m.bolt(spot(k * 45, 1.2, 0.3), Y, 0.12, 0.12)


@piece
def DraftTable(m, r):  # a slanted drawing table; the top faces -Z. Its drawing goes on top
    for x in (-3.2, 3.2):
        m.beam((x, 0, -1.4), (x * 0.96, 3.4, 0.6), 0.36, 0.3)
        m.beam((x, 0, 1.6), (x * 0.96, 3.8, -0.4), 0.36, 0.3)
    m.box((0, 1.4, 0.2), (6.4, 0.24, 0.3), 0.04)
    lean = Matrix.Rotation(-0.42, 3, "X")
    m.box((0, 3.9, 0.1), (8, 0.3, 5), 0.06, lean)
    m.box(Vector((0, 3.9, 0.1)) + lean @ Vector((0, 0.25, -2.4)), (8, 0.3, 0.24), 0.04, lean)
    m.box((4.9, 0.9, 0.4), (1.3, 1.8, 1.3), 0.08)
    for i in range(5):  # rolled-up plans in the box
        x, z = 4.9 + r.uniform(-0.35, 0.35), 0.4 + r.uniform(-0.35, 0.35)
        m.cyl((x, 0.5, z), (x + r.uniform(-0.4, 0.4), 3.4 + r.uniform(-0.4, 0.4), z + r.uniform(-0.3, 0.3)), 0.17, 10)


@piece
def StarGlobe(m, r):  # rings around a globe, for the star chart
    m.revolve([(0, 0), (2.2, 0), (2.2, 0.4), (1.7, 0.6), (0.6, 0.9), (0.4, 1.4), (0.4, 2.6), (0.8, 3.0), (0, 3.1)],
              sides=28)
    c = Vector((0, 6.4, 0))
    m.cyl((0, 3, 0), (0, 3.5, 0), 0.3, 12)
    for axis, rad in ((X, 3.1), (Z, 2.85), (Vector((0.4, 1, 0.2)), 2.6), (Vector((-0.6, 1, 0.3)), 2.35)):
        m.revolve([(rad - 0.14, -0.14), (rad, -0.14), (rad, 0.14), (rad - 0.14, 0.14), (rad - 0.14, -0.14)], c, 48,
                  axis.normalized())
    m.cyl(c - Vector((1, 2.6, 0.2)).normalized() * 3, c + Vector((1, 2.6, 0.2)).normalized() * 3, 0.08, 8)


# --- Stands for parts that wait to be put together ----------------------------------------------------


@piece
def EngineCradle(m, r):  # holds the engine section 1.2 above the ground
    for a in (45, 135, 225, 315):
        m.beam(spot(a, 7.4, 0.2), spot(a, 5.9, 6.2), 0.6, 0.6, spot(a, 1, 0))
        m.box(spot(a, 7.4, 0.2), (2.0, 0.5, 2.0), 0.08, facing(a))
        m.beam(spot(a, 7.1, 1.4), spot(a + 90, 7.1, 1.4), 0.36, 0.36)
    ring(m, 5.5, 6.5, 6.1, 6.6, 32)


@piece
def HullSaddle(m, r):  # one of three; the hull lies along X, its middle 7 above the ground
    outline = [(-6.4, 0), (6.4, 0), (5.6, 5.6)]
    outline += [(math.sin(t) * 5.15, 7 - math.cos(t) * 5.15) for t in [1.1 - 2.2 * k / 14 for k in range(15)]]
    outline += [(-5.6, 5.6)]
    for x in (-0.8, 0.8):
        m.extrude(outline, 0.5, lambda u, v, w: (x + w, v, u))
    m.box((0, 0.2, 0), (3, 0.4, 14), 0.06)
    for k in range(9):
        t = 1.0 - 2.0 * k / 8
        m.box((0, 7 - math.cos(t) * 5.22, math.sin(t) * 5.22), (2.2, 0.2, 1.2), 0.03, Matrix.Rotation(-t, 3, "X"))


@piece
def CapsuleStand(m, r):  # a low round table, top at y 1.6
    ring(m, 3.6, 5.3, 1.2, 1.6, 36)
    for k in range(8):
        a = k * 45
        m.beam(spot(a, 5.4, 0), spot(a, 4.7, 1.3), 0.45, 0.45, spot(a, 1, 0))
        m.beam(spot(a, 5.2, 0.4), spot(a + 45, 5.2, 0.4), 0.2, 0.2)


# --- The old pad and the entrance ----------------------------------------------------------------------


@piece
def RuinConcrete(m, r):  # what is left of the old pad: broken slabs in a ring
    shape = octagon(PAD - 1)
    for i in range(8):
        a, b = Vector(shape[i]), Vector(shape[(i + 1) % 8])
        for k in range(3):
            if r.random() < 0.2:
                continue
            p = a.lerp(b, (k + 0.5) / 3) * r.uniform(0.86, 0.97)
            rot = Matrix.Rotation(-math.atan2(b.y - a.y, b.x - a.x) + r.uniform(-0.15, 0.15), 3, "Y") \
                @ Matrix.Rotation(r.uniform(-0.16, 0.16), 3, "X") @ Matrix.Rotation(r.uniform(-0.12, 0.12), 3, "Z")
            stone(m, r, (p.x, r.uniform(-0.1, 0.45), p.y),
                  (r.uniform(3.4, 5), r.uniform(1.0, 1.9), r.uniform(2.6, 4.6)), 0.4, 0.16, rot)
    for _ in range(46):  # rubble
        p = spot(r.uniform(0, 360), r.uniform(5, 19), 0.1)
        s = r.uniform(0.5, 1.6)
        rot = Matrix.Rotation(r.uniform(0, 6), 3, "Y") @ Matrix.Rotation(r.uniform(-0.5, 0.5), 3, "X")
        stone(m, r, p, (s * 1.3, s * 0.7, s), 0.14, 0.1, rot)
    for a in (45, 135, 225, 315):  # stumps of the old mount
        p = spot(a, 9.6, 0.9)
        stone(m, r, p, (3, r.uniform(1.6, 3.2), 3), 0.3, 0.2, facing(a))


@piece
def RuinRebar(m, r):  # rusty steel sticking out of it
    for a in (45, 135, 225, 315):
        base = spot(a, 9.6, 1.6)
        for _ in range(6):
            p = base + Vector((r.uniform(-1.1, 1.1), 0, r.uniform(-1.1, 1.1)))
            bend = Vector((r.uniform(-0.9, 0.9), r.uniform(1.4, 2.8), r.uniform(-0.9, 0.9)))
            m.pipe([p, p + Y * 1.3, p + Y * 1.3 + bend], 0.09, 6, 0.4, 3)
    for _ in range(9):
        p = spot(r.uniform(0, 360), r.uniform(12, 18), 0.5)
        for k in range(3):
            q = p + Vector((k * 0.5, 0, r.uniform(-0.2, 0.2)))
            m.pipe([q, q + Y * 1.1, q + Vector((r.uniform(-1, 1), r.uniform(1.6, 2.6), r.uniform(-1, 1)))], 0.08, 6,
                   0.3, 3)
    m.beam((-6, 0.6, -3), (5, 1.6, 4), 1.0, 0.9)  # a fallen girder
    m.beam((-3, 0.5, 9), (7, 0.7, 12), 0.8, 0.8)


@piece
def GateFrame(m, r):  # posts and a truss over the path, 22 wide
    for s in (-1, 1):
        m.box((s * 11, 0.4, 0), (3, 1.2, 3), 0.14)
        for x in (-0.7, 0.7):
            for z in (-0.7, 0.7):
                m.box((s * 11 + x, 8.5, z), (0.26, 16, 0.26), 0.03)
        for i in range(8):
            y, f = 1 + i * 1.95, 1 if i % 2 else -1
            for z in (-0.7, 0.7):
                m.beam((s * 11 - 0.7 * f, y, z), (s * 11 + 0.7 * f, y + 1.95, z), 0.14, 0.14, Z)
                m.beam((s * 11 + z, y, -0.7 * f), (s * 11 + z, y + 1.95, 0.7 * f), 0.14, 0.14, X)
    for y in (11.4, 16.4):
        for z in (-0.7, 0.7):
            m.box((0, y, z), (23.6, 0.3, 0.26), 0.03)
        for i in range(12):
            m.box((-11 + i * 2, y, 0), (0.16, 0.16, 1.4))


@piece
def Bollard(m, r):  # a short post with a cap, for the edge of the site
    m.revolve([(0, 0), (0.75, 0), (0.75, 0.3), (0.5, 0.45), (0.5, 3.0), (0.62, 3.1), (0.62, 3.4), (0.4, 3.6), (0, 3.7)],
              sides=18)


@piece
def CapsuleShield(m, r):  # under the capsule, seen once it has left the body; top at the origin
    m.revolve([(0, -0.9), (2.2, -0.82), (3.6, -0.55), (4.4, -0.1), (4.4, 0.05), (0, 0.05)], sides=ROUND)
    ring(m, 2.7, 2.95, -0.95, -0.6)
    for k in range(24):  # tiles
        a = k * 15
        m.beam(spot(a, 0.9, -0.88), spot(a, 4.1, -0.3), 0.07, 0.12)
    for a in (45, 135, 225, 315):  # small engines
        p = spot(a, 1.6, 0)
        m.revolve([(0.2, -0.8), (0.32, -1.15), (0.6, -1.9), (0.5, -1.9), (0.22, -1.2), (0, -1.15)], p, 16)


# --- Space, for the end of the launch -----------------------------------------------------------------

EARTH, PLANET = 180.0, 50.0  # radius of each


def globe(radius, detail):
    """Points and faces of an even ball."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=detail, radius=radius)
    points = [v.co.copy() for v in bm.verts]
    faces = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    return points, faces


def patches(m, radius, detail, amount):
    """The parts of a ball where `amount`, which gets a direction, is above 0.
    Triangles on the edge are cut where it reaches 0, so coasts are smooth."""
    points, faces = globe(1, detail)
    values = [amount(p) for p in points]
    made, index = [], {}

    def corner(i, k):  # a point of the ball, or the coast between two of them
        key = (min(i, k), max(i, k))
        if key not in index:
            t = 0 if i == k else values[key[0]] / (values[key[0]] - values[key[1]])
            made.append(points[key[0]].lerp(points[key[1]], t).normalized() * radius)
            index[key] = len(made) - 1
        return index[key]

    kept = []
    for face in faces:
        outline = []
        for n, i in enumerate(face):
            k = face[(n + 1) % len(face)]
            if values[i] > 0:
                outline.append(corner(i, i))
            if (values[i] > 0) != (values[k] > 0):
                outline.append(corner(i, k))
        if len(outline) > 2:
            kept.append(outline)
    m.faces(made, kept)


@piece
def EarthSea(m, r):  # the upper part of a ball, which is all the camera sees
    patches(m, EARTH, 6, lambda d: d.y - 0.1)


@piece
def EarthLand(m, r):  # the land, just above the sea
    at = Vector((r.uniform(-9, 9), r.uniform(-9, 9), r.uniform(-9, 9)))
    patches(m, EARTH + 0.6, 6, lambda d: min(d.y - 0.3, noise.fractal(d * 2.3 + at, 0.75, 2.1, 7) + 0.02))


@piece
def EarthClouds(m, r):  # bands of cloud above the land
    at = Vector((r.uniform(-9, 9), r.uniform(-9, 9), r.uniform(-9, 9)))

    def cloudy(d):
        swirl = noise.noise_vector(d * 1.6 + at) * 0.5
        q = Vector((d.x * 4, d.y * 9, d.z * 4)) + swirl * 3.4 + at
        return min(d.y - 0.3, noise.fractal(q, 0.75, 2.1, 6) - 0.3)

    patches(m, EARTH + 2.5, 6, cloudy)


def craters(r):
    """The planet's craters: (direction, size). They face -Z and all around it."""
    found = []
    while len(found) < 46:
        d = Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1))).normalized()
        size = 0.05 + 0.24 * r.random() ** 2.6
        if all((d - other).length > size + s * 0.8 for other, s in found):
            found.append((d, size))
    return found


HOLES = craters(random.Random("craters"))


def ground(d):
    """How far the planet's surface is from its middle in a direction."""
    high = noise.fractal(d * 2.2, 1.0, 2.0, 5) * 0.022
    for hole, size in HOLES:
        x = (d - hole).length / size
        if x < 1.5:
            bowl = min(0, x * x - 1) * 0.2
            rim = 0.055 * math.exp(-((x - 1.02) / 0.17) ** 2)
            high += (bowl + rim) * size
    return PLANET * (1 + high)


@piece
def PlanetRock(m, r):  # the first planet, seen from -Z; its far side is left out
    points, faces = globe(1, 6)
    kept = [f for f in faces if sum(points[i].z for i in f) / len(f) < 0.12]
    used = {i: n for n, i in enumerate(sorted({i for f in kept for i in f}))}
    m.faces([points[i] * ground(points[i].normalized()) for i in used], [[used[i] for i in f] for f in kept])


@piece
def PlanetCrystals(m, r):  # glowing crystals in some of the craters
    for hole, size in HOLES:
        if hole.z > -0.15 or r.random() < 0.45:
            continue
        for _ in range(7):
            d = (hole + Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1))) * size * 0.3).normalized()
            foot = d * (ground(d) - 0.3)
            tall = PLANET * size * r.uniform(0.16, 0.42)
            m.cyl(foot, foot + d * tall * 0.6, tall * 0.13, 6, tall * 0.16)
            m.cyl(foot + d * tall * 0.6, foot + d * tall, tall * 0.16, 6, tall * 0.01)


@piece
def Halo(m, r):  # a ball turned inside out: only its rim shows around a world inside it
    points, faces = globe(100, 5)
    m.faces(points, [list(reversed(f)) for f in faces])


# --- Inside the capsule: origin on the floor's middle, the pilot looks to -Z -------------

CABIN = 4.6  # inside radius
FRONT = (240, 300)  # the wide window, in degrees around the cabin (270 is straight ahead)
SIDES = ((165, 195), (345, 375))  # a window on either side
# The wall is made of panels of 15 degrees, so windows start and end between two of them.


def open_wall(angle, y):
    """Is there a window at this spot of the cabin's wall?"""
    if FRONT[0] < angle < FRONT[1]:
        return 3.5 < y < 6.1
    return any(low < a < high for low, high in SIDES for a in (angle, angle + 360)) and 3.5 < y < 6.1


@piece
def CabinWall(m, r):  # padded panels all around, leaning in toward the top, and a ribbed ceiling
    rows = ((0.1, 1.7), (1.8, 3.4), (3.5, 4.8), (4.85, 6.1), (6.2, 7.3))
    for low, high in rows:
        mid = (low + high) / 2
        radius = CABIN - max(0, mid - 3) * 0.24
        for k in range(24):
            a = k * 15 + 7.5
            if open_wall(a, mid):
                continue
            wide = radius * math.radians(15) - 0.07
            rot = facing(a) @ Matrix.Rotation(-0.22 if mid > 3 else 0, 3, "X")
            m.box(spot(a, radius + 0.2, mid), (wide, high - low - 0.07, 0.4), 0.13, rot)
            m.box(spot(a, radius + 0.45, mid), (wide + 0.24, high - low + 0.2, 0.1), 0, rot)  # no gaps
            if r.random() < 0.55 and not open_wall(a, mid - 1):  # a stitched dimple in the padding
                m.box(spot(a, radius - 0.01, mid), (wide * 0.55, 0.05, 0.05), 0, rot)
    m.revolve([(0, 7.9), (1.6, 7.8), (3.7, 7.3), (4.1, 7.0), (4.4, 7.4), (0, 8.4), (0, 7.9)], sides=36)
    m.revolve([(0, -0.3), (CABIN + 0.4, -0.3), (CABIN + 0.4, 0), (0, 0), (0, -0.3)], sides=36)


@piece
def CabinFrame(m, r):  # dark metal: window frames, ribs, grab rails, pipes and lockers
    def frame(low, high, bottom, top, bars):
        steps = 8
        for y in (bottom, top):
            radius = CABIN - max(0, y - 3) * 0.24 - 0.02
            points = [spot(low + (high - low) * i / steps, radius, y) for i in range(steps + 1)]
            for p, q in zip(points, points[1:]):
                m.beam(p, q, 0.3, 0.34)
        for i in range(bars + 1):
            a = low + (high - low) * i / bars
            m.beam(spot(a, CABIN - 0.14, bottom), spot(a, CABIN - max(0, top - 3) * 0.24, top), 0.24, 0.3, spot(a, 1, 0))
            for y in (bottom, top):
                m.bolt(spot(a, CABIN - max(0, y - 3) * 0.24 - 0.18, y), -spot(a, 1, 0), 0.07, 0.06)
    frame(FRONT[0], FRONT[1], 3.45, 6.15, 3)
    for low, high in SIDES:
        frame(low, high, 3.45, 6.15, 1)
    for a in (222, 318, 45, 90, 135):  # ribs from the floor to the ceiling
        m.pipe([spot(a, CABIN - 0.05, 0.1), spot(a, CABIN - 0.05, 3), spot(a, CABIN - 0.9, 6.4), spot(a, 1.6, 7.7)],
               0.11, 8, 0.5, 4)
    for a in (205, 335):  # yellow-knuckle rails next to the window
        rail = [spot(a, CABIN - 0.1, 3.9), spot(a, CABIN - 0.65, 3.9), spot(a, CABIN - 0.9, 5.4), spot(a, CABIN - 0.4, 5.4)]
        m.pipe(rail, 0.08, 8, 0.2, 3)
    for a, y in ((30, 2.6), (62, 2.6), (112, 2.6), (148, 2.6), (30, 4.6), (148, 4.6)):  # lockers at the back
        rot = facing(a)
        m.box(spot(a, CABIN - 0.35, y), (1.7, 1.5, 0.8), 0.1, rot)
        m.box(spot(a, CABIN - 0.78, y + 0.45), (0.7, 0.1, 0.14), 0.03, rot)
    for x in (-0.5, -0.2, 0.15, 0.45):  # cables over the ceiling
        m.pipe([(x, 7.55, -3), (x * 1.5, 7.62, -1), (x * 0.8, 7.62, 1.4), (x * 2, 7.0, 3.6)], 0.07, 6, 0.6, 4)


@piece
def CabinDash(m, r):  # the desk under the front window, with a slanted top and three screens' housings
    shape = [(-4.3, 0), (-2.9, 0), (-2.6, 1.9), (-2.35, 2.35), (-2.45, 2.6), (-3.7, 3.35), (-4.3, 3.35)]
    m.extrude(shape, 5.6, lambda u, v, w: (w, v, u))
    for x in (-1.75, 0, 1.75):
        rot = Matrix.Rotation(0.54, 3, "X")
        m.box((x, 3.02, -3.1), (1.6, 0.16, 1.16), 0.05, rot)
    for s in (-1, 1):  # arms at both sides of the seat
        m.box((s * 1.75, 2.0, -0.7), (0.72, 0.36, 2.5), 0.1)
        m.box((s * 1.75, 1.0, -0.9), (0.5, 1.8, 0.8), 0.06)
        m.cyl((s * 1.75, 2.15, -1.45), (s * 1.75, 2.75, -1.5), 0.1, 10)
        m.box((s * 1.75, 2.9, -1.52), (0.3, 0.42, 0.34), 0.1)
    for i in range(14):  # switches along the edge
        m.cyl((-2.4 + i * 0.37, 2.42, -2.5), (-2.4 + i * 0.37, 2.62, -2.42), 0.05, 8)


@piece
def CabinSeat(m, r):  # a padded shell; its top is 1.7 above the floor
    m.box((0, 1.45, -0.1), (2.3, 0.5, 2.3), 0.18)
    lean = Matrix.Rotation(0.12, 3, "X")
    m.box((0, 3.2, 1.28), (2.4, 3.2, 0.5), 0.2, lean)
    m.box((0, 5.15, 1.5), (1.6, 0.9, 0.46), 0.18, lean)
    for s in (-1, 1):
        m.box((s * 1.2, 3.1, 1.0), (0.32, 2.9, 0.8), 0.12, lean)
        m.box((s * 1.18, 1.75, 0), (0.3, 0.4, 1.9), 0.12)
        m.box((s * 0.78, 5.15, 1.3), (0.26, 0.86, 0.6), 0.1, lean)
    m.box((0, 0.6, 0.3), (1.3, 1.3, 1.4), 0.1)
    m.box((0, 0.1, 0.3), (2.2, 0.2, 2.4), 0.05)


@piece
def CabinStraps(m, r):  # the belts over the pilot's shoulders, with a buckle
    for s in (-1, 1):
        m.pipe([(s * 0.52, 4.7, 1.1), (s * 0.5, 4.55, 0.2), (s * 0.45, 3.9, -0.62), (s * 0.12, 2.6, -0.68)], 0.1, 6, 0.4, 4)


if __name__ == "__main__":
    kit.main()
