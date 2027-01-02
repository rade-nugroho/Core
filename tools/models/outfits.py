"""Makes the clothes, hands, and shoes of one kind of person and writes game/models/<kind>.glb.

Blender -b --factory-startup -P outfits.py -- <kind> <output folder>
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bmesh
import numpy as np
from mathutils import Vector, bvhtree

import cloth
import rig
from noise import noise

H = rig.HIP
COTTON, DENIM, WOOL, KNIT, NYLON, LEATHER, RUBBER, METAL = range(8)
parts = []


# --- finishing -----------------------------------------------------------------------------------

def cavity(points, faces, normals, rounds=3):
    """Near 0 in the bottom of a fold, 0.5 when flat, near 1 on a ridge."""
    edges = np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]])
    edges = np.concatenate([edges, edges[:, ::-1]])
    count = np.bincount(edges[:, 0], minlength=len(points)).clip(1)[:, None]
    middle = np.zeros_like(points)
    np.add.at(middle, edges[:, 0], points[edges[:, 1]])
    reach = np.linalg.norm(points[edges[:, 0]] - points[edges[:, 1]], axis=1).mean()
    bend = ((points - middle / count) * normals).sum(1, keepdims=True) / reach
    for _ in range(rounds):
        total = np.zeros_like(bend)
        np.add.at(total, edges[:, 0], bend[edges[:, 1]])
        bend = 0.4 * bend + 0.6 * total / count
    return np.clip(0.5 + bend[:, 0] * 5.0, 0, 1)


def put(name, points, faces, fabric=COTTON, paint=(1, 1, 1), dyed=True, weights=None, skirt=False, double=True, shade=True, rounds=6):
    """Adds a finished piece. `dyed` pieces take the wearer's cloth color."""
    faces = np.asarray(faces)
    normals = rig.normals_of(points, faces)
    if weights is None:
        weights = rig.spread(rig.body_weights(points, skirt), faces, rounds)
    color = np.ones((len(points), 4))
    color[:, :3] = paint
    color[:, 3] = cavity(points, faces, normals) if shade else 0.5
    uv2 = np.stack([points[:, 2], np.full(len(points), fabric + (0.0 if dyed else 16.0) + 0.5)], 1)
    parts.append(dict(name=name, points=points, faces=faces, normals=normals, weights=weights, uv=points[:, :2].copy(), uv2=uv2, colors=color, double=double))


def rigid(count, bone):
    w = np.zeros((count, len(rig.BONES)))
    w[:, bone] = 1
    return w


def merge(name):
    """Joins the pieces of one material into a single surface."""
    chosen = [p for p in parts if p["name"] == name]
    if not chosen:
        return None
    base = np.cumsum([0] + [len(p["points"]) for p in chosen[:-1]])
    made = {k: np.concatenate([p[k] for p in chosen]) for k in ("points", "normals", "weights", "uv", "uv2", "colors")}
    made.update(name=name, double=chosen[0]["double"], faces=np.concatenate([p["faces"] + b for p, b in zip(chosen, base)]))
    return made


# --- things sewn onto a finished garment ---------------------------------------------------------

class Skin:
    """A finished garment that details can be laid on."""

    def __init__(self, points, faces):
        self.points, self.faces = points, faces
        self.tree = bvhtree.BVHTree.FromPolygons(points.tolist(), faces.tolist())
        self.normals = rig.normals_of(points, faces)

    def drop(self, at, way):
        hit = self.tree.ray_cast(Vector(at), Vector(way), 0.5)
        if hit[0] is None:
            near = self.tree.find_nearest(Vector(at))
            return np.array(near[0]), np.array(near[1])
        return np.array(hit[0]), np.array(hit[1])


def strip(skin, path, width, thick, fabric, paint, dyed=True, way=None, name="cloth", lift=0.0):
    """Lays a band along a path of points. Each point is dropped onto the garment along `way`."""
    path = np.asarray(path, float)
    steps = np.linalg.norm(np.diff(path, axis=0), axis=1)
    length = np.concatenate([[0], np.cumsum(steps)])
    n = max(3, int(length[-1] / 0.015))
    line = np.stack([np.interp(np.linspace(0, length[-1], n), length, path[:, c]) for c in range(3)], 1)
    along = np.gradient(line, axis=0)
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    across = max(1, int(round(width / 0.02)))
    rows = []
    for i in range(n):
        out = -np.asarray(way(line[i]) if callable(way) else way, float)
        side = np.cross(along[i], out)
        side /= np.linalg.norm(side)
        row = []
        for k in range(across + 1):
            at = line[i] + side * width * (k / across - 0.5)
            hit, _ = skin.drop(at + out * 0.14, -out)
            row.append((hit, out))
        rows.append(row)
    top = np.array([[h + o * (thick + lift) for h, o in row] for row in rows])
    low = np.array([[h + o * (lift - 0.002) for h, o in row] for row in rows])
    for layer in (top, low):
        for _ in range(2):
            layer[1:-1] = 0.5 * layer[1:-1] + 0.25 * (layer[:-2] + layer[2:])
    ring = np.concatenate([top, low[:, ::-1]], 1)
    m = ring.shape[1]
    points = ring.reshape(-1, 3)
    faces = []
    for i in range(n - 1):
        for k in range(m):
            a, b = i * m + k, i * m + (k + 1) % m
            faces += [[a, b, b + m], [a, b + m, a + m]]
    for end in (0, n - 1):
        for k in range(1, m - 1):
            tri = [end * m, end * m + k, end * m + k + 1]
            faces.append(tri if end else tri[::-1])
    faces = orient(points, np.array(faces))
    put(name, points, faces, fabric, paint, dyed, shade=False, rounds=1)


def orient(points, faces):
    """Turns a closed or nearly closed piece right side out."""
    middle = points.mean(0)
    n = np.cross(points[faces[:, 1]] - points[faces[:, 0]], points[faces[:, 2]] - points[faces[:, 0]])
    outward = (n * (points[faces].mean(1) - middle)).sum()
    return faces if outward > 0 else faces[:, ::-1]


