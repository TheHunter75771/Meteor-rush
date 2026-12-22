"""Makes the moving pieces of the mining drone, its propeller and its cargo: one GLB
each in meshes/drones, plus src/shared/DronePieces.luau with the size of every piece.
The body is a painted model: see bake-drone.py and paint-drones.py.

Run it with Blender's Python module (pip install bpy):

    python scripts/make-drone-kit.py             # every piece
    python scripts/make-drone-kit.py DroneRotor  # only names starting so

The shape helpers and the exporter come from make-refinery-kit.py. All numbers
are studs. X is the drone's right, Y is up and it flies toward -Z. Every piece is
one mesh with no texture: the game gives it a color and material. They are measured
from their own middle.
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
piece = kit.piece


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
