extends SceneTree

# Plays a whole world through the real controls: walking, aiming, shooting, healing, and holding E.
# Run: tests/run.sh
# BOT_HABIT is the choice taken each turn, BOT_SEED fixes the world, BOT_WARDEN=1 calls Warden in fights.
const TURN_LIMIT := 420.0
const WORLD_LIMIT := 2400.0
const MAX_DEATHS := 15
const ACTIONS := ["forward", "back", "left", "right", "sprint", "fire", "aim", "interact", "reload", "heal", "warden"]
const TAPS := ["reload", "heal", "warden"]

var main: Node
var habit: Array
var clock := 0.0
var turn_clock := 0.0
var last_mark := ""
var deaths := 0
var kills := 0
var resumed := false
var path := PackedVector3Array()
var repath := 0.0
var still := 0.0
var last_at := Vector3.ZERO
var dodge := 0.0
var tapped := []


func _initialize() -> void:
	seed(int(OS.get_environment("BOT_SEED")))
	habit = Array(OS.get_environment("BOT_HABIT").split(",")).map(func(text: String) -> int: return int(text))
	_open.call_deferred()


func _open() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	main.player.died.connect(func() -> void: deaths += 1)
	await physics_frame
	_press_button("Masuk ke dunia")


func _physics_process(delta: float) -> bool:
	if main == null or not is_instance_valid(main):
		return false
	clock += delta
	turn_clock += delta
	var pressed := ACTIONS.filter(func(action: String) -> bool: return Input.is_action_pressed(action))
	for action in ACTIONS:
		Input.action_release(action)
	tapped = pressed.filter(func(action: String) -> bool: return action in TAPS)
	var mark := "%d/%d" % [main.phase, main.story.turn if main.story else 0]
	if mark != last_mark:
		last_mark = mark
		turn_clock = 0.0
	if clock > WORLD_LIMIT or deaths > MAX_DEATHS:
		return _end("TERLALU LAMA di %s: %.0f menit, jatuh %d kali" % [mark, clock / 60.0, deaths])
	if turn_clock > TURN_LIMIT:
		var at: Vector3 = main.player.global_position
		var player: CharacterBody3D = main.player
		print("darah %.0f, luka %.1f, perban %d, peluru %d %s, isi %.1f, balut %.1f, arah %.2f, jalur %s, musuh terlihat %s, senjata turun %s, tombol %s" % [player.health, player.bleeding, player.bandages, player.loaded, player.mags, player.reloading, player.healing, player.rotation.y, path.slice(0, 4), _visible_enemy(player), player.weapon_lowered, pressed])
		return _end("MACET di %s, posisi %s, tujuan %s" % [mark, at, main.site_center])
	if main.phase == main.Phase.ENDING:
		return _check_ending()
	if not main.player.active:
		return false
	_act(delta)
	return false


func _act(delta: float) -> void:
	var player: CharacterBody3D = main.player
	var foe: Node3D = _visible_enemy(player)
	var armed: bool = player.loaded > 0 or not player.mags.is_empty()
	if foe and (armed or player.global_position.distance_to(foe.global_position) < 2.2):
		_fight(player, foe)
		return
	if player.bleeding > 0.0 and player.bandages > 0:
		_tap("heal")
		return
	if player.healing > 0.0:
		return
	if player.loaded < 10 and not player.mags.is_empty() and player.reloading <= 0.0:
		_tap("reload")
	if main.phase == main.Phase.TRAVEL:
		_pursue_choice(player, delta)
	elif main.phase == main.Phase.FINALE:
		_use(player, main.props[0], delta)


func _pursue_choice(player: CharacterBody3D, delta: float) -> void:
	var index: int = habit[(main.story.turn - 1) % habit.size()]
	var way: Dictionary = main.Sites.PLACES[main.story.situation.id].choices[index]
	if way.how == "shoot":
		var person: Node3D = main.targets[way.target]
		var chest := person.global_position + Vector3.UP * 1.25
		if player.eye().distance_to(chest) < 12.0 and _clear(player.eye(), chest):
			player.face(chest)
			_step_aside(player)
			Input.action_press("aim")
			if player.aiming and player.loaded > 0:
				Input.action_press("fire")
		else:
			_walk(player, person.global_position, delta)
		return
	for prop in main.props:
		if is_instance_valid(prop) and prop.label == way.label:
			_use(player, prop, delta)
			return


