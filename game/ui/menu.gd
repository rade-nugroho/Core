extends CanvasLayer

signal chosen(what: String)

const Hud := preload("res://ui/hud.gd")
const CONTROLS := [
	["W A S D", "bergerak"], ["Shift", "lari"], ["C", "jongkok, lebih sulit terlihat"], ["Spasi", "lompat"],
	["Klik kiri", "tembak, atau pukul saat magasin kosong"], ["Klik kanan", "bidik"], ["R", "isi ulang"], ["H", "balut luka"],
	["E (tahan)", "gunakan, bicara, atau memilih"], ["Q (tahan)", "pindai dengan implan"], ["F", "biarkan Warden membantu"],
	["Tab (tahan)", "jejak keputusanmu"], ["Esc", "jeda"],
]

var _page := MarginContainer.new()
var _back := ""


func _ready() -> void:
	layer = 10
	process_mode = PROCESS_MODE_ALWAYS
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.add_theme_constant_override("margin_left", 96)
	_page.add_theme_constant_override("margin_right", 96)
	_page.add_theme_constant_override("margin_top", 64)
	_page.add_theme_constant_override("margin_bottom", 48)
	add_child(_page)
	close()


func close() -> void:
	visible = false
	_empty()


func title(world: int, can_continue: bool, notice := "") -> void:
	var box := _open()
	_text(box, "CORE", 92, Hud.TEXT)
	_text(box, "Kalau tanganmu yang menembak tapi bukan kamu yang memutuskan, itu salah siapa?", 18, Hud.DIM)
	_gap(box, 26)
	if can_continue:
		_button(box, "Lanjutkan dunia %d" % world, "continue")
	_button(box, "Masuk ke dunia %d" % world if not can_continue else "Ulangi dunia %d dari awal" % world, "new")
	_button(box, "Kendali", "controls:title")
	_button(box, "Studio 3D", "studio")
	_button(box, "Pengaturan", "settings:title")
	_button(box, "Keluar", "quit")
	if notice:
		_gap(box, 12)
		_text(box, notice, 16, Hud.RED)
	_focus(box)


func pause(notice := "") -> void:
	var box := _open(0.78)
	_text(box, "Jeda", 48, Hud.TEXT)
	if notice:
		_text(box, notice, 16, Hud.RED)
	_gap(box, 16)
	_button(box, "Lanjut", "resume")
	_button(box, "Kendali", "controls:pause")
	_button(box, "Pengaturan", "settings:pause")
	_button(box, "Simpan dan ke layar judul", "title")
	_focus(box)


func controls(back: String) -> void:
	var box := _open(0.78)
	_text(box, "Kendali", 40, Hud.TEXT)
	var table := GridContainer.new()
	table.columns = 2
	table.add_theme_constant_override("h_separation", 36)
	box.add_child(table)
	for row: Array in CONTROLS:
		_text(table, row[0], 18, Hud.GOLD, false)
		_text(table, row[1], 18, Hud.TEXT, false)
	_gap(box, 10)
	_button(box, "Kembali", back)
	_focus(box)


func settings(back: String) -> void:
	var box := _open(0.78)
	_text(box, "Pengaturan", 40, Hud.TEXT)
	_slider(box, "Kepekaan mouse", Settings.sensitivity, 0.1, func(value: float) -> void: Settings.sensitivity = value)
	_slider(box, "Volume", Settings.volume, 0.0, func(value: float) -> void:
		Settings.volume = value
		Settings.apply())
	_check(box, "Layar penuh", Settings.fullscreen, func(on: bool) -> void: Settings.fullscreen = on)
	_check(box, "Resolusi penuh (lebih berat)", Settings.full_resolution, func(on: bool) -> void: Settings.full_resolution = on)
	_check(box, "Pantulan ray tracing di jalan basah", Settings.ray_tracing, func(on: bool) -> void: Settings.ray_tracing = on)
	_check(box, "Fokus kamera (depth of field)", Settings.depth_of_field, func(on: bool) -> void: Settings.depth_of_field = on)
	_gap(box, 10)
	_button(box, "Simpan dan kembali", "saved:" + back)
	_focus(box)


func ending(world: int, name: String, text: String, echoes: Array, notice := "") -> void:
	var box := _open(0.9)
	_text(box, "Dunia %d: %s" % [world, name], 42, Hud.GOLD)
	_text(box, text, 22, Hud.TEXT)
	_gap(box, 8)
	_text(box, "Yang tersisa dari dunia ini:", 16, Hud.DIM)
	for echo in echoes:
		_text(box, echo, 16, Hud.TEXT)
	_gap(box, 12)
	if notice:
		_text(box, notice, 16, Hud.RED)
	_button(box, "Masuk ke dunia %d" % (world + 1), "new")
	_button(box, "Ke layar judul", "title")
	_focus(box)


func _open(dark := 0.35) -> VBoxContainer:
	_empty()
	visible = true
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.015, 0.03, dark)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	move_child(shade, 0)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	_page.add_child(box)
	return box


func _empty() -> void:
	for child in _page.get_children():
		_page.remove_child(child)
		child.queue_free()
	for child in get_children():
		if child != _page:
			remove_child(child)
			child.queue_free()


func _text(box: Container, text: String, font: int, color: Color, wrap := true) -> void:
	var label := Label.new()
	label.text = text
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font)
	label.add_theme_color_override("font_color", color)
	box.add_child(label)


func _gap(box: VBoxContainer, height: int) -> void:
	var space := Control.new()
	space.custom_minimum_size.y = height
	box.add_child(space)


func _button(box: VBoxContainer, text: String, what: String) -> void:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(360, 44)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.add_theme_font_size_override("font_size", 19)
	button.add_theme_stylebox_override("normal", Hud.panel_style(0.5))
	button.pressed.connect(func() -> void:
		Sfx.play("click")
		chosen.emit(what))
	box.add_child(button)


func _check(box: VBoxContainer, text: String, on: bool, changed: Callable) -> void:
	var check := CheckButton.new()
	check.text = text
	check.button_pressed = on
	check.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	check.toggled.connect(changed)
	box.add_child(check)


func _slider(box: VBoxContainer, text: String, value: float, lowest: float, changed: Callable) -> void:
	_text(box, text, 18, Hud.TEXT)
	var slider := HSlider.new()
	slider.min_value = lowest
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = value
	slider.custom_minimum_size = Vector2(360, 28)
	slider.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	slider.value_changed.connect(changed)
	box.add_child(slider)


func _focus(box: VBoxContainer) -> void:
	for child in box.get_children():
		if child is Button:
			child.grab_focus()
			return
