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

    def tidy(self):
        """Drops points no triangle uses, so the size is the size of what shows."""
        used = sorted({i for t in self.triangles for i in t})
        new = {old: i for i, old in enumerate(used)}
        self.points = [self.points[i] for i in used]
        self.normals = [self.normals[i] for i in used]
        self.triangles = [tuple(new[i] for i in t) for t in self.triangles]

    def save(self, name):
        self.tidy()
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
    "leaves": 2650, "leaf": 0.76, "spread": 2.2, "long": 1.75, "sunny": 0.3,
}  # fmt: skip
BIRCH = {
    "low": 2,
    "trunk": 11, "radius": 0.5, "depth": 3, "thin": 0.6, "bend": 0.12, "up": 0.16, "split": [8, 3, 3],
    "tilt": (0.55, 0.95), "shorter": (0.34, 0.46), "roots": 4,
    "leaves": 1750, "leaf": 0.6, "spread": 1.6, "long": 1.6, "sunny": 0.22,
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
        count = max(4, round(8.4 - 4 * t))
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
                wood.tube([joints[0], joints[1], joints[3]], [height * 0.0045, height * 0.0035, 0.03], 3)
            side = (-out[2], 0, out[0])

            def along_branch(u):
                spot = min(3.999, u * 4)
                j = int(spot)
                return add(joints[j], sub(joints[j + 1], joints[j]), spot - j)

            # Twigs of needles side by side down the branch, like a feather: long near
            # the trunk, short at the tip, so the branch has a fine, toothed edge.
            twigs = max(6, round(6 + size * 0.95))
            for i in range(twigs):
                u = 0.1 + 0.88 * (i + rng.uniform(-0.3, 0.3) * (0 < i < twigs - 1)) / (twigs - 1)
                here = along_branch(u)
                back, ahead = along_branch(u - 0.55 / twigs), along_branch(min(1, u + 0.55 / twigs))
                for s in (-1, 1):
                    span = (size * 0.56 * (1 - u) ** 0.75 + 0.42) * rng.uniform(0.75, 1.2)
                    reach_out = add(add(here, side, s * span), sub(joints[4], joints[2]), span * 0.28 / size)
                    tip = add(reach_out, (0, -span * rng.uniform(0.04, 0.36), 0))
                    normal = unit(add(add((0, 0.9, 0), out, 0.5), anywhere(rng), 0.3))
                    mesh = sun if u > 0.42 and rng.random() < 0.35 + t * 0.6 else shade
                    mesh.leaf([back, tip, ahead], normal)
                    # A smaller one droops underneath, so you can't see through.
                    sag = span * rng.uniform(0.22, 0.5)
                    low = add(add(here, side, s * span * rng.uniform(0.35, 0.7)), sub(joints[4], joints[2]), sag * 0.5 / size)
                    shade.leaf([back, add(low, (0, -sag, 0)), ahead], unit(add(mul(normal, 0.5), out, 0.6)))
            end = add(joints[4], unit(sub(joints[4], joints[3])), 0.16 * size + 0.35)
            sun.leaf([add(joints[4], side, 0.16), end, add(joints[4], side, -0.16)], (out[0], 0.9, out[2]))
    top = trunk_at(1)
    for k in range(7):
        a = k * GOLDEN
        out = (math.cos(a), 0, math.sin(a))
        foot = add(top, (0, -1.6 + 0.26 * k, 0))
        sun.leaf([foot, add(add(foot, out, 0.75), (0, 0.7, 0)), add(foot, (0, 0.5, 0))], (out[0], 0.6, out[2]))
    for a in (0, 1.05, 2.1):
        out = (math.cos(a) * 0.1, 0, math.sin(a) * 0.1)
        sun.leaf([add(add(top, out), (0, -0.8, 0)), add(top, (0, 1.5, 0)), add(add(top, out, -1), (0, -0.8, 0))], (out[2], 0.4, out[0]))
    reach = max(max(abs(p[0]), abs(p[2])) for p in wood.points + shade.points + sun.points) + 0.1
    for part, mesh in (("Wood", wood), ("Shade", shade), ("Sun", sun)):
        mesh.anchor(reach)
        save(name + part, mesh)


def far_pine(name, height, width):
    """A pine for mountainsides nobody can reach: the right outline, few triangles."""
    rng = seeded(name)
    mesh = Mesh()
    mesh.tube([(0, -1.5, 0), (0, height * 0.3, 0)], [height * 0.02, height * 0.016], 4)
    whorls = 9
    for w in range(whorls):
        t = 0.1 + 0.8 * w / (whorls - 1)
        reach = width / 2 * (1 - t) ** 0.85 * 1.08
        count = 9 - w // 2
        for k in range(count):
            a = w * 1.7 + k / count * math.tau + rng.uniform(-0.2, 0.2)
            size = reach * rng.uniform(0.72, 1.15)
            out, side = (math.cos(a), 0, math.sin(a)), (-math.sin(a), 0, math.cos(a))
            top = (0, height * (t + 0.085), 0)
            tip = add((0, height * t - size * 0.32, 0), out, size)
            half = size * 0.42
            middle = add(add(mul(out, size * 0.55), side, half), (0, height * t - size * 0.12, 0))
            other = add(add(mul(out, size * 0.55), side, -half), (0, height * t - size * 0.12, 0))
            mesh.leaf([top, middle, tip, other], unit(add(out, (0, 1, 0), 0.8)))
    mesh.leaf([(0.12, height * 0.9, 0), (0, height, 0), (-0.12, height * 0.9, 0)], (0, 0.4, 1))
    save(name, mesh)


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


def twigs(name, count):
    """Dead sticks lying about, each bent, with a fork or two."""
    rng = seeded(name)
    mesh = Mesh()
    for k in range(count):
        a = rng.uniform(0, math.tau)
        way, side = (math.cos(a), 0, math.sin(a)), (-math.sin(a), 0, math.cos(a))
        long, thick = rng.uniform(1.4, 2.8) * (1 - 0.2 * k), rng.uniform(0.05, 0.085)
        at = (rng.uniform(-0.9, 0.9), thick * 0.7 + 0.05 * k, rng.uniform(-0.9, 0.9))
        path = []
        for i in range(5):
            t = i / 4
            bend = rng.uniform(-0.09, 0.09) * long
            path.append(add(add(at, way, (t - 0.5) * long), add(mul(side, bend), (0, rng.uniform(0, 0.09), 0))))
        mesh.tube(path, [thick * (1 - 0.55 * i / 4) for i in range(5)], 5, 0.12, rng)
        for i in range(1, 1 + rng.randint(1, 2)):
            s = rng.choice((-1, 1))
            out = add(add(mul(way, 0.7), side, s * rng.uniform(0.4, 0.8)), (0, rng.uniform(0.02, 0.35), 0))
            start = path[i + 1]
            reach = long * rng.uniform(0.18, 0.34)
            mesh.tube([start, add(start, out, reach * 0.55), add(start, unit(add(out, way, 0.4)), reach)], [thick * 0.6, thick * 0.45, thick * 0.2], 4)
    save(name, mesh)


def litter(name, leaves, spread):
    """Fallen leaves lying flat on the forest floor, thick in the middle."""
    rng = seeded(name)
    mesh = Mesh()
    for _ in range(leaves):
        a, r = rng.uniform(0, math.tau), spread * rng.random() ** 0.7
        at = (math.cos(a) * r, rng.uniform(0.02, 0.09), math.sin(a) * r)
        up = unit(add((0, 1, 0), anywhere(rng), 0.38))
        e, f = frame(up)
        b, size = rng.uniform(0, math.tau), rng.uniform(0.1, 0.2)
        along = add(mul(e, math.cos(b)), f, math.sin(b))
        side = cross(along, up)
        lift = mul(up, size * 0.2)
        points = [
            add(at, along, -size),
            add(add(add(at, along, -size * 0.35), side, size * 0.5), lift),
            add(add(add(at, along, size * 0.3), side, size * 0.42), lift),
            add(at, along, size),
            add(add(add(at, along, size * 0.3), side, -size * 0.42), lift),
            add(add(add(at, along, -size * 0.35), side, -size * 0.5), lift),
        ]
        mesh.leaf(points, up)
    save(name, mesh)


def clover(name, plants, spread):
    """A mat of clover: three round leaflets on each short stalk."""
    rng = seeded(name)
    mesh = Mesh()
    for _ in range(plants):
        a, r = rng.uniform(0, math.tau), spread * rng.random() ** 0.6
        top = (math.cos(a) * r, rng.uniform(0.14, 0.42) * (1.15 - r / spread * 0.6), math.sin(a) * r)
        size, turn = rng.uniform(0.11, 0.19), rng.uniform(0, math.tau)
        for k in range(3):
            b = turn + k * math.tau / 3
            out, side = (math.cos(b), 0, math.sin(b)), (-math.sin(b), 0, math.cos(b))
            far = add(add(top, out, size * 1.5), (0, -size * 0.25, 0))
            wide = add(add(top, out, size), (0, size * 0.18, 0))
            mesh.leaf([top, add(wide, side, size * 0.62), far, add(wide, side, -size * 0.62)], unit(add((0, 1, 0), out, 0.3)))
    save(name, mesh)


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


def rock(name, size, cuts, rough, steps=3, layers=0.0, moss=None, seed=None):
    """A ball with flat slabs broken off it, then roughened, like split stone.

    `layers` wears ledges and cracks into it. `moss` names a second piece: a thin
    green cover for the parts that face the sky.
    """
    rng = seeded(seed or name)
    points, faces = ball(steps)
    planes = [(anywhere(rng), rng.uniform(0.5, 0.82)) for _ in range(cuts)]
    waves = [(mul(anywhere(rng), rng.uniform(2, 7)), rng.uniform(0, 6)) for _ in range(7)]
    bed = unit((rng.uniform(-0.35, 0.35), 1, rng.uniform(-0.35, 0.35)))
    cracks = [(unit((rng.uniform(-1, 1), rng.uniform(-0.3, 0.3), rng.uniform(-1, 1))), rng.uniform(-0.4, 0.4)) for _ in range(3)]
    shaped = []
    for p in points:
        reach = 1.0
        for normal, away in planes:
            facing = dot(p, normal)
            if facing > 0.01:
                reach = min(reach, away / facing)
        reach *= 1 + rough * sum(math.sin(dot(p, w) + s) for w, s in waves) / 3 + rng.uniform(-rough, rough) * 0.35 / 2 ** (steps - 3)
        if layers:
            # Ledges: each layer of stone sticks out a little, then steps back.
            wander = sum(math.sin(dot(p, w) * 0.6 + s) for w, s in waves[:3]) * 0.22
            ledge = (dot(p, bed) * 3.4 + wander) % 1
            reach *= 1 + layers * (0.5 - ledge) * min(1, ledge * 7)
            for normal, away in cracks:
                near = abs(dot(p, normal) - away + 0.05 * math.sin(dot(p, waves[4][0]) + waves[4][1]))
                reach *= 1 - layers * 0.9 * max(0, 1 - near / 0.055)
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
    if moss is None:
        return
    # Smooth normals, so the cover looks soft and its rim sinks into the stone.
    soft = []
    for v in range(len(shaped)):
        total = (0, 0, 0)
        for j in touching[v]:
            total = add(total, normals[j])
        soft.append(unit(total))

    def cover(v):
        p, n = shaped[v], soft[v]
        patchy = sum(math.sin(dot(points[v], w) * 1.7 + s) for w, s in waves[:5]) * 0.13
        return n[1] + patchy + 0.25 * p[1] / size[1] - 0.72

    thick = {v: cover(v) for v in range(len(shaped))}
    green, index = Mesh(), {}
    for face in faces:
        if max(thick[v] for v in face) <= 0:
            continue
        ids = []
        for v in face:
            if v not in index:
                height = max(-0.05, min(0.09, thick[v] * 0.5)) * size[0] / 6 * rng.uniform(0.8, 1.2)
                index[v] = green.vertex(add(shaped[v], soft[v], height), soft[v])
            ids.append(index[v])
        green.triangles.append(tuple(ids))
    save(moss, green)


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
        sides += 4
        turn, top = rng.uniform(0, 6), rng.uniform(0.07, 0.14)
        tilt = (rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03))
        reach = [radius * rng.uniform(0.86, 1.04) for _ in range(sides)]
        # Worn round at the edge, then spreading out under the soil.
        rings = []
        for wide, drop in ((0.6, 0.0), (0.84, 0.025), (0.97, 0.1), (1.08, 0.32)):
            ring = []
            for k in range(sides):
                a = turn + k / sides * math.tau
                dx, dz = math.cos(a) * reach[k] * wide, math.sin(a) * reach[k] * wide
                out = (math.cos(a) * drop * 6, 1, math.sin(a) * drop * 6)
                ring.append(mesh.vertex((x + dx, top - drop + dx * tilt[0] + dz * tilt[1], z + dz), out))
            rings.append(ring)
        middle = mesh.vertex((x, top + 0.01, z), (0, 1, 0))
        for k in range(sides):
            j = (k + 1) % sides
            mesh.triangles.append((middle, rings[0][j], rings[0][k]))
            for a, b in zip(rings, rings[1:]):
                mesh.triangles += [(a[k], a[j], b[j]), (a[k], b[j], b[k])]
    save(name, mesh)


