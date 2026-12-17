extends Control
## القائمة الرئيسية: ممر مظلم ثلاثي الأبعاد في الخلفية، قائمة جانبية (يسار)، شخصيتك ثلاثية الأبعاد في المنتصف،
## ولوحة الصفحات (يمين): لعب، الغرف، الأصدقاء، إحصائيات، الإعدادات (مع التحديثات)، كيف تلعب.

const Build := preload("res://scripts/build.gd")
const Icon := preload("res://scripts/menu_icon.gd")
const ModelScript := preload("res://scripts/character_model.gd")

const SIDE_W := 270
const PANEL_W := 580
const GREY := Color(0.62, 0.64, 0.68)
const ITEMS := [
	["play", "لعب"], ["rooms", "الغرف"], ["friends", "الأصدقاء"],
	["stats", "إحصائيات"], ["settings", "الإعدادات"], ["howto", "كيف تلعب"],
]

var _screen: VBoxContainer
var _page_title: Label
var _status: Label
var _name_edit: LineEdit
var _char_buttons: Array[Button] = []
var _char_desc: Label
var _ip_edit: LineEdit
var _hosts_box: VBoxContainer
var _rooms_body: VBoxContainer
var _lobby_list: VBoxContainer
var _start_btn: Button
var _update_box: VBoxContainer
var _side := {}
var _rooms_tab := "local"
var _pending_ip := ""

var _cam: Camera3D
var _t := 0.0
var _flick: OmniLight3D
var _flick_mat: StandardMaterial3D
var _title: Label
var _fade: ColorRect
var _cur := "play"
var _back_t := 0.0
var _rec: Label
var _cam_info: Label
var _avatar_root: Node3D
var _avatar: Node3D
var _avatar_pending := -1


func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_RTL
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_frame()
	Net.players_changed.connect(_refresh_lobby)
	Net.hosts_changed.connect(_refresh_hosts)
	Net.connection_failed.connect(func(r: String) -> void:
		_show_rooms()
		_set_status(r))
	multiplayer.connected_to_server.connect(_on_connected)
	App.update_checked.connect(_on_update_checked)
	_set_avatar(Net.local_char)
	_show_play()
	if Net.last_error != "":
		_set_status(Net.last_error)
		Net.last_error = ""
	App.auto_check_update()
	_refresh_badge()


# ------------------------------------------------------------ الهيكل العام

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

	# تعتيم على الجانبين + حواف داكنة
	var shade := TextureRect.new()
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0, 0, 0, 0.82), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.86)])
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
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
	vg.colors = PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.7)])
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

	# الصف: قائمة جانبية (يسار) | مسرح الشخصية (وسط) | لوحة الصفحة (يمين)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.layout_direction = Control.LAYOUT_DIRECTION_LTR
	row.add_theme_constant_override("separation", 0)
	add_child(row)
	row.add_child(_build_sidebar())
	row.add_child(_build_stage())
	row.add_child(_build_panel())

	# واجهة كاميرا مراقبة فوق المشهد (أعلى المسرح)
	var cam_ui := Control.new()
	cam_ui.layout_direction = Control.LAYOUT_DIRECTION_LTR
	cam_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	cam_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cam_ui)
	_rec = Label.new()
	_rec.text = "● REC"
	_rec.add_theme_font_size_override("font_size", 20)
	_rec.add_theme_color_override("font_color", Color(0.9, 0.15, 0.1))
	_rec.position = Vector2(SIDE_W + 26, 20)
	cam_ui.add_child(_rec)
	_cam_info = Label.new()
	_cam_info.add_theme_font_size_override("font_size", 15)
	_cam_info.add_theme_color_override("font_color", Color(0.85, 0.87, 0.9, 0.6))
	_cam_info.position = Vector2(SIDE_W + 26, 48)
	cam_ui.add_child(_cam_info)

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


func _side_panel_style(border_right: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.012, 0.014, 0.018, 0.84)
	sb.border_color = Color(1, 1, 1, 0.09)
	if border_right:
		sb.border_width_right = 1
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 18
	sb.content_margin_bottom = 14
	return sb


func _build_sidebar() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(SIDE_W, 0)
	panel.layout_direction = Control.LAYOUT_DIRECTION_RTL
	panel.add_theme_stylebox_override("panel", _side_panel_style(true))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	panel.add_child(col)

	_title = Label.new()
	_title.text = "SHARED\nMIND"
	_title.add_theme_font_override("font", App.title_font)
	_title.add_theme_font_size_override("font_size", 38)
	_title.add_theme_constant_override("line_spacing", -6)
	_title.add_theme_color_override("font_color", Color(0.94, 0.92, 0.88))
	_title.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(_title)
	var sub := Label.new()
	sub.text = "عقل واحد... أربعة أجساد"
	sub.add_theme_color_override("font_color", App.ACCENT)
	sub.add_theme_font_size_override("font_size", 18)
	col.add_child(sub)
	var bar := ColorRect.new()
	bar.color = App.ACCENT
	bar.custom_minimum_size = Vector2(70, 3)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(bar)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 12)
	col.add_child(gap)

	for it in ITEMS:
		_add_side_item(col, it[0], it[1])
	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(grow)
	_add_side_item(col, "quit", "خروج")
	var ver := Label.new()
	ver.text = "v" + App.VERSION
	ver.add_theme_font_size_override("font_size", 14)
	ver.add_theme_color_override("font_color", Color(0.4, 0.42, 0.46))
	ver.layout_direction = Control.LAYOUT_DIRECTION_LTR
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(ver)
	return panel


