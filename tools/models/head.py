"""Sculpts the head as a solid, then writes it with expressions and face shapes as blend shapes.

Blender -b --factory-startup -P head.py -- <output folder>
Measurements are in millimeters: x to the side, y up from the base of the skull, f forward.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy
import numpy as np
import openvdb

import cloth
import rig
from noise import noise

EYE = np.array([31.5, 148.0, 70.5])
BALL = 12.0
STEP = 1.1
LOW, HIGH = np.array([0.0, -105.0, -112.0]), np.array([92.0, 274.0, 124.0])
EXPRESSIONS = ["blink", "jaw", "smile", "frown"]
FACES = ["broad", "nose", "soft", "full", "age"]


# --- the solid -----------------------------------------------------------------------------------

class Clay:
    """A distance field that shapes are smoothly added to and carved from."""

    def __init__(self):
        axes = [np.arange(LOW[i], HIGH[i], STEP, dtype="f4") for i in range(3)]
        self.axes = axes
        self.field = np.full([len(a) for a in axes], 60.0, "f4")

    def work(self, center, reach, distance, blend, carve=False):
        """Applies a shape inside the box around it."""
        center, reach = np.asarray(center, float), np.asarray(reach, float) + blend * 2.5 + 6
        cut = []
        for i, a in enumerate(self.axes):
            lo, hi = np.searchsorted(a, [center[i] - reach[i], center[i] + reach[i]])
            cut.append(slice(lo, hi))
        if any(c.stop <= c.start for c in cut):
            return
        x, y, f = np.meshgrid(*[a[c] for a, c in zip(self.axes, cut)], indexing="ij", sparse=True)
        d = distance(x, y, f).astype("f4")
        old = self.field[tuple(cut)]
        if carve:
            h = np.clip(0.5 - 0.5 * (old + d) / blend, 0, 1)
            self.field[tuple(cut)] = old + (-d - old) * h + blend * h * (1 - h)
        else:
            h = np.clip(0.5 + 0.5 * (old - d) / blend, 0, 1)
            self.field[tuple(cut)] = old + (d - old) * h - blend * h * (1 - h)

    def egg(self, at, size, blend, carve=False, tilt=0.0, yaw=0.0):
        at, size = np.array(at, float), np.array(size, float)
        c, s, cy, sy = np.cos(tilt), np.sin(tilt), np.cos(yaw), np.sin(yaw)

        def distance(x, y, f):
            px, py, pf = x - at[0], y - at[1], f - at[2]
            py, pf = c * py + s * pf, -s * py + c * pf
            px, pf = cy * px + sy * pf, -sy * px + cy * pf
            k0 = np.sqrt((px / size[0]) ** 2 + (py / size[1]) ** 2 + (pf / size[2]) ** 2)
            k1 = np.sqrt((px / size[0] ** 2) ** 2 + (py / size[1] ** 2) ** 2 + (pf / size[2] ** 2) ** 2)
            return k0 * (k0 - 1) / np.maximum(k1, 1e-6)
        self.work(at, [size.max()] * 3, distance, blend, carve)

    def rod(self, path, sizes, blend, carve=False):
        path = np.array(path, float)
        sizes = np.interp(np.linspace(0, 1, len(path)), np.linspace(0, 1, len(sizes)), sizes)

        def distance(x, y, f):
            best = None
            for a, b, ra, rb in zip(path[:-1], path[1:], sizes[:-1], sizes[1:]):
                way = b - a
                t = np.clip(((x - a[0]) * way[0] + (y - a[1]) * way[1] + (f - a[2]) * way[2]) / (way @ way), 0, 1)
                d = np.sqrt((x - a[0] - way[0] * t) ** 2 + (y - a[1] - way[1] * t) ** 2 + (f - a[2] - way[2] * t) ** 2) - (ra + (rb - ra) * t)
                best = d if best is None else np.minimum(best, d)
            return best
        middle = (path.min(0) + path.max(0)) / 2
        self.work(middle, (path.max(0) - path.min(0)) / 2 + sizes.max(), distance, blend, carve)


def lid_edges(x):
    """Height of the upper and lower lid edge at a distance from the nose."""
    t = np.clip((x - 16.8) / 29.4, 0, 1)
    base = 146.2 + 2.6 * t
    return base + 6.1 * np.clip(np.sin(np.pi * t ** 0.86), 0, 1) ** 0.85, base - 4.3 * np.clip(np.sin(np.pi * t ** 1.15), 0, 1) ** 0.9


def mouth_line(x):
    return 79.0 - 1.1 * np.exp(-(x / 5.0) ** 2) + 0.9 * np.exp(-((x - 11) / 7.0) ** 2) - 0.0006 * x ** 2


def curve(points, n=14):
    """A smooth path through a few points."""
    points = np.array(points, float)
    t, k = np.linspace(0, len(points) - 1, n), np.arange(len(points))
    out = np.stack([np.interp(t, k, points[:, c]) for c in range(3)], 1)
    for _ in range(4):
        out[1:-1] = 0.5 * out[1:-1] + 0.25 * (out[:-2] + out[2:])
    return out


def sculpt():
    c = Clay()
    # Skull and face mass.
    c.egg([0, 184, -9], [73.5, 81, 92], 1)
    c.egg([0, 172, 30], [63, 62, 55], 20)
    c.egg([0, 118, 22], [55, 86, 63], 20)
    c.egg([0, 150, -40], [64, 62, 58], 22)
    # Neck: the throat, the two long muscles, the windpipe, and the back.
    c.rod([[0, -120, -12], [0, -40, -12], [0, 30, -16], [0, 90, -24]], [56, 50, 46, 43], 16)
    c.rod([[45, 92, -16], [35, 30, 2], [18, -45, 28], [8, -92, 38]], [7, 9, 8, 7], 14)
    c.egg([0, 4, 29], [9, 13, 8], 10)
    c.rod([[20, 100, -60], [22, 20, -44], [40, -80, -40]], [18, 17, 22], 20)
    # Jaw, chin, cheekbones.
    c.rod(curve([[53, 106, 0], [47, 70, 12], [31, 50, 48], [13, 42, 74]]), [8, 11, 11, 12], 17)
    c.egg([0, 43, 77], [18, 13, 13.5], 10)
    c.egg([7, 41, 79], [9, 9, 9], 7)
    c.rod(curve([[62, 133, 4], [58, 129, 34], [43, 124, 62]]), [5, 9, 12], 18)
    c.egg([33, 106, 62], [18, 22, 18], 18)
    c.egg([45, 86, 34], [12, 26, 22], 20)
    c.egg([30, 76, 60], [16, 22, 17], 18)
    c.egg([17, 116, 78], [11, 20, 10], 12)
    # Forehead, brow, temples.
    c.egg([24, 196, 62], [24, 20, 17], 20)
    c.rod(curve([[7, 165, 82], [22, 170, 82], [40, 168, 71], [52, 158, 54]]), [7.5, 8, 7.5, 6], 9)
    c.egg([0, 166, 83], [11, 10, 8], 8)
    c.egg([76, 170, 42], [10, 20, 20], 16, True)
    # Eye sockets, then lids wrapped around the eyeball.
    c.egg([30, 149, 92], [18.5, 12.5, 15], 9, True)
    c.egg([17, 149, 86], [6, 8, 8], 6, True)
    c.egg([EYE[0], EYE[1], EYE[2]], [BALL + 1.9] * 3, 4.5)
    c.rod(curve([[18, 153, 79], [27, 159.5, 81.5], [39, 158, 77.5], [48, 150.5, 67]]), [2.2, 3.4, 3.2, 2.2], 4)
    c.rod(curve([[19, 141.5, 79], [30, 136.5, 80.5], [42, 139.5, 74]]), [2.2, 3.0, 2.2], 5)
    c.rod(curve([[17.5, 155.6, 84], [28, 157.6, 86.5], [40, 156, 82], [47, 151.5, 72]]), [0.9, 1.0, 1.0, 0.7], 2.2, True)
    # Nose.
    c.rod(curve([[0, 154, 84], [0, 140, 89], [0, 124, 97], [0, 108, 105]]), [6.2, 6.0, 7.2, 8.6], 7)
    c.rod([[5, 142, 83], [9, 118, 89]], [5, 7.5], 10)
    c.egg([0, 105.5, 107], [8.2, 8, 8.5], 5)
    c.egg([4, 105, 108], [5.2, 5.6, 6], 4)
    c.egg([11, 103, 97.5], [6.4, 7.0, 9.5], 6.5)
    c.rod([[0, 98.5, 106], [0, 96.5, 96]], [3.4, 3.8], 3)
    c.rod(curve([[17.5, 109, 93], [19.5, 102, 91], [16, 96, 92]]), [0.5, 0.7, 0.5], 3.5, True)
    c.rod([[5.6, 92, 106], [6.6, 98, 101], [6.2, 106, 95]], [2.7, 3.1, 2.4], 1.4, True)
    # Mouth: the curve over the teeth, the lips, and the grooves around them.
    c.egg([0, 80, 72], [31, 22, 21.5], 13)
    c.rod(curve([[0, 83.8, 92.6], [5, 85.0, 92.6], [14, 83.3, 89.4], [25, 79.0, 80.5]]), [3.3, 3.5, 3.1, 1.4], 2.6)
    c.egg([0, 84.2, 94], [3.2, 2.8, 3], 2)
    c.rod(curve([[0, 73.6, 91.2], [7, 73.7, 91.2], [16, 75.0, 87.2], [24, 77.8, 80.8]]), [4.3, 4.5, 3.6, 1.4], 2.6)
    c.rod([[0, 96, 99], [0, 88.8, 97.8]], [1.7, 2.1], 2.4, True)
    c.egg([0, 62.5, 96], [17, 4.6, 8], 7, True)
    c.egg([28.5, 77.5, 86], [2.6, 3.8, 3], 5, True)
    c.rod(curve([[18, 103, 94], [26, 92, 90], [33, 79, 80]]), [1.0, 1.4, 0.9], 6, True)
    # The gap between the lips opens into the mouth.
    slit = lambda x, y, f: np.maximum(np.maximum(np.abs(y - mouth_line(x)) - 0.62, x - 24.0), np.maximum(60 - f, f - 110))
    c.work([12, 79, 84], [15, 5, 26], slit, 0.5, True)
    c.egg([0, 78, 62], [24, 11, 22], 1.5, True)
    # The eye opening, cut with the thickness of a lid.
    c.egg(EYE, [BALL + 0.25] * 3, 0.5, True)

    def almond(x, y, f):
        up, down = lid_edges(x)
        return np.maximum(np.maximum(y - up, down - y), np.maximum(np.maximum(16.8 - x, x - 46.2), 70 - f))
    c.work([31.5, 148, 84], [17, 9, 16], almond, 0.5, True)
    c.rod([[15.6, 146.3, 79.5], [18.5, 146.6, 80.8]], [1.0, 1.3], 1.5)
    ear(c)
    return c


def ear(c):
    """An ear leaning back, standing off the skull."""
    def at(u, v, out):
        # u runs forward, v up, out away from the head.
        lean = 0.2
        uu, vv = u * np.cos(lean) + v * np.sin(lean) * -1, v * np.cos(lean) + u * np.sin(lean)
        return [69.0 + out * 0.8 - uu * 0.36, 137 + vv, -9 + uu]
    c.egg(at(-1, 0, 3.5), [5.0, 27, 15], 6, yaw=-0.42, tilt=-0.2)
    helix = [at(7, 4, 4), at(11, 14, 6.5), at(6, 26, 8.5), at(-6, 30, 9.5), at(-15, 23, 10.5), at(-17.5, 8, 11), at(-14.5, -8, 10), at(-8, -19, 7.5)]
    c.rod(curve(helix, 30), [2.4, 2.9, 3.0, 2.9, 2.7, 2.3], 2.0)
    c.egg(at(-1.5, -24, 5.5), [3.8, 8.0, 7.0], 4)
    c.rod(curve([at(-5, 19, 7), at(-10.5, 10, 8), at(-10, -4, 8), at(-3, -13, 7)], 18), [2.2, 2.8, 2.9, 2.4], 2.4)
    c.egg(at(-0.5, 1, 9.5), [6.5, 10.5, 7.5], 2.2, True, yaw=-0.42, tilt=-0.2)
    c.rod(curve([at(-13.5, 20, 11.5), at(-14.5, 6, 11.5), at(-12, -8, 10.5)], 14), [1.0, 1.3, 0.9], 1.6, True)
    c.egg(at(8.5, -2, 5), [3.4, 5.5, 3.6], 2.5)
    c.egg(at(3.5, -3, 4), [4, 4, 4], 1.5, True)


def to_mesh(clay):
    field = np.concatenate([clay.field[:0:-1], clay.field])
    start = np.array([-(clay.field.shape[0] - 1) * STEP, LOW[1], LOW[2]])
    grid = openvdb.FloatGrid(60.0)
    grid.copyFromArray(field)
    points, triangles, quads = grid.convertToPolygons(isovalue=0.0, adaptivity=0.0)
    points = points * STEP + start
    faces = np.concatenate([triangles.reshape(-1, 3), quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]]).astype(int)
    return points, faces


# --- expressions and face shapes, as movements of points ------------------------------------------

def hill(p, x, y, wide, tall):
    return np.exp(-((np.abs(p[:, 0]) - x) / wide) ** 2 - ((p[:, 1] - y) / tall) ** 2)


def ahead(p, low=20, high=60):
    return rig.smooth(low, high, p[:, 2])


def move(p, name):
    """Where the points go when a blend shape is fully on. `p` is (x, y, f) in millimeters."""
    q = p.copy()
    side = np.sign(p[:, 0]) + (p[:, 0] == 0)
    x = np.abs(p[:, 0])
    if name == "blink":
        dy, df = p[:, 1] - EYE[1], p[:, 2] - EYE[2]
        angle, r = np.arctan2(dy, df), np.hypot(dy, df)
        up, down = lid_edges(x)
        shell = np.sqrt((BALL + 1.0) ** 2 - np.clip(x - EYE[0], -11.5, 11.5) ** 2)
        high, low = np.arcsin(np.clip((up - EYE[1]) / shell, -1, 1)), np.arcsin(np.clip((down - EYE[1]) / shell, -1, 1))
        meet = low + 0.12 * (high - low)
        whole = np.linalg.norm(np.stack([x, p[:, 1], p[:, 2]], 1) - EYE, axis=1)
        near = rig.smooth(BALL + 8, BALL + 2.6, whole) * (df > 0) * rig.smooth(14.5, 17.5, x) * rig.smooth(49.5, 46, x)
        middle = (high + low) / 2
        top = near * rig.smooth(1.15, 0.0, (angle - high) / 0.75) * (angle > middle)
        bottom = near * rig.smooth(1.15, 0.0, (low - angle) / 0.6) * (angle <= middle)
        turn = angle - top * (high - meet) + bottom * (meet - low)
        q[:, 1], q[:, 2] = EYE[1] + r * np.sin(turn), EYE[2] + r * np.cos(turn)
    elif name == "jaw":
        below = p[:, 1] < mouth_line(x)
        lips = rig.smooth(30, 23, x) * ahead(p, 48, 66)
        soft = rig.smooth(106, 58, p[:, 1])
        w = (lips * below + (1 - lips) * soft) * rig.smooth(-8, 22, p[:, 2] + 0.35 * (p[:, 1] - 50))
        w *= rig.smooth(8, 34, p[:, 1] + 0.35 * (p[:, 2] - 60))
        a = 0.27 * w
        dy, df = p[:, 1] - 116, p[:, 2] - 2
        q[:, 1], q[:, 2] = 116 + dy * np.cos(a) - df * np.sin(a), 2 + df * np.cos(a) + dy * np.sin(a)
        q[:, 0] -= side * 1.8 * w * hill(p, 26, 78, 9, 14)
        q[:, 1] += ahead(p) * 1.6 * hill(p, 28, 172, 24, 9)
    elif name == "smile":
        corner = hill(p, 25, 79, 12, 13) * ahead(p)
        lips = hill(p, 0, 79, 24, 10) * ahead(p)
        cheek = hill(p, 40, 110, 20, 17) * ahead(p)
        q[:, 0] += side * (5.2 * corner + 1.2 * cheek)
        q[:, 1] += 5.8 * corner + 4.0 * cheek - 0.6 * lips + 1.5 * hill(p, 31, 140, 14, 6) * ahead(p)
        q[:, 2] += -3.4 * corner + 2.8 * cheek - 1.3 * lips
        q[:, 2] -= 1.8 * np.exp(-((x - 33 + (p[:, 1] - 84) * 0.35) / 4.5) ** 2 - ((p[:, 1] - 88) / 15) ** 2) * ahead(p)
    elif name == "frown":
        inner = hill(p, 13, 170, 11, 9) * ahead(p)
        brow = hill(p, 28, 170, 20, 8) * ahead(p)
        q[:, 1] -= 4.8 * inner + 2.4 * brow
        q[:, 0] -= side * 2.6 * inner
        q[:, 2] += 2.0 * inner
        q[:, 2] -= 1.9 * np.exp(-((x - 4.2) / 1.9) ** 2 - ((p[:, 1] - 170) / 9) ** 2) * ahead(p)
        q[:, 1] -= 2.6 * hill(p, 25, 78, 9, 9) * ahead(p)
        q[:, 1] += 1.6 * hill(p, 13, 104, 8, 10) * ahead(p)
    elif name == "broad":
        face = rig.smooth(185, 120, p[:, 1]) * rig.smooth(-60, 0, p[:, 1])
        q[:, 0] += p[:, 0] * (0.06 * face + 0.1 * np.exp(-((p[:, 1] - 62) / 26) ** 2) * ahead(p, -20, 15))
        q[:, 1] -= 2.5 * hill(p, 0, 42, 30, 20) * ahead(p)
        q[:, 2] += 2.5 * hill(p, 0, 42, 22, 16) * ahead(p) + 2.0 * hill(p, 25, 169, 24, 9) * ahead(p)
    elif name == "nose":
        n = hill(p, 0, 112, 19, 24) * ahead(p, 70, 88)
        q[:, 2] += 5.0 * hill(p, 0, 124, 8, 17) * ahead(p, 70, 88) + 2.2 * n
        q[:, 1] -= 3.0 * hill(p, 0, 103, 16, 9) * ahead(p, 70, 88)
        q[:, 0] += p[:, 0] * 0.16 * n
    elif name == "soft":
        # A gentler build: smaller jaw, brow, nose, and throat, with fuller lips.
        q[:, 0] -= p[:, 0] * (0.085 * np.exp(-((p[:, 1] - 58) / 24) ** 2) * ahead(p, -20, 15) + 0.13 * rig.smooth(40, 0, p[:, 1]))
        q[:, 2] -= 3.0 * hill(p, 24, 169, 24, 9) * ahead(p) + 2.4 * hill(p, 0, 112, 14, 16) * ahead(p, 72, 90) + 3.5 * hill(p, 0, 4, 14, 17) * (p[:, 2] > 10)
        q[:, 0] -= p[:, 0] * 0.12 * hill(p, 12, 102, 9, 10) * ahead(p, 70, 88)
        q[:, 1] += 2.6 * hill(p, 28, 174, 24, 8) * ahead(p) + 1.8 * hill(p, 0, 42, 20, 14) * ahead(p)
        q[:, 2] += 1.5 * hill(p, 0, 79, 15, 9) * ahead(p)
        q[:, 1] += hill(p, 0, 79, 18, 9) * ahead(p) * np.where(p[:, 1] > mouth_line(x), 0.9, -1.0) * rig.smooth(0, 4, np.abs(p[:, 1] - mouth_line(x)))
        q[:, 2] += 1.5 * hill(p, 42, 118, 15, 14) * ahead(p)
    elif name == "full":
        q[:, 0] += side * (4.5 * hill(p, 46, 88, 20, 26) * ahead(p, -10, 25) + 3.5 * hill(p, 46, 30, 22, 26))
        q[:, 2] += 3.0 * hill(p, 34, 98, 18, 20) * ahead(p)
        q[:, 1] -= 5.0 * hill(p, 12, 26, 32, 16) * (p[:, 2] > 15)
        q[:, 2] += 4.0 * hill(p, 0, 22, 30, 14) * (p[:, 2] > 15)
    elif name == "age":
        q[:, 2] -= 2.1 * np.exp(-((x - 30 + (p[:, 1] - 86) * 0.5) / 3.2) ** 2 - ((p[:, 1] - 88) / 15) ** 2) * ahead(p)
        q[:, 2] -= 3.2 * hill(p, 38, 92, 13, 16) * ahead(p) + 2.0 * hill(p, 60, 165, 12, 16) * ahead(p, 10, 40)
        q[:, 2] += 1.7 * hill(p, 30, 136, 11, 3.6) * ahead(p)
        q[:, 2] -= 1.3 * np.exp(-((x - 30) / 14) ** 2 - ((p[:, 1] - 131) / 2.6) ** 2) * ahead(p)
        for y in (184, 192, 200):
            q[:, 2] -= 0.9 * np.exp(-((p[:, 1] - y - 1.5 * np.cos(x / 14)) / 1.5) ** 2) * rig.smooth(46, 30, x) * ahead(p)
        q[:, 1] -= 2.5 * hill(p, 40, 56, 12, 12) * ahead(p, 0, 30)
    return q


# --- color ---------------------------------------------------------------------------------------

def paint(p):
    """Tint of the skin in RGB. Alpha marks where a beard grows."""
    x = np.abs(p[:, 0])
    tone = np.ones((len(p), 4))

    def tint(amount, color):
        a = np.clip(amount, 0, 1)[:, None]
        tone[:, :3] = tone[:, :3] * (1 - a) + tone[:, :3] * np.array(color) * a
    blotch = noise(p, 0.09, 1) * 0.6 + noise(p, 0.25, 2) * 0.4
    tint(0.4 * blotch, (1.0, 0.86, 0.82))
    tint((0.55 * hill(p, 40, 112, 17, 15) + 0.75 * hill(p, 0, 106, 15, 10) + 0.4 * hill(p, 0, 46, 14, 9)) * ahead(p) * (0.5 + blotch), (1.0, 0.76, 0.7))
    tint(0.6 * (x > 69) * rig.smooth(100, 110, p[:, 1]) * rig.smooth(175, 165, p[:, 1]), (1.0, 0.72, 0.66))
    tint(0.6 * hill(p, 30, 138, 14, 5) * ahead(p), (0.84, 0.72, 0.76))
    tint(0.55 * hill(p, 30, 154, 15, 6) * ahead(p), (0.88, 0.74, 0.7))
    up, down = lid_edges(x)
    rim = np.minimum(np.abs(p[:, 1] - up), np.abs(p[:, 1] - down))
    tint(0.75 * rig.smooth(2.0, 0.3, rim) * (x > 16) * (x < 47) * (p[:, 2] > 72) * (np.linalg.norm(np.stack([x, p[:, 1], p[:, 2]], 1) - EYE, axis=1) < BALL + 3), (0.72, 0.45, 0.42))
    line = mouth_line(x)
    shape = np.sqrt(np.clip(1 - (x / 25.5) ** 2, 0, 1))
    bow = 6.4 + 1.3 * np.exp(-((x - 5) / 4.5) ** 2) - 1.0 * np.exp(-(x / 2.2) ** 2)
    upper = rig.smooth(bow * shape + 0.5, bow * shape - 0.7, p[:, 1] - line) * (p[:, 1] >= line)
    lower = rig.smooth(8.4 * shape + 0.5, 8.4 * shape - 0.9, line - p[:, 1]) * (p[:, 1] < line)
    lips = (upper + lower) * ahead(p, 70, 78) * (x < 26)
    tint(0.95 * lips * (0.8 + 0.4 * noise(p * [3.0, 0.5, 1], 0.5, 3)), (0.8, 0.47, 0.45))
    inside = rig.smooth(81, 76, p[:, 2]) * (np.abs(p[:, 1] - 78) < 13) * (x < 27) * (p[:, 2] > 36)
    buried = np.linalg.norm((np.stack([x, p[:, 1], p[:, 2]], 1) - [0, 78, 62]) / [24, 11, 22], axis=1) < 1.1
    tint(inside * buried, (0.32, 0.1, 0.1))
    nostril = np.exp(-((x - 6.2) / 3.4) ** 2 - ((p[:, 1] - 99) / 5) ** 2 - ((p[:, 2] - 99) / 6) ** 2)
    tint(nostril * 0.7, (0.5, 0.25, 0.22))
    mole = noise(p, 0.8, 9)
    tint(0.5 * rig.smooth(0.9, 0.96, mole) * ahead(p), (0.72, 0.55, 0.46))
    chin = rig.smooth(97, 88, p[:, 1] + np.clip(x - 30, 0, 99) * -0.55) * rig.smooth(8, 30, p[:, 1]) * ahead(p, -5, 18)
    tone[:, 3] = np.clip(chin * (1 - lips) * (1 - inside), 0, 1)
    return tone


def scalp(p):
    """1 where hair grows from the head, fading at the hairline."""
    x = np.abs(p[:, 0])
    line = 207 - 0.0045 * x ** 2 + 2.0 * np.sin(x / 7)
    front = rig.smooth(line - 3, line + 5, p[:, 1]) * (p[:, 2] > 10)
    beside = rig.smooth(24, 14, p[:, 2] + (150 - p[:, 1]) * -0.25) * rig.smooth(128, 140, p[:, 1] + 0.35 * (p[:, 2] + 10)) * (p[:, 2] <= 30)
    behind = rig.smooth(88, 102, p[:, 1]) * rig.smooth(-22, -32, p[:, 2])
    around_ear = (x > 68) & (np.abs(p[:, 1] - 137) < 31) & (np.abs(p[:, 2] + 9) < 18)
    return np.clip(np.maximum(np.maximum(front, beside), behind), 0, 1) * ~around_ear


# --- assembling ----------------------------------------------------------------------------------

def to_world(p):
    """From head millimeters to the game's meters."""
    return np.stack([p[:, 0], p[:, 1], -p[:, 2]], 1) / 1000.0 + rig.BIND[2][:3, 3]


