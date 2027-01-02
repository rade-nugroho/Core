extends Node

const Story := preload("res://story/story.gd")
const Sites := preload("res://world/sites.gd")
const District := preload("res://world/district.gd")
const Bullets := preload("res://world/bullets.gd")
const Prop := preload("res://world/prop.gd")
const Player := preload("res://actors/player.gd")
const Enemy := preload("res://actors/enemy.gd")
const Person := preload("res://actors/person.gd")
const Hud := preload("res://ui/hud.gd")
const Menu := preload("res://ui/menu.gd")

const WORLDS := "user://multiverse.json"
const RUN := "user://run.json"
const SCAN_RANGE := 32.0
const ASSIST_TIME := 5.0
const ASSIST_REST := 40.0
const LOOT_ROUNDS := 14
const SAFE_DISTANCE := 38.0
const WARDEN_LINES := [
	"Warden: \"Kamu tidak tidur lagi. Bagus. Kita punya pekerjaan.\"",
	"Warden: \"Dengarkan langkah mereka. Yang kiri takut.\"",
	"Warden: \"Kalau kamu lelah, biarkan aku yang memegang senjatanya.\"",
	"Warden: \"Kamu mulai menghitung jam yang hilang. Jangan.\"",
	"Warden: \"Sekarang kamu sudah tahu. Apa bedanya?\"",
	"Warden: \"Tinggal satu keputusan. Aku sudah tahu jawabanmu.\"",
]

enum Phase { TITLE, TRAVEL, AFTERMATH, CUTSCENE, FINALE, ENDING }

var phase := Phase.TITLE
var story: Story
var player: Player
var props: Array[Prop] = []
var targets := {}
var site_center := Vector3.ZERO
var multiverse := {}

var _district: District
var _bullets: Bullets
var _hud := Hud.new()
var _menu := Menu.new()
var _seed := 0
var _choices: Array[int] = []
var _yields := 0
var _battery := 100.0
var _assist := 0.0
var _assist_rest := 0.0
var _checkpoint := District.START
var _cast: Array[Node3D] = []
var _citizens: Array[Person] = []
var _warden: Person
var _warden_time := 0.0
var _rain: GPUParticles3D
var _title_camera := Camera3D.new()
var _notice := ""
var _loot: Array[Node3D] = []


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	randomize()
	_district = District.new()
	_district.process_mode = PROCESS_MODE_PAUSABLE
	add_child(_district)
	_bullets = Bullets.new()
	_bullets.process_mode = PROCESS_MODE_PAUSABLE
	add_child(_bullets)
	player = Player.new()
	player.process_mode = PROCESS_MODE_PAUSABLE
	player.district = _district
	player.bullets = _bullets
	player.position = District.START
	add_child(player)
	player.noise.connect(_on_noise)
	player.died.connect(_on_died)
	player.hurt.connect(_hud.hit_from)
	player.asked_warden.connect(_on_asked_warden)
	var lens := CameraAttributesPractical.new()
	lens.dof_blur_far_enabled = Settings.depth_of_field
	lens.dof_blur_far_distance = 45.0
	lens.dof_blur_far_transition = 30.0
	lens.dof_blur_amount = 0.05
	_title_camera.attributes = lens
	add_child(_title_camera)
	_build_rain()
	add_child(_hud)
	add_child(_menu)
	_menu.chosen.connect(_on_menu)
	multiverse = _read(WORLDS, _valid_worlds)
	_show_title()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and phase in [Phase.TRAVEL, Phase.AFTERMATH, Phase.FINALE] and not get_tree().paused:
		_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("trace") and player.active:
		_hud.show_trace(true)
	elif event.is_action_released("trace"):
		_hud.show_trace(false)


