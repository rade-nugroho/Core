"""Sews garments around a mannequin and lets Blender's cloth simulation fold them."""
import bmesh
import bpy
import numpy as np
from mathutils import Vector

import rig

# Height, half width, half depth, center z. Heights are measured from the joint the part hangs on.
TORSO = [[-0.13, 0.13, 0.095, 0.01], [-0.05, 0.165, 0.118, 0.012], [0.02, 0.166, 0.118, 0.01], [0.1, 0.148, 0.1, 0.004], [0.2, 0.15, 0.1, -0.002], [0.3, 0.172, 0.115, -0.008],
         [0.38, 0.182, 0.115, -0.004], [0.45, 0.175, 0.095, 0.004], [0.5, 0.135, 0.075, 0.01], [0.54, 0.08, 0.062, 0.01], [0.6, 0.056, 0.058, 0.01]]
LEG = [[-0.9, 0.03, 0.03, 0.0], [-0.815, 0.036, 0.042, 0.006], [-0.7, 0.046, 0.05, 0.014], [-0.58, 0.054, 0.062, 0.02], [-0.47, 0.05, 0.054, 0.006], [-0.42, 0.053, 0.06, -0.002], [-0.3, 0.064, 0.07, 0.0], [-0.12, 0.08, 0.09, 0.004], [0.04, 0.085, 0.1, 0.008]]
ARM = [[-0.55, 0.022, 0.028, 0.0], [-0.5, 0.025, 0.03, 0.0], [-0.4, 0.036, 0.04, 0.0], [-0.33, 0.04, 0.043, 0.0], [-0.28, 0.037, 0.041, 0.002], [-0.18, 0.045, 0.049, 0.0], [-0.1, 0.05, 0.056, 0.0], [-0.04, 0.045, 0.054, 0.0], [0.01, 0.036, 0.046, 0.0], [0.05, 0.022, 0.034, 0.0]]


def to_blender(p):
    return np.stack([p[:, 0], -p[:, 2], p[:, 1]], 1)


def to_game(p):
    return np.stack([p[:, 0], p[:, 2], -p[:, 1]], 1)


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def add_object(name, points, faces):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(to_blender(np.asarray(points, float)).tolist(), [], [list(map(int, f)) for f in faces])
    mesh.update()
    made = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(made)
    return made


def read_points(thing):
    flat = np.empty(len(thing.data.vertices) * 3)
    thing.data.vertices.foreach_get("co", flat)
    return to_game(flat.reshape(-1, 3))


def read_faces(thing):
    thing.data.calc_loop_triangles()
    flat = np.empty(len(thing.data.loop_triangles) * 3, "i4")
    thing.data.loop_triangles.foreach_get("vertices", flat)
    return flat.reshape(-1, 3)


def tube(rings, grow=0.0, sides=32, steps=8):
    """A closed tube through the rings, widened by `grow`."""
    rings = np.asarray(rings, float)
    t = np.linspace(0, len(rings) - 1, (len(rings) - 1) * steps + 1)
    k = np.arange(len(rings))
    fine = np.stack([np.interp(t, k, rings[:, c]) for c in range(4)], 1)
    kernel = np.hanning(steps * 2 + 1)
    pad = np.pad(fine[:, 1:], ((steps, steps), (0, 0)), "edge")
    fine[:, 1:] = np.stack([np.convolve(pad[:, c], kernel / kernel.sum(), "valid") for c in range(3)], 1)
    angle = np.arange(sides) / sides * 2 * np.pi
    points = np.stack([(fine[:, 1:2] + grow) * np.cos(angle), np.repeat(fine[:, :1], sides, 1), fine[:, 3:4] + (fine[:, 2:3] + grow) * np.sin(angle)], 2).reshape(-1, 3)
    faces = []
    for r in range(len(fine) - 1):
        for i in range(sides):
            a, b = r * sides + i, r * sides + (i + 1) % sides
            faces.append([a, a + sides, b + sides, b])
    faces.append(list(range(sides)))
    faces.append(list(range((len(fine) - 1) * sides, len(fine) * sides))[::-1])
    return points, faces


def activate(thing):
    bpy.ops.object.select_all(action="DESELECT")
    thing.select_set(True)
    bpy.context.view_layer.objects.active = thing


def fuse(name, tubes, voxel, rounds=6):
    """Joins closed tubes into one continuous skin."""
    points, faces = [], []
    for p, f in tubes:
        base = sum(len(q) for q in points)
        points.append(p)
        faces += [[i + base for i in face] for face in f]
    made = add_object(name, np.concatenate(points), faces)
    activate(made)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    made.data.remesh_voxel_size = voxel
    bpy.ops.object.voxel_remesh()
    relax = made.modifiers.new("relax", "SMOOTH")
    relax.factor, relax.iterations = 0.5, rounds
    bpy.ops.object.modifier_apply(modifier="relax")
    return made


