"""The skeleton shared with game/actors/body.gd, and the writer for the game's .glb files.

Everything is in the game's space: meters, +Y up, -Z forward.
Models are made with the arms and legs held slightly out (the bind pose), so cloth does not stick to the body.
"""
import json
import struct

import numpy as np

HIP, THIGH, SHIN, UPPER_ARM, FOREARM = 0.9, 0.42, 0.395, 0.28, 0.27
BONES = ["HIPS", "CHEST", "HEAD", "THIGH_L", "SHIN_L", "FOOT_L", "THIGH_R", "SHIN_R", "FOOT_R", "ARM_L", "FOREARM_L", "ARM_R", "FOREARM_R"]
PARENT = [-1, 0, 1, 0, 3, 4, 0, 6, 7, 1, 9, 1, 11]
OFFSET = np.array([
    [0, HIP, 0], [0, 0.12, 0], [0, 0.455, 0],
    [-0.095, 0, 0], [0, -THIGH, 0], [0, -SHIN, 0], [0.095, 0, 0], [0, -THIGH, 0], [0, -SHIN, 0],
    [-0.2, 0.35, 0], [0, -UPPER_ARM, 0], [0.2, 0.35, 0], [0, -UPPER_ARM, 0]], float)
ARM_OUT, LEG_OUT = np.radians(32), np.radians(6)
ARM = {-1: 9, 1: 11}
LEG = {-1: 3, 1: 6}


def turn_z(angle):
    c, s = np.cos(angle), np.sin(angle)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1.0]])


def bind_pose():
    """World matrix of every bone in the bind pose."""
    world = []
    for bone, parent in enumerate(PARENT):
        local = np.eye(4)
        local[:3, 3] = OFFSET[bone]
        for side in (-1, 1):
            if bone == ARM[side]:
                local[:3, :3] = turn_z(side * ARM_OUT)
            if bone == LEG[side]:
                local[:3, :3] = turn_z(side * LEG_OUT)
        world.append(local if parent < 0 else world[parent] @ local)
    return np.array(world)


BIND = bind_pose()


def to_bone(points, bone):
    return (points - BIND[bone][:3, 3]) @ BIND[bone][:3, :3]


def from_bone(points, bone):
    return np.asarray(points) @ BIND[bone][:3, :3].T + BIND[bone][:3, 3]


def smooth(low, high, x):
    t = np.clip((x - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def body_weights(points, skirt=False):
    """Blend weights from where a point sits along each limb."""
    w = np.zeros((len(points), len(BONES)))
    y = points[:, 1] - HIP
    chest = smooth(0.02, 0.22, y)
    left = np.ones(len(points))
    for side in (-1, 1):
        arm = ARM[side]
        q = to_bone(points, arm)
        along = np.clip(-q[:, 1], 0, UPPER_ARM + FOREARM)
        to_arm = np.linalg.norm(q + np.stack([0 * along, along, 0 * along], 1), axis=1) - 0.06
        to_torso = np.hypot(points[:, 0] / 0.175, points[:, 2] / 0.115) * 0.14 - 0.14
        on_arm = smooth(0.05, -0.1, q[:, 1]) * smooth(-0.02, 0.05, to_torso - to_arm) * (points[:, 0] * side > 0.05)
        fore = smooth(-UPPER_ARM + 0.06, -UPPER_ARM - 0.06, q[:, 1])
        w[:, arm] += on_arm * (1 - fore)
        w[:, arm + 1] += on_arm * fore
        left -= on_arm
    right = smooth(-0.07, 0.07, points[:, 0]) if skirt else smooth(-0.025, 0.025, points[:, 0])
    for side, share in ((-1, 1 - right), (1, right)):
        leg = LEG[side]
        q = to_bone(points, leg)
        on_leg = smooth(-0.03, -0.3, y) * 0.96 if skirt else smooth(0.05, -0.11, q[:, 1])
        shin = 0 * y if skirt else smooth(-THIGH + 0.07, -THIGH - 0.07, q[:, 1])
        foot = 0 * y if skirt else smooth(-THIGH - SHIN + 0.045, -THIGH - SHIN - 0.005, q[:, 1])
        part = left * share * on_leg * (y < 0.1)
        w[:, leg] += part * (1 - shin)
        w[:, leg + 1] += part * shin * (1 - foot)
        w[:, leg + 2] += part * shin * foot
    rest = np.clip(1 - w.sum(1), 0, 1)
    w[:, 1] += rest * chest
    w[:, 0] += rest * (1 - chest)
    return w


def spread(w, faces, rounds=6):
    """Averages weights with the neighbors, so joints bend without a crease."""
    edges = np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]])
    edges = np.concatenate([edges, edges[:, ::-1]])
    count = np.bincount(edges[:, 0], minlength=len(w)).clip(1)[:, None]
    for _ in range(rounds):
        total = np.zeros_like(w)
        np.add.at(total, edges[:, 0], w[edges[:, 1]])
        w = 0.5 * w + 0.5 * total / count
    return w


