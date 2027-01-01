extends Node3D

# Bullets have travel time and drop. Both sides use the same rules.
const SPEED := 380.0
const GRAVITY := 9.8
const LIFETIME := 1.5
const HIT_MASK := 1 | 2 | 4
const MAX_TRACERS := 64

var _bullets: Array[Dictionary] = []
var _tracers := MultiMeshInstance3D.new()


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


func fire(origin: Vector3, direction: Vector3, damage: float, shooter: CollisionObject3D, by_player := false) -> void:
	_bullets.append({"at": origin, "velocity": direction.normalized() * SPEED, "damage": damage, "shooter": shooter.get_rid(), "from": origin, "by_player": by_player, "life": LIFETIME})
	Sfx.play_at("shot", origin, 4.0, 160.0)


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
			else:
				Sfx.play_at("impact", hit.position, -4.0)
			_spark(hit.position, hit.normal)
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
