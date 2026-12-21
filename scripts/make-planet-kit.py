"""Makes the planet kit: crystals, rocks, plants and the lander of Vesper, the
first planet. One GLB per piece in meshes/planet, plus
src/server/World/PlanetPieces.luau with the size of every piece.

    python scripts/make-planet-kit.py

Plain Python, nothing to install. It borrows its helpers from
make-nature-kit.py. All numbers are studs. Y is up, the origin is where the piece
meets the ground, and the lander's ramp points to -Z. A piece is one mesh with no
texture: the game gives it a Roblox material and color.
"""

import importlib.util
import math
from pathlib import Path

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("nature_kit", HERE / "make-nature-kit.py")
kit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(kit)

REPO = HERE.parent
kit.OUT = REPO / "meshes" / "planet"
SIZES = REPO / "src" / "server" / "World" / "PlanetPieces.luau"
TAU = math.tau

Mesh, add, sub, mul, unit, frame = kit.Mesh, kit.add, kit.sub, kit.mul, kit.unit, kit.frame
save, seeded, lathe, anywhere = kit.save, kit.seeded, kit.lathe, kit.anywhere


def ring_point(angle, radius, y=0.0):
    return (math.cos(angle) * radius, y, math.sin(angle) * radius)


def box(mesh, low, high):
    """A plain box between two corners."""
    x0, y0, z0 = low
    x1, y1, z1 = high
    mesh.flat((x0, y1, z0), (x0, y1, z1), (x1, y1, z1), (x1, y1, z0))
    mesh.flat((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1))
    mesh.flat((x0, y0, z0), (x0, y1, z0), (x1, y1, z0), (x1, y0, z0))
    mesh.flat((x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1))
    mesh.flat((x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0))
    mesh.flat((x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1))


def beam(mesh, a, b, wide, tall):
    """A square bar from a to b."""
    along = unit(sub(b, a))
    side, up = frame(along)

    def corner(at, s, t):
        return add(add(at, side, s * wide / 2), up, t * tall / 2)

    around = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    near = [corner(a, *c) for c in around]
    far = [corner(b, *c) for c in around]
    for k in range(4):
        j = (k + 1) % 4
        mesh.flat(near[k], near[j], far[j], far[k])
    mesh.flat(*near[::-1])
    mesh.flat(*far)


def rod(mesh, a, b, radius, sides=8):
    """A round bar with flat ends."""
    mesh.tube([a, b], [radius, radius], sides)
    side, other = frame(unit(sub(a, b)))
    rim = [add(add(a, side, radius * math.cos(k / sides * TAU)), other, radius * math.sin(k / sides * TAU)) for k in range(sides)]
    mesh.leaf(rim, unit(sub(a, b)))


def bolts(mesh, count, radius, y, size, turn=0.0):
    for k in range(count):
        at = ring_point(turn + k / count * TAU, radius, y)
        out = ring_point(turn + k / count * TAU, 1)
        mesh.tube([at, add(at, out, size * 0.7)], [size, size * 0.8], 6)


# --- Crystals ---------------------------------------------------------------------


def shard(mesh, rng, start, along, size, radius):
    """A long six-sided crystal: uneven sides, a stepped shoulder and a chisel tip."""
    side, other = frame(along)
    turn = rng.uniform(0, TAU)
    reach = [rng.uniform(0.82, 1.12) for _ in range(6)]
    rim = [add(mul(side, math.cos(turn + i / 6 * TAU) * reach[i]), other, math.sin(turn + i / 6 * TAU) * reach[i]) for i in range(6)]
    waist = add(start, along, size * rng.uniform(0.3, 0.45))
    neck = add(start, along, size * rng.uniform(0.7, 0.8))
    tip = add(add(start, along, size), side, radius * rng.uniform(-0.4, 0.4))
    lift = [rng.uniform(-0.05, 0.05) * size for _ in range(6)]
    for i in range(6):
        j = (i + 1) % 6
        a, b = add(start, rim[i], radius * 0.72), add(start, rim[j], radius * 0.72)
        c, d = add(waist, rim[i], radius), add(waist, rim[j], radius)
        e = add(add(neck, rim[i], radius * 0.9), along, lift[i])
        f = add(add(neck, rim[j], radius * 0.9), along, lift[j])
        mesh.flat(a, c, d, b)
        mesh.flat(c, e, f, d)
        mesh.flat(e, tip, f)


def rubble(mesh, rng, count, near, far, small, big):
    """Chips of rock lying around the foot of something."""
    points, faces = kit.ball(1)
    for k in range(count):
        size = rng.uniform(small, big)
        at = ring_point(k * kit.GOLDEN, rng.uniform(near, far), size * 0.2)
        stretch = (rng.uniform(0.8, 1.3), rng.uniform(0.5, 0.9), rng.uniform(0.8, 1.3))
        rough = [1 + rng.uniform(-0.2, 0.12) for _ in points]
        shaped = [tuple(at[i] + p[i] * rough[n] * size * stretch[i] for i in range(3)) for n, p in enumerate(points)]
        for a, b, c in faces:
            mesh.flat(shaped[a], shaped[b], shaped[c])


def crystal_cluster(name, count, height, lean):
    """A tall crystal with smaller ones around it, breaking out of a mound of rock."""
    rng = seeded(name)
    glow, base = Mesh(), Mesh()
    for k in range(count):
        a = k * kit.GOLDEN + rng.uniform(-0.3, 0.3)
        t = k / count
        along = unit((math.cos(a) * lean * (0.15 + t), 1, math.sin(a) * lean * (0.15 + t)))
        size = height * (1 - 0.72 * t) * rng.uniform(0.85, 1.1)
        shard(glow, rng, ring_point(a, height * 0.16 * math.sqrt(t), -0.4), along, size, size * rng.uniform(0.07, 0.095) + 0.12)
    waves = [(rng.randint(2, 7), rng.uniform(0, 6)) for _ in range(4)]
    wide = height * 0.27
    rows = [(-0.8, 1.25), (0.0, 1.12), (0.05 * height, 0.86), (0.085 * height, 0.55), (0.1 * height, 0.2)]
    lathe(base, [(y, 0, 0) for y, _ in rows], 22,
          lambda a, r: wide * rows[r][1] * (1 + 0.07 * sum(math.sin(a * n + s + r) for n, s in waves)))  # fmt: skip
    rubble(base, rng, 9, wide * 0.95, wide * 1.6, 0.25, 0.75)
    save(name, glow)
    save(name + "Base", base)


# --- Rocks ------------------------------------------------------------------------


def spire(name, height, wide, bend):
    """A tall, wind-cut needle of rock: ribs up its sides and ledges across them."""
    rng = seeded(name)
    count, sides = 40, 26
    ribs = [(rng.randint(3, 9), rng.uniform(0, 6), rng.uniform(-0.12, 0.12)) for _ in range(5)]
    turn = rng.uniform(0, TAU)
    ledge = [rng.uniform(-0.05, 0.05) for _ in range(count)]
    rings, widths = [], []
    for i in range(count):
        t = i / (count - 1)
        shift = bend * t * t + math.sin(t * 7) * wide * 0.05
        rings.append((-1.5 + t * height, math.cos(turn) * shift, math.sin(turn) * shift))
        step = (int(t * 5 + 0.4) / 5 * 0.45 + t * 0.55) ** 0.9  # worn into steps
        widths.append(wide * ((1 - step) * 0.86 + 0.13 + 0.35 * max(0, 0.1 - t) / 0.1) * (1 + ledge[i]))
    mesh = Mesh()
    lathe(mesh, rings, sides, lambda a, r: widths[r] * (1 + 0.075 * sum(math.sin(a * n + s + r * f) for n, s, f in ribs)))
    rubble(mesh, rng, 10, wide * 1.0, wide * 1.5, 0.4, 1.3)
    save(name, mesh)


def arch(name, span, rise, thick):
    """A stone arch that crosses along X, thinner in the middle."""
    rng = seeded(name)
    mesh, steps, sides = Mesh(), 34, 18
    waves = [(rng.randint(2, 6), rng.uniform(0, 6), rng.uniform(-0.5, 0.5)) for _ in range(5)]
    grid = []
    for i in range(steps + 1):
        a = -0.12 + (math.pi + 0.24) * i / steps
        middle = (math.cos(a) * span / 2, math.sin(a) * rise - 1, math.sin(i * 0.4) * thick * 0.2)
        out = unit((math.cos(a) / span, math.sin(a) / rise, 0))
        size = thick * (0.5 + 0.55 * abs(math.cos(a)) ** 1.5)
        ring = []
        for k in range(sides):
            b = k / sides * TAU
            bump = size * (1 + 0.08 * sum(math.sin(b * n + s + i * f) for n, s, f in waves) + (0.05 if i % 5 == 0 else 0))
            ring.append(add(add(middle, out, math.cos(b) * bump), (0, 0, 1), math.sin(b) * bump))
        grid.append(ring)
    ids = []
    for i, ring in enumerate(grid):
        row = []
        for k in range(sides):
            along = sub(grid[min(i + 1, steps)][k], grid[max(i - 1, 0)][k])
            over = sub(ring[(k + 1) % sides], ring[k - 1])
            row.append(mesh.vertex(ring[k], kit.cross(along, over)))
        ids.append(row)
    for a, b in zip(ids, ids[1:]):
        for k in range(sides):
            j = (k + 1) % sides
            mesh.triangles += [(a[k], b[j], a[j]), (a[k], b[k], b[j])]
    save(name, mesh)