func _active_style() -> StyleBoxFlat:
	var s := App.box_style(Color(App.ACCENT.r, App.ACCENT.g, App.ACCENT.b, 0.17), 0)
	s.border_color = App.ACCENT
	s.border_width_right = 4
	return s


func _add_side_item(parent: Control, key: String, text: String) -> void:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 58)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", App.flat_style(false))
	b.add_theme_stylebox_override("hover", App.flat_style(true))
	b.add_theme_stylebox_override("pressed", App.flat_style(true))
	b.add_theme_stylebox_override("disabled", App.flat_style(false))
	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 12
	hb.offset_right = -14
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 14)
	b.add_child(hb)
	var ic := Icon.new(key, GREY)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(ic)
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_override("font", App.font_bold)
	lb.add_theme_font_size_override("font_size", 25)
	lb.add_theme_color_override("font_color", GREY)
	lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(lb)
	var badge := Label.new()
	badge.text = "جديد"
	badge.add_theme_font_size_override("font_size", 14)
	badge.add_theme_color_override("font_color", Color(1, 1, 1))
	var bs := App.box_style(App.ACCENT, 8)
	bs.content_margin_top = 1
	bs.content_margin_bottom = 1
	bs.content_margin_left = 8
	bs.content_margin_right = 8
	badge.add_theme_stylebox_override("normal", bs)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.visible = false
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(badge)
	b.pressed.connect(func() -> void:
		App.sfx("click")
		_on_side(key))
	parent.add_child(b)
	_side[key] = {"btn": b, "icon": ic, "label": lb, "badge": badge}


func _set_active(key: String) -> void:
	for k in _side:
		var d: Dictionary = _side[k]
		var on: bool = k == key
		var btn: Button = d["btn"]
		btn.add_theme_stylebox_override("normal", _active_style() if on else App.flat_style(false))
		(d["icon"] as Icon).set_color(App.ACCENT.lightened(0.35) if on else GREY)
		(d["label"] as Label).add_theme_color_override("font_color", Color(1, 1, 1) if on else GREY)


func _set_side_enabled(on: bool) -> void:
	for k in _side:
		(_side[k]["btn"] as Button).disabled = not on


func _refresh_badge() -> void:
	if _side.has("settings"):
		(_side["settings"]["badge"] as Label).visible = App.update["state"] == "available"


func _on_side(key: String) -> void:
	match key:
		"play": _show_play()
		"rooms": _show_rooms()
		"friends": _show_friends()
		"stats": _show_stats()
		"settings": _show_settings()
		"howto": _show_howto()
		"quit": get_tree().quit()


func _build_stage() -> Control:
	var stage := Control.new()
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.layout_direction = Control.LAYOUT_DIRECTION_LTR
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(svc)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_2X
	svc.add_child(vp)
	_build_avatar_scene(vp)

	var ov := VBoxContainer.new()
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.offset_left = 16
	ov.offset_right = -16
	ov.offset_top = 70
	ov.offset_bottom = -22
	ov.add_theme_constant_override("separation", 8)
	stage.add_child(ov)
	_name_edit = LineEdit.new()
	_name_edit.text = Net.local_name
	_name_edit.placeholder_text = "اسمك"
	_name_edit.max_length = 16
	_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_edit.custom_minimum_size = Vector2(300, 52)
	_name_edit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_name_edit.add_theme_font_override("font", App.font_bold)
	_name_edit.add_theme_font_size_override("font_size", 26)
	_name_edit.text_changed.connect(func(t: String) -> void: Net.local_name = t if t.strip_edges() != "" else "لاعب")
	ov.add_child(_name_edit)
	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.add_child(grow)
	_char_desc = Label.new()
	_char_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_char_desc.add_theme_font_size_override("font_size", 18)
	_char_desc.add_theme_color_override("font_color", Color(0.75, 0.77, 0.8))
	_char_desc.text = App.CHARACTERS[Net.local_char]["desc"]
	ov.add_child(_char_desc)
	var grid := HBoxContainer.new()
	grid.alignment = BoxContainer.ALIGNMENT_CENTER
	grid.add_theme_constant_override("separation", 8)
	ov.add_child(grid)
	for i in App.CHARACTERS.size():
		var cb := Button.new()
		cb.toggle_mode = true
		cb.text = App.CHARACTERS[i]["name"]
		cb.custom_minimum_size = Vector2(92, 48)
		cb.button_pressed = i == Net.local_char
		var idx := i
		cb.pressed.connect(func() -> void:
			App.sfx("click")
			_set_character(idx))
		grid.add_child(cb)
		_char_buttons.append(cb)
	return stage