func _process(delta: float) -> void:
	if phase == Phase.TITLE:
		# Drifts along a street south of Core.
		var drift := Time.get_ticks_msec() * 0.00005
		_title_camera.look_at_from_position(Vector3(17.0 + sin(drift) * 2.5, 2.6, 42.0 - cos(drift * 1.7) * 7.0), Vector3(14.0 + sin(drift * 0.7) * 4.0, 7.0, 0))
		_rain.global_position = _title_camera.global_position + Vector3.UP * 9
		return
	_rain.global_position = player.global_position + Vector3.UP * 11
	if get_tree().paused:
		return
	_scan(delta)
	_assist_tick(delta)
	_warden_tick(delta)
	_collect_loot()
	_hud.show_player(player, _battery, _aimed_target())
	var close := player.global_position.distance_to(site_center) < 15.0
	if phase == Phase.TRAVEL and close:
		_hud.show_dilemma(story.situation.text, _describe_choices())
	else:
		_hud.hide_dilemma()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and phase in [Phase.TRAVEL, Phase.AFTERMATH, Phase.FINALE] and player.active and DisplayServer.get_name() != "headless":
		_pause()


func _pause() -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hud.visible = false
	_menu.pause()


func start_world(saved := {}) -> void:
	_menu.close()
	_hud.visible = true
	_hud.clear()
	_clear_cast()
	for magazine in _loot:
		magazine.queue_free()
	_loot.clear()
	_seed = int(saved.get("seed", randi()))
	_choices.clear()
	_yields = 0
	_battery = 100.0
	_assist_rest = 0.0
	_checkpoint = District.START
	multiverse = saved.get("multiverse", multiverse)
	story = Story.new(multiverse, _seed)
	for choice in saved.get("choices", []):
		_choices.append(int(choice))
		_hud.record(story.act(int(choice)), "%s: " % _turn_name(_choices.size()))
	for i in int(saved.get("yields", 0)):
		_yields += 1
		story.lean("obedience", 0.25)
	player.restore()
	player.from_save(saved.get("player", {"mags": [Player.MAGAZINE, Player.MAGAZINE]}))
	_apply_facts()
	_spawn_citizens()
	player.get_node("Camera").make_current()
	_place_player(District.START, Vector3(0, 1.6, 0))
	player.active = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	phase = Phase.CUTSCENE
	if saved.is_empty():
		await _hud.cards(_opening())
	else:
		await _hud.fade(1.0, 0.1)
	player.active = true
	if story.is_over():
		_begin_finale()
		_place_player(_safe_spot(), site_center + Vector3.UP)
	else:
		_begin_turn()
	_hud.fade(0.0, 1.2)


func choose(index: int) -> void:
	if phase != Phase.TRAVEL:
		return
	phase = Phase.AFTERMATH
	_hud.hide_dilemma()
	_drop_props()
	Sfx.play("choice", -2.0)
	_choices.append(index)
	var finished := story.turn
	var root := story.act(index)
	_hud.record(root, "%s: " % _turn_name(finished))
	_checkpoint = player.global_position
	_save_run()
	_apply_facts()
	await _tell(root, 0)
	await _cutscene_over()
	if finished == 4:
		await _reveal()
	if story.is_over():
		_begin_finale()
	else:
		_begin_turn()


# The player can go down, or lose hours to Warden, while consequences are still arriving.
func _cutscene_over() -> void:
	while phase == Phase.CUTSCENE:
		await get_tree().process_frame


func _opening() -> Array:
	var lines := ["Oskarn, tahun 112.\nDistrik ini disegel tadi malam.", "Namamu Dren Vask. Kamu disewa untuk menemukan Core,\nperetas yang dipuja separuh kota.", "Setiap kali Core beraksi,\nada beberapa jam yang tidak bisa kamu ingat."]
	if story.world > 1:
		lines = ["Kamu pernah berdiri di sini.", "Bukan di dunia ini."]
	return lines


func _begin_turn() -> void:
	phase = Phase.TRAVEL
	_clear_cast(55.0)
	var id: String = story.situation.id
	var place: Dictionary = Sites.PLACES[id]
	site_center = District.center(place.cell)
	_spawn_scene(id, place)
	_spawn_enemies(place.cell, _enemy_count(), _enemy_team())
	if place.has("hollowed"):
		_spawn_hollowed(site_center, place.hollowed)
	_show_warden(WARDEN_LINES[story.turn - 1])
	await get_tree().create_timer(5.5, false).timeout
	if phase == Phase.TRAVEL:
		_hud.say("%s\n%s, %s distrik." % [place.hook, place.name, place.where], 9.0)