def limb(rings, bone, grow=0.0):
    p, f = tube(rings, grow)
    return rig.from_bone(p, bone), f


def torso(rings, grow=0.0):
    p, f = tube(rings, grow)
    return p + [0, rig.HIP, 0], f


HEAD = [[0.585, 0.055, 0.06, 0.006], [0.62, 0.062, 0.08, 0.0], [0.68, 0.076, 0.098, 0.002], [0.72, 0.085, 0.1, 0.004], [0.78, 0.079, 0.1, 0.006], [0.82, 0.062, 0.08, 0.008], [0.845, 0.03, 0.04, 0.008]]


def slopes(grow=0.0):
    """The muscles from the neck to each shoulder, as a bent tube from side to side."""
    p, f = tube([[-0.19, 0.032, 0.042, 0], [-0.1, 0.042, 0.055, 0], [0.0, 0.045, 0.058, 0], [0.1, 0.042, 0.055, 0], [0.19, 0.032, 0.042, 0]], grow)
    reach = np.abs(p[:, 1])
    return np.stack([p[:, 1], p[:, 0] + rig.HIP + 0.505 - 0.3 * np.clip(reach - 0.035, 0, 1), p[:, 2] + 0.008], 1), [g[::-1] for g in f]


def block(thing):
    """Makes cloth that comes later lie on top of this."""
    thing.modifiers.new("wall", "COLLISION")
    thing.collision.thickness_outer = 0.005
    thing.collision.cloth_friction = 10


def mannequin():
    made = fuse("mannequin", [torso(TORSO), torso(HEAD), slopes()] + [limb(LEG, rig.LEG[s]) for s in (-1, 1)] + [limb(ARM, rig.ARM[s]) for s in (-1, 1)], 0.018)
    wall = made.modifiers.new("wall", "COLLISION")
    made.collision.thickness_outer = 0.004
    made.collision.cloth_friction = 14
    return made


def keep(thing, inside):
    """Deletes every face whose center fails the test."""
    bm = bmesh.new()
    bm.from_mesh(thing.data)
    centers = to_game(np.array([f.calc_center_median() for f in bm.faces]))
    good = inside(centers)
    bmesh.ops.delete(bm, geom=[f for f, ok in zip(list(bm.faces), good) if not ok], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(thing.data)
    bm.free()


def edge_points(thing):
    bm = bmesh.new()
    bm.from_mesh(thing.data)
    found = [v.index for v in bm.verts if v.is_boundary]
    bm.free()
    return np.array(found)


def snap_edges(thing, rules):
    """Cuts leave saw teeth. Each rule (test, value function) puts the open edge exactly on its line."""
    points = read_points(thing)
    border = edge_points(thing)
    for test, move in rules:
        chosen = border[test(points[border])]
        points[chosen] = move(points[chosen])
    thing.data.vertices.foreach_set("co", to_blender(points).ravel())
    thing.data.update()


def simulate(thing, hold, frames=70, grow=0.05, stiff=1.0, bend=0.6, mass=0.35, gravity=1.0, puff=0.0):
    """`hold` is how firmly each point stays where it was sewn, from 0 to 1. `grow` is spare cloth."""
    group = thing.vertex_groups.new(name="hold")
    for i, value in enumerate(hold):
        if value > 0.01:
            group.add([i], float(value), "REPLACE")
    cloth = thing.modifiers.new("cloth", "CLOTH")
    s = cloth.settings
    s.quality, s.mass, s.air_damping = 5, mass, 2.0
    s.tension_stiffness = s.compression_stiffness = 18 * stiff
    s.shear_stiffness = 7 * stiff
    s.bending_stiffness = bend
    s.tension_damping = s.compression_damping = s.shear_damping = 6
    s.bending_damping = 0.6
    s.vertex_group_mass, s.pin_stiffness = "hold", 1.2
    s.shrink_min = -grow
    s.effector_weights.gravity = gravity
    if puff:
        s.use_pressure, s.uniform_pressure_force = True, puff
    c = cloth.collision_settings
    c.collision_quality, c.distance_min = 2, 0.005
    c.use_self_collision = False
    cloth.point_cache.frame_start, cloth.point_cache.frame_end = 1, frames
    scene = bpy.context.scene
    scene.frame_start, scene.frame_end = 1, frames
    for frame in range(1, frames + 1):
        scene.frame_set(frame)
    activate(thing)
    bpy.ops.object.modifier_apply(modifier="cloth")


def refine(thing, levels=1):
    activate(thing)
    finer = thing.modifiers.new("finer", "SUBSURF")
    finer.levels = levels
    bpy.ops.object.modifier_apply(modifier="finer")


def thin(thing, triangles):
    activate(thing)
    count = len(read_faces(thing))
    if count > triangles:
        less = thing.modifiers.new("less", "DECIMATE")
        less.ratio = triangles / count
        bpy.ops.object.modifier_apply(modifier="less")
