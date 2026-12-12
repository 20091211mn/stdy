extends CanvasLayer
## واجهة اللعب: التلميحات، رسائل المراقب، الأوراق، الإيقاف المؤقت، ونهاية الغرفة.

const Build := preload("res://scripts/build.gd")
const TouchScript := preload("res://scripts/touch_controls.gd")

var player
var touch

var _root: Control
var _prompt: Label
var _objective: Label
var _intercom: PanelContainer
var _intercom_label: Label
var _intercom_time := 0.0
var _intercom_dot: Label
var _wave
var _say_prog := 0.0
var _say_clean_text := ""
var _glitch_next := 1.0
var _glitch_hold := 0.0
const GLITCH_CH := ["▓", "░", "¤", "×", "‡", "§"]
var _held: Label
var _tip: Label
var _tip_time := 0.0
var _say_queue: Array = []
var _overlay: Control
var _overlay_box: VBoxContainer
var _pause: Control
var _crosshair: Control
signal closed


## شريط موجة صوتية يتحرك أثناء «إرسال» رسالة المشرف
class WaveStrip extends Control:
	var level := 0.0
	var _bars := PackedFloat32Array()
	var _t := 0.0

	func _ready() -> void:
		custom_minimum_size = Vector2(0, 22)
		_bars.resize(40)

	func _process(delta: float) -> void:
		_t += delta
		for i in _bars.size():
			var target := level * (0.2 + 0.8 * absf(sin(_t * 9.0 + i * 1.7) * cos(_t * 5.3 + i * 0.9)))
			_bars[i] = lerpf(_bars[i], target, minf(1.0, delta * 18.0))
		queue_redraw()

	func _draw() -> void:
		var n := _bars.size()
		if n == 0:
			return
		var w := size.x / n
		for i in n:
			var h := maxf(2.0, _bars[i] * size.y)
			draw_rect(Rect2(i * w + w * 0.3, (size.y - h) * 0.5, w * 0.4, h), Color(0.75, 0.22, 0.14, 0.85))


## مؤشر قوة الإشارة (4 أعمدة)
class SignalBars extends Control:
	func _draw() -> void:
		for i in 4:
			var h := size.y * (0.3 + 0.7 * i / 3.0)
			var c := Color(0.5, 0.9, 0.6, 0.9) if i < 3 or int(Time.get_ticks_msec() / 500) % 2 == 0 else Color(0.5, 0.9, 0.6, 0.25)
			draw_rect(Rect2(i * 7.0, size.y - h, 4.0, h), c)

	func _process(_d: float) -> void:
		queue_redraw()


class SymbolStrip extends Control:
	const B := preload("res://scripts/build.gd")
	var code: Array = []
	func _draw() -> void:
		var n := code.size()
		if n == 0:
			return
		var w := size.x / n
		var ink := Color(0.1, 0.08, 0.12)
		for i in n:
			var c := Vector2(w * (i + 0.5), size.y / 2.0)
			var pts := B.symbol_points(int(code[i]))
			var out := PackedVector2Array()
			for p in pts:
				out.append(c + p * minf(w, size.y) * 0.32)
			draw_colored_polygon(out, ink)
			# رقم الترتيب تحت كل رمز
			draw_string(ThemeDB.fallback_font, c + Vector2(-6, size.y * 0.46), str(i + 1),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.35, 0.1, 0.1))