def knob(at, size, fabric, paint, dyed=False, out=(0, 0, -1)):
    """A small round button or rivet."""
    out = np.asarray(out, float) / np.linalg.norm(out)
    a = np.cross(out, [0.3, 1, 0.1])
    a /= np.linalg.norm(a)
    b = np.cross(out, a)
    rings = [(1.0, 0.0), (1.0, 0.35), (0.8, 0.5), (0.35, 0.42)]
    points = [at + size * r * (np.cos(t) * a + np.sin(t) * b) + out * size * h for r, h in rings for t in np.linspace(0, 2 * np.pi, 13)[:-1]]
    points.append(at + out * size * 0.4)
    faces = [f for r in range(3) for i in range(12) for f in ([r * 12 + i, r * 12 + (i + 1) % 12, (r + 1) * 12 + (i + 1) % 12], [r * 12 + i, (r + 1) * 12 + (i + 1) % 12, (r + 1) * 12 + i])]
    faces += [[36 + i, 36 + (i + 1) % 12, 48] for i in range(12)]
    points = np.array(points)
    put("cloth", points, orient(points, np.array(faces)), fabric, paint, dyed, shade=False, rounds=0)


def front(x, y):
    return [x, y + H, -0.3]


AHEAD, BEHIND = [0, 0, 1], [0, 0, -1]


# --- garments ------------------------------------------------------------------------------------

def finish(thing, fabric, paint, triangles, dyed=True, skirt=False, hem=0.012):
    """Smooths the simulated cloth, turns its open edges inward, and keeps it as one piece."""
    cloth.refine(thing)
    cloth.thin(thing, triangles)
    bm = bmesh.new()
    bm.from_mesh(thing.data)
    bm.normal_update()
    border = [e for e in bm.edges if e.is_boundary]
    made = bmesh.ops.extrude_edge_only(bm, edges=border)
    fresh = [v for v in made["geom"] if isinstance(v, bmesh.types.BMVert)]
    for v in fresh:
        near = [e.other_vert(v) for e in v.link_edges if e.other_vert(v) not in fresh]
        if near:
            inner = Vector((0, 0, 0))
            for e in near[0].link_edges:
                o = e.other_vert(near[0])
                if o not in fresh and not e.is_boundary:
                    inner += (o.co - near[0].co).normalized()
            v.co = near[0].co - near[0].normal * 0.004 + (inner.normalized() * hem * 0.5 if inner.length else Vector((0, 0, 0)))
    bm.to_mesh(thing.data)
    bm.free()
    points, faces = cloth.read_points(thing), cloth.read_faces(thing)
    put("cloth", points, faces, fabric, paint, dyed, skirt=skirt)
    cloth.block(thing)
    return Skin(points, faces)


def sew(torso_rings, sleeve_rings, bottom, top, cuff, open_front=None, extra=(), voxel=0.0125):
    tubes = [cloth.torso(torso_rings)] + list(extra)
    if sleeve_rings is not None:
        tubes += [cloth.limb(sleeve_rings, rig.ARM[s]) for s in (-1, 1)]
    tubes.append(cloth.slopes(0.017))
    made = cloth.fuse("garment", tubes, voxel, 5)

    def inside(p):
        ok = (p[:, 1] > H + bottom) & (p[:, 1] < H + top)
        for s in (-1, 1):
            q = rig.to_bone(p, rig.ARM[s])
            ok &= (q[:, 1] > cuff) | (np.abs(p[:, 0]) < 0.22)
        if open_front:
            ok &= ~((np.abs(p[:, 0] - open_front(p[:, 1] - H)[0]) < open_front(p[:, 1] - H)[1]) & (p[:, 2] < 0))
        return ok
    cloth.keep(made, inside)
    rules = [(lambda p: p[:, 1] < H + bottom + 0.02, lambda p: np.stack([p[:, 0], np.full(len(p), H + bottom), p[:, 2]], 1)),
             (lambda p: p[:, 1] > H + top - 0.02, lambda p: np.stack([p[:, 0], np.full(len(p), H + top), p[:, 2]], 1))]
    for s in (-1, 1):
        def near_cuff(p, s=s):
            return (p[:, 0] * s > 0.22) & (np.abs(rig.to_bone(p, rig.ARM[s])[:, 1] - cuff) < 0.02)

        def to_cuff(p, s=s):
            q = rig.to_bone(p, rig.ARM[s])
            q[:, 1] = cuff
            return rig.from_bone(q, rig.ARM[s])
        rules.append((near_cuff, to_cuff))
    if open_front:
        def on_opening(p):
            return (p[:, 2] < -0.02) & (np.abs(p[:, 0]) < 0.1) & (p[:, 1] < H + top - 0.004) & (p[:, 1] > H + bottom + 0.004)

        def to_opening(p):
            middle, half = open_front(p[:, 1] - H)
            return np.stack([middle + np.where(p[:, 0] > middle, 1, -1) * np.maximum(half, 0.0006), p[:, 1], p[:, 2]], 1)
        rules.append((on_opening, to_opening))
    cloth.snap_edges(made, rules)
    return made


def holds(thing, bottom=None, top=None, cuff=None, waist=None):
    """Where the cloth is held: pairs of (height, band). Cuffs are measured along the arm."""
    p = cloth.read_points(thing)
    y = p[:, 1] - H
    hold = np.zeros(len(p))
    if bottom:
        hold = np.maximum(hold, rig.smooth(bottom[0] + bottom[1], bottom[0], y))
    if top:
        hold = np.maximum(hold, rig.smooth(top[0] - top[1], top[0], y))
    if waist:
        hold = np.maximum(hold, 0.95 * rig.smooth(waist[1], waist[1] * 0.4, np.abs(y - waist[0])) * (np.abs(p[:, 0]) < 0.2))
    if cuff:
        for s in (-1, 1):
            q = rig.to_bone(p, rig.ARM[s])
            hold = np.maximum(hold, rig.smooth(cuff[0] + cuff[1], cuff[0], q[:, 1]) * (p[:, 0] * s > 0.22))
    return np.clip(hold, 0, 1)


