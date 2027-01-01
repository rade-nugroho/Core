extends StaticBody3D

# Something the player uses by looking at it and holding E.
signal used

var label := ""
var action := ""
var hold_time := 1.0


func setup(title: String, what: String, seconds: float, color: Color, visible_model: bool) -> void:
	label = title
	action = what
	hold_time = seconds
	collision_layer = 8
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 1.9, 1.0)
	shape.shape = box
	shape.position.y = 0.95
	add_child(shape)
	if not visible_model:
		return
	var shell := StandardMaterial3D.new()
	shell.albedo_color = Color("2b3038")
	shell.metallic = 0.5
	shell.roughness = 0.5
	_box(Vector3(0.8, 1.25, 0.5), Vector3(0, 0.62, 0), shell)
	var screen := StandardMaterial3D.new()
	screen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	screen.albedo_color = color * 1.5
	_box(Vector3(0.62, 0.34, 0.04), Vector3(0, 1.02, 0.26), screen)
	_box(Vector3(0.62, 0.34, 0.04), Vector3(0, 1.02, -0.26), screen)


func use() -> void:
	used.emit()


func _box(size: Vector3, at: Vector3, material: Material) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.material_override = material
	part.position = at
	add_child(part)