def float_rock(name, size):
    """A chunk torn out of the ground: flat on top, ragged roots below."""
    rng = seeded(name)
    mesh = Mesh()
    waves = [(rng.randint(2, 6), rng.uniform(0, 6)) for _ in range(5)]
    rows = [(-1.25, 0.03), (-1.0, 0.16), (-0.8, 0.25), (-0.62, 0.42), (-0.42, 0.56), (-0.25, 0.8), (-0.1, 0.95), (0.0, 1.0), (0.06, 0.93), (0.09, 0.7)]
    rough = [rng.uniform(0.92, 1.08) for _ in rows]
    lathe(mesh, [(y * size, rng.uniform(-0.05, 0.05) * size, 0) for y, _ in rows], 20,
          lambda a, r: size * rows[r][1] * rough[r] * (1 + 0.08 * sum(math.sin(a * n + s + r * 0.7) for n, s in waves)))  # fmt: skip
    save(name, mesh)


# --- Plants -----------------------------------------------------------------------


def bulbs(name, count):
    """Bent stalks with a hanging, glowing pod on each."""
    rng = seeded(name)
    stalks, pods = Mesh(), Mesh()
    for k in range(count):
        a = k * kit.GOLDEN + rng.uniform(-0.3, 0.3)
        out = ring_point(a, 1)
        tall = rng.uniform(2.6, 5.4) * (1 - 0.35 * k / count)
        reach = rng.uniform(0.9, 2.0)
        path = [add((0, -0.3, 0), out, 0.15)]
        for t in (0.25, 0.5, 0.75, 0.92, 1.0):
            path.append((out[0] * reach * t * t, tall * math.sin(t * 1.9) / math.sin(1.57), out[2] * reach * t * t))
        stalks.tube(path, [0.17, 0.14, 0.11, 0.09, 0.07, 0.05], 6)
        size = rng.uniform(0.34, 0.56)
        tip = path[-1]
        rows = [(-1.5, 0.05), (-1.2, 0.5), (-0.6, 0.95), (0.0, 1.0), (0.5, 0.7), (0.8, 0.2)]
        rings = [(tip[1] - size * 0.8 + y * size, tip[0], tip[2]) for y, _ in rows]
        lathe(pods, rings, 10, lambda b, r: size * rows[r][1])
        for j in range(5):  # little leaves that hold the pod
            b = j / 5 * TAU
            side = ring_point(b, 1)
            root = add(tip, (0, 1, 0), 0.05)
            stalks.leaf([root, add(add(root, side, size * 0.8), ring_point(b + 1.2, 1), 0.12), add(add(root, side, size * 1.25), (0, 1, 0), -size * 0.8),
                         add(add(root, side, size * 0.8), ring_point(b - 1.2, 1), 0.12)], add(side, (0, 1, 0)))  # fmt: skip
    for k in range(7):  # low leaves around the foot
        a = k / 7 * TAU
        side, across = ring_point(a, 1), ring_point(a + math.pi / 2, 1)
        long = rng.uniform(1.0, 1.7)
        stalks.leaf([(0, 0, 0), add(add((0, 0.5, 0), side, long * 0.5), across, 0.28), add((0, 0.25, 0), side, long),
                     add(add((0, 0.5, 0), side, long * 0.5), across, -0.28)], (side[0] * 0.3, 1, side[2] * 0.3))  # fmt: skip
    save(name + "Stalk", stalks)
    save(name + "Glow", pods)


def bead(mesh, at, radius):
    """A small round thing for where kit.blob would be a waste: 16 triangles."""
    rings = [[add(at, (math.cos(k / 4 * TAU + r * 0.4) * 0.8, y, math.sin(k / 4 * TAU + r * 0.4) * 0.8), radius) for k in range(4)] for r, y in ((0, -0.5), (1, 0.5))]
    ids = [[mesh.vertex(p, unit(sub(p, at))) for p in ring] for ring in rings]
    low, high = (mesh.vertex(add(at, (0, y, 0), radius), (0, y, 0)) for y in (-1, 1))
    for k in range(4):
        j = (k + 1) % 4
        a, b, c, d = ids[0][k], ids[0][j], ids[1][j], ids[1][k]
        mesh.triangles += [(b, a, d), (b, d, c), (low, a, b), (high, c, d)]


def coral(name, fans):
    """Branching fans like sea coral, with a glowing bead on every end."""
    rng = seeded(name)
    body, beads = Mesh(), Mesh()

    def branch(start, along, plane, size, radius, depth):
        end = add(start, along, size)
        body.tube([start, add(add(start, along, size * 0.5), plane, size * 0.05), end], [radius, radius * 0.85, radius * 0.7], 5)
        if depth == 0:
            bead(beads, end, radius * 2)
            return
        for tilt in (-0.5, 0.12, 0.62) if depth > 1 else (-0.4, 0.4):
            angle = tilt * rng.uniform(0.75, 1.2)
            side = unit(kit.cross(plane, along))
            way = unit(add(mul(along, math.cos(angle)), side, math.sin(angle)))
            branch(end, way, plane, size * rng.uniform(0.62, 0.8), radius * 0.68, depth - 1)

    for k in range(fans):
        a = k / fans * TAU + rng.uniform(-0.3, 0.3)
        lean = unit((math.cos(a) * 0.35, 1, math.sin(a) * 0.35))
        plane = unit(kit.cross(lean, (math.sin(a), 0.1, -math.cos(a))))
        branch(ring_point(a, 0.4, -0.3), lean, plane, rng.uniform(1.0, 1.5), 0.2, 3)
    save(name + "Stalk", body)
    save(name + "Glow", beads)


def tufts(name, blades):
    """Thin curled tendrils, the closest thing Vesper has to grass."""
    rng = seeded(name)
    mesh = Mesh()
    for k in range(blades):
        a = k * kit.GOLDEN
        root = ring_point(a, 1.6 * math.sqrt(k / blades), -0.15)
        way = ring_point(a + rng.uniform(-0.6, 0.6), 1)
        tall, reach, wide = rng.uniform(0.8, 2.0), rng.uniform(0.3, 1.0), rng.uniform(0.03, 0.06)
        across = (way[2], 0, -way[0])
        left, right = [], []
        for t in (0, 0.35, 0.65, 0.9):
            at = add(add(root, (0, 1, 0), tall * math.sin(t * 2.0)), way, reach * t * t)
            left.append(add(at, across, wide * (1 - t * 0.8)))
            right.append(add(at, across, -wide * (1 - t * 0.8)))
        tip = add(add(root, (0, 1, 0), tall * math.sin(2.1)), way, reach * 1.15)
        mesh.leaf(left + [tip] + right[::-1], add((0, 1, 0), way, 0.4))
    save(name, mesh)


def vent(name):
    """A small cone that lets out gas, with crusted rings around its mouth."""
    rng = seeded(name)
    mesh = Mesh()
    waves = [(rng.randint(2, 6), rng.uniform(0, 6)) for _ in range(4)]
    rows = [(-0.8, 4.6), (0.0, 4.1), (0.5, 3.1), (0.7, 2.9), (1.3, 2.1), (1.5, 1.95), (2.2, 1.45), (2.5, 1.35), (2.6, 1.1), (2.3, 0.85), (1.2, 0.7)]
    lathe(mesh, [(y, 0, 0) for y, _ in rows], 22,
          lambda a, r: rows[r][1] * (1 + 0.05 * sum(math.sin(a * n + s + r * 0.5) for n, s in waves)))  # fmt: skip
    rubble(mesh, rng, 8, 3.6, 5.2, 0.2, 0.6)
    save(name, mesh)


# --- The lander -------------------------------------------------------------------


