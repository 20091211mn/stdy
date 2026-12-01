extends Control
## القائمة الرئيسية: عرض ثلاثي الأبعاد للشخصية + الاستضافة/الانضمام/الردهة.

const ModelScript := preload("res://scripts/character_model.gd")
const Build := preload("res://scripts/build.gd")

var _screen: VBoxContainer
var _status: Label
var _name_edit: LineEdit
var _char_buttons: Array[Button] = []
var _char_name: Label
var _char_desc: Label
var _ip_edit: LineEdit
var _hosts_box: VBoxContainer
var _lobby_list: VBoxContainer
var _start_btn: Button

var _stage: Node3D
var _model: Node3D
var _spin := PI


## رموز الألغاز تطفو ببطء في الخلفية
class FloatingShapes extends Control:
	const B := preload("res://scripts/build.gd")
	var items: Array = []
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for i in 14:
			items.append({"p": Vector2(randf(), randf()), "s": randf_range(18, 46), "sym": i % 6,
				"v": Vector2(randf_range(-0.01, 0.01), randf_range(-0.012, -0.004)), "r": randf() * TAU,
				"c": [App.ACCENT, App.GOLD, Color(0.6, 0.7, 1.0)][i % 3]})
	func _process(delta: float) -> void:
		for it in items:
			var v: Vector2 = it["v"]
			var p: Vector2 = it["p"]
			p += v * delta
			if p.y < -0.1:
				p = Vector2(randf(), 1.1)
			p.x = fposmod(p.x, 1.0)
			it["p"] = p
			it["r"] = float(it["r"]) + delta * 0.2
		queue_redraw()
	func _draw() -> void:
		for it in items:
			var c: Vector2 = it["p"] * size
			var pts := B.symbol_points(int(it["sym"]))
			var out := PackedVector2Array()
			for p in pts:
				out.append(c + p.rotated(float(it["r"])) * float(it["s"]))
			var col: Color = it["c"]
			col.a = 0.07
			draw_colored_polygon(out, col)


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
	_set_character(Net.local_char)
	_show_main()


func _build_frame() -> void:
	var bg := TextureRect.new()
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.06, 0.09, 0.15), Color(0.05, 0.17, 0.2)])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 1)
	bg.texture = gt
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var shapes := FloatingShapes.new()
	shapes.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shapes)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	margin.add_child(row)

	# ---- العمود الأيمن: العنوان والأزرار
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(600, 0)
	row.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 12)
	scroll.add_child(col)

	var title := Label.new()
	title.text = "الغرفة المغلقة"
	title.add_theme_font_size_override("font_size", 58)
	title.add_theme_color_override("font_color", App.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var sub := Label.new()
	sub.text = "لعبة ألغاز تعاونية  •  من 2 إلى 4 لاعبين"
	sub.add_theme_color_override("font_color", App.ACCENT)
	sub.add_theme_font_size_override("font_size", 22)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 14)
	col.add_child(sep)

	_screen = VBoxContainer.new()
	_screen.add_theme_constant_override("separation", 12)
	col.add_child(_screen)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_color_override("font_color", Color(1.0, 0.7, 0.45))
	col.add_child(_status)

	# ---- العمود الأيسر: عرض الشخصية
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	row.add_child(right)

	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(svc)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	svc.add_child(vp)
	_build_stage(vp)

	_char_name = Label.new()
	_char_name.add_theme_font_size_override("font_size", 34)
	_char_name.add_theme_color_override("font_color", Color(1, 1, 1))
	_char_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(_char_name)
	_char_desc = Label.new()
	_char_desc.add_theme_color_override("font_color", Color(0.75, 0.8, 0.86))
	_char_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(_char_desc)

	var chars := HBoxContainer.new()
	chars.add_theme_constant_override("separation", 10)
	right.add_child(chars)
	for i in App.CHARACTERS.size():
		var b := Button.new()
		b.toggle_mode = true
		b.text = App.CHARACTERS[i]["name"]
		b.custom_minimum_size = Vector2(0, 64)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		b.pressed.connect(func() -> void:
			App.sfx("click")
			_set_character(idx))
		chars.add_child(b)
		_char_buttons.append(b)