def piece(name, p, faces, moved=None, double=False, colors=None, uv2=None, uv=None, normals=None, weights=None):
    """`moved` gives the position of every point for each blend shape."""
    faces = faces[:, ::-1]
    base = to_world(p)
    normals = rig.normals_of(base, faces) if normals is None else normals
    shapes = {}
    for key in EXPRESSIONS + FACES:
        q = move(p, key) if moved is None else moved(key)
        there = to_world(q)
        shapes[key] = (there, rig.normals_of(there, faces) - rig.normals_of(base, faces) + normals)
    if weights is None:
        weights = np.zeros((len(p), len(rig.BONES)))
        neck = rig.smooth(-72, 42, p[:, 1])
        weights[:, 2], weights[:, 1] = neck, 1 - neck
    if uv is None:
        uv = np.stack([np.arctan2(p[:, 0], p[:, 2] + 10) * 0.075, p[:, 1] / 1000], 1)
    return dict(name=name, points=base, faces=faces, normals=normals, weights=weights, uv=uv, uv2=np.zeros((len(p), 2)) if uv2 is None else uv2,
                colors=np.ones((len(p), 4)) if colors is None else colors, shapes=shapes, double=double)


def ball(center, size, n=18, m=24):
    a, b = np.meshgrid(np.linspace(0, np.pi, n), np.linspace(0, 2 * np.pi, m, endpoint=False), indexing="ij")
    p = np.stack([np.sin(a) * np.cos(b), np.sin(a) * np.sin(b), np.cos(a)], 2).reshape(-1, 3)
    faces = [f for i in range(n - 1) for k in range(m) for f in ([i * m + k, (i + 1) * m + k, (i + 1) * m + (k + 1) % m], [i * m + k, (i + 1) * m + (k + 1) % m, i * m + (k + 1) % m])]
    return p * size + center, np.array(faces), p


