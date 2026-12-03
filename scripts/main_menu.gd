extends Control
## القائمة الرئيسية: ممر مظلم ثلاثي الأبعاد في الخلفية + قائمة بسيطة.

const Build := preload("res://scripts/build.gd")

var _screen: VBoxContainer
var _status: Label
var _name_edit: LineEdit
var _char_buttons: Array[Button] = []
var _char_desc: Label
var _ip_edit: LineEdit
var _hosts_box: VBoxContainer
var _lobby_list: VBoxContainer
var _start_btn: Button

var _cam: Camera3D
var _t := 0.0
var _flick: OmniLight3D
var _flick_mat: StandardMaterial3D
var _title: Label
var _fade: ColorRect
var _cur := "main"
var _back_t := 0.0
var _rec: Label
var _cam_info: Label


func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_RTL
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_frame()
	Net.players_changed.connect(_refresh_lobby)
	Net.hosts_changed.connect(_refresh_hosts)
	Net.connection_failed.connect(func(r: String) -> void:
		_show_main()
		_set_status(r))
	multiplayer.connected_to_server.connect(func() -> void: _show_lobby())
	_show_main()
	if Net.last_error != "":
		_set_status(Net.last_error)
		Net.last_error = ""


func _build_frame() -> void:
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(svc)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	svc.add_child(vp)
	_build_corridor(vp)

	# تعتيم جانبي خلف القائمة + حواف داكنة
	var shade := TextureRect.new()
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.86)])
	g.offsets = PackedFloat32Array([0.35, 1.0])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0.5)
	gt.fill_to = Vector2(1, 0.5)
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var vig := TextureRect.new()
	var vg := Gradient.new()
	vg.colors = PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.75)])
	vg.offsets = PackedFloat32Array([0.45, 1.0])
	var vgt := GradientTexture2D.new()
	vgt.gradient = vg
	vgt.fill = GradientTexture2D.FILL_RADIAL
	vgt.fill_from = Vector2(0.5, 0.5)
	vgt.fill_to = Vector2(1.0, 0.5)
	vig.texture = vgt
	vig.stretch_mode = TextureRect.STRETCH_SCALE
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vig)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 0)
	margin.add_theme_constant_override("margin_top", 0)
	margin.add_theme_constant_override("margin_bottom", 0)
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	margin.add_child(row)

	# ---- القائمة (يمين): شريط داكن بكامل الارتفاع وخط أحمر رفيع على حافته
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(540, 0)
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.012, 0.014, 0.018, 0.8)
	psb.border_color = Color(App.ACCENT.r, App.ACCENT.g, App.ACCENT.b, 0.75)
	psb.border_width_left = 2
	psb.content_margin_left = 36
	psb.content_margin_right = 44
	psb.content_margin_top = 22
	psb.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", psb)
	row.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER # بلا شريط تمرير ظاهر
	panel.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	scroll.add_child(col)

	var tag := Label.new()
	tag.text = "لعبة ألغاز تعاونية  ·  من 2 إلى 4 لاعبين"
	tag.add_theme_font_size_override("font_size", 15)
	tag.add_theme_color_override("font_color", Color(0.5, 0.52, 0.56))
	col.add_child(tag)
	_title = Label.new()
	_title.text = "SHARED MIND"
	_title.add_theme_font_override("font", App.title_font)
	_title.add_theme_font_size_override("font_size", 58)
	_title.add_theme_color_override("font_color", Color(0.94, 0.92, 0.88))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_title.layout_direction = Control.LAYOUT_DIRECTION_LTR
	col.add_child(_title)
	var bar := ColorRect.new()
	bar.color = App.ACCENT
	bar.custom_minimum_size = Vector2(92, 3)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(bar)
	var sub := Label.new()
	sub.text = "عقل واحد... أربعة أجساد"
	sub.add_theme_color_override("font_color", App.ACCENT)
	sub.add_theme_font_size_override("font_size", 21)
	col.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	col.add_child(gap)

	_screen = VBoxContainer.new()
	_screen.add_theme_constant_override("separation", 8)
	col.add_child(_screen)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", Color(1.0, 0.6, 0.4))
	col.add_child(_status)
	# ---- يسار: مساحة للمشهد
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	# واجهة كاميرا مراقبة فوق مشهد الممر (يسار الشاشة)
	var cam_ui := Control.new()
	cam_ui.layout_direction = Control.LAYOUT_DIRECTION_LTR
	cam_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	cam_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cam_ui)
	_rec = Label.new()
	_rec.text = "● REC"
	_rec.add_theme_font_size_override("font_size", 22)
	_rec.add_theme_color_override("font_color", Color(0.9, 0.15, 0.1))
	_rec.position = Vector2(34, 24)
	cam_ui.add_child(_rec)
	_cam_info = Label.new()
	_cam_info.add_theme_font_size_override("font_size", 16)
	_cam_info.add_theme_color_override("font_color", Color(0.85, 0.87, 0.9, 0.65))
	_cam_info.position = Vector2(34, 56)
	cam_ui.add_child(_cam_info)

	var ver := Label.new()
	ver.text = "v" + App.VERSION
	ver.add_theme_font_size_override("font_size", 14)
	ver.add_theme_color_override("font_color", Color(0.4, 0.42, 0.46))
	cam_ui.add_child(ver)
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 14)

	# جملة سينمائية أسفل اليسار
	var line := Label.new()
	line.text = "لا أحد يخرج وحده."
	line.add_theme_font_size_override("font_size", 24)
	line.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85, 0.5))
	line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 40)
	add_child(line)

	# حبيبات فيلم خفيفة فوق كل شيء
	var grain := ColorRect.new()
	grain.set_anchors_preset(Control.PRESET_FULL_RECT)
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gsh := Shader.new()
	gsh.code = "shader_type canvas_item;\nfloat h(vec2 p){return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);}\nvoid fragment(){float f = floor(TIME * 24.0); float n = h(FRAGCOORD.xy + vec2(f * 37.0, f * 11.0)); COLOR = vec4(vec3(n), 0.05);}"
	var gmat := ShaderMaterial.new()
	gmat.shader = gsh
	grain.material = gmat
	add_child(grain)

	# فتح سينمائي من السواد
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	create_tween().tween_property(_fade, "color:a", 0.0, 1.8).set_delay(0.2)


