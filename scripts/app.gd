extends Node
## إعدادات عامة: الخط العربي، أزرار التحكم، والأصوات المولّدة برمجياً.

const CHARACTERS := [
	{"name": "عمر", "desc": "طالب هندسة، هادئ ويحب الألغاز"},
	{"name": "ليلى", "desc": "طالبة طب، دقيقة الملاحظة"},
	{"name": "يوسف", "desc": "ميكانيكي، يفهم الآلات"},
	{"name": "مريم", "desc": "مصممة، ذاكرتها بصرية قوية"},
]

const VERSION := "0.4.0"
const SETTINGS_PATH := "user://settings.cfg"
const RATE := 22050
## أصوات طويلة تُولَّد في الخلفية
const HEAVY := ["start", "heart", "whisper", "door", "power", "creak", "far_thump", "far_clang", "static", "riser"]

var font: SystemFont
var theme: Theme
var _sfx := {}
var _players: Array[AudioStreamPlayer] = []

## إعدادات اللاعب (تُحفظ على الجهاز)
var sens := 1.0      # حساسية النظر 0.4 – 2.0
var volume := 1.0    # الصوت العام 0 – 1
var quality := 1     # 0 = منخفضة (أخف على الهاتف)، 1 = عالية
var best_time := 0.0 # أفضل وقت لإنهاء الغرفة الأولى (ثوانٍ)


func _ready() -> void:
	get_tree().set_quit_on_go_back(false) # زر الرجوع في أندرويد يُعالَج داخل اللعبة
	_load_settings()
	_setup_font()
	_setup_input()
	_build_sounds()
	_setup_reverb()
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	# الأصوات الطويلة تُولَّد في خيط خلفي كي لا تتأخر القائمة الرئيسية
	for id in HEAVY:
		WorkerThreadPool.add_task(_task_gen.bind(id))


## صدى خفيف على الصوت العام: يعطي إحساس غرفة معدنية فارغة
func _setup_reverb() -> void:
	var rv := AudioEffectReverb.new()
	rv.room_size = 0.62
	rv.damping = 0.5
	rv.spread = 1.0
	rv.dry = 1.0
	rv.wet = 0.16
	AudioServer.add_bus_effect(0, rv)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		var s := get_tree().current_scene
		if s and s.has_method("on_back"):
			s.call("on_back")


# ---------------------------------------------------------------- الإعدادات

func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		sens = clampf(float(cf.get_value("game", "sens", 1.0)), 0.4, 2.0)
		volume = clampf(float(cf.get_value("game", "volume", 1.0)), 0.0, 1.0)
		quality = clampi(int(cf.get_value("game", "quality", 1)), 0, 1)
		best_time = maxf(0.0, float(cf.get_value("game", "best_time", 0.0)))
	_apply_volume()


func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("game", "sens", sens)
	cf.set_value("game", "volume", volume)
	cf.set_value("game", "quality", quality)
	cf.set_value("game", "best_time", best_time)
	cf.save(SETTINGS_PATH)


func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	_apply_volume()


func _apply_volume() -> void:
	AudioServer.set_bus_mute(0, volume <= 0.001)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.001)))


## شريط تمرير بعنوان وقيمة (يُستخدم في القائمة وفي قائمة الإيقاف)
func make_slider(title: String, lo: float, hi: float, value: float, on_change: Callable,
		show_percent := true) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var head := Label.new()
	head.add_theme_font_size_override("font_size", 20)
	head.add_theme_color_override("font_color", Color(0.78, 0.8, 0.84))
	box.add_child(head)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = (hi - lo) / 40.0
	s.value = value
	s.custom_minimum_size = Vector2(0, 40)
	s.focus_mode = Control.FOCUS_NONE
	box.add_child(s)
	var upd := func(v: float) -> void:
		head.text = ("%s: %d%%" % [title, roundi(v * 100.0)]) if show_percent else title
	upd.call(value)
	s.value_changed.connect(func(v: float) -> void:
		upd.call(v)
		on_change.call(v))
	return box


