extends SceneTree

# Run: godot --headless --path game -s tests/story_test.gd
const Story := preload("res://story/story.gd")
const Data := Story.Data
const WORLDS := 8

var _failures := 0


func _init() -> void:
	_check_data()
	_check_repeatable()
	_check_worlds()
	print("GAGAL: %d" % _failures if _failures else "LULUS")
	quit(1 if _failures else 0)


func _expect(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		printerr("GAGAL: ", message)


func _check_data() -> void:
	var spine: Array = Data.SPINE.values().map(func(beat: Array) -> String: return beat[0])
	var known := {}
	for fact in spine:
		known[fact] = true
	for situation in Data.SITUATIONS:
		for action in situation.actions:
			for fact in action.sets:
				known[fact] = true
	for piece in Data.PIECES:
		_expect(Data.CARES.has(piece.who), "%s: tokoh tidak dikenal" % piece.id)
		for fact in piece.sets:
			known[fact] = true
			_expect(fact not in spine, "%s mengubah tulang punggung cerita" % piece.id)
	for piece in Data.PIECES:
		for fact in piece.get("needs", []) + piece.get("blocks", []):
			_expect(known.has(fact.trim_prefix("echo:")), "%s butuh fakta yang tidak ada: %s" % [piece.id, fact])

	for situation in Data.SITUATIONS:
		for action in situation.actions:
			var direct := Data.PIECES.filter(_answers.bind(action)).size()
			_expect(direct >= 3, "%s: baru %d dampak langsung" % [action.text, direct])


func _answers(piece: Dictionary, action: Dictionary) -> bool:
	return piece.has("needs") and piece.needs.all(func(fact: String) -> bool: return fact in action.sets) \
		and piece.on.any(func(tag: String) -> bool: return action.tags.has(tag) and Data.CARES[piece.who].has(tag))


func _check_repeatable() -> void:
	_expect(_play({}, 7, [0, 1, 2, 0, 1, 2]).log == _play({}, 7, [0, 1, 2, 0, 1, 2]).log, "bibit sama harus menghasilkan cerita sama")


func _check_worlds() -> void:
	var appeared := {}
	var endings := {}
	var overlap := {true: 0.0, false: 0.0}
	var identical := 0
	var compared := 0
	var sizes := 0
	var runs := 0
	var fresh := PackedFloat32Array()
	fresh.resize(WORLDS)
	for chain in 60:
		for remembers in [true, false]:
			var multiverse := {}
			var previous := {}
			var met := {}
			for replay in WORLDS:
				# Same habit every replay, so differences come from the algorithm.
				var habit := [chain % 3, chain / 3 % 3, chain / 9 % 3, chain % 3, chain / 3 % 3, chain / 9 % 3]
				var run := _play(multiverse, chain * 100 + replay, habit)
				var next: Dictionary = JSON.parse_string(JSON.stringify(run.multiverse))
				multiverse = next if remembers else {}
				if not previous.is_empty():
					overlap[remembers] += _overlap(previous, run.pieces)
					if remembers:
						compared += 1
						identical += int(previous == run.pieces)
				previous = run.pieces
				if remembers:
					runs += 1
					sizes += run.pieces.size()
					endings[run.ending] = endings.get(run.ending, 0) + 1
					appeared.merge(run.pieces)
					var unseen: int = run.pieces.keys().filter(func(id: String) -> bool: return not met.has(id)).size()
					fresh[replay] += 100.0 * unseen / maxi(1, run.pieces.size()) / 60
					met.merge(run.pieces)
	for piece in Data.PIECES:
		_expect(appeared.has(piece.id), "%s tidak pernah muncul" % piece.id)
	for name in Data.ENDINGS:
		_expect(endings.has(name), "akhir '%s' tidak pernah tercapai" % name)
	_expect(identical == 0, "%d dari %d permainan ulang identik" % [identical, compared])
	_expect(overlap[true] < overlap[false], "ingatan antar dunia harus mengurangi kemiripan")
	print("%d permainan, rata-rata %.1f reaksi" % [runs, float(sizes) / runs])
	print("kemiripan reaksi antar permainan ulang: %.0f%% dengan ingatan, %.0f%% tanpa" % [100 * overlap[true] / compared, 100 * overlap[false] / compared])
	print("reaksi yang belum pernah dilihat, dunia 1 sampai %d: %s" % [WORLDS, ", ".join(Array(fresh).map(func(share: float) -> String: return "%.0f%%" % share))])
	print("akhir: ", endings)


func _play(multiverse: Dictionary, rng_seed: int, habit: Array) -> Dictionary:
	var story := Story.new(multiverse, rng_seed)
	var log: Array = []
	while not story.is_over():
		var action: Dictionary = story.situation.actions[habit[story.turn - 1]]
		var node := story.act(habit[story.turn - 1])
		_check_tree(node, 0)
		var first: String = node.children[0].get("id", "") if node.children else ""
		_expect(Data.PIECES.any(func(piece: Dictionary) -> bool: return piece.id == first \
			and piece.get("needs", []).any(func(fact: String) -> bool: return fact in action.sets)), "reaksi pertama bukan soal pilihan: %s" % action.text)
		log.append(node)
	for beat in Data.SPINE.values():
		_expect(story.facts.has(beat[0]), "tulang punggung hilang: %s" % beat[0])
	var pieces := {}
	for piece in Data.PIECES:
		if story.used.has(piece.id):
			pieces[piece.id] = true
	return {"log": log, "pieces": pieces, "ending": story.ending(), "multiverse": story.to_multiverse()}


func _check_tree(node: Dictionary, depth: int) -> void:
	var reactions: Array = node.children.filter(func(child: Dictionary) -> bool: return not child.has("spine"))
	_expect(depth <= 3, "pohon terlalu dalam")
	_expect(reactions.size() <= Story.MAX_REACTIONS, "terlalu banyak reaksi")
	for child in reactions:
		_check_tree(child, depth + 1)


func _overlap(a: Dictionary, b: Dictionary) -> float:
	var shared := a.keys().filter(func(id: String) -> bool: return b.has(id)).size()
	var union := a.size() + b.size() - shared
	return float(shared) / union if union else 1.0