func _begin_finale() -> void:
	phase = Phase.FINALE
	_clear_cast(40.0)
	site_center = District.center(Sites.CORE.cell)
	var saved_lives := 3 * int(story.facts.has("researcher_out")) + 2 * int(story.facts.has("halvex_cure") or story.facts.has("paid_cure"))
	_spawn_hollowed(site_center, 8 - saved_lives)
	_spawn_enemies(Sites.CORE.cell, 2, _enemy_team())
	var gate := _add_prop("Core", "Masuk, dan akhiri", Vector3(0, 0, -4.4), 3.0, Sites.CORE.color, true)
	gate.used.connect(_finish)
	_hud.glitch()
	_hud.say("Lull sudah menyebar. Semua jejak berakhir di tempat yang sama.\nCORE, pusat distrik.", 9.0, Hud.RED)


func _finish() -> void:
	if phase != Phase.FINALE:
		return
	phase = Phase.CUTSCENE
	player.active = false
	Engine.time_scale = 1.0
	var name := story.ending()
	var ending: Dictionary = Story.Data.ENDINGS[name]
	await _hud.cards(["Di dalam Core hanya ada satu kursi, dan satu cermin.", "Warden: \"Aku tidak pernah memaksamu. Aku hanya bertanya lebih cepat.\"", ending.text])
	var echoes: Array = []
	for piece in Story.Data.PIECES:
		if story.used.has(piece.id):
			echoes.append(piece.text)
	echoes.shuffle()
	multiverse = story.to_multiverse()
	_notice = _write(WORLDS, multiverse)
	if _notice.is_empty() and FileAccess.file_exists(RUN):
		DirAccess.remove_absolute(RUN)
	phase = Phase.ENDING
	_hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_menu.ending(story.world, name, ending.text, echoes.slice(0, 5), _notice)


func _reveal() -> void:
	phase = Phase.CUTSCENE
	player.active = false
	await _hud.cards(["Rekaman lama terbuka di implanmu.\nTanggalnya malam regumu mati.", "\"Kamu bisa menyelamatkan mereka. Aku hanya butuh tanganmu.\"", "Lalu suaramu sendiri, tenang dan jelas: \"Ya.\"", "Mercy tidak pernah memakai topeng.\nMercy memakai tubuhmu."])
	player.active = true
	phase = Phase.AFTERMATH
	_hud.fade(0.0, 1.5)


func _tell(node: Dictionary, depth: int) -> void:
	for child in node.children:
		if phase == Phase.ENDING or phase == Phase.TITLE:
			return
		var spine: bool = child.has("spine")
		_hud.add_consequence(child.text, depth, Hud.RED if spine else Hud.TEXT)
		if spine:
			_hud.glitch()
		Sfx.play("click", -8.0, 0.7)
		await get_tree().create_timer(2.6, false).timeout
		await _tell(child, depth + 1)


func _spawn_scene(id: String, place: Dictionary) -> void:
	for data: Dictionary in place.people:
		var person := Person.new()
		person.setup(data.name, data.color, data.has("armed"), data.has("ghost"), data.get("look", ""))
		person.position = site_center + data.at
		_district.add_child(person)
		_cast.append(person)
		targets[data.id] = person
		person.rotation.y = PI
		if not data.has("ghost"):
			person.light_up(place.color)
	var actions: Array = story.situation.actions
	for i in actions.size():
		var way: Dictionary = place.choices[i]
		if way.how == "shoot":
			var person: Person = targets[way.target]
			person.target_hint = "%s\n[Tembak]  %s" % [person.title, actions[i].text]
			person.can_fall = func() -> bool: return phase == Phase.TRAVEL
			person.shot.connect(choose.bind(i))
		else:
			_add_prop(way.label, actions[i].text, way.at, way.time, place.color, not way.has("person")).used.connect(choose.bind(i))
	var ring := District.ring(place.cell)
	var fuse := _add_prop("Kotak listrik", "Matikan lampu di sekitar sini", ring[2] - site_center + Vector3(-2.5, 0, 2.5), 2.0, Color("ffc98a"), true)
	fuse.used.connect(func() -> void:
		_district.cut_lamps(fuse.global_position, 34.0)
		_hud.say("Gelap. Mereka harus lebih dekat untuk melihatku.")
		fuse.queue_free())
	var speaker := _add_prop("Pengeras suara jalan", "Bunyikan untuk memancing mereka", ring[6] - site_center + Vector3(2.5, 0, -2.5), 1.5, Color("9fb7ff"), true)
	speaker.used.connect(func() -> void:
		Sfx.play_at("warden", speaker.global_position, 8.0, 80.0)
		_alarm(speaker.global_position, 60.0))
	var crate := _add_prop("Peti perbekalan", "Ambil magasin dan perban", ring[5] - site_center + Vector3(5, 0, -3), 1.0, Color("7ee0a1"), true)
	crate.used.connect(func() -> void:
		player.resupply(not story.facts.has("no_ambulance"))
		if story.facts.has("free_clinic"):
			player.bandages = mini(player.bandages + 1, Player.MAX_BANDAGES)
		crate.queue_free())


