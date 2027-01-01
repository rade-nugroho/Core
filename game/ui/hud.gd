extends CanvasLayer

const TEXT := Color("dfe6f0")
const DIM := Color("93a1b5")
const GOLD := Color("f2c14e")
const RED := Color("ff7a6b")
const DIRECTIONS := ["U", "TL", "T", "TG", "S", "BD", "B", "BL"]

var compass_broken := false

var _root := Control.new()
var _overlay := ShaderMaterial.new()
var _shade := ColorRect.new()
var _card := Label.new()
var _dot := Label.new()
var _prompt := Label.new()
var _bar := ProgressBar.new()
var _compass := Label.new()
var _line := Label.new()
var _status := Label.new()
var _feed := VBoxContainer.new()
var _dilemma := PanelContainer.new()
var _dilemma_text := Label.new()
var _trace := PanelContainer.new()
var _tree := Tree.new()
var _line_left := 0.0
var _wound := 0.0
var _glitch := 0.0
var _trance := 0.0
var _hit := Node2D.new()
var _hit_from := Vector3.ZERO
var _hit_left := 0.0


func _ready() -> void:
	layer = 5
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.shader = preload("res://ui/overlay.gdshader")
	var film := ColorRect.new()
	film.material = _overlay
	film.set_anchors_preset(Control.PRESET_FULL_RECT)
	film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(film)
	add_child(_root)
	_place(_dot, Control.PRESET_CENTER, 18, DIM)
	_dot.text = "·"
	_place(_prompt, Control.PRESET_CENTER, 18, TEXT, Vector2(0, 70))
	_place(_compass, Control.PRESET_CENTER_TOP, 17, DIM, Vector2(0, 20))
	_place(_line, Control.PRESET_CENTER_BOTTOM, 21, TEXT, Vector2(0, -96), 820)
	_place(_status, Control.PRESET_BOTTOM_LEFT, 17, TEXT, Vector2(28, -28))
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.custom_minimum_size = Vector2(220, 5)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_bar.position += Vector2(0, 104)
	_bar.visible = false
	_root.add_child(_bar)
	_feed.position = Vector2(28, 76)
	_feed.custom_minimum_size.x = 430
	_feed.add_theme_constant_override("separation", 8)
	_root.add_child(_feed)
	_build_dilemma()
	_build_trace()
	_build_hit()
	_shade.color = Color.BLACK
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.modulate.a = 0.0
	_root.add_child(_shade)
	_place(_card, Control.PRESET_CENTER, 26, TEXT, Vector2.ZERO, 860)


func _process(delta: float) -> void:
	_line_left -= delta
	_line.modulate.a = clampf(_line_left * 2.0, 0.0, 1.0)
	_glitch = move_toward(_glitch, 0.0, delta * 0.7)
	_overlay.set_shader_parameter("wound", _wound)
	_overlay.set_shader_parameter("glitch", _glitch)
	_overlay.set_shader_parameter("trance", _trance)


func say(text: String, seconds := 0.0, color := TEXT) -> void:
	_line.text = text
	_line.add_theme_color_override("font_color", color)
	_line_left = seconds if seconds > 0.0 else 2.5 + text.length() * 0.055


func glitch(amount := 1.0) -> void:
	_glitch = amount


## Points a red mark toward whoever just hurt the player.
func hit_from(at: Vector3) -> void:
	_hit_from = at
	_hit_left = 1.4
	glitch(0.35)


func set_trance(amount: float) -> void:
	_trance = amount


func show_player(player: CharacterBody3D, battery: float, targets: Dictionary) -> void:
	_wound = clampf(1.0 - player.health / 70.0, 0.0, 1.0)
	_dot.visible = player.active and not player.aiming
	_bar.visible = false
	_prompt.text = ""
	if player.looking_at:
		_prompt.text = "[Tahan E]  %s\n%s" % [player.looking_at.label, player.looking_at.action]
		_bar.visible = player.hold > 0.0
		_bar.value = player.hold / player.looking_at.hold_time
	elif targets.has("hint"):
		_prompt.text = targets.hint
	elif player.weapon_lowered:
		_prompt.text = "Dren menurunkan senjatanya."
	var notes: Array[String] = []
	if player.bleeding > 0.0 and player.healing <= 0.0:
		notes.append("Berdarah. [H] balut lukanya" if player.bandages > 0 else "Berdarah, perban habis")
	if player.healing > 0.0:
		notes.append("Membalut luka...")
	if player.reloading > 0.0:
		notes.append("Mengisi ulang...")
	elif player.ammo_shown > 0.0:
		notes.append("Magasin: %s, cadangan %d, perban %d" % [_fullness(player.loaded), player.mags.size(), player.bandages])
	if Input.is_action_pressed("scan") and player.active:
		notes.append("Implan %d%%" % roundi(battery))
	_status.text = "\n".join(notes)
	_hit_left -= get_process_delta_time()
	_hit.visible = _hit_left > 0.0
	_hit.modulate.a = clampf(_hit_left, 0.0, 1.0)
	_hit.position = _root.size / 2.0
	var local := player.to_local(_hit_from)
	_hit.rotation = atan2(local.x, -local.z)
	_compass.text = _heading(player.rotation.y)


func show_dilemma(text: String, options: Array) -> void:
	_dilemma_text.text = text + "\n\n" + "\n".join(options)
	_dilemma.visible = true


func hide_dilemma() -> void:
	_dilemma.visible = false


