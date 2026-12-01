extends Control
## القائمة الرئيسية: الاسم، اختيار الشخصية، الاستضافة، الانضمام، الردهة.

var _screen: VBoxContainer
var _status: Label
var _name_edit: LineEdit
var _char_buttons: Array[Button] = []
var _ip_edit: LineEdit
var _hosts_box: VBoxContainer
var _lobby_list: VBoxContainer
var _start_btn: Button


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


func _build_frame() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.035, 0.04, 0.045)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	add_child(margin)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)

	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(620, 0)
	col.add_theme_constant_override("separation", 14)
	center.add_child(col)

	var title := Label.new()
	title.text = "الغرفة المغلقة"
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", Color(0.92, 0.88, 0.8))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)

	var sub := Label.new()
	sub.text = "لا أحد يخرج وحده"
	sub.add_theme_color_override("font_color", Color(0.75, 0.3, 0.25))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)

	_screen = VBoxContainer.new()
	_screen.add_theme_constant_override("separation", 12)
	col.add_child(_screen)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_color_override("font_color", Color(0.95, 0.65, 0.4))
	col.add_child(_status)


func _clear() -> void:
	for c in _screen.get_children():
		c.queue_free()
	_char_buttons.clear()
	_set_status("")


func _set_status(t: String) -> void:
	_status.text = t


func _button(text: String, cb: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 64)
	if primary:
		b.add_theme_color_override("font_color", Color(1, 0.85, 0.6))
	b.pressed.connect(func() -> void:
		App.sfx("click")
		cb.call())
	_screen.add_child(b)
	return b


func _label(text: String, size := 22, color := Color(0.8, 0.8, 0.8)) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	_screen.add_child(l)
	return l


# ------------------------------------------------------------ الشاشة الرئيسية

func _show_main() -> void:
	Net.stop_discovery()
	_clear()
	_label("اسمك:")
	_name_edit = LineEdit.new()
	_name_edit.text = Net.local_name
	_name_edit.max_length = 16
	_name_edit.custom_minimum_size = Vector2(0, 56)
	_name_edit.text_changed.connect(func(t: String) -> void: Net.local_name = t if t.strip_edges() != "" else "لاعب")
	_screen.add_child(_name_edit)

	_label("اختر شخصيتك:")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_screen.add_child(grid)
	for i in App.CHARACTERS.size():
		var c: Dictionary = App.CHARACTERS[i]
		var b := Button.new()
		b.toggle_mode = true
		b.text = "%s\n%s" % [c["name"], c["desc"]]
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(300, 92)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.button_pressed = i == Net.local_char
		var idx := i
		b.pressed.connect(func() -> void:
			App.sfx("click")
			Net.local_char = idx
			for j in _char_buttons.size():
				_char_buttons[j].button_pressed = j == idx)
		grid.add_child(b)
		_char_buttons.append(b)

	_button("استضافة لعبة (أنت المضيف)", _on_host, true)
	_button("الانضمام إلى صديق", _show_join)
	_button("تجربة فردية (للاختبار)", _on_solo)
	_button("خروج", func() -> void: get_tree().quit())


func _on_host() -> void:
	var err := Net.host_game()
	if err != OK:
		_set_status("تعذّرت الاستضافة (رمز الخطأ %d). ربما المنفذ %d مستخدم." % [err, Net.PORT])
		return
	_show_lobby()


func _on_solo() -> void:
	if Net.host_game(true) == OK:
		Net.start_game()


# ------------------------------------------------------------ الانضمام

func _show_join() -> void:
	_clear()
	Net.start_discovery()
	_label("الألعاب القريبة على نفس الشبكة:", 22, Color(0.9, 0.85, 0.7))
	_hosts_box = VBoxContainer.new()
	_screen.add_child(_hosts_box)
	_refresh_hosts()
	_label("أو اكتب عنوان المضيف (يظهر عنده في الردهة):", 20)
	_ip_edit = LineEdit.new()
	_ip_edit.placeholder_text = "مثال: 192.168.43.1"
	_ip_edit.custom_minimum_size = Vector2(0, 56)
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
		l.text = "...جارٍ البحث"
		l.add_theme_color_override("font_color", Color(0.55, 0.55, 0.55))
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
	_set_status("...جارٍ الاتصال بـ " + ip)


# ------------------------------------------------------------ الردهة

func _show_lobby() -> void:
	Net.stop_discovery()
	_clear()
	if multiplayer.is_server():
		var ips := Net.local_ips()
		_label("أنت المضيف. عنوانك: " + (", ".join(ips) if ips.size() > 0 else "غير معروف"),
			20, Color(0.6, 0.85, 1.0))
		_label("شغّل نقطة الاتصال (Hotspot) أو اتصلوا بنفس الـ Wi-Fi، ثم يضغط أصدقاؤك «الانضمام».", 18)
	else:
		_label("متصل. بانتظار أن يبدأ المضيف...", 20, Color(0.6, 0.85, 1.0))
	_label("اللاعبون:", 22, Color(0.9, 0.85, 0.7))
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
		_start_btn.text = "ابدأ اللعبة" if Net.players.size() >= 2 else "ابدأ اللعبة (تحتاج لاعبَين على الأقل)"
