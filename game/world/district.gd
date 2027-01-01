extends NavigationRegion3D

# One sealed district of Oskarn: a 5x5 grid of blocks. The layout never changes, so players learn it.
const Sites := preload("res://world/sites.gd")
const BLOCK := 26.0
const PITCH := 36.0
const GRID := 5
const HALF := GRID * PITCH / 2.0
const START := Vector3(0, 0.1, PITCH / 2.0)
const LAMP_RANGE := 15.0

var lamps: Array[OmniLight3D] = []

var _walls := ShaderMaterial.new()
var _metal := StandardMaterial3D.new()
var _rng := RandomNumberGenerator.new()
var _sun := DirectionalLight3D.new()
var _bulbs: Array[MeshInstance3D] = []
var _bulb := StandardMaterial3D.new()


func _ready() -> void:
	_rng.seed = 112
	_walls.shader = preload("res://world/building.gdshader")
	_metal.albedo_color = Color("23272f")
	_metal.metallic = 0.6
	_metal.roughness = 0.45
	_bulb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bulb.albedo_color = Color(2.4, 1.8, 1.15)
	_build_sky()
	_build_ground()
	_build_blocks()
	_build_lamps()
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
	_walls.set_shader_parameter("power", 1.0 if on else 0.0)
	for i in lamps.size():
		_switch(i, on)


func cut_lamps(around: Vector3, radius: float) -> void:
	for i in lamps.size():
		if lamps[i].global_position.distance_to(around) < radius:
			_switch(i, false)


func _switch(index: int, on: bool) -> void:
	lamps[index].visible = on
	_bulbs[index].visible = on


func solid(size: Vector3, at: Vector3, material: Material, parent: Node3D = self) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	visual.mesh = mesh
	visual.material_override = material
	body.add_child(visual)
	body.position = at
	parent.add_child(body)
	return body


func _build_sky() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("0b1018")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("5f7390")
	environment.ambient_light_energy = 0.95
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.55
	environment.glow_enabled = true
	environment.glow_intensity = 0.7
	environment.glow_bloom = 0.08
	environment.ssao_enabled = true
	environment.ssr_enabled = true
	environment.ssr_max_steps = 48
	environment.fog_enabled = true
	environment.fog_light_color = Color("1b2738")
	environment.fog_density = 0.011
	environment.volumetric_fog_enabled = true
	environment.volumetric_fog_density = 0.014
	environment.volumetric_fog_albedo = Color("a9bbd6")
	environment.volumetric_fog_length = 70.0
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	_sun.light_color = Color("7f9cc9")
	_sun.light_energy = 0.55
	_sun.rotation_degrees = Vector3(-62, 35, 0)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 70.0
	add_child(_sun)


func _build_ground() -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://world/ground.gdshader")
	solid(Vector3(HALF * 2 + 20, 1, HALF * 2 + 20), Vector3(0, -0.5, 0), material)
	var wall := StandardMaterial3D.new()
	wall.albedo_color = Color("1a1e26")
	wall.roughness = 0.9
	for side in [-1.0, 1.0]:
		solid(Vector3(HALF * 2 + 8, 18, 3), Vector3(0, 9, side * (HALF + 2.5)), wall)
		solid(Vector3(3, 18, HALF * 2 + 8), Vector3(side * (HALF + 2.5), 9, 0), wall)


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
	var alley := 3.4
	var width := (BLOCK - alley) / 2.0
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var height := _rng.randf_range(11.0, 30.0)
			var at := middle + Vector3(sx, 0, sz) * (width + alley) / 2.0
			_tower(Vector3(width, height, width), at)
			if _rng.randf() < 0.5:
				_tower(Vector3(width * 0.55, 6.0, width * 0.55), at + Vector3.UP * height)
	_shop_signs(middle)
	for i in 2:
		var side := middle + Vector3(_rng.randf_range(-9, 9), 0, (BLOCK / 2.0 + 1.6) * (1.0 if i else -1.0))
		_car(side)


const SHOPS := ["MIE 24 JAM", "IMPLAN BEKAS", "GADAI", "KLINIK GIGI", "TIDUR PER JAM", "SERVIS DRONE", "KOPI", "APOTEK", "TEH PANAS", "SEWA PAYUNG", "KUNCI DUPLIKAT", "MIMPI MURAH"]


