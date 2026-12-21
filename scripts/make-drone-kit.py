"""Makes the mining drone: one GLB per piece in meshes/drones, plus
src/shared/DronePieces.luau with the size of every piece.

Run it with Blender's Python module (pip install bpy):

    python scripts/make-drone-kit.py             # every piece
    python scripts/make-drone-kit.py DroneShell  # only names starting so

The shape helpers and the exporter come from make-refinery-kit.py. All numbers
are studs. X is the drone's right, Y is up and it flies toward -Z. Every piece is
one mesh with no texture: the game gives it a color and material. The rotor and
the ore are measured from their own middle, everything else from the drone's.
"""

import importlib.util
import math
import random
from pathlib import Path

import bpy  # noqa: F401  first: it makes bmesh and mathutils importable
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("refinery_kit", HERE / "make-refinery-kit.py")
kit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(kit)

kit.OUT = HERE.parent / "meshes" / "drones"
kit.SIZES = HERE.parent / "src" / "shared" / "DronePieces.luau"
kit.SOURCE, kit.FOLDER = "make-drone-kit.py", "meshes/drones"
kit.PIECES = {}
piece, X, Y, Z = kit.piece, kit.X, kit.Y, kit.Z

ROTORS = [(sx * 2.45, sz * 2.1) for sx in (-1, 1) for sz in (-1, 1)]
ROTOR_Y = 0.75
SIDES = 28


def loft(m, rings):
    """A smooth hull through rounded cross-sections: (z, half width, bottom, top)."""
    loops = []
    for z, w, low, high in rings:
        mid, half = (low + high) / 2, (high - low) / 2
        loop = []
        for k in range(SIDES):
            a = k / SIDES * math.tau
            c, s = math.cos(a), math.sin(a)
            # Between a circle and a box, so the sides are flat and the edges round.
            loop.append((w * math.copysign(abs(c) ** 0.62, c), mid + half * math.copysign(abs(s) ** 0.62, s), z))
        loops.append(loop)
    points = [p for loop in loops for p in loop]
    faces = []
    for r in range(len(loops) - 1):
        for k in range(SIDES):
            j = (k + 1) % SIDES
            faces.append((r * SIDES + k, r * SIDES + j, (r + 1) * SIDES + j, (r + 1) * SIDES + k))
    faces += [tuple(reversed(range(SIDES))), tuple(range(len(points) - SIDES, len(points)))]
    m.faces(points, faces, True)


@piece
def DroneShell(m):
    loft(m, [(-1.95, 0.62, -0.34, 0.36), (-1.88, 0.8, -0.44, 0.48), (-1.5, 1.08, -0.5, 0.66),
             (-0.8, 1.26, -0.5, 0.82), (0.2, 1.3, -0.5, 0.88), (1.1, 1.18, -0.48, 0.78),
             (1.7, 0.92, -0.4, 0.6), (1.86, 0.74, -0.32, 0.5)])
    for x, z in ROTORS:  # a domed cap over each motor
        m.revolve([(0, 0.62), (0.2, 0.6), (0.36, 0.48), (0.42, 0.3), (0.42, 0.16), (0, 0.16)], (x, 0, z), 20)
    m.box((0, 0.98, 0.55), (0.5, 0.34, 1.3), 0.12)  # the air scoop


@piece
def DroneTrim(m):
    for s in (-1, 1):  # two stripes over the back
        for z0, y0, z1, y1 in ((-1.45, 0.7, -0.8, 0.85), (-0.8, 0.85, 0.2, 0.91), (0.2, 0.91, 1.1, 0.81), (1.1, 0.81, 1.6, 0.66)):
            m.beam((s * 0.52, y0, z0), (s * 0.52, y1, z1 + 0.02), 0.26, 0.07)
        m.box((s * 1.3, 0.12, 0.1), (0.1, 0.4, 1.3), 0.04)
    for x, z in ROTORS:  # a guard ring around each rotor, held by three spokes
        n = 36
        ring = [(1.24, 0.62), (1.34, 0.58), (1.36, 0.78), (1.27, 0.84), (1.24, 0.62)]
        m.revolve(ring, (x, 0, z), n)
        for k in range(3):
            a = math.atan2(z, x) + math.pi + (k - 1) * math.tau / 3
            c, s = math.cos(a), math.sin(a)
            m.beam((x + c * 0.36, 0.42, z + s * 0.36), (x + c * 1.29, 0.66, z + s * 1.29), 0.1, 0.09)