func _build_stage(vp: SubViewport) -> void:
	_stage = Node3D.new()
	vp.add_child(_stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.65, 0.75)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	_stage.add_child(we)

	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.15, 2.9)
	cam.fov = 40
	_stage.add_child(cam)
	cam.look_at(Vector3(0, 0.95, 0))

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 30, 0)
	key.light_energy = 1.4
	key.light_color = Color(1, 0.96, 0.9)
	key.shadow_enabled = true
	_stage.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-1.2, 1.8, -1.2)
	rim.light_color = App.ACCENT
	rim.light_energy = 2.0
	rim.omni_range = 4.0
	_stage.add_child(rim)

	var ped := StandardMaterial3D.new()
	ped.albedo_color = Color(0.18, 0.22, 0.3)
	ped.metallic = 0.3
	ped.roughness = 0.4
	Build.cyl(_stage, 0.6, 0.1, Vector3(0, -0.05, 0), ped, Vector3.ZERO, false, 48)
	Build.cyl(_stage, 0.62, 0.02, Vector3(0, 0.005, 0), Build.emissive(App.ACCENT, 1.5), Vector3.ZERO, false, 48)


func _set_character(i: int) -> void:
	if Net.is_online():
		return
	Net.local_char = i
	for j in _char_buttons.size():
		_char_buttons[j].button_pressed = j == i
	var c: Dictionary = App.CHARACTERS[i]
	_char_name.text = c["name"]
	_char_desc.text = c["desc"]
	if is_instance_valid(_model):
		_model.queue_free()
	_model = ModelScript.new()
	_stage.add_child(_model)
	_model.setup(i)


func _process(delta: float) -> void:
	if is_instance_valid(_model):
		_spin += delta * 0.6
		_model.rotation.y = _spin
		_model.animate(delta, 0.0)


func _clear() -> void:
	for c in _screen.get_children():
		c.queue_free()
	_set_status("")


func _set_status(t: String) -> void:
	_status.text = t


func _button(text: String, cb: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 66)
	if primary:
		b.add_theme_stylebox_override("normal", App.box_style(App.GOLD.darkened(0.15)))
		b.add_theme_stylebox_override("hover", App.box_style(App.GOLD, 14, Color(1, 1, 1, 0.6), 2))
		b.add_theme_stylebox_override("pressed", App.box_style(App.GOLD.darkened(0.3)))
		b.add_theme_color_override("font_color", Color(0.1, 0.08, 0.04))
		b.add_theme_color_override("font_hover_color", Color(0.1, 0.08, 0.04))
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


func _set_chars_enabled(on: bool) -> void:
	for b in _char_buttons:
		b.disabled = not on


# ------------------------------------------------------------ الشاشة الرئيسية

func _show_main() -> void:
	Net.stop_discovery()
	_clear()
	_set_chars_enabled(true)
	_label("اسمك:")
	_name_edit = LineEdit.new()
	_name_edit.text = Net.local_name
	_name_edit.max_length = 16
	_name_edit.custom_minimum_size = Vector2(0, 58)
	_name_edit.text_changed.connect(func(t: String) -> void: Net.local_name = t if t.strip_edges() != "" else "لاعب")
	_screen.add_child(_name_edit)
	_button("استضافة لعبة", _on_host, true)
	_button("الانضمام إلى صديق", _show_join)
	_button("تجربة فردية", _on_solo)
	_button("خروج", func() -> void: get_tree().quit())


func _on_host() -> void:
	var err := Net.host_game()
	if err != OK:
		_set_status("تعذّرت الاستضافة (رمز الخطأ %d)." % err)
		return
	_show_lobby()


func _on_solo() -> void:
	if Net.host_game(true) == OK:
		Net.start_game()


# ------------------------------------------------------------ الانضمام

func _show_join() -> void:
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
	Net.stop_discovery()
	_clear()
	_set_chars_enabled(false)
	if multiplayer.is_server():
		var ips := Net.local_ips()
		_label("أنت المضيف. عنوانك: " + (", ".join(ips) if ips.size() > 0 else "غير معروف"),
			20, App.ACCENT)
		_label("شغّل نقطة الاتصال (Hotspot) أو اتصلوا بنفس الـ Wi-Fi، ثم يضغط أصدقاؤك «الانضمام».", 18)
	else:
		_label("متصل! بانتظار أن يبدأ المضيف...", 20, App.ACCENT)
	_label("اللاعبون:", 22, App.GOLD)
	_lobby_list = VBoxContainer.new()
	_screen.add_child(_lobby_list)
	if multiplayer.is_server():
		_start_btn = _button("ابدأ اللعبة", func() -> void: Net.start_game(), true)
	_button("مغادرة", func() -> void:
		Net.leave()
		_show_main())
	_refresh_lobby()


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