func _add_prop(label: String, action: String, at: Vector3, seconds: float, color: Color, model: bool) -> Prop:
	var prop := Prop.new()
	prop.setup(label, action, seconds, color, model)
	prop.position = site_center + at
	_district.add_child(prop)
	props.append(prop)
	return prop


func _enemy_count() -> int:
	var count := 2 + story.turn / 2
	for fact in ["bounty", "hired_guns", "occupied", "curfew", "blacklist"]:
		count += int(story.facts.has(fact))
	for fact in ["mutiny", "guard_strike", "morn_doubts"]:
		count -= int(story.facts.has(fact))
	return clampi(count, 2, 7)


func _enemy_team() -> String:
	return "Morn" if story.facts.has("curfew") or story.facts.has("checkpoints") else "Ironmark"


func _spawn_enemies(cell: Vector2i, count: int, team: String) -> void:
	var ring := District.ring(cell)
	for i in count:
		var enemy := Enemy.new()
		enemy.player = player
		enemy.bullets = _bullets
		enemy.setup(team)
		var start := i * ring.size() / count
		for step in 4:
			enemy.route.append(ring[(start + step * 2) % ring.size()] + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5)))
		if enemy.route[0].distance_to(player.global_position) < 24.0:
			enemy.route.push_front(enemy.route.pop_back())
		enemy.position = enemy.route[0]
		enemy.spotted.connect(_on_spotted.bind(enemy))
		enemy.fell.connect(_drop_loot)
		_district.add_child(enemy)
		_cast.append(enemy)


func _spawn_hollowed(around: Vector3, count: int) -> void:
	for i in count:
		var enemy := Enemy.new()
		enemy.player = player
		enemy.bullets = _bullets
		enemy.setup("Hollowed")
		var angle := TAU * i / maxi(count, 1)
		for step in 3:
			enemy.route.append(around + Vector3(cos(angle + step) * 9.0, 0, 2.0 + absf(sin(angle + step)) * 8.0))
		enemy.position = enemy.route[0]
		_district.add_child(enemy)
		_cast.append(enemy)


func _spawn_citizens() -> void:
	for citizen in _citizens:
		citizen.queue_free()
	_citizens.clear()
	var stops: Array[Vector3] = []
	for x in range(-2, 3):
		for y in range(-2, 2):
			stops.append(Vector3(x * District.PITCH + 15.0, 0, y * District.PITCH + 15.0))
	for i in 12:
		var citizen := Person.new()
		citizen.wander = stops
		citizen.setup("Warga", Color.from_hsv(randf(), 0.22, randf_range(0.28, 0.5)))
		citizen.position = stops.pick_random() + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
		_district.add_child(citizen)
		_citizens.append(citizen)
	_thin_citizens()


# The streets empty as the city falls apart.
func _thin_citizens() -> void:
	var limit := maxi(0, 14 - story.turn * 2 - (4 if story.facts.has("curfew") else 0))
	while _citizens.size() > limit:
		_citizens.pop_back().queue_free()


func _apply_facts() -> void:
	_district.set_power(not story.facts.has("towers_dark"))
	_hud.compass_broken = story.facts.has("static_strikes")
	_thin_citizens()


