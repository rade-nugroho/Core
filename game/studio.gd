extends Node3D

# A turntable for looking at the game's models and at how they are drawn.
const Body := preload("res://actors/body.gd")
const Rifle := preload("res://actors/rifle.gd")
const Shape := preload("res://world/shape.gd")
const Looks := preload("res://world/looks.gd")
const Street := preload("res://world/street.gd")
const ThreeLights := preload("res://actors/three_lights.gd")
const Enemy := preload("res://actors/enemy.gd")
const Hud := preload("res://ui/hud.gd")
const MODELS := ["Tentara Ironmark", "Tentara Morn", "Hollowed", "Warga berjaket", "Warga bermantel", "Warga berpayung", "Warga rambut panjang", "Warga bertudung", "Warden", "Senapan", "Mobil", "Van", "Truk konvoi"]
const VIEWS := ["Hasil akhir", "UV checker", "Normal map (tangent space)", "Roughness (GGX)"]
const STEP := 0.22

var surface: ShaderMaterial
var body: Node3D
var lights: Node3D

var _stand := Node3D.new()
var _camera := Camera3D.new()
var _lens := CameraAttributesPractical.new()
var _wire := ShaderMaterial.new()
var _bones := MeshInstance3D.new()
var _step: StaticBody3D
var _options := VBoxContainer.new()
var _yaw := 0.5
var _tilt := 0.08
var _distance := 3.0
var _goal := Vector3.UP
var _speed := 0.0
var _wired := false
var _view := 0
var _close_up := false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_wire.shader = preload("res://ui/wireframe.gdshader")
	_build_stage()
	_build_panel()
	show_model(0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_yaw -= event.relative.x * 0.007
		_tilt = clampf(_tilt + event.relative.y * 0.005, -0.1, 1.2)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distance = maxf(_distance * 0.92, 0.45)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distance = minf(_distance * 1.08, 14.0)
	elif event.is_action_pressed("pause"):
		leave()


func _physics_process(delta: float) -> void:
	if body:
		body.animate(_speed, delta)


func _process(_delta: float) -> void:
	var out := Vector3(sin(_yaw) * cos(_tilt), sin(_tilt), cos(_yaw) * cos(_tilt))
	_camera.look_at_from_position(_goal + out * _distance, _goal)
	_lens.dof_blur_far_distance = _distance + 0.35
	_lens.dof_blur_near_distance = maxf(_distance - 0.3, 0.05)
	if _bones.visible and body:
		_draw_bones()


func leave() -> void:
	get_tree().change_scene_to_file("res://main.tscn")


func show_model(index: int) -> void:
	for child in _stand.get_children():
		_stand.remove_child(child)
		child.queue_free()
	body = null
	_distance = 3.0
	_goal = Vector3(0, 0.95, 0)
	if index < 9:
		body = Body.new()
		_stand.add_child(body)
		var team := []
		if index < 3:
			team = Enemy.TEAMS[["Ironmark", "Morn", "Hollowed"][index]]
			body.build(team[0], team[1], "hollow" if index == 2 else "soldier")
		elif index == 8:
			body.build(Color("aeb6c4"), Color.WHITE, "ghost")
		else:
			body.build(Color.from_hsv(0.08 * index, 0.3, 0.5), Color("7fb2c9"), ["jacket", "coat", "umbrella", "long", "hood"][index - 3])
	else:
		var s := Shape.new()
		var model := MeshInstance3D.new()
		match index:
			9:
				model.mesh = Rifle.mesh()
				model.position.y = 1.0
				_distance = 1.1
				_goal = Vector3(0, 1.0, -0.15)
			10:
				Street.car(s, Transform3D.IDENTITY, Color("7d1f24"))
				_distance = 6.0
			11:
				Street.van(s, Transform3D.IDENTITY, Color("8f9499"))
				_distance = 6.5
			12:
				Street.truck(s, Vector3(0, 0, 0.8), Color("ff8a4c"))
				_distance = 11.0
				_goal.y = 1.4
		if index > 9:
			model.mesh = s.mesh()
		_stand.add_child(model)
	_light_for(1.0 if index < 10 else 2.6)
	_dress()
	_fill_options()


# The same three lights, pulled back and made stronger for bigger models.
func _light_for(size: float) -> void:
	lights.scale = Vector3.ONE * size
	lights.key.light_energy = 5.0 * size * size
	lights.rim.light_energy = 6.0 * size * size
	lights.fill.light_energy = 1.1 * size * size
	lights.key.spot_range = 9.0 * size
	lights.rim.spot_range = 9.0 * size
	lights.fill.omni_range = 7.0 * size


## Applies the chosen view to every part of the model.
func _dress() -> void:
	for part: MeshInstance3D in _stand.find_children("*", "MeshInstance3D", true, false):
		part.layers = 1 | Body.CHARACTER_LAYER
		part.material_overlay = _wire if _wired else null
		if body == null:
			part.material_override = surface
		for material in _materials(part):
			material.set_shader_parameter("view", _view)


# People share their materials with the game, so the view is put back when the studio closes.
func _materials(part: MeshInstance3D) -> Array:
	var found := [part.material_override]
	for i in part.get_surface_override_material_count():
		found.append(part.get_surface_override_material(i))
	return found.filter(func(material: Material) -> bool: return material is ShaderMaterial)


func _build_stage() -> void:
	surface = Looks.surface(0.15)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("1c222c")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("5b7194")
	environment.ambient_light_energy = 0.7
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.5
	environment.ssao_enabled = true
	environment.ssr_enabled = true
	environment.glow_enabled = true
	environment.glow_intensity = 0.6
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	_lens.dof_blur_amount = 0.08
	_lens.dof_blur_far_transition = 2.5
	_lens.dof_blur_near_transition = 0.4
	_camera.attributes = _lens
	_camera.fov = 42.0
	_camera.near = 0.02
	add_child(_camera)
	_camera.make_current()
	var ground := _slab(Vector3(14, 0.2, 14), Vector3(0, -0.1, 0), Color("2a2f38"), 0.3)
	ground.name = "Ground"
	for i in 7:
		_slab(Vector3(0.5, 3.0 + (i * 7 % 4) * 0.6, 0.5), Vector3(-6.0 + i * 2.0, 1.5, -5.5), Color("1b2029"), 0.5)
	_step = _slab(Vector3(0.24, STEP, 0.5), Vector3(0.2, STEP / 2.0, 0.0), Color("8a8c8e"), 0.8)
	_show_step(false)
	lights = ThreeLights.new(Color("58a6ff"))
	lights.rotation.y = PI
	add_child(lights)
	for light: Light3D in [lights.key, lights.fill, lights.rim]:
		light.light_cull_mask = 0xFFFFF
	_stand.rotation.y = PI
	add_child(_stand)
	var line := StandardMaterial3D.new()
	line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line.albedo_color = Color("ffb54d")
	line.no_depth_test = true
	_bones.mesh = ImmediateMesh.new()
	_bones.material_override = line
	_bones.visible = false
	add_child(_bones)


func _slab(size: Vector3, at: Vector3, color: Color, rough: float) -> StaticBody3D:
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	slab.add_child(shape)
	var visual := MeshInstance3D.new()
	var s := Shape.new()
	s.paint(color, rough)
	s.box(size, Vector3.ZERO, 0.01)
	visual.mesh = s.mesh()
	visual.material_override = Looks.surface(0.3)
	slab.add_child(visual)
	slab.position = at
	add_child(slab)
	return slab


func _show_step(on: bool) -> void:
	_step.visible = on
	_step.collision_layer = 1 if on else 0


func _draw_bones() -> void:
	var lines: ImmediateMesh = _bones.mesh
	lines.clear_surfaces()
	lines.surface_begin(Mesh.PRIMITIVE_LINES)
	var skeleton: Skeleton3D = body.skeleton()
	for bone in skeleton.get_bone_count():
		var at := skeleton.global_transform * skeleton.get_bone_global_pose(bone)
		for axis in 3:
			lines.surface_add_vertex(at.origin - at.basis[axis] * 0.018)
			lines.surface_add_vertex(at.origin + at.basis[axis] * 0.018)
		if skeleton.get_bone_parent(bone) >= 0:
			lines.surface_add_vertex(at.origin)
			lines.surface_add_vertex(skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).origin)
	lines.surface_end()