def main(folder):
    cloth.clear()
    points, faces = to_mesh(sculpt())
    # Keep the largest connected shell.
    thing = cloth.add_object("head", points / 1000, faces)
    cloth.activate(thing)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    relax = thing.modifiers.new("relax", "SMOOTH")
    relax.factor, relax.iterations = 0.5, 2
    bpy.ops.object.modifier_apply(modifier="relax")
    fine, fine_faces = cloth.read_points(thing) * 1000, cloth.read_faces(thing)
    fine_normals = rig.normals_of(fine, fine_faces)
    print("sculpted", len(fine))
    group = thing.vertex_groups.new(name="coarse")
    plain = 1 - np.clip(ahead(fine, 30, 60) * rig.smooth(35, 45, fine[:, 1]) * rig.smooth(185, 170, fine[:, 1]) + 0.55 * (np.abs(fine[:, 0]) > 68), 0, 0.72)
    for value in np.unique(np.round(plain, 1)):
        group.add(np.nonzero(np.round(plain, 1) == value)[0].tolist(), float(max(value, 0.05)), "REPLACE")
    less = thing.modifiers.new("less", "DECIMATE")
    less.ratio, less.vertex_group, less.vertex_group_factor = 28000 / len(fine_faces), "coarse", 1.0
    bpy.ops.object.modifier_apply(modifier="less")
    p, f = cloth.read_points(thing) * 1000, cloth.read_faces(thing)
    # Shade with the normals of the full sculpture.
    from mathutils import kdtree
    tree = kdtree.KDTree(len(fine))
    for i, v in enumerate(fine):
        tree.insert(v, i)
    tree.balance()
    normals = np.array([fine_normals[[i for _, i, _ in tree.find_n(v, 4)]].mean(0) for v in p])
    normals /= np.linalg.norm(normals, axis=1, keepdims=True)
    n = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])
    if (n * normals[f[:, 0]]).sum() < 0:
        f = f[:, ::-1]
    grown = scalp(p)
    oil = np.clip(0.9 * hill(p, 0, 110, 16, 18) + 0.5 * hill(p, 0, 190, 34, 16) + 0.9 * hill(p, 0, 74, 14, 5), 0, 1) * ahead(p)
    parts = [piece("skin", p, f, colors=paint(p), uv2=np.stack([grown, oil], 1), normals=normals * [1, 1, -1])]
    eyes = []
    for side in (-1, 1):
        q, g, unit = ball(EYE * [side, 1, 1], BALL)
        cornea = np.clip(unit[:, 2] - 0.86, 0, 1) * 7.0
        q = q + unit * cornea[:, None]
        eyes.append((q, g, unit))
    q = np.concatenate([e[0] for e in eyes])
    g = np.concatenate([eyes[0][1], eyes[1][1] + len(eyes[0][0])])
    unit = np.concatenate([e[2] for e in eyes])
    still = lambda key: q
    parts.append(piece("eye", q, g, still, uv=unit[:, :2] * 0.5 + 0.5, uv2=np.stack([unit[:, 2], np.zeros(len(unit))], 1)))
    parts.append(teeth())
    parts.append(fringe())
    rig.write_glb(os.path.join(folder, "head.glb"), parts, EXPRESSIONS + FACES)
    print("DONE head triangles", sum(len(x["faces"]) for x in parts))
    np.savez_compressed(os.path.join(folder, "..", "..", "tools", "models", "head.cache.npz"), p=p, normals=normals, scalp=grown, f=f)


