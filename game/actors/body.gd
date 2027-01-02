extends Node3D

# A clothed human figure. The body is one mesh skinned to a skeleton with linear blend weights,
# and the legs and arms are posed with two-bone IK. Meshes are built once for each kind.
const Shape := preload("res://world/shape.gd")
const Looks := preload("res://world/looks.gd")
const Rifle := preload("res://actors/rifle.gd")
const Head := preload("res://actors/head.gd")
const HIP := 0.9
const THIGH := 0.42
const SHIN := 0.395
const ANKLE := 0.085
const UPPER_ARM := 0.28
const FOREARM := 0.27
const LOOKS := ["jacket", "coat", "umbrella", "long", "hood"]
const SKINS := [Color("c98f6e"), Color("8a5a3f"), Color("e0b291"), Color("5f3c2a"), Color("a97452")]
const CHARACTER_LAYER := 2
const IK_RANGE := 25.0

enum Bone { HIPS, CHEST, HEAD, THIGH_L, SHIN_L, FOOT_L, THIGH_R, SHIN_R, FOOT_R, ARM_L, FOREARM_L, ARM_R, FOREARM_R }

# Parent and offset of each bone at rest.
const RIG := [
	[-1, Vector3(0, HIP, 0)], [0, Vector3(0, 0.12, 0)], [1, Vector3(0, 0.455, 0)],
	[0, Vector3(-0.095, 0, 0)], [3, Vector3(0, -THIGH, 0)], [4, Vector3(0, -SHIN, 0)],
	[0, Vector3(0.095, 0, 0)], [6, Vector3(0, -THIGH, 0)], [7, Vector3(0, -SHIN, 0)],
	[1, Vector3(-0.2, 0.35, 0)], [9, Vector3(0, -UPPER_ARM, 0)], [1, Vector3(0.2, 0.35, 0)], [11, Vector3(0, -UPPER_ARM, 0)],
]

static var _meshes := {}
static var _surface: ShaderMaterial
static var _ghost: ShaderMaterial

## Soldiers bring the rifle up when this is true.
var raised := false
## Moves the mouth as if speaking.
var talking := false
## Holds an expression, by the names in head.gd. Blinking is automatic.
var mood := {}
## The head turns toward this point when it is in front of the body.
var watching := Vector3.INF
var foot_ik := true

var _kind := ""
var _skeleton := Skeleton3D.new()
var _face := MeshInstance3D.new()
var _gun: Node3D
var _gun_place := Transform3D.IDENTITY
var _cycle := randf()
var _pace := 0.0
var _speed := 0.0
var _time := randf() * 10.0
var _next_blink := randf() * 4.0
var _raise := 0.0
var _down := false
var _feeling := {}
var _gaze := Vector2.ZERO


## Kinds: "soldier", "hollow", "ghost", or one of LOOKS.
func build(cloth: Color, accent: Color, kind: String) -> void:
	_kind = kind
	if _surface == null:
		_surface = Looks.surface(0.5)
		_ghost = ShaderMaterial.new()
		_ghost.shader = preload("res://actors/ghost.gdshader")
	if not _meshes.has(kind):
		_meshes[kind] = [_skinned_mesh(kind), _headwear(kind)]
	for i in RIG.size():
		_skeleton.add_bone(Bone.keys()[i])
		_skeleton.set_bone_parent(i, RIG[i][0])
		_skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, RIG[i][1]))
	_skeleton.reset_bone_poses()
	add_child(_skeleton)
	var skin: Color = {"hollow": Color("aab39f"), "ghost": Color.WHITE}.get(kind, SKINS[randi() % SKINS.size()])
	var figure := MeshInstance3D.new()
	figure.mesh = _meshes[kind][0]
	figure.skin = _skeleton.create_skin_from_rest_transforms()
	_skeleton.add_child(figure)
	figure.skeleton = NodePath("..")
	var neck := _holder(Bone.HEAD)
	_face.mesh = Head.mesh()
	neck.add_child(_face)
	var hat := MeshInstance3D.new()
	hat.mesh = _meshes[kind][1]
	neck.add_child(hat)
	var pieces: Array[MeshInstance3D] = [figure, _face, hat]
	if kind in ["soldier", "umbrella"]:
		_gun = MeshInstance3D.new()
		_gun.mesh = Rifle.mesh() if kind == "soldier" else _umbrella_mesh()
		_holder(Bone.CHEST).add_child(_gun)
		pieces.append(_gun)
	for piece in pieces:
		piece.material_override = _ghost if kind == "ghost" else _surface
		piece.layers = 1 | CHARACTER_LAYER
		piece.set_instance_shader_parameter("cloth", cloth)
		piece.set_instance_shader_parameter("accent", accent)
		piece.set_instance_shader_parameter("skin", skin)
	if kind == "hollow":
		mood = {"frown": 0.9, "jaw": 0.35}
	elif kind == "soldier":
		mood = {"frown": 0.6}
	animate(0.0, 0.0)


func skeleton() -> Skeleton3D:
	return _skeleton


