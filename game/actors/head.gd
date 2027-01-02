extends RefCounted

# One face shared by everyone, sculpted in code. Each expression is a blend shape of the same mesh.
const Shape := preload("res://world/shape.gd")
const EXPRESSIONS := ["blink", "jaw", "smile", "frown"]
const SIDES := 44
# Height, half width, half depth, and center of the skull, from the chin up.
const SKULL := [[0.030, 0.012, 0.016, -0.046], [0.036, 0.030, 0.036, -0.040], [0.048, 0.043, 0.056, -0.028], [0.066, 0.052, 0.071, -0.016], [0.09, 0.060, 0.083, -0.007], [0.12, 0.067, 0.090, -0.001], [0.15, 0.0715, 0.094, 0.003], [0.185, 0.0735, 0.096, 0.006], [0.215, 0.070, 0.091, 0.008], [0.24, 0.058, 0.076, 0.009], [0.256, 0.038, 0.051, 0.010], [0.264, 0.010, 0.014, 0.010]]
const LEVELS := [0.030, 0.034, 0.040, 0.047, 0.054, 0.061, 0.067, 0.071, 0.0745, 0.077, 0.079, 0.081, 0.0835, 0.087, 0.091, 0.096, 0.101, 0.106, 0.111, 0.117, 0.124, 0.131, 0.137, 0.143, 0.149, 0.155, 0.161, 0.167, 0.173, 0.18, 0.19, 0.202, 0.215, 0.228, 0.24, 0.25, 0.258, 0.264]

static var _mesh: ArrayMesh


static func mesh() -> ArrayMesh:
	if _mesh == null:
		_mesh = ArrayMesh.new()
		for name: String in EXPRESSIONS:
			_mesh.add_blend_shape(name)
		_mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
		var shapes: Array[Array] = []
		for name: String in EXPRESSIONS:
			var made := _sculpt({name: 1.0})
			var shape := []
			shape.resize(Mesh.ARRAY_MAX)
			for kind in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT]:
				shape[kind] = made[kind]
			shapes.append(shape)
		_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _sculpt({}), shapes)
	return _mesh


static func _sculpt(face: Dictionary) -> Array:
	var s := Shape.new()
	var rows: Array[PackedVector3Array] = []
	var colors := PackedColorArray()
	for level: float in LEVELS:
		var ring := _ring(level)
		var row := PackedVector3Array()
		for i in SIDES:
			# Columns crowd toward the front, where the detail is.
			var turn := TAU * (i + 0.5) / SIDES
			var angle := turn + 0.55 * cos(turn)
			var rest := Vector3(cos(angle) * ring[0], level, ring[2] + sin(angle) * ring[1])
			row.append(_shape(rest, face))
			colors.append(_color(rest))
		rows.append(row)
	s.paint(Color.WHITE, 0.52, 0.0, 0.0, Shape.Dye.SKIN)
	s.sheet(rows, colors)
	s.loft([[-0.07, 0.06, 0.062, 0.014], [0.0, 0.052, 0.055, 0.012], [0.05, 0.05, 0.056, 0.006], [0.08, 0.046, 0.05, 0.006]], Transform3D.IDENTITY, 16)
	for side: float in [-1.0, 1.0]:
		s.paint(Color(0.95, 0.9, 0.9), 0.5, 0.0, 0.0, Shape.Dye.SKIN)
		s.ball(Vector3(0.0085, 0.028, 0.017), Vector3(side * 0.0735, 0.137, 0.008), 10)
		var eye := Vector3(side * 0.031, 0.1485, -0.0705)
		s.paint(Color("d8d4cf"), 0.12)
		s.ball(Vector3.ONE * 0.0125, eye, 14)
		s.paint(Color("2c1c12"), 0.08)
		s.ball(Vector3(0.0056, 0.0056, 0.0025), eye + Vector3(0, 0, -0.0112), 12)
		# Lids are caps over the eyeball. They roll down and up to close.
		s.paint(Color(0.86, 0.76, 0.74), 0.5, 0.0, 0.0, Shape.Dye.SKIN)
		var shut: float = face.get("blink", 0.0)
		for top: bool in [true, false]:
			var open_angle: float = (0.36 if top else -0.42) - (0.16 * face.get("frown", 0.0) if top else 0.0) + (0.0 if top else 0.12 * face.get("smile", 0.0))
			_lid(s, eye, top, lerpf(open_angle, -0.16, shut))
	return s.arrays()


static func _lid(s: Shape, eye: Vector3, top: bool, edge: float) -> void:
	var rows: Array[PackedVector3Array] = []
	var far := PI / 2.0 + 0.5 if top else -PI / 2.0 - 0.5
	for r in 5:
		var tilt := lerpf(edge, far, r / 4.0) if top else lerpf(far, edge, r / 4.0)
		var row := PackedVector3Array()
		for i in 12:
			var around := TAU * (i + 0.5) / 12.0
			var reach := 0.0139 if sin(around) < 0.0 else 0.0125
			row.append(eye + Basis(Vector3.RIGHT, tilt) * Vector3(cos(around) * 0.0139, 0.0, sin(around) * reach))
		rows.append(row)
	s.sheet(rows)


