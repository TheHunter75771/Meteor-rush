"""Builds src/shared/Animations/PickaxeSwing.rbxmx, the pickaxe swing.

The swing is a one-handed overhead chop for R15 characters. It is written
as a KeyframeSequence (what the Studio Animation Editor saves), baked at
60 frames per second from the key poses below, so the curves are exact.

Run:  python scripts/make-swing-animation.py
Then: Rojo syncs it into ReplicatedStorage.Shared.Animations.PickaxeSwing.
How fast it plays per pickaxe is in Config.Swing (not here).

Angles are degrees, applied as CFrame.Angles(x, y, z) on each joint:
  shoulder X  + lifts the arm forward and up (90 = straight ahead, 180 = up)
  shoulder Z  + moves the arm out to the side
  elbow X     + bends the forearm forward
  grip X      wrist: + tips the pick head back, - snaps it forward
  waist X     - leans the chest forward;  waist Y + turns the right shoulder forward
  left X/Z    the free arm, for balance
"""

import math
import os

LENGTH = 0.6  # seconds; Config.Swing speeds it up or slows it down per pickaxe
FPS = 60

REST = dict(sx=0, sz=0, elbow=0, grip=0, wx=0, wy=0, lx=0, lz=0)

def ease_out_cubic(t): return 1 - (1 - t) ** 3
def ease_in_cubic(t): return t * t * t
def ease_out_quad(t): return 1 - (1 - t) ** 2
def ease_in_out_sine(t): return -(math.cos(math.pi * t) - 1) / 2

# (time as a share of LENGTH, easing into this pose, pose)
KEYS = [
    # Wind-up: fast lift that slows at the top, pick cocked behind the head.
    (0.36, ease_out_cubic, dict(sx=175, sz=10, elbow=75, grip=10, wx=8, wy=-25, lx=40, lz=-20)),
    # Strike: accelerates all the way into the rock. Must match Config.Swing.ImpactAt.
    (0.55, ease_in_cubic, dict(sx=40, sz=0, elbow=5, grip=-60, wx=-18, wy=18, lx=-25, lz=-8)),
    # Impact: a small bounce off the rock.
    (0.65, ease_out_quad, dict(sx=50, sz=2, elbow=12, grip=-45, wx=-14, wy=14, lx=-20, lz=-8)),
    # Recovery.
    (1.0, ease_in_out_sine, REST),
]

def sample(p):
    prev_at, prev = 0.0, REST
    for at, ease, pose in KEYS:
        if p <= at + 1e-9:
            span = at - prev_at
            t = 1.0 if span <= 0 else min(max((p - prev_at) / span, 0), 1)
            e = ease(t)
            return {k: prev[k] + (pose[k] - prev[k]) * e for k in REST}
        prev_at, prev = at, pose
    return dict(REST)

def angles(x, y, z):
    """Rotation matrix of Roblox CFrame.Angles(x, y, z) (degrees) = Rx * Ry * Rz."""
    x, y, z = (math.radians(v) for v in (x, y, z))
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    rx = [[1, 0, 0], [0, cx, -sx], [0, sx, cx]]
    ry = [[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]
    rz = [[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]]
    mul = lambda a, b: [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]
    return mul(mul(rx, ry), rz)

def cframe(m):
    names = ["R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22"]
    vals = [m[i][j] for i in range(3) for j in range(3)]
    body = "<X>0</X><Y>0</Y><Z>0</Z>" + "".join(f"<{n}>{v:.6f}</{n}>" for n, v in zip(names, vals))
    return f'<CoordinateFrame name="CFrame">{body}</CoordinateFrame>'

ref = 0
def item(cls, props, children=""):
    global ref
    ref += 1
    return f'<Item class="{cls}" referent="RBX{ref}"><Properties>{props}</Properties>{children}</Item>'

def pose(name, rot, weight, children=""):
    props = (
        f'<string name="Name">{name}</string>{cframe(angles(*rot))}'
        f'<float name="Weight">{weight}</float>'
        '<token name="EasingStyle">0</token><token name="EasingDirection">0</token>'
    )
    return item("Pose", props, children)

def keyframe(time, p):
    right = pose("RightUpperArm", (p["sx"], 0, p["sz"]), 1,
                 pose("RightLowerArm", (p["elbow"], 0, 0), 1,
                      pose("RightHand", (p["grip"], 0, 0), 1)))
    left = pose("LeftUpperArm", (p["lx"], 0, p["lz"]), 1)
    upper = pose("UpperTorso", (p["wx"], p["wy"], 0), 1, right + left)
    # Root and hips have weight 0, so the legs keep walking underneath.
    tree = pose("HumanoidRootPart", (0, 0, 0), 0, pose("LowerTorso", (0, 0, 0), 0, upper))
    props = f'<string name="Name">Keyframe</string><float name="Time">{time:.4f}</float>'
    return item("Keyframe", props, tree)

times = sorted({round(i / FPS, 4) for i in range(int(LENGTH * FPS) + 1)} | {round(at * LENGTH, 4) for at, _, _ in KEYS})
frames = "".join(keyframe(t, sample(t / LENGTH)) for t in times)
seq = item(
    "KeyframeSequence",
    '<string name="Name">PickaxeSwing</string><bool name="Loop">false</bool>'
    '<token name="Priority">2</token>',  # 2 = Action, above idle and walk
    frames,
)
xml = (
    '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
    'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
    'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">'
    f"{seq}</roblox>\n"
)
out = os.path.join(os.path.dirname(__file__), "..", "src", "shared", "Animations", "PickaxeSwing.rbxmx")
with open(out, "w", encoding="utf-8") as f:
    f.write(xml)
print(f"Wrote {out}: {len(times)} keyframes over {LENGTH}s")