# --- Canyon and wood pieces -------------------------------------------------------------


def lathe(mesh, rings, sides, shape, keep=None):
    """Skin around a stack of rings. shape(angle, ring) gives the radius there.
    keep(ring) picks which rows to make, so two meshes can share one shape."""
    ids = []
    grid = [[(math.cos(k / sides * math.tau) * shape(k / sides * math.tau, r) + rings[r][1], rings[r][0],
              math.sin(k / sides * math.tau) * shape(k / sides * math.tau, r) + rings[r][2]) for k in range(sides)]
            for r in range(len(rings))]  # fmt: skip
    for r in range(len(rings)):
        ring = []
        for k in range(sides):
            up = sub(grid[min(r + 1, len(rings) - 1)][k], grid[max(r - 1, 0)][k])
            over = sub(grid[r][(k + 1) % sides], grid[r][k - 1])
            ring.append(mesh.vertex(grid[r][k], cross(up, over)))
        ids.append(ring)
    for r, (a, b) in enumerate(zip(ids, ids[1:])):
        if keep and not keep(r):
            continue
        for k in range(sides):
            j = (k + 1) % sides
            mesh.triangles += [(a[k], b[k], b[j]), (a[k], b[j], a[j])]
    if keep and not keep(len(rings) - 1):
        return
    top = mesh.vertex((rings[-1][1], rings[-1][0] + 0.02, rings[-1][2]), (0, 1, 0))
    rim = [mesh.vertex(p, (0, 1, 0)) for p in grid[-1]]
    for k in range(sides):
        mesh.triangles.append((top, rim[(k + 1) % sides], rim[k]))


def hoodoo(name, layers):
    """A canyon tower: hard and soft layers worn at different speeds, with a cap.
    Red and pale bands are two pieces, so each gets its own color."""
    rng = seeded(name)
    height, count, sides = 24, 46, 22
    waves = [(rng.randint(2, 7), rng.uniform(0, 6), rng.uniform(0.1, 0.5)) for _ in range(5)]
    edges = sorted(rng.uniform(0.1, 0.8) for _ in range(layers))
    widths = [rng.uniform(-0.55, 0.45) for _ in range(layers + 1)]
    drift = (rng.uniform(-0.8, 0.8), rng.uniform(-0.8, 0.8))
    rings, wide = [], []
    for i in range(count):
        t = i / (count - 1)
        layer = sum(1 for e in edges if t > e)
        base = 3.9 - 2.0 * t + widths[layer] + 1.6 * max(0, 0.12 - t) / 0.12
        if t > 0.84:  # a neck, then the cap that protects it
            base = 1.55 if t < 0.87 else 3.5 - 2.4 * max(0, (t - 0.93) / 0.07) ** 2
        rings.append((-1.2 + t * height, drift[0] * math.sin(t * 3), drift[1] * math.sin(t * 2.4)))
        wide.append(base * (1 + rng.uniform(-0.03, 0.03)))
    pale, left, on = [], 0, True
    for _ in range(count):
        if left == 0:
            on, left = not on, rng.randint(1, 3) if not on else rng.randint(3, 7)
        pale.append(on)
        left -= 1

    def shape(a, r):
        return wide[r] * (1 + 0.09 * sum(math.sin(a * n + s + rings[r][0] * f) for n, s, f in waves))

    for part, wanted in (("Red", False), ("Pale", True)):
        mesh = Mesh()
        lathe(mesh, rings, sides, shape, lambda r: pale[r] == wanted)
        save(name + part, mesh)