@piece
def DroneFrame(m):
    m.box((0, -0.62, 0.05), (1.7, 0.4, 2.7), 0.12)  # belly
    for i in range(5):  # cooling ribs under it
        m.box((0, -0.84, 0.5 + i * 0.18), (1.3, 0.12, 0.08))
    for x, z in ROTORS:
        a = Vector((x * 0.38, 0.0, z * 0.5))
        b = Vector((x, 0.08, z))
        m.beam(a, b, 0.4, 0.26)
        m.beam(a + Vector((0, 0.17, 0)), b + Vector((0, 0.17, 0)), 0.16, 0.1)
        m.cyl((x, -0.22, z), (x, 0.18, z), 0.46, 20)
        m.cyl((x, -0.34, z), (x, -0.22, z), 0.3, 16, 0.42)
        m.cyl((x, 0.55, z), (x, ROTOR_Y + 0.06, z), 0.09, 10)
        for k in range(6):
            t = k / 6 * math.tau
            m.bolt((x + math.cos(t) * 0.45, -0.02, z + math.sin(t) * 0.45), (math.cos(t), 0, math.sin(t)), 0.06, 0.05)
    # The face: a deep bezel around the eye.
    m.revolve([(0.44, 0), (0.6, 0), (0.6, 0.26), (0.5, 0.34), (0.44, 0.3), (0.44, 0)], (0, 0.02, -1.82), 28, -Z)
    m.cyl((0, 0.02, -1.8), (0, 0.02, -1.9), 0.46, 24)
    for s in (-1, 1):  # landing skids
        for z in (-0.9, 0.95):
            m.pipe([(s * 0.75, -0.7, z), (s * 1.15, -1.05, z), (s * 1.25, -1.62, z)], 0.075, 8, 0.15, 3)
        m.pipe([(s * 1.25, -1.45, -1.75), (s * 1.25, -1.65, -1.45), (s * 1.25, -1.65, 1.45), (s * 1.25, -1.5, 1.7)], 0.1, 8, 0.12, 3)
        m.pipe([(s * 0.25, -0.75, 0.55), (s * 0.7, -1.05, 0.55), (s * 0.72, -1.45, 0.55), (s * 0.5, -1.65, 0.55)], 0.07, 8, 0.1, 3)
        m.pipe([(s * 0.95, 0.5, 1.2), (s * 0.8, 0.75, 1.7), (s * 0.8, 1.5, 1.95)], 0.045, 6, 0.1, 3)  # antennas
        for i in range(4):  # side vents
            m.box((s * 1.27, -0.2, -0.55 + i * 0.32), (0.12, 0.09, 0.22))
    # The drill's barrel under the nose.
    m.cyl((0, -0.75, -0.75), (0, -1.1, -0.75), 0.42, 20, 0.36)
    m.cyl((0, -1.1, -0.75), (0, -1.45, -0.75), 0.24, 16, 0.2)
    m.cyl((0, -1.45, -0.75), (0, -1.55, -0.75), 0.28, 16)
    for k in range(3):
        t = k / 3 * math.tau + 0.5
        c, s = math.cos(t), math.sin(t)
        m.beam((c * 0.34, -1.05, -0.75 + s * 0.34), (c * 0.27, -1.6, -0.75 + s * 0.27), 0.1, 0.1, Z)
    m.box((0, 1.12, -0.12), (0.4, 0.1, 0.12), 0.03)


