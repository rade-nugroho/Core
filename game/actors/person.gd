extends CharacterBody3D

# Someone who is not fighting. Only the target of a "shoot" choice can be shot.
signal shot

const Body := preload("res://actors/body.gd")

var title := ""
var target_hint := ""
var wander: Array[Vector3] = []
var can_fall := func() -> bool: return true

var _body: Node3D
var _agent: NavigationAgent3D
var _scared := 0.0
var _down := false


func setup(name_text: String, cloth: Color, armed := false, ghost := false) -> void:
	title = name_text
	collision_layer = 0 if ghost else 4
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	_body = Body.new()
	add_child(_body)
	_body.build(cloth, Color.WHITE if ghost else Color("7fb2c9"), armed, ghost)
	if not wander.is_empty():
		_agent = NavigationAgent3D.new()
		_agent.target_desired_distance = 1.5
		add_child(_agent)


func is_protected() -> bool:
	return target_hint.is_empty()


func take_hit(_damage: float, at: Vector3, _from: Vector3) -> void:
	if _down or is_protected() or not can_fall.call():
		return
	_down = true
	collision_layer = 0
	_body.fall()
	Sfx.play_at("hurt", at)
	shot.emit()


func hear(at: Vector3, reach: float) -> void:
	if not wander.is_empty() and global_position.distance_to(at) < reach:
		_scared = 8.0


func _physics_process(delta: float) -> void:
	if _agent == null or _down:
		return
	if _scared > 0.0:
		_scared -= delta
		_body.cower()
		if _scared <= 0.0:
			_body.rotation.x = 0.0
		return
	if _agent.is_navigation_finished():
		_agent.target_position = wander.pick_random()
	var step := _agent.get_next_path_position() - global_position
	step.y = 0.0
	velocity = step.normalized() * 1.3 if step.length() > 0.05 else Vector3.ZERO
	if velocity.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-velocity.x, -velocity.z), delta * 6.0)
	_body.animate(velocity.length(), delta)
	velocity.y = -2.0
	move_and_slide()