func _build_avatar_scene(vp: SubViewport) -> void:
	_avatar_root = Node3D.new()
	vp.add_child(_avatar_root)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.46, 0.55)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	# نفس درجة الألوان والتوهج المستخدمة في ردهة القائمة، حتى تتطابق أجواء معاينة الشخصية
	# مع بقية اللعبة بدل أن تبدو "نظيفة" ومعزولة عن الطابع المرعب العام
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_hdr_threshold = 1.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.72
	env.adjustment_contrast = 1.12
	var we := WorldEnvironment.new()
	we.environment = env
	_avatar_root.add_child(we)

	var cam := Camera3D.new()
	cam.fov = 30.0
	_avatar_root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 0.8, 5.8), Vector3(0, 0.8, 0))
	cam.current = true

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-28, 28, 0)
	key.light_color = Color(1.0, 0.9, 0.78)
	key.light_energy = 1.25
	key.shadow_enabled = App.quality > 0
	_avatar_root.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(1.9, 2.0, -1.8)
	rim.light_color = Color(0.45, 0.6, 1.0)
	rim.light_energy = 2.4
	rim.omni_range = 7.0
	_avatar_root.add_child(rim)
	var kick := OmniLight3D.new()
	kick.position = Vector3(-2.0, 1.1, -1.6)
	kick.light_color = Color(1.0, 0.12, 0.06)
	kick.light_energy = 2.6
	kick.omni_range = 6.0
	_avatar_root.add_child(kick)

	# منصة صغيرة داكنة بحلقة حمراء تحت الشخصية
	var disk := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.82
	cyl.bottom_radius = 0.86
	cyl.height = 0.05
	disk.mesh = cyl
	disk.position = Vector3(0, -0.025, 0)
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.05, 0.055, 0.06)
	dm.metallic = 0.6
	dm.roughness = 0.45
	disk.material_override = dm
	_avatar_root.add_child(disk)
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.8
	tor.outer_radius = 0.84
	tor.rings = 48
	tor.ring_segments = 6
	ring.mesh = tor
	ring.scale = Vector3(1, 0.12, 1)
	ring.position = Vector3(0, 0.005, 0)
	ring.material_override = Build.emissive(Color(0.85, 0.12, 0.08), 1.6)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_avatar_root.add_child(ring)


## يطلب تحميل الأفاتار في خيط خلفي (حتى لا تتجمّد الواجهة)، ثم يظهره عند الجاهزية
func _set_avatar(idx: int) -> void:
	if not is_instance_valid(_avatar_root):
		return
	var path := "res://assets/characters/%d.glb" % idx
	if ResourceLoader.exists(path):
		ResourceLoader.load_threaded_request(path)
		_avatar_pending = idx
	else:
		_spawn_avatar(idx)


func _spawn_avatar(idx: int) -> void:
	_avatar_pending = -1
	if is_instance_valid(_avatar):
		_avatar.queue_free()
	var m := ModelScript.new()
	_avatar_root.add_child(m)
	m.setup(idx)
	m.rotation.y = PI
	_avatar = m


func _poll_avatar() -> void:
	if _avatar_pending < 0:
		return
	var path := "res://assets/characters/%d.glb" % _avatar_pending
	var st := ResourceLoader.load_threaded_get_status(path)
	if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	_spawn_avatar(_avatar_pending)


func _build_panel() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(PANEL_W, 0)
	panel.layout_direction = Control.LAYOUT_DIRECTION_RTL
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.012, 0.014, 0.018, 0.82)
	psb.border_color = Color(App.ACCENT.r, App.ACCENT.g, App.ACCENT.b, 0.75)
	psb.border_width_left = 2
	psb.content_margin_left = 30
	psb.content_margin_right = 36
	psb.content_margin_top = 20
	psb.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", psb)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)

	_page_title = Label.new()
	_page_title.add_theme_font_override("font", App.font_bold)
	_page_title.add_theme_font_size_override("font_size", 34)
	_page_title.add_theme_color_override("font_color", Color(0.94, 0.92, 0.88))
	col.add_child(_page_title)
	var bar := ColorRect.new()
	bar.color = App.ACCENT
	bar.custom_minimum_size = Vector2(70, 3)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(bar)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	col.add_child(gap)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.gui_input.connect(_on_screen_scroll_input.bind(scroll))
	col.add_child(scroll)
	_screen = VBoxContainer.new()
	_screen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_screen.add_theme_constant_override("separation", 10)
	scroll.add_child(_screen)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", Color(1.0, 0.6, 0.4))
	_status.add_theme_font_size_override("font_size", 20)
	col.add_child(_status)
	return panel


