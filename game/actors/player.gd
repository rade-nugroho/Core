extends CharacterBody3D

const Shape := preload("res://world/shape.gd")
const Looks := preload("res://world/looks.gd")
const Rifle := preload("res://actors/rifle.gd")
const Burst := preload("res://world/burst.gd")

signal noise(at: Vector3, reach: float)
signal died
signal hurt(from: Vector3)
signal asked_warden

const WALK := 3.4
const SPRINT := 6.2
const CROUCH := 1.7
const JUMP := 4.2
const MAGAZINE := 30
const FIRE_GAP := 0.11
const RELOAD_TIME := 2.2
const BANDAGE_TIME := 2.6
const MAX_MAGS := 6
const MAX_BANDAGES := 4
const DAMAGE := 55.0
const STRIKE_DAMAGE := 60.0
const STRIKE_REACH := 2.2
const STRIKE_GAP := 0.7
const REACH := 2.8

var health := 100.0
var bleeding := 0.0
var bandages := 2
var loaded := MAGAZINE
var mags: Array[int] = [MAGAZINE, MAGAZINE]
var stamina := 1.0
var active := false
var aiming := false
var crouching := false
var weapon_lowered := false
var looking_at: Object
var hold := 0.0
var reloading := 0.0
var healing := 0.0
var ammo_shown := 0.0
var bullets: Node3D
var district: Node3D

var _camera := Camera3D.new()
var _lens := CameraAttributesPractical.new()
var _gun := Node3D.new()
var _flash := OmniLight3D.new()
var _burst := Burst.new()
var _shape := CollisionShape3D.new()
var _pitch := 0.0
var _kick := Vector2.ZERO
var _next_shot := 0.0
var _walked := 0.0
var _time := 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	# Slide along a wall at any angle instead of stopping when walking almost straight into it.
	wall_min_slide_angle = 0.0
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	_shape.shape = capsule
	_shape.position.y = 0.9
	add_child(_shape)
	_camera.position.y = 1.65
	_camera.fov = 75.0
	_camera.near = 0.04
	_camera.far = 320.0
	_camera.name = "Camera"
	_lens.dof_blur_amount = 0.06
	_camera.attributes = _lens
	add_child(_camera)
	_build_gun()


func _unhandled_input(event: InputEvent) -> void:
	if active and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var scale := lerpf(0.0006, 0.0045, Settings.sensitivity) * (0.55 if aiming else 1.0)
		turn(-event.relative.x * scale, -event.relative.y * scale)


func turn(yaw: float, pitch: float) -> void:
	rotation.y += yaw
	_pitch = clampf(_pitch + pitch, -1.45, 1.45)


## Turns the view toward a world position.
func face(at: Vector3) -> void:
	var to := at - _camera.global_position
	rotation.y = atan2(-to.x, -to.z)
	_pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.45, 1.45)


func eye() -> Vector3:
	return _camera.global_position


func forward() -> Vector3:
	return -_camera.global_basis.z


func visibility() -> float:
	var seen: float = district.light_at(global_position)
	if crouching:
		seen *= 0.6
	return clampf(seen * (1.25 if velocity.length() > 4.5 else 1.0), 0.2, 1.0)


func take_hit(damage: float, at: Vector3, from: Vector3) -> void:
	if not active:
		return
	var height := at.y - global_position.y
	var head := height > (1.05 if crouching else 1.5)
	hurt.emit(from)
	_wound(damage * (1.6 if head else (0.6 if height < 0.75 else 1.0)))
	bleeding = minf(bleeding + 1.2, 3.6)


func claw(damage: float, from: Vector3) -> void:
	if active:
		hurt.emit(from)
		_wound(damage)
		bleeding = minf(bleeding + 0.5, 3.6)


func restore() -> void:
	health = 100.0
	bleeding = 0.0
	stamina = 1.0
	reloading = 0.0
	healing = 0.0
	velocity = Vector3.ZERO


func resupply(with_bandage: bool) -> void:
	if mags.size() < MAX_MAGS:
		mags.append(MAGAZINE)
	if with_bandage:
		bandages = mini(bandages + 1, MAX_BANDAGES)
	ammo_shown = 2.5
	Sfx.play("reload", -6.0)


func pick_up(rounds: int) -> bool:
	if mags.size() >= MAX_MAGS:
		return false
	mags.append(rounds)
	ammo_shown = 2.5
	Sfx.play("reload", -10.0)
	return true


func to_save() -> Dictionary:
	return {"health": health, "bleeding": bleeding, "bandages": bandages, "loaded": loaded, "mags": mags}