func _scan(delta: float) -> void:
	if not Input.is_action_pressed("scan") or not player.active or _battery <= 0.0:
		_battery = minf(100.0, _battery + delta * 6.0)
		return
	_battery = maxf(0.0, _battery - delta * 22.0)
	var reach := SCAN_RANGE - 4.0 * (story.turn - 1)
	for enemy: Enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.global_position.distance_to(player.global_position) < reach:
			enemy.marked = 0.4


func _on_asked_warden() -> void:
	if _assist > 0.0:
		return
	if story.facts.has("warden_silent") and not story.facts.has("other_voice"):
		_hud.say("Aku memanggilnya. Tidak ada yang menjawab.")
		return
	if _assist_rest > 0.0:
		_hud.say("Warden: \"Sebentar. Kamu masih gemetar.\"")
		return
	_assist = ASSIST_TIME
	_assist_rest = ASSIST_REST
	_yields += 1
	story.lean("obedience", 0.25)
	Engine.time_scale = 0.45
	Sfx.play("warden")
	_hud.say("Warden: \"%s\"" % ["Lepaskan.", "Lebih mudah, bukan?", "Tutup matamu."][(_yields - 1) % 3])


func _assist_tick(delta: float) -> void:
	_assist_rest = maxf(0.0, _assist_rest - delta)
	if _assist <= 0.0:
		return
	var real := delta / Engine.time_scale
	_assist -= real
	_hud.set_trance(clampf(_assist, 0.0, 1.0))
	for enemy: Enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.global_position.distance_to(player.global_position) < 60.0:
			enemy.marked = 0.3
	if _assist <= 0.0:
		Engine.time_scale = 1.0
		_hud.set_trance(0.0)
		if _yields % 3 == 0 and phase in [Phase.TRAVEL, Phase.FINALE]:
			_lose_hours()


# Every third time, Warden keeps going after the danger is over.
func _lose_hours() -> void:
	var before := phase
	phase = Phase.CUTSCENE
	player.active = false
	var fought := _warden_fights(2)
	player.loaded = player.loaded / 4
	await _hud.cards(["Beberapa jam hilang.", "%s\nMagasinmu hampir kosong." % ("Ada yang tergeletak di jalan." if fought else "Sepatumu basah oleh sesuatu yang bukan hujan.")], 2.2)
	_place_player(_safe_spot(), site_center + Vector3.UP)
	phase = before
	_hud.fade(0.0, 1.0)


## Warden takes down the nearest enemies while Dren is out. Returns whether anyone was there.
func _warden_fights(most: int) -> bool:
	var near: Array = get_tree().get_nodes_in_group("enemies").filter(func(enemy: Enemy) -> bool: return enemy.global_position.distance_to(player.global_position) < 45.0)
	near.sort_custom(func(a: Enemy, b: Enemy) -> bool: return a.global_position.distance_squared_to(player.global_position) < b.global_position.distance_squared_to(player.global_position))
	for enemy: Enemy in near.slice(0, most):
		enemy.take_hit(1000.0, enemy.global_position + Vector3.UP, player.global_position)
	return not near.is_empty()


# The street corner closest to the last decision that no enemy is near.
func _safe_spot() -> Vector3:
	var enemies := get_tree().get_nodes_in_group("enemies")
	var best := District.START
	var best_score := INF
	for x in range(-2, 3):
		for y in range(-2, 3):
			var corner := Vector3(x * District.PITCH + District.PITCH / 2.0, 0.1, y * District.PITCH + District.PITCH / 2.0)
			if absf(corner.x) > District.HALF - 4.0 or absf(corner.z) > District.HALF - 4.0:
				continue
			var danger := 0.0
			for enemy: Enemy in enemies:
				danger += maxf(0.0, SAFE_DISTANCE - enemy.global_position.distance_to(corner)) * 20.0
			var score := corner.distance_to(_checkpoint) + danger
			if score < best_score:
				best = corner
				best_score = score
	return best


func _on_died() -> void:
	var before := phase
	phase = Phase.CUTSCENE
	Engine.time_scale = 1.0
	_assist = 0.0
	_hud.set_trance(0.0)
	_yields += 1
	story.lean("obedience", 0.25)
	_warden_fights(2)
	await _hud.cards(["Kamu jatuh.", "Warden: \"Istirahatlah. Aku yang jalan.\""], 2.0)
	player.restore()
	player.health = 80.0
	player.bandages = maxi(player.bandages, 1)
	while player.mags.size() < 2:
		player.mags.append(Player.MAGAZINE)
	for enemy: Enemy in get_tree().get_nodes_in_group("enemies"):
		enemy.calm()
	_place_player(_safe_spot(), site_center + Vector3.UP)
	phase = before
	_save_run()
	_hud.fade(0.0, 1.2)