func animate(speed: float, delta: float, lunging := false) -> void:
	_time += delta
	_speed = lerpf(_speed, speed, minf(delta * 9.0, 1.0))
	_pace = clampf(_speed / 3.4, 0.0, 1.0)
	var length := lerpf(1.3, 2.5, _pace)
	_cycle = fposmod(_cycle + _speed * delta / length, 1.0)
	var beat := _cycle * TAU
	var moving := smoothstep(0.05, 0.6, _speed)
	var breath := sin(_time * 1.7) * 0.012
	var lean := breath - _pace * 0.1
	var hips := Vector3(sin(beat) * 0.018 * moving, HIP - 0.012 - 0.03 * _pace + cos(beat * 2.0) * 0.018 * moving, 0)
	var sway := Vector3(0, cos(beat) * 0.1 * moving, sin(beat) * 0.035 * moving)
	if _kind == "hollow":
		hips.y -= 0.03
		lean -= 0.34
		sway.z += 0.1
	_walk(hips, Basis.from_euler(sway * 0.5), length, moving, lunging)
	_turn(Bone.CHEST, Basis.from_euler(Vector3(lean, -sway.y * 1.4, -sway.z)))
	_look(lean, delta)
	if _kind == "hollow":
		for i in 2:
			var arm := Vector3((1.5 + sin(beat * 1.5 + i * 2.0) * 0.3) if lunging else 0.5 + sin(_time + i) * 0.08, 0, 0.1 if i else -0.1)
			_turn(_arm(i), Basis.from_euler(arm))
			_turn(_arm(i) + 1, Basis.from_euler(Vector3(0.35 if lunging else 0.6 - 0.35 * i, 0, 0)))
	elif _kind == "soldier":
		_raise = move_toward(_raise, 1.0 if raised else 0.0, delta * 4.0)
		var low := Transform3D(Basis.from_euler(Vector3(-0.5, 0.55, 0.1)), Vector3(0.08, 0.19, -0.3))
		var high := Transform3D(Basis.from_euler(Vector3(-lean, 0, 0)), Vector3(0.1, 0.335, -0.33))
		_gun_place = low.interpolate_with(high, smoothstep(0.0, 1.0, _raise))
		_gun.transform = _gun_place
		_reach(1, _gun_place * (Rifle.GRIP + Vector3(0.012, 0.0, 0.035)), Vector3(0.9, -1, 0.3))
		_reach(0, _gun_place * (Rifle.GUARD + Vector3(-0.005, -0.045, 0.0)), Vector3(-0.8, -1, 0.1))
	else:
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			_turn(_arm(i), Basis.from_euler(Vector3(cos(beat) * side * 0.42 * moving, 0, side * 0.09)))
			_turn(_arm(i) + 1, Basis.from_euler(Vector3(0.2 + _pace * 0.5, 0, 0)))
		if _kind == "umbrella":
			_gun.position = Vector3(0.15, 0.27, -0.24)
			_reach(1, _gun.position, Vector3(0.6, -1, 0.4))
	_express(delta)


## Goes limp: every bone eases into a random fallen pose while the body tips over.
func fall() -> void:
	_down = true
	var back := randf() > 0.5
	var from: Array[Quaternion] = []
	var to: Array[Quaternion] = []
	for bone in RIG.size():
		from.append(_skeleton.get_bone_pose_rotation(bone))
		to.append(Quaternion.IDENTITY)
	to[Bone.CHEST] = Quaternion.from_euler(Vector3(0, randf_range(-0.3, 0.3), randf_range(-0.2, 0.2)))
	to[Bone.HEAD] = Quaternion.from_euler(Vector3(0, randf_range(-0.9, 0.9), 0))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		to[_leg(i)] = Quaternion.from_euler(Vector3(randf_range(0.0, 0.35), 0, side * randf_range(0.06, 0.25)))
		to[_leg(i) + 1] = Quaternion.from_euler(Vector3(-randf_range(0.1, 0.8), 0, 0))
		to[_leg(i) + 2] = Quaternion.from_euler(Vector3(-0.6, 0, 0))
		to[_arm(i)] = Quaternion.from_euler(Vector3(randf_range(-0.1, 0.2), 0, side * randf_range(0.4, 1.4)))
		to[_arm(i) + 1] = Quaternion.from_euler(Vector3(randf_range(0.1, 0.4), 0, 0))
	var tween := create_tween().set_parallel().set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(self, "rotation:x", PI / 2.0 * (1.0 if back else -1.0), 0.6)
	tween.tween_property(self, "rotation:z", randf_range(-0.25, 0.25), 0.6)
	tween.tween_property(self, "position:y", 0.13, 0.6)
	tween.tween_method(func(t: float) -> void:
		for bone in RIG.size():
			_skeleton.set_bone_pose_rotation(bone, from[bone].slerp(to[bone], t)), 0.0, 1.0, 0.55)
	if _gun:
		tween.tween_property(_gun, "position", Vector3(0.5, -0.05, -0.06 if back else 0.02), 0.5)
		tween.tween_property(_gun, "rotation", Vector3(1.5, 0.3, 1.5), 0.5)
	_face.set_blend_shape_value(0, 1.0)
	_face.set_blend_shape_value(1, 0.3)


## Crouches with both hands over the head.
func cower(delta: float) -> void:
	_time += delta
	var shiver := sin(_time * 31.0) * 0.006
	var hips := Vector3(shiver, 0.5, 0.12)
	_place_hips(hips, Basis.from_euler(Vector3(-0.35, 0, 0)))
	for i in 2:
		_step(i, Vector3(-0.13 if i == 0 else 0.13, ANKLE, -0.08 if i == 0 else 0.14), 0.0)
	_turn(Bone.CHEST, Basis.from_euler(Vector3(-0.5, 0, 0)))
	_turn(Bone.HEAD, Basis.from_euler(Vector3(-0.35, 0, 0)))
	for i in 2:
		_reach(i, Vector3(-0.08 if i == 0 else 0.08, 0.62, -0.1), Vector3(-1 if i == 0 else 1, -0.2, -0.7))
	_feeling = {"jaw": 0.55, "frown": 0.2, "blink": 0.5}
	_express(delta)


