#!/usr/bin/env python3
"""Draws meshes/pictures/Smoke.png: one white puff for smoke, steam and dust.

Particles take their color in the game, so the picture is white with soft gray folds and
fades out toward an uneven edge. Needs numpy and Pillow: python3 scripts/make-smoke.py
"""
import os

import numpy as np
from PIL import Image

SIZE = 256
OUT = os.path.join(os.path.dirname(__file__), "..", "meshes", "pictures", "Smoke.png")

rng = np.random.default_rng(7)
y, x = np.mgrid[0:SIZE, 0:SIZE].astype(float)
light = np.full((SIZE, SIZE), 236.0)
alpha = np.zeros((SIZE, SIZE))
# Many soft balls over each other, lit from above.
for _ in range(170):
    angle, away = rng.uniform(0, 2 * np.pi), np.sqrt(rng.uniform()) * 84
    size = rng.uniform(16, 44)
    px, py = SIZE / 2 + np.cos(angle) * away, SIZE / 2 + np.sin(angle) * away
    near = np.clip(1 - np.hypot(x - px, y - py) / size, 0, 1)
    cover = 0.5 * near * near * (3 - 2 * near)
    shade = 246 - 34 * np.clip((y - py) / size + 0.2, 0, 1) - rng.uniform(0, 10)
    light = light * (1 - cover) + shade * cover
    alpha = alpha + (1 - alpha) * cover
# An uneven round edge that fades to nothing before the border of the picture.
turn, far = np.arctan2(y - SIZE / 2, x - SIZE / 2), np.hypot(x - SIZE / 2, y - SIZE / 2) / (SIZE / 2)
edge = 0.94 + sum(rng.uniform(0.01, 0.03) * np.sin(turn * n + rng.uniform(0, 6)) for n in range(2, 9))
fade = np.clip((edge - far) / 0.6, 0, 1)
alpha *= fade * fade * (3 - 2 * fade)
gray = np.clip(light, 0, 255).astype(np.uint8)
Image.fromarray(np.dstack([gray] * 3 + [(alpha * 255).astype(np.uint8)]), "RGBA").save(OUT)
