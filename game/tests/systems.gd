extends SceneTree

# Saving, resuming, pausing, going down, losing hours, and blackouts, driven through the real scene.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("GAGAL: ", message)


func _main() -> Node:
	return current_scene


func _until(check: Callable, what: String, seconds := 90.0) -> void:
	var left := seconds * 60.0
	while not check.call() and left > 0.0:
		left -= 1.0
		await physics_frame
	_expect(left > 0.0, "tidak pernah terjadi: " + what)


func _traveling() -> bool:
	return _main() != null and _main().phase == _main().Phase.TRAVEL and _main().player.active


func _run() -> void:
	change_scene_to_file("res://main.tscn")
	await _until(func() -> bool: return _main() != null and _main().is_node_ready(), "layar judul")
	_main()._on_menu("new")
	_expect(not _main().player.active, "pemain sudah aktif di balik layar pembuka")
	await _until(_traveling, "giliran pertama")
	await _check_stray_bullet()

	_main().choose(0)
	await _until(func() -> bool: return _main().phase == _main().Phase.AFTERMATH, "dampak pilihan")
	_main().player.take_hit(1000.0, _main().player.global_position + Vector3.UP, Vector3.ZERO)
	await _until(func() -> bool: return _traveling() and _main().story.turn == 2, "lanjut setelah jatuh di tengah dampak")
	_expect(_main().player.health > 50.0, "pemain bangkit dengan darah terlalu sedikit")
	_expect(_main().player.mags.size() >= 2, "pemain bangkit tanpa cadangan peluru")

	_main().player.take_hit(1000.0, _main().player.global_position + Vector3.UP, Vector3.ZERO)
	await _until(_traveling, "bangkit setelah jatuh di jalan")
	var nearest := INF
	for enemy: Node3D in get_nodes_in_group("enemies"):
		nearest = minf(nearest, enemy.global_position.distance_to(_main().player.global_position))
	_expect(nearest > 15.0, "bangkit terlalu dekat musuh: %.1f m" % nearest)

	while _main()._yields % 3 != 2:
		_main()._yields += 1
	_main()._assist_rest = 0.0
	_main().player.asked_warden.emit()
	_expect(Engine.time_scale < 1.0, "waktu tidak melambat saat Warden membantu")
	await _until(func() -> bool: return _main().phase == _main().Phase.CUTSCENE, "jam yang hilang")
	await _until(_traveling, "kembali dari jam yang hilang")
	_expect(is_equal_approx(Engine.time_scale, 1.0), "waktu tidak kembali normal")

	var press := InputEventAction.new()
	press.action = "pause"
	press.pressed = true
	Input.parse_input_event(press)
	await process_frame
	await process_frame
	_expect(paused, "Esc tidak menjeda")
	var seed_before: int = _main()._seed
	var situation: String = _main().story.situation.id
	var yields: int = _main()._yields
	var old := _main()
	old._on_menu("title")
	await _until(func() -> bool: return _main() != null and not is_instance_valid(old) and _main().is_node_ready(), "kembali ke judul")
	_expect(not paused, "layar judul masih terjeda")
	var loops := root.get_node("Sfx").get_children().filter(func(node: Node) -> bool: return node is AudioStreamPlayer and node.stream.loop_mode != AudioStreamWAV.LOOP_DISABLED)
	_expect(loops.size() == 2, "suara latar menumpuk: %d" % loops.size())
	_main()._on_menu("continue")
	await _until(_traveling, "lanjutkan simpanan")
	_expect(_main()._seed == seed_before and _main().story.turn == 2, "simpanan kembali ke tempat yang salah")
	_expect(_main().story.situation.id == situation, "situasi berubah setelah dilanjutkan")
	_expect(_main()._yields == yields, "catatan Warden hilang setelah dilanjutkan")

	_main().story.facts["towers_dark"] = true
	_main()._apply_facts()
	_expect(_main()._district.lamps.all(func(lamp: Light3D) -> bool: return not lamp.visible), "lampu tetap menyala saat padam")

	for broken: String in ["{rusak", "[]", '{"seed":1,"choices":[9]}', '{"seed":1,"choices":[0],"player":[]}', '{"seed":1,"multiverse":{"facts":[3]}}', "{}"]:
		DirAccess.remove_absolute("user://run.json.rusak")
		var file := FileAccess.open("user://run.json", FileAccess.WRITE)
		file.store_string(broken)
		file.close()
		_expect(_main()._read("user://run.json", _main()._valid_run).is_empty(), "file rusak dianggap sah: " + broken)
		_expect(FileAccess.file_exists("user://run.json.rusak"), "file rusak tidak disisihkan: " + broken)
	_expect(_main()._write("user://tidak/ada/run.json", {}) != "", "gagal simpan tidak dilaporkan")

	_check_settings()
	_check_figures()
	_check_reflections()
	await _check_studio()
	print("SISTEM LULUS" if failures == 0 else "SISTEM GAGAL: %d" % failures)
	quit(1 if failures else 0)