func _leg(index: int) -> int:
	return Bone.THIGH_L if index == 0 else Bone.THIGH_R


func _arm(index: int) -> int:
	return Bone.ARM_L if index == 0 else Bone.ARM_R


func _turn(bone: int, turn: Basis) -> void:
	_skeleton.set_bone_pose_rotation(bone, turn.get_rotation_quaternion())


func _place_hips(at: Vector3, turn: Basis) -> void:
	_skeleton.set_bone_pose_position(Bone.HIPS, at)
	_turn(Bone.HIPS, turn)


# A foot on the ground moves back exactly as fast as the body moves forward, so it never slides.
func _walk(hips: Vector3, turn: Basis, length: float, moving: float, lunging: bool) -> void:
	var stance := lerpf(0.62, 0.4, _pace)
	var feet: Array[Vector3] = []
	var pitches: Array[float] = []
	var lowest := 0.0
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var phase := fposmod(_cycle + 0.5 * i, 1.0)
		var travel := stance * length / 2.0
		var at := Vector3(side * lerpf(0.11, 0.075, _pace), 0, 0)
		var pitch := 0.0
		if phase < stance:
			var t := phase / stance
			at.z = lerpf(-travel, travel, t)
			pitch = -0.75 * smoothstep(0.7, 1.0, t) + 0.3 * smoothstep(0.15, 0.0, t)
			at.y = 0.09 * smoothstep(0.7, 1.0, t)
		else:
			var t := (phase - stance) / (1.0 - stance)
			at.z = lerpf(travel, -travel, smoothstep(0.0, 1.0, t))
			at.y = lerpf(0.09, 0.0, t) + sin(PI * t) * lerpf(0.07, 0.22, _pace)
			pitch = lerpf(-0.75, 0.3, smoothstep(0.0, 0.9, t))
		if _kind == "hollow" and i == 1 and not lunging:
			at.y *= 0.25
			pitch *= 0.3
		at.z = lerpf(0.03 * side, at.z, moving)
		at.y *= moving
		var ground := _ground_under(at)
		lowest = minf(lowest, ground)
		at.y += ground
		feet.append(at)
		pitches.append(pitch * moving)
	hips.y += lowest
	_place_hips(hips, turn)
	for i in 2:
		_step(i, feet[i] + Vector3.UP * ANKLE, pitches[i])


# Height of the ground under a foot, relative to where the body stands.
func _ground_under(foot: Vector3) -> float:
	if not foot_ik or not is_inside_tree():
		return 0.0
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.global_position.distance_squared_to(global_position) > IK_RANGE * IK_RANGE:
		return 0.0
	var at := global_transform * Vector3(foot.x, 0, foot.z)
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.45, at + Vector3.DOWN * 0.35, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return clampf(hit.position.y - global_position.y, -0.3, 0.4) if hit else 0.0


# Two-bone IK for a leg. `ankle` is in body space.
func _step(index: int, ankle: Vector3, pitch: float) -> void:
	var hips := _skeleton.get_bone_pose(Bone.HIPS)
	var target := hips.affine_inverse() * ankle
	var hip: Vector3 = RIG[_leg(index)][1]
	var bend := _solve(target - hip, THIGH, SHIN, hips.basis.inverse() * Vector3(0.1 * signf(hip.x), 0, -1))
	_turn(_leg(index), bend[0])
	_turn(_leg(index) + 1, bend[0].inverse() * bend[1])
	_turn(_leg(index) + 2, (hips.basis * bend[1]).inverse() * Basis(Vector3.RIGHT, pitch))


# Two-bone IK for an arm. `target` is in chest space.
func _reach(index: int, target: Vector3, elbow_side: Vector3) -> void:
	var bend := _solve(target - RIG[_arm(index)][1], UPPER_ARM, FOREARM, elbow_side)
	_turn(_arm(index), bend[0])
	_turn(_arm(index) + 1, bend[0].inverse() * bend[1])


# Law of cosines: the turns of the upper and lower bone that put the end of the chain on the target.
func _solve(line: Vector3, upper: float, lower: float, bend_side: Vector3) -> Array[Basis]:
	var distance := clampf(line.length(), absf(upper - lower) + 0.02, upper + lower - 0.002)
	line = line.normalized()
	var along := (upper * upper + distance * distance - lower * lower) / (2.0 * distance)
	var out := (bend_side - line * bend_side.dot(line)).normalized() * sqrt(maxf(0.0, upper * upper - along * along))
	var joint := line * along + out
	return [_hanging(joint), _hanging(line * distance - joint)]


# A turn that points a bone, which hangs down at rest, along the given direction.
func _hanging(down: Vector3) -> Basis:
	var y := -down.normalized()
	var x := (Vector3.RIGHT - y * y.x).normalized()
	return Basis(x, y, x.cross(y))