def normals_of(points, faces):
    n = np.zeros_like(points)
    a, b, c = points[faces[:, 0]], points[faces[:, 1]], points[faces[:, 2]]
    face = np.cross(b - a, c - a)
    for i in range(3):
        np.add.at(n, faces[:, i], face)
    return n / np.linalg.norm(n, axis=1, keepdims=True).clip(1e-12)


def write_glb(path, parts, shapes=()):
    """Each part: dict(name, points, faces, weights, normals?, uv?, uv2?, colors? (4 columns), shapes? {name: (points, normals)})."""
    blob, views, accessors, primitives, materials = bytearray(), [], [], [], []

    def add(data, kind, target=None, bounds=False):
        data = np.ascontiguousarray(data)
        while len(blob) % 4:
            blob.append(0)
        view = {"buffer": 0, "byteOffset": len(blob), "byteLength": data.nbytes}
        if target:
            view["target"] = target
        views.append(view)
        blob.extend(data.tobytes())
        code = {"float32": 5126, "uint32": 5125, "uint16": 5123, "uint8": 5121}[str(data.dtype)]
        entry = {"bufferView": len(views) - 1, "componentType": code, "count": len(data), "type": kind}
        if bounds:
            entry["min"], entry["max"] = data.min(0).tolist(), data.max(0).tolist()
        accessors.append(entry)
        return len(accessors) - 1

    for part in parts:
        points = part["points"].astype("f4")
        faces = part["faces"]
        normals = part.get("normals")
        if normals is None:
            normals = normals_of(part["points"], faces)
        order = np.argsort(-part["weights"], axis=1)[:, :4]
        weights = np.take_along_axis(part["weights"], order, 1)
        weights = weights / weights.sum(1, keepdims=True)
        attributes = {
            "POSITION": add(points, "VEC3", 34962, True), "NORMAL": add(normals.astype("f4"), "VEC3", 34962),
            "JOINTS_0": add(order.astype("u2"), "VEC4", 34962), "WEIGHTS_0": add(weights.astype("f4"), "VEC4", 34962)}
        for key, name in (("uv", "TEXCOORD_0"), ("uv2", "TEXCOORD_1")):
            if key in part:
                attributes[name] = add(part[key].astype("f4"), "VEC2", 34962)
        if "colors" in part:
            attributes["COLOR_0"] = add(part["colors"].astype("f4"), "VEC4", 34962)
        materials.append({"name": part["name"], "doubleSided": bool(part.get("double"))})
        primitive = {"attributes": attributes, "indices": add(faces.astype("u4").ravel(), "SCALAR", 34963), "material": len(materials) - 1}
        if shapes:
            moved = part.get("shapes", {})
            primitive["targets"] = []
            for name in shapes:
                at, facing = moved.get(name, (part["points"], normals))
                primitive["targets"].append({"POSITION": add((at - part["points"]).astype("f4"), "VEC3", None, True), "NORMAL": add((facing - normals).astype("f4"), "VEC3")})
        primitives.append(primitive)

    inverse = np.linalg.inv(BIND).transpose(0, 2, 1).astype("f4").reshape(len(BONES), 16)
    nodes = [{"name": name, "translation": OFFSET[i].tolist(), "children": [k for k, p in enumerate(PARENT) if p == i]} for i, name in enumerate(BONES)]
    for node in nodes:
        if not node["children"]:
            del node["children"]
    nodes.append({"name": "Body", "mesh": 0, "skin": 0})
    mesh = {"name": "Body", "primitives": primitives}
    if shapes:
        mesh["extras"] = {"targetNames": list(shapes)}
        mesh["weights"] = [0.0] * len(shapes)
    doc = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0, len(nodes) - 1]}], "nodes": nodes, "meshes": [mesh], "materials": materials,
           "skins": [{"joints": list(range(len(BONES))), "skeleton": 0, "inverseBindMatrices": add(inverse, "MAT4")}],
           "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob += b"\0" * (-len(blob) % 4)
    with open(path, "wb") as out:
        out.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(blob)))
        out.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
        out.write(struct.pack("<II", len(blob), 0x004E4942) + blob)