def lander():
    """A small ship on four legs, 13 studs tall. Hull, dark trim, legs, windows and
    glowing strips are separate pieces."""
    hull, trim, legs, glass, glow = Mesh(), Mesh(), Mesh(), Mesh(), Mesh()
    rows = [(3.6, 2.2), (3.9, 3.4), (4.3, 4.3), (4.9, 4.7), (6.9, 4.7), (7.05, 4.62), (7.15, 4.62), (7.3, 4.7), (8.6, 4.45),
            (9.9, 3.7), (11.0, 2.7), (11.7, 1.7), (12.0, 0.9)]  # fmt: skip
    lathe(hull, [(y, 0, 0) for y, _ in rows], 32, lambda a, r: rows[r][1])
    for y, wide, tall in ((4.75, 4.82, 0.3), (7.1, 4.8, 0.2), (8.75, 4.5, 0.22)):  # bands around the hull
        lathe(trim, [(y - tall, 0, 0), (y - tall, 0, 0), (y, 0, 0), (y + tall, 0, 0), (y + tall, 0, 0)], 32,
              lambda a, r, w=wide: (w - 0.35, w, w + 0.08, w, w - 0.35)[r])  # fmt: skip
        bolts(trim, 24, wide + 0.02, y, 0.09)
    bell = [(3.7, 1.1), (3.3, 1.2), (2.7, 1.6), (2.0, 2.1), (1.7, 2.2)]
    lathe(trim, [(y, 0, 0) for y, _ in bell[::-1]], 20, lambda a, r: bell[::-1][r][1])
    lathe(trim, [(12.0, 0, 0), (12.3, 0, 0), (12.5, 0, 0)], 12, lambda a, r: (0.95, 0.8, 0.3)[r])
    rod(trim, (0, 12.4, 0), (0, 14.6, 0), 0.07, 6)
    kit.blob(glow, (0, 14.7, 0), 0.24)
    for k in range(3):  # windows: front, left and right
        a = -math.pi / 2 + (k - 1) * 1.15
        out = ring_point(a, 1)
        for half in (-1, 1):  # two panes with a bar between them
            near, far = a + half * 0.03, a + half * 0.37
            quad = [ring_point(near, 4.51, 9.0), ring_point(far, 4.43, 9.15), ring_point(far, 3.81, 10.0), ring_point(near, 3.75, 10.1)]
            glass.leaf(quad, add(out, (0, 1, 0), 0.5))
            for p, q in zip(quad, quad[1:] + quad[:1]):
                beam(trim, p, q, 0.12, 0.2)
        beam(trim, add(mul(out, 4.5), (0, 1, 0), 8.95), add(mul(out, 3.7), (0, 1, 0), 10.2), 0.16, 0.24)
    for k in range(4):  # legs with a shock tube and a round foot
        a = math.pi / 4 + k / 4 * TAU
        hip, knee, foot = ring_point(a, 4.3, 5.4), ring_point(a, 7.4, 2.6), ring_point(a, 8.3, 0.45)
        rod(legs, hip, knee, 0.34, 10)
        rod(legs, knee, foot, 0.24, 10)
        for side in (-0.45, 0.45):
            rod(legs, ring_point(a + side * 0.7, 4.0, 4.3), knee, 0.15, 7)
        kit.blob(legs, knee, 0.5)
        pad_rows = [(0.0, 1.15), (0.18, 1.3), (0.36, 1.2), (0.55, 0.5)]
        lathe(legs, [(y, foot[0], foot[2]) for y, _ in pad_rows], 16, lambda b, r: pad_rows[r][1])
        # Fuel tanks between the legs.
        b = a + math.pi / 4
        if k != 2:
            at = ring_point(b, 4.75)
            tank = [(4.6, 0.1), (4.7, 0.6), (5.0, 0.95), (6.6, 0.95), (6.9, 0.6), (7.0, 0.1)]
            lathe(trim, [(y, at[0], at[2]) for y, _ in tank], 14, lambda c, r: tank[r][1])
        strip = ring_point(a, 4.75)
        across = ring_point(a + math.pi / 2, 1)
        glow.leaf([add(add(strip, across, s * 0.7), (0, 1, 0), y) for s, y in ((-1, 5.6), (1, 5.6), (1, 5.95), (-1, 5.95))], ring_point(a, 1))
    # The door faces -Z, with a ramp down to the ground.
    door = [(-1.3, 4.6), (1.3, 4.6), (1.3, 7.0), (0.8, 7.7), (-0.8, 7.7), (-1.3, 7.0)]
    glow.leaf([(x, y, -4.86) for x, y in door], (0, 0, -1))
    for (x0, y0), (x1, y1) in zip(door, door[1:] + door[:1]):
        beam(trim, (x0, y0, -4.9), (x1, y1, -4.9), 0.3, 0.45)
    for side in (-1, 1):
        beam(legs, (side * 1.35, 4.55, -4.8), (side * 1.35, 0.15, -11.0), 0.25, 0.4)
    beam(legs, (0, 4.45, -4.8), (0, 0.08, -11.0), 2.6, 0.12)
    for k in range(9):
        t = (k + 0.7) / 9.6
        y, z = 4.45 - 4.37 * t, -4.8 - 6.2 * t
        beam(trim, (-1.2, y + 0.12, z), (1.2, y + 0.12, z), 0.16, 0.14)
    for name, mesh in (("Hull", hull), ("Trim", trim), ("Legs", legs), ("Glass", glass), ("Glow", glow)):
        save("Lander" + name, mesh)


def cargo():
    """The cargo pad: a metal ring with claws, an antenna mast and a crate."""
    ring, mast = Mesh(), Mesh()
    rows = [(-0.6, 9.4), (0.15, 9.2), (0.75, 8.6), (0.95, 8.1), (0.95, 7.2), (0.5, 7.1), (0.1, 7.1)]
    lathe(ring, [(y, 0, 0) for y, _ in rows], 40, lambda a, r: rows[r][1])
    ring.triangles = [t for t in ring.triangles if not all(abs(ring.points[i][1] - 0.1) < 0.03 for i in t)]  # leave the middle open
    for k in range(8):
        a = (k + 0.5) / 8 * TAU
        beam(ring, ring_point(a, 7.4, 1.0), ring_point(a, 9.6, 0.3), 1.1, 0.5)
        bolts_at = ring_point(a, 8.0, 1.2)
        ring.tube([bolts_at, add(bolts_at, (0, 1, 0), 0.22)], [0.2, 0.16], 6)
    beam(mast, (0, 0, 0), (0, 9.4, 1.6), 0.9, 0.9)
    beam(mast, (0, 9.2, 1.6), (0, 12.2, -1.4), 0.6, 0.6)
    beam(mast, (0, 4.5, 0.9), (0, 0, 3.2), 0.45, 0.45)
    lathe(mast, [(-0.3, 0, 0.6), (0.4, 0, 0.6), (0.7, 0, 0.6)], 12, lambda a, r: (2.0, 1.8, 1.2)[r])
    for y in (2.2, 4.4, 6.6):
        z = 1.6 * y / 9.4
        box(mast, (-0.62, y - 0.18, z - 0.62), (0.62, y + 0.18, z + 0.62))
    save("CargoRing", ring)
    save("CargoMast", mast)

    crate, straps = Mesh(), Mesh()
    box(crate, (-1.7, 0.15, -1.7), (1.7, 3.3, 1.7))
    for x in (-1, 1):
        for z in (-1, 1):
            box(straps, (x * 1.62 - 0.22, 0, z * 1.62 - 0.22), (x * 1.62 + 0.22, 3.45, z * 1.62 + 0.22))
    for y in (0.12, 3.33):
        for s in (-1, 1):
            box(straps, (-1.6, y - 0.14, s * 1.66 - 0.16), (1.6, y + 0.14, s * 1.66 + 0.16))
            box(straps, (s * 1.66 - 0.16, y - 0.14, -1.6), (s * 1.66 + 0.16, y + 0.14, 1.6))
    for s in (-1, 1):
        beam(straps, (-1.4, 0.4, s * 1.74), (1.4, 3.05, s * 1.74), 0.22, 0.12)
        beam(straps, (s * 1.74, 0.4, -1.4), (s * 1.74, 3.05, 1.4), 0.12, 0.22)
    save("CrateBox", crate)
    save("CrateFrame", straps)


def platform():
    """The landing platform: eight-sided, with a sunken edge, feet and steps on all
    four sides. 17 studs from the middle to a side."""
    deck, edge = Mesh(), Mesh()
    turn = TAU / 16

    def corners(radius, y):
        return [ring_point(turn + k / 8 * TAU, radius / math.cos(turn), y) for k in range(8)]

    top, lip = corners(16.2, 1.3), corners(16.2, 1.0)
    for k in range(8):
        j = (k + 1) % 8
        deck.flat((0, 1.3, 0), top[j], top[k])
        deck.flat(top[k], top[j], lip[j], lip[k])
    outer, brow, low = corners(17.4, 1.5), corners(16.3, 1.5), corners(18.2, -1.2)
    inner = corners(16.3, 1.0)
    for k in range(8):
        j = (k + 1) % 8
        edge.flat(brow[k], brow[j], outer[j], outer[k])
        edge.flat(outer[k], outer[j], low[j], low[k])
        edge.flat(inner[k], inner[j], brow[j], brow[k])
    for k in range(4):
        a = k / 4 * TAU
        out, across = ring_point(a, 1), ring_point(a + math.pi / 2, 1)
        for step in range(3):
            near, y = 17.2 + step * 1.3, 1.1 - step * 0.45
            beam(edge, add(add((0, y - 0.15, 0), out, near + 0.6), across, -4), add(add((0, y - 0.15, 0), out, near + 0.6), across, 4), 1.4, 0.4)
    for k in range(8):
        a = turn + k / 8 * TAU
        at = ring_point(a, 18.2)
        rod(edge, (at[0], -1.5, at[2]), (at[0], 2.2, at[2]), 0.45, 10)
    save("PadDeck", deck)
    save("PadEdge", edge)