def teeth():
    points, faces, lower = [], [], []
    for row, (y, tall) in enumerate(((82.0, 8.5), (74.5, 7.5))):
        for side in (-1, 1):
            at = 0.0
            for i, wide in enumerate((8.4, 6.6, 7.4, 7.0, 7.0, 9.0) if row == 0 else (5.6, 6.0, 6.8, 7.0, 7.0, 9.0)):
                a = (at + wide / 2) / 25.0
                at += wide
                center = np.array([side * 24 * np.sin(a) * 0.92, y, 47 + 27.0 * np.cos(a) - row * 2.0])
                q, g, _ = ball([0, 0, 0], np.array([wide * 0.54, tall * 0.62, 4.0]), 9, 12)
                q = np.sign(q) * np.abs(q / [wide * 0.54, tall * 0.62, 4.0]) ** 0.7 * [wide * 0.5, tall * 0.56, 3.0]
                c, s = np.cos(side * a), np.sin(side * a)
                q = np.stack([c * q[:, 0] + s * q[:, 2], q[:, 1], -s * q[:, 0] + c * q[:, 2]], 1) + center
                faces.append(g + sum(len(z) for z in points))
                points.append(q)
                lower += [row] * len(q)
    p, lower = np.concatenate(points), np.array(lower)[:, None]

    def moved(key):
        if key != "jaw":
            return p
        probe = np.array([[0, 60.0, 84.0]])
        a = 0.27
        dy, df = p[:, 1] - 116, p[:, 2] - 2
        open_ = np.stack([p[:, 0], 116 + dy * np.cos(a) - df * np.sin(a), 2 + df * np.cos(a) + dy * np.sin(a)], 1)
        return p * (1 - lower) + open_ * lower
    tone = np.ones((len(p), 4)) * [0.86, 0.8, 0.68, 0]
    gum = rig.smooth(0.25, 0.5, np.abs(p[:, 1] - np.where(lower[:, 0] == 1, 74.5, 82.0)) / 8.0) * np.where(lower[:, 0] == 1, p[:, 1] < 74.5, p[:, 1] > 82.0)
    tone[:, :3] = tone[:, :3] * (1 - 0.6 * gum[:, None]) + gum[:, None] * 0.6 * np.array([0.5, 0.2, 0.2])
    return piece("teeth", p, np.concatenate(faces), moved, colors=tone)