func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.layout_direction = Control.LAYOUT_DIRECTION_RTL
	_root.theme = App.theme # CanvasLayer لا يرث السمة تلقائياً
	add_child(_root)

	if DisplayServer.is_touchscreen_available():
		touch = TouchScript.new()
		_root.add_child(touch)

	_crosshair = Control.new()
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(func() -> void:
		_crosshair.draw_circle(Vector2.ZERO, 3.0, Color(1, 1, 1, 0.7))
		_crosshair.draw_arc(Vector2.ZERO, 5.0, 0, TAU, 20, Color(0, 0, 0, 0.4), 1.5))
	_root.add_child(_crosshair)

	_prompt = _mk_label(28, Color(1, 1, 1))
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.offset_top = -120
	_prompt.offset_bottom = -60
	_prompt.offset_left = -330
	_prompt.offset_right = 330
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var psb := App.box_style(Color(0.03, 0.03, 0.035, 0.75), 2, Color(1, 1, 1, 0.12), 1)
	psb.set_content_margin_all(10)
	_prompt.add_theme_stylebox_override("normal", psb)

	_objective = _mk_label(22, Color(0.85, 0.85, 0.8))
	_objective.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_objective.offset_top = 18
	_objective.offset_bottom = 60
	_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objective.add_theme_constant_override("outline_size", 6)
	_objective.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))

	_held = _mk_label(22, Color(0.7, 0.9, 1.0))
	_held.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_held.offset_left = 30
	_held.offset_right = 500
	_held.offset_top = -340
	_held.offset_bottom = -300
	_held.layout_direction = Control.LAYOUT_DIRECTION_LTR

	# تلميح قصير للتحكم يظهر في بداية اللعب
	_tip = _mk_label(21, Color(0.95, 0.93, 0.85))
	_tip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_tip.offset_top = -150
	_tip.offset_bottom = -150
	_tip.grow_vertical = Control.GROW_DIRECTION_BEGIN # يكبر للأعلى حسب عدد الأسطر
	_tip.offset_left = -400
	_tip.offset_right = 400
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var tsb := App.box_style(Color(0.03, 0.03, 0.035, 0.7), 2, Color(1, 1, 1, 0.1), 1)
	tsb.set_content_margin_all(10)
	_tip.add_theme_stylebox_override("normal", tsb)
	_tip.modulate.a = 0.0

	_intercom = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.022, 0.018, 0.018, 0.93)
	sb.border_color = Color(0.4, 0.12, 0.1, 0.85)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 12
	_intercom.add_theme_stylebox_override("panel", sb)
	_intercom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_intercom.offset_top = 70
	_intercom.offset_left = -400
	_intercom.offset_right = 400
	_intercom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intercom.modulate.a = 0.0
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_intercom.add_child(vb)
	var accent := ColorRect.new()
	accent.color = App.ACCENT
	accent.custom_minimum_size = Vector2(0, 3)
	vb.add_child(accent)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	vb.add_child(head)
	_intercom_dot = Label.new()
	_intercom_dot.text = "●"
	_intercom_dot.add_theme_font_size_override("font_size", 16)
	_intercom_dot.add_theme_color_override("font_color", Color(0.9, 0.2, 0.15))
	head.add_child(_intercom_dot)
	var title := Label.new()
	title.text = "المشرف  ·  بث داخلي"
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(0.58, 0.5, 0.46))
	head.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var sig := SignalBars.new()
	sig.custom_minimum_size = Vector2(28, 16)
	head.add_child(sig)
	var chan := Label.new()
	chan.text = "\u2066CH-01\u2069"
	chan.add_theme_font_size_override("font_size", 15)
	chan.add_theme_color_override("font_color", Color(0.5, 0.55, 0.6))
	head.add_child(chan)
	var sep := ColorRect.new()
	sep.color = Color(1, 1, 1, 0.1)
	sep.custom_minimum_size = Vector2(0, 1)
	vb.add_child(sep)
	_intercom_label = Label.new()
	_intercom_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_intercom_label.add_theme_font_size_override("font_size", 23)
	_intercom_label.add_theme_color_override("font_color", Color(0.86, 0.82, 0.74))
	vb.add_child(_intercom_label)
	_wave = WaveStrip.new()
	vb.add_child(_wave)
	_root.add_child(_intercom)

	var pause_btn := Button.new()
	pause_btn.text = "  II  "
	pause_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	pause_btn.offset_left = 20
	pause_btn.offset_top = 16
	pause_btn.offset_right = 100
	pause_btn.offset_bottom = 80
	pause_btn.focus_mode = Control.FOCUS_NONE
	pause_btn.pressed.connect(toggle_pause)
	_root.add_child(pause_btn)

	_overlay = _mk_dim()
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	(_overlay as ColorRect).color = Color(0, 0, 0, 0.4)
	_overlay.gui_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventMouseButton and e.is_pressed()) or (e is InputEventScreenTouch and e.is_pressed()):
			close_overlay())
	_pause = _mk_dim()
	var pbox := _center_box(_pause, Color(0.1, 0.1, 0.11, 0.95))
	var pt := Label.new()
	pt.text = "إيقاف مؤقت"
	pt.add_theme_font_size_override("font_size", 34)
	pt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pbox.add_child(pt)
	pbox.add_child(App.make_slider("الصوت", 0.0, 1.0, App.volume, func(v: float) -> void:
		App.set_volume(v)
		App.save_settings()))
	pbox.add_child(App.make_slider("حساسية النظر", 0.4, 2.0, App.sens, func(v: float) -> void:
		App.sens = v
		App.save_settings()))
	pbox.add_child(_mk_button("متابعة", toggle_pause))
	pbox.add_child(_mk_button("مغادرة إلى القائمة", func() -> void:
		Net.leave()
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")))
	if not DisplayServer.is_touchscreen_available():
		var tip := Label.new()
		tip.text = "للحركة: \u2066WASD\u2069\nللنظر: الفأرة\nللتفاعل: \u2066E\u2069 أو النقر\nللجري: \u2066Shift\u2069\nللإيقاف: \u2066Esc\u2069"
		tip.add_theme_font_size_override("font_size", 16)
		tip.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pbox.add_child(tip)


func _mk_label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_root.add_child(l)
	return l


func _mk_dim() -> Control:
	var c := ColorRect.new()
	c.color = Color(0, 0, 0, 0.6)
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.visible = false
	_root.add_child(c)
	return c


func _center_box(parent: Control, bg: Color) -> VBoxContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(cc)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_content_margin_all(28)
	sb.set_corner_radius_all(4)
	sb.shadow_size = 18
	sb.shadow_color = Color(0, 0, 0, 0.5)
	panel.add_theme_stylebox_override("panel", sb)
	cc.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(560, 0)
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	return box


func _mk_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 62)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void:
		App.sfx("click")
		cb.call())
	return b