def trousers(fabric, paint, dyed=False, loose=0.0, cargo=False):
    w = loose
    leg = [[-0.9, 0.06 + w, 0.066 + w, -0.004], [-0.82, 0.058 + w, 0.064 + w, 0.002], [-0.7, 0.06 + w, 0.066 + w, 0.012], [-0.55, 0.066 + w, 0.074 + w, 0.014], [-0.42, 0.068 + w, 0.076 + w, 0.0], [-0.25, 0.08 + w, 0.09 + w, 0.0], [-0.1, 0.093 + w, 0.108 + w, 0.004], [0.06, 0.09 + w, 0.112 + w, 0.008]]
    seat = [[-0.14, 0.13, 0.1, 0.012], [-0.06, 0.172, 0.13, 0.014], [0.02, 0.172, 0.126, 0.012], [0.1, 0.158, 0.112, 0.006], [0.14, 0.155, 0.108, 0.004]]
    made = cloth.fuse("trousers", [cloth.torso(seat)] + [cloth.limb(leg, rig.LEG[s]) for s in (-1, 1)], 0.0125, 5)
    low = -0.845

    def inside(p):
        ok = p[:, 1] < H + 0.11
        for s in (-1, 1):
            ok &= (rig.to_bone(p, rig.LEG[s])[:, 1] > low) | (p[:, 0] * s < 0)
        return ok
    cloth.keep(made, inside)

    def to_hem(p, s):
        q = rig.to_bone(p, rig.LEG[s])
        q[:, 1] = low
        return rig.from_bone(q, rig.LEG[s])
    cloth.snap_edges(made, [(lambda p: p[:, 1] > H, lambda p: np.stack([p[:, 0], np.full(len(p), H + 0.11), p[:, 2]], 1))]
                     + [(lambda p, s=s: (p[:, 1] < H - 0.5) & (p[:, 0] * s > 0), lambda p, s=s: to_hem(p, s)) for s in (-1, 1)])
    p = cloth.read_points(made)
    hold = rig.smooth(H + 0.03, H + 0.08, p[:, 1])
    for s in (-1, 1):
        q = rig.to_bone(p, rig.LEG[s])
        # The hem rests on the shoe, so the spare length stacks above it.
        hold = np.maximum(hold, 0.9 * rig.smooth(low + 0.03, low, q[:, 1]) * (p[:, 0] * s > 0))
    cloth.simulate(made, hold, frames=40, grow=0.075 if fabric != DENIM else 0.06, bend=0.5, stiff=1.1)
    skin = finish(made, fabric, paint, 6500, dyed)
    dark = tuple(np.array(paint) * 0.8)
    belt = [[0.17 * np.sin(t), H + 0.085, 0.006 - 0.125 * np.cos(t)] for t in np.linspace(0, 2 * np.pi, 50)]
    strip(skin, belt, 0.036, 0.004, LEATHER, (0.05, 0.035, 0.028), False, lambda p: -np.array([p[0], 0, p[2] * 1.6]) / np.hypot(p[0], p[2] * 1.6))
    strip(skin, [front(0, 0.06), front(0, -0.07)], 0.03, 0.002, fabric, dark, dyed, AHEAD)
    for s in (-1, 1):
        bone = rig.LEG[s]
        side = [rig.from_bone([s * 0.14, y, 0.0], bone) for y in np.linspace(0.0, low + 0.02, 30)]
        strip(skin, side, 0.011, 0.0012, fabric, dark, dyed, [-s, 0, 0])
        strip(skin, [front(s * 0.155, 0.045), front(s * 0.1, 0.02), front(s * 0.085, 0.058)], 0.008, 0.0015, fabric, dark, dyed, AHEAD)
        if cargo:
            for y in (-0.16, -0.2, -0.24):
                pass
            middle = [rig.from_bone([s * 0.3, y, 0.0], bone) for y in (-0.13, -0.29)]
            strip(skin, middle, 0.13, 0.016, fabric, tuple(np.array(paint) * 0.92), dyed, [-s, 0, 0])
            strip(skin, [rig.from_bone([s * 0.3, y, 0.0], bone) for y in (-0.12, -0.165)], 0.138, 0.021, fabric, tuple(np.array(paint) * 0.86), dyed, [-s, 0, 0])
    return skin


def zipper(skin, x, low, high, paint=(0.3, 0.3, 0.32)):
    strip(skin, [front(x, low), front(x, high)], 0.016, 0.0022, NYLON, (0.05, 0.05, 0.055), False, AHEAD)
    strip(skin, [front(x, low), front(x, high)], 0.005, 0.0042, METAL, paint, False, AHEAD)
    hit, _ = skin.drop(front(x, high - 0.01), AHEAD)
    knob(hit + [0, -0.006, -0.004], 0.006, METAL, paint)


def welt(skin, a, b, wide=0.02, fabric=COTTON, paint=(0.8, 0.8, 0.8), thick=0.0035):
    """A pocket opening between two points on the front."""
    strip(skin, [front(*a), front(*b)], wide, thick, fabric, paint, True, AHEAD)


def flap(skin, x, y, wide, tall, fabric, paint, button=True):
    strip(skin, [front(x, y - 0.02), front(x, y - tall)], wide, 0.006, fabric, tuple(np.array(paint) * 0.95), True, AHEAD)
    strip(skin, [front(x, y), front(x, y - 0.045)], wide + 0.008, 0.011, fabric, paint, True, AHEAD)
    if button:
        hit, n = skin.drop(front(x, y - 0.034), AHEAD)
        knob(hit + [0, 0, -0.011], 0.007, METAL, (0.25, 0.24, 0.22))


SHOULDERS = [[0.2, 0.172, 0.122, -0.001], [0.32, 0.19, 0.13, -0.007], [0.4, 0.192, 0.126, -0.003], [0.46, 0.17, 0.104, 0.005], [0.51, 0.125, 0.086, 0.01]]


def undershirt(paint, fabric=COTTON, dyed=False, neck=0.56):
    """A close shirt that shows in the neck of an open jacket."""
    rings = [[-0.02, 0.172, 0.124, 0.012], [0.1, 0.158, 0.11, 0.005]] + [[a, b - 0.014, c - 0.012, d] for a, b, c, d in SHOULDERS] + [[0.55, 0.076, 0.07, 0.012], [0.62, 0.066, 0.066, 0.014]]
    made = sew(rings, None, 0.05, neck, -0.5, voxel=0.0135)
    cloth.simulate(made, holds(made, (0.05, 0.03), (neck, 0.03)), frames=14, grow=0.03)
    return finish(made, fabric, paint, 4000, dyed)