func _shop_signs(middle: Vector3) -> void:
	for turn in 4:
		var away := Vector3.BACK.rotated(Vector3.UP, turn * PI / 2.0)
		var along := Vector3.RIGHT.rotated(Vector3.UP, turn * PI / 2.0)
		var color := Color.from_hsv([0.52, 0.93, 0.1, 0.36, 0.78][_rng.randi() % 5], 0.65, 1.0)
		var at := middle + away * (BLOCK / 2.0 + 0.12) + along * _rng.randf_range(3.5, 9.5) * (1.0 if _rng.randf() < 0.5 else -1.0) + Vector3.UP * 3.75
		var board := _block(Vector3(3.0, 0.62, 0.1), at, _metal)
		board.rotation.y = turn * PI / 2.0
		_sign(SHOPS[_rng.randi() % SHOPS.size()], at + away * 0.07, color, 64, turn * PI / 2.0)
		if turn % 2 == _rng.randi() % 2:
			var glow := OmniLight3D.new()
			glow.light_color = color
			glow.light_energy = 1.6
			glow.omni_range = 7.0
			glow.position = at + away * 1.1
			add_child(glow)


func _build_site(site: Dictionary) -> void:
	var middle := center(site.cell)
	_tower(Vector3(BLOCK, 15, 6), middle + Vector3(0, 0, -10))
	for side in [-1.0, 1.0]:
		solid(Vector3(0.5, 1.1, 9), middle + Vector3(side * 12.5, 0.55, 3), _metal)
		solid(Vector3(1.6, 1.25, 1.6), middle + Vector3(side * 8.0, 0.62, 5.0 - side * 2.0), _metal)
	solid(Vector3(4.5, 1.05, 0.7), middle + Vector3(0, 0.52, 7.5), _metal)
	if site.has("truck"):
		solid(Vector3(3.0, 2.7, 6.5), middle + Vector3(6.2, 1.5, -1.5), _metal)
		solid(Vector3(2.6, 2.0, 2.0), middle + Vector3(6.2, 1.1, 3.0), _metal)
	_neon_tower(site, middle + Vector3(11.0, 0, -10))
	_sign(site.name, middle + Vector3(0, 5.6, -6.85), site.color, 220)
	var glow := OmniLight3D.new()
	glow.light_color = site.color
	glow.light_energy = 3.0
	glow.omni_range = 16.0
	glow.position = middle + Vector3(0, 5.0, -2.5)
	add_child(glow)
	_lamp(middle + Vector3(-9, 5.5, 7))
	_lamp(middle + Vector3(9, 5.5, 7))


# Visible above the rooftops, so players can navigate without a map.
func _neon_tower(site: Dictionary, at: Vector3) -> void:
	_tower(Vector3(3, 44, 3), at)
	var neon := StandardMaterial3D.new()
	neon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	neon.albedo_color = site.color * 1.8
	neon.disable_fog = true
	for face in [Vector3(1.6, 0, 1.6), Vector3(-1.6, 0, 1.6), Vector3(1.6, 0, -1.6), Vector3(-1.6, 0, -1.6)]:
		var strip := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.3, 20, 0.3)
		strip.mesh = mesh
		strip.material_override = neon
		strip.position = at + face + Vector3.UP * 34
		add_child(strip)


func _sign(text: String, at: Vector3, color: Color, size: int, turned := 0.0) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.outline_size = 0
	label.pixel_size = 0.006
	label.modulate = color * 1.25
	label.position = at
	label.rotation.y = turned
	add_child(label)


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
	visual.set_instance_shader_parameter("seed", _rng.randf() * 100.0)
	visual.set_instance_shader_parameter("tint", Color.from_hsv(_rng.randf_range(0.45, 0.62), 0.5, 1.0))


func _car(at: Vector3) -> void:
	solid(Vector3(4.2, 0.9, 1.8), at + Vector3.UP * 0.55, _metal)
	solid(Vector3(2.2, 0.6, 1.6), at + Vector3.UP * 1.25, _metal)


func _build_lamps() -> void:
	for x in GRID + 1:
		for y in GRID + 1:
			var at := Vector3((x - 2.5) * PITCH, 6.0, (y - 2.5) * PITCH)
			_lamp(at.clamp(Vector3(-HALF + 2, 0, -HALF + 2), Vector3(HALF - 2, 9, HALF - 2)))


func _lamp(at: Vector3) -> void:
	var pole := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.12, at.y, 0.12)
	pole.mesh = mesh
	pole.material_override = _metal
	pole.position = Vector3(at.x, at.y / 2.0, at.z)
	add_child(pole)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("ffc98a")
	lamp.light_energy = 4.5
	lamp.omni_range = LAMP_RANGE
	lamp.omni_attenuation = 1.3
	lamp.position = at
	add_child(lamp)
	lamps.append(lamp)
	_block(Vector3(0.9, 0.12, 0.34), at + Vector3.UP * 0.12, _metal)
	_bulbs.append(_block(Vector3(0.7, 0.05, 0.22), at + Vector3.UP * 0.04, _bulb))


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