## تمرير شاشة الإعدادات/القوائم باللمس (ScrollContainer لا يدعم السحب باللمس تلقائياً)
var _screen_touch_active := false
var _screen_touch_index := -1
var _screen_mouse_down := false


func _on_screen_scroll_input(event: InputEvent, scroll: ScrollContainer) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_screen_touch_active = true
			_screen_touch_index = event.index
		elif event.index == _screen_touch_index:
			_screen_touch_active = false
			_screen_touch_index = -1
	elif event is InputEventScreenDrag:
		if event.index == _screen_touch_index:
			scroll.scroll_vertical -= int(round(event.relative.y))
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not _screen_touch_active:
			_screen_mouse_down = event.pressed
	elif event is InputEventMouseMotion:
		if _screen_mouse_down and not _screen_touch_active and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			scroll.scroll_vertical -= int(round(event.relative.y))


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
		if _back_t <= 0.0 and _cur == "play":
			_set_status("")
	if is_instance_valid(_rec):
		_rec.modulate.a = 1.0 if fmod(_t, 1.2) < 0.8 else 0.2
		_cam_info.text = "CAM 03  ·  CORRIDOR B\nDEC 02   03:%02d:%02d" % [(7 + int(_t / 60.0)) % 60, int(_t) % 60]
	if _cam:
		# حركة كاميرا بطيئة للأمام مع تنفّس
		var z := 0.5 - fmod(_t * 0.18, 9.0)
		_cam.position = Vector3(sin(_t * 0.25) * 0.12, 1.6 + sin(_t * 1.3) * 0.012, z)
		_cam.rotation = Vector3(sin(_t * 0.4) * 0.01, sin(_t * 0.18) * 0.04, sin(_t * 0.6) * 0.006)
	_poll_avatar()
	if is_instance_valid(_avatar):
		_avatar.rotation.y = PI + sin(_t * 0.55) * 0.5
		_avatar.animate(delta, 0.0)
	if _flick:
		var f := fmod(_t, 6.5)
		var on := not (f > 6.0 and randf() > 0.4)
		_flick.light_energy = 1.2 if on else 0.1
		_flick_mat.emission_energy_multiplier = 4.0 if on else 0.2
		if is_instance_valid(_title):
			_title.modulate.a = 1.0 if on else 0.55


# ------------------------------------------------------------ أدوات الصفحات

func _clear() -> void:
	for c in _screen.get_children():
		_screen.remove_child(c)
		c.queue_free()
	_hosts_box = null
	_rooms_body = null
	_lobby_list = null
	_start_btn = null
	_update_box = null
	_ip_edit = null
	_set_status("")


## يبدّل الصفحة: العنوان + تمييز عنصر القائمة الجانبية + تفريغ المحتوى
func _set_page(key: String, title: String, side_key: String) -> void:
	_cur = key
	_page_title.text = title
	_set_active(side_key)
	_set_side_enabled(true)
	_clear()


func _set_status(t: String) -> void:
	if is_instance_valid(_status):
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


func _button(text: String, cb: Callable, primary := false, parent: Control = null) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 62 if primary else 56)
	b.add_theme_font_size_override("font_size", 27 if primary else 24)
	if primary:
		b.add_theme_stylebox_override("normal", App.box_style(Color(0.55, 0.13, 0.1, 0.95), 3, App.ACCENT, 1))
		b.add_theme_stylebox_override("hover", App.box_style(Color(0.7, 0.16, 0.12, 0.98), 3, Color(1, 0.4, 0.3), 1))
		b.add_theme_stylebox_override("pressed", App.box_style(Color(0.4, 0.1, 0.08, 0.98), 3, App.ACCENT, 1))
		b.add_theme_color_override("font_color", Color(1, 1, 1))
	b.pressed.connect(func() -> void:
		App.sfx("click")
		cb.call())
	(parent if parent else _screen).add_child(b)
	return b


func _label(text: String, size := 22, color := Color(0.82, 0.86, 0.9), parent: Control = null) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	(parent if parent else _screen).add_child(l)
	return l


## بطاقة داكنة بإطار رفيع؛ تعيد الحاوية الداخلية
func _card(parent: Control = null, tint := Color(1, 1, 1, 0.045)) -> VBoxContainer:
	var pc := PanelContainer.new()
	# يسمح بمرور لمسة السحب عبر البطاقة لتصل حاوية التمرير الأب (وإلا تُبتلع هنا)
	pc.mouse_filter = Control.MOUSE_FILTER_PASS
	var sb := App.box_style(tint, 4, Color(1, 1, 1, 0.09), 1)
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	pc.add_theme_stylebox_override("panel", sb)
	(parent if parent else _screen).add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	pc.add_child(v)
	return v


