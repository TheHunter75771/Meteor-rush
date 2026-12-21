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


def coral(name, fans):
    """Branching fans like sea coral, with a glowing bead on every end."""
    rng = seeded(name)
    body, beads = Mesh(), Mesh()

    def branch(start, along, plane, size, radius, depth):
        end = add(start, along, size)
        body.tube([start, add(add(start, along, size * 0.5), plane, size * 0.05), end], [radius, radius * 0.85, radius * 0.7], 5)
        if depth == 0:
            kit.blob(beads, end, radius * 1.7)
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
