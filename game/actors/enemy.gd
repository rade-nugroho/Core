extends CharacterBody3D

# Patrols, listens, looks, and tells its squad. A Hollowed has no gun and hunts by sound.
signal spotted(at: Vector3)
signal fell(at: Vector3)

enum State { PATROL, SEARCH, COMBAT, DEAD }

const Body := preload("res://actors/body.gd")
const SIGHT := 48.0
const VIEW := 0.45
const CALL_RADIUS := 34.0
const DAMAGE := 42.0
const TEAMS := {
	"Ironmark": [Color("4c4636"), Color("ff8a4c")],
	"Morn": [Color("34435a"), Color("58a6ff")],
	"Hollowed": [Color("5a615c"), Color("9be564")],
}

var player: CharacterBody3D
var bullets: Node3D
var route: Array[Vector3] = []
var hollowed := false
var state := State.PATROL
var awareness := 0.0
var marked := 0.0

var _health := 100.0
var _body: Node3D
var _agent := NavigationAgent3D.new()
var _known := Vector3.ZERO
var _lost := 0.0
var _wait := 0.0
var _burst := 0
var _gap := 1.0
var _steady := 0.0
var _leg := 0
var _next_attack := 0.0
var _outline: MeshInstance3D
var _rng := RandomNumberGenerator.new()


func setup(team: String) -> void:
	hollowed = team == "Hollowed"
	_rng.randomize()
	collision_layer = 4
	collision_mask = 1
	wall_min_slide_angle = 0.0
	add_to_group("enemies")
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	_body = Body.new()
	add_child(_body)
	_body.build(TEAMS[team][0], TEAMS[team][1], "hollow" if hollowed else "soldier")
	_agent.target_desired_distance = 1.2
	_agent.path_desired_distance = 0.8
	add_child(_agent)
	_build_outline(TEAMS[team][1])


func is_alive() -> bool:
	return state != State.DEAD


func take_hit(damage: float, at: Vector3, _from: Vector3) -> void:
	if state == State.DEAD:
		return
	var height := at.y - global_position.y
	_health -= damage * (3.0 if height > 1.48 else (0.6 if height < 0.75 else 1.0))
	Sfx.play_at("hurt", at, -4.0)
	if _health <= 0.0:
		_die()
	else:
		alert(player.global_position)


func hear(at: Vector3, reach: float) -> void:
	if state == State.DEAD or global_position.distance_to(at) > reach * (1.5 if hollowed else 1.0):
		return
	if state == State.COMBAT:
		if hollowed:
			_known = at
			_lost = 0.0
		return
	_known = at + Vector3(_rng.randf_range(-3, 3), 0, _rng.randf_range(-3, 3))
	_search()


func alert(at: Vector3) -> void:
	if state == State.DEAD:
		return
	_known = at
	_lost = 0.0
	if state != State.COMBAT:
		state = State.COMBAT
		_gap = _rng.randf_range(0.5, 1.1)
		_steady = 0.0
		if hollowed:
			Sfx.play_at("growl", global_position, 2.0)


## Forgets the player, used after the player goes down.
func calm() -> void:
	if state != State.DEAD:
		awareness = 0.0
		state = State.PATROL
		_go(route[_leg])