func _section(title: String) -> VBoxContainer:
	var v := _card()
	var h := _label(title, 19, App.ACCENT.lightened(0.25), v)
	h.add_theme_font_override("font", App.font_bold)
	return v


func _set_character(i: int) -> void:
	Net.local_char = i
	for j in _char_buttons.size():
		_char_buttons[j].button_pressed = j == i
	if is_instance_valid(_char_desc):
		_char_desc.text = App.CHARACTERS[i]["desc"]
	_set_avatar(i)


func _set_chars_enabled(on: bool) -> void:
	for b in _char_buttons:
		b.disabled = not on
	if is_instance_valid(_name_edit):
		_name_edit.editable = on


func _isolate(s: String) -> String:
	return char(0x2066) + s + char(0x2069)


## زر الرجوع في أندرويد
func on_back() -> void:
	match _cur:
		"play":
			if _back_t > 0.0:
				get_tree().quit()
			else:
				_back_t = 2.0
				_set_status("اضغط رجوع مرة أخرى للخروج.")
		"lobby":
			Net.leave()
			_show_play()
		_:
			_show_play()


# ------------------------------------------------------------ لعب

func _show_play() -> void:
	_set_page("play", "لعب", "play")
	Net.stop_discovery()
	_set_chars_enabled(true)
	_label("اختر شخصيتك واكتب اسمك، ثم العب وحدك أو مع أصدقائك على نفس الشبكة.", 19, Color(0.72, 0.74, 0.78))
	_button("تجربة فردية", _on_solo, true)
	_button("استضافة غرفة", _on_host)
	_button("الانضمام إلى غرفة", func() -> void: _show_rooms())
	if App.update["state"] == "available":
		var c := _card(null, Color(0.9, 0.7, 0.2, 0.1))
		_label("يتوفر تحديث جديد للعبة", 22, Color(1.0, 0.85, 0.4), c)
		_label("افتح «الإعدادات» ← «التحديثات» لتحميله.", 17, Color(0.8, 0.78, 0.7), c)
	if App.best_time > 0.0:
		_label("أفضل وقت لك في الغرفة الأولى: %s" % _fmt_time(App.best_time), 19, App.GOLD)
	_reveal()


func _fmt_time(sec: float) -> String:
	return "%02d:%02d" % [int(sec) / 60, int(sec) % 60]


func _fmt_dur(sec: float) -> String:
	var m := int(sec / 60.0)
	if m >= 60:
		return "%d س %d د" % [m / 60, m % 60]
	return "%d د" % m


func _on_host() -> void:
	var err := Net.host_game()
	if err != OK:
		_set_status("تعذّرت الاستضافة (رمز الخطأ %d)." % err)
		return
	App.stat_add("hosted")
	App.save_settings()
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


# ------------------------------------------------------------ الغرف

func _show_rooms(tab := "") -> void:
	if tab != "":
		_rooms_tab = tab
	_set_page("rooms", "الغرف", "rooms")
	_set_chars_enabled(true)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	_screen.add_child(tabs)
	var defs := [["local", "محلي"], ["ip", "بحث بعنوان " + _isolate("IP")]]
	var tab_btns: Array[Button] = []
	for d in defs:
		var b := Button.new()
		b.toggle_mode = true
		b.text = d[1]
		b.custom_minimum_size = Vector2(0, 52)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.button_pressed = _rooms_tab == d[0]
		b.add_theme_font_size_override("font_size", 22)
		var key: String = d[0]
		b.pressed.connect(func() -> void:
			App.sfx("click")
			_rooms_tab = key
			for j in tab_btns.size():
				tab_btns[j].button_pressed = defs[j][0] == key
			_fill_rooms())
		tabs.add_child(b)
		tab_btns.append(b)
	_rooms_body = VBoxContainer.new()
	_rooms_body.add_theme_constant_override("separation", 10)
	_screen.add_child(_rooms_body)
	_fill_rooms()
	_reveal()


func _fill_rooms() -> void:
	if not is_instance_valid(_rooms_body):
		return
	for c in _rooms_body.get_children():
		_rooms_body.remove_child(c)
		c.queue_free()
	_hosts_box = null
	_ip_edit = null
	_set_status("")
	if _rooms_tab == "local":
		Net.start_discovery()
		_label("الغرف القريبة على نفس الشبكة أو نقطة الاتصال:", 20, App.GOLD, _rooms_body)
		_hosts_box = VBoxContainer.new()
		_hosts_box.add_theme_constant_override("separation", 8)
		_rooms_body.add_child(_hosts_box)
		_refresh_hosts()
		_button("استضافة غرفة جديدة", _on_host, false, _rooms_body)
	else:
		Net.stop_discovery()
		_label("اكتب عنوان المضيف (يظهر لصاحب الغرفة في شاشة الاستضافة):", 20, App.GOLD, _rooms_body)
		_ip_edit = LineEdit.new()
		_ip_edit.placeholder_text = "192.168.43.1"
		_ip_edit.custom_minimum_size = Vector2(0, 60)
		_ip_edit.layout_direction = Control.LAYOUT_DIRECTION_LTR
		_ip_edit.add_theme_font_size_override("font_size", 28)
		_rooms_body.add_child(_ip_edit)
		_button("اتصال", func() -> void: _connect_to(_ip_edit.text), true, _rooms_body)


