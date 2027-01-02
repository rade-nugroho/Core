import numpy as np


def noise(p, scale, seed=0):
    """Smooth value noise in three dimensions."""
    dice = np.random.default_rng(seed).random((32, 32, 32))
    q = p * scale + 100.0
    c = np.floor(q).astype(int)
    f = q - c
    f = f * f * (3 - 2 * f)
    total = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                part = np.abs(1 - dx - f[:, 0]) * np.abs(1 - dy - f[:, 1]) * np.abs(1 - dz - f[:, 2])
                total = total + part * dice[(c[:, 0] + dx) % 32, (c[:, 1] + dy) % 32, (c[:, 2] + dz) % 32]
    return total
