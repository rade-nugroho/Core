extends RefCounted

# The rifle that both sides carry. The barrel points along -Z and the origin is the receiver.
const Shape := preload("res://world/shape.gd")
const SIGHT := Vector3(0, 0.087, 0.02)
const GRIP := Vector3(0, -0.075, 0.12)
const GUARD := Vector3(0, -0.02, -0.28)
const MUZZLE := Vector3(0, 0.012, -0.68)

static var _mesh: ArrayMesh


static func mesh() -> ArrayMesh:
	if _mesh == null:
		_mesh = _build()
	return _mesh


static func _build() -> ArrayMesh:
	var s := Shape.new()
	var steel := Color("5b616b")
	var black := Color("2c2f35")
	var tan := Color("3c3f45")
	s.paint(steel, 0.4, 0.7)
	s.box(Vector3(0.044, 0.05, 0.3), Vector3(0, 0.014, 0), 0.008)
	s.box(Vector3(0.038, 0.044, 0.21), Vector3(0, -0.026, 0.035), 0.007)
	s.pipe(Vector3(0, 0.012, -0.4), Vector3(0, 0.012, -0.6), 0.0085)
	s.pipe(Vector3(0, 0.012, -0.595), MUZZLE, 0.0145, 0.0145, 10)
	s.pipe(Vector3(0, -0.004, 0.14), Vector3(0, -0.004, 0.27), 0.014)
	s.box(Vector3(0.05, 0.012, 0.03), Vector3(0, 0.03, 0.15), 0.004)
	for i in 23:
		s.box(Vector3(0.021, 0.008, 0.012), Vector3(0, 0.044, -0.4 + i * 0.022), 0.002)
	s.paint(tan, 0.65, 0.15)
	s.box(Vector3(0.05, 0.056, 0.27), Vector3(0, 0.01, -0.285), 0.014)
	s.box(Vector3(0.034, 0.105, 0.15), Vector3(0, -0.022, 0.3), 0.012)
	s.box(Vector3(0.03, 0.026, 0.13), Vector3(0, 0.026, 0.25), 0.009)
	s.paint(black, 0.85)
	s.box(Vector3(0.037, 0.115, 0.018), Vector3(0, -0.022, 0.38), 0.007)
	s.box(Vector3(0.031, 0.1, 0.044), GRIP + Vector3(0, -0.012, 0.004), 0.011, Basis(Vector3.RIGHT, -0.32))
	s.box(Vector3(0.026, 0.1, 0.062), Vector3(0, -0.085, -0.045), 0.006, Basis(Vector3.RIGHT, 0.1))
	s.box(Vector3(0.026, 0.09, 0.062), Vector3(0, -0.168, -0.06), 0.006, Basis(Vector3.RIGHT, 0.26))
	s.box(Vector3(0.008, 0.005, 0.065), Vector3(0, -0.072, 0.065), 0.002)
	s.box(Vector3(0.007, 0.024, 0.006), Vector3(0, -0.055, 0.072), 0.002)
	for side: float in [-1.0, 1.0]:
		for i in 4:
			s.box(Vector3(0.004, 0.018, 0.038), Vector3(side * 0.0245, 0.01, -0.375 + i * 0.058), 0.001)
		s.box(Vector3(0.003, 0.03, 0.05), Vector3(side * 0.018, 0.087, 0.02), 0.001)
	s.box(Vector3(0.003, 0.02, 0.07), Vector3(0.022, 0.018, 0.0), 0.001)
	s.box(Vector3(0.039, 0.016, 0.05), Vector3(0, 0.064, 0.02), 0.004)
	s.box(Vector3(0.039, 0.004, 0.05), Vector3(0, 0.104, 0.02), 0.0015)
	s.box(Vector3(0.022, 0.024, 0.07), Vector3(0.034, 0.014, -0.34), 0.005)
	s.paint(Color("7ec8ff"), 0.3, 0.0, 2.0)
	s.box(Vector3(0.008, 0.003, 0.02), Vector3(-0.023, 0.03, 0.06), 0.001)
	return s.mesh()