func _look(lean: float, delta: float) -> void:
	var goal := Vector2(sin(_time * 0.43) * 0.25 * (1.0 - _pace), 0.0)
	if watching.is_finite():
		var to := (_skeleton.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 1.62, 0))).affine_inverse() * watching
		var yaw := atan2(-to.x, -to.z)
		if absf(yaw) < 1.5:
			goal = Vector2(clampf(yaw, -1.1, 1.1), clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.5, 0.5))
	if _raise > 0.0:
		goal *= 1.0 - _raise
	_gaze = _gaze.lerp(goal, minf(delta * 5.0, 1.0))
	var tilt := Vector3(_gaze.y - lean * 0.9, _gaze.x, -0.06 * _raise)
	if _kind == "hollow":
		tilt += Vector3(0.05, 0, 0.25 + sin(_time * 7.0) * 0.03)
	_turn(Bone.HEAD, Basis.from_euler(tilt))


func _express(delta: float) -> void:
	_next_blink -= delta
	if _next_blink < -0.16:
		_next_blink = randf_range(1.5, 5.0)
	var goal := mood.duplicate()
	goal.merge(_feeling, true)
	if talking:
		goal["jaw"] = absf(sin(_time * 9.0) * sin(_time * 3.7)) * 0.65
		goal["smile"] = 0.15 + 0.15 * sin(_time * 1.3)
	if _next_blink < 0.0:
		goal["blink"] = sin(clampf(-_next_blink / 0.16, 0.0, 1.0) * PI)
	for i in Head.EXPRESSIONS.size():
		var name: String = Head.EXPRESSIONS[i]
		_face.set_blend_shape_value(i, lerpf(_face.get_blend_shape_value(i), goal.get(name, 0.0), minf(delta * (40.0 if name == "blink" else 14.0), 1.0)))
	_feeling = {}


func _holder(bone: int) -> BoneAttachment3D:
	var holder := BoneAttachment3D.new()
	_skeleton.add_child(holder)
	holder.bone_idx = bone
	return holder


# Joins torso, legs, and arms into one surface. Each point follows up to four bones, blended across the joints.
func _skinned_mesh(kind: String) -> ArrayMesh:
	var joined := []
	joined.resize(Mesh.ARRAY_MAX)
	for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
		joined[channel] = PackedVector3Array()
	for channel in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		joined[channel] = PackedVector2Array()
	joined[Mesh.ARRAY_TANGENT] = PackedFloat32Array()
	joined[Mesh.ARRAY_COLOR] = PackedColorArray()
	joined[Mesh.ARRAY_BONES] = PackedInt32Array()
	joined[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array()
	joined[Mesh.ARRAY_INDEX] = PackedInt32Array()
	var leg := _leg_arrays(kind)
	for part: Array in [[_torso_arrays(kind), Vector3(0, HIP, 0), _torso_weights], [leg, Vector3(-0.095, HIP, 0), _leg_weights.bind(Bone.THIGH_L)], [leg, Vector3(0.095, HIP, 0), _leg_weights.bind(Bone.THIGH_R)], [_arm_arrays(kind, -1.0), Vector3(-0.2, HIP + 0.47, 0), _arm_weights.bind(Bone.ARM_L)], [_arm_arrays(kind, 1.0), Vector3(0.2, HIP + 0.47, 0), _arm_weights.bind(Bone.ARM_R)]]:
		var arrays: Array = part[0]
		var base: int = joined[Mesh.ARRAY_VERTEX].size()
		for point: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			joined[Mesh.ARRAY_VERTEX].append(point + part[1])
			var weights: Dictionary = part[2].call(point)
			var total := 0.0
			for weight: float in weights.values():
				total += weight
			for i in 4:
				joined[Mesh.ARRAY_BONES].append(weights.keys()[i] if i < weights.size() else 0)
				joined[Mesh.ARRAY_WEIGHTS].append(weights.values()[i] / total if i < weights.size() else 0.0)
		for channel in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			joined[channel].append_array(arrays[channel])
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			joined[Mesh.ARRAY_INDEX].append(base + index)
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, joined)
	return made


func _torso_weights(at: Vector3) -> Dictionary:
	var chest := smoothstep(0.02, 0.2, at.y)
	# A coat's skirt swings with the thighs.
	var skirt := smoothstep(-0.03, -0.3, at.y) * 0.96
	var right := smoothstep(-0.1, 0.1, at.x)
	return {Bone.HIPS: (1.0 - chest) * (1.0 - skirt), Bone.CHEST: chest, Bone.THIGH_L: skirt * (1.0 - right), Bone.THIGH_R: skirt * right}


func _leg_weights(at: Vector3, thigh: int) -> Dictionary:
	var hips := smoothstep(-0.05, 0.06, at.y)
	var shin := smoothstep(-THIGH + 0.07, -THIGH - 0.07, at.y)
	var foot := smoothstep(-THIGH - SHIN + 0.045, -THIGH - SHIN - 0.005, at.y)
	return {Bone.HIPS: hips, thigh: (1.0 - hips) * (1.0 - shin), thigh + 1: shin * (1.0 - foot), thigh + 2: foot}


func _arm_weights(at: Vector3, arm: int) -> Dictionary:
	var chest := smoothstep(-0.05, 0.07, at.y) * 0.8
	var fore := smoothstep(-UPPER_ARM + 0.06, -UPPER_ARM - 0.06, at.y)
	return {Bone.CHEST: chest, arm: (1.0 - chest) * (1.0 - fore), arm + 1: fore}


