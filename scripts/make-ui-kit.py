"""Draws the steel pictures the menus are made of, into meshes/pictures (Ui*.png).

    python3 scripts/make-ui-kit.py            (needs numpy and Pillow)

Every picture is a small height map lit from the top left, so rims, buttons and
sunken screens catch the light the same way. Most are see-through layers of light
and shadow: the game puts them over a plain colored box, so one button picture does
for every color. upload-meshes.cmd sends them to Roblox, and src/client/Skin.luau
uses them. Sizes: 3 pixels here are 1 unit in the game.
"""

from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "meshes" / "pictures"
LIGHT = np.array([-0.42, -0.62, 0.66])
LIGHT = LIGHT / np.linalg.norm(LIGHT)
random = np.random.default_rng(7)


def noise(h, w, blur_x, blur_y):
    """Smooth noise that repeats without a seam, from -1 to 1."""
    field = np.fft.fft2(random.standard_normal((h, w)))
    fy, fx = np.meshgrid(np.fft.fftfreq(h), np.fft.fftfreq(w), indexing="ij")
    field *= np.exp(-2 * np.pi**2 * ((fx * blur_x) ** 2 + (fy * blur_y) ** 2))
    out = np.real(np.fft.ifft2(field))
    return out / np.abs(out).max()


def blur(a, radius):
    h, w = a.shape
    fy, fx = np.meshgrid(np.fft.fftfreq(h), np.fft.fftfreq(w), indexing="ij")
    return np.real(np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * np.pi**2 * radius**2 * (fx**2 + fy**2))))


def grid(h, w):
    y, x = np.mgrid[0:h, 0:w]
    return x + 0.5, y + 0.5


def inside(x, y, x0, y0, x1, y1, radius):
    """How far a point is inside a box with round corners. Negative outside."""
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    qx = np.abs(x - cx) - (x1 - x0) / 2 + radius
    qy = np.abs(y - cy) - (y1 - y0) / 2 + radius
    return -(np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - radius)


