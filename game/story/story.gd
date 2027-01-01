extends RefCounted

const Data := preload("res://story/data.gd")
const TURNS := 6
const DECAY := 0.6
const MIN_STRENGTH := 0.1
const MAX_REACTIONS := 3
const START_STRENGTH := 0.55
const RUMOR := 0.25

var world: int
var turn := 1
var situation: Dictionary
var facts := {}
var used := {}
var events: Array[Dictionary] = []

var _rng := RandomNumberGenerator.new()
var _seen: Dictionary
var _meaning := {}


func _init(multiverse: Dictionary, rng_seed: int) -> void:
	_rng.seed = rng_seed
	world = int(multiverse.get("worlds", 0)) + 1
	_seen = multiverse.get("seen", {})
	for fact in multiverse.get("facts", []):
		facts["echo:" + fact] = true
	_next_situation()


func is_over() -> bool:
	return turn > TURNS


## Applies the player's choice and returns the tree of consequences.
func act(index: int) -> Dictionary:
	var action: Dictionary = situation.actions[index]
	_set_facts(action.sets)
	for tag in action.tags:
		_meaning[tag] = _meaning.get(tag, 0.0) + action.tags[tag]
	var root := {"who": "Kamu", "text": action.text, "strength": START_STRENGTH, "children": []}
	_grow(root, {"tags": action.tags, "seen": action.seen, "sets": action.sets, "turn": turn})
	if Data.SPINE.has(turn):
		var beat: Array = Data.SPINE[turn]
		facts[beat[0]] = true
		root.children.append({"who": "Oskarn", "text": beat[1], "strength": 1.0, "children": [], "spine": true})
	turn += 1
	if not is_over():
		_next_situation()
	return root


## Share of attention each character gives to everything that happened so far.
func attention() -> Dictionary:
	var result := {}
	var total := 0.0
	for who in Data.CARES:
		result[who] = _memory(who)
		total += result[who]
	if total > 0.0:
		for who in result:
			result[who] /= total
	return result


func ending() -> String:
	var best := ""
	var best_score := -1.0
	for name in Data.ENDINGS:
		var score := _dot(Data.ENDINGS[name].weights, _meaning)
		if score > best_score:
			best = name
			best_score = score
	return best


## Shifts the ending without an explicit choice, such as letting Warden act.
func lean(tag: String, amount: float) -> void:
	_meaning[tag] = _meaning.get(tag, 0.0) + amount


## What the next world inherits from this one.
func to_multiverse() -> Dictionary:
	var seen := _seen.duplicate()
	for id in used:
		seen[id] = int(seen.get(id, 0)) + 1
	var own := facts.keys().filter(func(fact: String) -> bool: return not fact.begins_with("echo:"))
	return {"worlds": world, "seen": seen, "facts": own}


func _grow(node: Dictionary, event: Dictionary) -> void:
	events.append(event)
	var strength: float = node.strength * DECAY
	if strength < MIN_STRENGTH:
		return
	var reacted := {}
	for i in MAX_REACTIONS:
		# The first reaction to the player's choice is certain, and is about that choice.
		var certain: bool = i == 0 and node.who == "Kamu"
		if not certain and _rng.randf() > node.strength:
			return
		var piece := _pick_reaction(event, reacted, certain)
		if piece.is_empty():
			return
		reacted[piece.who] = true
		used[piece.id] = true
		_set_facts(piece.sets)
		var child := {"id": piece.id, "who": piece.who, "text": piece.text, "strength": strength, "children": []}
		node.children.append(child)
		_grow(child, {"tags": piece.tags, "seen": [], "sets": piece.sets, "turn": turn})


func _pick_reaction(event: Dictionary, reacted: Dictionary, direct_only: bool) -> Dictionary:
	var options: Array[Dictionary] = []
	var weights := PackedFloat32Array()
	for piece in Data.PIECES:
		if used.has(piece.id) or reacted.has(piece.who) or not _allowed(piece):
			continue
		if direct_only and not _is_direct(piece, event):
			continue
		var match_score := 0.0
		for tag in piece.on:
			match_score += event.tags.get(tag, 0.0) * Data.CARES[piece.who].get(tag, 0.0)
		if match_score <= 0.0:
			continue
		options.append(piece)
		weights.append(match_score * _knows(piece.who, event) * (1.0 + _memory(piece.who)) * _novelty(piece.id) * _relevance(piece, event))
	return {} if options.is_empty() else options[_rng.rand_weighted(weights)]


func _allowed(piece: Dictionary) -> bool:
	return piece.get("needs", []).all(func(fact: String) -> bool: return facts.has(fact)) \
		and not piece.get("blocks", []).any(func(fact: String) -> bool: return facts.has(fact))


# Direct consequences of this event first, then follow-ups to older events.
func _relevance(piece: Dictionary, event: Dictionary) -> float:
	if not piece.has("needs"):
		return 1.0
	return 8.0 if _is_direct(piece, event) else 2.0


func _is_direct(piece: Dictionary, event: Dictionary) -> bool:
	return piece.get("needs", []).any(func(fact: String) -> bool: return fact in event.sets)


func _memory(who: String) -> float:
	var total := 0.0
	for event in events:
		total += _dot(Data.CARES[who], event.tags) * _knows(who, event) * pow(0.7, turn - event.turn)
	return total


# Warden lives in Dren's head, so nothing is hidden from it.
func _knows(who: String, event: Dictionary) -> float:
	return 1.0 if who == "Warden" or event.seen.is_empty() or who in event.seen else RUMOR


func _novelty(id: String) -> float:
	return pow(1.0 + float(_seen.get(id, 0)), -2.0)


func _dot(a: Dictionary, b: Dictionary) -> float:
	var total := 0.0
	for key in a:
		total += a[key] * b.get(key, 0.0)
	return total


func _set_facts(names: Array) -> void:
	for fact in names:
		facts[fact] = true


func _next_situation() -> void:
	var options: Array[Dictionary] = []
	var weights := PackedFloat32Array()
	for option in Data.SITUATIONS:
		if not used.has(option.id) and turn >= option.get("min_turn", 1):
			options.append(option)
			weights.append(_novelty(option.id))
	situation = options[_rng.rand_weighted(weights)]
	used[situation.id] = true