func _torso_arrays(kind: String) -> Array:
	var s := Shape.new()
	s.paint(Color(0.9, 0.9, 0.9), 0.85, 0.0, 0.0, Shape.Dye.CLOTH)
	var chest := [[-0.1, 0.16, 0.115], [0.0, 0.17, 0.12], [0.1, 0.155, 0.11], [0.2, 0.162, 0.113, -0.004], [0.32, 0.188, 0.124, -0.006], [0.42, 0.202, 0.118, 0.0], [0.48, 0.19, 0.1, 0.006], [0.53, 0.135, 0.08, 0.01], [0.575, 0.075, 0.066, 0.008]]
	match kind:
		"coat", "umbrella", "ghost":
			s.loft([[-0.52, 0.235, 0.2], [-0.3, 0.215, 0.175], [-0.1, 0.19, 0.145], [0.06, 0.172, 0.13], [0.2, 0.178, 0.13, -0.004], [0.34, 0.2, 0.138, -0.006], [0.42, 0.21, 0.13], [0.485, 0.19, 0.106, 0.006], [0.54, 0.125, 0.085, 0.01]], Transform3D.IDENTITY, 20)
			s.paint(Color(0.6, 0.6, 0.6), 0.8, 0.0, 0.0, Shape.Dye.CLOTH)
			s.box(Vector3(0.36, 0.035, 0.28), Vector3(0, 0.06, 0), 0.012)
			for i in 4:
				s.ball(Vector3(0.011, 0.011, 0.006), Vector3(0.03, 0.12 + i * 0.075, -0.133 - 0.003 * i), 10)
			for side: float in [-1.0, 1.0]:
				s.box(Vector3(0.07, 0.15, 0.014), Vector3(side * 0.05, 0.43, -0.121), 0.006, Basis(Vector3.BACK, side * 0.42) * Basis(Vector3.RIGHT, 0.22))
				s.box(Vector3(0.1, 0.022, 0.018), Vector3(side * 0.115, -0.07, -0.135), 0.005)
			s.loft([[0.5, 0.098, 0.09, 0.012], [0.59, 0.088, 0.088, 0.018]], Transform3D.IDENTITY, 14)
		"soldier":
			s.loft(chest, Transform3D.IDENTITY, 18)
			s.paint(Color(0.55, 0.55, 0.55), 0.9, 0.0, 0.0, Shape.Dye.CLOTH)
			s.loft([[0.09, 0.172, 0.14, -0.004], [0.12, 0.19, 0.157, -0.004], [0.34, 0.2, 0.165, -0.004], [0.44, 0.17, 0.15, -0.002], [0.47, 0.14, 0.13]], Transform3D.IDENTITY, 20, 3.4)
			for side: float in [-1.0, 1.0]:
				s.box(Vector3(0.058, 0.05, 0.24), Vector3(side * 0.115, 0.505, 0.0), 0.018)
				s.box(Vector3(0.05, 0.11, 0.12), Vector3(side * 0.2, 0.15, 0.01), 0.014)
			s.paint(Color(0.38, 0.38, 0.38), 0.9, 0.0, 0.0, Shape.Dye.CLOTH)
			for i in 3:
				s.box(Vector3(0.082, 0.14, 0.05), Vector3(-0.092 + i * 0.092, 0.185, -0.18), 0.012)
				s.box(Vector3(0.084, 0.04, 0.054), Vector3(-0.092 + i * 0.092, 0.255, -0.181), 0.01)
			s.box(Vector3(0.13, 0.07, 0.035), Vector3(-0.05, 0.36, -0.172), 0.01)
			s.box(Vector3(0.3, 0.38, 0.13), Vector3(0, 0.3, 0.215), 0.035)
			s.box(Vector3(0.22, 0.16, 0.06), Vector3(0, 0.2, 0.3), 0.02)
			s.box(Vector3(0.37, 0.05, 0.27), Vector3(0, 0.0, 0), 0.015)
			s.box(Vector3(0.05, 0.16, 0.09), Vector3(0.195, -0.09, 0.0), 0.014)
			s.paint(Color("1d1f23"), 0.6, 0.2)
			s.pipe(Vector3(-0.13, 0.48, 0.24), Vector3(-0.17, 0.95, 0.27), 0.005, 0.003, 5)
			s.box(Vector3(0.05, 0.1, 0.035), Vector3(-0.13, 0.4, -0.172), 0.008)
			s.paint(Color.WHITE, 0.4, 0.0, 2.2, Shape.Dye.ACCENT)
			s.box(Vector3(0.05, 0.012, 0.006), Vector3(0.09, 0.385, -0.17), 0.002)
			s.box(Vector3(0.008, 0.16, 0.006), Vector3(0.1, 0.34, 0.282), 0.002)
		"hollow":
			s.loft([[-0.12, 0.165, 0.12], [0.0, 0.158, 0.11], [0.12, 0.135, 0.092], [0.22, 0.15, 0.1], [0.34, 0.175, 0.115], [0.42, 0.19, 0.112], [0.48, 0.17, 0.092, 0.006], [0.53, 0.105, 0.07, 0.01], [0.58, 0.06, 0.055, 0.008]], Transform3D.IDENTITY, 18)
			s.paint(Color(0.9, 0.9, 0.9), 0.6, 0.0, 0.0, Shape.Dye.SKIN)
			s.loft([[0.1, 0.1, 0.05, -0.06], [0.2, 0.11, 0.055, -0.065], [0.3, 0.1, 0.046, -0.072]], Transform3D.IDENTITY, 14)
			for i in 4:
				s.box(Vector3(0.17, 0.011, 0.02), Vector3(0, 0.19 + i * 0.045, -0.118), 0.005)
			s.paint(Color("2a2d31"), 0.35, 0.8)
			for i in 8:
				s.box(Vector3(0.055, 0.035, 0.05), Vector3(0, 0.02 + i * 0.066, 0.098 + 0.012 * sin(i * 0.5)), 0.01)
			s.pipe(Vector3(0.06, 0.5, 0.08), Vector3(0.13, 0.2, 0.11), 0.012, 0.012, 6)
			s.pipe(Vector3(-0.05, 0.5, 0.08), Vector3(-0.12, 0.26, 0.1), 0.01, 0.01, 6)
			s.paint(Color.WHITE, 0.4, 0.0, 2.6, Shape.Dye.ACCENT)
			for i in 7:
				s.box(Vector3(0.02, 0.01, 0.012), Vector3(0, 0.053 + i * 0.066, 0.126), 0.003)
			s.ball(Vector3(0.022, 0.03, 0.012), Vector3(0.05, 0.34, -0.126), 10)
		_:
			s.loft([[-0.14, 0.185, 0.14], [-0.1, 0.19, 0.146], [0.02, 0.182, 0.138], [0.15, 0.18, 0.132], [0.32, 0.198, 0.138, -0.004], [0.42, 0.208, 0.13], [0.485, 0.188, 0.106, 0.006], [0.54, 0.122, 0.084, 0.01], [0.575, 0.083, 0.076, 0.012], [0.61, 0.076, 0.073, 0.016]], Transform3D.IDENTITY, 18)
			s.paint(Color(0.55, 0.55, 0.55), 0.85, 0.0, 0.0, Shape.Dye.CLOTH)
			s.loft([[-0.16, 0.18, 0.136], [-0.1, 0.194, 0.15]], Transform3D.IDENTITY, 18)
			s.box(Vector3(0.014, 0.44, 0.01), Vector3(0, 0.13, -0.141), 0.003)
			for side: float in [-1.0, 1.0]:
				s.box(Vector3(0.085, 0.1, 0.014), Vector3(side * 0.1, -0.01, -0.13), 0.006, Basis(Vector3.UP, side * -0.3))
			s.box(Vector3(0.05, 0.5, 0.012), Vector3(0.0, 0.21, -0.139), 0.004, Basis(Vector3.BACK, 0.62))
			s.box(Vector3(0.24, 0.17, 0.09), Vector3(0.17, -0.03, 0.1), 0.025, Basis(Vector3.UP, 0.7))
			if kind == "hood":
				s.loft([[0.46, 0.15, 0.1, 0.03], [0.55, 0.115, 0.1, 0.03]], Transform3D.IDENTITY, 16)
	return s.arrays()