# --- Landmarks --------------------------------------------------------------------


def heart():
    """The Heart: a crystal 120 studs tall that everyone on Vesper can see, a ring of
    tilted ones around it, and the broken rock it came up through."""
    rng = seeded("Heart")
    core, ring, base = Mesh(), Mesh(), Mesh()
    shard(core, rng, (0, -4, 0), unit((0.05, 1, 0.03)), 124, 11.5)
    for k in range(6):  # crystals grown together with it
        a = k / 6 * TAU + rng.uniform(-0.3, 0.3)
        size = rng.uniform(46, 84)
        shard(core, rng, ring_point(a, 8, -4), unit((math.cos(a) * 0.17, 1, math.sin(a) * 0.17)), size, size * 0.082)
    for k in range(13):
        a = k / 13 * TAU + rng.uniform(-0.15, 0.15)
        size = rng.uniform(18, 44)
        lean = rng.uniform(0.45, 1.0)
        shard(ring, rng, ring_point(a, rng.uniform(16, 22), -4), unit((math.cos(a) * lean, 1, math.sin(a) * lean)), size, size * 0.09)
    waves = [(rng.randint(3, 11), rng.uniform(0, 6)) for _ in range(6)]
    rows = [(-5, 38), (-1, 34), (2, 30), (3.4, 27.5), (3.8, 25), (6.5, 23.5), (7.2, 20), (9.5, 18), (10, 13), (8.5, 8)]
    lathe(base, [(y, 0, 0) for y, _ in rows], 44, lambda a, r: rows[r][1] * (1 + 0.035 * sum(math.sin(a * n + s + r * 0.6) for n, s in waves)))
    rubble(base, rng, 46, 28, 44, 0.8, 3.4)
    save("HeartCore", core)
    save("HeartRing", ring)
    save("HeartBase", base)


def lantern_tree(name, height, wide, lean):
    """A giant glowing mushroom: a ribbed trunk with frills, a cap, and light
    underneath and in spots on top."""
    rng = seeded(name)
    trunk, cap, glow = Mesh(), Mesh(), Mesh()
    turn = rng.uniform(0, TAU)
    foot = height * 0.07

    def middle(t):
        bend = lean * math.sin(t * 2.2) + 0.25 * math.sin(t * 9)
        return (math.cos(turn) * bend, t * height, math.sin(turn) * bend)

    count = 22
    rings, widths = [], []
    for i in range(count):
        t = i / (count - 1)
        x, y, z = middle(t)
        rings.append((y - (1.5 if i == 0 else 0), x, z))
        widths.append(foot * (0.55 + 1.1 * max(0, 0.22 - t) / 0.22 + 0.25 * max(0, t - 0.8) / 0.2))
    lathe(trunk, rings, 18, lambda a, r: widths[r] * (1 + 0.1 * math.sin(a * 6 + r * 0.25) + 0.04 * math.sin(a * 11 - r)))
    for t, size in ((0.36, 0.2), (0.62, 0.26)):  # frills around the trunk
        x, y, z = middle(t)
        rows = [(0.0, foot * 0.55), (-0.5, wide * size * 0.7), (-1.1, wide * size), (-0.8, wide * size * 0.98), (0.1, foot * 0.62), (0.5, foot * 0.5)]
        lathe(trunk, [(y + dy, x, z) for dy, _ in rows], 28, lambda a, r, rows=rows: rows[r][1] * (1 + (0.1 * math.sin(a * 9) if 0 < r < 4 else 0)))
    x, y, z = middle(1.0)
    deep = wide * 0.42
    lathe(trunk, [(y - 0.3, x, z), (y + deep * 0.6, x, z)], 18, lambda a, r: foot * 0.75)
    waves = [(rng.randint(2, 5), rng.uniform(0, 6)) for _ in range(3)]

    def edge(a):
        return 1 + 0.045 * sum(math.sin(a * n + s) for n, s in waves)

    dome = [(-0.24, 0.93), (-0.32, 1.0), (-0.2, 1.03), (0.04, 0.99), (0.3, 0.88), (0.55, 0.7), (0.75, 0.5), (0.9, 0.28), (0.98, 0.1)]
    lathe(cap, [(y + dy * deep, x, z) for dy, _ in dome], 32, lambda a, r: wide * dome[r][1] * edge(a))
    gills = [(-0.02, 0.12), (-0.08, 0.5), (-0.24, 0.94)]
    # Under the cap: folds of light from the trunk to the rim.
    grid = []
    for dy, reach in gills:
        grid.append([(x + math.cos(k / 72 * TAU) * wide * reach * edge(k / 72 * TAU), y + dy * deep - (0.05 * wide if k % 2 else 0) * reach,
                      z + math.sin(k / 72 * TAU) * wide * reach * edge(k / 72 * TAU)) for k in range(72)])  # fmt: skip
    for low, high in zip(grid, grid[1:]):
        for k in range(72):
            j = (k + 1) % 72
            # Dark and bright folds in turn, so it doesn't look like a flat lamp.
            (cap if k % 4 < 2 else glow).leaf([low[k], low[j], high[j], high[k]], (0, -1, 0))
    for k in range(26):  # spots on the cap
        a, t = k * kit.GOLDEN, 0.3 + 0.62 * math.sqrt(rng.random())
        row = min(range(3, 9), key=lambda r: abs(dome[r][1] - t))
        up = dome[row][0] + (dome[row][1] - t) * 0.9
        at = (x + math.cos(a) * wide * t * edge(a), y + up * deep, z + math.sin(a) * wide * t * edge(a))
        kit.blob(glow, at, wide * rng.uniform(0.025, 0.06))
    for k in range(9):  # threads of light hanging from the rim
        a = k / 9 * TAU + rng.uniform(-0.2, 0.2)
        top = (x + math.cos(a) * wide * 0.93, y - 0.25 * deep, z + math.sin(a) * wide * 0.93)
        end = add(top, (0, -1, 0), rng.uniform(0.12, 0.3) * height)
        glow.tube([top, end], [0.06, 0.05], 4)
        kit.blob(glow, end, 0.32)
    save(name + "Trunk", trunk)
    save(name + "Cap", cap)
    save(name + "Glow", glow)


def chipped(mesh, rng, corners, chance=0.35):
    """A slab from eight corners (four below, four above), with some corners broken off."""
    low, high = corners[:4], corners[4:]
    top = []
    for k in range(4):
        p = high[k]
        if rng.random() < chance:  # cut this corner
            left, right, down = high[k - 1], high[(k + 1) % 4], low[k]
            a, b, c = (add(p, sub(q, p), rng.uniform(0.15, 0.4) * s) for q, s in ((left, 1), (right, 1), (down, 0.6)))
            top += [a, b]
            mesh.flat(a, b, c)
            mesh.leaf([a, b, c], unit(sub(p, add(add(mul(left, 1 / 3), right, 1 / 3), down, 1 / 3))))
        else:
            top.append(p)
    centre = mul((sum(p[0] for p in top), sum(p[1] for p in top), sum(p[2] for p in top)), 1 / len(top))
    for a, b in zip(top, top[1:] + top[:1]):
        mesh.leaf([centre, b, a], (0, 1, 0))
    for k in range(4):
        j = (k + 1) % 4
        mesh.flat(low[k], high[k], high[j], low[j])


RUNES = (  # strokes on a grid of 2 by 3
    ((0, 0, 0, 3), (0, 3, 2, 2), (2, 2, 0, 1)),
    ((1, 0, 1, 3), (0, 2, 1, 3), (1, 3, 2, 2), (0, 0, 2, 0)),
    ((0, 0, 2, 0), (2, 0, 2, 2), (2, 2, 0, 2), (0, 2, 0, 1), (0, 1, 1, 1), (0, 3, 2, 3)),
    ((0, 3, 1, 1), (1, 1, 2, 3), (1, 1, 1, 0)),
    ((0, 1, 1, 0), (1, 0, 2, 1), (2, 1, 1, 2), (1, 2, 0, 1), (1, 2, 1, 3)),
    ((0, 0, 1, 3), (1, 3, 2, 0), (0, 1, 2, 1)),
)


def rune(mesh, sign, at, right, up, size):
    out = unit(kit.cross(right, up))
    for x0, y0, x1, y1 in RUNES[sign % len(RUNES)]:
        a = add(add(at, right, (x0 - 1) * size), up, y0 * size)
        b = add(add(at, right, (x1 - 1) * size), up, y1 * size)
        way = unit(sub(b, a))
        across = mul(kit.cross(way, out), size * 0.14)
        for s in (-1, 1):  # shows whichever way the stone is seen
            mesh.leaf([add(add(a, way, -size * 0.1), across, -1), add(add(a, way, -size * 0.1), across, 1),
                       add(add(b, way, size * 0.1), across, 1), add(add(b, way, size * 0.1), across, -1)], mul(out, s))  # fmt: skip


