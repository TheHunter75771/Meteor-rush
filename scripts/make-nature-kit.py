"""Makes the nature kit: trees, bushes, ferns, grass, rocks, path stones and
birds. One GLB per piece in meshes/nature, plus src/shared/NaturePieces.luau
with the size of every piece.

    python scripts/make-nature-kit.py

Plain Python, nothing to install. All numbers are studs. Y is up, the origin is
where the piece meets the ground, and birds face -Z. A piece is one mesh with no
texture: the game gives it a Roblox material and color. That is why a tree is
three pieces (wood, leaves in shade, leaves in the sun).

Leaves are single flat shapes that show from both sides. Their shading follows
the round shape of the whole crown, which makes them look soft instead of spiky.
"""

import json
import math
import random
import struct
import zlib
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
OUT = REPO / "meshes" / "nature"
SIZES = REPO / "src" / "shared" / "NaturePieces.luau"
MAX_TRIANGLES = 9000
GOLDEN = 2.39996


# --- Small vector helpers -------------------------------------------------------


def add(a, b, t=1.0):
    return (a[0] + b[0] * t, a[1] + b[1] * t, a[2] + b[2] * t)


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def mul(a, t):
    return (a[0] * t, a[1] * t, a[2] * t)


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def length(a):
    return math.sqrt(dot(a, a))


def unit(a):
    size = length(a)
    return mul(a, 1 / size) if size > 1e-9 else (0.0, 1.0, 0.0)


def frame(along):
    """Two directions at right angles to `along`."""
    side = cross(along, (0, 1, 0))
    if length(side) < 1e-3:
        side = (1.0, 0.0, 0.0)
    side = unit(side)
    return side, unit(cross(side, along))


def around(along, angle, tilt):
    """`along` tipped over by `tilt`, towards `angle` around it."""
    a, b = frame(along)
    out = add(mul(a, math.cos(angle)), b, math.sin(angle))
    return unit(add(mul(along, math.cos(tilt)), out, math.sin(tilt)))


def anywhere(rng):
    y = rng.uniform(-1, 1)
    a = rng.uniform(0, math.tau)
    flat = math.sqrt(1 - y * y)
    return (math.cos(a) * flat, y, math.sin(a) * flat)


# --- Building a mesh ------------------------------------------------------------