func _headwear(kind: String) -> ArrayMesh:
	var s := Shape.new()
	if kind in ["hollow", "ghost"]:
		s.paint(Color.WHITE, 0.3, 0.0, 3.0, Shape.Dye.ACCENT)
		for side: float in [-1.0, 1.0]:
			s.ball(Vector3(0.006, 0.006, 0.003), Vector3(side * 0.031, 0.1485, -0.0855), 8)
	match kind:
		"soldier":
			_helmet(s)
		"hollow":
			s.paint(Color("2a2d31"), 0.35, 0.8)
			s.loft([[0.1, 0.05, 0.05, 0.05, 0.03], [0.2, 0.05, 0.065, 0.035, 0.034], [0.262, 0.03, 0.045, 0.02, 0.025]], Transform3D.IDENTITY, 12)
			s.box(Vector3(0.06, 0.025, 0.03), Vector3(0, 0.06, -0.08), 0.008)
			s.paint(Color.WHITE, 0.3, 0.0, 2.6, Shape.Dye.ACCENT)
			s.box(Vector3(0.006, 0.05, 0.012), Vector3(0.081, 0.19, 0.03), 0.002)
		"hood":
			s.paint(Color(0.8, 0.8, 0.8), 0.9, 0.0, 0.0, Shape.Dye.CLOTH)
			s.loft([[-0.05, 0.11, 0.1, 0.035], [0.04, 0.092, 0.092, 0.04], [0.12, 0.096, 0.1, 0.028], [0.2, 0.098, 0.116, 0.012], [0.255, 0.082, 0.1, 0.014], [0.29, 0.045, 0.06, 0.02], [0.3, 0.01, 0.015, 0.02]], Transform3D.IDENTITY, 18)
			s.paint(Color("202328"), 0.8)
			s.loft([[0.03, 0.05, 0.05, -0.045], [0.07, 0.066, 0.075, -0.03], [0.118, 0.07, 0.088, -0.016]], Transform3D.IDENTITY, 16)
		"jacket":
			s.paint(Color("3a3f4a"), 0.95, 0.0, 0.0, Shape.Dye.FABRIC)
			s.loft([[0.178, 0.081, 0.104, 0.006], [0.2, 0.083, 0.106, 0.008], [0.235, 0.078, 0.099, 0.01], [0.262, 0.062, 0.078, 0.012], [0.28, 0.036, 0.046, 0.012], [0.287, 0.01, 0.014, 0.012]], Transform3D.IDENTITY, 28)
			s.loft([[0.172, 0.083, 0.106, 0.006], [0.178, 0.087, 0.11, 0.006], [0.19, 0.088, 0.111, 0.006], [0.202, 0.087, 0.11, 0.007], [0.208, 0.082, 0.104, 0.007]], Transform3D.IDENTITY, 28)
		_:
			var long := kind == "long"
			s.paint(Color("2b201a") if not kind == "ghost" else Color("dfe6f5"), 0.5, 0.0, 0.0, Shape.Dye.HAIR)
			# The hairline is higher in front than behind, so the cap leans back.
			s.loft([[-0.03, 0.084, 0.088], [-0.01, 0.0865, 0.1], [0.02, 0.085, 0.105], [0.05, 0.074, 0.092], [0.075, 0.05, 0.064], [0.088, 0.016, 0.022]], Transform3D(Basis(Vector3.RIGHT, 0.32), Vector3(0, 0.196, 0.012)), 28)
			if long:
				s.loft([[-0.16, 0.078, 0.022, 0.082], [-0.12, 0.088, 0.032, 0.076], [-0.02, 0.09, 0.045, 0.062], [0.08, 0.089, 0.062, 0.044], [0.16, 0.086, 0.07, 0.034], [0.22, 0.07, 0.06, 0.03]], Transform3D.IDENTITY, 28)
			else:
				s.loft([[0.075, 0.05, 0.03, 0.062], [0.1, 0.066, 0.045, 0.053], [0.14, 0.077, 0.058, 0.045], [0.19, 0.081, 0.068, 0.038], [0.23, 0.066, 0.06, 0.03]], Transform3D.IDENTITY, 28)
	if not kind in ["soldier", "hollow", "ghost"]:
		s.paint(Color.WHITE, 0.3, 0.0, 2.2, Shape.Dye.ACCENT)
		s.box(Vector3(0.005, 0.026, 0.007), Vector3(0.069, 0.112, -0.03), 0.002)
	return s.mesh()