def cactus(name, arms):
    """A saguaro: a ribbed column with arms that turn upwards."""
    rng = seeded(name)
    mesh = Mesh()

    def column(path, radius, sides=20):
        # Extra rings close to the top, so it ends in a dome.
        last, before = path[-1], path[-2]
        path = path[:-1] + [add(last, (0, radius * u, 0)) for u in (-0.9, -0.6, -0.35, -0.16, -0.05, 0)]
        path = [p for p in path[:-6] if p[1] < path[-6][1] - 0.05 or p[1] < before[1]] + path[-6:]
        steps = len(path)
        side, rows = None, []
        for i, p in enumerate(path):
            along = unit(sub(path[min(i + 1, steps - 1)], path[max(i - 1, 0)]))
            side = frame(along)[0] if side is None else unit(add(side, along, -dot(side, along)))
            other = cross(side, along)
            left = (last[1] - p[1]) / radius if i >= steps - 6 else 1
            r = radius * (math.sqrt(max(0.02, 1 - (1 - left) ** 2)) if left < 1 else 1)
            row = []
            for k in range(sides):
                a = k / sides * math.tau
                out = add(mul(side, math.cos(a)), other, math.sin(a))
                rib = 1.0 if k % 2 == 0 else 0.8
                row.append(mesh.vertex(add(p, out, r * rib), add(out, along, 1.2 * (1 - left))))
            rows.append(row)
        for low, high in zip(rows, rows[1:]):
            for k in range(sides):
                j = (k + 1) % sides
                mesh.triangles += [(low[k], high[k], high[j]), (low[k], high[j], low[j])]
        tip = mesh.vertex(add(path[-1], (0, radius * 0.1, 0)), (0, 1, 0))
        for k in range(sides):
            mesh.triangles.append((rows[-1][k], tip, rows[-1][(k + 1) % sides]))

    column([(0.12 * math.sin(i * 0.5), -0.6 + i * 0.68, 0.1 * math.cos(i * 0.4)) for i in range(16)], 0.85)
    for k in range(arms):
        a = k / arms * math.tau + rng.uniform(-0.5, 0.5)
        y, reach, tall = rng.uniform(3.2, 5.2), rng.uniform(1.7, 2.3), rng.uniform(2, 4)
        out = (math.cos(a), 0, math.sin(a))
        path = [add((0, y, 0), out, reach * u) for u in (0.25, 0.6)]
        path += [add((0, y + 0.18, 0), out, reach * 0.88), add((0, y + 0.6, 0), out, reach)]
        path += [add((0, y + 0.6 + tall * u / 6, 0), out, reach) for u in range(1, 7)]
        column(path, 0.52, 16)
    save(name, mesh)


def dead_tree(name):
    rng = seeded(name)
    look = {"thin": 0.55, "bend": 0.34, "up": 0.06, "depth": 3, "split": [4, 3, 2], "tilt": (0.5, 1.0),
            "shorter": (0.5, 0.72), "low": 2}  # fmt: skip
    mesh = Mesh()
    grow(mesh, rng, (0, -0.8, 0), (0, 1, 0), 7, 0.62, 3, [], look)
    roots(mesh, rng, 0.62, 6)
    save(name, mesh)


def log(name, size, radius):
    """A fallen trunk along X, with broken ends and the stubs of branches."""
    rng = seeded(name)
    mesh = Mesh()
    path = [(size * (i / 7 - 0.5), radius * 0.72 + 0.12 * math.sin(i * 1.3), 0.16 * math.sin(i * 0.9)) for i in range(8)]
    ends = [radius * 0.93] + [radius * (1.02 - 0.035 * i) for i in range(1, 7)] + [radius * 0.74]
    mesh.tube(path, ends, 12, 0.07, rng)
    for x, s, r in ((path[0], -1, ends[0]), (path[-1], 1, ends[-1])):
        rim = [add(x, (s * rng.uniform(0, 0.3), math.sin(k / 12 * math.tau) * r, math.cos(k / 12 * math.tau) * r)) for k in range(12)]
        for k in range(12):
            mesh.leaf([add(x, (-s * 0.35, 0, 0)), rim[k], rim[(k + 1) % 12]], (s, 0, 0))
    for _ in range(4):
        spot, a = path[rng.randint(1, 6)], rng.uniform(-0.2, 3.3)
        out = unit((rng.uniform(0.1, 0.6), math.sin(a), math.cos(a)))
        mesh.tube([spot, add(spot, out, radius * 1.25), add(spot, out, radius * rng.uniform(1.5, 2.3))], [radius * 0.26, radius * 0.2, radius * 0.13], 6)
    # Moss along the top, with a ragged edge.
    moss, rows = Mesh(), []
    for i in range(25):
        t = 0.12 + i / 24 * 0.62
        k = min(6, int(t * 7))
        at = add(path[k], sub(path[k + 1], path[k]), t * 7 - k)
        reach = math.sin((i + 0.3) / 24.6 * math.pi) ** 0.5
        left, right = -reach * rng.uniform(0.5, 1.2), reach * rng.uniform(0.5, 1.2)
        row = []
        for j in range(9):
            a = left + (right - left) * j / 8
            out = (0, math.cos(a), math.sin(a))
            r = radius * 1.03 + (0.09 + rng.uniform(0, 0.07)) * math.sin(j / 8 * math.pi)
            row.append(moss.vertex(add(at, out, r), out))
        rows.append(row)
    for low, high in zip(rows, rows[1:]):
        for j in range(8):
            moss.triangles += [(low[j], low[j + 1], high[j + 1]), (low[j], high[j + 1], high[j])]
    reach = size / 2 + radius * 2.4
    for part, piece in (("Wood", mesh), ("Moss", moss)):
        piece.anchor(reach)
        save(name + part, piece)


def mushrooms(name, count):
    """A loose ring of mushrooms: stems and caps are two pieces."""
    rng = seeded(name)
    stems, caps = Mesh(), Mesh()
    for k in range(count):
        a, out = k / count * math.tau + rng.uniform(-0.3, 0.3), rng.uniform(1.3, 2.8)
        x, z, tall = math.cos(a) * out, math.sin(a) * out, rng.uniform(0.7, 1.7)
        dx, dz = rng.uniform(-0.12, 0.12) * tall, rng.uniform(-0.12, 0.12) * tall
        r = tall * 0.1
        stems.tube([(x, -0.15, z), (x + dx * 0.3, tall * 0.4, z + dz * 0.3), (x + dx, tall, z + dz)], [r * 1.5, r, r * 0.9], 8)
        wide = tall * rng.uniform(0.42, 0.56)
        # Under the cap, over the rim, up to a round top.
        shape = ((0.2, 0.9), (0.9, 0.8), (1, 0.86), (0.93, 1.0), (0.72, 1.16), (0.4, 1.28), (0.1, 1.31))
        rings = [(tall * 0.95 + (h - 0.9) * wide * 1.5, x + dx, z + dz) for _, h in shape]
        lathe(caps, rings, 14, lambda _, i: shape[i][0] * wide)
    for part, mesh in (("Stems", stems), ("Caps", caps)):
        mesh.anchor(3.8)
        save(name + part, mesh)


