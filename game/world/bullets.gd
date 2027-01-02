extends Node3D

# Bullets have travel time and drop. Both sides use the same rules.
const SPEED := 380.0
const GRAVITY := 9.8
const LIFETIME := 1.5
const HIT_MASK := 1 | 2 | 4
const MAX_TRACERS := 64
const MAX_HOLES := 60
const Burst := preload("res://world/burst.gd")

var _bullets: Array[Dictionary] = []
var _tracers := MultiMeshInstance3D.new()
var _bursts: Array[MeshInstance3D] = []
var _holes: Array[MeshInstance3D] = []
var _hole := QuadMesh.new()


func _ready() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.025, 0.025, 2.2)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0, 0.82, 0.45)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.7, 0.3)
	material.emission_energy_multiplier = 4.0
	mesh.material = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = MAX_TRACERS
	multimesh.visible_instance_count = 0
	_tracers.multimesh = multimesh
	_tracers.custom_aabb = AABB(Vector3(-500, -100, -500), Vector3(1000, 200, 1000))
	add_child(_tracers)
	for i in 6:
		var burst := Burst.new()
		var light := OmniLight3D.new()
		light.light_color = Color("ffc37a")
		light.light_energy = 4.0
		light.omni_range = 7.0
		burst.add_child(light)
		burst.visible = false
		add_child(burst)
		_bursts.append(burst)
	_hole.size = Vector2(0.13, 0.13)
	_hole.material = _hole_material()


func fire(origin: Vector3, direction: Vector3, damage: float, shooter: CollisionObject3D, by_player := false) -> void:
	_bullets.append({"at": origin, "velocity": direction.normalized() * SPEED, "damage": damage, "shooter": shooter.get_rid(), "from": origin, "by_player": by_player, "life": LIFETIME})
	Sfx.play_at("shot", origin, 4.0, 160.0)
	if not by_player:
		var burst: MeshInstance3D = _bursts.pop_front()
		_bursts.append(burst)
		burst.position = origin
		burst.show_once(1.3)


func _physics_process(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var alive: Array[Dictionary] = []
	for bullet in _bullets:
		var from: Vector3 = bullet.at
		bullet.velocity.y -= GRAVITY * delta
		var to: Vector3 = from + bullet.velocity * delta
		var query := PhysicsRayQueryParameters3D.create(from, to, HIT_MASK, [bullet.shooter])
		var hit := space.intersect_ray(query)
		if hit:
			# Only the player's own bullets may decide a story choice.
			var bystander: bool = hit.collider.has_method("is_protected") and not bullet.by_player
			if hit.collider.has_method("take_hit") and not bystander:
				hit.collider.take_hit(bullet.damage, hit.position, bullet.from)
				_puff(hit.position, hit.normal, Color(0.3, 0.02, 0.02, 0.7), 0.5)
				continue
			else:
				Sfx.play_at("impact", hit.position, -4.0)
			_spark(hit.position, hit.normal)
			if hit.collider is StaticBody3D:
				_mark(hit.position, hit.normal)
				_puff(hit.position, hit.normal, Color(0.5, 0.5, 0.52, 0.3), 1.0)
			continue
		bullet.at = to
		bullet.life -= delta
		if bullet.life > 0.0:
			alive.append(bullet)
	_bullets = alive
	_draw_tracers()


func _draw_tracers() -> void:
	var count := mini(_bullets.size(), MAX_TRACERS)
	_tracers.multimesh.visible_instance_count = count
	for i in count:
		var velocity: Vector3 = _bullets[i].velocity
		var up := Vector3.RIGHT if absf(velocity.normalized().y) > 0.99 else Vector3.UP
		_tracers.multimesh.set_instance_transform(i, Transform3D(Basis.looking_at(velocity, up), _bullets[i].at))


func _spark(at: Vector3, normal: Vector3) -> void:
	var spark := CPUParticles3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.03
	mesh.material = _tracers.multimesh.mesh.material
	spark.mesh = mesh
	spark.one_shot = true
	spark.explosiveness = 1.0
	spark.amount = 8
	spark.lifetime = 0.3
	spark.direction = normal
	spark.spread = 50.0
	spark.initial_velocity_min = 2.0
	spark.initial_velocity_max = 5.0
	spark.finished.connect(spark.queue_free)
	add_child(spark)
	spark.global_position = at
	spark.emitting = true


# Leaves a hole in the wall. The oldest one moves when there are too many.
func _mark(at: Vector3, normal: Vector3) -> void:
	var hole: MeshInstance3D
	if _holes.size() < MAX_HOLES:
		hole = MeshInstance3D.new()
		hole.mesh = _hole
		hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(hole)
	else:
		hole = _holes.pop_front()
	_holes.append(hole)
	var up := Vector3.RIGHT if absf(normal.y) > 0.9 else Vector3.UP
	hole.global_transform = Transform3D(Basis.looking_at(-normal, up).rotated(normal, randf() * TAU), at + normal * 0.012)


func _puff(at: Vector3, normal: Vector3, color: Color, size: float) -> void:
	var puff := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.22 * size
	var look := StandardMaterial3D.new()
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.vertex_color_use_as_albedo = true
	look.albedo_texture = _soft_dot(PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.4), Color(1, 1, 1, 0)]), PackedFloat32Array([0.0, 0.4, 1.0]))
	quad.material = look
	puff.mesh = quad
	puff.one_shot = true
	puff.explosiveness = 0.9
	puff.amount = 7
	puff.lifetime = 0.55
	puff.direction = normal
	puff.spread = 32.0
	puff.gravity = Vector3(0, -0.6, 0)
	puff.initial_velocity_min = 0.4
	puff.initial_velocity_max = 1.9
	puff.damping_min = 2.0
	puff.damping_max = 3.0
	puff.scale_amount_min = 0.6
	puff.scale_amount_max = 1.7
	var fade := Gradient.new()
	fade.colors = PackedColorArray([color, Color(color, 0.0)])
	puff.color_ramp = fade
	puff.finished.connect(puff.queue_free)
	add_child(puff)
	puff.global_position = at
	puff.emitting = true


func _hole_material() -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.roughness = 1.0
	look.albedo_texture = _soft_dot(PackedColorArray([Color(0.01, 0.01, 0.01, 1), Color(0.02, 0.02, 0.02, 1), Color(0.35, 0.34, 0.33, 0.6), Color(0.3, 0.3, 0.3, 0)]), PackedFloat32Array([0.0, 0.26, 0.36, 1.0]))
	return look


static func _soft_dot(colors: PackedColorArray, offsets: PackedFloat32Array) -> GradientTexture2D:
	var fade := Gradient.new()
	fade.colors = colors
	fade.offsets = offsets
	var dot := GradientTexture2D.new()
	dot.gradient = fade
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	return dot