# ------------------------------------------------------------ واجهة عامة

func show_prompt(text: String) -> void:
	_prompt.text = text
	_prompt.visible = text != ""


func set_objective(text: String) -> void:
	_objective.text = text


func set_held(text: String) -> void:
	_held.text = text


## رسائل المشرف تُعرض بالتتابع حتى لا تمحو إحداها الأخرى
func say(text: String) -> void:
	if _intercom_time > 1.0:
		_say_queue.append(text)
		return
	_show_say(text)


func _show_say(text: String) -> void:
	_intercom_label.text = text
	_say_clean_text = text
	_intercom_label.visible_characters = 0
	_say_prog = 0.0
	_intercom_time = 3.5 + text.length() * 0.085
	_glitch_next = randf_range(0.6, 1.4)
	_glitch_hold = 0.0
	App.sfx("static", -8.0)


func show_tip(text: String, seconds := 8.0) -> void:
	_tip.text = text
	_tip_time = seconds


func _process(delta: float) -> void:
	if _intercom_time > 0.0:
		_intercom_time -= delta
		_intercom.modulate.a = lerpf(_intercom.modulate.a, 1.0, delta * 6.0)
		# انقطاع إشارة خاطف وعشوائي — بث متقطّع لا لوحة ثابتة نظيفة
		if randf() < 0.012:
			_intercom.modulate.a = maxf(0.25, _intercom.modulate.a - 0.55)
		var total := _say_clean_text.length()
		_say_prog += delta * 38.0
		var typing := _say_prog < total
		_intercom_label.visible_characters = int(_say_prog) if typing else -1
		_wave.level = 1.0 if typing else 0.0
		# وميض غير منتظم لمؤشر البث (نبضتان متداخلتان) بدل نبضة ساعة ثابتة مطمئنة
		var ms := Time.get_ticks_msec()
		var blink := sin(ms / 230.0) + sin(ms / 71.0) * 0.4
		_intercom_dot.modulate.a = 1.0 if blink > -0.1 else 0.25
		# تشويش حرفي خاطف في النص بعد اكتمال الكتابة، كأن البث يتقطّع للحظة ثم يعود
		if typing:
			_glitch_hold = 0.0
		elif _glitch_hold > 0.0:
			_glitch_hold -= delta
			if _glitch_hold <= 0.0:
				_intercom_label.text = _say_clean_text
		else:
			_glitch_next -= delta
			if _glitch_next <= 0.0:
				_glitch_next = randf_range(0.8, 2.1)
				if _say_clean_text.length() > 3:
					var idx := randi() % _say_clean_text.length()
					var ch: String = GLITCH_CH[randi() % GLITCH_CH.size()]
					_intercom_label.text = _say_clean_text.substr(0, idx) + ch + _say_clean_text.substr(idx + 1)
					_glitch_hold = 0.09
	else:
		_intercom.modulate.a = lerpf(_intercom.modulate.a, 0.0, delta * 3.0)
		_wave.level = 0.0
		if _intercom_label.text != _say_clean_text:
			_intercom_label.text = _say_clean_text
		if not _say_queue.is_empty():
			_show_say(_say_queue.pop_front())
	if _tip_time > 0.0:
		_tip_time -= delta
		_tip.modulate.a = lerpf(_tip.modulate.a, 0.0 if is_blocking() else 1.0, delta * 5.0)
	else:
		_tip.modulate.a = lerpf(_tip.modulate.a, 0.0, delta * 4.0)