def reeds(name):
    """A clump of tall reeds with cattails."""
    rng = seeded(name)
    blades, tails = Mesh(), Mesh()
    for k in range(52):
        a, b = rng.uniform(0, math.tau), rng.uniform(0, math.tau)
        base = mul((math.cos(b), 0, math.sin(b)), 1.7 * rng.random() ** 0.5)
        base = (base[0], -0.6, base[2])
        out, side = (math.cos(a), 0, math.sin(a)), (-math.sin(a), 0, math.cos(a))
        tall, lean = rng.uniform(3, 5.4), rng.uniform(0.05, 0.3)
        if k % 7 == 0:
            top = add(add(base, (0, tall + 0.6, 0)), out, lean)
            blades.tube([base, top], [0.035, 0.022], 4)
            low = add(top, sub(base, top), 0.2)
            tails.tube([low, add(low, (0, 0.08, 0)), add(low, (0, 0.85, 0)), add(low, (0, 0.95, 0))], [0.03, 0.1, 0.095, 0.03], 7)
            continue
        knee = add(add(base, (0, tall * 0.6, 0)), out, tall * lean * 0.3)
        tip = add(add(base, (0, tall, 0)), out, tall * lean)
        points = [add(base, side, 0.05), add(knee, side, 0.06), tip, add(knee, side, -0.06), add(base, side, -0.05)]
        blades.leaf(points, unit(add((0, 1, 0), out, 0.6)))
    for part, mesh in (("Blades", blades), ("Tails", tails)):
        mesh.anchor(3.4)
        save(name + part, mesh)


def rowboat(name):
    """An old wooden rowboat: overlapping planks, ribs, seats and two oars. Bow at -z."""
    rng = seeded(name)
    hull, wood = Mesh(), Mesh()
    steps, planks = 14, 5

    def side_at(t, s, flare=0.0):
        beam = 2.25 * (1 - max(0, (t - 0.42) / 0.58) ** 2.3) * (0.76 + 0.24 * min(1, t / 0.3))
        rise = 0.55 * max(0, t - 0.55) ** 1.6 * 2.2 + 0.12 * (1 - t) ** 2
        foot = 0.55 * max(0, t - 0.6) ** 2 * 3
        y = -0.4 + foot + (1.75 + rise - foot) * s**1.35
        return beam * (0.24 + 0.76 * s**0.62) + flare, y, 4.7 - 10.4 * t + 0.5 * (1 - s) * max(0, t - 0.7)

    for turn in (-1, 1):
        for k in range(planks):
            low, high = k / planks, (k + 1) / planks
            strip = []
            for i in range(steps + 1):
                t = i / steps
                x0, y0, z0 = side_at(t, low, 0.07 if k else 0)
                x1, y1, z1 = side_at(t, high)
                strip.append(((turn * x0, y0, z0), (turn * x1, y1, z1)))
            for (a, b), (c, d) in zip(strip, strip[1:]):
                normal = cross(sub(b, a), sub(c, a))
                if normal[0] * turn < 0:
                    normal = mul(normal, -1)
                hull.leaf([a, b, d, c], unit(normal))
                if k:  # the lower edge of a plank, where it overlaps the one below
                    inner = [(p[0] - turn * 0.07, p[1], p[2]) for p in (a, c)]
                    hull.leaf([a, c, inner[1], inner[0]], (0, -1, 0))
        rail = [side_at(i / steps, 1) for i in range(steps + 1)]
        wood.tube([(turn * x, y + 0.03, z) for x, y, z in rail], [0.1] * (steps + 1), 6)
        for t in (0.14, 0.3, 0.46, 0.62, 0.78):
            rib = [side_at(t, s, -0.07) for s in (0.02, 0.2, 0.45, 0.72, 0.97)]
            wood.tube([(turn * x, y, z) for x, y, z in rib], [0.06] * 5, 4)
        # The oars rest across the seats, with their blades over the back.
        grip, end = (turn * 0.7, 1.12, -2.3), (turn * 1.35, 1.75, 6.2)
        wood.tube([grip, add(grip, sub(end, grip), 0.5), end], [0.07, 0.075, 0.06], 6)
        out = unit(sub(end, grip))
        wide = unit(cross(out, (0, 1, 0)))
        tip = add(end, out, 1.5)
        wood.leaf(
            [add(end, wide, 0.09), add(add(end, out, 0.4), wide, 0.3), add(tip, wide, 0.27), add(tip, wide, -0.27), add(add(end, out, 0.4), wide, -0.3), add(end, wide, -0.09)],
            unit(cross(wide, out)),
        )
    # The flat back, from the bottom planks up.
    ring = [side_at(0, k / 8) for k in range(9)]
    hull.leaf([(x, y, z) for x, y, z in ring] + [(-x, y, z) for x, y, z in reversed(ring)], (0, 0, 1))
    # The keel and the post at the bow.
    wood.tube([(0, side_at(i / steps, 0)[1] - 0.05, side_at(i / steps, 0)[2]) for i in range(steps + 1)], [0.1] * (steps + 1), 4)
    wood.tube([(0, side_at(1, s)[1], side_at(1, s)[2] - 0.03) for s in (0, 0.3, 0.6, 1.08)], [0.11, 0.11, 0.11, 0.09], 5)

    def board(x0, x1, y, z0, z1, thick):
        a, b, c, d = (x0, y, z0), (x0, y, z1), (x1, y, z1), (x1, y, z0)
        under = [(p[0], y - thick, p[2]) for p in (a, b, c, d)]
        wood.flat(a, b, c, d)
        wood.flat(*reversed(under))
        for p, q, r, s in ((a, d, under[3], under[0]), (c, b, under[1], under[2]), (b, a, under[0], under[1]), (d, c, under[2], under[3])):
            wood.flat(p, q, r, s)

    for t, deep in ((0.12, 1.3), (0.4, 0.9), (0.68, 0.9)):
        x, _, z = side_at(t, 0.6)
        for half in (0, 1):
            board(-x + 0.05, x - 0.05, 1.0 + rng.uniform(-0.02, 0.02), z - deep / 2 + half * deep / 2 + 0.02, z + half * deep / 2 - 0.02, 0.12)
    for k in range(5):
        x = -1.0 + k * 0.4
        board(x + 0.02, x + 0.38, -0.12 + rng.uniform(-0.015, 0.015), -2.2, 4.4, 0.08)
    for part, mesh in (("Hull", hull), ("Wood", wood)):
        mesh.anchor(6.2)
        save(name + part, mesh)


def lily(name):
    """Lily pads with a notch, and a water flower."""
    rng = seeded(name)
    pads, bloom = Mesh(), Mesh()
    middle = None
    for k in range(4):
        a, out = k * GOLDEN, 0 if k == 0 else rng.uniform(2, 2.9)
        x, z, r, turn = math.cos(a) * out, math.sin(a) * out, rng.uniform(0.8, 1.4), rng.uniform(0, math.tau)
        middle = middle or (x, z)
        rim = []
        for i in range(19):
            t = turn + 0.22 + i / 18 * (math.tau - 0.44)
            rim.append((x + math.cos(t) * r, 0.05 + 0.03 * math.sin(i * 1.7), z + math.sin(t) * r))
        for i in range(18):
            pads.leaf([(x, 0.02, z), rim[i], rim[i + 1]], (0, 1, 0))
    for ring, (petals, long, up) in enumerate(((8, 0.62, 0.3), (7, 0.48, 0.75), (5, 0.32, 1.3))):
        for p in range(petals):
            t = p / petals * math.tau + ring * 0.4
            out = unit((math.cos(t), up, math.sin(t)))
            side = (-math.sin(t), 0, math.cos(t))
            at = (middle[0], 0.08, middle[1])
            mid = add(at, out, long * 0.55)
            bloom.leaf([at, add(mid, side, 0.13), add(at, out, long), add(mid, side, -0.13)], unit(add(out, (0, 1, 0))))
    for part, mesh in (("Pads", pads), ("Bloom", bloom)):
        mesh.anchor(4.4)
        save(name + part, mesh)


def stump(name):
    rng = seeded(name)
    mesh = Mesh()
    mesh.tube([(0, -0.5, 0), (0, 0.4, 0), (0, 1.2, 0), (0.05, 1.9, 0)], [1.35, 1.12, 1.0, 0.98], 14, 0.05, rng)
    roots(mesh, rng, 1.0, 7)
    save(name, mesh)