class Mesh:
    def __init__(self):
        self.points, self.normals, self.triangles = [], [], []

    def vertex(self, point, normal):
        self.points.append(point)
        self.normals.append(unit(normal))
        return len(self.points) - 1

    def flat(self, *points):
        """A flat face with a hard edge around it."""
        normal = cross(sub(points[1], points[0]), sub(points[2], points[0]))
        ids = [self.vertex(p, normal) for p in points]
        for i in range(1, len(ids) - 1):
            self.triangles.append((ids[0], ids[i], ids[i + 1]))

    def leaf(self, points, normals):
        """A thin shape that shows from both sides."""
        if isinstance(normals, tuple):
            normals = [normals] * len(points)
        ids = [self.vertex(p, n) for p, n in zip(points, normals)]
        for i in range(1, len(ids) - 1):
            self.triangles.append((ids[0], ids[i], ids[i + 1]))
            self.triangles.append((ids[0], ids[i + 1], ids[i]))

    def tube(self, path, radii, sides, wobble=0.0, rng=None):
        """A round branch through the points. Closed to a tip at the end."""
        rings = []
        side = None
        for i, p in enumerate(path):
            along = unit(sub(path[min(i + 1, len(path) - 1)], path[max(i - 1, 0)]))
            if side is None:
                side = frame(along)[0]
            side = unit(add(side, along, -dot(side, along)))
            other = cross(side, along)
            ring = []
            for k in range(sides):
                a = k / sides * math.tau
                out = add(mul(side, math.cos(a)), other, math.sin(a))
                radius = radii[i] * (1 + (rng.uniform(-wobble, wobble) if rng else 0))
                ring.append(self.vertex(add(p, out, radius), out))
            rings.append(ring)
        for low, high in zip(rings, rings[1:]):
            for k in range(sides):
                j = (k + 1) % sides
                self.triangles += [(low[k], high[k], high[j]), (low[k], high[j], low[j])]
        tip = self.vertex(path[-1], sub(path[-1], path[-2]))
        for k in range(sides):
            self.triangles.append((rings[-1][k], tip, rings[-1][(k + 1) % sides]))

    def anchor(self, reach):
        """Tiny specks at the corners, so the box around every piece of one tree
        has the same middle and the pieces always line up."""
        for x, z in ((-reach, -reach), (reach, reach)):
            self.flat((x, 0, z), (x, 0, z + 0.01), (x + 0.01, 0, z))

    def save(self, name):
        low = [min(p[k] for p in self.points) for k in range(3)]
        high = [max(p[k] for p in self.points) for k in range(3)]
        assert len(self.triangles) <= MAX_TRIANGLES, f"{name} has {len(self.triangles)} triangles"
        data = b"".join(struct.pack("<3f", *p) for p in self.points)
        data += b"".join(struct.pack("<3f", *n) for n in self.normals)
        split = len(data) // 2
        data += b"".join(struct.pack("<3I", *t) for t in self.triangles)
        count = len(self.points)
        doc = {
            "asset": {"version": "2.0", "generator": "make-nature-kit.py"},
            "scene": 0,
            "scenes": [{"nodes": [0]}],
            "nodes": [{"mesh": 0, "name": name}],
            "meshes": [{"name": name, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1}, "indices": 2}]}],
            "buffers": [{"byteLength": len(data)}],
            "bufferViews": [
                {"buffer": 0, "byteOffset": 0, "byteLength": split, "target": 34962},
                {"buffer": 0, "byteOffset": split, "byteLength": split, "target": 34962},
                {"buffer": 0, "byteOffset": split * 2, "byteLength": len(data) - split * 2, "target": 34963},
            ],
            "accessors": [
                {"bufferView": 0, "componentType": 5126, "count": count, "type": "VEC3", "min": low, "max": high},
                {"bufferView": 1, "componentType": 5126, "count": count, "type": "VEC3"},
                {"bufferView": 2, "componentType": 5125, "count": len(self.triangles) * 3, "type": "SCALAR"},
            ],
        }
        text = json.dumps(doc, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        glb = struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(data))
        glb += struct.pack("<II", len(text), 0x4E4F534A) + text + struct.pack("<II", len(data), 0x004E4942) + data
        (OUT / f"{name}.glb").write_bytes(glb)
        size = [h - l for l, h in zip(low, high)]
        middle = [(h + l) / 2 for l, h in zip(low, high)]
        return size, middle, len(self.triangles)


PIECES = {}


def save(name, mesh):
    PIECES[name] = mesh


def seeded(name):
    return random.Random(zlib.crc32(name.encode()))


# --- Leafy trees ------------------------------------------------------------------


def grow(mesh, rng, start, along, size, radius, depth, ends, look):
    """One branch and everything that grows from it. Adds twig ends to `ends`."""
    steps = 4 if depth > 1 else 3
    path, radii = [start], [radius]
    thin = look["thin"]
    for i in range(steps):
        # Branches bend a little at random and reach up to the light.
        along = unit(add(add(along, anywhere(rng), look["bend"]), (0, 1, 0), look["up"]))
        path.append(add(path[-1], along, size / steps))
        radii.append(radius * (1 - (1 - thin) * (i + 1) / steps))
    sides = 9 if depth == look["depth"] else 6 if depth > 1 else 4 if depth == 1 else 3
    mesh.tube(path, radii, sides, 0.07 if depth == look["depth"] else 0, rng)
    if depth == 0:
        ends.append(path[-1])
        ends.append(path[-2])
        return
    count = look["split"][look["depth"] - depth]
    turn = rng.uniform(0, math.tau)
    for k in range(count):
        # The last one carries on from the tip, the others leave lower down.
        last = k == count - 1
        low = steps - look["low"] if depth == look["depth"] else steps - 2
        at = steps if last else rng.randint(max(1, low), steps)
        tilt = rng.uniform(0.1, 0.3) if last else rng.uniform(*look["tilt"])
        way = around(along, turn + k * GOLDEN, tilt)
        grow(mesh, rng, path[at], way, size * rng.uniform(*look["shorter"]), radii[at] * 0.72, depth - 1, ends, look)


