extends StaticBody3D

# Something the player uses by looking at it and holding E.
signal used

const Shape := preload("res://world/shape.gd")
const Looks := preload("res://world/looks.gd")
const Street := preload("res://world/street.gd")

# What each object looks like. Anything not listed is a terminal.
const FORMS := {
	"Peti perbekalan": "crate", "Kotak listrik": "fuse", "Pengeras suara jalan": "speaker", "Pengeras suara": "speaker",
	"Lemari obat": "cabinet", "Arsip utang": "cabinet", "Koper Kessin": "case", "Katup gas": "valve",
	"Pintu keluar stasiun": "door", "Pintu bank": "door", "Jalan pulang": "door", "Core": "door", "Pemancar": "rack", "Server riset": "rack",
}

static var _surface: ShaderMaterial
static var _screen: ShaderMaterial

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
	if visible_model:
		_build(FORMS.get(title, "terminal"), color)


func use() -> void:
	used.emit()


## A dropped magazine, with a lit strip so it can be found in the dark.
static func magazine() -> MeshInstance3D:
	var s := Shape.new()
	s.paint(Color("2b2f35"), 0.6, 0.3)
	s.box(Vector3(0.07, 0.035, 0.13), Vector3(0, 0, 0.06), 0.008)
	s.box(Vector3(0.07, 0.035, 0.13), Vector3(0.012, 0, -0.06), 0.008, Basis(Vector3.UP, 0.2))
	s.paint(Color("7ee0a1"), 0.4, 0.0, 2.6)
	s.box(Vector3(0.076, 0.012, 0.16), Vector3(0, 0.014, 0.0), 0.003)
	return _show(s)


static func _show(s: Shape) -> MeshInstance3D:
	if _surface == null:
		_surface = Looks.surface(0.6)
		_screen = ShaderMaterial.new()
		_screen.shader = preload("res://world/screen.gdshader")
	var visual := MeshInstance3D.new()
	visual.mesh = s.mesh()
	visual.material_override = _surface
	return visual