func from_save(data: Dictionary) -> void:
	health = clampf(float(data.get("health", 100.0)), 20.0, 100.0)
	bleeding = clampf(float(data.get("bleeding", 0.0)), 0.0, 3.6)
	bandages = clampi(int(data.get("bandages", 2)), 0, MAX_BANDAGES)
	loaded = clampi(int(data.get("loaded", MAGAZINE)), 0, MAGAZINE)
	mags.clear()
	for count in data.get("mags", []).slice(0, MAX_MAGS):
		mags.append(clampi(int(count), 0, MAGAZINE))


func _physics_process(delta: float) -> void:
	_time += delta
	ammo_shown = maxf(0.0, ammo_shown - delta)
	if not active:
		velocity = Vector3.ZERO
		aiming = false
		return
	_move(delta)
	_bleed(delta)
	_look()
	_use(delta)
	_fight(delta)
	_pose(delta)


func _move(delta: float) -> void:
	crouching = Input.is_action_pressed("crouch")
	var input := Input.get_vector("left", "right", "forward", "back")
	var sprinting := Input.is_action_pressed("sprint") and input.y < -0.3 and not crouching and not aiming and stamina > 0.05 and healing <= 0.0
	var speed := CROUCH if crouching else (SPRINT if sprinting else WALK)
	if aiming or healing > 0.0:
		speed *= 0.6
	stamina = clampf(stamina + delta * (-0.14 if sprinting else 0.1), 0.0, 1.0)
	var wish := basis * Vector3(input.x, 0, input.y) * speed
	velocity.x = move_toward(velocity.x, wish.x, delta * 28.0)
	velocity.z = move_toward(velocity.z, wish.z, delta * 28.0)
	if is_on_floor():
		if Input.is_action_just_pressed("jump") and not crouching and stamina > 0.1:
			velocity.y = JUMP
			stamina -= 0.1
	else:
		velocity.y -= 12.0 * delta
	var capsule: CapsuleShape3D = _shape.shape
	capsule.height = 1.25 if crouching else 1.8
	_shape.position.y = capsule.height / 2.0
	_camera.position.y = lerpf(_camera.position.y, 1.1 if crouching else 1.65, delta * 10.0)
	move_and_slide()
	var pace := Vector2(velocity.x, velocity.z).length()
	_walked += pace * delta
	if _walked > (2.2 if pace > 4.5 else 1.6) and is_on_floor():
		_walked = 0.0
		Sfx.play("step", -20.0 if crouching else -11.0, randf_range(0.85, 1.1))
		noise.emit(global_position, 2.5 if crouching else (17.0 if pace > 4.5 else 7.0))


func _bleed(delta: float) -> void:
	if bleeding > 0.0:
		_wound(bleeding * delta, false)
	if healing > 0.0:
		healing -= delta
		if healing <= 0.0:
			bandages -= 1
			bleeding = 0.0
			health = minf(health + 35.0, 100.0)
	elif Input.is_action_just_pressed("heal") and bandages > 0 and (bleeding > 0.0 or health < 100.0):
		healing = BANDAGE_TIME
		Sfx.play("impact", -12.0, 0.6)


func _wound(amount: float, loud := true) -> void:
	health -= amount
	if loud:
		healing = 0.0
		_kick += Vector2(randf_range(-0.05, 0.05), 0.06)
		Sfx.play("hurt", -3.0)
	if health <= 0.0:
		health = 0.0
		active = false
		died.emit()


func _look() -> void:
	var space := get_world_3d().direct_space_state
	var near := PhysicsRayQueryParameters3D.create(eye(), eye() + forward() * REACH, 1 | 8, [get_rid()])
	var hit := space.intersect_ray(near)
	var found: Object = hit.collider if hit and hit.collider.has_method("use") else null
	if found != looking_at:
		hold = 0.0
	looking_at = found
	var far := PhysicsRayQueryParameters3D.create(eye(), eye() + forward() * 40.0, 1 | 4, [get_rid()])
	hit = space.intersect_ray(far)
	weapon_lowered = hit and hit.collider.has_method("is_protected") and hit.collider.is_protected()


func _use(delta: float) -> void:
	if looking_at == null or not Input.is_action_pressed("interact"):
		hold = 0.0
		return
	hold += delta
	if hold >= looking_at.hold_time:
		hold = 0.0
		Sfx.play("hack", -6.0)
		looking_at.use()
		looking_at = null


