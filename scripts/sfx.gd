extends Node
## Все звуки синтезируются при запуске, внешние аудиофайлы не нужны.

const RATE := 22050
var streams: Dictionary = {}
var _pool: Array = []
var _pool3d: Array = []
var _next = 0
var _next3d = 0
var _rng = RandomNumberGenerator.new()

func _ready() -> void:
	_rng.seed = 7
	# имя: [длительность, громкость шума, частота тона, громкость тона, затухание, фильтр]
	var defs = {
		"shot_pistol": [0.25, 0.9, 140.0, 0.5, 18.0, 0.6],
		"shot_rifle": [0.3, 1.0, 90.0, 0.7, 14.0, 0.45],
		"shot_smg": [0.2, 0.85, 190.0, 0.4, 24.0, 0.65],
		"shot_silenced": [0.16, 0.45, 120.0, 0.25, 30.0, 0.2],
		"shot_sniper": [0.6, 1.0, 65.0, 0.9, 7.0, 0.35],
		"shot_shotgun": [0.45, 1.0, 75.0, 0.8, 10.0, 0.25],
		"zap": [0.35, 0.6, 1900.0, 0.5, 9.0, 0.9],
		"knife": [0.18, 0.5, 0.0, 0.0, 16.0, 0.9],
		"reload_pistol": [0.12, 0.4, 900.0, 0.3, 40.0, 0.8],
		"reload_rifle": [0.16, 0.45, 520.0, 0.35, 30.0, 0.7],
		"switch": [0.1, 0.3, 700.0, 0.2, 35.0, 0.8],
		"empty": [0.05, 0.3, 1500.0, 0.2, 80.0, 0.9],
		"hit": [0.1, 0.5, 220.0, 0.5, 35.0, 0.3],
		"headshot": [0.2, 0.3, 1250.0, 0.6, 18.0, 0.7],
		"hurt": [0.3, 0.2, 180.0, 0.7, 10.0, 0.2],
		"fall": [0.35, 0.8, 60.0, 0.6, 10.0, 0.12],
		"land": [0.18, 0.6, 80.0, 0.4, 20.0, 0.15],
		"step_concrete": [0.09, 0.5, 0.0, 0.0, 45.0, 0.35],
		"step_metal": [0.12, 0.3, 430.0, 0.35, 32.0, 0.7],
		"step_wood": [0.1, 0.35, 170.0, 0.4, 40.0, 0.25],
		"step_dirt": [0.12, 0.45, 0.0, 0.0, 30.0, 0.15],
		"ui": [0.05, 0.0, 880.0, 0.4, 50.0, 1.0],
		"bandage": [0.4, 0.3, 0.0, 0.0, 6.0, 0.5],
		"break": [0.4, 0.8, 110.0, 0.3, 9.0, 0.4],
		"impact": [0.07, 0.6, 0.0, 0.0, 55.0, 0.6],
	}
	for n in defs:
		var d: Array = defs[n]
		streams[n] = _synth(d[0], d[1], d[2], d[3], d[4], d[5])
	streams["ambient"] = _loop_ambient()
	streams["music"] = _loop_music()
	for i in 10:
		var p = AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
		var p3 = AudioStreamPlayer3D.new()
		p3.max_distance = 60.0
		p3.unit_size = 8.0
		add_child(p3)
		_pool3d.append(p3)

func _wav(data: PackedByteArray, loop: bool) -> AudioStreamWAV:
	var s = AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = data.size() / 2
	return s

func _synth(dur: float, noise: float, freq: float, tone: float, decay: float, lp: float) -> AudioStreamWAV:
	var n = int(dur * RATE)
	var data = PackedByteArray()
	data.resize(n * 2)
	var prev = 0.0
	for i in n:
		var t = float(i) / RATE
		prev += (_rng.randf_range(-1.0, 1.0) - prev) * lp
		var v = (prev * noise + sin(TAU * freq * t) * tone) * exp(-t * decay)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	return _wav(data, false)

func _loop_ambient() -> AudioStreamWAV:
	var n = RATE * 4
	var data = PackedByteArray()
	data.resize(n * 2)
	var prev = 0.0
	for i in n:
		prev += (_rng.randf_range(-1.0, 1.0) - prev) * 0.02
		var swell = 0.6 + 0.4 * sin(TAU * float(i) / n)
		data.encode_s16(i * 2, int(clampf(prev * swell, -1.0, 1.0) * 9000.0))
	return _wav(data, true)

func _loop_music() -> AudioStreamWAV:
	var notes = [110.0, 130.8, 98.0, 123.5]
	var n = RATE * 8
	var data = PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t = float(i) / RATE
		var f: float = notes[int(t / 2.0) % 4]
		var env = sin(PI * fmod(t, 2.0) / 2.0)
		var v = (sin(TAU * f * t) + 0.5 * sin(TAU * f * 1.5 * t) + 0.25 * sin(TAU * f * 2.0 * t)) * env
		data.encode_s16(i * 2, int(v * 4500.0))
	return _wav(data, true)

func play(sound: String, pitch: float = 1.0) -> void:
	if not streams.has(sound):
		return
	var p: AudioStreamPlayer = _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = streams[sound]
	p.bus = "SFX"
	p.pitch_scale = pitch
	p.play()

func play_at(sound: String, pos: Vector3, pitch: float = 1.0) -> void:
	if not streams.has(sound):
		return
	var p: AudioStreamPlayer3D = _pool3d[_next3d]
	_next3d = (_next3d + 1) % _pool3d.size()
	p.stream = streams[sound]
	p.bus = "SFX"
	p.pitch_scale = pitch
	p.global_position = pos
	p.play()

func make_loop(sound: String, bus: String, parent: Node) -> void:
	var p = AudioStreamPlayer.new()
	p.stream = streams[sound]
	p.bus = bus
	parent.add_child(p)
	p.play()