def monolith(name, height, wide, thick, signs):
    """A carved stone that narrows to the top, with glowing signs on both faces."""
    rng = seeded(name)
    stone, glow = Mesh(), Mesh()
    rows = [(-2, 1.12, 1.25), (0.9, 1.12, 1.25), (0.9, 1, 1), (height * 0.8, 0.86, 0.8), (height * 0.8, 0.93, 0.95), (height * 0.86, 0.93, 0.95), (height * 0.86, 0.82, 0.76), (height, 0.7, 0.62)]

    def corners(row):
        y, w, t = row
        return [(-wide / 2 * w, y, -thick / 2 * t), (-wide / 2 * w, y, thick / 2 * t), (wide / 2 * w, y, thick / 2 * t), (wide / 2 * w, y, -thick / 2 * t)]

    for a, b in zip(rows[:-2], rows[1:-1]):
        low, high = corners(a), corners(b)
        for k in range(4):
            j = (k + 1) % 4
            stone.flat(low[k], high[k], high[j], low[j])
    chipped(stone, rng, corners(rows[-2]) + corners(rows[-1]), 0.6)
    for side in (-1, 1):  # raised frame and signs
        z = side * (thick / 2 * 0.93)
        for x in (-1, 1):
            beam(stone, (x * wide * 0.4, 1.4, side * thick * 0.49), (x * wide * 0.35, height * 0.77, side * thick * 0.42), 0.3, 0.35)
        size = height * 0.62 / signs / 4.4
        for k in range(signs):
            y = height * (0.14 + 0.62 * k / signs)
            rune(glow, rng.randint(0, 5), (0, y, z + side * 0.12 * (1 - k / signs)), (side, 0, 0), (0, 1, 0), size)
    rubble(stone, rng, 12, wide * 0.6, wide * 1.1, 0.25, 0.8)
    save(name, stone)
    save(name + "Runes", glow)


def ruin_gate():
    """A ring of carved blocks, 40 studs wide, broken open at the top right."""
    rng = seeded("RuinGate")
    stone, glow = Mesh(), Mesh()
    parts, inner, outer = 22, 15.5, 20
    for k in range(parts):
        if k in (3, 4, 5):
            continue  # fallen out
        gap = 0.012
        a, b = (k / parts) * TAU + gap, ((k + 1) / parts) * TAU - gap
        deep = 2.6 if k % 2 else 3.1
        high = outer + (0.9 if k % 2 == 0 else 0)
        slip = rng.uniform(-0.18, 0.18)

        def at(angle, reach, z):
            return (math.cos(angle) * reach, math.sin(angle) * reach + 15.5, z + slip)

        mid = (a + b) / 2
        loop = [(a, inner), (mid, inner), (b, inner), (b, high), (mid, high * 1.004), (a, high)]
        for z in (-deep, deep):
            face = [at(t, r, z) for t, r in loop]
            stone.flat(*(face if z > 0 else face[::-1]))
        for (t0, r0), (t1, r1) in zip(loop, loop[1:] + loop[:1]):
            stone.flat(at(t0, r0, -deep), at(t1, r1, -deep), at(t1, r1, deep), at(t0, r0, deep))
        for z in (-deep - 0.06, deep + 0.06):
            up = (math.cos(mid), math.sin(mid), 0)
            side = 1 if z > 0 else -1
            rune(glow, rng.randint(0, 5), at(mid, inner + 1.0, z), (math.sin(mid) * side, -math.cos(mid) * side, 0), up, 0.75)
        for t in (0.12, 0.88):
            angle = a + (b - a) * t
            for z in (-1, 1):
                glow.leaf([at(angle - 0.008, inner - 0.05, z * 1.6), at(angle + 0.008, inner - 0.05, z * 1.6), at(angle + 0.008, inner - 0.05, z * 0.4), at(angle - 0.008, inner - 0.05, z * 0.4)], (-math.cos(angle), -math.sin(angle), 0))  # fmt: skip
    save("RuinGate", stone)
    save("RuinGateRunes", glow)


def column(name, height, broken):
    """A fluted pillar on a square foot."""
    rng = seeded(name)
    mesh = Mesh()
    box(mesh, (-2.3, -1.5, -2.3), (2.3, 0.7, 2.3))
    box(mesh, (-1.9, 0.7, -1.9), (1.9, 1.3, 1.9))
    rows = [(1.3, 1.75), (1.7, 1.75), (2.0, 1.45)] + [(2.0 + (height - 3) * i / 9, 1.45 - 0.02 * i) for i in range(1, 10)]
    lathe(mesh, [(y, 0, 0) for y, _ in rows], 32,
          lambda a, r: rows[r][1] * (1 - (0.07 * (0.5 + 0.5 * math.cos(a * 16)) if r > 2 else 0)) * (1 + (rng.uniform(-0.25, 0.05) if broken and r > 10 else 0)))  # fmt: skip
    if not broken:
        rows = [(height - 1, 1.4), (height - 0.6, 1.8), (height, 2.1)]
        lathe(mesh, [(y, 0, 0) for y, _ in rows], 24, lambda a, r: rows[r][1])
        box(mesh, (-2.3, height, -2.3), (2.3, height + 0.9, 2.3))
    save(name, mesh)


def fossil():
    """A beast that lay down here long ago: its skull, a rib and a piece of spine."""
    rng = seeded("Fossil")
    skull = Mesh()
    # Rings along Z, snout to -Z. Each: z, height of the middle, half width, half height.
    rows = [(-15, 2.4, 0.9, 0.8), (-14, 2.6, 2.0, 1.5), (-11, 3.0, 2.7, 2.0), (-7, 3.7, 3.2, 2.5), (-3.5, 4.8, 4.0, 3.4), (0, 6.2, 5.4, 4.8),
            (3.5, 7.0, 6.0, 5.4), (7, 7.2, 5.4, 4.8), (10, 6.8, 3.8, 3.5), (12, 6.2, 1.8, 1.8)]  # fmt: skip
    smooth = kit.smooth(rows, 3)
    sides = 28
    ids, grid = [], []
    for z, y, w, h in smooth:
        ring = []
        for k in range(sides):
            a = k / sides * TAU
            c, s = math.cos(a), math.sin(a)
            brow = 1 + 0.16 * math.exp(-((z - 0.5) / 2.2) ** 2) * max(0, s) * abs(c) * 2
            cheek = 1 - 0.2 * math.exp(-((z + 5) / 3) ** 2) * max(0, -s)
            ring.append((c * w * brow, y + s * h * brow * cheek, z))
        grid.append(ring)
    for r, ring in enumerate(grid):
        ids.append([skull.vertex(p, kit.cross(sub(ring[(k + 1) % sides], ring[k - 1]), sub(grid[min(r + 1, len(grid) - 1)][k], grid[max(r - 1, 0)][k])))
                    for k, p in enumerate(ring)])  # fmt: skip
    for a, b in zip(ids, ids[1:]):
        for k in range(sides):
            j = (k + 1) % sides
            skull.triangles += [(a[k], a[j], b[j]), (a[k], b[j], b[k])]
    for side in (-1, 1):  # eye rims, horns, jaw and teeth
        eye = (side * 4.9, 8.2, -0.8)
        loop = [(eye[0] + side * 0.5 * math.sin(t / 14 * TAU) * 0.2, eye[1] + math.sin(t / 14 * TAU) * 1.7, eye[2] + math.cos(t / 14 * TAU) * 2.0) for t in range(15)]
        skull.tube(loop, [0.5] * 15, 7)
        horn = kit.smooth([(side * 4.4, 10.5, 5), (side * 8, 13.5, 8), (side * 11, 14.5, 13), (side * 11.5, 12.5, 18)], 5)
        skull.tube(horn, [1.5 * (1 - i / len(horn)) + 0.12 for i in range(len(horn))], 10)
        jaw = kit.smooth([(side * 5.2, 3.8, 4.5), (side * 5.0, 1.0, 1), (side * 3.4, 0.4, -6), (side * 1.5, 0.5, -13)], 4)
        skull.tube(jaw, [1.0] * (len(jaw) - 1) + [0.6], 9)
        for k in range(9):
            z = -13.2 + k * 1.35
            x = side * (1.6 + 0.19 * (k + 1))
            skull.tube([(x, 2.0 + 0.1 * k, z), (x * 1.03, 0.9 + 0.1 * k + (k % 3) * 0.25, z - 0.2)], [0.36, 0.1], 6)
    dark = Mesh()
    for side in (-1, 1):
        for centre, wide, tall in (((side * 5.18, 8.2, -0.8), 1.75, 1.45), ((side * 1.75, 4.1, -13.0), 0.75, 0.5)):
            rim = [add(centre, (0, math.sin(t / 14 * TAU) * tall, math.cos(t / 14 * TAU) * wide)) for t in range(14)]
            for p, q in zip(rim, rim[1:] + rim[:1]):
                dark.leaf([add(centre, (side * 0.35, 0, 0)), p, q], (side, 0, 0))
    save("Skull", skull)
    save("SkullEyes", dark)

    rib = Mesh()
    path = kit.smooth([(0.6, 20.5, 0), (7, 22, 0.4), (12.5, 17, 1.2), (14, 9.5, 2.2), (12.4, 2.5, 3), (10.4, -2.5, 3.4)], 6)
    count = len(path)
    rib.tube(path, [0.55 + 0.75 * math.sin(math.pi * min(1, 0.15 + i / count)) * (1 + rng.uniform(-0.05, 0.05)) for i in range(count)], 10)
    save("Rib", rib)
    bone = Mesh()
    rows = [(-2.4, 1.6), (-2.2, 2.1), (-1.6, 2.0), (-0.8, 1.45), (0.8, 1.45), (1.6, 2.0), (2.2, 2.1), (2.4, 1.6)]
    turned = Mesh()
    lathe(turned, [(y, 0, 0) for y, _ in rows], 18, lambda a, r: rows[r][1])
    turned.points = [(x, z, y) for x, y, z in turned.points]
    turned.normals = [(x, z, y) for x, y, z in turned.normals]
    bone.points, bone.normals = turned.points, turned.normals
    bone.triangles = [(a, c, b) for a, b, c in turned.triangles]
    bone.tube([(0, 1.2, 0), (0, 3.4, 0.7), (0, 6.2, 1.9)], [1.0, 0.7, 0.2], 8)
    for side in (-1, 1):
        bone.tube([(side * 1.0, 0.6, 0), (side * 3.2, 1.0, 0.3), (side * 4.6, 0.4, 0.6)], [0.8, 0.55, 0.2], 8)
    save("Vertebra", bone)