func _circle_tex(d: int, color: Color, ring: Color) -> ImageTexture:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var c := (d - 1) / 2.0
	for y in d:
		for x in d:
			var r := Vector2(x - c, y - c).length()
			var col := Color(0, 0, 0, 0)
			if r <= c - 1.0:
				col = ring if r > c - 5.0 else color
			elif r <= c:
				col = Color(ring.r, ring.g, ring.b, ring.a * (c - r))
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _setup_font() -> void:
	font = SystemFont.new()
	font.font_names = PackedStringArray([
		"Noto Naskh Arabic", "Noto Sans Arabic", "Noto Kufi Arabic", "Segoe UI",
		"Tahoma", "Arial", "Roboto", "Droid Sans", "sans-serif"])
	font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	theme = Theme.new()
	theme.default_font = font
	theme.default_font_size = 24
	_style_theme()
	get_tree().root.theme = theme


const ACCENT := Color(0.78, 0.2, 0.16)
const GOLD := Color(0.93, 0.91, 0.87)
const PANEL := Color(0.04, 0.045, 0.05, 0.88)

var title_font: FontVariation


func box_style(bg: Color, radius := 3, border := Color(0, 0, 0, 0), bw := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 12
	s.content_margin_bottom = 12
	if bw > 0:
		s.border_color = border
		s.set_border_width_all(bw)
	s.anti_aliasing = true
	return s


## زر نصي بلا خلفية، يظهر خط أحمر رفيع عند التمرير/الضغط
func flat_style(line: bool) -> StyleBoxFlat:
	var s := box_style(Color(1, 1, 1, 0.04) if line else Color(0, 0, 0, 0), 0)
	if line:
		s.border_color = ACCENT
		s.border_width_right = 3
	return s


func _style_theme() -> void:
	title_font = FontVariation.new()
	title_font.base_font = font
	title_font.spacing_glyph = 10
	title_font.variation_embolden = 0.6
	theme.set_stylebox("normal", "Button", box_style(Color(0.08, 0.085, 0.09, 0.9), 3, Color(1, 1, 1, 0.08), 1))
	theme.set_stylebox("hover", "Button", box_style(Color(0.12, 0.12, 0.13, 0.95), 3, ACCENT, 1))
	theme.set_stylebox("pressed", "Button", box_style(Color(0.2, 0.07, 0.06, 0.95), 3, ACCENT, 1))
	theme.set_stylebox("hover_pressed", "Button", box_style(Color(0.24, 0.08, 0.07, 0.95), 3, ACCENT, 1))
	theme.set_stylebox("disabled", "Button", box_style(Color(0.06, 0.06, 0.065, 0.8)))
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_color("font_color", "Button", Color(0.85, 0.84, 0.82))
	theme.set_color("font_hover_color", "Button", Color(1, 1, 1))
	theme.set_color("font_pressed_color", "Button", Color(1, 1, 1))
	theme.set_color("font_disabled_color", "Button", Color(0.4, 0.4, 0.42))
	theme.set_stylebox("normal", "LineEdit", box_style(Color(0.03, 0.03, 0.035, 0.9), 2, Color(1, 1, 1, 0.15), 1))
	theme.set_stylebox("focus", "LineEdit", box_style(Color(0.03, 0.03, 0.035, 0.9), 2, ACCENT, 1))
	theme.set_color("font_color", "Label", Color(0.86, 0.85, 0.83))
	theme.set_stylebox("panel", "PanelContainer", box_style(PANEL, 2, Color(1, 1, 1, 0.07), 1))
	# أشرطة التمرير: مقبض كبير يسهل لمسه بالإصبع
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.12)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := StyleBoxFlat.new()
	fill.bg_color = ACCENT
	fill.set_corner_radius_all(3)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	theme.set_stylebox("slider", "HSlider", track)
	theme.set_stylebox("grabber_area", "HSlider", fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var knob := _circle_tex(34, Color(0.93, 0.91, 0.87), Color(0.78, 0.2, 0.16))
	theme.set_icon("grabber", "HSlider", knob)
	theme.set_icon("grabber_highlight", "HSlider", knob)
	theme.set_icon("grabber_disabled", "HSlider", knob)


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
	_sfx["lever"] = _gen_lever()
	_sfx["step"] = _gen_step(1)
	_sfx["step2"] = _gen_step(2)
	_sfx["pickup"] = _tone([500.0, 750.0], 0.15, 0.3, 0.1, 18.0)
	_sfx["paper"] = _tone([3000.0], 0.25, 0.18, 0.95, 12.0)
	_sfx["tick"] = _tone([2600.0, 3300.0], 0.03, 0.3, 0.35, 110.0)
	_sfx["drip"] = _tone([1500.0, 2300.0], 0.14, 0.3, 0.05, 26.0)
	_sfx["win"] = _seq([[523.0, 0.2], [659.0, 0.2], [784.0, 0.2], [1046.0, 0.6]], 0.35)
	_sfx["hum"] = _loop([50.0, 100.0, 150.0], 2.0, 0.06)
	_sfx["breath"] = _breath()
	_sfx["drone"] = _loop([41.0, 55.0, 61.7], 4.0, 0.05)


func sfx(id: String, volume_db := 0.0) -> void:
	if not _sfx.has(id):
		return
	if id == "step" and randf() < 0.5:
		id = "step2"
	for p in _players:
		if not p.playing:
			p.stream = _sfx[id]
			p.volume_db = volume_db
			p.pitch_scale = randf_range(0.88, 1.12) if id.begins_with("step") else 1.0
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


## تنفّس: ضجيج مُرشّح بغلاف شهيق/زفير
func _breath() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 2.4)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		lp = lerpf(lp, randf() * 2.0 - 1.0, 0.08)
		var env := 0.0
		if t < 0.9:
			env = sin(PI * t / 0.9) * 0.7
		elif t > 1.1 and t < 2.3:
			env = sin(PI * (t - 1.1) / 1.2)
		out[i] = lp * env * 0.5
	return _pcm(out)