def crystals(name, count):
    """Six-sided shards with pointed ends, leaning out of one spot."""
    rng = seeded(name)
    mesh = Mesh()
    for k in range(count):
        a = k * GOLDEN
        lean = 0.12 + 0.6 * k / count
        along = unit((math.cos(a) * lean, 1, math.sin(a) * lean))
        size = rng.uniform(3.6, 4.6) * (1 - 0.6 * k / count)
        r = size * rng.uniform(0.1, 0.14)
        start = (math.cos(a) * 0.9 * k / count, -0.3, math.sin(a) * 0.9 * k / count)
        side, other = frame(along)
        rim = [add(mul(side, math.cos(i / 6 * math.tau)), other, math.sin(i / 6 * math.tau)) for i in range(6)]
        body = add(start, along, size * rng.uniform(0.68, 0.8))
        tip = add(add(start, along, size), side, r * 0.3)
        for i in range(6):
            j = (i + 1) % 6
            mesh.flat(add(start, rim[i], r * 0.8), add(start, rim[j], r * 0.8), add(body, rim[j], r), add(body, rim[i], r))
            mesh.flat(add(body, rim[i], r), add(body, rim[j], r), tip)
    save(name, mesh)


def hewn(mesh, rng, a, b, width, sides=6):
    """A rough-cut length of wood from a to b."""
    steps = 5
    path = [add(a, sub(b, a), i / steps) for i in range(steps + 1)]
    path = [path[0]] + [add(p, anywhere(rng), width * 0.1) for p in path[1:-1]] + [path[-1]]
    mesh.tube(path, [width / 2 * rng.uniform(0.88, 1.08) for _ in path], sides, 0.1, rng)
    for end, away in ((a, sub(a, b)), (b, sub(b, a))):
        side, other = frame(unit(away))
        rim = [add(end, add(mul(side, math.cos(k / sides * math.tau)), other, math.sin(k / sides * math.tau)), width * 0.46) for k in range(sides)]
        for k in range(sides):
            mesh.leaf([add(end, unit(away), 0.03), rim[k], rim[(k + 1) % sides]], away)


def lamp_post(name):
    """A trail lamp: a leaning post, a braced arm towards -Z and an iron hood."""
    rng = seeded(name)
    wood, iron = Mesh(), Mesh()
    hewn(wood, rng, (0, -0.8, 0), (0, 8.7, 0), 0.72, 8)
    hewn(wood, rng, (0, 8.1, 0.7), (0, 8.1, -3), 0.42)
    hewn(wood, rng, (0, 6.4, -0.1), (0, 8.0, -1.7), 0.3)
    for k in range(5):  # stones that hold the post up
        a = k / 5 * math.tau
        hewn(wood, rng, (math.cos(a) * 0.5, -0.2, math.sin(a) * 0.5), (math.cos(a) * 0.62, 0.35, math.sin(a) * 0.62), 0.62, 5)
    x = -2.3
    iron.tube([(0, 8.0, x), (0, 7.75, x)], [0.05, 0.05], 5)
    lathe(iron, [(7.4, 0, x), (7.35, 0, x), (7.42, 0, x), (7.62, 0, x), (7.78, 0, x)], 8, lambda a, r: (0.05, 0.92, 0.86, 0.45, 0.1)[r])
    lathe(iron, [(6.0, 0, x), (6.02, 0, x), (6.1, 0, x), (6.2, 0, x)], 8, lambda a, r: (0.03, 0.3, 0.66, 0.6)[r])
    for k in range(4):
        a = (k + 0.5) / 4 * math.tau
        at = (math.cos(a) * 0.62, x + math.sin(a) * 0.62)
        iron.tube([(at[0], 6.1, at[1]), (at[0], 7.45, at[1])], [0.05, 0.05], 5)
    glass = Mesh()
    jar = ((6.2, 0.3), (6.3, 0.46), (6.6, 0.53), (7.05, 0.5), (7.3, 0.34), (7.38, 0.26))
    lathe(glass, [(y, 0, x) for y, _ in jar], 16, lambda a, r: jar[r][1])
    ring = [(0.36 * math.cos(k / 12 * math.tau), 8.02 + 0.2 * math.sin(k / 12 * math.tau), x) for k in range(13)]
    iron.tube(ring, [0.045] * 13, 5)
    for y in (6.35, 7.25):  # two hoops around the glass
        hoop = [(0.6 * math.cos(k / 16 * math.tau), y, x + 0.6 * math.sin(k / 16 * math.tau)) for k in range(17)]
        iron.tube(hoop, [0.035] * 17, 4)
    for part, mesh in (("Wood", wood), ("Iron", iron), ("Glass", glass)):
        save(name + part, mesh)


def fence(name):
    rng = seeded(name)
    post = Mesh()
    hewn(post, rng, (0, -0.9, 0), (0, 4, 0), 0.72, 7)
    save(name + "Post", post)
    rail = Mesh()
    hewn(rail, rng, (0, 0, -5), (0.05, 0.05, 5), 0.42, 6)
    save(name + "Rail", rail)


# --- Birds -------------------------------------------------------------------------------


def feather(mesh, root, out, across, size, width, normal):
    """One feather with a rounded end, lying along `out`."""
    outline = [(0.25, 0.8), (0.7, 1.0), (0.92, 0.65), (1.0, 0.0)]
    right = [add(add(root, out, size * t), across, width * w) for t, w in outline]
    left = [add(add(root, out, size * t), across, -width * w) for t, w in reversed(outline[:-1])]
    mesh.leaf([root] + right + left, normal)


def smooth(points, steps):
    """A soft curve through the points (of any number of values)."""
    curve = []
    for i in range(len(points) - 1):
        p0, p1, p2, p3 = points[max(i - 1, 0)], points[i], points[i + 1], points[min(i + 2, len(points) - 1)]
        for k in range(steps):
            t = k / steps
            curve.append(tuple(
                0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t**3)
                for a, b, c, d in zip(p0, p1, p2, p3)))  # fmt: skip
    return curve + [points[-1]]


def blob(mesh, at, radius):
    ids = [[mesh.vertex(add(at, n, radius), n) for n in
            ((math.sin(i / 4 * math.pi) * math.cos(k / 8 * math.tau), math.cos(i / 4 * math.pi),
              math.sin(i / 4 * math.pi) * math.sin(k / 8 * math.tau)) for k in range(8))] for i in range(5)]  # fmt: skip
    for a, b in zip(ids, ids[1:]):
        for k in range(8):
            j = (k + 1) % 8
            mesh.triangles += [(a[k], a[j], b[j]), (a[k], b[j], b[k])]