func _refresh_hosts() -> void:
	if not is_instance_valid(_hosts_box):
		return
	for c in _hosts_box.get_children():
		_hosts_box.remove_child(c)
		c.queue_free()
	if Net.found_hosts.is_empty():
		_label("جارٍ البحث عن غرف... (يجب أن يكون الجميع على نفس الشبكة)", 18, Color(0.55, 0.6, 0.66), _hosts_box)
		return
	for ip in Net.found_hosts:
		var h: Dictionary = Net.found_hosts[ip]
		_room_card(_hosts_box, "غرفة %s" % h["name"], "%s   ·   %d/4" % [str(ip), int(h["count"])], str(ip))


## بطاقة غرفة: الاسم + العنوان + زر انضمام
func _room_card(parent: Control, title: String, sub: String, ip: String) -> void:
	var pc := PanelContainer.new()
	var sb := App.box_style(Color(1, 1, 1, 0.05), 4, Color(1, 1, 1, 0.1), 1)
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	pc.add_theme_stylebox_override("panel", sb)
	parent.add_child(pc)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	pc.add_child(hb)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(info)
	var t := _label(title, 24, Color(0.95, 0.94, 0.9), info)
	t.add_theme_font_override("font", App.font_bold)
	var s := _label(sub, 16, GREY, info)
	s.layout_direction = Control.LAYOUT_DIRECTION_LTR
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var jb := Button.new()
	jb.text = "انضمام"
	jb.custom_minimum_size = Vector2(120, 52)
	jb.add_theme_stylebox_override("normal", App.box_style(Color(0.55, 0.13, 0.1, 0.95), 3, App.ACCENT, 1))
	jb.add_theme_stylebox_override("hover", App.box_style(Color(0.7, 0.16, 0.12, 0.98), 3, Color(1, 0.4, 0.3), 1))
	jb.pressed.connect(func() -> void: _connect_to(ip))
	hb.add_child(jb)


func _connect_to(ip: String) -> void:
	if ip.strip_edges() == "":
		_set_status("اكتب العنوان أولاً.")
		return
	App.sfx("click")
	_pending_ip = ip.strip_edges()
	if Net.join_game(ip) != OK:
		_set_status("عنوان غير صالح.")
		return
	_set_status("جارٍ الاتصال بـ " + ip + "...")


func _on_connected() -> void:
	App.stat_add("joined")
	var nm := "مضيف"
	if Net.found_hosts.has(_pending_ip):
		nm = str(Net.found_hosts[_pending_ip].get("name", nm))
	if _pending_ip != "":
		App.note_host(_pending_ip, nm)
	_show_lobby()


# ------------------------------------------------------------ الأصدقاء

func _ago(ts: float) -> String:
	var d := int(Time.get_unix_time_from_system() - ts)
	if d < 90:
		return "الآن"
	if d < 3600:
		return "منذ %d دقيقة" % (d / 60)
	if d < 86400:
		return "منذ %d ساعة" % (d / 3600)
	return "منذ %d يوماً" % (d / 86400)


func _show_friends() -> void:
	_set_page("friends", "الأصدقاء", "friends")
	_set_chars_enabled(true)
	if App.recent_hosts.is_empty():
		var c := _card()
		_label("لا يوجد أصدقاء بعد", 24, App.GOLD, c)
		_label("بعد أن تنضم إلى غرفة صديق يظهر هنا، لتعود إليه بضغطة واحدة في المرة القادمة.", 18, Color(0.7, 0.72, 0.76), c)
		_button("البحث عن غرف", func() -> void: _show_rooms("local"), true)
	else:
		_label("آخر الغرف التي انضممت إليها:", 20, App.GOLD)
		for e in App.recent_hosts:
			var ip := str(e.get("ip", ""))
			_room_card(_screen, "غرفة %s" % str(e.get("name", "مضيف")),
				"%s   ·   %s" % [ip, _ago(float(e.get("ts", 0.0)))], ip)
	_reveal()


# ------------------------------------------------------------ إحصائيات