func _build_corridor(vp: SubViewport) -> void:
	var root := Node3D.new()
	vp.add_child(root)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.55, 0.65)
	env.ambient_light_energy = 0.1
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_hdr_threshold = 1.0
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.05
	env.volumetric_fog_albedo = Color(0.6, 0.62, 0.66)
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.7
	env.adjustment_contrast = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	var tiles := Build.mat("tiles")
	var wall := Build.mat("paint_wall")
	var hall := 22.0
	Build.box(root, Vector3(3.2, 0.2, hall), Vector3(0, -0.1, -hall / 2.0), tiles, false)
	Build.box(root, Vector3(3.2, 0.2, hall), Vector3(0, 3.1, -hall / 2.0), Build.mat("ceiling"), false)
	Build.box(root, Vector3(0.2, 3.0, hall), Vector3(-1.7, 1.5, -hall / 2.0), wall, false)
	Build.box(root, Vector3(0.2, 3.0, hall), Vector3(1.7, 1.5, -hall / 2.0), wall, false)
	Build.box(root, Vector3(3.2, 3.0, 0.2), Vector3(0, 1.5, -hall), Build.mat("metal_green"), false)
	Build.box(root, Vector3(3.2, 0.9, 0.03), Vector3(0, 0.45, 0.0), wall, false)
	# إزار سفلي
	Build.box(root, Vector3(0.03, 1.0, hall), Vector3(-1.59, 0.5, -hall / 2.0), Build.mat("paint_teal"), false)
	Build.box(root, Vector3(0.03, 1.0, hall), Vector3(1.59, 0.5, -hall / 2.0), Build.mat("paint_teal"), false)
	# أبواب جانبية
	for i in 3:
		var z := -4.0 - i * 5.5
		Build.box(root, Vector3(0.06, 2.1, 1.0), Vector3(-1.58, 1.05, z), Build.mat("metal_dark"), false)
		Build.box(root, Vector3(0.06, 2.1, 1.0), Vector3(1.58, 1.05, z - 2.0), Build.mat("metal_dark"), false)
	# أنابيب
	Build.cyl(root, 0.06, hall, Vector3(-1.2, 2.8, -hall / 2.0), Build.mat("metal"), Vector3(90, 0, 0))
	Build.cyl(root, 0.04, hall, Vector3(-1.05, 2.8, -hall / 2.0), Build.mat("metal_green"), Vector3(90, 0, 0))
	# مصابيح نيون: واحد يرمش والباقي خافت
	for i in 5:
		var z := -2.0 - i * 4.2
		var tube := Build.emissive(Color(0.95, 0.97, 1.0), 3.0 if i != 2 else 4.0)
		Build.box(root, Vector3(0.3, 0.03, 1.2), Vector3(0, 2.95, z), tube, false)
		var l := OmniLight3D.new()
		l.position = Vector3(0, 2.6, z)
		l.omni_range = 6.0
		l.light_energy = 0.55 if i != 2 else 1.2
		l.light_color = Color(0.85, 0.92, 1.0)
		l.light_volumetric_fog_energy = 1.0
		root.add_child(l)
		if i == 2:
			_flick = l
			_flick_mat = tube
	# ضوء أحمر في نهاية الممر
	var red := OmniLight3D.new()
	red.position = Vector3(0, 2.0, -hall + 1.5)
	red.light_color = Color(1, 0.08, 0.04)
	red.light_energy = 2.5
	red.omni_range = 7.0
	red.light_volumetric_fog_energy = 2.0
	root.add_child(red)
	Build.sphere(root, 0.09, Vector3(0, 2.4, -hall + 0.15), Build.emissive(Color(1, 0.1, 0.05), 4.0))

	_cam = Camera3D.new()
	_cam.fov = 62
	_cam.position = Vector3(0, 1.6, 0.5)
	root.add_child(_cam)