func add_consequence(text: String, depth: int, color := TEXT) -> void:
	var label := Label.new()
	label.text = ("↳ " if depth > 0 else "") + text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 430 - depth * 18
	label.size_flags_horizontal = Control.SIZE_SHRINK_END
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", color)
	_shadow(label)
	_feed.add_child(label)
	while _feed.get_child_count() > 7:
		var oldest := _feed.get_child(0)
		_feed.remove_child(oldest)
		oldest.queue_free()
	var tween := label.create_tween()
	label.modulate.a = 0.0
	tween.tween_property(label, "modulate:a", 1.0, 0.5)
	tween.tween_interval(11.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.5)
	tween.tween_callback(label.queue_free)


func clear() -> void:
	for child in _feed.get_children():
		child.queue_free()
	_tree.clear()
	_tree.create_item()
	_line_left = 0.0
	_wound = 0.0
	_trance = 0.0
	compass_broken = false
	hide_dilemma()
	_trace.visible = false


func record(node: Dictionary, prefix: String, parent: TreeItem = null) -> void:
	var item := _tree.create_item(parent if parent else _tree.get_root())
	item.set_text(0, prefix + node.text)
	item.set_autowrap_mode(0, TextServer.AUTOWRAP_WORD_SMART)
	item.set_custom_color(0, RED if node.has("spine") else (GOLD if prefix else TEXT))
	for child in node.children:
		record(child, "", item)


func show_trace(visible_now: bool) -> void:
	_trace.visible = visible_now
	var last := _tree.get_root()
	while last and last.get_child_count() > 0:
		last = last.get_child(-1)
	if visible_now and last:
		await get_tree().process_frame
		_tree.scroll_to_item(last)


## Black screen with one line of text at a time.
func cards(lines: Array, seconds := 3.4) -> void:
	await fade(1.0, 0.6)
	for text in lines:
		_card.text = text
		_card.modulate.a = 0.0
		var tween := create_tween()
		tween.tween_property(_card, "modulate:a", 1.0, 0.5)
		tween.tween_interval(seconds)
		tween.tween_property(_card, "modulate:a", 0.0, 0.5)
		await tween.finished
	_card.text = ""


func fade(to: float, seconds: float) -> void:
	var tween := create_tween()
	tween.tween_property(_shade, "modulate:a", to, seconds)
	await tween.finished


func _fullness(count: int) -> String:
	if count == 0:
		return "kosong"
	if count < 8:
		return "hampir habis"
	return "penuh" if count > 24 else "sekitar setengah"


func _heading(yaw: float) -> String:
	var turn := wrapf(-yaw / TAU, 0.0, 1.0) * 8.0
	if compass_broken:
		turn += sin(Time.get_ticks_msec() * 0.0011) * 2.5
	var middle := roundi(turn)
	var names: Array[String] = []
	for i in range(-2, 3):
		var name: String = DIRECTIONS[posmod(middle + i, 8)]
		names.append("[ %s ]" % name if i == 0 else name)
	return "     ".join(names)


func _place(label: Label, preset: Control.LayoutPreset, font: int, color: Color, offset := Vector2.ZERO, width := 0) -> void:
	label.add_theme_font_size_override("font_size", font)
	label.add_theme_color_override("font_color", color)
	_shadow(label)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if preset == Control.PRESET_BOTTOM_LEFT else HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if width:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = width
	label.grow_horizontal = Control.GROW_DIRECTION_END if preset == Control.PRESET_BOTTOM_LEFT else Control.GROW_DIRECTION_BOTH
	label.grow_vertical = Control.GROW_DIRECTION_BEGIN if preset in [Control.PRESET_BOTTOM_LEFT, Control.PRESET_CENTER_BOTTOM] else (Control.GROW_DIRECTION_END if preset == Control.PRESET_CENTER_TOP else Control.GROW_DIRECTION_BOTH)
	label.set_anchors_preset(preset)
	label.offset_left = offset.x - width / 2.0
	label.offset_right = offset.x + width / 2.0
	label.offset_top = offset.y
	label.offset_bottom = offset.y
	_root.add_child(label)


func _shadow(label: Label) -> void:
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_constant_override("shadow_outline_size", 5)


func _build_dilemma() -> void:
	_dilemma.add_theme_stylebox_override("panel", panel_style())
	_dilemma_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dilemma_text.custom_minimum_size.x = 340
	_dilemma_text.add_theme_font_size_override("font_size", 16)
	_dilemma.add_child(_dilemma_text)
	_dilemma.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_dilemma.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_dilemma.offset_right = -28
	_dilemma.offset_left = -28
	_dilemma.offset_top = 76
	_dilemma.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dilemma.visible = false
	_root.add_child(_dilemma)


func _build_trace() -> void:
	_trace.add_theme_stylebox_override("panel", panel_style(0.94))
	_trace.set_anchors_preset(Control.PRESET_FULL_RECT)
	_trace.offset_left = 120
	_trace.offset_right = -120
	_trace.offset_top = 60
	_trace.offset_bottom = -60
	_trace.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tree.hide_root = true
	_tree.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tree.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_tree.scroll_horizontal_enabled = false
	_trace.add_child(_tree)
	_trace.visible = false
	_root.add_child(_trace)


func _build_hit() -> void:
	var mark := Polygon2D.new()
	mark.polygon = PackedVector2Array([Vector2(-46, -128), Vector2(0, -150), Vector2(46, -128), Vector2(0, -138)])
	mark.color = RED
	_hit.add_child(mark)
	_hit.visible = false
	_root.add_child(_hit)


static func panel_style(alpha := 0.72) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.045, 0.07, alpha)
	style.border_color = Color(0.45, 0.6, 0.75, 0.35)
	style.border_width_left = 2
	style.set_content_margin_all(16)
	return style
