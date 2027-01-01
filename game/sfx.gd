extends Node

# Every sound is synthesized at startup, so the game ships without audio files.
const RATE := 22050

var _streams := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	_rng.seed = 1
	_streams.shot = _make(0.45, func(t: float) -> float: return _noise() * exp(-t * 16.0) + sin(t * 420.0 * exp(-t * 9.0)) * exp(-t * 11.0))
	_streams.impact = _make(0.12, func(t: float) -> float: return _noise() * exp(-t * 45.0) * 0.6)
	_streams.step = _make(0.11, func(t: float) -> float: return _noise() * exp(-t * 55.0) * 0.25 + sin(t * 380.0) * exp(-t * 50.0) * 0.3)
	_streams.hurt = _make(0.3, func(t: float) -> float: return sin(t * 520.0 * exp(-t * 4.0)) * exp(-t * 10.0) * 0.8 + _noise() * exp(-t * 30.0) * 0.4)
	_streams.reload = _make(0.5, func(t: float) -> float: return _noise() * (exp(-absf(t - 0.05) * 120.0) + exp(-absf(t - 0.36) * 90.0)) * 0.5)
	_streams.click = _make(0.05, func(t: float) -> float: return sin(t * 5200.0) * exp(-t * 90.0) * 0.3)
	_streams.hack = _make(0.35, func(t: float) -> float: return signf(sin(t * (2200.0 + floorf(t * 24.0) * 420.0))) * exp(-t * 6.0) * 0.14)
	_streams.warden = _make(1.6, func(t: float) -> float: return (sin(t * 330.0) + sin(t * 349.0) + sin(t * 165.0)) * sin(minf(t / 1.6, 1.0) * PI) * 0.22)
	_streams.growl = _make(0.8, func(t: float) -> float: return signf(sin(t * 300.0 + sin(t * 60.0) * 4.0)) * sin(t / 0.8 * PI) * 0.18 + _noise() * 0.06)
	_streams.choice = _make(1.2, func(t: float) -> float: return (sin(t * 220.0 * TAU / 4.0) + sin(t * 277.0 * TAU / 4.0)) * exp(-t * 3.0) * 0.35)
	_streams.rain = _loop(3.0, func(_t: float) -> float: return _noise() * 0.16)
	_streams.hum = _loop(4.0, func(t: float) -> float: return (sin(t * 55.0 * TAU) * 0.5 + sin(t * 82.5 * TAU) * 0.25 + sin(t * 110.25 * TAU) * 0.15) * (0.7 + 0.3 * sin(t * TAU / 4.0)) * 0.3)

	_ambience("rain", -15.0)
	_ambience("hum", -17.0)


func play(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = _streams[sound]
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.finished.connect(player.queue_free)
	add_child(player)
	player.play()


func play_at(sound: String, at: Vector3, volume_db := 0.0, reach := 60.0) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = _streams[sound]
	player.volume_db = volume_db
	player.max_distance = reach
	player.unit_size = 8.0
	player.pitch_scale = randf_range(0.93, 1.07)
	player.finished.connect(player.queue_free)
	add_child(player)
	player.global_position = at
	player.play()


func _ambience(sound: String, volume_db: float) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = _streams[sound]
	player.volume_db = volume_db
	add_child(player)
	player.play()


func _noise() -> float:
	return _rng.randf_range(-1.0, 1.0)


func _make(seconds: float, wave: Callable) -> AudioStreamWAV:
	var count := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		data.encode_s16(i * 2, int(clampf(wave.call(float(i) / RATE), -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream


func _loop(seconds: float, wave: Callable) -> AudioStreamWAV:
	var stream := _make(seconds, wave)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = int(seconds * RATE)
	return stream
