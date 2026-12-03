extends Node
## إعدادات عامة: الخط العربي، أزرار التحكم، والأصوات المولّدة برمجياً.

const CHARACTERS := [
	{"name": "عمر", "desc": "طالب هندسة، هادئ ويحب الألغاز"},
	{"name": "ليلى", "desc": "طالبة طب، دقيقة الملاحظة"},
	{"name": "يوسف", "desc": "ميكانيكي، يفهم الآلات"},
	{"name": "مريم", "desc": "مصممة، ذاكرتها بصرية قوية"},
]

const VERSION := "0.3.0"
const SETTINGS_PATH := "user://settings.cfg"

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
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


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
	_sfx["door"] = _tone([55.0, 82.0], 1.3, 0.5, 0.75, 2.2)
	_sfx["lever"] = _tone([140.0, 300.0], 0.25, 0.5, 0.6, 14.0)
	_sfx["step"] = _tone([90.0], 0.09, 0.22, 0.85, 40.0)
	_sfx["power"] = _seq([[60.0, 0.3], [120.0, 0.3], [240.0, 0.5]], 0.4)
	_sfx["pickup"] = _tone([500.0, 750.0], 0.15, 0.3, 0.1, 18.0)
	_sfx["paper"] = _tone([3000.0], 0.25, 0.18, 0.95, 12.0)
	_sfx["tick"] = _tone([2600.0, 3300.0], 0.03, 0.3, 0.35, 110.0)
	_sfx["drip"] = _tone([1500.0, 2300.0], 0.14, 0.3, 0.05, 26.0)
	_sfx["win"] = _seq([[523.0, 0.2], [659.0, 0.2], [784.0, 0.2], [1046.0, 0.6]], 0.35)
	_sfx["hum"] = _loop([50.0, 100.0, 150.0], 2.0, 0.06)
	_sfx["breath"] = _breath()
	_sfx["creak"] = _tone([38.0, 41.0, 57.0], 2.2, 0.45, 0.55, 1.2)
	_sfx["drone"] = _loop([41.0, 55.0, 61.7], 4.0, 0.05)


func sfx(id: String, volume_db := 0.0) -> void:
	if not _sfx.has(id):
		return
	for p in _players:
		if not p.playing:
			p.stream = _sfx[id]
			p.volume_db = volume_db
			p.pitch_scale = randf_range(0.9, 1.1) if id == "step" else 1.0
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