func _helmet(s: Shape) -> void:
	s.paint(Color(0.62, 0.62, 0.62), 0.6, 0.1, 0.0, Shape.Dye.CLOTH)
	s.loft([[0.13, 0.102, 0.112, 0.022], [0.17, 0.104, 0.124, 0.01], [0.22, 0.1, 0.122, 0.008], [0.262, 0.08, 0.1, 0.01], [0.288, 0.048, 0.062, 0.012], [0.3, 0.012, 0.016, 0.012]], Transform3D.IDENTITY, 28)
	s.paint(Color("24272c"), 0.55, 0.3)
	s.box(Vector3(0.045, 0.045, 0.03), Vector3(0, 0.235, -0.112), 0.008)
	for side: float in [-1.0, 1.0]:
		s.box(Vector3(0.016, 0.024, 0.13), Vector3(side * 0.104, 0.19, 0.01), 0.005)
		s.ball(Vector3(0.022, 0.04, 0.034), Vector3(side * 0.09, 0.125, 0.012), 10)
		s.pipe(Vector3(side * 0.03, 0.082, -0.1), Vector3(side * 0.062, 0.066, -0.128), 0.021, 0.024, 10)
	s.loft([[-0.06, 0.07, 0.07, 0.01], [0.0, 0.06, 0.062, 0.008], [0.06, 0.06, 0.064, 0.004]], Transform3D.IDENTITY, 16)
	s.loft([[0.03, 0.045, 0.045, -0.055], [0.06, 0.064, 0.07, -0.04], [0.12, 0.072, 0.088, -0.02], [0.172, 0.08, 0.1, -0.006]], Transform3D.IDENTITY, 16)
	s.box(Vector3(0.15, 0.05, 0.04), Vector3(0, 0.15, -0.094), 0.014)
	s.paint(Color.WHITE, 0.2, 0.0, 1.9, Shape.Dye.ACCENT)
	s.box(Vector3(0.118, 0.014, 0.008), Vector3(0, 0.152, -0.115), 0.003)


func _leg_arrays(kind: String) -> Array:
	var s := Shape.new()
	_trousers(s, kind)
	var w: float = {"hollow": 0.86, "coat": 0.88, "umbrella": 0.88, "ghost": 0.88}.get(kind, 1.0)
	s.loft([[-0.82, 0.05 * w, 0.056 * w, 0.008], [-0.78, 0.054 * w, 0.06 * w, 0.01], [-0.7, 0.056 * w, 0.063 * w, 0.014], [-0.6, 0.061 * w, 0.07 * w, 0.016], [-0.52, 0.06 * w, 0.066 * w, 0.008], [-0.47, 0.059 * w, 0.064 * w, 0.0], [-0.43, 0.06 * w, 0.066 * w, -0.004], [-0.39, 0.061 * w, 0.067 * w, -0.003], [-0.34, 0.065 * w, 0.07 * w], [-0.24, 0.074 * w, 0.081 * w], [-0.12, 0.085 * w, 0.094 * w], [-0.03, 0.09 * w, 0.102 * w], [0.05, 0.08, 0.092]], Transform3D.IDENTITY, 18)
	if kind == "soldier":
		s.paint(Color(0.4, 0.4, 0.4), 0.9, 0.0, 0.0, Shape.Dye.CLOTH)
		s.box(Vector3(0.05, 0.13, 0.1), Vector3(0.0, -0.17, -0.075), 0.014)
		s.paint(Color("25282d"), 0.6)
		s.ball(Vector3(0.058, 0.07, 0.036), Vector3(0, -THIGH, -0.05), 12)
	var bare := kind == "hollow"
	s.paint(Color(0.85, 0.85, 0.85) if bare else Color("1f1d1e"), 0.5, 0.0, 0.0, Shape.Dye.SKIN if bare else Shape.Dye.NONE)
	if bare:
		s.loft([[-0.87, 0.036, 0.045, 0.0], [-0.81, 0.036, 0.042, 0.006], [-0.77, 0.04, 0.046, 0.008]], Transform3D.IDENTITY, 14)
	else:
		s.loft([[-0.86, 0.05, 0.066, -0.004], [-0.8, 0.055, 0.066, 0.002], [-0.7, 0.062, 0.07, 0.012], [-0.69, 0.056, 0.062, 0.012]], Transform3D.IDENTITY, 16)
	s.loft([[-0.895, 0.046, 0.128, -0.05], [-0.865, 0.05, 0.13, -0.05], [-0.84, 0.045, 0.106, -0.034], [-0.81, 0.036, 0.06, -0.004]], Transform3D.IDENTITY, 18, 2.6)
	s.paint(Color("0e0e0f"), 0.9)
	s.loft([[-0.9, 0.05, 0.135, -0.05], [-0.882, 0.05, 0.135, -0.05]], Transform3D.IDENTITY, 18, 2.6)
	return s.arrays()


