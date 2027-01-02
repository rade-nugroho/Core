extends NavigationRegion3D

# One sealed district of Oskarn: a 5x5 grid of blocks. The layout never changes, so players learn it.
const Sites := preload("res://world/sites.gd")
const Shape := preload("res://world/shape.gd")
const Looks := preload("res://world/looks.gd")
const Street := preload("res://world/street.gd")
const BLOCK := 26.0
const PITCH := 36.0
const GRID := 5
const HALF := GRID * PITCH / 2.0
const START := Vector3(0, 0.1, PITCH / 2.0)
const LAMP_RANGE := 15.0

var lamps: Array[OmniLight3D] = []

var _walls := ShaderMaterial.new()
var _surface := Looks.surface(1.0)
var _screen := ShaderMaterial.new()
var _rng := RandomNumberGenerator.new()
var _sun := DirectionalLight3D.new()
var _bulbs: Array[MeshInstance3D] = []
var _bulb := StandardMaterial3D.new()
# Decoration uses its own numbers, so adding some never moves a building.
var _trim := RandomNumberGenerator.new()
var _signs: Array[Node3D] = []
var _detail: Shape
var _ground := ShaderMaterial.new()
# Buildings of each block, as two colors each, for the reflections traced in ground.gdshader.
var _plans := {}


func _ready() -> void:
	_rng.seed = 112
	_walls.shader = preload("res://world/building.gdshader")
	_walls.set_shader_parameter("cloud", Looks.cloud())
	_trim.seed = 7
	_screen.shader = preload("res://world/screen.gdshader")
	_bulb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bulb.albedo_color = Color(2.4, 1.8, 1.15)
	_build_sky()
	_build_ground()
	_build_blocks()
	_build_lamps()
	_ground.set_shader_parameter("buildings", _plan_texture())
	show_reflections()
	_bake()


static func center(cell: Vector2i) -> Vector3:
	return Vector3((cell.x - 2) * PITCH, 0, (cell.y - 2) * PITCH)