func _use(player: CharacterBody3D, prop: Node3D, delta: float) -> void:
	if player.global_position.distance_to(prop.global_position) < 2.0:
		player.face(prop.global_position + Vector3.UP * 1.1)
		Input.action_press("interact")
	else:
		_walk(player, prop.global_position, delta)


func _walk(player: CharacterBody3D, goal: Vector3, delta: float) -> void:
	repath -= delta
	if repath <= 0.0:
		repath = 0.5
		path = NavigationServer3D.map_get_path(player.get_world_3d().navigation_map, player.global_position, goal, true)
	while path.size() > 1 and Vector2(path[0].x - player.global_position.x, path[0].z - player.global_position.z).length() < 0.7:
		path.remove_at(0)
	var next: Vector3 = path[0] if path.size() else goal
	player.face(Vector3(next.x, player.eye().y, next.z))
	Input.action_press("forward")
	if player.stamina > 0.3 and player.global_position.distance_to(goal) > 20.0:
		Input.action_press("sprint")
	still = still + delta if player.global_position.distance_to(last_at) < 0.02 else 0.0
	last_at = player.global_position
	if still > 0.6:
		dodge = 0.5
	if dodge > 0.0:
		dodge -= delta
		Input.action_press("right" if int(clock) % 2 else "left")


func _fight(player: CharacterBody3D, foe: Node3D) -> void:
	var chest := foe.global_position + Vector3.UP * 1.2
	var distance: float = player.eye().distance_to(chest)
	chest.y += 0.5 * 9.8 * pow(distance / 380.0, 2.0)
	player.face(chest + Vector3(randf_range(-0.2, 0.2), randf_range(-0.2, 0.2), randf_range(-0.2, 0.2)))
	_step_aside(player)
	Input.action_press("aim")
	if OS.get_environment("BOT_WARDEN") == "1" and main._assist_rest <= 0.0:
		_tap("warden")
	if player.loaded == 0 and player.reloading <= 0.0:
		_tap("reload")
	elif player.aiming and (distance < 12.0 or fmod(clock, 0.5) < 0.2) or player.loaded == 0:
		Input.action_press("fire")


# These keys act on a fresh press, so let go for a frame before pressing again.
func _tap(action: String) -> void:
	if action not in tapped:
		Input.action_press(action)


# A bystander in the line of fire lowers the weapon, so move like a person would.
func _step_aside(player: CharacterBody3D) -> void:
	if player.weapon_lowered:
		Input.action_press("left" if fmod(clock, 8.0) < 4.0 else "right")


func _visible_enemy(player: CharacterBody3D) -> Node3D:
	var best: Node3D
	var nearest := 42.0
	for enemy: Node3D in get_nodes_in_group("enemies"):
		var distance: float = enemy.global_position.distance_to(player.global_position)
		if distance < nearest and _clear(player.eye(), enemy.global_position + Vector3.UP * 1.3):
			best = enemy
			nearest = distance
	return best


func _clear(from: Vector3, to: Vector3) -> bool:
	return main.player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()


func _press_button(starts: String) -> bool:
	for button: Button in main._menu.find_children("*", "Button", true, false):
		if button.text.begins_with(starts):
			button.pressed.emit()
			return true
	return false


func _check_ending() -> bool:
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://multiverse.json"))
	if not saved is Dictionary or int(saved.worlds) != main.story.world:
		return _end("dunia tidak tersimpan")
	if FileAccess.file_exists("user://run.json"):
		return _end("simpanan tengah jalan masih ada setelah tamat")
	if main._choices.size() != 6:
		return _end("jumlah keputusan salah: %s" % [main._choices])
	var world: int = main.story.world
	var ending: String = main.story.ending()
	var yields: int = main._yields
	if not _press_button("Masuk ke dunia %d" % (world + 1)) or main.story.world != world + 1:
		return _end("tidak bisa masuk ke dunia berikutnya")
	print("TAMAT dunia %d: %s | %.1f menit | jatuh %d kali | Warden %d kali" % [world, ending, clock / 60.0, deaths, yields])
	return _end("")


func _end(problem: String) -> bool:
	if problem:
		printerr("GAGAL: ", problem)
	quit(1 if problem else 0)
	return false