def bomber():
    undershirt((0.34, 0.33, 0.32))
    rings = [[-0.14, 0.185, 0.14, 0.01], [-0.06, 0.196, 0.152, 0.01], [0.06, 0.196, 0.15, 0.006], [0.2, 0.196, 0.146, 0.0], [0.32, 0.204, 0.148, -0.006], [0.4, 0.202, 0.14, -0.002], [0.46, 0.18, 0.115, 0.004], [0.51, 0.132, 0.096, 0.01], [0.55, 0.094, 0.084, 0.012], [0.62, 0.09, 0.086, 0.012]]
    sleeve = [[-0.58, 0.046, 0.05, 0], [-0.48, 0.055, 0.059, 0], [-0.3, 0.064, 0.068, 0], [-0.13, 0.07, 0.078, 0], [-0.06, 0.056, 0.068, 0], [0.0, 0.042, 0.054, 0], [0.04, 0.026, 0.04, 0]]
    made = sew(rings, sleeve, -0.1, 0.585, -0.475, lambda y: (0.0, 0.044 * rig.smooth(0.37, 0.58, y)))
    cloth.simulate(made, holds(made, (-0.1, 0.03), (0.585, 0.05), (-0.475, 0.03)), frames=40, grow=0.085, bend=1.2, stiff=1.2)
    skin = finish(made, NYLON, (1, 1, 1), 10500)
    zipper(skin, 0.0, -0.095, 0.38, (0.5, 0.48, 0.44))
    for s in (-1, 1):
        strip(skin, [front(s * (0.011 + 0.044 * rig.smooth(0.37, 0.58, np.array(y))), y) for y in np.linspace(-0.09, 0.56, 40)], 0.014, 0.003, NYLON, (0.84, 0.84, 0.84), True, AHEAD)
        strip(skin, [front(s * (0.004 + 0.044 * rig.smooth(0.37, 0.58, np.array(y))), y) for y in np.linspace(0.38, 0.565, 16)], 0.005, 0.0045, METAL, (0.5, 0.48, 0.44), False, AHEAD)
        welt(skin, (s * 0.14, 0.045), (s * 0.1, 0.16), 0.02, NYLON, (0.82, 0.82, 0.82), 0.005)
    ribbing(made_waist=True)


def ribbing(made_waist, neck=False):
    """Knitted bands at the waist and wrists."""
    def band(points_of, n, rows, fabric=KNIT):
        ring = []
        for r in range(rows):
            t = r / (rows - 1)
            for a in np.linspace(0, 2 * np.pi, n, endpoint=False):
                ring.append(points_of(a, t))
        points = np.array(ring)
        faces = []
        for r in range(rows - 1):
            for i in range(n):
                a, b = r * n + i, r * n + (i + 1) % n
                faces += [[a, a + n, b + n], [a, b + n, b]]
        put("cloth", points, orient(points, np.array(faces)), fabric, (0.62, 0.62, 0.62), shade=True, rounds=3)

    def rib(a, k):
        return 1 + 0.012 * np.cos(a * k)
    if made_waist:
        band(lambda a, t: np.array([0.19 * np.cos(a) * rib(a, 70) * (1 - 0.05 * (1 - np.sin(np.pi * t))), H - 0.155 + 0.072 * t, 0.01 + 0.146 * np.sin(a) * rib(a, 70) * (1 - 0.05 * (1 - np.sin(np.pi * t)))]), 210, 5)
    for s in (-1, 1):
        band(lambda a, t, s=s: rig.from_bone([0.0385 * np.cos(a) * rib(a, 26) * (1 + 0.14 * np.sin(np.pi * t)), -0.525 + 0.06 * t, 0.042 * np.sin(a) * rib(a, 26) * (1 + 0.14 * np.sin(np.pi * t))], rig.ARM[s]), 78, 5)


def satchel(skin, paint=(0.1, 0.075, 0.055)):
    """A strap across the chest with a bag on the right hip."""
    path, steps = [], 60
    for t in np.linspace(0, 1, steps):
        a = -2.2 + t * 2 * np.pi
        high = 0.5 * (1 + np.cos(a + 0.9))
        path.append([0.21 * np.sin(a), H - 0.02 + 0.5 * high, 0.15 * -np.cos(a)])
    strip(skin, path, 0.036, 0.003, LEATHER, paint, False, lambda p: -np.array([p[0], 0.25 * (p[1] - H - 0.3), p[2]]) / np.linalg.norm([p[0], 0.25 * (p[1] - H - 0.3), p[2]]), lift=0.002)
    bag = cloth.fuse("bag", [cloth.tube([[-0.11, 0.1, 0.03, 0], [-0.09, 0.115, 0.045, 0], [0.0, 0.118, 0.05, 0], [0.07, 0.114, 0.045, 0], [0.085, 0.1, 0.03, 0]], sides=40)], 0.008, 4)
    p = cloth.read_points(bag)
    c, s = np.cos(-1.15), np.sin(-1.15)
    p = np.stack([c * p[:, 0] + s * p[:, 2], p[:, 1], -s * p[:, 0] + c * p[:, 2]], 1) + [0.225, H - 0.09, 0.05]
    put("cloth", p, orient(p, cloth.read_faces(bag)), LEATHER, paint, False, weights=rigid(len(p), 0))