def bird_body(name, spine, beak, tail, sitting):
    """The body as three pieces: Back, Belly and Beak (with eyes and feet), plus
    folded Wings on a sitting bird. `spine` runs from the beak to the tail:
    height, distance along Z, half width, half thickness."""
    rng = seeded(name)
    back, belly, dark, wings = Mesh(), Mesh(), Mesh(), Mesh()
    curve = smooth(spine, 5)
    sides, rows = 18, []
    for i, (y, z, w, h) in enumerate(curve):
        a, b = curve[max(i - 1, 0)], curve[min(i + 1, len(curve) - 1)]
        along = unit((0, b[0] - a[0], b[1] - a[1]))
        up = (0, along[2], -along[1])
        row = []
        for k in range(sides):
            t = k / sides * math.tau
            n = unit(add((math.cos(t) / w, 0, 0), up, math.sin(t) / h))
            n = unit(add(n, along, -(b[2] - a[2]) / max(0.05, length((0, b[0] - a[0], b[1] - a[1]))) * 0.7))
            row.append((add(add((0, y, z), (1, 0, 0), math.cos(t) * w), up, math.sin(t) * h), n, along))
        rows.append(row)

    def side_of(i, k):  # the throat, breast and belly are pale
        high = math.sin((k + 0.5) / sides * math.tau)
        return belly if i > 3 and high < -0.15 else back

    for i in range(len(rows) - 1):
        for k in range(sides):
            j = (k + 1) % sides
            mesh = side_of(i, k)
            a, b, c, d = (mesh.vertex(q[0], q[1]) for q in (rows[i][k], rows[i][j], rows[i + 1][j], rows[i + 1][k]))
            mesh.triangles += [(a, b, c), (a, c, d)]
    # Small feathers all over, lying back along the body.
    for _ in range(170 if sitting else 90):  # flying birds are far away
        i, k = rng.randint(5, len(rows) - 4), rng.randrange(sides)
        point, normal, along = rows[i][k]
        out = unit(add(along, normal, 0.1))
        size = 0.13 + 0.1 * min(1, i / 16)
        feather(side_of(i, k), add(point, normal, 0.004), out, unit(cross(out, normal)), size, size * 0.3, normal)
    # Tail feathers, a little fanned out.
    y, z, _, _ = curve[-5]
    along = rows[-1][0][2]
    for k in range(9):
        a = (k - 4) * (0.045 if sitting else 0.11)
        out = unit(add(mul(along, math.cos(a)), (1, 0, 0), math.sin(a)))
        feather(back, (0, y + 0.02 - abs(k - 4) * 0.007, z), out, (1, 0, 0), tail * (1 - abs(k - 4) * 0.03), 0.075, unit((0, along[2], -along[1])))
    # The beak: an upper and a lower half, the upper one bent down at the tip.
    y, z, w, h = curve[0]
    for low, high, reach, droop in ((0.0, 0.8, 1.0, 0.3), (-0.7, 0.0, 0.8, 0.12)):
        tip = (0, y - beak * droop, z - beak * reach)
        base = [(-w, y + h * low, z + 0.03), (-w * 0.6, y + h * high, z + 0.03), (w * 0.6, y + h * high, z + 0.03), (w, y + h * low, z + 0.03)]
        for k in range(4):
            dark.leaf([base[k], base[(k + 1) % 4], tip], unit((base[k][0], base[k][1] - y, -0.05)))
    y, z, w, h = curve[7]
    for x in (-1, 1):
        blob(dark, (x * w * 0.88, y + h * 0.22, z), 0.042)
    for x in (-1, 1):
        if sitting:
            hip, foot = (x * 0.13, 0.55, 0.12), (x * 0.15, 0.02, 0.02)
            dark.tube([hip, (x * 0.14, 0.3, 0.16), foot], [0.035, 0.024, 0.022], 5)
            for a in (-0.5, 0, 0.5, math.pi):
                dark.tube([foot, add(foot, (math.sin(a), -0.05, -math.cos(a)), 0.2)], [0.02, 0.01], 4)
            # A folded wing: rows of feathers that all point at the tail.
            for row, (count, size, wide) in enumerate(((9, 0.95, 0.075), (8, 0.52, 0.075), (8, 0.3, 0.07))):
                for k in range(count):
                    t = k / (count - 1)
                    root = (x * (0.4 + row * 0.014 - 0.07 * t), 1.12 - t * 0.36, -0.12 + t * 0.12 + 0.05 * (2 - row))
                    aim = unit((-x * 0.17, -0.2 + 0.12 * t, 1))
                    normal = unit((x, 0.45 - 0.5 * t, 0.1))
                    feather(wings, root, aim, unit(cross(aim, normal)), size * (1 - 0.25 * t), wide, normal)
        else:  # feet tucked up under the tail
            dark.tube([(x * 0.1, -0.2, 0.35), (x * 0.09, -0.16, 0.75)], [0.03, 0.02], 5)
    save(name + "Back", back)
    save(name + "Belly", belly)
    save(name + "Beak", dark)
    if sitting:
        save(name + "Wings", wings)


def bird_wing(name, side, span, chord, fingers):
    """One wing, hinged at the origin and pointing along `side` X: an arm covered
    in rows of small feathers, and (as a second piece) the long flight feathers."""
    rng = seeded(name.replace("Left", "").replace("Right", ""))
    cover, tips = Mesh(), Mesh()

    def front(t):  # the leading edge: out to the wrist, then swept back
        z = -0.34 * chord * math.sin(min(1, t / 0.45) * math.pi / 2) + (max(0, t - 0.45) / 0.55) ** 1.5 * chord * 0.75
        return (side * span * t * 0.8, 0.09 * math.sin(t * math.pi) * chord, z)

    def fan(t):  # near the body feathers point back, at the tip they spread outwards
        a = max(0, t - 0.35) / 0.65 * 1.2
        return (side * math.sin(a), -0.05, math.cos(a)), (math.cos(a), 0, -side * math.sin(a))

    arm = [front(k / 10) for k in range(11)]
    cover.tube(arm, [chord * (0.1 - 0.075 * k / 10) for k in range(11)], 8)
    count = 20
    for k in range(count):
        t = k / (count - 1)
        out, across = fan(t)
        root = add(front(t), (0, -0.012 - 0.0025 * k, chord * 0.05))
        size = chord * (0.98 + 0.5 * math.sin(t * math.pi * 0.9)) * (1 + fingers * max(0, t - 0.6))
        width = chord * (0.105 - 0.04 * t * fingers)
        up = unit((side * -0.25 * (k % 2 * 2 - 1), 1, 0))  # each one catches the light differently
        feather(tips, root, unit(out), across, size, width, up)
    for row, (number, size, start) in enumerate(((17, 0.62, 0.03), (16, 0.42, 0.0), (16, 0.24, -0.03))):
        for k in range(number):
            t = (k + 0.5 * (row % 2)) / number
            out, across = fan(t * 0.92)
            root = add(front(t), (0, 0.02 + row * 0.014, chord * start))
            up = unit((rng.uniform(-0.2, 0.2), 1, rng.uniform(-0.1, 0.25)))
            feather(cover, root, unit(out), across, chord * size * (1.05 - 0.4 * t), chord * 0.085, up)
    save(name, cover)
    save(name + "Tips", tips)


# Height, distance along Z, half width, half thickness: beak, forehead, head, neck, breast, belly, rump, tail.
FLYING = [(0.17, -1.12, 0.06, 0.06), (0.2, -1.0, 0.18, 0.18), (0.21, -0.82, 0.23, 0.23), (0.14, -0.55, 0.24, 0.23),
          (0.03, -0.25, 0.33, 0.31), (-0.01, 0.1, 0.33, 0.3), (0.03, 0.5, 0.21, 0.18), (0.07, 0.9, 0.09, 0.05)]  # fmt: skip
SITTING = [(1.46, -0.86, 0.06, 0.06), (1.52, -0.75, 0.18, 0.18), (1.52, -0.56, 0.24, 0.24), (1.3, -0.36, 0.26, 0.26),
           (1.02, -0.18, 0.36, 0.36), (0.84, 0.2, 0.37, 0.36), (0.78, 0.62, 0.22, 0.2), (0.76, 1.0, 0.09, 0.05)]  # fmt: skip


# --- Water ----------------------------------------------------------------------------------


def film(mesh, points, widths, y=0.0):
    """A thin ribbon of foam lying on the water, ending in a point at both ends."""
    left, right = [], []
    for i, (x, z) in enumerate(points):
        a, b = points[max(i - 1, 0)], points[min(i + 1, len(points) - 1)]
        dx, dz = b[0] - a[0], b[1] - a[1]
        size = math.hypot(dx, dz) or 1
        nx, nz = -dz / size * widths[i], dx / size * widths[i]
        left.append(mesh.vertex((x + nx, y, z + nz), (0, 1, 0)))
        right.append(mesh.vertex((x - nx, y, z - nz), (0, 1, 0)))
    for i in range(len(points) - 1):
        mesh.triangles += [(left[i], left[i + 1], right[i]), (right[i], left[i + 1], right[i + 1])]


def bubble(mesh, rng, x, z, radius, y=0.0):
    """A small uneven blot of foam."""
    sides = rng.randint(6, 9)
    ring = []
    for k in range(sides):
        a = k / sides * math.tau
        r = radius * rng.uniform(0.7, 1.15)
        ring.append(mesh.vertex((x + math.cos(a) * r, y, z + math.sin(a) * r), (0, 1, 0)))
    middle = mesh.vertex((x, y, z), (0, 1, 0))
    for k in range(sides):
        mesh.triangles.append((middle, ring[(k + 1) % sides], ring[k]))


def lace(mesh, rng, x, z, radius, y=0.0):
    """A ring of foam with a hole in it, like the net foam leaves on water."""
    sides = 11
    turn, squash = rng.uniform(0, 6), rng.uniform(0.6, 1)
    inner, outer = [], []
    for k in range(sides):
        a = turn + k / sides * math.tau
        wide = radius * rng.uniform(0.9, 1.12)
        thin = wide * rng.uniform(0.6, 0.86)
        inner.append(mesh.vertex((x + math.cos(a) * thin, y, z + math.sin(a) * thin * squash), (0, 1, 0)))
        outer.append(mesh.vertex((x + math.cos(a) * wide, y, z + math.sin(a) * wide * squash), (0, 1, 0)))
    for k in range(sides):
        j = (k + 1) % sides
        mesh.triangles += [(inner[k], outer[j], outer[k]), (inner[k], inner[j], outer[j])]