func is_blocking() -> bool:
	return _overlay.visible or _pause.visible


func is_overlay_open() -> bool:
	return _overlay.visible


func _set_blocking(on: bool) -> void:
	if player:
		player.input_locked = on
		player.touch_move = Vector2.ZERO
	if touch:
		touch.enabled = not on
		touch.release_all()
	if not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED
	_crosshair.visible = not on


func toggle_pause() -> void:
	_pause.visible = not _pause.visible
	_set_blocking(is_blocking())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if _overlay.visible:
			close_overlay()
		else:
			toggle_pause()


func _open_overlay(paper: bool) -> VBoxContainer:
	for c in _overlay.get_children():
		c.queue_free()
	var bg := Color(0.8, 0.77, 0.68, 0.93) if paper else Color(0.05, 0.05, 0.06, 0.93)
	_overlay_box = _center_box(_overlay, bg)
	_overlay.visible = true
	_set_blocking(true)
	return _overlay_box


func _hint() -> Label:
	var l := Label.new()
	l.text = "المس أي مكان للإغلاق" if DisplayServer.is_touchscreen_available() else "انقر أو اضغط Esc للإغلاق"
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func close_overlay() -> void:
	if _overlay.visible:
		closed.emit()
	_overlay.visible = false
	_set_blocking(is_blocking())


func show_note_symbols(code: Array, scribble: String) -> void:
	App.sfx("paper")
	var box := _open_overlay(true)
	var t := Label.new()
	t.text = scribble
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.add_theme_color_override("font_color", Color(0.2, 0.15, 0.2))
	t.add_theme_font_size_override("font_size", 24)
	box.add_child(t)
	var strip := SymbolStrip.new()
	strip.code = code
	strip.custom_minimum_size = Vector2(540, 150)
	strip.layout_direction = Control.LAYOUT_DIRECTION_LTR
	box.add_child(strip)
	box.add_child(_hint())


func show_text(title: String, body: String, paper := true) -> void:
	App.sfx("paper")
	var box := _open_overlay(paper)
	var col := Color(0.15, 0.12, 0.15) if paper else Color(0.9, 0.88, 0.84)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 30)
	t.add_theme_color_override("font_color", col)
	box.add_child(t)
	var b := Label.new()
	b.text = body
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_color_override("font_color", col)
	box.add_child(b)
	box.add_child(_hint())


func show_end(title: String, body: String) -> void:
	App.sfx("win")
	var box := _open_overlay(false)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 40)
	t.add_theme_color_override("font_color", Color(0.6, 1.0, 0.7))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var b := Label.new()
	b.text = body
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_font_size_override("font_size", 22)
	box.add_child(b)
	box.add_child(_mk_button("العودة إلى القائمة", func() -> void:
		Net.leave()
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")))