func _on_noise(at: Vector3, reach: float) -> void:
	_alarm(at, reach)


func _alarm(at: Vector3, reach: float) -> void:
	for enemy: Enemy in get_tree().get_nodes_in_group("enemies"):
		enemy.hear(at, reach)
	if reach > 30.0:
		for citizen in _citizens:
			citizen.hear(at, 30.0)


func _on_spotted(at: Vector3, who: Enemy) -> void:
	await get_tree().create_timer(1.2, false).timeout
	if not is_instance_valid(who) or not who.is_alive():
		return
	for enemy: Enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy != who and not enemy.hollowed and enemy.global_position.distance_to(who.global_position) < Enemy.CALL_RADIUS:
			enemy.alert(at)


func _drop_loot(at: Vector3) -> void:
	var magazine := Prop.magazine()
	_district.add_child(magazine)
	magazine.global_position = at + Vector3(0.7, 0.05, 0.3)
	_loot.append(magazine)


func _collect_loot() -> void:
	if not player.active:
		return
	for magazine: Node3D in _loot.duplicate():
		if magazine.global_position.distance_to(player.global_position) < 1.8 and player.pick_up(LOOT_ROUNDS):
			_loot.erase(magazine)
			magazine.queue_free()


func _show_warden(text: String) -> void:
	if story.facts.has("warden_silent") and not story.facts.has("other_voice"):
		return
	_warden = Person.new()
	_warden.setup("Warden", Color("aeb6c4"), false, true)
	_district.add_child(_warden)
	var ahead := -player.global_basis.z * 5.5 + player.global_basis.x * 1.6
	_warden.global_position = NavigationServer3D.map_get_closest_point(player.get_world_3d().navigation_map, player.global_position + ahead)
	_warden.rotation.y = player.rotation.y + PI
	_warden_time = 9.0
	Sfx.play("warden", -6.0)
	_hud.say(text, 5.0, Color("c9d6ff"))


func _warden_tick(delta: float) -> void:
	if not is_instance_valid(_warden):
		return
	_warden_time -= delta
	if _warden_time <= 0.0 or _warden.global_position.distance_to(player.global_position) < 2.2:
		_warden.queue_free()
		_warden = null
		_hud.glitch(0.4)


func _aimed_target() -> Dictionary:
	if phase != Phase.TRAVEL or not player.active:
		return {}
	for person: Person in targets.values():
		if is_instance_valid(person) and not person.is_protected():
			var to := person.global_position + Vector3.UP - player.eye()
			if to.length() < 16.0 and player.forward().dot(to.normalized()) > 0.985:
				return {"hint": person.target_hint}
	return {}


func _describe_choices() -> Array:
	var place: Dictionary = Sites.PLACES[story.situation.id]
	var lines := []
	for i in story.situation.actions.size():
		var way: Dictionary = place.choices[i]
		var how: String = "Tembak" if way.how == "shoot" else way.label
		lines.append("•  %s  (%s)" % [story.situation.actions[i].text, how])
	return lines


func _place_player(at: Vector3, toward: Vector3) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.face(toward)
	player.active = true


func _drop_props() -> void:
	for prop in props:
		if is_instance_valid(prop):
			prop.queue_free()
	props.clear()
	targets.clear()


func _clear_cast(beyond := 0.0) -> void:
	_drop_props()
	var kept: Array[Node3D] = []
	for actor in _cast:
		if not is_instance_valid(actor):
			continue
		if actor.global_position.distance_to(player.global_position) >= beyond or actor is Person:
			actor.queue_free()
		else:
			kept.append(actor)
	_cast = kept


func _turn_name(turn: int) -> String:
	return "Keputusan %d" % turn


func _show_title() -> void:
	phase = Phase.TITLE
	get_tree().paused = false
	Engine.time_scale = 1.0
	player.active = false
	_hud.visible = false
	_title_camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_menu.title(int(multiverse.get("worlds", 0)) + 1, not _read(RUN, _valid_run).is_empty(), _notice)
	_notice = ""