func _stat_card(grid: GridContainer, value: String, caption: String) -> void:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := App.box_style(Color(1, 1, 1, 0.05), 4, Color(1, 1, 1, 0.09), 1)
	sb.content_margin_top = 14
	sb.content_margin_bottom = 12
	pc.add_theme_stylebox_override("panel", sb)
	grid.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	pc.add_child(v)
	var val := _label(value, 38, App.GOLD, v)
	val.add_theme_font_override("font", App.font_bold)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var cap := _label(caption, 17, GREY, v)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _show_stats() -> void:
	_set_page("stats", "إحصائيات", "stats")
	_set_chars_enabled(true)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_screen.add_child(grid)
	_stat_card(grid, str(int(App.stats["games"])), "ألعاب بدأتها")
	_stat_card(grid, str(int(App.stats["wins"])), "غرف أنهيتها")
	_stat_card(grid, _fmt_time(App.best_time) if App.best_time > 0.0 else "--:--", "أفضل وقت")
	_stat_card(grid, _fmt_dur(float(App.stats["play_time"])), "وقت اللعب")
	_stat_card(grid, str(int(App.stats["hosted"])), "غرف استضفتها")
	_stat_card(grid, str(int(App.stats["joined"])), "غرف انضممت إليها")
	_label("تُحفظ الإحصائيات على هاتفك فقط.", 16, Color(0.5, 0.52, 0.56))
	_reveal()


# ------------------------------------------------------------ الإعدادات (مع التحديثات)

func _show_settings() -> void:
	_set_page("settings", "الإعدادات", "settings")
	_set_chars_enabled(true)
	# الصوت والتحكم
	var a := _section("الصوت والتحكم")
	a.add_child(App.make_slider("الصوت", 0.0, 1.0, App.volume, func(v: float) -> void:
		App.set_volume(v)
		App.save_settings()))
	a.add_child(App.make_slider("حساسية النظر", 0.4, 2.0, App.sens, func(v: float) -> void:
		App.sens = v
		App.save_settings()))
	# الرسوم
	var q := _section("الرسوم والدقة")
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 6)
	q.add_child(qrow)
	var qdesc := _label(App.QUALITY_DESC[App.quality], 16, Color(0.62, 0.64, 0.68), q)
	var qbtns: Array[Button] = []
	for i in App.QUALITY_NAMES.size():
		var b := Button.new()
		b.toggle_mode = true
		b.text = App.QUALITY_NAMES[i]
		b.custom_minimum_size = Vector2(0, 50)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.button_pressed = App.quality == i
		b.add_theme_font_size_override("font_size", 22)
		var idx := i
		b.pressed.connect(func() -> void:
			App.sfx("click")
			App.quality = idx
			App.save_settings()
			qdesc.text = App.QUALITY_DESC[idx]
			for j in qbtns.size():
				qbtns[j].button_pressed = j == idx)
		qrow.add_child(b)
		qbtns.append(b)
	_label("تُطبَّق عند بدء لعبة جديدة.", 15, Color(0.5, 0.52, 0.56), q)
	# التحديثات
	var u := _section("التحديثات")
	_update_box = VBoxContainer.new()
	_update_box.add_theme_constant_override("separation", 8)
	u.add_child(_update_box)
	_fill_update_card()
	if App.update["state"] == "idle" or App.update["state"] == "error":
		App.check_update()
	# حول
	var ab := _section("حول اللعبة")
	_label("SHARED MIND  " + _isolate("v" + App.VERSION) + "\nلعبة ألغاز تعاونية لـ 2–4 لاعبين.", 17, Color(0.78, 0.8, 0.84), ab)
	_label("الخطوط: Tajawal وReem Kufi (رخصة OFL). الأصوات: عينات مسجّلة CC0 من OpenGameArt (منها Kenney). الأجسام والخامات: Poly Haven (CC0). الشخصيات: أفاتارات مفتوحة للاستخدام غير التجاري.", 14, Color(0.5, 0.52, 0.56), ab)
	_reveal()