def roots(mesh, rng, radius, count):
    for k in range(count):
        a = k / count * math.tau + rng.uniform(-0.3, 0.3)
        out = (math.cos(a), 0, math.sin(a))
        reach = radius * rng.uniform(2.4, 3.6)
        path = [
            add((0, radius * 1.7, 0), out, radius * 0.45),
            add((0, radius * 0.55, 0), out, radius * 1.15),
            add((0, 0.0, 0), out, reach * 0.75),
            add((0, -radius * 0.6, 0), out, reach),
        ]
        mesh.tube(path, [radius * 0.5, radius * 0.42, radius * 0.26, radius * 0.1], 5)


def leaf_at(mesh, rng, at, normal, size, long):
    """One leaf: a pointed shape, folded a little along its middle."""
    along = unit(add(cross(normal, anywhere(rng)), (0, -1, 0), 0.35))
    side = unit(cross(along, normal))
    lift = mul(normal, size * 0.16)
    half = size / 2
    points = [
        add(at, along, -half * long),
        add(add(at, side, half), lift),
        add(at, along, half * long),
        add(add(at, side, -half), lift),
    ]
    mesh.leaf(points, normal)


def crown(rng, ends, middle, count, size, spread, long, sunny):
    """Leaves around the twig ends: those in the sun in one mesh, the rest in another."""
    shade, sun = Mesh(), Mesh()
    for i in range(count):
        end = ends[i % len(ends)]
        at = add(end, anywhere(rng), spread * rng.random() ** 0.5)
        out = unit(sub(at, middle))
        normal = unit(add(out, anywhere(rng), 0.3))
        lit = out[1] * 0.75 + rng.uniform(-0.3, 0.3) + 0.12 * length(sub(at, middle)) / 8
        leaf_at(sun if lit > sunny else shade, rng, at, normal, size * rng.uniform(0.75, 1.25), long)
    return shade, sun


def leafy(name, look):
    rng = seeded(name)
    wood, ends = Mesh(), []
    grow(wood, rng, (0, -0.8, 0), (0, 1, 0), look["trunk"], look["radius"], look["depth"], ends, look)
    roots(wood, rng, look["radius"], look["roots"])
    middle = (
        sum(e[0] for e in ends) / len(ends),
        sum(e[1] for e in ends) / len(ends) - 1.5,
        sum(e[2] for e in ends) / len(ends),
    )
    shade, sun = crown(rng, ends, middle, look["leaves"], look["leaf"], look["spread"], look["long"], look["sunny"])
    reach = max(max(abs(p[0]), abs(p[2])) for p in wood.points + shade.points + sun.points) + 0.1
    for part, mesh in (("Wood", wood), ("Shade", shade), ("Sun", sun)):
        mesh.anchor(reach)
        save(name + part, mesh)


OAK = {
    "low": 1,
    "trunk": 7.5, "radius": 0.95, "depth": 3, "thin": 0.66, "bend": 0.2, "up": 0.17, "split": [6, 4, 3],
    "tilt": (0.7, 1.15), "shorter": (0.56, 0.74), "roots": 6,
    "leaves": 2300, "leaf": 0.86, "spread": 2.2, "long": 1.75, "sunny": 0.3,
}  # fmt: skip
BIRCH = {
    "low": 2,
    "trunk": 11, "radius": 0.5, "depth": 3, "thin": 0.6, "bend": 0.12, "up": 0.16, "split": [8, 3, 3],
    "tilt": (0.55, 0.95), "shorter": (0.34, 0.46), "roots": 4,
    "leaves": 1500, "leaf": 0.66, "spread": 1.6, "long": 1.6, "sunny": 0.22,
}  # fmt: skip


# --- Pines --------------------------------------------------------------------------