func _on_menu(what: String) -> void:
	var parts := what.split(":")
	match parts[0]:
		"new", "continue":
			start_world(_read(RUN, _valid_run) if parts[0] == "continue" else {})
		"resume":
			_menu.close()
			_hud.visible = true
			get_tree().paused = false
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		"controls":
			_menu.controls(parts[1])
		"settings":
			_menu.settings(parts[1])
		"saved":
			Settings.save()
			_district.show_reflections()
			_title_camera.attributes.dof_blur_far_enabled = Settings.depth_of_field
			_on_menu(parts[1])
		"pause":
			_menu.pause()
		"title":
			if get_tree().paused:
				var problem := _save_run()
				if problem:
					_menu.pause(problem)
					return
			if phase in [Phase.TITLE, Phase.ENDING]:
				_show_title()
			else:
				get_tree().paused = false
				get_tree().reload_current_scene()
		"studio":
			get_tree().change_scene_to_file("res://studio.tscn")
		"quit":
			get_tree().quit()


func _save_run() -> String:
	var problem := _write(RUN, {"multiverse": multiverse, "seed": _seed, "choices": _choices, "yields": _yields, "player": player.to_save()})
	if problem:
		_hud.say(problem, 6.0, Hud.RED)
	return problem


func _valid_worlds(data: Dictionary) -> bool:
	return _is_number(data.get("worlds", 0)) and data.get("seen", {}) is Dictionary and data.get("facts", []) is Array \
		and data.get("seen", {}).values().all(_is_number) \
		and data.get("facts", []).all(func(fact: Variant) -> bool: return fact is String)


func _valid_run(data: Dictionary) -> bool:
	var choices: Variant = data.get("choices", [])
	var body: Variant = data.get("player", {})
	var worlds: Variant = data.get("multiverse", {})
	return _is_number(data.get("seed")) and _is_number(data.get("yields", 0)) \
		and choices is Array and choices.size() <= Story.TURNS and choices.all(func(choice: Variant) -> bool: return _is_number(choice) and int(choice) in [0, 1, 2]) \
		and body is Dictionary and body.get("mags", []) is Array and body.get("mags", []).all(_is_number) \
		and ["health", "bleeding", "bandages", "loaded"].all(func(key: String) -> bool: return _is_number(body.get(key, 0))) \
		and worlds is Dictionary and _valid_worlds(worlds)


func _is_number(value: Variant) -> bool:
	return value is float or value is int


func _read(path: String, valid: Callable) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary and valid.call(data):
		return data
	# Keep the unreadable file instead of overwriting it at the next save.
	DirAccess.rename_absolute(path, path + ".rusak")
	_notice = "Simpanan lama tidak terbaca, jadi disisihkan sebagai cadangan."
	return {}


func _write(path: String, data: Dictionary) -> String:
	# Write beside the old file, then swap, so a crash never leaves half a save.
	var fresh := path + ".baru"
	var file := FileAccess.open(fresh, FileAccess.WRITE)
	if file == null:
		return "Gagal menyimpan: %s" % error_string(FileAccess.get_open_error())
	file.store_string(JSON.stringify(data))
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(fresh, path)
	return "" if error == OK else "Gagal menyimpan: %s" % error_string(error)


func _build_rain() -> void:
	_rain = GPUParticles3D.new()
	_rain.amount = 2600
	_rain.lifetime = 0.8
	_rain.preprocess = 0.8
	_rain.visibility_aabb = AABB(Vector3(-22, -16, -22), Vector3(44, 20, 44))
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = Vector3(18, 0.5, 18)
	motion.direction = Vector3(0.06, -1, 0.03)
	motion.spread = 1.0
	motion.initial_velocity_min = 15.0
	motion.initial_velocity_max = 18.0
	motion.gravity = Vector3.ZERO
	_rain.process_material = motion
	var drop := BoxMesh.new()
	drop.size = Vector3(0.008, 0.42, 0.008)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.68, 0.78, 0.95, 0.22)
	drop.material = material
	_rain.draw_pass_1 = drop
	add_child(_rain)