def hair_card(root, way, length, width, bend, side, n=4):
    """A tapering ribbon of points from a root."""
    line = [root]
    for i in range(n):
        way = way + bend / n
        way = way / np.linalg.norm(way)
        line.append(line[-1] + way * length / n)
    line = np.array(line)
    size = width * 0.5 * np.array([1.0, 1.0, 0.8, 0.5, 0.12])[:n + 1]
    return np.stack([line - side * size[:, None], line + side * size[:, None]], 1).reshape(-1, 3)


def fringe():
    """Eyebrows and lashes, which ride on the skin through every expression."""
    dice = np.random.default_rng(5)
    cards, roots, facing = [], [], []
    for side in (-1, 1):
        for _ in range(330):
            t = dice.random() ** 0.9
            x = 10.5 + 39 * t
            y = 168.5 + 5.2 * np.sin(np.pi * min(t * 0.78 + 0.1, 1)) - 4.0 * t ** 3
            thick = 3.4 * (1 - 0.72 * t) * min(1, t * 9 + 0.35)
            off = (dice.random() - 0.5) * 2 * thick
            f = surface_at(x, y + off)
            out = surface_normal(x, y + off)
            lean = np.array([0.35 + 0.75 * t, (0.95 - 1.5 * t) - 0.1 * off, 0.0])
            lean -= out * (lean @ out)
            lean /= np.linalg.norm(lean)
            root = np.array([x, y + off, f]) + out * 0.15
            card = hair_card(root, lean + out * 0.22, 5.2 + 3.2 * dice.random(), 0.34, out * -0.35 + [0.25, -0.2, 0], np.cross(lean, out))
            cards.append(card * [side, 1, 1])
            roots.append(np.repeat([root * [side, 1, 1]], len(card), 0))
            facing.append(np.repeat([out * [side, 1, 1]], len(card), 0))
        for top, count, reach in ((True, 105, 8.6), (False, 60, 4.6)):
            for i in range(count):
                x = 18.5 + 26.5 * (i + dice.random()) / count
                up, down = lid_edges(np.array([x]))
                y = up[0] if top else down[0]
                r = BALL + 1.5
                f = EYE[2] + np.sqrt(max(r ** 2 - (x - EYE[0]) ** 2 - (y - EYE[1]) ** 2, 1))
                out = np.array([(x - EYE[0]) * 0.9, 0, f - EYE[2]])
                out /= np.linalg.norm(out)
                way = out + [0, -0.12 if top else -0.5, 0]
                long = reach * (0.65 + 0.5 * (x - 18) / 27) * (0.75 + 0.4 * dice.random())
                root = np.array([x, y, f - 0.3])
                card = hair_card(root, way / np.linalg.norm(way), long, 0.3, np.array([0, 1.25 if top else -0.35, 0]), np.array([0.94, 0, -0.34 * np.sign(x - EYE[0])]))
                cards.append(card * [side, 1, 1])
                roots.append(np.repeat([root * [side, 1, 1]], len(card), 0))
                facing.append(np.repeat([out * [side, 1, 1]], len(card), 0))
    p, r = np.concatenate(cards), np.concatenate(roots)
    faces, base = [], 0
    for card in cards:
        for k in range(len(card) // 2 - 1):
            a = base + k * 2
            faces += [[a, a + 1, a + 3], [a, a + 3, a + 2]]
        base += len(card)
    uv = np.concatenate([np.stack([np.tile([0.0, 1.0], len(c) // 2), np.repeat(np.linspace(0, 1, len(c) // 2), 2)], 1) for c in cards])
    return piece("fringe", p, np.array(faces), lambda key: p + move(r, key) - r, True, uv=uv, colors=np.ones((len(p), 4)), normals=np.concatenate(facing) * [1, 1, -1])


_clay = None


def surface_at(x, y):
    """How far forward the face is at a point seen from the front."""
    global _clay
    if _clay is None:
        _clay = sculpt()
    i, j = int(round((x - LOW[0]) / STEP)), int(round((y - LOW[1]) / STEP))
    column = _clay.field[i, j]
    k = np.nonzero(column < 0)[0][-1]
    a, b = column[k], column[k + 1]
    return _clay.axes[2][k] + STEP * a / (a - b)


def surface_normal(x, y):
    d = 1.2
    n = np.array([surface_at(x - d, y) - surface_at(x + d, y), surface_at(x, y - d) - surface_at(x, y + d), 2 * d])
    return n / np.linalg.norm(n)


if __name__ == "__main__":
    main(sys.argv[-1])
