extends Node
## إعدادات عامة: الخط العربي، أزرار التحكم، والأصوات المولّدة برمجياً.

const CHARACTERS := [
	{"name": "عمر", "desc": "طالب هندسة، هادئ ويحب الألغاز"},
	{"name": "ليلى", "desc": "طالبة طب، دقيقة الملاحظة"},
	{"name": "يوسف", "desc": "ميكانيكي، يفهم الآلات"},
	{"name": "مريم", "desc": "مصممة، ذاكرتها بصرية قوية"},
]

var font: SystemFont
var theme: Theme
var _sfx := {}
var _players: Array[AudioStreamPlayer] = []


func _ready() -> void:
	_setup_font()
	_setup_input()
	_build_sounds()
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


func _setup_font() -> void:
	font = SystemFont.new()
	font.font_names = PackedStringArray([
		"Noto Naskh Arabic", "Noto Sans Arabic", "Noto Kufi Arabic", "Segoe UI",
		"Tahoma", "Arial", "Roboto", "Droid Sans", "sans-serif"])
	font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	theme = Theme.new()
	theme.default_font = font
	theme.default_font_size = 24
	get_tree().root.theme = theme


func _setup_input() -> void:
	_add_keys("move_forward", [KEY_W, KEY_UP])
	_add_keys("move_back", [KEY_S, KEY_DOWN])
	_add_keys("move_left", [KEY_A, KEY_LEFT])
	_add_keys("move_right", [KEY_D, KEY_RIGHT])
	_add_keys("interact", [KEY_E, KEY_F])
	_add_keys("sprint", [KEY_SHIFT])
	_add_keys("pause", [KEY_ESCAPE])


func _add_keys(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)


# ---------------------------------------------------------------- الأصوات

func _build_sounds() -> void:
	_sfx["click"] = _tone([1800.0], 0.05, 0.25, 0.3, 60.0)
	_sfx["key"] = _tone([1200.0, 1210.0], 0.08, 0.3, 0.0, 30.0)
	_sfx["ok"] = _seq([[880.0, 0.12], [1320.0, 0.25]], 0.35)
	_sfx["wrong"] = _tone([110.0, 117.0, 220.0], 0.5, 0.45, 0.25, 3.0)
	_sfx["alarm"] = _seq([[660.0, 0.18], [440.0, 0.18], [660.0, 0.18], [440.0, 0.25]], 0.35)
	_sfx["door"] = _tone([55.0, 82.0], 1.3, 0.5, 0.75, 2.2)
	_sfx["lever"] = _tone([140.0, 300.0], 0.25, 0.5, 0.6, 14.0)
	_sfx["step"] = _tone([90.0], 0.09, 0.22, 0.85, 40.0)
	_sfx["power"] = _seq([[60.0, 0.3], [120.0, 0.3], [240.0, 0.5]], 0.4)
	_sfx["pickup"] = _tone([500.0, 750.0], 0.15, 0.3, 0.1, 18.0)
	_sfx["paper"] = _tone([3000.0], 0.25, 0.18, 0.95, 12.0)
	_sfx["win"] = _seq([[523.0, 0.2], [659.0, 0.2], [784.0, 0.2], [1046.0, 0.6]], 0.35)
	_sfx["hum"] = _loop([50.0, 100.0, 150.0], 2.0, 0.06)


func sfx(id: String, volume_db := 0.0) -> void:
	if not _sfx.has(id):
		return
	for p in _players:
		if not p.playing:
			p.stream = _sfx[id]
			p.volume_db = volume_db
			p.play()
			return


func sfx_at(id: String, parent: Node3D, pos: Vector3, volume_db := 0.0) -> void:
	if not _sfx.has(id) or not is_instance_valid(parent):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _sfx[id]
	p.volume_db = volume_db
	p.unit_size = 4.0
	parent.add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)


func stream(id: String) -> AudioStream:
	return _sfx.get(id)


func _pcm(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


func _gen(freqs: Array, dur: float, vol: float, noise: float, decay: float) -> PackedFloat32Array:
	var rate := 22050
	var n := int(rate * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var smooth := 0.0
	for i in n:
		var t := float(i) / rate
		var v := 0.0
		for f in freqs:
			v += sin(TAU * float(f) * t)
		v /= maxf(1.0, freqs.size())
		if noise > 0.0:
			smooth = lerpf(smooth, randf() * 2.0 - 1.0, 0.5)
			v = lerpf(v, smooth, noise)
		out[i] = v * vol * exp(-decay * t) * minf(1.0, t * 300.0)
	return out


func _tone(freqs: Array, dur: float, vol: float, noise: float, decay: float) -> AudioStreamWAV:
	return _pcm(_gen(freqs, dur, vol, noise, decay))


func _seq(notes: Array, vol: float) -> AudioStreamWAV:
	var all := PackedFloat32Array()
	for nt in notes:
		all.append_array(_gen([nt[0], nt[0] * 2.0], nt[1], vol, 0.0, 4.0))
	return _pcm(all)


func _loop(freqs: Array, dur: float, vol: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / rate
		var v := 0.0
		for f in freqs:
			v += sin(TAU * float(f) * t) / (1.0 + float(f) / 60.0)
		out[i] = v * vol
	return _pcm(out, true)
