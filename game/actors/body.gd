extends Node3D

# A human figure built from primitives and posed by code.
var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _armed := false
var _stride := 0.0
var _ghost := false


func build(cloth: Color, accent: Color, armed := false, ghost := false) -> void:
	_armed = armed
	_ghost = ghost
	var suit := _material(cloth, 0.85)
	var dark := _material(cloth.darkened(0.45), 0.7)
	var skin := _material(Color("8d6a55") if not ghost else accent, 0.7)
	var glow := _material(accent, 0.4)
	glow.emission_enabled = true
	glow.emission = accent
	glow.emission_energy_multiplier = 2.5
	_part(self, _tube(0.19, 0.66), Vector3(0, 1.17, 0), suit, Vector3(1.12, 1, 0.78))
	_part(self, _tube(0.17, 0.42), Vector3(0, 0.86, 0), suit, Vector3(1.12, 1, 0.86))
	_part(self, _ball(0.2), Vector3(0, 1.36, 0), suit, Vector3(1.25, 0.55, 0.75))
	_part(self, _tube(0.055, 0.2), Vector3(0, 1.48, 0), skin)
	_part(self, _ball(0.108), Vector3(0, 1.63, -0.01), skin, Vector3(0.92, 1.12, 1.0))
	_part(self, _ball(0.118), Vector3(0, 1.665, 0.018), dark, Vector3(0.96, 1.0, 1.02))
	if armed:
		_part(self, _box(0.4, 0.34, 0.3), Vector3(0, 1.2, 0), dark)
		_part(self, _box(0.3, 0.12, 0.08), Vector3(0, 1.02, -0.17), dark)
		_part(self, _ball(0.14), Vector3(0, 1.675, 0.01), dark, Vector3(0.96, 0.92, 1.08))
		_part(self, _box(0.17, 0.035, 0.03), Vector3(0, 1.635, -0.125), glow)
		_part(self, _box(0.1, 0.03, 0.01), Vector3(0.11, 1.33, -0.155), glow)
	else:
		_part(self, _box(0.012, 0.05, 0.02), Vector3(0.1, 1.6, 0.0), glow)
	if ghost:
		for side in [-1.0, 1.0]:
			_part(self, _ball(0.016), Vector3(side * 0.04, 1.645, -0.108), glow)
	for side in [-1.0, 1.0]:
		var leg := _joint(Vector3(side * 0.1, 0.82, 0))
		_part(leg, _tube(0.088, 0.46), Vector3(0, -0.18, 0), suit)
		_part(leg, _tube(0.066, 0.46), Vector3(0, -0.52, 0), suit)
		_part(leg, _box(0.1, 0.09, 0.25), Vector3(0, -0.775, -0.045), dark)
		_legs.append(leg)
		var arm := _joint(Vector3(side * 0.255, 1.39, 0))
		_part(arm, _tube(0.06, 0.36), Vector3(0, -0.13, 0), suit)
		_part(arm, _tube(0.048, 0.34), Vector3(0, -0.4, 0), suit)
		_part(arm, _ball(0.045), Vector3(0, -0.6, 0), skin, Vector3(0.8, 1.25, 1.0))
		_arms.append(arm)
	if armed:
		_arms[0].rotation = Vector3(1.25, -0.35, 0)
		_arms[1].rotation = Vector3(1.05, 0.15, 0)
		var gun := _joint(Vector3(0.08, 1.24, -0.42))
		_part(gun, _box(0.06, 0.11, 0.55), Vector3.ZERO, dark)
		_part(gun, _box(0.03, 0.03, 0.35), Vector3(0, 0.02, -0.42), dark)
		_part(gun, _box(0.05, 0.2, 0.07), Vector3(0, -0.14, -0.06), dark)


func animate(speed: float, delta: float, lunging := false) -> void:
	_stride += speed * delta * 2.4
	var swing := sin(_stride) * clampf(speed / 4.0, 0.0, 1.0) * 0.7
	_legs[0].rotation.x = swing
	_legs[1].rotation.x = -swing
	if lunging:
		_arms[0].rotation.x = 1.3 + sin(_stride * 1.7) * 0.25
		_arms[1].rotation.x = 1.1 - sin(_stride * 1.3) * 0.25
	elif not _armed:
		_arms[0].rotation.x = -swing * 0.8
		_arms[1].rotation.x = swing * 0.8
	position.y = absf(sin(_stride)) * 0.04 * clampf(speed / 4.0, 0.0, 1.0)


func fall() -> void:
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "rotation:x", PI / 2.0 * (1.0 if randf() > 0.5 else -1.0), 0.55).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(self, "position:y", 0.18, 0.55).set_ease(Tween.EASE_IN)


func cower() -> void:
	for arm in _arms:
		arm.rotation.x = 2.6
	rotation.x = -0.25
	position.y = -0.3
	for leg in _legs:
		leg.rotation.x = 0.7


func _joint(at: Vector3) -> Node3D:
	var joint := Node3D.new()
	joint.position = at
	add_child(joint)
	return joint


func _part(parent: Node3D, mesh: Mesh, at: Vector3, material: Material, stretch := Vector3.ONE) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.scale = stretch
	if _ghost:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)


func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _box(x: float, y: float, z: float) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(x, y, z)
	return mesh


func _ball(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.1
	mesh.radial_segments = 16
	mesh.rings = 8
	return mesh


func _tube(radius: float, height: float) -> CapsuleMesh:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 4
	return mesh