def pine(name, height, width, whorls):
    rng = seeded(name)
    wood, shade, sun = Mesh(), Mesh(), Mesh()
    path = [(rng.uniform(-0.12, 0.12) * i, -0.8 + (height + 0.4) * i / 6, rng.uniform(-0.12, 0.12) * i) for i in range(7)]
    wood.tube(path, [height * 0.024 * (1 - i / 6.6) for i in range(7)], 8, 0.08, rng)
    roots(wood, rng, height * 0.024, 5)

    def trunk_at(t):
        spot = min(5.999, t * 6)
        i = int(spot)
        return add(path[i], sub(path[i + 1], path[i]), spot - i)

    for w in range(whorls):
        t = 0.13 + 0.85 * (w / (whorls - 1)) ** 0.92
        reach = width / 2 * (1 - t) ** 0.8 * rng.uniform(0.86, 1.1) + 0.35
        count = max(4, round(8 - 4 * t))
        for k in range(count):
            a = w * 1.9 + k / count * math.tau + rng.uniform(-0.25, 0.25)
            out = (math.cos(a), 0, math.sin(a))
            size = reach * rng.uniform(0.75, 1.1)
            start = trunk_at(min(1, t + rng.uniform(-0.012, 0.012)))
            # Low branches hang, high ones reach up; all curl up at the end.
            droop = -0.42 + 0.75 * t
            joints = [start]
            for i in range(1, 5):
                u = i / 4
                y = droop * size * u + 0.3 * size * u * u
                joints.append(add(add(start, out, size * u), (0, y, 0)))
            if t < 0.75:
                wood.tube(joints[:4], [height * 0.0045, height * 0.0035, height * 0.0025, 0.03], 3)
            side = (-out[2], 0, out[0])
            # Sprays of needles down both sides of the branch, like a feather.
            for i in range(1, 5):
                here, before = joints[i], joints[i - 1]
                along = unit(sub(here, before))
                u = i / 4
                for s in (-1, 1):
                    span = size * (0.5 - 0.3 * u) + 0.25
                    tip = add(add(add(before, along, span * 0.95), side, s * span), (0, -span * 0.3, 0))
                    edge = add(add(before, side, s * span * 0.5), (0, -span * 0.28, 0))
                    normal = unit(add(add((0, 0.85, 0), out, 0.55), anywhere(rng), 0.22))
                    mesh = sun if i >= 3 and rng.random() < 0.35 + t * 0.6 else shade
                    mesh.leaf([before, edge, tip, here], normal)
                    # A second, steeper spray fills the gap underneath.
                    low = add(add(before, side, s * span * 0.55), (0, -span * 0.75, 0))
                    shade.leaf([before, low, here], unit(add(out, (0, 0.15, 0))))
            end = add(joints[4], unit(sub(joints[4], joints[3])), 0.3 * size + 0.2)
            sun.leaf([joints[4], add(joints[3], side, 0.28 * size), end, add(joints[3], side, -0.28 * size)], (out[0], 0.9, out[2]))
    top = trunk_at(1)
    for k in range(5):
        a = k * GOLDEN
        out = (math.cos(a), 0, math.sin(a))
        sun.leaf([add(top, out, 0.45), add(top, (0, 1.6, 0)), add(top, (0, -0.8, 0))], (out[0], 0.6, out[2]))
    reach = max(max(abs(p[0]), abs(p[2])) for p in wood.points + shade.points + sun.points) + 0.1
    for part, mesh in (("Wood", wood), ("Shade", shade), ("Sun", sun)):
        mesh.anchor(reach)
        save(name + part, mesh)


# --- Small plants --------------------------------------------------------------------


def bush(name, leaves):
    rng = seeded(name)
    mounds = [((rng.uniform(-1.1, 1.1), rng.uniform(0.7, 1.3), rng.uniform(-1.1, 1.1)), rng.uniform(1.0, 1.6)) for _ in range(5)]
    shade, sun = Mesh(), Mesh()
    for i in range(leaves):
        center, radius = mounds[i % len(mounds)]
        out = anywhere(rng)
        out = unit((out[0], abs(out[1]) * 1.1 - 0.25, out[2]))
        at = add(center, out, radius * rng.uniform(0.75, 1.08))
        if at[1] < 0:
            continue
        lit = out[1] + rng.uniform(-0.35, 0.35) > 0.5
        leaf_at(sun if lit else shade, rng, at, unit(add(out, anywhere(rng), 0.4)), rng.uniform(0.55, 0.85), 1.6)
    reach = max(max(abs(p[0]), abs(p[2])) for p in shade.points + sun.points) + 0.05
    for part, mesh in (("Shade", shade), ("Sun", sun)):
        mesh.anchor(reach)
        save(name + part, mesh)