def pool(name, wide, steps):
    """A spring with a crusted rim, spilling over ever lower and wider basins."""
    rng = seeded(name)
    crust, water = Mesh(), Mesh()
    for s in range(steps):
        scale = 1 - s * 0.2
        turn = rng.uniform(0, TAU)
        reach = 0 if s == 0 else wide * (0.42 + 0.2 * s)
        x, z = math.cos(turn + s * 2.1) * reach, math.sin(turn + s * 2.1) * reach
        top = 2.6 - s * 0.85
        radius = wide * 0.5 * scale
        waves = [(rng.randint(2, 9), rng.uniform(0, 6)) for _ in range(5)]

        def shape(a, size):
            return size * radius * (1 + 0.05 * sum(math.sin(a * n + p) for n, p in waves))

        rows = [(-2, 1.32), (top * 0.35, 1.2), (top * 0.4, 1.13), (top * 0.7, 1.1), (top * 0.75, 1.04), (top, 1.0), (top + 0.14, 0.95), (top, 0.9), (top - 0.5, 0.86)]
        lathe(crust, [(y, x, z) for y, _ in rows], 40, lambda a, r: shape(a, rows[r][1]), lambda r: r < len(rows) - 1)
        rim = [(x + math.cos(k / 40 * TAU) * shape(k / 40 * TAU, 0.92), top - 0.12, z + math.sin(k / 40 * TAU) * shape(k / 40 * TAU, 0.92)) for k in range(40)]
        for k in range(40):
            water.leaf([(x, top - 0.12, z), rim[(k + 1) % 40], rim[k]], (0, 1, 0))
        for k in range(5):  # drips over the edge
            a = rng.uniform(0, TAU)
            for i in range(3):
                b = a + i * 0.09
                p = [(x + math.cos(b) * shape(b, r) * 1.01, y, z + math.sin(b) * shape(b, r) * 1.01) for y, r in ((top + 0.18, 0.95), (top, 1.02), (top * 0.72, 1.12), (0.1, 1.25))]
                w = 0.22 * wide / 14
                side = (-math.sin(b) * w, 0, math.cos(b) * w)
                for u, v in zip(p, p[1:]):
                    water.leaf([add(u, side), add(v, side), sub(v, side), sub(u, side)], (math.cos(b), 0.6, math.sin(b)))
    save(name, crust)
    save(name + "Water", water)