func _build_panel() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", Hud.panel_style(0.72))
	frame.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	frame.custom_minimum_size.x = 330
	layer.add_child(frame)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 5)
	scroll.add_child(box)
	_label(box, "Studio 3D", 28, Hud.TEXT)
	var back := Button.new()
	back.text = "Kembali"
	back.pressed.connect(leave)
	box.add_child(back)
	_label(box, "Seret untuk memutar, gulir untuk mendekat.", 13, Hud.DIM)
	_choice(box, MODELS, func(index: int) -> void: show_model(index))
	_choice(box, VIEWS, func(index: int) -> void:
		_view = index
		show_model_again())
	_switch(box, "Wireframe overlay", false, func(on: bool) -> void:
		_wired = on
		_dress())
	_label(box, "Cahaya tiga titik", 14, Hud.GOLD)
	_switch(box, "Key", true, func(on: bool) -> void: lights.key.visible = on)
	_switch(box, "Fill", true, func(on: bool) -> void: lights.fill.visible = on)
	_switch(box, "Rim", true, func(on: bool) -> void: lights.rim.visible = on)
	_switch(box, "Bayangan halus (PCF)", true, func(on: bool) -> void:
		RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if on else RenderingServer.SHADOW_QUALITY_HARD))
	_switch(box, "Depth of field", false, func(on: bool) -> void:
		_lens.dof_blur_far_enabled = on
		_lens.dof_blur_near_enabled = on)
	box.add_child(_options)