@piece
def DroneGlow(m):
    m.revolve([(0, 0.3), (0.2, 0.27), (0.36, 0.16), (0.42, 0.02), (0, 0)], (0, 0.02, -1.88), 24, -Z)  # the eye
    m.revolve([(0.27, 0), (0.33, 0), (0.33, 0.1), (0.27, 0.1), (0.27, 0)], (0, -1.32, -0.75), 20)  # around the barrel
    m.cyl((0, -1.55, -0.75), (0, -1.62, -0.75), 0.16, 14)
    for s in (-1, 1):
        m.box((s * 0.45, 0.12, 1.86), (0.42, 0.13, 0.08), 0.03)  # tail lights
        m.box((s * 1.34, 0.12, 0.1), (0.06, 0.12, 1.0), 0.02)
        m.revolve([(0, 0.08), (0.08, 0.04), (0.08, -0.04), (0, -0.08)], (s * 0.8, 1.55, 1.95), 10)  # antenna tips
    for x, z in ROTORS:
        m.revolve([(0.3, -0.36), (0.37, -0.36), (0.4, -0.3), (0.3, -0.3), (0.3, -0.36)], (x, 0, z), 18)


@piece
def DroneRotor(m):
    m.revolve([(0, 0.12), (0.1, 0.1), (0.15, 0.02), (0.15, -0.05), (0, -0.05)], sides=14)
    for k in range(3):
        turn = Matrix.Rotation(k / 3 * math.tau, 3, "Y")
        points, faces = [], []
        for x, half, twist in ((0.08, 0.07, 0.5), (0.35, 0.16, 0.38), (0.75, 0.15, 0.24), (1.08, 0.1, 0.14), (1.17, 0.04, 0.1)):
            for y, z in ((0.018, -half), (0.018, half), (-0.018, half), (-0.018, -half)):
                points.append(turn @ Vector((x, y + z * twist, z)))
        for r in range(4):
            for i in range(4):
                j = (i + 1) % 4
                faces.append((r * 4 + i, r * 4 + j, r * 4 + 4 + j, r * 4 + 4 + i))
        faces += [(3, 2, 1, 0), (16, 17, 18, 19)]
        m.faces(points, faces, True)


def lump(m, r, center, size, rough):
    """A rough, angular stone."""
    profile = 6
    points, faces, sides = [Vector((0, -1, 0))], [], 9
    for i in range(1, profile):
        a = math.pi * i / profile
        for k in range(sides):
            t = (k + 0.5 * (i % 2)) / sides * math.tau
            p = Vector((math.sin(a) * math.cos(t), -math.cos(a), math.sin(a) * math.sin(t)))
            points.append(p * r.uniform(1 - rough, 1))
    points.append(Vector((0, 1, 0)))
    for k in range(sides):
        j = (k + 1) % sides
        faces.append((0, 1 + k, 1 + j))
        top = 1 + (profile - 2) * sides
        faces.append((len(points) - 1, top + j, top + k))
        for i in range(profile - 2):
            a, b = 1 + i * sides, 1 + (i + 1) * sides
            faces += [(a + k, b + k, a + j), (a + j, b + k, b + j)]
    m.faces([Vector(center) + Vector((p.x * size[0], p.y * size[1], p.z * size[2])) for p in points], faces, True)


@piece
def DroneOre(m):
    r = random.Random("DroneOre")
    lump(m, r, (0, 0, 0), (0.95, 0.72, 0.88), 0.28)
    lump(m, r, (0.45, -0.3, 0.35), (0.5, 0.42, 0.45), 0.25)


@piece
def DroneOreGlow(m):
    r = random.Random("DroneOreGlow")
    for k in range(9):
        t = k / 9 * math.tau + r.uniform(-0.2, 0.2)
        out = Vector((math.cos(t), r.uniform(-0.9, 0.35), math.sin(t))).normalized()
        base = Vector((out.x * 0.55, out.y * 0.45, out.z * 0.5))
        tip = r.uniform(0.6, 0.85)
        w = r.uniform(0.11, 0.17)
        m.cyl(base, base + out * tip * 0.7, w, 6)
        m.cyl(base + out * tip * 0.7, base + out * tip, w, 6, 0.01)


if __name__ == "__main__":
    kit.main()