# ---------------------------------------------------------------- أصوات مركّبة (واقعية/مرعبة)

func _task_gen(id: String) -> void:
	var w: AudioStreamWAV = null
	match id:
		"start": w = _gen_start()
		"heart": w = _gen_heart()
		"whisper": w = _gen_whisper()
		"door": w = _gen_door()
		"power": w = _gen_power()
		"creak": w = _gen_creak()
		"far_thump": w = _gen_far_thump()
		"far_clang": w = _gen_far_clang()
		"static": w = _gen_static()
		"riser": w = _gen_riser()
	if w:
		_store_sfx.call_deferred(id, w)


func _store_sfx(id: String, w: AudioStreamWAV) -> void:
	_sfx[id] = w


func _rng(sd: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = sd
	return r


## ضربة منخفضة: جيب يهبط ترددُه من f0 إلى f1
func _boom(t: float, f0: float, f1: float, k: float, decay: float) -> float:
	if t < 0.0:
		return 0.0
	return sin(TAU * (f1 * t + (f0 - f1) / k * (1.0 - exp(-k * t)))) * exp(-decay * t)


## رنين معدني: جزئيات غير متناسقة تخمد بسرعات مختلفة
func _ring(t: float, partials: Array, decay: float) -> float:
	if t < 0.0:
		return 0.0
	var v := 0.0
	for i in partials.size():
		v += sin(TAU * float(partials[i]) * t) * exp(-decay * (1.0 + i * 0.45) * t) / (1.0 + i * 0.5)
	return v * minf(1.0, t * 800.0)


func _finish(out: PackedFloat32Array, peak: float, fade := 0.05) -> AudioStreamWAV:
	var mx := 0.0001
	for v in out:
		mx = maxf(mx, absf(v))
	var n := out.size()
	var fn := int(RATE * fade)
	for i in n:
		var g := peak / mx
		if i > n - fn:
			g *= float(n - i) / fn
		out[i] *= g
	return _pcm(out)


func _gen_step(variant: int) -> AudioStreamWAV:
	var rng := _rng(40 + variant)
	var n := int(RATE * 0.16)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var f := 62.0 + variant * 9.0
	for i in n:
		var t := float(i) / RATE
		lp = lerpf(lp, rng.randf() * 2.0 - 1.0, 0.2)
		var v := lp * exp(-34.0 * t) * 0.8
		v += sin(TAU * f * t) * exp(-30.0 * t) * 0.8
		v += (rng.randf() * 2.0 - 1.0) * exp(-260.0 * t) * 0.3
		out[i] = v
	return _finish(out, 0.5, 0.02)


func _gen_lever() -> AudioStreamWAV:
	var rng := _rng(7)
	var n := int(RATE * 0.5)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp = lerpf(lp, rng.randf() * 2.0 - 1.0, 0.3)
		var v := _boom(t, 170.0, 70.0, 35.0, 15.0) * 0.8
		v += _ring(t, [880.0, 1730.0, 2950.0], 22.0) * 0.35
		v += lp * exp(-70.0 * t) * 0.4
		v += _boom(t - 0.17, 220.0, 110.0, 30.0, 20.0) * 0.45
		v += _ring(t - 0.17, [1250.0, 2310.0], 30.0) * 0.2
		out[i] = v
	return _finish(out, 0.6, 0.04)


## بداية اللعبة: ضربة عميقة + رنين معدني + صاعد توتر منفّر
func _gen_start() -> AudioStreamWAV:
	var rng := _rng(11)
	var dur := 3.8
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph1 := 0.0
	var ph2 := 0.0
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		if t < 2.6:
			v += _boom(t, 95.0, 32.0, 5.0, 1.4) * 0.95
			lp = lerpf(lp, rng.randf() * 2.0 - 1.0, 0.1)
			v += lp * exp(-8.0 * t) * 0.7
		if t < 1.8:
			v += _ring(t, [212.0, 563.0, 1190.0, 1822.0], 3.0) * 0.2
		if t > 0.5:
			var u := clampf((t - 0.5) / 2.7, 0.0, 1.0)
			var fr := 70.0 * pow(2.0, u * 1.9)
			ph1 += TAU * fr / RATE
			ph2 += TAU * fr * 1.4142 / RATE
			var env := u * u * (1.0 - clampf((t - 3.2) / 0.6, 0.0, 1.0))
			v += (sin(ph1) + 0.7 * sin(ph2) + 0.3 * sin(ph1 * 3.0)) * env * 0.22
			lp2 = lerpf(lp2, rng.randf() * 2.0 - 1.0, 0.04 + 0.25 * u)
			v += lp2 * env * 0.38
		out[i] = tanh(v * 0.9)
	return _finish(out, 0.9, 0.15)


## صاعد توتر قصير (للانتقال)
func _gen_riser() -> AudioStreamWAV:
	var rng := _rng(12)
	var n := int(RATE * 1.6)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph1 := 0.0
	var ph2 := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var u := t / 1.6
		var fr := 80.0 * pow(2.0, u * 2.0)
		ph1 += TAU * fr / RATE
		ph2 += TAU * fr * 1.4142 / RATE
		lp = lerpf(lp, rng.randf() * 2.0 - 1.0, 0.05 + 0.3 * u)
		out[i] = (sin(ph1) + 0.7 * sin(ph2) + lp * 0.8) * u * u
	return _finish(out, 0.6, 0.1)


## نبض قلب: «دَم-دُم» مرتين
func _gen_heart() -> AudioStreamWAV:
	var rng := _rng(13)
	var n := int(RATE * 1.7)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp = lerpf(lp, rng.randf() * 2.0 - 1.0, 0.06)
		var v := 0.0
		for b in [[0.0, 1.0], [0.27, 0.65], [0.92, 1.0], [1.19, 0.65]]:
			var tt: float = t - float(b[0])
			v += _boom(tt, 85.0, 42.0, 26.0, 13.0) * float(b[1])
			if tt > 0.0:
				v += lp * exp(-40.0 * tt) * 0.25 * float(b[1])
		out[i] = v
	return _finish(out, 0.85, 0.06)


## همس: ضجيج مُرشَّح بمُكوِّنات صوتية (formants) بإيقاع مقاطع عشوائية
func _gen_whisper() -> AudioStreamWAV:
	var rng := _rng(14)
	var dur := 2.8
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var bumps := []
	var c := 0.25
	while c < dur - 0.4:
		bumps.append([c, rng.randf_range(0.09, 0.2), rng.randf_range(450.0, 900.0), rng.randf_range(1500.0, 2700.0)])
		c += rng.randf_range(0.22, 0.5)
	var low1 := 0.0
	var band1 := 0.0
	var low2 := 0.0
	var band2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := 0.0
		var fa := 600.0
		var fb := 2000.0
		for b in bumps:
			var d: float = (t - float(b[0])) / float(b[1])
			var e := exp(-d * d)
			if e > env:
				env = e
				fa = b[2]
				fb = b[3]
		var x := rng.randf() * 2.0 - 1.0
		var f1 := 2.0 * sin(PI * fa / RATE)
		var f2 := 2.0 * sin(PI * fb / RATE)
		var hi1 := x - low1 - 0.12 * band1
		band1 += f1 * hi1
		low1 += f1 * band1
		var hi2 := x - low2 - 0.14 * band2
		band2 += f2 * hi2
		low2 += f2 * band2
		out[i] = (band1 + band2 * 0.8) * env * minf(1.0, t * 6.0)
	return _finish(out, 0.55, 0.2)


## باب حديدي ثقيل: احتكاك + صرير مفصلة + قفل في النهاية
func _gen_door() -> AudioStreamWAV:
	var rng := _rng(15)
	var dur := 2.1
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		if t < 1.6:
			var env := pow(sin(PI * t / 1.6), 0.7)
			lp = lerpf(lp, rng.randf() * 2.0 - 1.0, 0.22)
			var jitter := 0.55 + 0.45 * sin(t * 41.0 + sin(t * 7.0) * 4.0)
			v += lp * env * jitter * 0.45
			v += sin(TAU * 46.0 * t) * env * 0.35
			ph += TAU * (560.0 + 90.0 * sin(t * 5.3) - 120.0 * t) / RATE
			v += sin(ph) * env * 0.06 * (0.5 + 0.5 * sin(t * 13.0))
		v += _boom(t - 1.62, 130.0, 52.0, 22.0, 13.0) * 0.9
		v += _ring(t - 1.62, [420.0, 1130.0, 2100.0], 9.0) * 0.22
		out[i] = v
	return _finish(out, 0.85, 0.1)


## تشغيل الكهرباء: طنين صاعد + شرارات + قاطع يطقطق
func _gen_power() -> AudioStreamWAV:
	var rng := _rng(16)
	var dur := 2.4
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var crack := 0.0
	for i in n:
		var t := float(i) / RATE
		var u := clampf(t / 1.9, 0.0, 1.0)
		var fr := 50.0 + 150.0 * u * u
		ph += TAU * fr / RATE
		var env := minf(1.0, t * 6.0) * (1.0 - clampf((t - 1.9) / 0.5, 0.0, 1.0))
		var v := (sin(ph) + 0.5 * sin(ph * 2.0) + 0.3 * sin(ph * 3.0)) * env * 0.3
		if rng.randf() < 0.004 * (1.0 + u * 4.0):
			crack = 1.0
		crack *= 0.93
		v += (rng.randf() * 2.0 - 1.0) * crack * 0.5 * env
		v += _boom(t, 210.0, 90.0, 40.0, 24.0) * 0.8
		v += _ring(t, [1500.0, 2600.0], 30.0) * 0.2
		v += _boom(t - 1.9, 180.0, 80.0, 40.0, 22.0) * 0.6
		out[i] = v
	return _finish(out, 0.75, 0.1)


## صرير معدن/خشب: أنين بطيء بتذبذب تردد
func _gen_creak() -> AudioStreamWAV:
	var rng := _rng(17)
	var dur := 2.8
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var fr := 72.0 + 26.0 * sin(t * 2.1) + 11.0 * sin(t * 9.3)
		ph += TAU * fr / RATE
		var env := pow(sin(PI * t / dur), 1.4)
		var stick := 0.55 + 0.45 * sin(t * 47.0 + sin(t * 5.0) * 3.0)
		var v := sin(ph) + 0.5 * sin(ph * 2.01) + 0.25 * sin(ph * 3.02)
		lp = lerpf(lp, rng.randf() * 2.0 - 1.0, 0.12)
		out[i] = (v * 0.5 + lp * 0.25) * env * stick
	return _finish(out, 0.6, 0.1)


func _gen_far_thump() -> AudioStreamWAV:
	var rng := _rng(18)
	var n := int(RATE * 1.6)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp = lerpf(lp, rng.randf() * 2.0 - 1.0, 0.03)
		out[i] = _boom(t, 60.0, 30.0, 8.0, 3.0) * 0.9 + lp * exp(-5.0 * t) * 0.6
	return _finish(out, 0.7, 0.2)


func _gen_far_clang() -> AudioStreamWAV:
	var n := int(RATE * 2.4)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var v := _ring(t, [180.0, 433.0, 911.0, 1530.0, 2230.0], 2.0)
		lp = lerpf(lp, v, 0.3)
		out[i] = lp
	return _finish(out, 0.6, 0.2)


## تشويش جهاز الاتصال الداخلي: «بِب» ثم خشخشة قصيرة
func _gen_static() -> AudioStreamWAV:
	var rng := _rng(19)
	var n := int(RATE * 0.55)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		if t < 0.07:
			v += sin(TAU * 1760.0 * t) * 0.5
		if t > 0.09:
			var x := rng.randf() * 2.0 - 1.0
			lp = lerpf(lp, x, 0.55)
			var gate := 1.0 if rng.randf() < 0.75 else 0.2
			v += (x - lp) * gate * exp(-5.0 * (t - 0.09)) * 0.7
		out[i] = v
	return _finish(out, 0.35, 0.05)
