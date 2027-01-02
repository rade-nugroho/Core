"""Hair made of hundreds of cards that grow from the scalp of head.py, and a knitted cap.

Blender -b --factory-startup -P hair.py -- <output folder>     (after head.py)
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import numpy as np

import head
import rig

HERE = os.path.dirname(os.path.abspath(__file__))


class Skull:
    def __init__(self):
        clay = head.sculpt()
        self.field, self.axes = clay.field, clay.axes
        self.slope = np.stack(np.gradient(clay.field, head.STEP), 3)

    def look(self, p):
        q = np.array([abs(p[0]), p[1], p[2]])
        i = np.clip(np.round((q - head.LOW) / head.STEP).astype(int), 0, np.array(self.field.shape) - 1)
        return self.field[tuple(i)], self.slope[tuple(i)] * [np.sign(p[0]) or 1, 1, 1]

    def outside(self, p, gap):
        """Pushes a point out until it clears the head."""
        for _ in range(3):
            d, n = self.look(p)
            if d >= gap:
                break
            p = p + n / max(np.linalg.norm(n), 0.3) * (gap - d)
        return p


def grow(skull, roots, normals, flow, length, width, layer, dice, steps=8, cling=0.0):
    """One card for each root. `flow(point, t, root)` is the direction the hair wants to take."""
    cards, tones = [], []
    for root, out in zip(roots, normals):
        long = length(root) * (0.82 + 0.36 * dice.random())
        gap = layer * (0.5 + dice.random())
        at = root + out * 0.5
        way = out * 0.8 + flow(root, 0.0, root)
        line = [at - out * 1.5]
        for i in range(steps):
            t = (i + 1) / steps
            want = flow(at, t, root) + dice.normal(0, 0.07, 3)
            way = way / np.linalg.norm(way) * 0.45 + want / np.linalg.norm(want) * 0.55
            at = skull.outside(at + way / np.linalg.norm(way) * long / steps, 1.0 + gap * min(1, t * 2.5))
            away, out_here = skull.look(at)
            if cling and away > gap + 2:
                at = at - out_here / max(np.linalg.norm(out_here), 0.5) * (away - gap - 2) * cling
            line.append(at)
        line = np.array(line)
        along = np.gradient(line, axis=0)
        face = np.array([skull.look(p)[1] for p in line])
        face[line[:, 1] < 20] = [0, 0, -1]
        across = np.cross(along, face)
        across /= np.linalg.norm(across, axis=1, keepdims=True).clip(1e-6)
        turn = dice.normal(0, 0.35)
        lifted = np.cross(along / np.linalg.norm(along, axis=1, keepdims=True), across)
        across = across * np.cos(turn) + lifted * np.sin(turn)
        size = width * (0.7 + 0.6 * dice.random()) * 0.5 * np.interp(np.linspace(0, 1, len(line)), [0, 0.2, 0.7, 1], [0.75, 1, 0.85, 0.35])
        cards.append(np.stack([line - across * size[:, None], line + across * size[:, None]], 1).reshape(-1, 3))
        tones.append(dice.random())
    return cards, tones


def as_piece(cards, tones, name="hair"):
    points, faces, uv, uv2, base = np.concatenate(cards), [], [], [], 0
    for card, tone in zip(cards, tones):
        n = len(card) // 2
        for k in range(n - 1):
            a = base + 2 * k
            faces += [[a, a + 1, a + 3], [a, a + 3, a + 2]]
        v = np.repeat(np.linspace(0, 1, n), 2)
        uv.append(np.stack([np.tile([0.0, 1.0], n), v], 1))
        uv2.append(np.full((len(card), 2), [tone, 0.0]))
        base += len(card)
    faces = np.array(faces)
    # Shade hair as one soft volume: normals point away from the middle of the head.
    middle = np.array([0, 168, -8.0])
    soft = points - middle
    soft[:, 1] *= np.where(points[:, 1] < 150, 0.15, 1.0)
    soft /= np.linalg.norm(soft, axis=1, keepdims=True)
    weights = np.zeros((len(points), len(rig.BONES)))
    high = rig.smooth(-60, 40, points[:, 1])
    weights[:, 2], weights[:, 1] = high, 1 - high
    return dict(name=name, points=head.to_world(points), faces=faces[:, ::-1], normals=soft * [1, 1, -1], weights=weights,
                uv=np.concatenate(uv), uv2=np.concatenate(uv2), colors=np.ones((len(points), 4)), double=True)


def pick(p, normals, grown, count, dice, where=None):
    chance = grown.copy()
    if where is not None:
        chance = chance * where(p)
    chance = np.where(chance > 0.25, chance, 0)
    spread = dice.choice(len(p), min(count * 30, int((chance > 0).sum()) * 6), p=chance / chance.sum())
    kept = []
    gap = np.sqrt(60000 / count) * 0.62
    for i in spread:
        if all(np.sum((p[i] - p[k]) ** 2) > gap ** 2 for k in kept[-400:]):
            kept.append(i)
        if len(kept) >= count:
            break
    kept = np.array(kept)
    return p[kept] + dice.normal(0, 0.8, (len(kept), 3)), normals[kept]


def short(p, normals, grown, skull):
    dice = np.random.default_rng(2)

    def flow(at, t, root):
        top = rig.smooth(185, 225, root[1])
        side = 1.0 if root[0] > -22 else -1.0
        swept = np.array([0.75 * side, 0.3 * (1 - t) - 0.3 * t, -0.75])
        down = np.array([0.12 * np.sign(root[0]), -1.0, -0.42])
        return swept * top + down * (1 - top)

    def length(root):
        return 16 + 44 * rig.smooth(172, 226, root[1])
    cards, tones = [], []
    for count, layer in ((900, 0.8), (800, 3.2), (620, 6.0)):
        where = None if layer < 5 else (lambda q: rig.smooth(190, 222, q[:, 1]))
        roots, out = pick(p, normals, grown, count, dice, where)
        a, b = grow(skull, roots, out, flow, length, 9.0, layer, dice, 6, 0.55)
        cards += a
        tones += b
    return [as_piece(cards, tones)]


def long_(p, normals, grown, skull):
    dice = np.random.default_rng(3)

    def flow(at, t, root):
        side = np.sign(root[0] - 7) or 1.0
        over = rig.smooth(175, 228, at[1]) * rig.smooth(66, 44, abs(at[0]))
        behind = rig.smooth(30, -30, at[2])
        fall = np.array([0.07 * side, -1.0, -0.42 * (1 - behind) * rig.smooth(60, 150, at[1]) - 0.1 * (at[2] > -35) * (at[1] < 90)])
        wave = np.array([np.sin(at[1] * 0.045 + root[0]) * 0.13, 0, np.cos(at[1] * 0.05 + root[2]) * 0.09])
        return np.array([side * 1.0, 0.1, -0.6]) * over + (fall + wave) * (1 - over)

    def length(root):
        return 300 + 50 * rig.smooth(180, 250, root[1])
    cards, tones = [], []
    for count, layer in ((560, 1.2), (480, 4.0), (380, 7.0)):
        where = None if layer < 8 else (lambda q: rig.smooth(165, 200, q[:, 1]))
        roots, out = pick(p, normals, grown, count, dice, where)
        a, b = grow(skull, roots, out, flow, length, 11.0, layer, dice, 15, 0.25)
        cards += a
        tones += b
    return [as_piece(cards, tones)]


def under_cap(p, normals, grown, skull):
    dice = np.random.default_rng(4)
    roots, out = pick(p, normals, grown, 520, dice, lambda q: rig.smooth(188, 176, q[:, 1]))
    cards, tones = grow(skull, roots, out, lambda at, t, root: np.array([0.1 * np.sign(root[0]), -1.0, -0.35]), lambda root: 24.0, 8.0, 2.0, dice, 5)
    return [as_piece(cards, tones), cap(skull)]


def wisps(p, normals, grown, skull):
    dice = np.random.default_rng(6)
    patchy = lambda q: (head.noise(q, 0.03, 8) > 0.52) * 1.0
    roots, out = pick(p, normals, grown, 190, dice, patchy)
    cards, tones = grow(skull, roots, out, lambda at, t, root: np.array([0.35 * np.sign(root[0]), -1.0 + 0.5 * (root[1] > 220) * (1 - t), -0.15]), lambda root: 95.0, 5.5, 2.0, dice, 9)
    return [as_piece(cards, tones)]


def cap(skull):
    """A ribbed wool cap with a turned-up edge, fitted to the skull."""
    n, rows = 150, 34
    middle = np.array([0, 176.0, -8.0])
    turn = np.linspace(0, 2 * np.pi, n, endpoint=False)
    edge = 176 + 3 * np.sin(turn) - 12 * np.clip(-np.sin(turn), 0, 1)
    points = np.zeros((rows, n, 3))
    for r in range(rows):
        t = r / (rows - 1)
        for k, a in enumerate(turn):
            cuff = t < 0.3
            up = np.interp(t, [0, 0.14, 0.3, 1], [0.34, 0.0, 0.3, 1.0])
            lean = np.arctan2(edge[k] - middle[1], 92) * (1 - up) + np.pi / 2 * up
            way = np.array([np.cos(a) * np.cos(lean), np.sin(lean), np.sin(a) * np.cos(lean)])
            far = 40.0
            while far < 130 and skull.look(middle + way * far)[0] < 0:
                far += 1.0
            rib = np.cos(a * 50) * np.cos(lean) ** 0.5 if np.cos(lean) > 0.05 else 0
            loose = 3.6 + 7.0 * np.exp(-((up - 0.82) / 0.2) ** 2) + 1.4 * np.sin(a * 3 + up * 7) * (up > 0.35)
            thick = loose + (3.8 * (1 - (t / 0.14) ** 6) if t < 0.14 else 0) + (0.0 if cuff else 0.6) + rib * 0.75
            points[r, k] = middle + way * (far + thick)
    p = points.reshape(-1, 3)
    faces = [f for r in range(rows - 1) for k in range(n) for f in ([r * n + k, r * n + (k + 1) % n, (r + 1) * n + (k + 1) % n], [r * n + k, (r + 1) * n + (k + 1) % n, (r + 1) * n + k])]
    faces = np.array(faces)
    world = head.to_world(p)
    normals = rig.normals_of(world, faces)
    if (normals * (world - head.to_world(middle[None]))).sum() < 0:
        faces, normals = faces[:, ::-1], -normals
    weights = np.zeros((len(p), len(rig.BONES)))
    weights[:, 2] = 1
    color = np.ones((len(p), 4)) * [0.1, 0.11, 0.135, 0.5]
    color[:, 3] = 0.5 + 0.3 * np.cos(np.tile(turn, rows) * 50)
    return dict(name="cloth", points=world, faces=faces, normals=normals, weights=weights, uv=world[:, :2].copy(), uv2=np.stack([world[:, 2], np.full(len(p), 3 + 16.5)], 1), colors=color, double=True)


if __name__ == "__main__":
    folder = sys.argv[-1]
    made = np.load(os.path.join(HERE, "head.cache.npz"))
    skull = Skull()
    for name, style in (("short", short), ("long", long_), ("cap", under_cap), ("wisps", wisps)):
        parts = style(made["p"], made["normals"], made["scalp"], skull)
        rig.write_glb(os.path.join(folder, "hair_%s.glb" % name), parts)
        print("DONE hair", name, sum(len(x["faces"]) for x in parts))