func _exit_tree() -> void:
	_view = 0
	_dress()
	RenderingServer.positional_soft_shadow_filter_set_quality(ProjectSettings.get_setting("rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality"))


# Returning to the finished view needs the model's own materials, so it is rebuilt.
func show_model_again() -> void:
	var picker: OptionButton = find_child("Model", true, false)
	show_model(picker.selected if picker else 0)


# Options that only make sense for people.
func _fill_options() -> void:
	for child in _options.get_children():
		_options.remove_child(child)
		child.queue_free()
	_speed = 0.0
	_bones.visible = false
	_show_step(false)
	if body == null:
		return
	body.mood = {}
	_label(_options, "Gerak", 14, Hud.GOLD)
	_slide(_options, "Kecepatan", 5.0, func(value: float) -> void: _speed = value)
	_switch(_options, "Tulang (linear blend skinning)", false, func(on: bool) -> void: _bones.visible = on)
	_switch(_options, "Undakan di bawah satu kaki", false, _show_step)
	_switch(_options, "IK kaki dua tulang", true, func(on: bool) -> void: body.foot_ik = on)
	_switch(_options, "Angkat senjata", false, func(on: bool) -> void: body.raised = on)
	_label(_options, "Blendshape wajah", 14, Hud.GOLD)
	_switch(_options, "Dekati wajah", _close_up, _look_close)
	for i in Body.EXPRESSIONS.size():
		var name: String = Body.EXPRESSIONS[i]
		_slide(_options, ["Kedip", "Rahang", "Senyum", "Marah"][i], 1.0, func(value: float) -> void: body.mood[name] = value)
	_label(_options, "Bentuk wajah", 14, Hud.GOLD)
	for i in Body.FACES.size():
		var index: int = body._face.find_blend_shape_by_name(Body.FACES[i])
		_slide(_options, ["Lebar", "Hidung", "Lembut", "Berisi", "Tua"][i], 1.0, func(value: float) -> void: body._face.set_blend_shape_value(index, value))
	_look_close(_close_up)


func _look_close(on: bool) -> void:
	_close_up = on
	_goal = Vector3(0, 1.6, 0) if on else Vector3(0, 0.95, 0)
	_distance = 0.8 if on else 3.0


func _label(box: Container, text: String, size: int, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	box.add_child(label)


func _choice(box: Container, items: Array, picked: Callable) -> void:
	var choice := OptionButton.new()
	choice.name = "Model" if items == MODELS else "View"
	for item: String in items:
		choice.add_item(item)
	choice.item_selected.connect(picked)
	box.add_child(choice)


func _switch(box: Container, text: String, on: bool, changed: Callable) -> void:
	var button := CheckButton.new()
	button.text = text
	button.button_pressed = on
	button.add_theme_font_size_override("font_size", 14)
	button.toggled.connect(changed)
	box.add_child(button)


func _slide(box: Container, text: String, most: float, changed: Callable) -> void:
	var row := HBoxContainer.new()
	box.add_child(row)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 90
	label.add_theme_font_size_override("font_size", 14)
	row.add_child(label)
	var slider := HSlider.new()
	slider.max_value = most
	slider.step = most / 50.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(changed)
	row.add_child(slider)