func _trousers(s: Shape, kind: String) -> void:
	if kind in ["soldier", "ghost"]:
		s.paint(Color(0.75, 0.75, 0.75), 0.9, 0.0, 0.0, Shape.Dye.CLOTH)
	else:
		s.paint(Color("2b2d33") if kind != "jacket" else Color("343a4a"), 0.9)


func _arm_arrays(kind: String, side: float) -> Array:
	var s := Shape.new()
	var bare := kind == "hollow"
	var w := 0.8 if bare else (1.12 if kind in ["coat", "umbrella", "jacket", "hood"] else 1.0)
	s.paint(Color(0.86, 0.86, 0.86), 0.85, 0.0, 0.0, Shape.Dye.CLOTH)
	var sleeve := [[-0.34, 0.046 * w, 0.05 * w], [-0.3, 0.047 * w, 0.051 * w, 0.002], [-0.26, 0.047 * w, 0.051 * w, 0.002], [-0.2, 0.05 * w, 0.055 * w], [-0.12, 0.055 * w, 0.061 * w], [-0.05, 0.059 * w, 0.067 * w], [-0.01, 0.061 * w, 0.069 * w, 0.0, side * -0.004], [0.025, 0.058, 0.066, 0.002, side * -0.018], [0.048, 0.046, 0.054, 0.003, side * -0.036], [0.06, 0.02, 0.026, 0.004, side * -0.052]]
	if not bare:
		sleeve = [[-0.5, 0.033 * w, 0.036 * w], [-0.46, 0.037 * w, 0.04 * w], [-0.4, 0.043 * w, 0.047 * w]] + sleeve
	s.loft(sleeve, Transform3D.IDENTITY, 16)
	if kind == "soldier":
		s.paint(Color(0.45, 0.45, 0.45), 0.7, 0.0, 0.0, Shape.Dye.CLOTH)
		s.loft([[-0.14, 0.062, 0.067], [-0.06, 0.068, 0.075], [0.01, 0.066, 0.074, 0.0, side * -0.008], [0.045, 0.054, 0.062, 0.0, side * -0.026], [0.066, 0.026, 0.032, 0.0, side * -0.042]], Transform3D.IDENTITY, 16)
		s.paint(Color.WHITE, 0.4, 0.0, 1.2, Shape.Dye.ACCENT)
		s.loft([[-0.165, 0.0545, 0.0595], [-0.152, 0.055, 0.06]], Transform3D.IDENTITY, 16)
	if kind == "soldier":
		s.paint(Color("2a2d31"), 0.75)
	else:
		s.paint(Color(0.96, 0.9, 0.88), 0.5, 0.0, 0.0, Shape.Dye.SKIN)
	if bare:
		s.loft([[-0.5, 0.024, 0.029], [-0.42, 0.031, 0.036], [-0.33, 0.037, 0.041], [-0.25, 0.038, 0.042]], Transform3D.IDENTITY, 14)
	s.loft([[-0.585, 0.013, 0.034, -0.004], [-0.56, 0.0175, 0.042, -0.002], [-0.52, 0.019, 0.037], [-0.485, 0.022, 0.027]], Transform3D.IDENTITY, 12)
	for i in 4:
		var z := -0.033 + i * 0.021
		var fist := kind in ["soldier", "umbrella"]
		var curl := Vector3(side * (-0.024 if fist else -0.012), -0.598, z)
		s.pipe(Vector3(0, -0.57, z), curl, 0.0098, 0.0092, 7)
		var tip := Vector3(side * -0.034, 0.016, 0.0) if fist else Vector3(side * -0.014, -0.032 - (0.028 if bare else 0.0) + absf(i - 1.4) * 0.006, -0.002)
		s.pipe(curl, curl + tip, 0.0092, 0.0072, 7)
	s.pipe(Vector3(side * -0.006, -0.52, -0.03), Vector3(side * -0.02, -0.565, -0.056), 0.011, 0.0085, 7)
	return s.arrays()


func _umbrella_mesh() -> ArrayMesh:
	var s := Shape.new()
	s.paint(Color.WHITE, 0.3, 0.0, 1.5, Shape.Dye.ACCENT)
	s.pipe(Vector3(0, -0.06, 0), Vector3(0, 0.66, 0), 0.008)
	s.paint(Color("23262d"), 0.35)
	s.loft([[0.5, 0.56, 0.56], [0.52, 0.55, 0.55], [0.6, 0.42, 0.42], [0.66, 0.22, 0.22], [0.685, 0.02, 0.02]], Transform3D.IDENTITY, 8)
	return s.mesh()