def outpost():
    """What the crew that came before left behind: a dome, solar panels, a rover, a
    dish on a mast, a fuel tank and the lamps along the trails."""
    shell, frame_, glow = Mesh(), Mesh(), Mesh()
    rows = [(-1, 9.4), (1.2, 9.4), (1.2, 9.0)] + [(1.2 + 7.6 * math.sin(t / 7 * math.pi / 2), 9.0 * math.cos(t / 7 * math.pi / 2) + 0.02) for t in range(1, 7)] + [(8.7, 1.4)]
    lathe(shell, [(y, 0, 0) for y, _ in rows], 40, lambda a, r: rows[r][1])
    for k in range(10):
        a = k / 10 * TAU + TAU / 20
        path = [ring_point(a, 9.08 * math.cos(t / 9 * math.pi / 2) + 0.1, 1.2 + 7.7 * math.sin(t / 9 * math.pi / 2)) for t in range(9)]
        for p, q in zip(path, path[1:]):
            beam(frame_, p, q, 0.35, 0.3)
    for y, r in ((1.2, 9.5), (5.4, 7.7), (8.7, 1.8)):
        lathe(frame_, [(y - 0.25, 0, 0), (y - 0.25, 0, 0), (y + 0.25, 0, 0), (y + 0.25, 0, 0)], 40, lambda a, i, r=r: (r - 0.5, r, r, r - 0.5)[i])
    for k in range(10):  # lit windows between the ribs
        if k == 7:
            continue
        a = k / 10 * TAU
        quad = [(a + s * 0.2, y) for s, y in ((-1, 2.6), (1, 2.6), (0.85, 4.5), (-0.85, 4.5))]
        glow.leaf([ring_point(t, 9.12 * math.sqrt(max(0, 1 - ((y - 1.2) / 7.7) ** 2)) + 0.12, y) for t, y in quad], ring_point(a, 1, 0.3))
    # The airlock points to -Z.
    box(shell, (-2.4, -1, -13), (2.4, 5, -7.5))
    for x in (-2.4, 2.4):
        for z in (-13, -9):
            beam(frame_, (x, -1, z), (x, 5.1, z), 0.5, 0.5)
    for z in (-13, -9):
        beam(frame_, (-2.6, 5.1, z), (2.6, 5.1, z), 0.5, 0.5)
    box(frame_, (-1.6, 0, -13.3), (1.6, 4.2, -12.9))
    glow.leaf([(-0.9, 2.4, -13.36), (0.9, 2.4, -13.36), (0.9, 3.5, -13.36), (-0.9, 3.5, -13.36)], (0, 0, -1))
    kit.blob(glow, (0, 9.4, 0), 0.4)
    save("DomeShell", shell)
    save("DomeFrame", frame_)
    save("DomeGlow", glow)

    stand, cells = Mesh(), Mesh()
    rod(stand, (0, -1, 0), (0, 4.2, 0), 0.3)
    beam(stand, (-5.6, 4.2, 0), (5.6, 4.2, 0), 0.35, 0.35)
    slope = unit((0, 0.55, 1))
    for side in (-1, 1):
        for row in range(2):
            for col in range(3):
                x = side * (1.0 + col * 1.75)
                low = add((x, 4.5, 0), slope, -2.9 + row * 3.0)
                p = [add(low, (side * 1.6, 0, 0)), low, add(low, slope, 2.8), add(add(low, slope, 2.8), (side * 1.6, 0, 0))]
                cells.leaf(p, (0, 1, -0.55))
        for x in (0.85, 6.1):
            beam(stand, add((side * x, 4.45, 0), slope, -3.1), add((side * x, 4.45, 0), slope, 3.1), 0.2, 0.3)
        for t in (-3.0, 0, 3.0):
            beam(stand, add((side * 0.8, 4.45, 0), slope, t), add((side * 6.15, 4.45, 0), slope, t), 0.2, 0.2)
    save("SolarStand", stand)
    save("SolarCells", cells)

    body, dark, light = Mesh(), Mesh(), Mesh()
    box(body, (-2.2, 1.7, -3.8), (2.2, 2.6, 3.8))
    box(body, (-1.9, 2.6, 0.6), (1.9, 4.0, 3.6))
    for x in (-1.9, 1.9):
        beam(body, (x, 2.6, -2.4), (x * 0.85, 5.4, -1.0), 0.22, 0.22)
        beam(body, (x * 0.85, 5.4, -1.0), (x * 0.85, 5.4, 1.4), 0.22, 0.22)
        beam(body, (x * 0.85, 5.4, 1.4), (x, 3.9, 1.6), 0.22, 0.22)
        light.leaf([(x * 0.8 - 0.35, 2.0, -3.86), (x * 0.8 + 0.35, 2.0, -3.86), (x * 0.8 + 0.35, 2.4, -3.86), (x * 0.8 - 0.35, 2.4, -3.86)], (0, 0, -1))
    box(body, (-1.75, 5.35, -1.1), (1.75, 5.55, 1.5))
    for x in (-0.95, 0.95):
        box(dark, (x - 0.65, 2.6, -1.6), (x + 0.65, 3.1, -0.2))
        box(dark, (x - 0.65, 3.1, -0.4), (x + 0.65, 4.5, -0.05))
    for x in (-2.9, 2.9):
        for z in (-2.9, 0, 2.9):
            for k in range(14):  # tyres with tread
                a, b = k / 14 * TAU, (k + 1) / 14 * TAU
                high = 1.35 if k % 2 else 1.25
                rim = [(x + s, 1.3 + math.cos(t) * r, z + math.sin(t) * r) for t, r, s in ((a, high, -0.5), (b, high, -0.5), (b, high, 0.5), (a, high, 0.5))]
                dark.leaf(rim, (0, math.cos((a + b) / 2), math.sin((a + b) / 2)))
                for s in (-0.5, 0.5):
                    dark.leaf([(x + s, 1.3, z), (x + s, 1.3 + math.cos(a) * high, z + math.sin(a) * high), (x + s, 1.3 + math.cos(b) * high, z + math.sin(b) * high)], (s, 0, 0))
            rod(body, (x - 0.6, 1.3, z), (x + 0.6, 1.3, z), 0.5, 10)
        beam(body, (x * 0.72, 1.5, -2.9), (x * 0.72, 1.5, 2.9), 0.4, 0.4)
    rod(body, (1.6, 4, 3.2), (1.6, 8, 3.4), 0.06, 5)
    kit.blob(light, (1.6, 8.1, 3.4), 0.2)
    save("RoverBody", body)
    save("RoverDark", dark)
    save("RoverLight", light)

    mast, dish = Mesh(), Mesh()
    for k in range(3):
        a, b = k / 3 * TAU, (k + 1) / 3 * TAU
        for i in range(6):
            r0, r1 = 2.6 - i * 0.36, 2.6 - (i + 1) * 0.36
            y0, y1 = i * 4 - 0.8 * (i == 0), (i + 1) * 4
            beam(mast, ring_point(a, r0, y0), ring_point(a, r1, y1), 0.28, 0.28)
            beam(mast, ring_point(a, r0, y0), ring_point(b, r1, y1), 0.13, 0.13)
            beam(mast, ring_point(a, r1, y1), ring_point(b, r1, y1), 0.16, 0.16)
    rod(mast, (0, 23.8, 0), (0, 30, 0), 0.12, 6)
    way = unit((0.35, 0.75, -0.6))
    side, other = frame(way)
    hub = (0, 24.6, 0)
    rows = [(0, 0.2), (0.35, 1.8), (1.0, 3.2), (2.0, 4.5), (2.6, 5.0)]
    for (h0, r0), (h1, r1) in zip(rows, rows[1:]):
        for k in range(28):
            a, b = k / 28 * TAU, (k + 1) / 28 * TAU
            p = [add(add(add(hub, way, h), side, math.cos(t) * r), other, math.sin(t) * r) for t, h, r in ((a, h0, r0), (b, h0, r0), (b, h1, r1), (a, h1, r1))]
            dish.leaf(p, way)
    for k in range(3):
        t = k / 3 * TAU
        rod(mast, add(add(add(hub, way, 2.0), side, math.cos(t) * 4.4), other, math.sin(t) * 4.4), add(hub, way, 5.4), 0.09, 5)
    kit.blob(mast, add(hub, way, 5.4), 0.45)
    save("CommsMast", mast)
    save("CommsDish", dish)

    tank = Mesh()
    rows = [(1.0, 0.2), (1.1, 1.4), (1.5, 2.3), (2.2, 2.7), (4.3, 2.7), (4.3, 2.85), (4.7, 2.85), (4.7, 2.7), (7.2, 2.7), (7.9, 2.3), (8.3, 1.4), (8.4, 0.2)]
    lathe(tank, [(y, 0, 0) for y, _ in rows], 24, lambda a, r: rows[r][1])
    for k in range(4):
        a = k / 4 * TAU + 0.4
        beam(tank, ring_point(a, 2.9, -0.8), ring_point(a, 2.6, 2.6), 0.35, 0.35)
    rod(tank, (0, 8.3, 0), (0, 9.2, 0), 0.4)
    rod(tank, (0, 8.9, 0), (2.9, 8.9, 0), 0.22)
    rod(tank, (2.9, 9.0, 0), (2.9, -0.8, 0), 0.22)
    save("FuelTank", tank)

    post, lamp = Mesh(), Mesh()
    rows = [(-0.8, 0.75), (0.25, 0.7), (0.4, 0.45), (0.5, 0.2)]
    lathe(post, [(y, 0, 0) for y, _ in rows], 10, lambda a, r: rows[r][1])
    rod(post, (0, 0.3, 0), (0, 4.6, 0), 0.13, 8)
    for y in (3.4, 4.85):
        lathe(post, [(y - 0.1, 0, 0), (y - 0.1, 0, 0), (y + 0.1, 0, 0)], 10, lambda a, r: (0.1, 0.52, 0.45)[r])
    for k in range(4):
        rod(post, ring_point(k / 4 * TAU, 0.42, 3.4), ring_point(k / 4 * TAU, 0.42, 4.85), 0.05, 5)
    lathe(lamp, [(3.5, 0, 0), (3.6, 0, 0), (4.6, 0, 0), (4.72, 0, 0)], 10, lambda a, r: (0.2, 0.33, 0.33, 0.2)[r])
    save("TrailPost", post)
    save("TrailLamp", lamp)


def bridge():
    """A crew bridge over the bright river, 44 studs along Z."""
    deck, rail = Mesh(), Mesh()

    def rise(z):
        return 2.6 * (1 - (z / 22) ** 2)

    steps = 22
    for k in range(steps):
        z0 = -22 + 44 * k / steps
        z1 = z0 + 44 / steps - 0.16
        beam(deck, (0, rise(z0) + 0.1, z0), (0, rise(z1) + 0.1, z1), 7, 0.3)
    for x in (-3.4, 3.4):
        for k in range(steps):
            z0, z1 = -22 + 44 * k / steps, -22 + 44 * (k + 1) / steps
            beam(rail, (x, rise(z0) - 0.35, z0), (x, rise(z1) - 0.35, z1), 0.5, 0.7)
            beam(rail, (x, rise(z0) + 3.2, z0), (x, rise(z1) + 3.2, z1), 0.24, 0.24)
        for k in range(12):
            z = -22 + 4 * k
            rod(rail, (x, rise(z) - 0.4, z), (x, rise(z) + 3.2, z), 0.13, 6)
    for z in (-20.5, 20.5):
        for x in (-2.6, 2.6):
            beam(rail, (x, -5, z), (x, rise(z), z), 0.8, 0.8)
    save("BridgeDeck", deck)
    save("BridgeRail", rail)


def drifter():
    """A soft, glowing creature that hangs in the air like a jellyfish."""
    rng = seeded("Drifter")
    bell, arms = Mesh(), Mesh()
    rows = [(0.6, 0.6), (0.05, 1.7), (-0.35, 2.55), (-0.1, 2.75), (0.6, 2.65), (1.4, 2.2), (2.0, 1.5), (2.35, 0.7), (2.45, 0.2)]
    lathe(bell, [(y, 0, 0) for y, _ in rows], 24, lambda a, r: rows[r][1] * (1 + (0.06 * math.sin(a * 8) if 0 < r < 5 else 0)))
    for k in range(12):
        a = k / 12 * TAU
        path = []
        long, sway = rng.uniform(4, 8.5), rng.uniform(0.2, 0.6)
        for i in range(8):
            t = i / 7
            path.append(ring_point(a + math.sin(t * 5 + k) * 0.18, 2.3 - 0.9 * t + sway * math.sin(t * 6 + k), -0.2 - long * t))
        arms.tube(path, [0.09 * (1 - i / 9) + 0.02 for i in range(8)], 4)
        kit.blob(arms, path[-1], 0.16)
    save("DrifterBell", bell)
    save("DrifterArms", arms)


def glowfall():
    """Light pouring out of the mountains, 60 high and 26 wide."""
    kit.waterfall("Glowfall", 19, (0.3, 0.75), 0.08, 0.8)