func _fill_update_card() -> void:
	if not is_instance_valid(_update_box):
		return
	for c in _update_box.get_children():
		_update_box.remove_child(c)
		c.queue_free()
	var st: String = App.update["state"]
	var build := App.current_build()
	var ver := "الإصدار الحالي: " + _isolate(App.VERSION)
	ver += ("  (بناء %d)" % build) if build > 0 else "  (نسخة تطوير)"
	_label(ver, 19, Color(0.8, 0.82, 0.86), _update_box)
	match st:
		"checking":
			_label("جارٍ التحقق من وجود تحديث...", 20, App.GOLD, _update_box)
		"available":
			_label("يتوفر تحديث جديد: " + _isolate(str(App.update["tag"])), 22, Color(0.55, 0.95, 0.6), _update_box)
			var notes: String = str(App.update["notes"])
			if notes != "":
				if notes.length() > 420:
					notes = notes.substr(0, 420) + "..."
				_label("ما الجديد:\n" + notes, 16, Color(0.75, 0.77, 0.8), _update_box)
			_button("تحميل التحديث", func() -> void: App.open_download(), true, _update_box)
			_label("سيفتح المتصفح لتنزيل الملف، ثم اضغط عليه لتثبيته فوق نسختك الحالية. تبقى إعداداتك وإحصائياتك.", 15, Color(0.55, 0.57, 0.6), _update_box)
		"latest":
			_label("أنت تستخدم أحدث إصدار.", 20, Color(0.55, 0.95, 0.6), _update_box)
		"dev":
			_label("هذه نسخة تطوير. آخر إصدار منشور: " + _isolate(str(App.update["tag"])), 18, App.GOLD, _update_box)
		"error":
			_label(str(App.update["msg"]), 18, Color(1.0, 0.6, 0.4), _update_box)
		_:
			_label("اضغط الزر للتحقق من وجود نسخة أحدث.", 18, Color(0.7, 0.72, 0.76), _update_box)
	var chk := _button("التحقق من وجود تحديث", func() -> void: App.check_update(), false, _update_box)
	chk.disabled = st == "checking"


func _on_update_checked() -> void:
	_refresh_badge()
	if _cur == "settings":
		_fill_update_card()


# ------------------------------------------------------------ طريقة اللعب

func _show_howto() -> void:
	_set_page("howto", "كيف تلعب", "howto")
	_set_chars_enabled(true)
	var c := _card()
	_label("• الهدف: اخرجوا من الغرفة معاً. كل لغز يحتاج جهتين تتعاونان.", 19, Color(0.82, 0.86, 0.9), c)
	_label("• من 2 إلى 4 لاعبين على نفس شبكة Wi-Fi أو على نقطة اتصال (Hotspot) من أحدكم.", 19, Color(0.82, 0.86, 0.9), c)
	_label("• المضيف يضغط «استضافة غرفة»، والباقون يدخلون «الغرف» ويضغطون «انضمام».", 19, Color(0.82, 0.86, 0.9), c)
	_label("• الحركة: العصا في يسار الشاشة. النظر: اسحب يمين الشاشة. التفاعل: المس الشيء مباشرة.", 19, Color(0.82, 0.86, 0.9), c)
	_label("• كل جهة ترى جزءاً من اللغز. تحدّثوا ووصفوا ما ترونه لبعضكم.", 19, Color(0.82, 0.86, 0.9), c)
	_reveal()


# ------------------------------------------------------------ الردهة

func _show_lobby() -> void:
	_set_page("lobby", "الردهة", "play")
	Net.stop_discovery()
	_set_chars_enabled(false)
	_set_side_enabled(false)
	if multiplayer.is_server():
		var ips := Net.local_ips()
		var c := _card()
		_label("أنت المضيف. عنوانك:", 19, GREY, c)
		var ipl := _label(", ".join(ips) if ips.size() > 0 else "غير معروف", 28, App.ACCENT.lightened(0.3), c)
		ipl.layout_direction = Control.LAYOUT_DIRECTION_LTR
		ipl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label("شغّل نقطة الاتصال (Hotspot) أو اتصلوا بنفس شبكة Wi-Fi، ثم يدخل أصدقاؤك «الغرف» ← «انضمام».", 16, Color(0.7, 0.72, 0.76), c)
	else:
		_label("متصل! بانتظار أن يبدأ المضيف...", 22, App.ACCENT.lightened(0.3))
	_label("اللاعبون (حتى 4):", 21, App.GOLD)
	_lobby_list = VBoxContainer.new()
	_lobby_list.add_theme_constant_override("separation", 6)
	_screen.add_child(_lobby_list)
	if multiplayer.is_server():
		_start_btn = _button("ابدأ اللعبة", func() -> void: _begin_game(), true)
	_button("مغادرة", func() -> void:
		Net.leave()
		_show_play())
	_refresh_lobby()
	_reveal()


func _refresh_lobby() -> void:
	if not is_instance_valid(_lobby_list):
		return
	for c in _lobby_list.get_children():
		_lobby_list.remove_child(c)
		c.queue_free()
	for id in Net.players:
		var p: Dictionary = Net.players[id]
		var ch: Dictionary = App.CHARACTERS[int(p["char"])]
		var l := Label.new()
		l.text = "•  %s  —  %s%s" % [p["name"], ch["name"], "  (المضيف)" if int(id) == 1 else ""]
		l.add_theme_font_size_override("font_size", 23)
		_lobby_list.add_child(l)
	if is_instance_valid(_start_btn):
		_start_btn.disabled = Net.players.size() < 2
		_start_btn.text = "ابدأ اللعبة" if Net.players.size() >= 2 else "بانتظار لاعب آخر على الأقل..."


## للتوافق مع الاستدعاءات القديمة
func _show_main() -> void:
	_show_play()


func _show_join() -> void:
	_show_rooms("local")