def fern(name, fronds):
    rng = seeded(name)
    mesh = Mesh()
    for f in range(fronds):
        a = f / fronds * math.tau + rng.uniform(-0.2, 0.2)
        out, side = (math.cos(a), 0, math.sin(a)), (-math.sin(a), 0, math.cos(a))
        size = rng.uniform(1.7, 2.5)
        arch = rng.uniform(0.8, 1.2)

        def stem(t):
            return add((0, size * arch * (1.15 * t - 0.95 * t * t), 0), out, size * t)

        for i in range(1, 11):
            t = i / 11
            at, ahead = stem(t), stem(t + 0.09)
            span = size * 0.36 * math.sin(math.pi * min(1, t * 0.86 + 0.14)) + 0.05
            for s in (-1, 1):
                tip = add(add(ahead, side, s * span), (0, -span * 0.3, 0))
                mesh.leaf([at, tip, ahead], unit(add((0, 1, 0), side, s * 0.3)))
        mesh.leaf([stem(0.93), add(stem(1), side, 0.02), stem(1.08)], (0, 1, 0))
        mesh.leaf([add(stem(0), side, 0.05), stem(0.5), add(stem(0), side, -0.05)], (0, 1, 0))
    save(name, mesh)


def grass(name, blades, height, spread, wide=0.085):
    """A tuft of bent blades. Shaded as if lit from above, so it blends with the ground."""
    rng = seeded(name)
    mesh = Mesh()
    for _ in range(blades):
        a, lean = rng.uniform(0, math.tau), rng.uniform(0.12, 0.75)
        out, side = (math.cos(a), 0, math.sin(a)), (-math.sin(a), 0, math.cos(a))
        b = rng.uniform(0, math.tau)
        base = mul((math.cos(b), 0, math.sin(b)), spread * rng.random() ** 0.5)
        base = (base[0], -0.1, base[2])
        tall = height * rng.uniform(0.55, 1.15)
        width = wide * rng.uniform(0.7, 1.3)
        knee = add(add(base, (0, tall * 0.55, 0)), out, tall * lean * 0.28)
        tip = add(add(base, (0, tall, 0)), out, tall * lean)
        normal = unit(add((0, 1, 0), out, 0.35))
        mesh.leaf(
            [add(base, side, width), add(knee, side, width * 0.75), tip, add(knee, side, -width * 0.75), add(base, side, -width)],
            normal,
        )
    save(name, mesh)


