extends Node3D

# Three-point lighting: a warm key from the front, a cool fill from the other side, and a rim from behind.
# Lights only reach the character layer, so the set keeps its own light.
const Body := preload("res://actors/body.gd")

var key := SpotLight3D.new()
var fill := OmniLight3D.new()
var rim := SpotLight3D.new()


func _init(rim_color: Color) -> void:
	_place(key, Vector3(-1.5, 2.6, -2.2), Color("ffd9b0"), 3.2)
	_place(rim, Vector3(1.1, 2.5, 1.9), rim_color, 7.0)
	key.shadow_enabled = true
	key.shadow_blur = 1.5
	fill.light_color = Color("8fb4e8")
	fill.light_energy = 0.55
	fill.omni_range = 4.5
	fill.position = Vector3(2.0, 1.5, -1.6)
	fill.light_cull_mask = Body.CHARACTER_LAYER
	add_child(fill)


func _place(light: SpotLight3D, at: Vector3, color: Color, energy: float) -> void:
	light.light_color = color
	light.light_energy = energy
	light.spot_range = 5.5
	light.spot_angle = 32.0
	light.light_cull_mask = Body.CHARACTER_LAYER
	light.look_at_from_position(at, Vector3(0, 1.2, 0))
	add_child(light)
