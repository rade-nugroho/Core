extends Control

const Story := preload("res://story.gd")
const SAVE_PATH := "user://multiverse.json"
const WHO_COLOR := Color("f2c14e")
const SPINE_COLOR := Color("ff7a6b")

var story: Story
var multiverse := {}

var _title := Label.new()
var _text := Label.new()
var _choices := VBoxContainer.new()
var _attention := Label.new()
var _status := Label.new()
var _tree := Tree.new()


func _ready() -> void:
	_build_ui()
	multiverse = _load_multiverse()
	_start_world()


func _start_world() -> void:
	story = Story.new(multiverse, randi())
	_tree.clear()
	_tree.create_item()
	_show_turn()


func _choose(index: int) -> void:
	var turn := story.turn
	var root := story.act(index)
	_add_node(_tree.get_root(), root, "Giliran %d, kamu: " % turn)
	if story.is_over():
		_show_ending()
	else:
		_show_turn()


func _show_turn() -> void:
	_title.text = "Dunia %d, giliran %d dari %d" % [story.world, story.turn, Story.TURNS]
	_text.text = story.situation.text
	var labels: Array = story.situation.actions.map(func(action: Dictionary) -> String: return action.text)
	_set_choices(labels, _choose)
	_show_attention()


func _show_ending() -> void:
	var ending := story.ending()
	_title.text = "Dunia %d selesai: %s" % [story.world, ending]
	_text.text = Story.Data.ENDINGS[ending].text
	multiverse = story.to_multiverse()
	_save_multiverse()
	_set_choices(["Masuk ke dunia berikutnya"], func(_index: int) -> void: _start_world())
	_show_attention()


func _show_attention() -> void:
	var shares := story.attention()
	var names := shares.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return shares[a] > shares[b])
	var lines: Array[String] = ["Yang paling memperhatikanmu:"]
	for who in names.slice(0, 5):
		if shares[who] > 0.0:
			lines.append("%s  %d%%" % [who, roundi(shares[who] * 100.0)])
	if lines.size() == 1:
		lines.append("Belum ada.")
	_attention.text = "\n".join(lines)


func _set_choices(labels: Array, on_pressed: Callable) -> void:
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	for i in labels.size():
		var button := Button.new()
		button.text = labels[i]
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size.y = 52
		button.pressed.connect(on_pressed.bind(i))
		_choices.add_child(button)
	_choices.get_child(0).grab_focus()


func _add_node(parent: TreeItem, node: Dictionary, prefix := "") -> void:
	var item := _tree.create_item(parent)
	item.set_text(0, prefix + node.text)
	item.set_autowrap_mode(0, TextServer.AUTOWRAP_WORD_SMART)
	if node.has("spine"):
		item.set_custom_color(0, SPINE_COLOR)
	elif prefix:
		item.set_custom_color(0, WHO_COLOR)
	for child in node.children:
		_add_node(item, child)
	_tree.scroll_to_item(item)


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color("14171c")
	background.set_anchors_preset(PRESET_FULL_RECT)
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	margin.add_child(columns)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 420
	left.add_theme_constant_override("separation", 18)
	columns.add_child(left)

	_title.add_theme_font_size_override("font_size", 24)
	_text.add_theme_font_size_override("font_size", 18)
	_choices.add_theme_constant_override("separation", 10)
	_status.add_theme_color_override("font_color", SPINE_COLOR)
	for label: Label in [_title, _text, _status]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for control: Control in [_title, _text, _choices, _attention, _status]:
		left.add_child(control)

	_tree.hide_root = true
	_tree.size_flags_horizontal = SIZE_EXPAND_FILL
	_tree.add_theme_constant_override("v_separation", 8)
	columns.add_child(_tree)


func _load_multiverse() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if data is Dictionary:
		return data
	# Keep the unreadable file instead of overwriting it at the next save.
	DirAccess.rename_absolute(SAVE_PATH, SAVE_PATH + ".rusak")
	_status.text = "Simpanan lama tidak terbaca, jadi disisihkan. Mulai dari dunia 1."
	return {}


func _save_multiverse() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		_status.text = "Dunia ini gagal disimpan: %s" % error_string(FileAccess.get_open_error())
		return
	file.store_string(JSON.stringify(multiverse))