func _check_stray_bullet() -> void:
	var person: Node3D = load("res://actors/person.gd").new()
	var fell := [false]
	person.target_hint = "sasaran"
	person.setup("Sasaran", Color.WHITE)
	_main()._district.add_child(person)
	person.global_position = Vector3(0, 30, 0)
	person.shot.connect(func() -> void: fell[0] = true)
	person.set_physics_process(false)
	await physics_frame
	await physics_frame
	var bullets: Node3D = _main()._bullets
	for by_player: bool in [false, true]:
		bullets._bullets.clear()
		bullets.fire(Vector3(0, 31, 4), Vector3.FORWARD, 50.0, _main().player, by_player)
		bullets._physics_process(1.0 / 60.0)
		_expect(fell[0] == by_player, "peluru musuh memicu pilihan cerita" if not by_player else "peluru pemain tidak kena sasaran")
	person.queue_free()


func _check_settings() -> void:
	var settings := root.get_node("Settings")
	settings.volume = 0.35
	settings.save()
	var saved := ConfigFile.new()
	_expect(saved.load(settings.PATH) == OK and is_equal_approx(saved.get_value("play", "volume", 0.0), 0.35), "pengaturan tidak tersimpan")


func _check_figures() -> void:
	var Body: GDScript = load("res://actors/body.gd")
	var place := Node3D.new()
	root.add_child(place)
	for kind: String in ["soldier", "hollow", "ghost"] + Array(Body.LOOKS):
		var body: Node3D = Body.new()
		place.add_child(body)
		body.build(Color.WHITE, Color.WHITE, kind)
		for figure: MeshInstance3D in body.skeleton().get_children().filter(func(node: Node) -> bool: return node is MeshInstance3D):
			_expect(figure.skin != null and figure.skin.get_bind_count() == Body.RIG.size(), "model tidak menempel ke tulang: " + kind)
			for surface in figure.mesh.get_surface_count():
				var weights: PackedFloat32Array = figure.mesh.surface_get_arrays(surface)[Mesh.ARRAY_WEIGHTS]
				var even := true
				for i in range(0, weights.size(), 4):
					even = even and absf(weights[i] + weights[i + 1] + weights[i + 2] + weights[i + 3] - 1.0) < 0.01
				_expect(even and not weights.is_empty(), "bobot tulang tidak berjumlah satu: " + kind)
		for name: String in Body.EXPRESSIONS + Body.FACES:
			_expect(body._face.find_blend_shape_by_name(name) >= 0, "wajah kehilangan bentuk %s: %s" % [name, kind])
		for ankle: Vector3 in [Vector3(0.1, 0.085, 0.0), Vector3(0.1, 0.3, -0.25), Vector3(0.08, 0.15, 0.3)]:
			body._step(1, ankle, 0.0)
			var foot: Vector3 = body.skeleton().get_bone_global_pose(Body.Bone.FOOT_R).origin
			_expect(foot.distance_to(ankle) < 0.03, "IK kaki meleset %.3f m: %s" % [foot.distance_to(ankle), kind])
	place.queue_free()


# The traced street must know every tower exactly where it stands.
func _check_reflections() -> void:
	var district: Node3D = _main()._district
	var image: Image = district._ground.get_shader_parameter("buildings").get_image()
	var known := 0
	for row in image.get_height():
		for i in range(0, image.get_width(), 2):
			known += int(image.get_pixel(i, row).b > 0.0)
	var towers := district.get_children().filter(func(node: Node) -> bool: return node is StaticBody3D and node.get_script() == null and node.get_child_count() > 1 and node.get_child(1) is MeshInstance3D and node.get_child(1).material_override == district._walls)
	_expect(known == towers.size() and known > 60, "data ray tracing tidak cocok dengan gedung: %d dari %d" % [known, towers.size()])


func _check_studio() -> void:
	change_scene_to_file("res://studio.tscn")
	await _until(func() -> bool: return _main() != null and _main().has_method("show_model"), "studio 3D")
	var studio := _main()
	for view in studio.VIEWS.size():
		studio._view = view
		for model in studio.MODELS.size():
			studio.show_model(model)
			await physics_frame
			_expect(studio._stand.get_child_count() == 1, "studio tidak menampilkan: " + studio.MODELS[model])
	studio.leave()
	await _until(func() -> bool: return _main() != null and _main().has_method("start_world"), "kembali dari studio")
