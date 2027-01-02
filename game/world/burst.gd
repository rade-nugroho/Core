extends MeshInstance3D

# A muzzle flash that lasts two or three frames.
const TIME := 0.045

static var _look: StandardMaterial3D

var _left := 0.0


func _ready() -> void:
	if _look == null:
		var fade := Gradient.new()
		fade.colors = PackedColorArray([Color(1, 0.95, 0.8, 1), Color(1, 0.62, 0.2, 0.55), Color(1, 0.35, 0.05, 0)])
		fade.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
		var glow := GradientTexture2D.new()
		glow.gradient = fade
		glow.fill = GradientTexture2D.FILL_RADIAL
		glow.fill_from = Vector2(0.5, 0.5)
		glow.fill_to = Vector2(1.0, 0.5)
		_look = StandardMaterial3D.new()
		_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_look.billboard_keep_scale = true
		_look.albedo_texture = glow
		_look.albedo_color = Color(2.5, 2.2, 1.8)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.34, 0.34)
	quad.material = _look
	mesh = quad
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func show_once(size := 1.0) -> void:
	_left = TIME
	scale = Vector3.ONE * size * randf_range(0.7, 1.2)
	visible = true


func _process(delta: float) -> void:
	_left -= delta
	visible = _left > 0.0