def coat():
    undershirt((0.52, 0.5, 0.47), neck=0.575)
    rings = [[-0.62, 0.275, 0.235, 0.02], [-0.5, 0.265, 0.232, 0.014], [-0.3, 0.244, 0.21, 0.01], [-0.1, 0.216, 0.178, 0.008], [0.0, 0.198, 0.156, 0.008], [0.07, 0.172, 0.128, 0.006], [0.14, 0.182, 0.134, 0.002], [0.24, 0.198, 0.146, -0.002], [0.34, 0.206, 0.15, -0.006], [0.41, 0.204, 0.142, -0.002], [0.465, 0.182, 0.116, 0.004], [0.51, 0.134, 0.097, 0.01], [0.55, 0.096, 0.086, 0.012], [0.64, 0.094, 0.09, 0.012]]
    sleeve = [[-0.6, 0.058, 0.062, 0], [-0.48, 0.061, 0.065, 0], [-0.3, 0.064, 0.069, 0], [-0.13, 0.071, 0.079, 0], [-0.06, 0.056, 0.068, 0], [0.0, 0.042, 0.054, 0], [0.04, 0.026, 0.04, 0]]
    made = sew(rings, sleeve, -0.56, 0.57, -0.505, lambda y: (0.012, 0.007 * rig.smooth(-0.04, -0.1, y) + 0.058 * rig.smooth(0.27, 0.56, y)), voxel=0.014)
    cloth.simulate(made, holds(made, None, (0.57, 0.05), None, (0.07, 0.03)), frames=48, grow=0.055, bend=2.2, stiff=1.3, mass=0.6)
    skin = finish(made, WOOL, (1, 1, 1), 12500, skirt=True)
    belt = [[0.2 * np.sin(t), H + 0.07, 0.006 - 0.15 * np.cos(t)] for t in np.linspace(0, 2 * np.pi, 60)]
    strip(skin, belt, 0.046, 0.005, WOOL, (0.72, 0.72, 0.72), True, lambda p: -np.array([p[0], 0, p[2] * 1.5]) / np.hypot(p[0], p[2] * 1.5), lift=0.001)
    for a, b in (((-0.03, 0.05), (-0.03, 0.09)), ((0.024, 0.05), (0.024, 0.09)), ((-0.034, 0.094), (0.028, 0.094)), ((-0.034, 0.046), (0.028, 0.046))):
        strip(skin, [front(*a), front(*b)], 0.007, 0.006, METAL, (0.5, 0.42, 0.3), False, AHEAD, lift=0.007)
    strip(skin, [front(0.03, 0.04), front(0.045, -0.13)], 0.04, 0.005, WOOL, (0.74, 0.74, 0.74), True, AHEAD, lift=0.003)
    # Lapels: wide at the collarbone, closing above the belt.
    for s in (-1, 1):
        for k, (wide, lift) in enumerate(((0.05, 0.0), (0.052, 0.002))):
            path = [front(s * (0.02 + 0.058 * rig.smooth(0.27, 0.56, np.array(y)) + 0.03), y) for y in np.linspace(0.25 if k == 0 else 0.4, 0.44 if k == 0 else 0.5, 24)]
            strip(skin, path, wide, 0.006, WOOL, (0.86, 0.86, 0.86) if k == 0 else (0.78, 0.78, 0.78), True, AHEAD, lift=0.003 + lift)
        for y in (0.14, 0.235):
            hit, _ = skin.drop(front(0.012 + s * 0.045, y), AHEAD)
            knob(hit + [0, 0, -0.003], 0.0125, RUBBER, (0.05, 0.04, 0.035))
        welt(skin, (s * 0.135, -0.03), (s * 0.095, -0.15), 0.034, WOOL, (0.84, 0.84, 0.84), 0.006)
        cuff = [rig.from_bone([0.068 * np.cos(a), -0.45, 0.072 * np.sin(a)], rig.ARM[s]) for a in np.linspace(0, 2 * np.pi, 30)]
        inward = rig.BIND[rig.ARM[s]]
        strip(skin, cuff, 0.03, 0.004, WOOL, (0.76, 0.76, 0.76), True, lambda p, m=inward: -(p - (m[:3, 3] + m[:3, 1] * ((p - m[:3, 3]) @ m[:3, 1]))) / 0.07)


def hoodie():
    rings = [[-0.14, 0.186, 0.142, 0.01], [-0.05, 0.194, 0.15, 0.01], [0.06, 0.19, 0.145, 0.006], [0.2, 0.192, 0.142, 0.0], [0.32, 0.202, 0.146, -0.006], [0.4, 0.2, 0.138, -0.002], [0.46, 0.18, 0.116, 0.006], [0.52, 0.13, 0.108, 0.014], [0.57, 0.108, 0.112, 0.02], [0.66, 0.112, 0.128, 0.014], [0.74, 0.113, 0.134, 0.01], [0.81, 0.1, 0.122, 0.014], [0.86, 0.07, 0.088, 0.022], [0.885, 0.02, 0.03, 0.026]]
    sleeve = [[-0.58, 0.046, 0.05, 0], [-0.48, 0.055, 0.059, 0], [-0.3, 0.062, 0.066, 0], [-0.13, 0.069, 0.077, 0], [-0.06, 0.056, 0.068, 0], [0.0, 0.042, 0.054, 0], [0.04, 0.026, 0.04, 0]]
    made = sew(rings, sleeve, -0.1, 0.9, -0.475)
    # The opening for the face.
    cloth.keep(made, lambda p: ~((np.hypot(p[:, 0] / 0.07, (p[:, 1] - H - 0.715) / 0.105) < 1.0) & (p[:, 2] < -0.03)))

    def to_oval(p):
        a = np.arctan2((p[:, 1] - H - 0.715) / 0.105, p[:, 0] / 0.07)
        return np.stack([0.07 * np.cos(a), H + 0.715 + 0.105 * np.sin(a), p[:, 2]], 1)
    cloth.snap_edges(made, [(lambda p: (p[:, 1] > H + 0.55) & (p[:, 2] < 0), to_oval)])
    p = cloth.read_points(made)
    hold = holds(made, (-0.1, 0.03), None, (-0.475, 0.03))
    rim = np.hypot(p[:, 0] / 0.07, (p[:, 1] - H - 0.715) / 0.105)
    hold = np.maximum(hold, 0.85 * rig.smooth(1.35, 1.05, rim) * (p[:, 2] < 0) * (p[:, 1] > H + 0.5))
    hold = np.maximum(hold, 0.5 * rig.smooth(H + 0.78, H + 0.86, p[:, 1]))
    cloth.simulate(made, hold, frames=40, grow=0.075, bend=0.9, mass=0.45)
    points = cloth.read_points(made)
    skin = finish(made, COTTON, (1, 1, 1), 12500)
    piece = parts[-1]
    head = rig.smooth(0.55, 0.64, piece["points"][:, 1] - H)[:, None]
    piece["weights"] = piece["weights"] * (1 - head) + rigid(len(head), 2) * head
    strip(skin, [front(0.0, 0.075), front(0.0, -0.065)], 0.24, 0.007, COTTON, (0.93, 0.93, 0.93), True, AHEAD)
    for s in (-1, 1):
        strip(skin, [front(s * 0.085, 0.08), front(s * 0.125, -0.02)], 0.016, 0.01, COTTON, (0.84, 0.84, 0.84), True, AHEAD)
        cord = [front(s * 0.034, 0.5), front(s * 0.044, 0.44), front(s * 0.04, 0.36), front(s * 0.046, 0.3)]
        strip(skin, cord, 0.006, 0.006, COTTON, (0.75, 0.73, 0.7), False, AHEAD)
        hit, _ = skin.drop(cord[-1], AHEAD)
        knob(hit, 0.006, METAL, (0.4, 0.4, 0.42))
    ribbing(made_waist=True)
    satchel(skin, (0.07, 0.072, 0.08))