func _process(delta: float) -> void:
	_t += delta
	if _back_t > 0.0:
		_back_t -= delta
		if _back_t <= 0.0 and _cur == "main":
			_set_status("")
	if is_instance_valid(_rec):
		_rec.modulate.a = 1.0 if fmod(_t, 1.2) < 0.8 else 0.2
		_cam_info.text = "CAM 03  ·  CORRIDOR B\nDEC 02   03:%02d:%02d" % [(7 + int(_t / 60.0)) % 60, int(_t) % 60]
	if _cam:
		# حركة كاميرا بطيئة للأمام مع تنفّس
		var z := 0.5 - fmod(_t * 0.18, 9.0)
		_cam.position = Vector3(sin(_t * 0.25) * 0.12, 1.6 + sin(_t * 1.3) * 0.012, z)
		_cam.rotation = Vector3(sin(_t * 0.4) * 0.01, sin(_t * 0.18) * 0.04, sin(_t * 0.6) * 0.006)
	if _flick:
		var f := fmod(_t, 6.5)
		var on := not (f > 6.0 and randf() > 0.4)
		_flick.light_energy = 1.2 if on else 0.1
		_flick_mat.emission_energy_multiplier = 4.0 if on else 0.2
		if is_instance_valid(_title):
			_title.modulate.a = 1.0 if on else 0.5


func _clear() -> void:
	for c in _screen.get_children():
		_screen.remove_child(c)
		c.queue_free()
	_char_buttons.clear()
	_set_status("")


func _set_status(t: String) -> void:
	_status.text = t


## ظهور تدريجي متتابع لعناصر الشاشة الحالية
func _reveal() -> void:
	var i := 0
	for c in _screen.get_children():
		var ctl := c as Control
		if ctl == null:
			continue
		ctl.modulate.a = 0.0
		create_tween().tween_property(ctl, "modulate:a", 1.0, 0.4).set_delay(0.05 * i + 0.1)
		i += 1


func _button(text: String, cb: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 54)
	b.add_theme_font_size_override("font_size", 25)
	b.add_theme_stylebox_override("normal", App.flat_style(false))
	b.add_theme_stylebox_override("hover", App.flat_style(true))
	b.add_theme_stylebox_override("pressed", App.flat_style(true))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT # يُعكس تلقائياً في واجهة RTL فيصير النص يميناً
	if primary:
		b.add_theme_color_override("font_color", Color(1, 1, 1))
		b.add_theme_font_size_override("font_size", 28)
	b.pressed.connect(func() -> void:
		App.sfx("click")
		cb.call())
	_screen.add_child(b)
	return b


func _label(text: String, size := 22, color := Color(0.82, 0.86, 0.9)) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	_screen.add_child(l)
	return l


func _set_character(i: int) -> void:
	Net.local_char = i
	for j in _char_buttons.size():
		_char_buttons[j].button_pressed = j == i
	if is_instance_valid(_char_desc):
		_char_desc.text = App.CHARACTERS[i]["desc"]


func _set_chars_enabled(on: bool) -> void:
	for b in _char_buttons:
		b.disabled = not on


# ------------------------------------------------------------ الشاشة الرئيسية