def shore_foam(name):
    """Twelve studs of foam along a shore (X), with the open water towards +Z."""
    rng = seeded(name)
    mesh = Mesh()
    phase = [rng.uniform(0, 6) for _ in range(4)]

    def edge(x):
        return 0.32 * math.sin(x * 0.9 + phase[0]) + 0.16 * math.sin(x * 2.3 + phase[1])

    for row, (away, wide, breaks) in enumerate(((0, 0.11, 0.1), (0.6, 0.05, 0.4), (1.3, 0.03, 0.6))):
        x = -6.2
        while x < 5.6:
            long = rng.uniform(1.6, 4.2)
            if rng.random() >= breaks:
                steps = max(4, int(long / 0.3))
                points, widths = [], []
                for i in range(steps + 1):
                    t = i / steps
                    px = x + long * t
                    points.append((px, away + edge(px + row * 2.1) * (1 + row * 0.3) + rng.uniform(-0.07, 0.07)))
                    widths.append(wide * math.sin(math.pi * t) ** 0.5 * rng.uniform(0.55, 1.35) + 0.004)
                film(mesh, points, widths, row * 0.004)
            x += long * rng.uniform(0.75, 1.0)
    for _ in range(60):
        x = rng.uniform(-5.8, 5.8)
        lace(mesh, rng, x, edge(x) + abs(rng.gauss(0.1, 0.6)), rng.uniform(0.06, 0.24), 0.012)
    for _ in range(110):
        x = rng.uniform(-6, 6)
        bubble(mesh, rng, x, edge(x) + abs(rng.gauss(0.2, 0.8)), rng.uniform(0.02, 0.07), 0.016)
    save(name, mesh)


def stream_foam(name):
    """Thin lines of foam drawn out by the current, which runs along Z."""
    rng = seeded(name)
    mesh = Mesh()
    for _ in range(9):
        x, z, long = rng.uniform(-1.1, 1.1), rng.uniform(-3.4, 1.4), rng.uniform(1.4, 4.2)
        bend, phase = rng.uniform(0.05, 0.2), rng.uniform(0, 6)
        points = [(x + bend * math.sin(phase + i * 0.55), z + long * i / 14) for i in range(15)]
        thick = rng.uniform(0.025, 0.075)
        film(mesh, points, [thick * math.sin(math.pi * (i + 0.2) / 14.4) ** 0.7 for i in range(15)])
    for _ in range(18):
        bubble(mesh, rng, rng.uniform(-1.2, 1.2), rng.uniform(-3, 3), rng.uniform(0.025, 0.08), 0.008)
    save(name, mesh)


def churn(name, radius):
    """The boiling foam where a waterfall lands. Thick in the middle, lace at the edge."""
    rng = seeded(name)
    mesh = Mesh()
    for k in range(210):
        a = k * GOLDEN
        r = radius * math.sqrt((k + 0.5) / 210) * rng.uniform(0.9, 1.1)
        t = r / radius
        x, z = math.cos(a) * r, math.sin(a) * r
        if rng.random() > t * 0.9:
            bubble(mesh, rng, x, z, radius * rng.uniform(0.05, 0.1) * (1.15 - 0.6 * t), rng.uniform(0, 0.05))
        else:
            lace(mesh, rng, x, z, radius * rng.uniform(0.04, 0.09), rng.uniform(0, 0.05))
    for _ in range(150):
        a, r = rng.uniform(0, 6.28), radius * rng.uniform(0.6, 1.08)
        bubble(mesh, rng, math.cos(a) * r, math.sin(a) * r, radius * rng.uniform(0.006, 0.02), 0.03)
    save(name, mesh)


def puddle(name, stretch):
    """Rainwater in a dip: a flat, winding outline about seven studs long, slightly
    lower at the edge so it runs into the ground."""
    rng = seeded(name)
    mesh = Mesh()
    waves = [(k, rng.uniform(0.1, 0.4) / k**0.6, rng.uniform(0, 6.28)) for k in range(2, 7)]
    corners = 40
    middle = mesh.vertex((0, 0.05, 0), (0, 1, 0))
    rings = []
    for share, height in ((0.86, 0.05), (1, 0.01)):
        ring = []
        for i in range(corners):
            a = 2 * math.pi * i / corners
            r = 2.6 * share * max(0.3, 1 + sum(size * math.sin(k * a + turn) for k, size, turn in waves))
            ring.append(mesh.vertex((math.cos(a) * r * stretch, height, math.sin(a) * r / stretch), (0, 1, 0)))
        rings.append(ring)
    for i in range(corners):
        j = (i + 1) % corners
        mesh.triangles.append((middle, rings[0][j], rings[0][i]))
        mesh.triangles.append((rings[0][i], rings[0][j], rings[1][j]))
        mesh.triangles.append((rings[0][i], rings[1][j], rings[1][i]))
    save(name, mesh)


def drift_leaf(name, size, halves):
    """A loose leaf, dry and curled up, with its stalk along -Z. The origin is in its
    middle. `halves` is half its width from the stalk to the tip."""
    rng = seeded(name)
    mesh = Mesh()
    last = len(halves) - 1
    rows = []
    for i, half in enumerate(halves):
        t = i / last
        bow = size * 0.34 * (t - 0.45) ** 2 * 2.4
        twist = (t - 0.5) * 0.5
        row = []
        for side in (-1, 0, 1):
            x = side * half * rng.uniform(0.9, 1.1)
            cup = abs(side) * half * 0.5
            point = (x, bow + cup + x * twist, (t - 0.5) * size)
            row.append((point, (-side * 0.5, 1, (0.45 - t) * 1.2)))
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for k in range(2):
            corners = [a[k], b[k], b[k + 1], a[k + 1]]
            mesh.leaf([c[0] for c in corners], [c[1] for c in corners])
    stalk = [(0, rows[0][1][0][1], -size / 2), (0, rows[0][1][0][1] - 0.02, -size / 2 - size * 0.25)]
    mesh.tube(stalk, [0.012, 0.009], 4)
    save(name, mesh)


def sandbag(name):
    """A full sack lying on its side, 2.4 long, sagging under its own weight, with
    a pinched seam at both ends. The origin is in the middle of its underside."""
    rng = seeded(name)
    points, faces = ball(2)
    waves = [(mul(anywhere(rng), rng.uniform(3, 8)), rng.uniform(0, 6)) for _ in range(6)]
    shaped = []
    for x, y, z in points:
        # Boxier than a ball, then squeezed flat towards the ends.
        square = lambda v: math.copysign(abs(v) ** 0.62, v)
        px, py, pz = square(x), square(y), square(z)
        pinch = 1 - 0.5 * max(0, abs(px) - 0.62) / 0.38
        fold = 1 + 0.035 * sum(math.sin(dot((x, y, z), w) + s) for w, s in waves)
        shaped.append((px * 1.12, 0.4 + py * 0.4 * pinch * fold * (0.92 if py < 0 else 1), pz * 0.66 * fold))
    totals = [(0, 0, 0)] * len(shaped)
    for a, b, c in faces:
        normal = cross(sub(shaped[b], shaped[a]), sub(shaped[c], shaped[a]))
        for v in (a, b, c):
            totals[v] = add(totals[v], normal)
    mesh = Mesh()
    for p, n in zip(shaped, totals):
        mesh.vertex(p, n)
    mesh.triangles += faces
    for side in (-1, 1):
        path = [(side * (1.12 + rng.uniform(0, 0.05)), 0.4 + rng.uniform(-0.05, 0.05), z / 5 * 0.6) for z in range(-5, 6)]
        mesh.tube(path, [0.055] * len(path), 5)
    save(name, mesh)