def sweater():
    rings = [[-0.14, 0.186, 0.14, 0.01], [-0.05, 0.19, 0.147, 0.01], [0.06, 0.178, 0.135, 0.006], [0.2, 0.178, 0.136, -0.002], [0.3, 0.19, 0.146, -0.01], [0.4, 0.192, 0.132, -0.002], [0.46, 0.175, 0.11, 0.004], [0.51, 0.128, 0.094, 0.01], [0.55, 0.09, 0.082, 0.012], [0.64, 0.084, 0.082, 0.012]]
    sleeve = [[-0.58, 0.046, 0.05, 0], [-0.48, 0.051, 0.055, 0], [-0.3, 0.056, 0.06, 0], [-0.13, 0.064, 0.072, 0], [-0.06, 0.056, 0.068, 0], [0.0, 0.042, 0.054, 0], [0.04, 0.026, 0.04, 0]]
    made = sew(rings, sleeve, -0.11, 0.585, -0.49)
    cloth.simulate(made, holds(made, (-0.11, 0.03), (0.585, 0.05), (-0.49, 0.03)), frames=40, grow=0.075, bend=1.0, mass=0.5)
    skin = finish(made, KNIT, (1, 1, 1), 10500)
    ribbing(made_waist=True)
    scarf()
    satchel(skin)


def scarf(paint=(0.2, 0.18, 0.16)):
    """A loose loop of cloth that collapses around the neck."""
    n, m = 90, 26
    points, faces = [], []
    for i in range(n):
        a = 2 * np.pi * i / n
        for k in range(m):
            b = 2 * np.pi * k / m
            r = 0.042 + 0.006 * np.sin(5 * a + 2 * b)
            points.append([(0.115 + r * np.cos(b)) * np.cos(a), H + 0.575 + 1.35 * r * np.sin(b) + 0.018 * np.sin(a + 0.5), 0.0 + (0.112 + r * np.cos(b)) * np.sin(a)])
    for i in range(n):
        for k in range(m):
            p, q = i * m + k, ((i + 1) % n) * m + k
            p2, q2 = i * m + (k + 1) % m, ((i + 1) % n) * m + (k + 1) % m
            faces.append([p, p2, q2, q])
    made = cloth.add_object("scarf", points, faces)
    cloth.simulate(made, np.zeros(len(points)), frames=34, grow=0.16, bend=0.5, mass=0.4, puff=0.6)
    cloth.refine(made)
    cloth.thin(made, 7500)
    p, f = cloth.read_points(made), orient(cloth.read_points(made), cloth.read_faces(made))
    w = rigid(len(p), 1)
    put("cloth", p, f, KNIT, paint, False, weights=w)


def uniform():
    rings = [[-0.1, 0.184, 0.138, 0.01], [0.0, 0.176, 0.134, 0.008], [0.1, 0.166, 0.122, 0.004], [0.2, 0.174, 0.126, -0.002]] + SHOULDERS[1:] + [[0.55, 0.086, 0.078, 0.012], [0.64, 0.078, 0.076, 0.012]]
    sleeve = [[-0.58, 0.044, 0.048, 0], [-0.48, 0.052, 0.056, 0], [-0.3, 0.059, 0.063, 0], [-0.13, 0.066, 0.074, 0], [-0.06, 0.056, 0.068, 0], [0.0, 0.042, 0.054, 0], [0.04, 0.026, 0.04, 0]]
    made = sew(rings, sleeve, -0.05, 0.585, -0.49)
    cloth.simulate(made, holds(made, (-0.05, 0.03), (0.585, 0.05), (-0.49, 0.03)), frames=40, grow=0.08, bend=0.8)
    skin = finish(made, NYLON, (1, 1, 1), 9500)
    for s in (-1, 1):
        strip(skin, [rig.from_bone([s * 0.2, y, 0.0], rig.ARM[s]) for y in (-0.1, -0.2)], 0.1, 0.008, NYLON, (0.86, 0.86, 0.86), True, [-s, 0, 0])


def rags():
    """A torn shirt over bare skin."""
    made = sew([[-0.14, 0.18, 0.138, 0.01], [0.0, 0.176, 0.134, 0.01], [0.1, 0.16, 0.118, 0.004], [0.2, 0.168, 0.12, -0.002]] + SHOULDERS[1:] + [[0.55, 0.092, 0.082, 0.012], [0.64, 0.086, 0.082, 0.012]],
               [[-0.4, 0.062, 0.066, 0], [-0.2, 0.062, 0.068, 0], [-0.13, 0.066, 0.074, 0], [-0.06, 0.056, 0.068, 0], [0.0, 0.042, 0.054, 0], [0.04, 0.026, 0.04, 0]], -0.12, 0.55, -0.27)
    cloth.simulate(made, holds(made, None, (0.55, 0.04)), frames=46, grow=0.05, bend=0.3, mass=0.25)
    cloth.refine(made)
    p = cloth.read_points(made)
    rip = noise(p * [1, 0.45, 1], 17, 3) * 0.65 + noise(p, 60, 5) * 0.35
    low = np.clip((H + 0.1 - p[:, 1]) * 1.6, 0, 0.3)
    flank = np.exp(-((p[:, 0] - 0.05) / 0.09) ** 2 - ((p[:, 1] - H - 0.2) / 0.1) ** 2) * (p[:, 2] < 0) * 0.42
    cut = rip + low + flank
    for s in (-1, 1):
        cut += 0.5 * rig.smooth(-0.15, -0.27, rig.to_bone(p, rig.ARM[s])[:, 1]) * (p[:, 0] * s > 0.2)
    bm = bmesh.new()
    bm.from_mesh(made.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[v for v, c in zip(list(bm.verts), cut) if c > 0.79], context="VERTS")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(made.data)
    bm.free()
    cloth.thin(made, 10500)
    points, faces = cloth.read_points(made), cloth.read_faces(made)
    put("cloth", points, faces, COTTON, (1, 1, 1))