def flowers(name, count, spread, petals, petal, tall):
    """Stems and heads as two pieces, so the petals get their own color."""
    rng = seeded(name)
    stems, heads, hearts = Mesh(), Mesh(), Mesh()
    for k in range(count):
        a = k * GOLDEN
        base = mul((math.cos(a), 0, math.sin(a)), spread * math.sqrt((k + 0.4) / count))
        height = tall * rng.uniform(0.7, 1.15)
        sway = mul(anywhere(rng), 0.22)
        top = (base[0] + sway[0], height, base[2] + sway[2])
        stems.tube([(base[0], -0.1, base[2]), add(mul(add(base, top), 0.5), sway, 0.3), top], [0.035, 0.03, 0.025], 3)
        for s in (0, 2.5):
            out = (math.cos(a + s), 0, math.sin(a + s))
            side = (-out[2], 0, out[0])
            at = add(base, (0, height * 0.18, 0))
            mid = add(add(at, out, 0.22), (0, 0.22, 0))
            stems.leaf([at, add(mid, side, 0.08), add(add(at, out, 0.5), (0, 0.24, 0)), add(mid, side, -0.08)], (0, 1, 0))
        up = unit(add((0, 1, 0), anywhere(rng), 0.35))
        e, f = frame(up)
        for p in range(petals):
            t = p / petals * math.tau
            out = add(mul(e, math.cos(t)), f, math.sin(t))
            side = cross(out, up)
            half = petal * math.pi / petals * 0.75
            tip = add(add(top, out, petal), up, petal * 0.12)
            mid = add(add(top, out, petal * 0.62), up, petal * 0.2)
            heads.leaf([top, add(mid, side, half), tip, add(mid, side, -half)], unit(add(up, out, 0.3)))
        ring = [add(add(top, up, petal * 0.1), add(mul(e, math.cos(t)), f, math.sin(t)), petal * 0.24)
                for t in (i / 6 * math.tau for i in range(6))]
        cap = add(top, up, petal * 0.26)
        for i in range(6):
            hearts.leaf([ring[i], cap, ring[(i + 1) % 6]], up)
    reach = spread + tall
    for part, mesh in (("Stems", stems), ("Petals", heads), ("Hearts", hearts)):
        mesh.anchor(reach)
        save(name + part, mesh)


# --- Rocks and stones ------------------------------------------------------------------


def ball(steps):
    """A round ball made of even triangles."""
    p = (1 + math.sqrt(5)) / 2
    points = [unit(v) for v in [(-1, p, 0), (1, p, 0), (-1, -p, 0), (1, -p, 0), (0, -1, p), (0, 1, p),
                                (0, -1, -p), (0, 1, -p), (p, 0, -1), (p, 0, 1), (-p, 0, -1), (-p, 0, 1)]]  # fmt: skip
    faces = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2),
             (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11),
             (6, 2, 10), (8, 6, 7), (9, 8, 1)]  # fmt: skip
    for _ in range(steps):
        half, new = {}, []

        def middle(a, b):
            key = (min(a, b), max(a, b))
            if key not in half:
                points.append(unit(add(points[a], points[b])))
                half[key] = len(points) - 1
            return half[key]

        for a, b, c in faces:
            ab, bc, ca = middle(a, b), middle(b, c), middle(c, a)
            new += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
        faces = new
    return points, faces


def rock(name, size, cuts, rough, steps=3):
    """A ball with flat slabs broken off it, then roughened, like split stone."""
    rng = seeded(name)
    points, faces = ball(steps)
    planes = [(anywhere(rng), rng.uniform(0.5, 0.82)) for _ in range(cuts)]
    waves = [(mul(anywhere(rng), rng.uniform(2, 7)), rng.uniform(0, 6)) for _ in range(7)]
    shaped = []
    for p in points:
        reach = 1.0
        for normal, away in planes:
            facing = dot(p, normal)
            if facing > 0.01:
                reach = min(reach, away / facing)
        reach *= 1 + rough * sum(math.sin(dot(p, w) + s) for w, s in waves) / 3 + rng.uniform(-rough, rough) * 0.35
        shaped.append((p[0] * reach * size[0] / 2, p[1] * reach * size[1] / 2 + size[1] * 0.3, p[2] * reach * size[2] / 2))
    # Smooth across gentle bends, sharp over edges.
    normals = [cross(sub(shaped[b], shaped[a]), sub(shaped[c], shaped[a])) for a, b, c in faces]
    touching = [[] for _ in shaped]
    for i, face in enumerate(faces):
        for v in face:
            touching[v].append(i)
    mesh = Mesh()
    for i, face in enumerate(faces):
        ids = []
        for v in face:
            total = (0, 0, 0)
            for j in touching[v]:
                if dot(unit(normals[i]), unit(normals[j])) > 0.86:
                    total = add(total, normals[j])
            ids.append(mesh.vertex(shaped[v], total))
        mesh.triangles.append(tuple(ids))
    save(name, mesh)