func _fight(delta: float) -> void:
	aiming = Input.is_action_pressed("aim") and reloading <= 0.0 and healing <= 0.0 and not weapon_lowered
	_next_shot -= delta
	if reloading > 0.0:
		reloading -= delta
		if reloading <= 0.0:
			_swap_magazine()
		return
	if Input.is_action_just_pressed("reload") and not mags.is_empty():
		reloading = RELOAD_TIME
		Sfx.play("reload", -4.0)
		return
	if Input.is_action_pressed("fire") and _next_shot <= 0.0 and healing <= 0.0 and not weapon_lowered:
		_next_shot = FIRE_GAP
		if loaded <= 0:
			_strike()
			return
		loaded -= 1
		var spread := (0.0015 if aiming else 0.016) + (1.0 - stamina) * 0.006 + velocity.length() * 0.0012
		var direction := forward() + _camera.global_basis.x * randf_range(-spread, spread) + _camera.global_basis.y * randf_range(-spread, spread)
		bullets.fire(eye() + forward() * 0.35, direction, DAMAGE, self, true)
		_kick += Vector2(randf_range(-0.006, 0.006), 0.017 if aiming else 0.026)
		_flash.light_energy = 6.0
		_burst.show_once()
		_gun.position.z += 0.05
		noise.emit(global_position, 65.0)