def bare(arms=True, trunk=True, feet=True):
    """Skin that the clothes leave open, for the Hollowed."""
    tubes = []
    if trunk:
        tubes.append(cloth.torso([[a, b * 0.93, c * 0.93, d] for a, b, c, d in cloth.TORSO]))
        for s in (-1, 1):
            for i in range(6):
                y = 0.13 + i * 0.038
                wide = 0.125 + 0.012 * i
                arc = np.array([[s * wide * np.sin(t), H + y - 0.05 * np.cos(t) + 0.02, -0.004 - (0.083 + 0.005 * i) * np.cos(t)] for t in np.linspace(0.35, 1.9, 14)])
                tubes.append(rod(arc, 0.0075))
            tubes.append(rod(np.array([[s * 0.02, H + 0.49, -0.07], [s * 0.1, H + 0.5, -0.06], [s * 0.18, H + 0.49, -0.02]]), 0.009))
    if arms:
        for s in (-1, 1):
            tubes.append(cloth.limb([[a, b * 0.8, c * 0.82, d] for a, b, c, d in cloth.ARM], rig.ARM[s]))
    made = cloth.fuse("bare", tubes, 0.0075, 3)
    cloth.thin(made, 7000)
    points, faces = cloth.read_points(made), cloth.read_faces(made)
    put("skin", points, faces, paint=(1, 1, 1), double=False)
    if feet:
        for s in (-1, 1):
            foot = [lie([[-0.055, 0.03, 0.03, 0.035], [-0.02, 0.034, 0.036, 0.036], [0.03, 0.036, 0.036, 0.04], [0.09, 0.042, 0.022, 0.024], [0.13, 0.045, 0.014, 0.016], [0.15, 0.042, 0.01, 0.012]])]
            foot.append(cloth.tube([[-0.86, 0.03, 0.034, 0.008], [-0.8, 0.034, 0.04, 0.008], [-0.72, 0.042, 0.046, 0.012]]))
            for i in range(5):
                x = -s * 0.034 + s * i * 0.0165
                size = 0.0115 if i == 0 else 0.0078
                foot.append(rod(np.array([[x, -0.889, -0.13], [x, -0.887, -0.155 - (0.012 if i < 2 else 0.006 - i * 0.004)], [x, -0.891, -0.172 - (0.01 if i < 2 else 0.004 - i * 0.005)]]), size))
            shaped = cloth.fuse("foot", foot, 0.005, 3)
            cloth.thin(shaped, 2200)
            p = rig.from_bone(cloth.read_points(shaped), rig.LEG[s])
            put("skin", p, cloth.read_faces(shaped), paint=(0.94, 0.9, 0.88), double=False)


def rod(path, radius, end=None, sides=14):
    """A rounded rod along a path of points."""
    path = np.asarray(path, float)
    length = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
    n = max(6, int(length[-1] / max(radius * 0.6, 0.002)))
    t = np.linspace(0, length[-1], n)
    line = np.stack([np.interp(t, length, path[:, c]) for c in range(3)], 1)
    for _ in range(3):
        line[1:-1] = 0.5 * line[1:-1] + 0.25 * (line[:-2] + line[2:])
    end = radius if end is None else end
    rounding = np.sqrt(np.clip(1 - np.clip(1 - np.minimum(t, length[-1] - t) / radius, 0, 1) ** 2, 0.02, 1))
    size = np.linspace(radius, end, n) * rounding
    along = np.gradient(line, axis=0)
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    helper = np.array([0.13, 0.31, 0.94])
    a = np.cross(along, helper)
    a /= np.linalg.norm(a, axis=1, keepdims=True)
    b = np.cross(along, a)
    turn = np.linspace(0, 2 * np.pi, sides, endpoint=False)
    points = (line[:, None] + size[:, None, None] * (np.cos(turn)[None, :, None] * a[:, None] + np.sin(turn)[None, :, None] * b[:, None])).reshape(-1, 3)
    faces = [[r * sides + i, r * sides + (i + 1) % sides, (r + 1) * sides + (i + 1) % sides, (r + 1) * sides + i] for r in range(n - 1) for i in range(sides)]
    faces += [list(range(sides))[::-1], list(range((n - 1) * sides, n * sides))]
    return points, faces


def lie(rings, ground=-0.9):
    """A tube lying forward from the heel: distance forward, half width, half height, height of its center."""
    p, f = cloth.tube(rings)
    return np.stack([p[:, 0], p[:, 2] + ground, -p[:, 1]], 1), f


def boots(paint=(0.045, 0.04, 0.038), tall=-0.7):
    for s in (-1, 1):
        shape = [lie([[-0.075, 0.034, 0.036, 0.046], [-0.05, 0.042, 0.046, 0.052], [0.0, 0.043, 0.048, 0.056], [0.06, 0.047, 0.038, 0.048], [0.12, 0.05, 0.03, 0.038], [0.165, 0.045, 0.027, 0.034], [0.19, 0.03, 0.02, 0.03]]),
                 cloth.tube([[-0.86, 0.042, 0.054, 0.01], [-0.8, 0.045, 0.056, 0.006], [-0.74, 0.052, 0.06, 0.01], [tall, 0.056, 0.064, 0.012]])]
        # Creases across the instep, and a padded collar.
        for z, y in ((-0.085, -0.817), (-0.07, -0.8), (-0.058, -0.782)):
            shape.append(rod([[-0.03, y - 0.012, z + 0.012], [0, y, z], [0.03, y - 0.012, z + 0.012]], 0.0075))
        shape.append(rod([[0.056 * np.cos(a), tall, 0.012 + 0.064 * np.sin(a)] for a in np.linspace(0, 2 * np.pi, 30)], 0.008))
        upper = cloth.fuse("boot", shape, 0.006, 3)
        cloth.keep(upper, lambda p: p[:, 1] < tall + 0.004)
        cloth.thin(upper, 2000)
        p = cloth.read_points(upper)
        put("cloth", rig.from_bone(p, rig.LEG[s]), cloth.read_faces(upper), LEATHER, paint, False, rounds=3)
        n = 48
        outline = []
        for a in np.linspace(0, 2 * np.pi, n, endpoint=False):
            z = 0.06 - 0.137 * np.cos(a)
            wide = 0.043 + 0.012 * rig.smooth(0.0, 0.13, np.array(z))
            outline.append([wide * np.sign(np.sin(a)) * abs(np.sin(a)) ** 0.62, -z])
        outline = np.array(outline)
        sole = []
        for y, grow in ((-0.903, 0.97), (-0.9, 1.03), (-0.884, 1.05), (-0.872, 1.03), (-0.868, 0.96)):
            tread = 1 + (0.02 * (np.arange(n) % 2) if y < -0.88 else 0)
            sole.append(np.stack([outline[:, 0] * grow * tread, np.full(n, y), (outline[:, 1] + 0.06) * grow * tread - 0.06], 1))
        points = np.concatenate(sole + [[[0, -0.903, -0.06]]])
        faces = [f for r in range(4) for i in range(n) for f in ([r * n + i, r * n + (i + 1) % n, (r + 1) * n + (i + 1) % n], [r * n + i, (r + 1) * n + (i + 1) % n, (r + 1) * n + i])]
        faces += [[(i + 1) % n, i, len(points) - 1] for i in range(n)]
        put("cloth", rig.from_bone(points, rig.LEG[s]), orient(points, np.array(faces)), RUBBER, (0.03, 0.03, 0.032), False, shade=False, rounds=0)
        boot = Skin(p, cloth.read_faces(upper))
        for i in range(6):
            y = -0.832 + i * 0.022
            for flip in (-1, 1):
                strip_local(boot, [[-0.02 * flip, y, 0], [0.02 * flip, y + 0.02, 0]], 0.005, 0.004, (0.07, 0.065, 0.06), s)