def paving(name, stones, spread):
    """Flat, worn stepping stones sunk into the ground."""
    rng = seeded(name)
    mesh, placed = Mesh(), []
    for _ in range(400):
        if len(placed) == stones:
            break
        radius = rng.uniform(0.55, 1.25)
        x, z = rng.uniform(-spread, spread), rng.uniform(-spread, spread)
        if any((x - a) ** 2 + (z - b) ** 2 < ((radius + r) * 1.02) ** 2 for a, b, r in placed):
            continue
        placed.append((x, z, radius))
        sides = rng.randint(6, 8)
        turn, top = rng.uniform(0, 6), rng.uniform(0.1, 0.2)
        tilt = (rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03))
        rim, foot = [], []
        for k in range(sides):
            a = turn + k / sides * math.tau + rng.uniform(-0.2, 0.2)
            r = radius * rng.uniform(0.82, 1.05)
            dx, dz = math.cos(a) * r, math.sin(a) * r
            y = top + dx * tilt[0] + dz * tilt[1]
            rim.append((x + dx * 0.86, y, z + dz * 0.86))
            foot.append((x + dx, y - 0.1, z + dz))
        mesh.flat(*reversed(rim))
        for k in range(sides):
            j = (k + 1) % sides
            low = [(foot[i][0], -0.35, foot[i][2]) for i in (k, j)]
            mesh.flat(rim[k], rim[j], foot[j], foot[k])
            mesh.flat(foot[k], foot[j], low[1], low[0])
    save(name, mesh)


# --- Birds -------------------------------------------------------------------------------


def bird_body(name, beak, tail):
    mesh = Mesh()
    # Rings from the beak back: distance along Z, height, width, thickness.
    rings = [(-1.12, 0.17, 0.13, 0.12), (-1.0, 0.2, 0.2, 0.2), (-0.82, 0.21, 0.24, 0.23), (-0.62, 0.13, 0.21, 0.21),
             (-0.35, 0.03, 0.31, 0.29), (0.0, -0.02, 0.36, 0.33), (0.35, 0.0, 0.29, 0.25), (0.7, 0.05, 0.16, 0.13),
             (0.95, 0.07, 0.07, 0.05)]  # fmt: skip
    sides, ids = 10, []
    for z, y, w, h in rings:
        ring = []
        for k in range(sides):
            a = k / sides * math.tau
            ring.append(mesh.vertex((math.cos(a) * w, y + math.sin(a) * h, z), (math.cos(a), math.sin(a), 0)))
        ids.append(ring)
    for a, b in zip(ids, ids[1:]):
        for k in range(sides):
            j = (k + 1) % sides
            mesh.triangles += [(a[k], a[j], b[j]), (a[k], b[j], b[k])]
    base = [(-0.07, 0.17, -1.08), (0, 0.25, -1.08), (0.07, 0.17, -1.08), (0, 0.09, -1.08)]
    tip = (0, 0.17 - beak * 0.35, -1.12 - beak)
    for k in range(4):
        mesh.flat(base[(k + 1) % 4], base[k], tip)
    for k in range(7):  # tail feathers, fanned out
        a = (k - 3) * 0.13
        out, side = (math.sin(a), 0, math.cos(a)), (math.cos(a), 0, -math.sin(a))
        end = add((0, 0.05 + abs(k - 3) * 0.015, 0.7), out, tail * (1 - abs(k - 3) * 0.05))
        root = (0, 0.07, 0.68)
        mid = add(root, out, tail * 0.75)
        mesh.leaf([root, add(mid, side, 0.085), end, add(mid, side, -0.085)], (0, 1, 0))
    save(name, mesh)


