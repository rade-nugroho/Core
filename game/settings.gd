extends Node

# The 3D picture is drawn with at most this many lines, then enlarged, unless full resolution is on.
const LINES := 1080.0
const PATH := "user://settings.cfg"
const KEYS := {
	"forward": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D,
	"sprint": KEY_SHIFT, "crouch": KEY_C, "jump": KEY_SPACE, "reload": KEY_R,
	"heal": KEY_H, "interact": KEY_E, "scan": KEY_Q, "warden": KEY_F,
	"trace": KEY_TAB, "pause": KEY_ESCAPE,
}
const BUTTONS := {"fire": MOUSE_BUTTON_LEFT, "aim": MOUSE_BUTTON_RIGHT}

var sensitivity := 0.5
var volume := 0.8
var fullscreen := false
var ray_tracing := true
var depth_of_field := true
var full_resolution := false


func _ready() -> void:
	for action in KEYS:
		var event := InputEventKey.new()
		event.physical_keycode = KEYS[action]
		_bind(action, event)
	for action in BUTTONS:
		var event := InputEventMouseButton.new()
		event.button_index = BUTTONS[action]
		_bind(action, event)
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		sensitivity = clampf(float(file.get_value("play", "sensitivity", sensitivity)), 0.1, 1.0)
		volume = clampf(float(file.get_value("play", "volume", volume)), 0.0, 1.0)
		fullscreen = bool(file.get_value("play", "fullscreen", fullscreen))
		ray_tracing = bool(file.get_value("play", "ray_tracing", ray_tracing))
		full_resolution = bool(file.get_value("play", "full_resolution", full_resolution))
		depth_of_field = bool(file.get_value("play", "depth_of_field", depth_of_field))
	get_tree().root.size_changed.connect(_fit)
	apply()


func apply() -> void:
	_fit()
	AudioServer.set_bus_volume_db(0, linear_to_db(volume))
	AudioServer.set_bus_mute(0, volume <= 0.0)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


func _fit() -> void:
	var window := get_tree().root
	window.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	window.scaling_3d_scale = 1.0 if full_resolution else minf(1.0, LINES / maxf(window.size.y, 1.0))


func save() -> void:
	apply()
	var file := ConfigFile.new()
	file.set_value("play", "sensitivity", sensitivity)
	file.set_value("play", "volume", volume)
	file.set_value("play", "fullscreen", fullscreen)
	file.set_value("play", "ray_tracing", ray_tracing)
	file.set_value("play", "depth_of_field", depth_of_field)
	file.set_value("play", "full_resolution", full_resolution)
	var error := file.save(PATH)
	if error != OK:
		push_warning("Pengaturan gagal disimpan: %s" % error_string(error))


func _bind(action: String, event: InputEvent) -> void:
	InputMap.add_action(action)
	InputMap.action_add_event(action, event)
