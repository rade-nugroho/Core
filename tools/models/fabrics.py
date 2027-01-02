"""Draws the eight fabrics of cloth.gdshader, one above the other. Red is height, green is tone, blue is roughness.

python3 fabrics.py <output.png>     (needs numpy and Pillow)
"""
import sys

import numpy as np
from PIL import Image

N = 512
Y, X = np.mgrid[0:N, 0:N] / N
dice = np.random.default_rng(1)


def grain(cells, octaves=4, stretch=(1, 1)):
    total, size = np.zeros((N, N)), 1.0
    for o in range(octaves):
        cx, cy = int(cells * 2 ** o * stretch[0]), int(cells * 2 ** o * stretch[1])
        grid = dice.random((cy, cx))
        u, v = X * cx, Y * cy
        i, j = np.floor(u).astype(int), np.floor(v).astype(int)
        f, g = u - i, v - j
        f, g = f * f * (3 - 2 * f), g * g * (3 - 2 * g)
        at = lambda a, b: grid[b % cy, a % cx]
        total += size * ((at(i, j) * (1 - f) + at(i + 1, j) * f) * (1 - g) + (at(i, j + 1) * (1 - f) + at(i + 1, j + 1) * f) * g)
        size *= 0.5
    return (total - total.min()) / np.ptp(total)


def weave(threads, step):
    """Warp over weft, where `step` shifts the pattern on each row: 1 is plain cloth, 3 is twill."""
    u, v = X * threads, Y * threads
    i, j = np.floor(u).astype(int), np.floor(v).astype(int)
    f, g = u - i, v - j
    period = 2 if step == 1 else 4
    over = ((i + j) % period) < (1 if step == 1 else 3)
    warp = np.sin(np.pi * f) * (0.55 + 0.45 * np.sin(np.pi * g))
    weft = np.sin(np.pi * g) * (0.55 + 0.45 * np.sin(np.pi * f))
    return np.where(over, warp, weft * 0.8), over


def leather():
    points = dice.random((900, 2))
    first, second = np.full((N, N), 9.0), np.full((N, N), 9.0)
    for px, py in points:
        dx, dy = np.abs(X - px), np.abs(Y - py)
        d = np.hypot(np.minimum(dx, 1 - dx), np.minimum(dy, 1 - dy))
        second = np.where(d < first, first, np.minimum(second, d))
        first = np.minimum(first, d)
    return np.clip((second - first) * 60, 0, 1) ** 0.6


def knit():
    columns, rows = 32, 40
    u, v = X * columns, Y * rows
    f = u - np.floor(u) - 0.5
    slant = v + np.abs(f) * 1.3
    g = slant - np.floor(slant)
    return np.clip(np.cos(f * np.pi) ** 0.4 * (0.35 + 0.65 * np.sin(np.pi * g)) * (1 - 0.6 * np.exp(-(f / 0.07) ** 2)), 0, 1)


soft, rough = grain(6), grain(40, 3)
plain, _ = weave(96, 1)
twill, over = weave(80, 3)
cells = leather()
grid = np.maximum(np.exp(-((X * 16 % 1 - 0.5) / 0.05) ** 2), np.exp(-((Y * 16 % 1 - 0.5) / 0.05) ** 2))
fuzz = grain(60, 3, (1, 0.4)) * 0.5 + grain(60, 3, (0.4, 1)) * 0.5
sheets = [
    (plain * 0.8 + rough * 0.2, 0.42 + 0.16 * soft, 0.82 + 0.1 * rough),
    (twill * 0.9 + rough * 0.1, np.where(over, 0.34, 0.74) * (0.8 + 0.4 * grain(50, 3, (1, 0.1))), 0.84 + 0.0 * X),
    (fuzz * 0.7 + plain * 0.3, 0.36 + 0.28 * fuzz, 0.94 + 0.0 * X),
    (knit() * 0.9 + rough * 0.1, 0.36 + 0.26 * knit(), 0.92 + 0.0 * X),
    (weave(128, 1)[0] * 0.35 + grid * 0.5 + soft * 0.15, 0.47 + 0.06 * grid, 0.42 + 0.14 * soft),
    (cells * 0.75 + soft * 0.25, 0.4 + 0.2 * soft * cells, 0.34 + 0.3 * soft),
    (rough * 0.5 + 0.25, 0.46 + 0.08 * soft, 0.72 + 0.12 * rough),
    (grain(4, 5, (1, 12)) * 0.4, 0.46 + 0.1 * soft, 0.28 + 0.2 * soft),
]
strip = np.concatenate([np.stack([np.clip(c, 0, 1) * np.ones((N, N)) for c in sheet], 2) for sheet in sheets])
Image.fromarray((strip * 255).astype("u1")).save(sys.argv[1])