def step(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def light(height, shine=0.5, tight=24):
    """Brightness of a surface with this height: about 1 where it is flat."""
    gy, gx = np.gradient(height)
    n = np.dstack([-gx, -gy, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    flat = LIGHT[2]
    diffuse = np.clip(n @ LIGHT, 0, 1) / flat
    half = LIGHT + np.array([0, 0, 1])
    half /= np.linalg.norm(half)
    glint = np.clip(n @ half, 0, 1) ** tight
    return 0.25 + 0.75 * diffuse + shine * (glint - half[2] ** tight)


def save(name, rgb, alpha):
    if np.ndim(rgb) == 1:
        rgb = np.broadcast_to(np.array(rgb, float), alpha.shape + (3,))
    elif rgb.ndim == 2:
        rgb = np.dstack([rgb] * 3)
    data = np.dstack([np.clip(rgb, 0, 1), np.clip(alpha, 0, 1)])
    Image.fromarray((data * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT / f"{name}.png", optimize=True)


def layer(name, shade, mask=1.0):
    """Saves light and shadow only: 1 is see-through, less is black, more is white."""
    alpha = np.where(shade < 1, 1 - shade, (shade - 1) * 0.9) * mask
    save(name, (shade > 1).astype(float), alpha)


def over(rgb, alpha, top, top_alpha):
    """Puts one see-through picture over another."""
    out = top_alpha + alpha * (1 - top_alpha)
    safe = np.maximum(out, 1e-6)[..., None]
    mixed = (top * top_alpha[..., None] + rgb * (alpha * (1 - top_alpha))[..., None]) / safe
    return mixed, out


def bolt(size, turn=0.35):
    """A six-sided bolt head on a washer: its height, and where it is."""
    x, y = grid(size, size)
    x, y = x - size / 2, y - size / 2
    r = np.hypot(x, y)
    six = np.max([np.abs(x * np.cos(a + turn) + y * np.sin(a + turn)) for a in (0, np.pi / 3, 2 * np.pi / 3)], axis=0)
    washer = step(0, 1.5, size * 0.46 - r)
    head = step(0, size * 0.09, size * 0.31 - six)
    dish = step(0, size * 0.05, size * 0.15 - r)
    return washer * size * 0.05 + head * size * 0.16 - dish * size * 0.05, step(-0.7, 0.7, size * 0.48 - r), r


def steel(base, shade):
    base = np.array(base, float)
    return np.clip(base[None, None] * shade[..., None], 0, 1)


def plate():
    """Scratched, slightly dirty paint. Repeats, so it can cover any size."""
    n = 512
    lines = noise(n, n, 60, 0.6) * 0.08 + noise(n, n, 14, 0.5) * 0.04
    grain = noise(n, n, 0.6, 0.6) * 0.035
    clouds = noise(n, n, 30, 22) * 0.09
    dirt = -np.clip(noise(n, n, 9, 14) - 0.34, 0, 1) * 0.2
    shade = 1 + lines + grain + clouds + dirt
    x, y = grid(n, n)
    for _ in range(46):
        px, py = random.uniform(0, n, 2)
        angle = random.normal(-0.35, 0.5)
        long = random.uniform(8, 60) if random.random() < 0.85 else random.uniform(60, 130)
        dx = (x - px + n / 2) % n - n / 2
        dy = (y - py + n / 2) % n - n / 2
        along = dx * np.cos(angle) + dy * np.sin(angle)
        across = -dx * np.sin(angle) + dy * np.cos(angle)
        fade = np.clip(1 - np.abs(along) / long, 0, 1) ** 0.6
        power = random.uniform(0.1, 0.36)
        shade += power * fade * np.exp(-((across / 0.75) ** 2))
        shade -= power * 0.7 * fade * np.exp(-(((across - 1.5) / 0.8) ** 2))
    layer("UiPlate", shade)


def frame():
    """The welded rim of a window. The middle is empty; the corners hold bolts."""
    n, rim = 270, 42
    x, y = grid(n, n)
    d = inside(x, y, 2, 2, n - 2, n - 2, 36)
    height = step(0, 9, d) * 8 - step(rim - 9, rim, d) * 8
    height += (step(17, 20, d) - step(22, 25, d)) * -2.2  # a groove all the way around
    shade = light(height, 0.75, 18)
    shade += np.sin(d * 2.1) * 0.02 + np.sin(d * 5.3) * 0.02  # brushed along the rim
    corner = np.hypot(np.minimum(x, n - x), np.minimum(y, n - y))
    shade += noise(n, n, 5, 5) * 0.10 * np.clip(1 - corner / 80, 0, 1)
    rgb = steel((0.47, 0.51, 0.57), shade)
    alpha = step(-0.7, 0.7, d) * step(-0.7, 0.7, rim - d)
    edge = step(2.5, 0.5, d) + step(rim - 2.5, rim - 0.5, d)
    rgb = rgb * (1 - 0.85 * np.clip(edge, 0, 1))[..., None]
    # The shadow the rim throws on the plate inside it.
    drop = np.clip(1 - (d - rim) / 26, 0, 1) ** 2 * 0.62 * (d > rim - 1)
    rgb, alpha = over(np.zeros((n, n, 3)), drop, rgb, alpha)
    size = 33
    up, mask, r = bolt(size)
    head = steel((0.70, 0.74, 0.80), light(up, 0.8, 14))
    dark = np.clip(1 - np.abs(r - size * 0.46) / 3, 0, 1)
    head *= (1 - 0.8 * dark)[..., None]
    for cx in (24, n - 24):
        for cy in (24, n - 24):
            a, b = cx - size // 2, cy - size // 2
            zone = np.s_[b : b + size, a : a + size]
            rgb[zone], alpha[zone] = over(rgb[zone], alpha[zone], head, mask)
    save("UiFrame", rgb, alpha)


def rim():
    """A thin bare rim for cards and small boxes."""
    n, wide = 120, 12
    x, y = grid(n, n)
    d = inside(x, y, 1, 1, n - 1, n - 1, 24)
    height = step(0, 6, d) * 6 - step(wide - 6, wide, d) * 6
    shade = light(height, 0.8, 16) + np.sin(d * 3.1) * 0.03
    rgb = steel((0.55, 0.59, 0.66), shade)
    rgb *= (1 - 0.9 * np.clip(step(2.6, 0.4, d) + step(wide - 2, wide, d), 0, 1))[..., None]
    alpha = step(-0.7, 0.7, d) * step(-0.7, 0.7, wide - d)
    drop = np.clip(1 - (d - wide) / 18, 0, 1) ** 2 * 0.5 * (d > wide - 1)
    rgb, alpha = over(np.zeros((n, n, 3)), drop, rgb, alpha)
    save("UiRim", rgb, alpha)


def button(name="UiButton", sunk=0):
    """Light and shadow of a thick machined button: a face standing on a darker lower
    layer. `sunk` moves the face down onto that layer, for the pressed picture."""
    n = 132
    lip = 22
    x, y = grid(n, n)
    d = inside(x, y, 0, 0, n, n, 22)
    face = inside(x, y, 6, 6 + sunk, n - 6, n - 6 - lip + sunk, 16)
    height = step(0, 5, d) * 3 + step(-2, 5, face) * 6
    shade = light(height, 0.55, 20)
    on = step(-1, 1, face)
    top = np.clip(1 - (y - sunk - 8) / (n * 0.46), 0, 1)
    low = np.clip((y - sunk - n * 0.46) / (n * 0.4), 0, 1)
    shade += on * (top * 0.28 - low * 0.16)
    shade += on * 0.24 * step(2, 0, np.abs(face - 3.5)) * np.clip(1 - (y - sunk) / 60, 0, 1)
    lower = 0.52 - 0.14 * step(n - lip, n, y)
    shade = on * shade + (1 - on) * np.minimum(shade, lower)
    if sunk:
        shade = np.where((face < 0) & (y < n * 0.5), np.minimum(shade, 0.22), shade)  # the empty slot above
        shade -= on * 0.10
    seam = step(0, -1.2, face) * step(-4.4, -3.2, face)
    shade -= seam * 0.30  # a dark line between the face and the lower layer
    shade -= step(3.4, 1.4, d) * 0.8  # the dark edge around it
    layer(name, np.clip(shade, 0.02, 1.75), step(-0.7, 0.7, d))


def well():
    """A sunken dark screen: a shadow from the top edge, and glass that shines a little."""
    n = 120
    x, y = grid(n, n)
    d = inside(x, y, 0, 0, n, n, 18)
    ring = step(0, 1.5, d) * step(-0.7, 0.7, 5 - d)
    lit = np.clip((x * 0.5 + y - n * 0.75) / n, -1, 1)
    rgb = np.dstack([np.clip(0.10 + np.clip(lit, 0, 1) * 1.1, 0, 0.8)] * 3) * np.array([0.92, 0.97, 1.05])
    shadow = np.clip(1 - (d - 4) / 22, 0, 1) ** 1.6 * 0.72 * np.clip(1.15 - y / n, 0.25, 1)
    glass = 0.10 * step(5, 8, d) * np.clip(1 - np.abs(y - 26) / 16, 0, 1)
    base, alpha = over(np.zeros((n, n, 3)), shadow, np.ones((n, n, 3)), glass)
    base, alpha = over(base, alpha, rgb, ring * 0.95)
    save("UiWell", base, alpha * step(-0.7, 0.7, d))


def tube():
    """Light on a round glass tube, for the filled part of a bar."""
    h, w = 48, 96
    x, y = grid(h, w)
    d = inside(x, y, 0, 0, w, h, 12)
    t = y / h
    shade = 1 + 0.55 * np.exp(-(((t - 0.24) / 0.10) ** 2)) + 0.12 * np.exp(-(((t - 0.8) / 0.1) ** 2))
    shade -= 0.40 * step(0.45, 1, t) * (1 - 0.4 * np.exp(-(((t - 0.8) / 0.12) ** 2)))
    shade -= 0.5 * step(4, 0, d)
    layer("UiTube", shade, step(-0.7, 0.7, d))


def hazard():
    """Worn warning stripes. Repeats sideways."""
    h, w = 48, 96
    x, y = grid(h, w)
    wave = ((x + y) / w * 2) % 1
    band = step(0.0, 0.03, wave) * step(0.53, 0.5, wave)
    yellow, black = np.array([0.98, 0.70, 0.10]), np.array([0.085, 0.085, 0.10])
    rgb = band[..., None] * yellow + (1 - band)[..., None] * black
    wear = np.clip(noise(h, w, 5, 1.2) * 1.6 - 0.62, 0, 1) + np.clip(noise(h, w, 2, 2) * 2 - 1.15, 0, 1)
    wear = np.clip(wear, 0, 1)[..., None] * 0.75
    rgb = rgb * (1 - wear) + np.array([0.46, 0.48, 0.52]) * wear
    t = y / h
    shade = 1 + 0.35 * np.exp(-(((t - 0.16) / 0.10) ** 2)) - 0.45 * step(0.55, 1, t) - 0.6 * step(0.08, 0, t)
    rgb = rgb * (shade + noise(h, w, 8, 0.6) * 0.06)[..., None]
    save("UiHazard", rgb, np.ones((h, w)))


def single_bolt():
    size = 66
    up, mask, r = bolt(size)
    rgb = steel((0.66, 0.70, 0.77), light(up, 0.8, 14) + noise(size, size, 2, 2) * 0.06)
    rgb *= (1 - 0.8 * np.clip(1 - np.abs(r - size * 0.46) / 4, 0, 1))[..., None]
    save("UiBolt", rgb, mask)


def shadow():
    """A soft shadow around a window. It is empty where the window is."""
    n, reach = 264, 84
    x, y = grid(n, n)
    solid = (inside(x, y, reach, reach, n - reach, n - reach, 24) > 0).astype(float)
    soft = blur(np.roll(solid, 9, axis=0), 21)
    save("UiShadow", (0.0, 0.0, 0.02), np.clip(soft * 1.0, 0, 1) * 0.75 * (1 - solid))


def glow():
    """A soft light around a chosen box. White, so the game can color it."""
    n, reach = 192, 48
    x, y = grid(n, n)
    d = -inside(x, y, reach, reach, n - reach, n - reach, 24)
    out = np.where(d > 0, np.exp(-d / 13) * 0.85 * np.clip(1 - d / reach, 0, 1), np.exp(d / 8) * 0.55)
    save("UiGlow", (1.0, 1.0, 1.0), out)


def spot():
    """A round soft light, for behind things on show."""
    n = 256
    x, y = grid(n, n)
    r = np.hypot(x - n / 2, y - n / 2) / (n / 2)
    save("UiSpot", (1.0, 1.0, 1.0), np.clip(1 - r, 0, 1) ** 1.8)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    plate()
    frame()
    rim()
    button()
    button("UiButtonDown", sunk=15)
    well()
    tube()
    hazard()
    single_bolt()
    shadow()
    glow()
    spot()