func _show_main() -> void:
	_cur = "main"
	Net.stop_discovery()
	_clear()
	_set_chars_enabled(true)
	_name_edit = LineEdit.new()
	_name_edit.text = Net.local_name
	_name_edit.placeholder_text = "اسمك"
	_name_edit.max_length = 16
	_name_edit.custom_minimum_size = Vector2(0, 50)
	_name_edit.text_changed.connect(func(t: String) -> void: Net.local_name = t if t.strip_edges() != "" else "لاعب")
	_screen.add_child(_name_edit)
	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", 6)
	_screen.add_child(grid)
	for i in App.CHARACTERS.size():
		var cb := Button.new()
		cb.toggle_mode = true
		cb.text = App.CHARACTERS[i]["name"]
		cb.custom_minimum_size = Vector2(0, 46)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.button_pressed = i == Net.local_char
		var idx := i
		cb.pressed.connect(func() -> void:
			App.sfx("click")
			_set_character(idx))
		grid.add_child(cb)
		_char_buttons.append(cb)
	_char_desc = _label(App.CHARACTERS[Net.local_char]["desc"], 16, Color(0.55, 0.56, 0.6))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 6)
	_screen.add_child(sp)
	_button("استضافة لعبة", _on_host, true)
	_button("الانضمام إلى صديق", _show_join)
	_button("تجربة فردية", _on_solo)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_screen.add_child(row)
	row.add_child(_small_button("كيف تلعب", _show_howto))
	row.add_child(_small_button("الإعدادات", _show_settings))
	_button("خروج", func() -> void: get_tree().quit())
	_reveal()


func _on_host() -> void:
	var err := Net.host_game()
	if err != OK:
		_set_status("تعذّرت الاستضافة (رمز الخطأ %d)." % err)
		return
	_show_lobby()


func _on_solo() -> void:
	if Net.host_game(true) == OK:
		_begin_game()


## نبض قلب + تعتيم بطيء ثم بدء اللعبة (صوت الضربة يُشغَّل عند تحميل المشهد)
func _begin_game() -> void:
	App.sfx("heart", -1.0)
	_fade_then(func() -> void: Net.start_game(), 0.95)


## تعتيم سريع قبل الانتقال إلى اللعبة
func _fade_then(cb: Callable, dur := 0.45) -> void:
	var t := create_tween()
	t.tween_property(_fade, "color:a", 1.0, dur)
	t.tween_callback(cb)


func _small_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 46)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 21)
	b.add_theme_stylebox_override("normal", App.flat_style(false))
	b.add_theme_stylebox_override("hover", App.flat_style(true))
	b.add_theme_stylebox_override("pressed", App.flat_style(true))
	b.add_theme_color_override("font_color", Color(0.65, 0.67, 0.72))
	b.pressed.connect(func() -> void:
		App.sfx("click")
		cb.call())
	return b


## زر الرجوع في أندرويد
func on_back() -> void:
	match _cur:
		"main":
			if _back_t > 0.0:
				get_tree().quit()
			else:
				_back_t = 2.0
				_set_status("اضغط رجوع مرة أخرى للخروج.")
		"lobby":
			Net.leave()
			_show_main()
		_:
			_show_main()


# ------------------------------------------------------------ الإعدادات وطريقة اللعب

func _show_settings() -> void:
	_cur = "settings"
	_clear()
	_label("الإعدادات", 26, App.GOLD)
	_screen.add_child(App.make_slider("الصوت", 0.0, 1.0, App.volume, func(v: float) -> void:
		App.set_volume(v)
		App.save_settings()))
	_screen.add_child(App.make_slider("حساسية النظر", 0.4, 2.0, App.sens, func(v: float) -> void:
		App.sens = v
		App.save_settings()))
	_label("جودة الرسوم", 20, Color(0.78, 0.8, 0.84))
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 6)
	var qnames := ["منخفضة (أخف)", "عالية"]
	var qbtns: Array[Button] = []
	for i in 2:
		var b := Button.new()
		b.toggle_mode = true
		b.text = qnames[i]
		b.custom_minimum_size = Vector2(0, 46)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.button_pressed = App.quality == i
		var idx := i
		b.pressed.connect(func() -> void:
			App.sfx("click")
			App.quality = idx
			App.save_settings()
			for j in qbtns.size():
				qbtns[j].button_pressed = j == idx)
		qrow.add_child(b)
		qbtns.append(b)
	_screen.add_child(qrow)
	_label("تُطبَّق الجودة عند بدء لعبة جديدة. اختر «منخفضة» إن كان هاتفك بطيئاً.", 15, Color(0.5, 0.52, 0.56))
	if App.best_time > 0.0:
		_label("أفضل وقت لك في الغرفة الأولى: %02d:%02d" % [int(App.best_time) / 60, int(App.best_time) % 60], 18, App.GOLD)
	_button("رجوع", _show_main, true)
	_reveal()