def moon():
    """A small moon for the sky, 100 studs wide, with craters."""
    rng = seeded("Moon")
    points, faces = kit.ball(4)
    pits = [(anywhere(rng), rng.uniform(0.08, 0.34)) for _ in range(34)]
    shaped = []
    for p in points:
        reach = 1.0
        for at, size in pits:
            d = math.sqrt(sum((p[i] - at[i]) ** 2 for i in range(3))) / size
            if d < 1:
                reach -= 0.05 * size / 0.2 * (1 - d * d)
            elif d < 1.25:
                reach += 0.03 * size / 0.2 * (1.25 - d) * 4 * 0.25
        shaped.append(mul(p, 50 * reach))
    mesh = Mesh()
    for a, b, c in faces:
        mesh.flat(shaped[a], shaped[b], shaped[c])
    save("Moon", mesh)


# --- Small things on the ground ---------------------------------------------------------


def ground_cover():
    """Patches about 6 studs wide that the game lays out around each player."""
    for name, count, small, big in (("Pebbles1", 17, 0.12, 0.5), ("Pebbles2", 11, 0.15, 0.85)):
        rng = seeded(name)
        mesh = Mesh()
        points, faces = kit.ball(1)
        for k in range(count):
            size = small + (big - small) * rng.random() ** 2.5
            at = ring_point(k * kit.GOLDEN + rng.uniform(-0.4, 0.4), 3.0 * math.sqrt((k + 0.4) / count), size * 0.15)
            stretch = (rng.uniform(0.8, 1.4), rng.uniform(0.5, 0.85), rng.uniform(0.8, 1.4))
            rough = [1 + rng.uniform(-0.18, 0.12) for _ in points]
            shaped = [tuple(at[i] + p[i] * rough[n] * size * stretch[i] for i in range(3)) for n, p in enumerate(points)]
            for a, b, c in faces:
                mesh.flat(shaped[a], shaped[b], shaped[c])
        save(name, mesh)
    for name, count in (("Slivers1", 13), ("Slivers2", 7)):  # tiny crystals
        rng = seeded(name)
        mesh = Mesh()
        for k in range(count):
            a = k * kit.GOLDEN
            size = rng.uniform(0.35, 1.0) if k else 1.5
            shard(mesh, rng, ring_point(a, 2.2 * math.sqrt(k / count), -0.1), unit((math.cos(a) * 0.5, 1, math.sin(a) * 0.5)), size, size * 0.13 + 0.03)
        save(name, mesh)
    for name, count in (("Moss1", 9), ("Moss2", 6)):  # soft cushions covered in short hairs
        rng = seeded(name)
        mesh = Mesh()
        for k in range(count):
            size = rng.uniform(0.5, 1.25)
            x, _, z = ring_point(k * kit.GOLDEN, 2.6 * math.sqrt(k / count))
            rows = [(-0.2, 1.0), (0.12, 0.97), (0.32, 0.75), (0.45, 0.4)]
            lathe(mesh, [(y * size, x, z) for y, _ in rows], 11, lambda a, r: size * rows[r][1] * (1 + 0.09 * math.sin(a * 5 + k)))
            for j in range(9):
                a, t = j * kit.GOLDEN + k, math.sqrt((j + 0.5) / 9) * 0.85
                root = (x + math.cos(a) * size * t, (0.47 - 0.35 * t * t) * size - 0.04, z + math.sin(a) * size * t)
                out = unit((math.cos(a) * t, 1, math.sin(a) * t))
                tip = add(root, out, rng.uniform(0.22, 0.5))
                across = ring_point(a + math.pi / 2, 0.045)
                mesh.leaf([add(root, across), tip, sub(root, across)], out)
        save(name, mesh)
    rng = seeded("Caps")
    stems, tops = Mesh(), Mesh()
    for k in range(8):
        x, _, z = ring_point(k * kit.GOLDEN, 2.3 * math.sqrt(k / 8))
        tall, wide = rng.uniform(0.5, 1.7), rng.uniform(0.25, 0.6)
        stems.tube([(x, -0.15, z), (x + 0.05, tall * 0.5, z), (x, tall, z + 0.04)], [0.1, 0.07, 0.06], 6)
        rows = [(-0.15, 0.2), (-0.2, 1.0), (0.05, 0.95), (0.35, 0.6), (0.5, 0.15)]
        lathe(tops, [(tall + y * wide, x, z + 0.04) for y, _ in rows], 11, lambda a, r: wide * rows[r][1])
    save("CapsStems", stems)
    save("CapsTops", tops)
    rng = seeded("Buttons")
    mesh = Mesh()
    for k in range(9):  # round, ribbed coral
        x, _, z = ring_point(k * kit.GOLDEN, 2.6 * math.sqrt(k / 9))
        size = rng.uniform(0.3, 0.8)
        rows = [(-0.3, 0.7), (0.1, 1.0), (0.5, 0.95), (0.85, 0.6), (0.8, 0.25)]
        lathe(mesh, [(y * size, x, z) for y, _ in rows], 12, lambda a, r: size * rows[r][1] * (1 + 0.08 * math.cos(a * 6)))
    save("Buttons", mesh)


# --- The sky ----------------------------------------------------------------------


def giant():
    """The ringed giant in the sky, 100 studs wide: a ball, bands and rings."""
    ball, bands, rings = Mesh(), Mesh(), Mesh()
    count, sides = 30, 48
    rows = [math.pi * (i + 0.02) / (count - 1 + 0.04) for i in range(count)]
    stack = [(-50 * math.cos(t), 0, 0) for t in rows]
    lathe(ball, stack, sides, lambda a, r: 50 * math.sin(rows[r]))
    striped = {4, 5, 8, 11, 12, 13, 17, 20, 21, 24}
    lathe(bands, [(y * 1.006, 0, 0) for y, _, _ in stack], sides,
          lambda a, r: 50.3 * math.sin(rows[r]) + 0.05 * math.sin(a * 5 + r), lambda r: r in striped)  # fmt: skip
    for inner, outer in ((64, 74), (75.5, 88), (91, 95)):
        for k in range(96):
            a, b = k / 96 * TAU, (k + 1) / 96 * TAU
            for y in (-0.15, 0.15):  # two sheets, because a mesh may not be perfectly flat
                rings.leaf([ring_point(a, inner, y), ring_point(b, inner, y), ring_point(b, outer, y), ring_point(a, outer, y)], (0, 1, 0))
    save("GiantBall", ball)
    save("GiantBands", bands)
    save("GiantRings", rings)


def main():
    kit.OUT.mkdir(parents=True, exist_ok=True)
    crystal_cluster("Crystals1", 9, 12, 0.75)
    crystal_cluster("Crystals2", 7, 8, 0.9)
    crystal_cluster("Crystals3", 12, 17, 0.6)
    spire("Spire1", 34, 6.5, 4)
    spire("Spire2", 26, 5.2, -3)
    spire("Spire3", 44, 8, 6)
    arch("Arch1", 46, 30, 6)
    arch("Arch2", 34, 20, 4.6)
    kit.rock("Boulder1", (8, 6, 7), 12, 0.06)
    kit.rock("Boulder2", (9, 4.6, 6.4), 14, 0.05)
    kit.rock("Boulder3", (6, 7.4, 5.8), 11, 0.07)
    float_rock("FloatRock1", 7)
    float_rock("FloatRock2", 5)
    bulbs("Bulbs1", 5)
    bulbs("Bulbs2", 8)
    coral("Coral1", 3)
    coral("Coral2", 4)
    tufts("Tufts1", 34)
    tufts("Tufts2", 22)
    vent("Vent")
    lander()
    cargo()
    platform()
    giant()
    heart()
    lantern_tree("Lantern1", 34, 13, 3.0)
    lantern_tree("Lantern2", 24, 10, -2.4)
    lantern_tree("Lantern3", 14, 6, 1.4)
    monolith("Monolith1", 17, 6, 2.6, 3)
    monolith("Monolith2", 11, 4.6, 2.2, 2)
    ruin_gate()
    column("Column1", 15, False)
    column("Column2", 9, True)
    fossil()
    pool("Pool1", 16, 4)
    pool("Pool2", 10, 3)
    outpost()
    bridge()
    drifter()
    glowfall()
    moon()
    ground_cover()

    lines = [
        "--!strict",
        "-- Written by scripts/make-planet-kit.py. Don't edit by hand.",
        "-- The size of each piece in meshes/planet, and where its middle is",
        "-- measured from the point it is placed by.",
        "",
        "export type PlanetPiece = { Size: Vector3, Middle: Vector3 }",
        "",
        "return {",
    ]
    total = 0

    def show(values):
        return ", ".join(f"{v:.3f}".rstrip("0").rstrip(".") if abs(v) >= 0.0005 else "0" for v in values)

    for name in sorted(kit.PIECES):
        size, middle, triangles = kit.PIECES[name].save(name)
        total += triangles
        print(f"{name:16} {triangles:6} triangles  {show(size)}")
        lines.append(f"\t{name} = {{ Size = Vector3.new({show(size)}), Middle = Vector3.new({show(middle)}) }},")
    lines.append("} :: { [string]: PlanetPiece }")
    SIZES.write_text("\n".join(lines) + "\n")
    print(f"{len(kit.PIECES)} pieces, {total} triangles")


main()