func _build(form: String, color: Color) -> void:
	var s := Shape.new()
	var shell := Color("3a414c")
	var dark := Color("1d2026")
	var glow := OmniLight3D.new()
	glow.light_color = color
	glow.light_energy = 0.9
	glow.omni_range = 3.2
	glow.position = Vector3(0, 1.1, 0.6)
	add_child(glow)
	s.paint(shell, 0.5, 0.45)
	match form:
		"crate":
			Street.crate(s, Vector3.ZERO, Color("41614c"), Vector3(1.0, 0.62, 0.7))
			s.paint(color, 0.3, 0.0, 2.4)
			for side: float in [-1.0, 1.0]:
				s.box(Vector3(0.22, 0.05, 0.02), Vector3(-0.2, 0.36, side * 0.345), 0.006)
				s.box(Vector3(0.05, 0.22, 0.02), Vector3(-0.2, 0.36, side * 0.345), 0.006)
		"fuse":
			s.box(Vector3(0.66, 1.05, 0.3), Vector3(0, 1.0, 0), 0.03)
			s.box(Vector3(0.12, 0.55, 0.12), Vector3(0, 0.27, 0), 0.02)
			s.paint(dark, 0.6, 0.3)
			s.box(Vector3(0.54, 0.86, 0.02), Vector3(0, 1.02, 0.155), 0.008)
			s.pipe(Vector3(0.2, 0.5, 0), Vector3(0.24, 0.0, 0.02), 0.03)
			s.pipe(Vector3(-0.2, 0.5, 0), Vector3(-0.22, 0.0, 0.03), 0.03)
			s.paint(Street.WARNING, 0.5)
			s.box(Vector3(0.2, 0.2, 0.012), Vector3(0, 1.25, 0.168), 0.004, Basis(Vector3.BACK, PI / 4.0))
			for i in 4:
				s.paint(color if i % 2 else Color("5dff9a"), 0.3, 0.0, 2.2)
				s.box(Vector3(0.05, 0.03, 0.015), Vector3(-0.15 + i * 0.1, 0.82, 0.168), 0.005)
		"speaker":
			s.pipe(Vector3.ZERO, Vector3(0, 1.75, 0), 0.05, 0.04)
			s.box(Vector3(0.4, 0.06, 0.4), Vector3(0, 0.03, 0), 0.02)
			for side: float in [-1.0, 1.0]:
				s.pipe(Vector3(0, 1.6, side * 0.06), Vector3(0, 1.64, side * 0.42), 0.05, 0.19, 18)
			s.paint(dark, 0.7)
			for side: float in [-1.0, 1.0]:
				s.pipe(Vector3(0, 1.64, side * 0.4), Vector3(0, 1.642, side * 0.424), 0.15, 0.16, 18)
			s.paint(shell, 0.5, 0.45)
			s.box(Vector3(0.24, 0.3, 0.14), Vector3(0, 1.05, 0), 0.025)
			s.paint(color, 0.3, 0.0, 2.4)
			s.box(Vector3(0.14, 0.04, 0.16), Vector3(0, 1.1, 0), 0.008)
		"cabinet":
			s.box(Vector3(1.0, 1.8, 0.5), Vector3(0, 0.92, 0), 0.03)
			s.paint(shell.lightened(0.12), 0.45, 0.45)
			for row in 4:
				for side: float in [-1.0, 1.0]:
					s.box(Vector3(0.44, 0.38, 0.03), Vector3(side * 0.235, 0.3 + row * 0.42, 0.255), 0.012)
			s.paint(dark, 0.4, 0.7)
			for row in 4:
				for side: float in [-1.0, 1.0]:
					s.box(Vector3(0.14, 0.025, 0.035), Vector3(side * 0.235, 0.38 + row * 0.42, 0.285), 0.008)
			s.paint(color, 0.3, 0.0, 2.4)
			s.box(Vector3(0.9, 0.04, 0.02), Vector3(0, 1.79, 0.255), 0.006)
		"case":
			s.box(Vector3(0.6, 0.72, 0.5), Vector3(0, 0.36, 0), 0.03)
			s.paint(Color("3a2a20"), 0.35)
			s.box(Vector3(0.58, 0.14, 0.4), Vector3(0, 0.8, 0), 0.03)
			s.paint(Color("c8a661"), 0.3, 0.9)
			for side: float in [-1.0, 1.0]:
				s.box(Vector3(0.05, 0.06, 0.02), Vector3(side * 0.18, 0.81, 0.205), 0.006)
			s.pipe(Vector3(-0.08, 0.8, 0.22), Vector3(0.08, 0.8, 0.22), 0.012)
			s.paint(color, 0.3, 0.0, 2.4)
			s.box(Vector3(0.05, 0.02, 0.01), Vector3(0, 0.83, 0.204), 0.003)
		"valve":
			s.pipe(Vector3(0, 0, 0), Vector3(0, 1.5, 0), 0.13, -1.0, 16)
			s.pipe(Vector3(-0.5, 0.7, 0), Vector3(0.5, 0.7, 0), 0.1, -1.0, 16)
			for x: float in [-0.5, -0.2, 0.2, 0.5]:
				s.pipe(Vector3(x - 0.03, 0.7, 0), Vector3(x + 0.03, 0.7, 0), 0.15, -1.0, 16)
			s.pipe(Vector3(0, 1.1, 0), Vector3(0, 1.1, 0.34), 0.035)
			s.paint(Color("a3261e"), 0.45, 0.3)
			for i in 16:
				var from := Vector3(cos(TAU * i / 16), sin(TAU * i / 16), 0) * 0.24 + Vector3(0, 1.1, 0.34)
				var to := Vector3(cos(TAU * (i + 1) / 16), sin(TAU * (i + 1) / 16), 0) * 0.24 + Vector3(0, 1.1, 0.34)
				s.pipe(from, to, 0.022)
			for i in 3:
				var out := Vector3(cos(TAU * i / 3), sin(TAU * i / 3), 0) * 0.24
				s.pipe(Vector3(0, 1.1, 0.34), out + Vector3(0, 1.1, 0.34), 0.016)
			s.paint(color, 0.3, 0.0, 2.4)
			s.box(Vector3(0.1, 0.1, 0.03), Vector3(0, 1.42, 0.12), 0.01)
		"door":
			s.box(Vector3(0.16, 2.3, 0.4), Vector3(-0.66, 1.15, 0), 0.03)
			s.box(Vector3(0.16, 2.3, 0.4), Vector3(0.66, 1.15, 0), 0.03)
			s.box(Vector3(1.48, 0.2, 0.44), Vector3(0, 2.36, 0), 0.03)
			s.paint(Color("2a2f37"), 0.4, 0.6)
			for side: float in [-1.0, 1.0]:
				s.box(Vector3(0.57, 2.24, 0.1), Vector3(side * 0.29, 1.12, 0), 0.02)
				s.box(Vector3(0.4, 0.7, 0.13), Vector3(side * 0.29, 1.55, 0), 0.03)
				s.box(Vector3(0.4, 0.7, 0.13), Vector3(side * 0.29, 0.6, 0), 0.03)
			s.paint(color, 0.3, 0.0, 2.6)
			for z: float in [-0.21, 0.21]:
				s.box(Vector3(0.03, 2.1, 0.02), Vector3(-0.66, 1.12, z), 0.006)
				s.box(Vector3(0.03, 2.1, 0.02), Vector3(0.66, 1.12, z), 0.006)
				s.box(Vector3(1.2, 0.04, 0.02), Vector3(0, 2.36, z * 1.08), 0.006)
		"rack":
			s.box(Vector3(0.9, 1.85, 0.6), Vector3(0, 0.93, 0), 0.03)
			for row in 9:
				s.paint(dark, 0.5, 0.5)
				s.box(Vector3(0.78, 0.15, 0.03), Vector3(0, 0.2 + row * 0.185, 0.305), 0.01)
				for i in 6:
					s.paint(color if (row * 7 + i * 3) % 5 else Color("ff5a30"), 0.3, 0.0, 2.2)
					s.box(Vector3(0.022, 0.022, 0.012), Vector3(-0.32 + i * 0.05, 0.2 + row * 0.185, 0.325), 0.004)
			s.paint(dark, 0.7)
			s.pipe(Vector3(0.34, 1.85, 0), Vector3(0.42, 2.5, -0.1), 0.03)
			s.pipe(Vector3(0.24, 1.85, 0), Vector3(0.28, 2.5, -0.14), 0.025)
		_:
			s.box(Vector3(0.72, 0.98, 0.42), Vector3(0, 0.49, 0), 0.04)
			s.box(Vector3(0.82, 0.07, 0.56), Vector3(0, 0.035, 0), 0.02)
			s.box(Vector3(0.78, 0.56, 0.2), Vector3(0, 1.3, 0), 0.05)
			s.paint(dark, 0.6, 0.3)
			for side: float in [-1.0, 1.0]:
				s.box(Vector3(0.56, 0.05, 0.2), Vector3(0, 0.98, side * 0.27), 0.015, Basis(Vector3.RIGHT, side * 0.35))
				for i in 5:
					s.box(Vector3(0.4, 0.018, 0.012), Vector3(0, 0.3 + i * 0.05, side * 0.212), 0.004)
			s.pipe(Vector3(0.3, 1.5, 0), Vector3(0.34, 2.05, 0), 0.008)
			s.paint(color, 0.3, 0.0, 2.4)
			for side: float in [-1.0, 1.0]:
				s.box(Vector3(0.6, 0.02, 0.012), Vector3(0, 0.68, side * 0.212), 0.004)
	add_child(_show(s))
	if form == "terminal":
		for turned: float in [0.0, PI]:
			var screen := MeshInstance3D.new()
			var quad := QuadMesh.new()
			quad.size = Vector2(0.66, 0.44)
			screen.mesh = quad
			screen.material_override = _screen
			screen.rotation.y = turned
			screen.position = Vector3(0, 1.3, 0.103 * (1.0 if turned == 0.0 else -1.0))
			screen.set_instance_shader_parameter("tint", color)
			screen.set_instance_shader_parameter("mode", 1.0)
			screen.set_instance_shader_parameter("seed", randf() * 9.0)
			add_child(screen)