func _show_howto() -> void:
	_cur = "howto"
	_clear()
	_label("كيف تلعب", 26, App.GOLD)
	_label("• الهدف: اخرجوا من الغرفة معاً. كل لغز يحتاج جهتين تتعاونان.", 19)
	_label("• من 2 إلى 4 لاعبين على نفس شبكة Wi-Fi أو على نقطة اتصال (Hotspot) من أحدكم.", 19)
	_label("• المضيف يضغط «استضافة لعبة»، والباقون يضغطون «الانضمام إلى صديق».", 19)
	_label("• الحركة: العصا في يسار الشاشة. النظر: اسحب يمين الشاشة. التفاعل: المس الشيء مباشرة.", 19)
	_label("• كل جهة ترى جزءاً من اللغز. تحدّثوا ووصفوا ما ترونه لبعضكم.", 19)
	_button("رجوع", _show_main, true)
	_reveal()


# ------------------------------------------------------------ الانضمام

func _show_join() -> void:
	_cur = "join"
	_clear()
	_set_chars_enabled(true)
	Net.start_discovery()
	_label("الألعاب القريبة على نفس الشبكة:", 22, App.GOLD)
	_hosts_box = VBoxContainer.new()
	_hosts_box.add_theme_constant_override("separation", 8)
	_screen.add_child(_hosts_box)
	_refresh_hosts()
	_label("أو اكتب عنوان المضيف:", 20)
	_ip_edit = LineEdit.new()
	_ip_edit.placeholder_text = "192.168.43.1"
	_ip_edit.custom_minimum_size = Vector2(0, 58)
	_ip_edit.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_screen.add_child(_ip_edit)
	_button("اتصال", func() -> void: _connect_to(_ip_edit.text), true)
	_button("رجوع", _show_main)
	_reveal()


func _refresh_hosts() -> void:
	if not is_instance_valid(_hosts_box):
		return
	for c in _hosts_box.get_children():
		c.queue_free()
	if Net.found_hosts.is_empty():
		var l := Label.new()
		l.text = "جارٍ البحث..."
		l.add_theme_color_override("font_color", Color(0.55, 0.6, 0.66))
		_hosts_box.add_child(l)
		return
	for ip in Net.found_hosts:
		var h: Dictionary = Net.found_hosts[ip]
		var b := Button.new()
		b.text = "لعبة %s  (%d/4)" % [h["name"], h["count"]]
		b.custom_minimum_size = Vector2(0, 60)
		var target: String = ip
		b.pressed.connect(func() -> void: _connect_to(target))
		_hosts_box.add_child(b)


func _connect_to(ip: String) -> void:
	if ip.strip_edges() == "":
		_set_status("اكتب العنوان أولاً.")
		return
	App.sfx("click")
	if Net.join_game(ip) != OK:
		_set_status("عنوان غير صالح.")
		return
	_set_status("جارٍ الاتصال بـ " + ip + "...")


# ------------------------------------------------------------ الردهة

func _show_lobby() -> void:
	_cur = "lobby"
	Net.stop_discovery()
	_clear()
	_set_chars_enabled(false)
	if multiplayer.is_server():
		var ips := Net.local_ips()
		_label("أنت المضيف. عنوانك: " + (", ".join(ips) if ips.size() > 0 else "غير معروف"),
			20, App.ACCENT)
		_label("شغّل نقطة الاتصال (Hotspot) على هاتفك أو اتصلوا جميعاً بنفس شبكة Wi-Fi، ثم يضغط أصدقاؤك «الانضمام إلى صديق».", 18)
	else:
		_label("متصل! بانتظار أن يبدأ المضيف...", 20, App.ACCENT)
	_label("اللاعبون (حتى 4):", 22, App.GOLD)
	_lobby_list = VBoxContainer.new()
	_screen.add_child(_lobby_list)
	if multiplayer.is_server():
		_start_btn = _button("ابدأ اللعبة", func() -> void: _begin_game(), true)
	_button("مغادرة", func() -> void:
		Net.leave()
		_show_main())
	_refresh_lobby()
	_reveal()


func _refresh_lobby() -> void:
	if not is_instance_valid(_lobby_list):
		return
	for c in _lobby_list.get_children():
		c.queue_free()
	for id in Net.players:
		var p: Dictionary = Net.players[id]
		var l := Label.new()
		var ch: Dictionary = App.CHARACTERS[int(p["char"])]
		l.text = "• %s  —  %s%s" % [p["name"], ch["name"], "  (المضيف)" if int(id) == 1 else ""]
		_lobby_list.add_child(l)
	if is_instance_valid(_start_btn):
		_start_btn.disabled = Net.players.size() < 2
		_start_btn.text = "ابدأ اللعبة" if Net.players.size() >= 2 else "بانتظار لاعب آخر على الأقل..."