## Street points around a block, in walking order.
static func ring(cell: Vector2i) -> Array[Vector3]:
	var middle := center(cell)
	var reach := PITCH / 2.0
	var points: Array[Vector3] = []
	for offset: Vector3 in [Vector3(-1, 0, -1), Vector3(0, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(0, 0, 1), Vector3(-1, 0, 1), Vector3(-1, 0, 0)]:
		var point := middle + offset * reach
		points.append(point.clamp(Vector3(-HALF + 3, 0, -HALF + 3), Vector3(HALF - 3, 0, HALF - 3)))
	return points


## How easily someone standing here is seen, from 0.35 (dark) to 1 (under a lamp).
func light_at(at: Vector3) -> float:
	var nearest := 0.0
	for lamp in lamps:
		if lamp.visible:
			nearest = maxf(nearest, 1.0 - Vector2(lamp.global_position.x - at.x, lamp.global_position.z - at.z).length() / LAMP_RANGE)
	return lerpf(0.35, 1.0, clampf(nearest * 1.6, 0.0, 1.0))


func set_power(on: bool) -> void:
	for material: ShaderMaterial in [_walls, _surface, _screen, _ground]:
		material.set_shader_parameter("power", 1.0 if on else 0.0)
	for shop_sign in _signs:
		shop_sign.visible = on
	for i in lamps.size():
		_switch(i, on)


func show_reflections() -> void:
	_ground.set_shader_parameter("traced", 1.0 if Settings.ray_tracing else 0.0)


func _plan_texture() -> ImageTexture:
	var image := Image.create_empty(16, GRID * GRID, false, Image.FORMAT_RGBAF)
	for block: int in _plans:
		for i in _plans[block].size():
			image.set_pixel(i, block, _plans[block][i])
	return ImageTexture.create_from_image(image)


func cut_lamps(around: Vector3, radius: float) -> void:
	for i in lamps.size():
		if lamps[i].global_position.distance_to(around) < radius:
			_switch(i, false)


func _switch(index: int, on: bool) -> void:
	lamps[index].visible = on
	_bulbs[index].visible = on


## A box that blocks people and bullets. Without a material it is invisible, for shapes drawn elsewhere.
func solid(size: Vector3, at: Vector3, material: Material = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	if material:
		var visual := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		visual.mesh = mesh
		visual.material_override = material
		body.add_child(visual)
	body.position = at
	add_child(body)
	return body


func _build_sky() -> void:
	var environment := Environment.new()
	var sky := Sky.new()
	var clouds := ShaderMaterial.new()
	clouds.shader = preload("res://world/sky.gdshader")
	sky.sky_material = clouds
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("5b7194")
	environment.ambient_light_energy = 0.72
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.6
	environment.glow_enabled = true
	environment.glow_intensity = 0.75
	environment.glow_bloom = 0.06
	environment.ssao_enabled = true
	environment.ssao_radius = 1.4
	environment.ssao_intensity = 2.4
	environment.ssr_enabled = true
	environment.ssr_max_steps = 32
	environment.ssr_fade_out = 1.2
	environment.fog_enabled = true
	environment.fog_light_color = Color("1f2a3b")
	environment.fog_density = 0.009
	environment.fog_sky_affect = 0.25
	environment.volumetric_fog_enabled = true
	environment.volumetric_fog_density = 0.017
	environment.volumetric_fog_albedo = Color("a9bbd6")
	environment.volumetric_fog_length = 70.0
	environment.volumetric_fog_sky_affect = 0.3
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.08
	environment.adjustment_saturation = 1.12
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	_sun.light_color = Color("7f9cc9")
	_sun.light_energy = 0.4
	_sun.shadow_blur = 2.0
	_sun.rotation_degrees = Vector3(-62, 35, 0)
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = 50.0
	add_child(_sun)


func _build_ground() -> void:
	_ground.shader = preload("res://world/ground.gdshader")
	_ground.set_shader_parameter("cloud", Looks.cloud())
	solid(Vector3(HALF * 2 + 20, 1, HALF * 2 + 20), Vector3(0, -0.5, 0), _ground)
	var wall := StandardMaterial3D.new()
	wall.albedo_color = Color("1a1e26")
	wall.roughness = 0.9
	for side in [-1.0, 1.0]:
		solid(Vector3(HALF * 2 + 8, 18, 3), Vector3(0, 9, side * (HALF + 2.5)), wall)
		solid(Vector3(3, 18, HALF * 2 + 8), Vector3(side * (HALF + 2.5), 9, 0), wall)
	for turn in 4:
		_seal(Transform3D(Basis(Vector3.UP, turn * PI / 2.0), Vector3.ZERO))


# The wall that closes the district: ribs, conduits, and red lamps along the top.
func _seal(place: Transform3D) -> void:
	_detail = Shape.new()
	var face := -HALF - 1.0
	for i in 25:
		var x := -HALF + i * 7.5
		_detail.paint(Color("3a4049"), 0.7, 0.3)
		_detail.box(Vector3(0.7, 18.4, 0.5), place * Vector3(x, 9.2, face), 0.1, place.basis)
		_detail.paint(Color("2b3038"), 0.75, 0.2)
		_detail.box(Vector3(6.4, 5.2, 0.16), place * Vector3(x + 3.75, 3.6, face), 0.06, place.basis)
		_detail.box(Vector3(6.4, 8.6, 0.16), place * Vector3(x + 3.75, 11.4, face), 0.06, place.basis)
		_detail.paint(Street.WARNING.darkened(0.25), 0.7)
		_detail.box(Vector3(6.4, 0.16, 0.05), place * Vector3(x + 3.75, 1.25, face + 0.09), 0.01, place.basis)
		if i % 2 == 0:
			_detail.paint(Color("ff3020"), 0.3, 0.0, 4.0)
			_detail.box(Vector3(0.3, 0.16, 0.16), place * Vector3(x, 17.2, face + 0.3), 0.04, place.basis)
	_detail.paint(Color("454b55"), 0.45, 0.6)
	for y: float in [6.45, 6.8, 16.2]:
		_detail.pipe(place * Vector3(-HALF, y, face + 0.3), place * Vector3(HALF, y, face + 0.3), 0.1)
	_finish_detail()


func _finish_detail() -> void:
	var visual := MeshInstance3D.new()
	visual.mesh = _detail.mesh()
	visual.material_override = _surface
	add_child(visual)


func _build_blocks() -> void:
	var sites := {Sites.CORE.cell: Sites.CORE}
	for id in Sites.PLACES:
		sites[Sites.PLACES[id].cell] = Sites.PLACES[id]
	for x in GRID:
		for y in GRID:
			var cell := Vector2i(x, y)
			if sites.has(cell):
				_build_site(sites[cell])
			else:
				_build_housing(center(cell))


func _build_housing(middle: Vector3) -> void:
	_detail = Shape.new()
	var alley := 3.4
	var width := (BLOCK - alley) / 2.0
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var height := _rng.randf_range(11.0, 30.0)
			var at := middle + Vector3(sx, 0, sz) * (width + alley) / 2.0
			_tower(Vector3(width, height, width), at)
			_dress(Vector3(width, height, width), at)
			if _rng.randf() < 0.5:
				_tower(Vector3(width * 0.55, 6.0, width * 0.55), at + Vector3.UP * height)
				_roof_edge(Vector3(width * 0.55, 0, width * 0.55), at + Vector3.UP * (height + 6.0))
			_roof(at + Vector3.UP * height, width, Vector3(sx, 0, sz))
	_shop_signs(middle)
	for i in 2:
		var side := middle + Vector3(_rng.randf_range(-9, 9), 0, (BLOCK / 2.0 + 1.6) * (1.0 if i else -1.0))
		_car(side)
	_furnish(middle)
	_finish_detail()


const SHOPS := ["MIE 24 JAM", "IMPLAN BEKAS", "GADAI", "KLINIK GIGI", "TIDUR PER JAM", "SERVIS DRONE", "KOPI", "APOTEK", "TEH PANAS", "SEWA PAYUNG", "KUNCI DUPLIKAT", "MIMPI MURAH"]
const BLADES := ["MIE", "KOPI", "GADAI", "HOTEL", "OBAT", "24 JAM", "IMPLAN", "BAR"]
const ADVERTS := ["HALVEX\nUtangmu, masa depanmu", "LUMEN\nLihat lebih sedikit", "CORVANE BIOTICS\nSembuh itu berlangganan", "MERIDIAN RESCUE\nTiga menit, atau gratis", "IRONMARK\nTidurlah. Kami berjaga", "SABLE HOUSE\nKami sudah tahu"]
const NEON := [Color("52d6ff"), Color("ff5d8f"), Color("ffb54d"), Color("7ee0a1"), Color("b98cff")]
const PAINTS := [Color("7d1f24"), Color("1f3a5a"), Color("8f9499"), Color("22252b"), Color("5a5f3c"), Color("b8873a"), Color("2d5552")]


func _shop_signs(middle: Vector3) -> void:
	for turn in 4:
		var away := Vector3.BACK.rotated(Vector3.UP, turn * PI / 2.0)
		var along := Vector3.RIGHT.rotated(Vector3.UP, turn * PI / 2.0)
		var color := Color.from_hsv([0.52, 0.93, 0.1, 0.36, 0.78][_rng.randi() % 5], 0.65, 1.0)
		var at := middle + away * (BLOCK / 2.0 + 0.2) + along * _rng.randf_range(3.5, 9.5) * (1.0 if _rng.randf() < 0.5 else -1.0) + Vector3.UP * 3.75
		_board(SHOPS[_rng.randi() % SHOPS.size()], at, turn * PI / 2.0, color, 64, true)
		if turn % 2 == _rng.randi() % 2:
			var glow := OmniLight3D.new()
			glow.light_color = color
			glow.light_energy = 2.0
			glow.omni_range = 7.5
			glow.position = at + away * 1.1
			add_child(glow)
			_signs.append(glow)


# A sign in a metal frame with a lit tube around it.
func _board(text: String, at: Vector3, turned: float, color: Color, size: int, needs_power := false) -> void:
	var turn := Basis(Vector3.UP, turned)
	var high := size * 0.0098
	var wide := maxf(text.length() * size * 0.0042, high) + high * 0.9
	_detail.paint(Color("14161b"), 0.5, 0.3)
	_detail.box(Vector3(wide, high, 0.14), at, 0.03, turn)
	_detail.paint(Street.STEEL, 0.4, 0.7)
	for x: float in [-0.35, 0.35]:
		_detail.box(Vector3(0.06, high * 0.8, 0.2), at + turn * Vector3(x * wide, 0, -0.1), 0.01, turn)
	_detail.paint(color, 0.3, 0.0, 2.4)
	var edge := Vector2(wide / 2.0 - 0.05, high / 2.0 - 0.05)
	var corners := [Vector3(-edge.x, -edge.y, 0.085), Vector3(edge.x, -edge.y, 0.085), Vector3(edge.x, edge.y, 0.085), Vector3(-edge.x, edge.y, 0.085)]
	for i in 4:
		_detail.pipe(at + turn * corners[i], at + turn * corners[(i + 1) % 4], 0.006 + high * 0.012, -1.0, 6)
	var label := _sign(text, at + turn * Vector3(0, 0, 0.09), color, size, turned)
	if needs_power:
		_signs.append(label)


# Ledges, pipes, air conditioners, balconies, and awnings on all four faces of a building.
# Nothing is placed behind a sign of the given width on the south face.
func _dress(size: Vector3, at: Vector3, sign_width := 0.0) -> void:
	_roof_edge(size, at + Vector3.UP * size.y)
	var stone := Color("6f7276").darkened(_trim.randf_range(0.0, 0.45))
	for turn in 4:
		var face := Basis(Vector3.UP, turn * PI / 2.0)
		var half_wide := (size.x if turn % 2 == 0 else size.z) / 2.0
		var out := (size.z if turn % 2 == 0 else size.x) / 2.0
		var along := face.x
		# Window columns follow world coordinates in building.gdshader.
		var start := at.dot(Vector3(absf(along.x), 0, absf(along.z)))
		var way := along.x + along.z
		_detail.paint(stone, 0.85)
		_detail.box(Vector3(0.42, size.y, 0.42), at + face * Vector3(half_wide - 0.17, size.y / 2.0, out - 0.17), 0.04, face)
		_detail.box(Vector3(half_wide * 2.0 + 0.2, 0.26, 0.34), at + face * Vector3(0, 3.38, out + 0.02), 0.04, face)
		for level in range(1, int(size.y / 2.9)):
			_detail.box(Vector3(half_wide * 2.0, 0.08, 0.2), at + face * Vector3(0, level * 2.9 + 0.87, out + 0.02), 0.0, face)
		var stack := _trim.randi_range(0, 9)
		var column := 0
		for cell in range(ceili((start - half_wide + 0.5) / 1.55 - 0.2), floori((start + half_wide - 0.5) / 1.55 - 0.8) + 1):
			var x := ((cell + 0.51) * 1.55 - start) * way
			for level in range(1, int(size.y / 2.9)):
				if turn == 0 and level < 3 and absf(x) < sign_width / 2.0 + 0.5:
					continue
				var sill := at + face * Vector3(x, level * 2.9 + 0.9, out)
				if column == stack:
					_balcony(sill, face)
				elif _trim.randf() < 0.13:
					_cooler(sill + Vector3.DOWN * 0.36, face)
			column += 1
		_detail.paint(Color("3b3f47"), 0.6, 0.4)
		for i in 2:
			var x := -half_wide + 0.55 + i * 0.16
			_detail.pipe(at + face * Vector3(x, 0.0, out + 0.1), at + face * Vector3(x, size.y - 0.3, out + 0.1), 0.055, -1.0, 5)
		for cell in range(ceili((start - half_wide) / 3.4), floori((start + half_wide) / 3.4)):
			if _trim.randf() < 0.45:
				_awning(at + face * Vector3(((cell + 0.5) * 3.4 - start) * way, 2.85, out), face)


func _roof_edge(size: Vector3, top: Vector3) -> void:
	_detail.paint(Color("54585e"), 0.85)
	for turn in 4:
		var face := Basis(Vector3.UP, turn * PI / 2.0)
		var wide := size.x if turn % 2 == 0 else size.z
		var out := (size.z if turn % 2 == 0 else size.x) / 2.0
		_detail.box(Vector3(wide + 0.3, 0.75, 0.3), top + face * Vector3(0, 0.25, out), 0.05, face)


func _balcony(sill: Vector3, face: Basis) -> void:
	_detail.paint(Color("50555d"), 0.7, 0.2)
	_detail.box(Vector3(1.5, 0.1, 0.85), sill + face * Vector3(0, -0.72, 0.42), 0.02, face)
	_detail.paint(Color("2e333b"), 0.5, 0.6)
	for y: float in [-0.15, 0.25]:
		_detail.box(Vector3(1.5, 0.04, 0.04), sill + face * Vector3(0, y, 0.82), 0.0, face)
		for side: float in [-1.0, 1.0]:
			_detail.box(Vector3(0.04, 0.04, 0.82), sill + face * Vector3(side * 0.73, y, 0.41), 0.0, face)
	for i in 7:
		_detail.box(Vector3(0.025, 0.95, 0.025), sill + face * Vector3(-0.73 + i * 0.243, -0.22, 0.82), 0.0, face)
	if _trim.randf() < 0.35:
		_detail.paint(Color.from_hsv(_trim.randf(), 0.35, 0.5), 0.9)
		_detail.box(Vector3(_trim.randf_range(0.4, 0.9), 0.62, 0.02), sill + face * Vector3(_trim.randf_range(-0.2, 0.2), -0.05, 0.86), 0.0, face)


func _cooler(at: Vector3, face: Basis) -> void:
	_detail.paint(Color("9b9fa3").darkened(_trim.randi_range(0, 3) * 0.12), 0.6, 0.2)
	_detail.box(Vector3(0.78, 0.52, 0.34), at + face * Vector3(0, 0, 0.22), 0.03, face)
	_detail.paint(Color("1c1f24"), 0.6)
	_detail.pipe(at + face * Vector3(-0.12, 0, 0.385), at + face * Vector3(-0.12, 0, 0.397), 0.2, 0.2, 14)
	_detail.paint(Color("6f7379"), 0.5, 0.4)
	_detail.box(Vector3(0.38, 0.03, 0.012), at + face * Vector3(-0.12, 0, 0.4), 0.0, face)
	_detail.box(Vector3(0.03, 0.38, 0.012), at + face * Vector3(-0.12, 0, 0.4), 0.0, face)


func _awning(at: Vector3, face: Basis) -> void:
	var cloth := Color.from_hsv(_trim.randi_range(0, 7) / 8.0, 0.5, 0.42)
	var slope := face * Basis(Vector3.RIGHT, 0.32)
	for i in 6:
		_detail.paint(cloth if i % 2 else Color("85827a"), 0.9)
		_detail.box(Vector3(0.5, 0.035, 1.25), at + face * Vector3(-1.25 + i * 0.5, 0, 0.6), 0.008, slope)
		_detail.box(Vector3(0.49, 0.2, 0.02), at + face * Vector3(-1.25 + i * 0.5, -0.28, 1.19), 0.006, face)


func _roof(top: Vector3, width: float, corner: Vector3) -> void:
	var at := top + corner * width * 0.38
	match _trim.randi() % 3:
		0:
			_detail.paint(Color("5b4a3c"), 0.85)
			_detail.pipe(at + Vector3.UP * 1.1, at + Vector3.UP * 3.1, 1.0, 1.0, 16)
			_detail.paint(Color("3a3f47"), 0.6, 0.4)
			_detail.pipe(at + Vector3.UP * 3.1, at + Vector3.UP * 3.7, 1.08, 0.1, 16)
			for x: float in [-0.65, 0.65]:
				for z: float in [-0.65, 0.65]:
					_detail.box(Vector3(0.1, 1.2, 0.1), at + Vector3(x, 0.6, z), 0.02)
		1:
			_detail.paint(Color("757a80"), 0.55, 0.4)
			_detail.box(Vector3(1.9, 1.2, 1.4), at + Vector3.UP * 0.7, 0.05)
			_detail.paint(Color("1c1f24"), 0.6)
			_detail.pipe(at + Vector3.UP * 1.3, at + Vector3.UP * 1.38, 0.5, 0.5, 16)
	_detail.paint(Color("30353c"), 0.5, 0.6)
	var mast := top - corner * width * 0.4
	var tall := _trim.randf_range(3.0, 7.0)
	_detail.pipe(mast, mast + Vector3.UP * tall, 0.05, 0.02, 6)
	for i in 3:
		_detail.box(Vector3(1.3 - i * 0.3, 0.03, 0.03), mast + Vector3.UP * (tall - 0.5 - i * 0.5), 0.005)
	_detail.paint(Color("ff3020"), 0.3, 0.0, 5.0)
	_detail.ball(Vector3.ONE * 0.09, mast + Vector3.UP * tall, 8)


# What stands and hangs around a housing block.
func _furnish(middle: Vector3) -> void:
	for turn in 4:
		var face := Basis(Vector3.UP, turn * PI / 2.0)
		if _trim.randf() < 0.6:
			var x := _trim.randf_range(2.8, 8.0) * (1.0 if _trim.randf() < 0.5 else -1.0)
			var place := Transform3D(face, middle + face * Vector3(x, 0, BLOCK / 2.0 + 0.45))
			var glow: Color = NEON[_trim.randi() % NEON.size()]
			Street.vending(_detail, place, glow)
			solid(Vector3(1.0, 1.9, 0.7), place * Vector3(0, 0.95, 0)).rotation.y = turn * PI / 2.0
		var blade := middle + face * Vector3(_trim.randf_range(2.6, 11.5) * (1.0 if _trim.randf() < 0.5 else -1.0), _trim.randf_range(6.3, 8.0), BLOCK / 2.0 + 0.75)
		_blade(blade, face, BLADES[_trim.randi() % BLADES.size()], NEON[_trim.randi() % NEON.size()])
	if _trim.randf() < 0.7:
		var bin := Transform3D(Basis(Vector3.UP, PI / 2.0), middle + Vector3(-1.2, 0, _trim.randf_range(4.0, 9.0)))
		Street.dumpster(_detail, bin)
		solid(Vector3(0.9, 1.15, 1.6), bin.origin + Vector3.UP * 0.58)
	_billboard(middle)
	for i in 3:
		var z := _trim.randf_range(-10.0, 10.0)
		_cable(middle + Vector3(-1.7, _trim.randf_range(6.0, 9.5), z), middle + Vector3(1.7, _trim.randf_range(6.0, 9.5), z + _trim.randf_range(-1.5, 1.5)), 0.5)
	for step: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		if absf(middle.dot(step)) < HALF - PITCH and not _is_site(middle + step * PITCH) or middle.dot(step) < 0.0 and not _is_site(middle + step * PITCH):
			for i in 3:
				var slide := step.cross(Vector3.UP) * _trim.randf_range(-11.0, 11.0)
				_cable(middle + step * 13.1 + slide + Vector3.UP * _trim.randf_range(7.0, 10.0), middle + step * 22.9 + slide + Vector3.UP * _trim.randf_range(7.0, 10.0) + step.cross(Vector3.UP) * _trim.randf_range(-2.0, 2.0), 1.0, i == 0)


func _is_site(at: Vector3) -> bool:
	for id in Sites.PLACES:
		if center(Sites.PLACES[id].cell).distance_to(at) < 1.0:
			return true
	return center(Sites.CORE.cell).distance_to(at) < 1.0


func _cable(from: Vector3, to: Vector3, sag: float, lanterns := false) -> void:
	var last := from
	for i in range(1, 9):
		var t := i / 8.0
		var next := from.lerp(to, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		_detail.paint(Color("101114"), 0.8)
		_detail.pipe(last, next, 0.018, -1.0, 4)
		if lanterns and i < 8:
			_detail.paint(Color("ff9a4d"), 0.5, 0.0, 1.5)
			_detail.ball(Vector3(0.15, 0.19, 0.15), next + Vector3.DOWN * 0.24, 10)
		last = next


# A tall sign that sticks out from the wall, readable from down the street.
func _blade(at: Vector3, face: Basis, text: String, color: Color) -> void:
	var tall := text.length() * 0.5 + 0.5
	_detail.paint(Color("14161b"), 0.5, 0.3)
	_detail.box(Vector3(0.16, tall, 0.8), at, 0.04, face)
	_detail.paint(Street.STEEL, 0.4, 0.7)
	for y: float in [-0.35, 0.35]:
		_detail.box(Vector3(0.05, 0.05, 0.8), at + face * Vector3(0, y * tall, -0.4), 0.01, face)
	_detail.paint(color, 0.3, 0.0, 2.6)
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.35, 0.35]:
			_detail.pipe(at + face * Vector3(side * 0.09, -tall / 2.0 + 0.08, z), at + face * Vector3(side * 0.09, tall / 2.0 - 0.08, z), 0.014, -1.0, 6)
		var label := _sign("\n".join(text.split("")), at + face * Vector3(side * 0.1, 0, 0), color, 72, face.get_euler().y + side * PI / 2.0)
		label.line_spacing = -18.0
		_signs.append(label)


func _billboard(middle: Vector3) -> void:
	var turn := _trim.randi() % 4
	var face := Basis(Vector3.UP, turn * PI / 2.0)
	var at := middle + face * Vector3(7.35 * (1.0 if _trim.randf() < 0.5 else -1.0), 8.6, BLOCK / 2.0 + 0.45)
	var color: Color = NEON[_trim.randi() % NEON.size()]
	_detail.paint(Street.DARK, 0.5, 0.5)
	_detail.box(Vector3(7.3, 3.9, 0.3), at - face.z * 0.08, 0.05, face)
	for x: float in [-2.6, 0.0, 2.6]:
		_detail.box(Vector3(0.14, 0.14, 0.6), at + face * Vector3(x, 1.6, -0.3), 0.02, face)
		_detail.box(Vector3(0.14, 0.14, 0.6), at + face * Vector3(x, -1.6, -0.3), 0.02, face)
	var screen := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(7.0, 3.6)
	screen.mesh = quad
	screen.material_override = _screen
	screen.position = at + face.z * 0.09
	screen.rotation.y = turn * PI / 2.0
	screen.set_instance_shader_parameter("tint", color)
	screen.set_instance_shader_parameter("seed", _trim.randf() * 9.0)
	add_child(screen)
	var label := _sign(ADVERTS[_trim.randi() % ADVERTS.size()], at + face * Vector3(0, 0.45, 0.14), Color.WHITE, 88, turn * PI / 2.0)
	label.line_spacing = 6.0
	_signs.append(label)
	var glow := OmniLight3D.new()
	glow.light_color = color
	glow.light_energy = 2.6
	glow.omni_range = 13.0
	glow.position = at + face * Vector3(0, -1.0, 2.6)
	add_child(glow)
	_signs.append(glow)


func _build_site(site: Dictionary) -> void:
	_detail = Shape.new()
	var middle := center(site.cell)
	_tower(Vector3(BLOCK, 15, 6), middle + Vector3(0, 0, -10))
	_dress(Vector3(BLOCK, 15, 6), middle + Vector3(0, 0, -10), site.name.length() * 0.95 + 2.0)
	_roof(middle + Vector3(-9, 15, -10), 3.0, Vector3(-1, 0, 0))
	for side in [-1.0, 1.0]:
		solid(Vector3(0.5, 1.1, 9), middle + Vector3(side * 12.5, 0.55, 3))
		Street.barrier(_detail, Transform3D(Basis(Vector3.UP, PI / 2.0), middle + Vector3(side * 12.5, 0, 3)), 9.0)
		var crate := middle + Vector3(side * 8.0, 0, 5.0 - side * 2.0)
		solid(Vector3(1.6, 1.25, 1.6), crate + Vector3.UP * 0.62)
		Street.crate(_detail, crate, Color("4f5a4a") if side > 0.0 else Color("5f5444"))
	solid(Vector3(4.5, 1.05, 0.7), middle + Vector3(0, 0.52, 7.5))
	Street.barrier(_detail, Transform3D(Basis.IDENTITY, middle + Vector3(0, 0, 7.5)), 4.5)
	if site.has("truck"):
		solid(Vector3(3.0, 2.7, 6.5), middle + Vector3(6.2, 1.5, -1.5))
		solid(Vector3(2.6, 2.0, 2.0), middle + Vector3(6.2, 1.1, 3.0))
		Street.truck(_detail, middle + Vector3(6.2, 0, 0), site.color)
	_neon_tower(site, middle + Vector3(11.0, 0, -10))
	_board(site.name, middle + Vector3(0, 6.35, -6.75), 0.0, site.color, 220)
	_canopy(middle + Vector3(0, 3.5, -7), site.color)
	var glow := OmniLight3D.new()
	glow.light_color = site.color
	glow.light_energy = 3.4
	glow.omni_range = 16.0
	glow.position = middle + Vector3(0, 5.0, -2.5)
	add_child(glow)
	for side: float in [-1.0, 1.0]:
		_lamp(middle + Vector3(side * 9, 5.5, 7), middle + Vector3(side * 11.2, 0, 8.4))
	_finish_detail()


func _canopy(at: Vector3, color: Color) -> void:
	_detail.paint(Color("2a2e36"), 0.5, 0.4)
	_detail.box(Vector3(6.4, 0.24, 1.9), at + Vector3(0, 0, 0.95), 0.05)
	_detail.paint(Street.STEEL, 0.4, 0.7)
	for side: float in [-1.0, 1.0]:
		_detail.pipe(at + Vector3(side * 2.9, 0.1, 1.7), at + Vector3(side * 2.9, 1.5, 0.1), 0.025)
	_detail.paint(color, 0.3, 0.0, 2.6)
	_detail.box(Vector3(6.2, 0.05, 0.04), at + Vector3(0, 0, 1.91), 0.01)
	_detail.paint(Color("dfe9ff"), 0.3, 0.0, 2.2)
	for x: float in [-2.0, 0.0, 2.0]:
		_detail.box(Vector3(1.2, 0.03, 0.12), at + Vector3(x, -0.13, 1.0), 0.01)


# Visible above the rooftops, so players can navigate without a map.
func _neon_tower(site: Dictionary, at: Vector3) -> void:
	_tower(Vector3(3, 44, 3), at)
	_detail.paint(Color("3b4048"), 0.6, 0.4)
	for i in 8:
		_detail.box(Vector3(3.5, 0.3, 3.5), at + Vector3.UP * (16.0 + i * 4.0), 0.06)
	for x: float in [-1.5, 1.5]:
		for z: float in [-1.5, 1.5]:
			_detail.box(Vector3(0.34, 44, 0.34), at + Vector3(x, 22, z), 0.05)
	_detail.pipe(at + Vector3.UP * 44, at + Vector3.UP * 56, 0.16, 0.04)
	for i in 3:
		_detail.pipe(at + Vector3(0, 46.0 + i * 2.5, 0), at + Vector3(0, 46.12 + i * 2.5, 0), 1.3 - i * 0.35, -1.0, 16)
	var neon := StandardMaterial3D.new()
	neon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	neon.albedo_color = site.color * 1.8
	neon.disable_fog = true
	for face in [Vector3(1.75, 0, 1.75), Vector3(-1.75, 0, 1.75), Vector3(1.75, 0, -1.75), Vector3(-1.75, 0, -1.75)]:
		_block(Vector3(0.24, 20, 0.24), at + face + Vector3.UP * 34, neon)
	_block(Vector3(0.3, 0.3, 0.3), at + Vector3.UP * 56, neon)


func _sign(text: String, at: Vector3, color: Color, size: int, turned := 0.0) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.outline_size = 0
	label.pixel_size = 0.006
	label.modulate = color * 1.6
	label.position = at
	label.rotation.y = turned
	add_child(label)
	return label


# Decoration only: no collision.
func _block(size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var block := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	block.mesh = mesh
	block.material_override = material
	block.position = at
	add_child(block)
	return block


func _tower(size: Vector3, at: Vector3) -> void:
	var body := solid(size, at + Vector3.UP * size.y / 2.0, _walls)
	var visual: MeshInstance3D = body.get_child(1)
	var number := _rng.randf() * 100.0
	var hue := _rng.randf_range(0.45, 0.62)
	visual.set_instance_shader_parameter("seed", number)
	visual.set_instance_shader_parameter("tint", Color.from_hsv(hue, 0.5, 1.0))
	var block := roundi(at.z / PITCH + 2.0) * GRID + roundi(at.x / PITCH + 2.0)
	_plans.get_or_add(block, []).append_array([Color(at.x, at.z, size.x / 2.0, size.z / 2.0), Color(at.y, at.y + size.y, number, hue)])


func _car(at: Vector3) -> void:
	var paint: Color = PAINTS[_trim.randi() % PAINTS.size()]
	var place := Transform3D(Basis(Vector3.UP, PI * (_trim.randi() % 2)), at)
	solid(Vector3(4.2, 0.9, 1.8), at + Vector3.UP * 0.55)
	if _trim.randf() < 0.3:
		Street.van(_detail, place, paint)
		solid(Vector3(3.6, 1.0, 1.7), place * Vector3(-0.3, 1.45, 0))
	else:
		Street.car(_detail, place, paint)
		solid(Vector3(2.2, 0.6, 1.6), at + Vector3.UP * 1.25)


func _build_lamps() -> void:
	_detail = Shape.new()
	for x in GRID + 1:
		for y in GRID + 1:
			var at := Vector3((x - 2.5) * PITCH, 6.0, (y - 2.5) * PITCH)
			at = at.clamp(Vector3(-HALF + 2, 0, -HALF + 2), Vector3(HALF - 2, 9, HALF - 2))
			# The pole stands on the pavement and reaches over the crossing.
			var inward := Vector3(-signf(at.x), 0, -signf(at.z)) * 3.9
			if absf(at.x) > HALF - 3.0 or absf(at.z) > HALF - 3.0:
				inward = Vector3(signf(at.x) * 1.0 if absf(at.x) > HALF - 3.0 else 0.0, 0, signf(at.z) * 1.0 if absf(at.z) > HALF - 3.0 else 0.0)
			_lamp(at, Vector3(at.x, 0, at.z) + inward)
	_finish_detail()


func _lamp(at: Vector3, foot: Vector3) -> void:
	Street.lamp(_detail, foot, at)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("ffc07a")
	lamp.light_energy = 6.5
	lamp.omni_range = LAMP_RANGE
	lamp.omni_attenuation = 1.3
	lamp.shadow_blur = 1.5
	lamp.shadow_enabled = true
	lamp.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 90.0
	lamp.distance_fade_length = 20.0
	lamp.distance_fade_shadow = 26.0
	lamp.position = at
	add_child(lamp)
	lamps.append(lamp)
	var bulb := _block(Vector3(0.7, 0.03, 0.2), at + Vector3.UP * 0.085, _bulb)
	bulb.rotation.y = atan2(foot.z - at.z, at.x - foot.x)
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bulbs.append(bulb)


func _bake() -> void:
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	mesh.agent_radius = 0.5
	mesh.agent_height = 1.75
	mesh.agent_max_climb = 0.25
	mesh.filter_baking_aabb = AABB(Vector3(-HALF - 1, -1, -HALF - 1), Vector3(HALF * 2 + 2, 3.5, HALF * 2 + 2))
	navigation_mesh = mesh
	bake_navigation_mesh(false)