def board(name):
    """A rough board, 6 long, with torn ends and nails. It lies along X against a
    wall behind it (+Z)."""
    rng = seeded(name)
    mesh = Mesh()
    steps = 12
    rows = []
    for i in range(steps + 1):
        x = (i / steps - 0.5) * 6
        low, high = -0.42 + rng.uniform(-0.03, 0.03), 0.42 + rng.uniform(-0.03, 0.03)
        rows.append((x, low, high))
    first = [-3 + rng.uniform(-0.16, 0.16) for _ in range(4)]
    last = [3 + rng.uniform(-0.16, 0.16) for _ in range(4)]
    grid = []
    for i, (x, low, high) in enumerate(rows):
        column = []
        for k in range(4):
            px = first[k] if i == 0 else last[k] if i == steps else x
            column.append((px, low + (high - low) * k / 3, -0.09 + (0.02 if k in (0, 3) else 0) + rng.uniform(-0.008, 0.008)))
        grid.append(column)
    back = lambda p: (p[0], p[1], 0.09)
    for a, b in zip(grid, grid[1:]):
        for k in range(3):
            mesh.flat(a[k], a[k + 1], b[k + 1], b[k])
        mesh.flat(back(a[0]), back(b[0]), back(b[3]), back(a[3]))
        mesh.flat(a[3], back(a[3]), back(b[3]), b[3])
        mesh.flat(back(a[0]), a[0], b[0], back(b[0]))
    for column, turn in ((grid[0], 1), (grid[-1], -1)):
        for k in range(3):
            face = [column[k], back(column[k]), back(column[k + 1]), column[k + 1]]
            mesh.flat(*(face if turn > 0 else face[::-1]))
    for side in (-1, 1):
        for up in (-0.2, 0.2):
            x, y = side * 2.55 + rng.uniform(-0.08, 0.08), up + rng.uniform(-0.05, 0.05)
            mesh.tube([(x, y, -0.08), (x, y, -0.13)], [0.06, 0.06], 6)
    save(name, mesh)


def waterfall(name, strands, wide, thin, drop):
    """Water going over an edge, 40 high and 20 wide. It pours towards -Z, and the
    origin is at the foot. Every strand has its own path, so the curtain is ragged."""
    rng = seeded(name)
    mesh = Mesh()
    for k in range(strands):
        x = ((k + 0.5) / strands - 0.5) * 19 + rng.uniform(-0.7, 0.7)
        half = rng.uniform(*wide)
        throw = rng.uniform(2.2, 4.2)
        start = 0 if rng.random() < 0.55 else rng.uniform(0.04, 0.6)
        end = 1 if rng.random() < drop else rng.uniform(0.5, 0.95)
        drift, phase = rng.uniform(-1.3, 1.3), rng.uniform(0, 6)
        sway, waves = rng.uniform(0.1, 0.45), rng.uniform(4, 13)
        steps = 26
        rows = []
        for i in range(steps + 1):
            t = start + (end - start) * i / steps
            # Slides over the edge, then falls faster and faster.
            z = 2.5 - throw * min(1, (t * 7) ** 0.6) - t * 1.4
            y = 40 * (1 - t) - (0.5 if t > 0 else 0) * min(1, t * 12)
            cx = x + drift * t + sway * math.sin(phase + t * waves) + 0.1 * math.sin(phase * 3 + t * 31)
            size = half * (1 + 0.5 * t) * rng.uniform(0.6, 1.3)
            if start > 0:
                size *= min(1, i / 4)
            if end < 1:
                size *= min(1, (steps - i) / 6)
            size = max(size, thin)
            row = []
            for side in (-1, -0.45, 0.45, 1):
                bulge = -0.28 * half * (1 - side * side)
                normal = (side * 0.7, 0.25 + 0.6 * max(0, 1 - t * 7), -1)
                row.append(mesh.vertex((cx + side * size, max(y, 0), z + bulge), normal))
            rows.append(row)
        for a, b in zip(rows, rows[1:]):
            for j in range(3):
                mesh.triangles += [(a[j], a[j + 1], b[j + 1]), (a[j], b[j + 1], b[j])]
    save(name, mesh)


# --- The list -----------------------------------------------------------------------------


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for k in range(1, 4):
        leafy(f"Oak{k}", OAK)
    for k in range(1, 3):
        leafy(f"Birch{k}", BIRCH)
    pine("Pine1", 26, 13, 19)
    pine("Pine2", 26, 11, 21)
    pine("Pine3", 26, 15, 18)
    bush("Bush1", 420)
    bush("Bush2", 420)
    fern("Fern1", 9)
    fern("Fern2", 11)
    grass("Grass1", 58, 1.5, 0.85, 0.034)
    grass("Grass2", 76, 1.0, 1.2, 0.034)
    grass("Grass3", 50, 2.4, 0.7, 0.032)
    flowers("Daisy", 7, 1.1, 9, 0.34, 1.3)
    flowers("Poppy", 6, 1.2, 5, 0.4, 1.7)
    rock("Rock1", (6, 4.6, 5), 9, 0.05, 4, 0.07, "RockMoss1")
    rock("Rock2", (7, 3.4, 5.4), 11, 0.05, 4, 0.06, "RockMoss2")
    rock("Rock3", (4.6, 6, 4.4), 10, 0.06, 4, 0.045, "RockMoss3")
    rock("Rock4", (8, 5, 6.4), 14, 0.045, 4, 0.06, "RockMoss4")
    # The same rocks without ledges: freshly broken ones around craters, and obsidian.
    rock("Block1", (6, 4.6, 5), 9, 0.05, seed="Rock1")
    rock("Block2", (7, 3.4, 5.4), 11, 0.05, seed="Rock2")
    rock("Block3", (4.6, 6, 4.4), 10, 0.06, seed="Rock3")
    rock("Block4", (8, 5, 6.4), 14, 0.045, seed="Rock4")
    rock("Stone1", (1.3, 0.8, 1), 6, 0.05, 1)
    rock("Stone2", (1, 0.7, 1.2), 7, 0.05, 1)
    paving("Paving1", 9, 3.4)
    paving("Paving2", 8, 3.4)
    for k in range(1, 4):
        hoodoo(f"Hoodoo{k}", 3 + k)
        cactus(f"Cactus{k}", k - 1 if k < 3 else 3)
    dead_tree("DeadTree1")
    dead_tree("DeadTree2")
    log("Log1", 11, 1.0)
    log("Log2", 9, 0.8)
    stump("Stump")
    for k in range(1, 3):
        mushrooms(f"Mushrooms{k}", 4 + k)
        reeds(f"Reeds{k}")
        lily(f"Lily{k}")
    crystals("Crystal1", 7)
    crystals("Crystal2", 5)
    lamp_post("Lamp")
    fence("Fence")
    for k in range(1, 4):
        shore_foam(f"FoamShore{k}")
        stream_foam(f"FoamStream{k}")
    churn("FoamChurn", 10)
    for k in range(1, 4):
        puddle(f"Puddle{k}", 1.05 + 0.12 * k)
    for k in range(1, 3):
        twigs(f"Twigs{k}", 1 + k)
        litter(f"Litter{k}", 72, 2.6)
        clover(f"Clover{k}", 46, 1.7)
    rowboat("Boat")
    far_pine("FarPine1", 26, 11)
    far_pine("FarPine2", 26, 9)
    drift_leaf("DriftLeaf1", 0.56, [0.03, 0.12, 0.1, 0.2, 0.15, 0.21, 0.13, 0.12, 0.05, 0])
    drift_leaf("DriftLeaf2", 0.5, [0.02, 0.09, 0.13, 0.15, 0.15, 0.13, 0.1, 0.06, 0.03, 0])
    drift_leaf("DriftPetal", 0.3, [0.02, 0.05, 0.08, 0.11, 0.12, 0.12, 0.11, 0.08, 0.05, 0.01])
    for k in range(1, 3):
        sandbag(f"Sandbag{k}")
        board(f"Board{k}")
    waterfall("FallBack", 9, (1.3, 2.0), 0.02, 0.95)
    waterfall("FallFront", 52, (0.04, 0.32), 0.01, 0.5)
    bird_body("Songbird", FLYING, 0.2, 0.75, False)
    bird_body("SongbirdSit", SITTING, 0.2, 0.85, True)
    bird_wing("SongbirdLeft", -1, 1.75, 0.75, 0)
    bird_wing("SongbirdRight", 1, 1.75, 0.75, 0)
    bird_body("Hawk", FLYING, 0.26, 0.85, False)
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


if __name__ == "__main__":  # make-planet-kit.py borrows the helpers above
    main()