static func _ring(level: float) -> Vector3:
	for i in range(1, SKULL.size()):
		if level <= SKULL[i][0]:
			var t: float = (level - SKULL[i - 1][0]) / (SKULL[i][0] - SKULL[i - 1][0])
			t = smoothstep(0.0, 1.0, t) * 0.3 + t * 0.7
			return Vector3(lerpf(SKULL[i - 1][1], SKULL[i][1], t), lerpf(SKULL[i - 1][2], SKULL[i][2], t), lerpf(SKULL[i - 1][3], SKULL[i][3], t))
	return Vector3(SKULL[-1][1], SKULL[-1][2], SKULL[-1][3])


static func _hill(at: Vector3, x: float, y: float, wide: float, high: float) -> float:
	return exp(-pow((absf(at.x) - x) / wide, 2.0) - pow((at.y - y) / high, 2.0))


# Moves one point of the skull into a face. Negative z is forward.
static func _shape(at: Vector3, face: Dictionary) -> Vector3:
	var front := smoothstep(0.02, -0.05, at.z)
	if front <= 0.0:
		return at
	var jaw: float = face.get("jaw", 0.0)
	var smile: float = face.get("smile", 0.0)
	var frown: float = face.get("frown", 0.0)
	var out := 0.0
	out += 0.026 * _hill(at, 0.0, 0.109, 0.0095, 0.011) + 0.013 * _hill(at, 0.0, 0.13, 0.0075, 0.02) + 0.006 * _hill(at, 0.011, 0.106, 0.006, 0.006)
	out -= 0.0165 * _hill(at, 0.031, 0.149, 0.017, 0.0135)
	out += (0.006 + 0.003 * frown) * _hill(at, 0.026, 0.171, 0.026, 0.0075)
	out += (0.005 + 0.006 * smile) * _hill(at, 0.045, 0.118, 0.02, 0.016)
	out += 0.0065 * _hill(at, 0.0, 0.0855, 0.019, 0.0042) + 0.0075 * _hill(at, 0.0, 0.0725, 0.017, 0.0045)
	out -= 0.0055 * _hill(at, 0.0, 0.079, 0.024, 0.0022)
	out += 0.006 * _hill(at, 0.0, 0.05, 0.016, 0.01) - 0.003 * _hill(at, 0.0, 0.062, 0.02, 0.006)
	out -= 0.02 * jaw * _hill(at, 0.0, 0.079, 0.019, 0.003)
	var moved := at + Vector3(0, 0, -out * front)
	moved.y -= jaw * 0.024 * smoothstep(0.0815, 0.074, at.y) * front
	moved.z += jaw * 0.006 * smoothstep(0.0815, 0.05, at.y) * front
	var corner := _hill(at, 0.024, 0.079, 0.013, 0.011) * front
	moved.y += corner * (0.0085 * smile - 0.006 * frown)
	moved.x += signf(at.x) * corner * 0.005 * smile
	moved.y += front * smile * 0.004 * _hill(at, 0.042, 0.112, 0.02, 0.014)
	var inner := _hill(at, 0.016, 0.172, 0.014, 0.011) * front
	moved.y -= inner * 0.0085 * frown
	moved.x -= signf(at.x) * inner * 0.003 * frown
	moved.y += jaw * 0.004 * _hill(at, 0.028, 0.172, 0.024, 0.01) * front
	return moved


static func _color(at: Vector3) -> Color:
	var tone := Color.WHITE
	if at.z > -0.03:
		return tone
	tone = tone.lerp(Color(1.0, 0.74, 0.7), 0.35 * _hill(at, 0.043, 0.113, 0.02, 0.016) + 0.3 * _hill(at, 0.0, 0.108, 0.012, 0.01))
	var lips := maxf(_hill(at, 0.0, 0.085, 0.02, 0.0042), _hill(at, 0.0, 0.0735, 0.018, 0.005))
	tone = tone.lerp(Color(0.86, 0.5, 0.48), clampf(lips * 1.1, 0.0, 0.85))
	tone = tone.lerp(Color(0.14, 0.04, 0.05), clampf(_hill(at, 0.0, 0.079, 0.019, 0.0019) * 1.5, 0.0, 1.0))
	tone = tone.lerp(Color(0.66, 0.5, 0.48), 0.6 * _hill(at, 0.031, 0.149, 0.016, 0.012))
	var brow := _hill(at, 0.031, 0.1735, 0.0175, 0.0042)
	return tone.lerp(Color(0.28, 0.2, 0.17), clampf(brow * 1.5 - 0.15, 0.0, 0.9))