def bird_wing(name, side, span, chord, fingers):
    """One wing, hinged at the origin and pointing along `side` X. Real feathers:
    a covered front half, then separate flight feathers along the back edge."""
    mesh = Mesh()

    def front(t):  # the leading edge: out to the wrist, then swept back
        z = -0.32 * chord * math.sin(min(1, t / 0.45) * math.pi / 2) + (max(0, t - 0.45) / 0.55) ** 1.5 * chord * 0.75
        return (side * span * t * 0.8, 0.05 * math.sin(t * math.pi), z)

    steps = 9
    for i in range(steps):
        a, b = front(i / steps), front((i + 1) / steps)
        depth_a = chord * (0.6 - 0.42 * i / steps)
        depth_b = chord * (0.6 - 0.42 * (i + 1) / steps)
        mesh.leaf([a, b, add(b, (0, -0.01, depth_b)), add(a, (0, -0.01, depth_a))], (0, 1, 0))
    count = 15
    for k in range(count):
        t = k / (count - 1)
        root = add(front(t), (0, -0.02 - 0.003 * k, chord * 0.12))
        # Near the body feathers point back; at the tip they spread outwards.
        a = max(0, t - 0.35) / 0.65 * 1.15
        out = (side * math.sin(a), 0, math.cos(a))
        across = (math.cos(a), 0, -side * math.sin(a))
        size = chord * (0.8 + 0.5 * math.sin(t * math.pi * 0.9)) * (1 + fingers * max(0, t - 0.6))
        width = chord * (0.13 - 0.05 * t * fingers)
        mid, end = add(root, out, size * 0.8), add(root, out, size)
        mesh.leaf(
            [add(root, across, width * 0.6), add(mid, across, width), end, add(mid, across, -width), add(root, across, -width * 0.6)],
            (0, 1, 0),
        )
    save(name, mesh)


# --- The list -----------------------------------------------------------------------------


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for k in range(1, 4):
        leafy(f"Oak{k}", OAK)
    for k in range(1, 3):
        leafy(f"Birch{k}", BIRCH)
    pine("Pine1", 26, 13, 15)
    pine("Pine2", 26, 11, 16)
    pine("Pine3", 26, 15, 14)
    bush("Bush1", 420)
    bush("Bush2", 420)
    fern("Fern1", 9)
    fern("Fern2", 11)
    grass("Grass1", 40, 1.5, 0.85, 0.05)
    grass("Grass2", 56, 1.0, 1.2, 0.05)
    grass("Grass3", 36, 2.4, 0.7, 0.045)
    flowers("Daisy", 7, 1.1, 9, 0.34, 1.3)
    flowers("Poppy", 6, 1.2, 5, 0.4, 1.7)
    rock("Rock1", (6, 4.6, 5), 9, 0.05)
    rock("Rock2", (7, 3.4, 5.4), 11, 0.05)
    rock("Rock3", (4.6, 6, 4.4), 10, 0.06)
    rock("Rock4", (8, 5, 6.4), 14, 0.045)
    rock("Stone1", (1.3, 0.8, 1), 6, 0.05, 1)
    rock("Stone2", (1, 0.7, 1.2), 7, 0.05, 1)
    paving("Paving1", 9, 3.4)
    paving("Paving2", 8, 3.4)
    bird_body("SongbirdBody", 0.2, 0.75)
    bird_wing("SongbirdLeft", -1, 1.75, 0.75, 0)
    bird_wing("SongbirdRight", 1, 1.75, 0.75, 0)
    bird_body("HawkBody", 0.24, 0.85)
    bird_wing("HawkLeft", -1, 2.9, 0.95, 0.7)
    bird_wing("HawkRight", 1, 2.9, 0.95, 0.7)

    lines = [
        "--!strict",
        "-- Written by scripts/make-nature-kit.py. Don't edit by hand.",
        "-- The size of each piece in meshes/nature, and where its middle is",
        "-- measured from the point it is placed by.",
        "",
        "export type NaturePiece = { Size: Vector3, Middle: Vector3 }",
        "",
        "return {",
    ]
    total = 0

    def show(values):
        return ", ".join(f"{v:.3f}".rstrip("0").rstrip(".") if abs(v) >= 0.0005 else "0" for v in values)

    for name in sorted(PIECES):
        size, middle, triangles = PIECES[name].save(name)
        total += triangles
        print(f"{name:16} {triangles:6} triangles  {show(size)}")
        lines.append(f"\t{name} = {{ Size = Vector3.new({show(size)}), Middle = Vector3.new({show(middle)}) }},")
    lines.append("} :: { [string]: NaturePiece }")
    SIZES.write_text("\n".join(lines) + "\n")
    print(f"{len(PIECES)} pieces, {total} triangles")


main()