def strip_local(skin, path, width, thick, paint, side):
    """A lace: like strip, but on a shoe in the leg's own space."""
    count = len(parts)
    strip(skin, [[a, b, -0.16] for a, b, _ in path], width, thick, COTTON, paint, False, [0, -0.25, 0.968])
    for piece in parts[count:]:
        piece["points"] = rig.from_bone(piece["points"], rig.LEG[side])
        piece["normals"] = piece["normals"] @ rig.BIND[rig.LEG[side]][:3, :3].T
        piece["weights"] = rig.body_weights(piece["points"])
        piece["uv"] = piece["points"][:, :2].copy()


def hands(grip=False, glove=None, claws=False):
    for s in (-1, 1):
        # Palm toward the thigh, thumb forward (-z). `s` mirrors across the body.
        tubes = [cloth.tube([[-0.6, 0.0125, 0.038, -0.004], [-0.575, 0.0145, 0.042, -0.004], [-0.54, 0.016, 0.039, -0.002], [-0.515, 0.0175, 0.031, 0.0], [-0.49, 0.0195, 0.026, 0.0], [-0.43, 0.026, 0.032, 0.0]], sides=28)]
        longer = 1.35 if claws else 1.0
        for i, (z, size, reach) in enumerate(((-0.0315, 0.0083, 0.073), (-0.0105, 0.0087, 0.081), (0.0105, 0.0083, 0.076), (0.03, 0.0071, 0.06))):
            a = [0.0, -0.585, z]
            line, at, angle = [a], np.array(a), 0.12
            for k, share in enumerate((0.46, 0.3, 0.24)):
                angle += (1.35, 1.5, 0.9)[k] if grip else (0.16, 0.3, 0.22)[k] + 0.05 * i
                at = at + reach * longer * share * np.array([-s * np.sin(angle), -np.cos(angle), 0.02 * (i - 1.3)])
                line.append(at)
            tubes.append(rod(line, size, size * 0.78))
            for joint in line[1:3]:
                tubes.append(rod([np.array(joint) - [0, 0.002, 0], np.array(joint) + [0, 0.002, 0]], size * 1.08))
            tubes.append(rod([[s * 0.006, -0.55, z * 0.8], [s * 0.005, -0.588, z]], 0.0075))
        thumb = [[-s * 0.002, -0.515, -0.024], [-s * 0.012, -0.548, -0.046], [-s * (0.026 if grip else 0.019), -0.577, -0.053], [-s * (0.042 if grip else 0.025), -0.598, -0.05]]
        tubes.append(rod(thumb, 0.0115, 0.0085))
        made = cloth.fuse("hand", tubes, 0.0032, 3)
        cloth.keep(made, lambda p: p[:, 1] < -0.44)
        cloth.thin(made, 2000)
        p = cloth.read_points(made)
        if glove is None:
            tone = np.ones((len(p), 3))
            knuckle = np.zeros(len(p))
            for z in (-0.0315, -0.0105, 0.0105, 0.03):
                knuckle += np.exp(-((p[:, 1] + 0.588) / 0.008) ** 2 - ((p[:, 2] - z) / 0.008) ** 2)
            tone *= (1 - np.clip(knuckle, 0, 1)[:, None] * [0.05, 0.2, 0.2]) * (1 - rig.smooth(-0.6, -0.66, p[:, 1])[:, None] * [0.0, 0.12, 0.1])
            put("skin", rig.from_bone(p, rig.ARM[s]), cloth.read_faces(made), paint=(1, 1, 1), double=False, weights=rigid(len(p), rig.ARM[s] + 1))
            parts[-1]["colors"][:, :3] = tone
        else:
            put("cloth", rig.from_bone(p, rig.ARM[s]), cloth.read_faces(made), LEATHER, glove, False, weights=rigid(len(p), rig.ARM[s] + 1))


KINDS = {
    "jacket": lambda: (trousers(DENIM, (0.1, 0.13, 0.2)), bomber(), boots((0.1, 0.062, 0.038)), hands()),
    "coat": lambda: (trousers(COTTON, (0.055, 0.057, 0.065)), coat(), boots(), hands()),
    "umbrella": lambda: (trousers(COTTON, (0.055, 0.057, 0.065)), coat(), boots(), hands(grip=True)),
    "long": lambda: (trousers(DENIM, (0.055, 0.06, 0.075)), sweater(), boots((0.06, 0.045, 0.038)), hands()),
    "hood": lambda: (trousers(COTTON, (0.075, 0.075, 0.07), cargo=True, loose=0.008), hoodie(), boots(), hands()),
    "soldier": lambda: (trousers(NYLON, (0.82, 0.82, 0.82), dyed=True, loose=0.006, cargo=True), uniform(), boots(), hands(grip=True, glove=(0.05, 0.052, 0.056))),
    "hollow": lambda: (trousers(COTTON, (0.07, 0.07, 0.072)), rags(), bare(), hands(claws=True)),
}

if __name__ == "__main__":
    kind, folder = sys.argv[-2:]
    cloth.clear()
    cloth.mannequin()
    KINDS[kind]()
    rig.write_glb(os.path.join(folder, kind + ".glb"), [m for m in (merge("cloth"), merge("skin")) if m])
    print("DONE", kind, {p["name"]: 0 for p in parts}, "triangles", sum(len(p["faces"]) for p in parts))