func sees_player() -> bool:
	if not player.active:
		return false
	var eye := global_position + Vector3.UP * 1.6
	var chest := player.global_position + Vector3.UP * (0.8 if player.crouching else 1.3)
	var to := chest - eye
	var reach: float = SIGHT * player.visibility() * (0.35 if hollowed else 1.0)
	if state == State.COMBAT and not hollowed:
		reach = SIGHT * 1.3
	if to.length() > reach:
		return false
	if state != State.COMBAT and to.length() > 2.5 and (-global_basis.z).dot(to.normalized()) < VIEW:
		return false
	var query := PhysicsRayQueryParameters3D.create(eye, chest, 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _physics_process(delta: float) -> void:
	marked = maxf(0.0, marked - delta)
	_outline.visible = marked > 0.0 and state != State.DEAD
	if state == State.DEAD:
		return
	var visible_now := sees_player()
	_notice(visible_now, delta)
	match state:
		State.PATROL:
			_patrol(delta)
		State.SEARCH:
			_look_around(delta)
		State.COMBAT:
			if hollowed:
				_chase(visible_now, delta)
			else:
				_engage(visible_now, delta)


func _notice(visible_now: bool, delta: float) -> void:
	if not visible_now:
		awareness = maxf(0.0, awareness - delta * 0.25)
		return
	var distance := global_position.distance_to(player.global_position)
	awareness = minf(1.0, awareness + delta * lerpf(3.2, 0.5, clampf(distance / SIGHT, 0.0, 1.0)) * player.visibility())
	if awareness >= 1.0:
		var first := state != State.COMBAT
		alert(player.global_position)
		if first and not hollowed:
			spotted.emit(player.global_position)
	elif awareness > 0.45 and state == State.PATROL:
		_known = player.global_position
		_search()


func _patrol(delta: float) -> void:
	if route.is_empty():
		_walk(0.0, delta)
		return
	if _agent.is_navigation_finished():
		_walk(0.0, delta)
		_wait -= delta
		if _wait <= 0.0:
			_leg = (_leg + 1) % route.size()
			_wait = _rng.randf_range(1.0, 3.5)
			_go(route[_leg])
		return
	_walk(0.9 if hollowed else 1.6, delta)


func _search() -> void:
	state = State.SEARCH
	_wait = 5.0
	_go(_known)


func _look_around(delta: float) -> void:
	if not _agent.is_navigation_finished():
		_walk(4.6 if hollowed else 3.0, delta)
		return
	_walk(0.0, delta)
	rotation.y += delta * 0.9
	_wait -= delta
	if _wait <= 0.0:
		state = State.PATROL
		_go(route[_leg] if not route.is_empty() else global_position)


func _engage(visible_now: bool, delta: float) -> void:
	if not visible_now:
		_lost += delta
		_steady = 0.0
		if _lost > 1.2:
			_go(_known)
			_walk(3.4, delta)
			if _lost > 9.0 or _agent.is_navigation_finished():
				_search()
		else:
			_walk(0.0, delta)
		return
	_lost = 0.0
	_known = player.global_position
	_steady = minf(_steady + delta, 4.0)
	var distance := global_position.distance_to(_known)
	_face(_known, delta)
	_gap -= delta
	if distance > 30.0 and _burst == 0:
		_go(_known)
		_walk(3.0, delta)
	else:
		_walk(0.0, delta)
	if _gap <= 0.0:
		if _burst == 0:
			_burst = _rng.randi_range(2, 4)
		_shoot(distance)
		_burst -= 1
		_gap = 0.14 if _burst > 0 else _rng.randf_range(1.0, 1.9)


# Wild at first, then steadier the longer the player stays in view.
func _shoot(distance: float) -> void:
	var muzzle := global_position + Vector3.UP * 1.3 - global_basis.z * 0.7
	var target := player.global_position + Vector3.UP * (0.7 if player.crouching else 1.15)
	target += player.velocity * distance / 380.0
	target.y += 0.5 * 9.8 * pow(distance / 380.0, 2.0)
	var error := lerpf(1.5, 0.45, _steady / 4.0) * clampf(distance / 20.0, 0.4, 1.8)
	error *= 1.0 + player.velocity.length() * 0.09
	target += Vector3(_rng.randf_range(-error, error), _rng.randf_range(-error, error) * 0.6, _rng.randf_range(-error, error))
	bullets.fire(muzzle, target - muzzle, DAMAGE, self)


func _chase(visible_now: bool, delta: float) -> void:
	_lost += delta
	if visible_now:
		_known = player.global_position
		_lost = 0.0
	if _lost > 5.0:
		_search()
		return
	_go(_known)
	_walk(4.7, delta)
	_next_attack -= delta
	if _next_attack <= 0.0 and player.active and global_position.distance_to(player.global_position) < 1.6:
		_next_attack = 1.1
		player.claw(18.0, global_position)


func _go(at: Vector3) -> void:
	if _agent.target_position.distance_to(at) > 0.8 or _agent.is_navigation_finished():
		_agent.target_position = at


func _walk(speed: float, delta: float) -> void:
	var step := Vector3.ZERO
	if speed > 0.0 and not _agent.is_navigation_finished():
		step = _agent.get_next_path_position() - global_position
		step.y = 0.0
		step = step.normalized()
		if state != State.COMBAT or hollowed or _lost > 0.0:
			_face(global_position + step, delta)
	velocity.x = step.x * speed
	velocity.z = step.z * speed
	velocity.y = -3.0
	move_and_slide()
	_body.raised = state != State.PATROL
	_body.animate(step.length() * speed, delta, hollowed and state == State.COMBAT)


func _face(at: Vector3, delta: float) -> void:
	var to := at - global_position
	if Vector2(to.x, to.z).length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(delta * 7.0, 1.0))


func _die() -> void:
	state = State.DEAD
	collision_layer = 0
	remove_from_group("enemies")
	_body.fall()
	if not hollowed:
		fell.emit(global_position)
	get_tree().create_timer(40.0).timeout.connect(queue_free)


# Drawn through walls while the implant or Warden marks this target.
func _build_outline(color: Color) -> void:
	_outline = MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.34
	mesh.height = 1.85
	_outline.mesh = mesh
	_outline.position.y = 0.92
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(color, 0.32)
	material.no_depth_test = true
	material.disable_fog = true
	_outline.material_override = material
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_outline.visible = false
	add_child(_outline)
