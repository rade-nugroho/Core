extends CharacterBody3D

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
var _gun := Node3D.new()
var _flash := OmniLight3D.new()
var _shape := CollisionShape3D.new()
var _pitch := 0.0
var _kick := Vector2.ZERO
var _next_shot := 0.0
var _walked := 0.0
var _time := 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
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
	var bob := sin(_walked * 3.4) * 0.012
	var rest := Vector3(0, -0.135, -0.42) if aiming else Vector3(0.2, -0.24 + bob, -0.5)
	var tilt := Vector3.ZERO
	if weapon_lowered or healing > 0.0 or looking_at:
		rest = Vector3(0.2, -0.42, -0.42)
		tilt.x = -0.7
	elif reloading > 0.0:
		rest = Vector3(0.14, -0.3, -0.4)
		tilt = Vector3(0.45, 0.2, 0.5)
	_gun.position = _gun.position.lerp(rest, minf(delta * 14.0, 1.0))
	_gun.rotation = _gun.rotation.lerp(tilt, minf(delta * 12.0, 1.0))


func _build_gun() -> void:
	_camera.add_child(_gun)
	_gun.position = Vector3(0.2, -0.24, -0.5)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("565d68")
	steel.metallic = 0.7
	steel.roughness = 0.38
	var grip := StandardMaterial3D.new()
	grip.albedo_color = Color("2b2f36")
	grip.roughness = 0.9
	var glove := StandardMaterial3D.new()
	glove.albedo_color = Color("4d545e")
	glove.roughness = 0.95
	var dot := StandardMaterial3D.new()
	dot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot.albedo_color = Color(2.0, 0.35, 0.25)
	for part: Array in [
		[Vector3(0.05, 0.075, 0.36), Vector3(0, 0, 0), steel], [Vector3(0.044, 0.05, 0.26), Vector3(0, 0.005, -0.3), grip],
		[Vector3(0.016, 0.016, 0.2), Vector3(0, 0.01, -0.5), steel], [Vector3(0.036, 0.15, 0.06), Vector3(0, -0.1, -0.05), grip],
		[Vector3(0.036, 0.1, 0.045), Vector3(0, -0.075, 0.12), grip], [Vector3(0.04, 0.085, 0.16), Vector3(0, -0.01, 0.25), steel],
		[Vector3(0.006, 0.05, 0.03), Vector3(-0.022, 0.085, 0.0), steel], [Vector3(0.006, 0.05, 0.03), Vector3(0.022, 0.085, 0.0), steel],
		[Vector3(0.05, 0.006, 0.03), Vector3(0, 0.112, 0.0), steel], [Vector3(0.05, 0.012, 0.05), Vector3(0, 0.046, 0.0), steel],
		[Vector3(0.07, 0.07, 0.1), Vector3(0, -0.045, -0.28), glove], [Vector3(0.075, 0.07, 0.09), Vector3(0.005, -0.075, 0.13), glove],
		[Vector3(0.075, 0.075, 0.36), Vector3(-0.11, -0.13, -0.1), glove], [Vector3(0.08, 0.08, 0.34), Vector3(0.06, -0.15, 0.3), glove],
		[Vector3(0.0022, 0.0022, 0.002), Vector3(0, 0.085, 0.0), dot]]:
		var piece := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		piece.mesh = mesh
		piece.position = part[1]
		piece.material_override = part[2]
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_gun.add_child(piece)
	_flash.light_color = Color("ffc37a")
	_flash.light_energy = 0.0
	_flash.omni_range = 9.0
	_flash.position = Vector3(0, 0.02, -0.75)
	_gun.add_child(_flash)
	var fill := OmniLight3D.new()
	fill.light_color = Color("a9bfe0")
	fill.light_energy = 0.5
	fill.omni_range = 1.6
	fill.position = Vector3(-0.3, 0.35, 0.2)
	_camera.add_child(fill)