# With an empty magazine, the rifle butt still works at arm's length.
func _strike() -> void:
	_next_shot = STRIKE_GAP
	_gun.position.z -= 0.25
	Sfx.play("click")
	ammo_shown = 2.0
	var query := PhysicsRayQueryParameters3D.create(eye(), eye() + forward() * STRIKE_REACH, 1 | 4, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit and hit.collider.has_method("take_hit"):
		hit.collider.take_hit(STRIKE_DAMAGE, hit.position, global_position)


# The partly used magazine goes back on the belt, as it would on a real one.
func _swap_magazine() -> void:
	var fullest := mags.find(mags.max())
	var next := mags[fullest]
	mags.remove_at(fullest)
	if loaded > 0:
		mags.append(loaded)
	loaded = next
	ammo_shown = 2.5


func _pose(delta: float) -> void:
	if Input.is_action_just_pressed("warden"):
		asked_warden.emit()
	var shake := 0.0012 + (1.0 - stamina) * 0.006 + (0.004 if health < 40.0 else 0.0)
	var sway := Vector2(sin(_time * 1.1), sin(_time * 2.1) * 0.7) * shake * (1.0 if aiming else 0.5)
	rotation.y += _kick.x * delta * 12.0
	_pitch = clampf(_pitch + _kick.y * delta * 12.0, -1.45, 1.45)
	_kick = _kick.lerp(Vector2.ZERO, minf(delta * 12.0, 1.0))
	_camera.rotation = Vector3(_pitch + sway.y, sway.x, 0)
	_camera.fov = lerpf(_camera.fov, 48.0 if aiming else 75.0, minf(delta * 12.0, 1.0))
	_flash.light_energy = move_toward(_flash.light_energy, 0.0, delta * 90.0)
	_focus(delta)
	var bob := sin(_walked * 3.4) * 0.012
	var rest := Vector3(0, -Rifle.SIGHT.y, -0.3) if aiming else Vector3(0.15 + cos(_walked * 1.7) * 0.006, -0.17 + bob, -0.4)
	var tilt := Vector3.ZERO
	if weapon_lowered or healing > 0.0 or looking_at:
		rest = Vector3(0.18, -0.36, -0.36)
		tilt.x = -0.7
	elif reloading > 0.0:
		rest = Vector3(0.12, -0.2, -0.38)
		tilt = Vector3(0.45, 0.2, 0.5)
	_gun.position = _gun.position.lerp(rest, minf(delta * 14.0, 1.0))
	_gun.rotation = _gun.rotation.lerp(tilt, minf(delta * 12.0, 1.0))


# Aiming blurs the rifle close to the eye. Standing with someone blurs the street behind them.
func _focus(delta: float) -> void:
	_lens.dof_blur_near_enabled = aiming and Settings.depth_of_field
	_lens.dof_blur_near_distance = 0.36
	_lens.dof_blur_near_transition = 0.12
	var subject := INF
	if Settings.depth_of_field and not aiming:
		for person: Node3D in get_tree().get_nodes_in_group("cast"):
			var to := person.global_position + Vector3.UP * 1.4 - eye()
			if to.length() < 4.5 and forward().dot(to.normalized()) > 0.86:
				subject = minf(subject, to.length())
	_lens.dof_blur_far_enabled = subject < INF
	if subject < INF:
		_lens.dof_blur_far_distance = lerpf(_lens.dof_blur_far_distance, subject + 1.2, minf(delta * 4.0, 1.0))
		_lens.dof_blur_far_transition = 7.0
	else:
		_lens.dof_blur_far_distance = 30.0


func _build_gun() -> void:
	_camera.add_child(_gun)
	_gun.position = Vector3(0.2, -0.24, -0.5)
	var surface := Looks.surface(0.5)
	for mesh: Mesh in [Rifle.mesh(), _hands()]:
		var piece := MeshInstance3D.new()
		piece.mesh = mesh
		piece.material_override = surface
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_gun.add_child(piece)
	var dot := MeshInstance3D.new()
	var point := SphereMesh.new()
	point.radius = 0.0011
	point.height = 0.0022
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color(2.4, 0.35, 0.25)
	point.material = red
	dot.mesh = point
	dot.position = Rifle.SIGHT
	dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gun.add_child(dot)
	_flash.light_color = Color("ffc37a")
	_flash.light_energy = 0.0
	_flash.omni_range = 9.0
	_flash.position = Rifle.MUZZLE + Vector3(0, 0, -0.06)
	_gun.add_child(_flash)
	_burst.visible = false
	_flash.add_child(_burst)
	var fill := OmniLight3D.new()
	fill.light_color = Color("a9bfe0")
	fill.light_energy = 0.5
	fill.omni_range = 1.6
	fill.position = Vector3(-0.3, 0.35, 0.2)
	_camera.add_child(fill)


func _hands() -> ArrayMesh:
	var s := Shape.new()
	s.paint(Color("3d4450"), 0.9)
	s.loft([[0.0, 0.036, 0.034], [0.06, 0.041, 0.039], [0.2, 0.05, 0.047], [0.46, 0.062, 0.058]], _along(Vector3(0.012, -0.115, 0.17), Vector3(0.13, -0.3, 0.6)), 14)
	s.loft([[0.0, 0.034, 0.033], [0.07, 0.04, 0.038], [0.22, 0.05, 0.047], [0.55, 0.06, 0.056]], _along(Vector3(-0.03, -0.065, -0.235), Vector3(-0.22, -0.33, 0.25)), 14)
	s.paint(Color("23262b"), 0.75)
	s.box(Vector3(0.05, 0.078, 0.06), Rifle.GRIP + Vector3(0.012, -0.02, 0.03), 0.02, Basis(Vector3.RIGHT, -0.32))
	s.box(Vector3(0.066, 0.04, 0.095), Rifle.GUARD + Vector3(-0.008, -0.028, 0.01), 0.016)
	for i in 4:
		var drop := i * 0.02
		s.pipe(Rifle.GRIP + Vector3(0.028, 0.012 - drop, 0.02 + drop * 0.3), Rifle.GRIP + Vector3(0.024, 0.012 - drop, -0.028 + drop * 0.3), 0.0105)
		s.pipe(Rifle.GRIP + Vector3(0.024, 0.012 - drop, -0.028 + drop * 0.3), Rifle.GRIP + Vector3(-0.02, 0.01 - drop, -0.026 + drop * 0.3), 0.0105, 0.009)
		var z := -0.036 + i * 0.022
		s.pipe(Rifle.GUARD + Vector3(0.022, -0.03, z), Rifle.GUARD + Vector3(0.036, 0.0, z), 0.0105)
		s.pipe(Rifle.GUARD + Vector3(0.036, 0.0, z), Rifle.GUARD + Vector3(0.03, 0.034, z), 0.0105, 0.009)
	s.pipe(Rifle.GUARD + Vector3(-0.034, -0.016, 0.03), Rifle.GUARD + Vector3(-0.034, 0.036, -0.01), 0.012, 0.01)
	s.paint(Color("1a1c20"), 0.3, 0.5)
	var wrist := _along(Vector3(-0.03, -0.065, -0.235), Vector3(-0.22, -0.33, 0.25))
	s.loft([[0.085, 0.045, 0.043], [0.15, 0.05, 0.048]], wrist, 14)
	s.paint(Color("7ec8ff"), 0.3, 0.0, 1.6)
	s.loft([[0.112, 0.0484, 0.0464], [0.118, 0.049, 0.047]], wrist, 14)
	return s.mesh()


func _along(from: Vector3, to: Vector3) -> Transform3D:
	var up := (to - from).normalized()
	var right := up.cross(Vector3.UP).normalized()
	return Transform3D(Basis(right, up, right.cross(up)), from)
