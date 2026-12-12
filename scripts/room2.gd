extends Node3D
## الغرفة الثانية: «المكتبة». منطق الألغاز يعمل على المضيف ويُزامن مع الجميع.
##
## الفريق يتفرّق من جديد: شبكة حديدية تقسم المكتبة إلى قاعة القراءة (جنوباً) والأرشيف (شمالاً).
##  1) مصباح الأشعة فوق البنفسجية في القاعة يكشف (لحامله وحده) ترتيب الرموز على السجادة الجدارية؛
##     ومن في الأرشيف يسحب الكتب الخمسة بالترتيب ← ترتفع الشبكة.
##  2) لوحان حجريان عند النافذتين: يجب أن يقف عليهما شخصان معاً ← تنفتح علبة العرض وفيها مفتاح نحاسي.
##  3) المفتاح يفتح ساعة الجد؛ ضبط عقاربها على الوقت المكتوب بالحبر الخفي يفتح الباب السري.

const Build := preload("res://scripts/build.gd")
const PlayerScript := preload("res://scripts/player.gd")
const HudScript := preload("res://scripts/hud.gd")
const Props := preload("res://scripts/props.gd")
const P2 := preload("res://scripts/props2.gd")

const H := 3.8
const GRILLE_Z := -1.5
const HINT_DELAY := 110.0
const UV_INK := Color(0.72, 0.42, 1.0)
const BOOK_COLORS := [Color(0.95, 0.15, 0.1), Color(0.2, 0.45, 1.0), Color(0.15, 0.85, 0.3),
	Color(1.0, 0.8, 0.1), Color(0.75, 0.3, 1.0)]
const BOOK_SYMBOLS := [0, 1, 2, 3, 4]

var hud
var local_player
var players_node: Node3D
var spawner: MultiplayerSpawner

var state := {
	"bcode": [], "bseq": [], "bdone": false, "gate": false,
	"uv": "stand", "plates": 0, "case": false, "key": "case", "cdoor": false,
	"tcode": [1, 1], "hh": 0, "mm": 0, "secret": false, "done": false, "hints": 0,
}

# المضيف فقط
var _loaded := {}
var _spawned := false
var _plate_t := 0.0
var _hint_t := 0.0

# عناصر مرئية
var _focus := ""
var _gate: Node3D
var _books: Array = []
var _book_rest: Array = []
var _book_out: Array = []
var _book_base := Vector3.ZERO
var _tw := {}
var _uv: Dictionary = {}
var _uv_node: Node3D
var _uv_light: SpotLight3D
var _uv_body: StaticBody3D
var _uv_rest := Vector3(0.8, 0.839, 2.4)
var _uv_groups: Array = []
var _uv_text_nodes: Array = []
var _uv_extra: Node3D
var _mural_root: Node3D
var _clue_root: Node3D
var _tap_slots: Array = []
var _plates: Array = []
var _plate_areas: Array = []
var _case: Dictionary = {}
var _key: Node3D
var _key_body: StaticBody3D
var _clock: Dictionary = {}
var _last_hh := 0
var _last_mm := 0
var _secret_pivot: Node3D
var _secret_light: OmniLight3D
var _exit_zone: Area3D
var _portrait: Dictionary = {}
var _pupil_base: Array = []
var _flickers: Array = []
var _fire_flames: Array = []
var _timer_labels: Array = []
var _timer_running := false
var _elapsed := 0.0
var _play_time := 0.0
var _dim := 1.0
var _dim_t := 0.0
var _scare_t := 25.0
var _creak_t := 12.0
var _blackout_t := 70.0
var _names := {}


func _ready() -> void:
	App.apply_quality(get_viewport())
	_elapsed = Net.carried_time
	var t0 := Time.get_ticks_msec()
	var shots_mode: bool = get_tree().root.has_meta("shots")
	_build_environment()
	_build_room()
	if shots_mode:
		print("R2 env+room ", Time.get_ticks_msec() - t0)
	_build_secret()
	_build_shelves()
	if shots_mode:
		print("R2 secret+shelves ", Time.get_ticks_msec() - t0)
	_build_furniture()
	if shots_mode:
		print("R2 furniture ", Time.get_ticks_msec() - t0)
	_build_puzzles()
	if shots_mode:
		print("R2 puzzles ", Time.get_ticks_msec() - t0)
	_build_atmosphere()
	if shots_mode:
		print("R2 furniture+puzzles+atmosphere ", Time.get_ticks_msec() - t0)

	players_node = Node3D.new()
	players_node.name = "Players"
	add_child(players_node)
	spawner = MultiplayerSpawner.new()
	spawner.name = "Spawner"
	add_child(spawner)
	spawner.spawn_path = NodePath("../Players")
	spawner.spawn_function = _spawn_player

	hud = HudScript.new()
	add_child(hud)
	_update_objective()
	if not get_tree().root.has_meta("shots"):
		_intro()

	multiplayer.peer_disconnected.connect(_on_peer_left)

	if multiplayer.is_server():
		var pool := [0, 1, 2, 3, 4]
		pool.shuffle()
		state["bcode"] = pool
		state["tcode"] = [randi_range(1, 11), randi_range(1, 11)]
		if Net.solo:
			state["gate"] = true
		_apply_all()
		_loaded[1] = true
		_check_start()
	else:
		_client_ready.rpc_id(1)


# ================================================================ الشبكة

@rpc("any_peer", "reliable")
func _client_ready() -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	_full_state.rpc_id(id, state)
	_loaded[id] = true
	_check_start()


@rpc("authority", "reliable")
func _full_state(s: Dictionary) -> void:
	state = s
	_apply_all()


func _check_start() -> void:
	if _spawned:
		return
	for id in Net.players:
		if not _loaded.has(id):
			return
	_spawned = true
	var ids: Array = Net.players.keys()
	ids.sort()
	var spots_s := [Vector3(-1.6, 0, 4.1), Vector3(1.6, 0, 4.1)]
	var spots_n := [Vector3(-2.4, 0, -2.7), Vector3(2.4, 0, -2.7)]
	for i in ids.size():
		var id: int = ids[i]
		var south := i % 2 == 0
		var list: Array = spots_s if south else spots_n
		var pos: Vector3 = list[(i / 2) % list.size()]
		spawner.spawn({
			"id": id, "name": Net.players[id]["name"], "char": Net.players[id]["char"],
			"pos": pos, "yaw": 0.0 if south else PI,
		})
	if get_tree().root.has_meta("shots"):
		print("R2 players spawned")
	get_tree().create_timer(4.0).timeout.connect(func() -> void:
		if Net.solo:
			_say.rpc("استيقظتَ في مكتبة قديمة. الباب خلفك اختفى. ابحث عن شيء يكشف ما لا تراه العين.")
		else:
			_say.rpc("استيقظتم في مكان آخر... مكتبة قديمة. الباب خلفكم اختفى، والشبكة الحديدية تفصل بينكم من جديد. تحدّثوا."))


## عنوان المرحلة فوق شاشة سوداء تتلاشى ببطء
func _intro() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(black)
	var title := Label.new()
	title.text = "المرحلة 2\nالمكتبة"
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", App.font_sign)
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(0.92, 0.76, 0.42))
	title.modulate.a = 0.0
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(title)
	var t := create_tween()
	t.tween_property(title, "modulate:a", 1.0, 0.9)
	t.tween_interval(1.7)
	t.set_parallel(true)
	t.tween_property(title, "modulate:a", 0.0, 1.6)
	t.tween_property(black, "color:a", 0.0, 2.0)
	t.chain().tween_callback(layer.queue_free)


func _spawn_player(data: Variant) -> Node:
	var p = PlayerScript.new()
	p.setup(data)
	p.game = self
	_names[int(data["id"])] = str(data["name"])
	if p.peer_id == multiplayer.get_unique_id():
		local_player = p
		_timer_running = true
		hud.player = p
		if hud.touch:
			hud.touch.player = p
		get_tree().create_timer(5.0).timeout.connect(func() -> void:
			if is_instance_valid(hud):
				hud.show_tip("المس الأشياء للتفاعل  ·  العصا يساراً للحركة  ·  اسحب يميناً للنظر" if hud.touch
					else "للحركة: \u2066WASD\u2069\nللنظر: الفأرة\nللتفاعل: \u2066E\u2069 أو النقر", 8.0))
	return p


func _on_peer_left(id: int) -> void:
	if not multiplayer.is_server():
		return
	var n := players_node.get_node_or_null(str(id))
	if n:
		n.queue_free()
	var me := "p%d" % id
	if state["uv"] == me:
		_put("uv", "stand")
	if state["key"] == me:
		_put("key", "case")
	_say.rpc("غادر %s اللعبة." % str(_names.get(id, "أحد اللاعبين")))


func _put(key: String, value: Variant) -> void:
	state[key] = value
	_hint_t = 0.0
	_apply_state.rpc(key, value)


@rpc("authority", "call_local", "reliable")
func _apply_state(key: String, value: Variant) -> void:
	state[key] = value
	_on_state(key, value, false)


@rpc("authority", "call_local", "reliable")
func _say(text: String) -> void:
	if hud:
		hud.say("المشرف: " + text)


@rpc("authority", "call_local", "reliable")
func _event(what: String) -> void:
	match what:
		"wrong":
			App.sfx("wrong")
		"thud":
			App.sfx("far_thump", -4.0)


func _apply_all() -> void:
	for k in state:
		_on_state(k, state[k], true)


# ================================================================ التفاعل

func set_focus(iid: String) -> void:
	_focus = iid


func is_inspecting() -> bool:
	return false


func inspect_tap() -> void:
	pass


func inspect_rotate(_d: Vector2) -> void:
	pass


func on_back() -> void:
	if not hud:
		return
	if hud.is_overlay_open():
		hud.close_overlay()
	else:
		hud.toggle_pause()


func interact_pressed() -> void:
	if _focus == "" or (hud and hud.is_blocking()):
		return
	if _focus == "dossier":
		hud.show_text("سجلّ أمين المكتبة", _dossier_text())
		return
	_request.rpc_id(1, _focus)


func _dossier_text() -> String:
	var lines := PackedStringArray()
	lines.append("هذه المكتبة أقدم من المختبر. من دخلها لم يُحسن الخروج منها.")
	lines.append("")
	lines.append("• الشبكة الحديدية لا ترتفع إلا بسحب المجلدات الخمسة في الأرشيف بترتيبها الصحيح. الترتيب مرسوم بحبرٍ خفي على السجادة الجدارية، ولا يراه إلا من يحمل مصباح الأشعة فوق البنفسجية.")
	lines.append("• اللوحان الحجريان عند النافذتين يحتاجان إلى شخصين في اللحظة نفسها.")
	lines.append("• مفتاح الساعة النحاسي محفوظ في علبة العرض. وللساعة وقتٌ واحد صحيح، كُتب بالحبر الخفي أيضاً.")
	lines.append("• إن لم يكن معك أحد... فقد لا يكون هذا صحيحاً تماماً.")
	return "\n".join(lines)


func _held_text() -> String:
	var me := "p%d" % multiplayer.get_unique_id()
	var parts := PackedStringArray()
	if state["uv"] == me:
		parts.append("مصباح الأشعة فوق البنفسجية")
	if state["key"] == me:
		parts.append("مفتاح الساعة النحاسي")
	if parts.is_empty():
		return ""
	return "تحمل: " + " + ".join(parts)


func _prompt_for(iid: String) -> String:
	var me := "p%d" % multiplayer.get_unique_id()
	match iid:
		"uv":
			return "التقط مصباح الأشعة فوق البنفسجية"
		"uvstand":
			return "ضع المصباح في مكانه" if state["uv"] == me else ""
		"dossier":
			return "اقرأ سجلّ أمين المكتبة"
		"key":
			return "التقط المفتاح النحاسي"
		"clock_door":
			if state["cdoor"]:
				return ""
			return "افتح باب الساعة بالمفتاح" if state["key"] == me else "باب الساعة مقفل"
		"clock_h":
			return "أدر عجلة الساعات"
		"clock_m":
			return "أدر عجلة الدقائق"
		"secret":
			return "" if state["secret"] else "رفّ كتب ثقيل لا يتحرك"
		"door_in":
			return "الباب مغلق من الخارج"
	if iid.begins_with("book_"):
		return "" if state["bdone"] else "اسحب الكتاب"
	return ""


@rpc("any_peer", "call_local", "reliable")
func _request(iid: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	var me := "p%d" % sender
	match iid:
		"uv":
			if state["uv"] == "stand":
				_put("uv", me)
		"uvstand":
			if state["uv"] == me:
				_put("uv", "stand")
		"key":
			if state["key"] == "case" and state["case"]:
				_put("key", me)
		"clock_door":
			if state["key"] == me and not state["cdoor"]:
				_put("key", "used")
				_put("cdoor", true)
				get_tree().create_timer(2.0).timeout.connect(func() -> void:
					_say.rpc("الساعة تنتظر وقتاً محدداً. الأرقام المكتوبة بالحبر الخفي تعرفه."))
		"clock_h":
			_turn_clock(true)
		"clock_m":
			_turn_clock(false)
	if iid.begins_with("book_"):
		_pull_book(int(iid.substr(5)))


func _pull_book(i: int) -> void:
	if state["bdone"] or i < 0 or i > 4:
		return
	var seq: Array = (state["bseq"] as Array).duplicate()
	if seq.size() >= 5 or seq.has(i):
		return
	seq.append(i)
	_put("bseq", seq)
	if seq.size() < 5:
		return
	if seq == state["bcode"]:
		_put("bdone", true)
		_put("gate", true)
		get_tree().create_timer(2.5).timeout.connect(func() -> void:
			_say.rpc("الشبكة ترتفع! اللغز التالي: اللوحان الحجريان عند النافذتين يحتاجان إلى من يقف عليهما معاً."))
	else:
		_event.rpc("wrong")
		get_tree().create_timer(1.3).timeout.connect(func() -> void:
			if not state["bdone"]:
				_put("bseq", []))


func _turn_clock(hour: bool) -> void:
	if not state["cdoor"] or state["secret"]:
		return
	if hour:
		_put("hh", (int(state["hh"]) + 1) % 12)
	else:
		_put("mm", (int(state["mm"]) + 1) % 12)
	var tc: Array = state["tcode"]
	if int(state["hh"]) == int(tc[0]) and int(state["mm"]) == int(tc[1]):
		_put("secret", true)
		get_tree().create_timer(6.5).timeout.connect(func() -> void:
			_say.rpc("الباب السري انفتح... ادخلوا جميعاً. لا تتركوا أحداً خلفكم."))


# ================================================================ تحديث المرئيات

func _on_state(key: String, value: Variant, quiet: bool) -> void:
	match key:
		"bcode":
			_refresh_mural()
		"bseq":
			_update_books(value as Array, quiet)
		"gate":
			if value:
				_open_gate(quiet)
		"uv":
			_uv_changed(str(value), quiet)
		"plates":
			_plates_changed(int(value), quiet)
		"case":
			if value:
				_open_case(quiet)
		"key":
			_key_changed(str(value), quiet)
		"cdoor":
			if value:
				_open_clock_door(quiet)
		"tcode":
			_refresh_clue()
		"hh", "mm":
			_update_clock(quiet)
		"secret":
			if value:
				_open_secret(quiet)
		"done":
			if value:
				_finish(quiet)
	_update_objective()


func _update_books(seq: Array, quiet: bool) -> void:
	for i in _books.size():
		var b: Node3D = _books[i]
		var out := seq.has(i)
		var target: Vector3 = (_book_rest[i] as Vector3) + (Vector3(0, 0, 0.07) if out else Vector3.ZERO)
		var was: bool = _book_out[i]
		_book_out[i] = out
		if quiet:
			b.position = target
			continue
		var old = _tw.get("book%d" % i)
		if old != null and old.is_valid():
			old.kill()
		var t := create_tween()
		_tw["book%d" % i] = t
		t.tween_property(b, "position", target, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if out != was:
			App.sfx_at("book", self, b.global_position, 2.0 if out else -3.0)


func _open_gate(quiet: bool) -> void:
	if _gate == null:
		return
	if quiet:
		_gate.position.y = 3.3
		return
	App.sfx_at("wheel", self, Vector3(0, 1.5, GRILLE_Z), 4.0)
	var t := create_tween()
	t.tween_property(_gate, "position:y", 3.3, 3.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func() -> void:
		App.sfx_at("door", self, Vector3(0, 3.2, GRILLE_Z), 3.0))


func _uv_changed(v: String, quiet: bool) -> void:
	var me := "p%d" % multiplayer.get_unique_id()
	if _uv_light:
		_uv_light.visible = v.begins_with("p")
	if v != me:
		# لم تعد تحمله أنت: أطفئ كل ما كان مكشوفاً لك شخصياً
		for g: Node3D in _uv_groups:
			g.visible = false
		for t: Node3D in _uv_text_nodes:
			t.visible = false
	if _uv_body:
		_uv_body.collision_layer = 2 if v == "stand" else 0
	if hud:
		hud.set_held(_held_text())
	if not quiet:
		App.sfx("pickup", -4.0)


## أداة اختبار/لقطات فقط: تُظهر كل أدلة الأشعة فوق البنفسجية يدوياً للتحقق البصري في CI،
## دون المساس بآلية التوجيه الفعلية التي يستخدمها اللاعب الحقيقي
var _debug_force_uv_reveal := false


func _debug_set_force_uv_reveal(v: bool) -> void:
	_debug_force_uv_reveal = v


## يكشف فقط ما تُشير إليه شعاع المصباح فعلياً (مسافة + زاوية)، وليس كل شيء عند مجرد حمله
func _update_uv_reveal() -> void:
	if _uv_light == null or (_uv_groups.is_empty() and _uv_text_nodes.is_empty()):
		return
	var me := "p%d" % multiplayer.get_unique_id()
	if str(state["uv"]) != me:
		return
	if _debug_force_uv_reveal:
		for g: Node3D in _uv_groups:
			g.visible = true
		for t: Node3D in _uv_text_nodes:
			t.visible = true
		return
	var lp: Vector3 = _uv_light.global_transform.origin
	var fwd: Vector3 = -_uv_light.global_transform.basis.z.normalized()
	var rng: float = _uv_light.spot_range
	var cos_half: float = cos(deg_to_rad(_uv_light.spot_angle))
	for g: Node3D in _uv_groups:
		g.visible = _uv_in_beam(g.global_transform.origin, lp, fwd, rng, cos_half)
	for t: Node3D in _uv_text_nodes:
		t.visible = _uv_in_beam(t.global_transform.origin, lp, fwd, rng, cos_half)


func _uv_in_beam(target: Vector3, lp: Vector3, fwd: Vector3, rng: float, cos_half: float) -> bool:
	var to_t := target - lp
	var dist := to_t.length()
	if dist < 0.05 or dist > rng:
		return false
	return (to_t / dist).dot(fwd) >= cos_half


func _plates_changed(bits: int, quiet: bool) -> void:
	for i in _plates.size():
		var m: StandardMaterial3D = _plates[i]["ring"]
		var halo: StandardMaterial3D = _plates[i].get("halo")
		var on := (bits & (1 << i)) != 0
		var target := 2.6 if on else 0.0
		var halo_target := 0.75 if on else 0.0
		if quiet:
			m.emission_energy_multiplier = target
			if halo:
				halo.albedo_color.a = halo_target
		else:
			var was := m.emission_energy_multiplier > 1.0
			create_tween().tween_property(m, "emission_energy_multiplier", target, 0.35)
			if halo:
				create_tween().tween_property(halo, "albedo_color:a", halo_target, 0.45)
			if on != was:
				App.sfx_at("stone", self, (_plates[i]["pos"] as Vector3), 2.0)


func _open_case(quiet: bool) -> void:
	if _case.is_empty():
		return
	var lid: Node3D = _case["lid"]
	var body: StaticBody3D = _case["lid_body"]
	body.collision_layer = 0
	if quiet:
		lid.position.y = 0.94 + 0.7
		return
	App.sfx_at("lever", self, lid.global_position, 2.0)
	var t := create_tween()
	t.tween_interval(0.3)
	t.tween_property(lid, "position:y", 0.94 + 0.7, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func() -> void:
		App.sfx_at("chime", self, lid.global_position, -2.0))
	if multiplayer.is_server():
		get_tree().create_timer(2.5).timeout.connect(func() -> void:
			_say.rpc("العلبة انفتحت. المفتاح النحاسي يخصّ ساعة الجد في الأرشيف."))


func _key_changed(v: String, quiet: bool) -> void:
	if _key == null:
		return
	_key.visible = v != "used"
	if _key_body:
		_key_body.collision_layer = 2 if v == "case" else 0
	if hud:
		hud.set_held(_held_text())
	if not quiet and v.begins_with("p"):
		App.sfx("pickup", -4.0)


func _open_clock_door(quiet: bool) -> void:
	if _clock.is_empty():
		return
	var door: Node3D = _clock["door"]
	(_clock["door_body"] as StaticBody3D).collision_layer = 0
	if quiet:
		door.rotation_degrees.y = -100.0
		return
	var cp: Vector3 = (_clock["root"] as Node3D).global_position + Vector3(0, 0.9, 0.3)
	App.sfx_at("keyturn", self, cp, 4.0)
	var t := create_tween()
	t.tween_interval(1.0)
	t.tween_callback(func() -> void:
		App.sfx_at("creak", self, cp, 0.0))
	t.tween_property(door, "rotation_degrees:y", -100.0, 1.2).set_trans(Tween.TRANS_SINE)


func _update_clock(quiet: bool) -> void:
	if _clock.is_empty():
		return
	var hh := int(state["hh"])
	var mm := int(state["mm"])
	var hand_h: Node3D = _clock["hand_h"]
	var hand_m: Node3D = _clock["hand_m"]
	var wh: Node3D = _clock["wheel_h"]
	var wm: Node3D = _clock["wheel_m"]
	var targets := [
		[hand_h, -deg_to_rad(float(hh) * 30.0 + float(mm) * 0.5)],
		[hand_m, -deg_to_rad(float(mm) * 30.0)],
		[wh, -deg_to_rad(float(hh) * 30.0)],
		[wm, -deg_to_rad(float(mm) * 30.0)],
	]
	for tg in targets:
		var n: Node3D = tg[0]
		var want: float = tg[1]
		var cur := n.rotation.z
		want = cur + wrapf(want - cur, -PI, PI)
		if quiet:
			n.rotation.z = want
		else:
			create_tween().tween_property(n, "rotation:z", want, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if not quiet and (hh != _last_hh or mm != _last_mm):
		App.sfx_at("lever", self, wh.global_position, -4.0)
	_last_hh = hh
	_last_mm = mm


func _open_secret(quiet: bool) -> void:
	if _secret_pivot == null:
		return
	if quiet:
		_secret_pivot.rotation_degrees.y = 95.0
		if _secret_light:
			_secret_light.light_energy = 1.8
		return
	var cp: Vector3 = (_clock["root"] as Node3D).global_position + Vector3(0, 1.7, 0.4)
	App.sfx_at("chime", self, cp, 5.0)
	var t := create_tween()
	t.tween_interval(1.5)
	t.tween_callback(func() -> void:
		App.sfx_at("chime", self, cp, 5.0))
	t.tween_interval(1.5)
	t.tween_callback(func() -> void:
		App.sfx_at("chime", self, cp, 5.0)
		App.sfx_at("grind", self, Vector3(4.2, 1.2, -5.5), 6.0))
	t.tween_property(_secret_pivot, "rotation_degrees:y", 95.0, 3.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func() -> void:
		if _secret_light:
			_secret_light.light_energy = 1.8)


func _finish(quiet: bool) -> void:
	_timer_running = false
	if quiet or hud == null:
		return
	var t := create_tween()
	t.tween_interval(1.0)
	t.tween_callback(_show_end)


func _fmt_time(t: float) -> String:
	var sec := int(t)
	return "%02d:%02d" % [sec / 60, sec % 60]


func _show_end() -> void:
	var extra := ""
	if not get_tree().root.has_meta("shots"):
		App.stat_add("wins")
		if _elapsed > 5.0:
			if App.best_time <= 0.0 or _elapsed < App.best_time:
				extra = "\nرقم قياسي جديد لديك!" if App.best_time > 0.0 else ""
				App.best_time = _elapsed
				App.save_settings()
			else:
				extra = "\nأفضل وقت لديك: %s" % _fmt_time(App.best_time)
	if int(state.get("hints", 0)) > 0:
		extra += "\nتلميحات المشرف: %d" % int(state["hints"])
	hud.show_end("أحسنتم! أنهيتم المرحلة الثانية",
		"وقتكم الكلي: %s%s\n\nكشفتم ترتيب الكتب بالحبر الخفي، ووقفتم معاً على اللوحين الحجريين، وضبطتم ساعة الجد.\n\nالمرحلة الثالثة تنتظركم في الأسفل... قريباً." % [_fmt_time(_elapsed), extra])


func _update_objective() -> void:
	if not hud:
		return
	var t := ""
	if not state["bdone"]:
		if Net.solo:
			t = "اللغز 1/3: خذ المصباح فوق البنفسجي من الطاولة وانظر إلى السجادة الجدارية، ثم اسحب الكتب الخمسة في الأرشيف بالترتيب."
		else:
			t = "اللغز 1/3: من يحمل المصباح فوق البنفسجي يرى الترتيب على السجادة الجدارية، ومن في الأرشيف يسحب الكتب بحسب الرموز والألوان."
	elif not state["case"]:
		t = "اللغز 2/3: قِف على اللوحين الحجريين عند النافذتين في اللحظة نفسها لتنفتح علبة العرض."
	elif not state["cdoor"]:
		t = "اللغز 3/3: خذوا المفتاح النحاسي وافتحوا ساعة الجد في الأرشيف."
	elif not state["secret"]:
		t = "اضبطوا عقارب الساعة على الوقت المكتوب بالحبر الخفي (المصباح فوق البنفسجي)."
	elif not state["done"]:
		t = "الباب السري مفتوح. ادخلوا جميعاً."
	hud.set_objective(t)


## تلميح تدريجي من المشرف عندما يتأخر الفريق (على المضيف فقط)
func _give_hint() -> void:
	var text := ""
	if not state["bdone"]:
		text = "تلميح: مصباح الأشعة على حامله فوق طاولة القراءة. السجادة الحمراء على الجدار الغربي، والكتب الخمسة الملوّنة في رفّ الأرشيف قرب المدفأة."
	elif not state["case"]:
		text = "تلميح: لوحان حجريان على الأرض أمام النافذتين الشرقية والغربية. يلزم شخصان في الوقت نفسه."
	elif not state["cdoor"]:
		text = "تلميح: العلبة الزجاجية في وسط الأرشيف. المفتاح يفتح الباب الزجاجي لساعة الجد."
	elif not state["secret"]:
		text = "تلميح: الوقت مكتوب بالحبر الخفي على الجدار الشرقي قرب اللوحة. عجلة اليسار للساعات وعجلة اليمين للدقائق."
	elif not state["done"]:
		text = "تلميح: رفّ الكتب الذي انفتح بجانب الساعة يؤدي إلى ممر. يجب أن يدخل الجميع."
	if text != "":
		_put("hints", int(state["hints"]) + 1)
		_say.rpc(text)


func _exit_tree() -> void:
	if _play_time > 1.0 and not get_tree().root.has_meta("shots"):
		App.stat_add("play_time", _play_time)
		App.save_settings()


# ================================================================ كل إطار

func _process(delta: float) -> void:
	_play_time += delta
	if hud:
		hud.show_prompt(_prompt_for(_focus) if _focus != "" and not hud.is_blocking() else "")
	_follow_items(delta)
	_update_uv_reveal()
	_animate(delta)
	if multiplayer.is_server() and _spawned:
		_host_checks(delta)
	if _timer_running:
		_elapsed += delta
	var tx := _fmt_time(_elapsed)
	for l: Label3D in _timer_labels:
		l.text = tx


func _holder(who: String):
	if who.begins_with("p"):
		return players_node.get_node_or_null(who.substr(1))
	return null


func _follow_items(delta: float) -> void:
	if _uv_node:
		var u: String = state["uv"]
		var holder = _holder(u)
		if holder:
			_uv_node.global_transform = holder.hand.global_transform
		else:
			var target := Transform3D(Basis(Vector3.UP, 0.35), _uv_rest)
			_uv_node.global_transform = _uv_node.global_transform.interpolate_with(target, minf(1.0, delta * 12.0))
	if _key and _key.visible:
		var k: String = state["key"]
		var holder2 = _holder(k)
		if holder2:
			_key.global_transform = holder2.hand.global_transform.rotated_local(Vector3.UP, 1.1)
		elif not _case.is_empty():
			var kt := Transform3D(Basis(Vector3.UP, 0.6), _case["key_pos"] as Vector3)
			_key.global_transform = _key.global_transform.interpolate_with(kt, minf(1.0, delta * 12.0))


func _animate(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	# ظلمة مفاجئة: كل الشموع تخفت لحظة ثم تعود
	if _dim_t > 0.0:
		_dim_t -= delta
		_dim = lerpf(_dim, 0.08, minf(1.0, delta * 30.0))
	else:
		_dim = lerpf(_dim, 1.0, minf(1.0, delta * 3.0))
	for fl: Dictionary in _flickers:
		var l: Light3D = fl["light"]
		var ph: float = fl["ph"]
		var k := 0.86 + 0.09 * sin(t * 6.3 + ph) + 0.05 * sin(t * 13.7 + ph * 2.0)
		l.light_energy = float(fl["base"]) * k * _dim
		for f: MeshInstance3D in fl["flames"]:
			f.scale = Vector3(0.7, 1.7 * (0.9 + 0.2 * sin(t * 9.0 + ph + f.position.x * 30.0)), 0.7)
	for ff: MeshInstance3D in _fire_flames:
		var bs: Vector3 = ff.get_meta("bs")
		var bp: Vector3 = ff.get_meta("bp")
		var fph: float = ff.get_meta("ph")
		var wob := 0.85 + 0.25 * sin(t * 11.0 + fph) + 0.12 * sin(t * 23.0 + fph * 2.3)
		ff.scale = Vector3(bs.x * (1.1 - 0.15 * wob), bs.y * wob * _dim, bs.z)
		# تمايل أفقي وميل عضوي يشبه حركة اللهب الحقيقية، لا مجرد نبض عمودي
		var sway := sin(t * 2.6 + fph) * 0.024 + sin(t * 5.3 + fph * 1.6) * 0.01
		ff.position = Vector3(bp.x + sway, bp.y, bp.z)
		ff.rotation.z = sin(t * 3.1 + fph) * 0.16
	# عينا اللوحة تتبعان اللاعب
	if local_player and not _portrait.is_empty():
		var proot: Node3D = _portrait["root"]
		var d := proot.to_local(local_player.camera.global_position).normalized()
		var pl: Array = _portrait["pupils"]
		for i in pl.size():
			var p: MeshInstance3D = pl[i]
			var base: Vector3 = _pupil_base[i]
			p.position = base + Vector3(clampf(d.x, -1.0, 1.0) * 0.009, clampf(d.y - 0.1, -1.0, 1.0) * 0.006, 0.0)
	# البندول: تمايل خفيف دائم (ساعة قديمة شبه متوقفة) يتحوّل لتأرجح كامل وواقعي بعد فتح بابها
	if not _clock.is_empty():
		var pend: Node3D = _clock["pendulum"]
		var p_amp := 0.13 if state["cdoor"] else 0.022
		var p_spd := 2.6 if state["cdoor"] else 1.05
		pend.rotation.z = sin(t * p_spd) * p_amp
	# أصوات وأحداث مرعبة نادرة
	_creak_t -= delta
	if _creak_t <= 0.0:
		_creak_t = randf_range(16.0, 38.0)
		App.sfx("creak", -15.0)
	_scare_t -= delta
	if _scare_t <= 0.0:
		_scare_t = randf_range(20.0, 46.0)
		var ids := ["whisper", "far_thump", "far_clang", "whisper", "amb", "creak2"]
		var pick: String = ids[randi() % ids.size()]
		var side := -1.0 if randf() < 0.5 else 1.0
		App.sfx_at(pick, self, Vector3(side * randf_range(4.0, 6.5), 1.6, randf_range(-4.0, 4.0)),
			-9.0 if pick == "whisper" else -7.0)
	_blackout_t -= delta
	if _blackout_t <= 0.0:
		_blackout_t = randf_range(70.0, 130.0)
		_dim_t = 0.45
		App.sfx("far_thump", -6.0)


func _plate_occupied(area: Area3D) -> bool:
	for b in area.get_overlapping_bodies():
		if b.has_method("try_interact"):
			return true
	return false


func _host_checks(delta: float) -> void:
	# اللوحان الحجريان
	if state["bdone"] and not state["case"] and _plate_areas.size() == 2:
		var a := _plate_occupied(_plate_areas[0])
		var b := _plate_occupied(_plate_areas[1]) or Net.solo
		var bits := (1 if a else 0) | (2 if b else 0)
		if bits != int(state["plates"]):
			_put("plates", bits)
		if a and b:
			_plate_t += delta
			if _plate_t >= 1.2:
				_put("case", true)
		else:
			_plate_t = 0.0
	# الجميع داخل الممر السري
	if state["secret"] and not state["done"] and _exit_zone:
		var inside := _exit_zone.get_overlapping_bodies()
		var need := 0
		var have := 0
		for pl in players_node.get_children():
			need += 1
			if pl in inside:
				have += 1
		if need > 0 and have == need:
			_put("done", true)
	_hint_t += delta
	if _hint_t >= HINT_DELAY and not state["done"]:
		_hint_t = 0.0
		_give_hint()


# ================================================================ البناء

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.1, 0.09, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.62, 0.56)
	env.ambient_light_energy = 0.32
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.5
	env.fog_enabled = true
	env.fog_light_color = Color(0.12, 0.09, 0.075)
	env.fog_density = 0.02
	env.glow_enabled = App.quality > 0
	env.glow_intensity = 0.7
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.1
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.9
	env.adjustment_contrast = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	var attrs := CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = false
	we.camera_attributes = attrs
	add_child(we)


func _node3d(pos: Vector3, rot_deg := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees = rot_deg
	add_child(n)
	return n


func _build_room() -> void:
	var wp := P2.wallpaper()
	var wood := P2.dark_wood()
	var pl := P2.plaster()
	Build.box(self, Vector3(14.8, 0.2, 11.8), Vector3(0, -0.1, 0), P2.floor_wood())
	Build.box(self, Vector3(14.8, 0.2, 11.8), Vector3(0, H + 0.1, 0), pl)
	Build.box(self, Vector3(14.8, H, 0.3), Vector3(0, H / 2.0, 5.65), wp)
	Build.box(self, Vector3(10.8, H, 0.3), Vector3(-1.9, H / 2.0, -5.65), wp)
	Build.box(self, Vector3(2.4, H, 0.3), Vector3(6.1, H / 2.0, -5.65), wp)
	Build.box(self, Vector3(1.4, H - 2.55, 0.3), Vector3(4.2, 2.55 + (H - 2.55) / 2.0, -5.65), wp)
	_side_wall(-1.0)
	_side_wall(1.0)
	# كرانيش وعوارض السقف
	Build.box(self, Vector3(14.0, 0.14, 0.14), Vector3(0, H - 0.07, 5.43), wood, false)
	Build.box(self, Vector3(14.0, 0.14, 0.14), Vector3(0, H - 0.07, -5.43), wood, false)
	Build.box(self, Vector3(0.14, 0.14, 11.0), Vector3(-6.93, H - 0.07, 0), wood, false)
	Build.box(self, Vector3(0.14, 0.14, 11.0), Vector3(6.93, H - 0.07, 0), wood, false)
	for z in [-4.4, -2.2, 0.0, 2.2, 4.4]:
		Build.box(self, Vector3(14.0, 0.26, 0.28), Vector3(0, H - 0.13, z), wood, false)
	# سجاد
	var carpet := StandardMaterial3D.new()
	carpet.albedo_texture = Build.carpet_texture()
	carpet.roughness = 1.0
	Build.box(self, Vector3(3.6, 0.012, 5.6), Vector3(0, 0.006, 2.4), carpet, false)
	Build.box(self, Vector3(2.7, 0.012, 3.3), Vector3(0, 0.006, -3.4), carpet, false)
	# الشبكة الحديدية التي تقسم المكتبة (البوابة في المنتصف)
	Build.box(self, Vector3(14.0, 0.8, 0.34), Vector3(0, 3.4, GRILLE_Z), wood)
	for sx in [-1.0, 1.0]:
		Build.box(self, Vector3(0.34, H, 0.34), Vector3(sx * 6.83, H / 2.0, GRILLE_Z), P2.stone())
		P2.bar_set(self, 1.08 * sx if sx > 0.0 else -6.66, 6.66 if sx > 0.0 else -1.08, GRILLE_Z, 3.0)
		P2.grille_rails(self, 1.0 if sx > 0.0 else -6.66, 6.66 if sx > 0.0 else -1.0, GRILLE_Z, 3.0)
		P2.solid(self, Vector3(5.7, 3.0, 0.12), Vector3(sx * 3.83, 1.5, GRILLE_Z))
	_gate = P2.iron_gate(self, Vector3(0, 0, GRILLE_Z), 2.0, 3.0)
	Props.sign_plate(self, "قسم المخطوطات المحظورة", Vector3(0, 3.4, GRILLE_Z + 0.18), Vector2(2.6, 0.42),
		Color(0.3, 0.22, 0.08), Color(0.95, 0.8, 0.45), 100)
	Props.sign_plate(self, "الأرشيف", Vector3(0, 3.4, GRILLE_Z - 0.18), Vector2(1.6, 0.42),
		Color(0.3, 0.22, 0.08), Color(0.95, 0.8, 0.45), 100, "", Vector3(0, 180, 0))


## جدار جانبي (غرباً sx=-1، شرقاً sx=+1) بفتحتي نافذتين
func _side_wall(sx: float) -> void:
	var wp := P2.wallpaper()
	var wood := P2.dark_wood()
	var xc := sx * 7.15
	var segs := [[-5.8, -4.0], [-2.8, 0.4], [1.6, 5.8]]
	for sg in segs:
		var z0: float = sg[0]
		var z1: float = sg[1]
		Build.box(self, Vector3(0.3, H, z1 - z0), Vector3(xc, H / 2.0, (z0 + z1) / 2.0), wp)
		var a := maxf(z0, -5.5)
		var b := minf(z1, 5.5)
		Build.box(self, Vector3(0.06, 0.9, b - a), Vector3(sx * 6.97, 0.45, (a + b) / 2.0), wood, false)
		Build.box(self, Vector3(0.1, 0.05, b - a), Vector3(sx * 6.96, 0.92, (a + b) / 2.0), wood, false)
	for zc in [-3.4, 1.0]:
		Build.box(self, Vector3(0.3, 0.95, 1.2), Vector3(xc, 0.475, zc), wp)
		Build.box(self, Vector3(0.3, H - 3.25, 1.2), Vector3(xc, 3.25 + (H - 3.25) / 2.0, zc), wp)
		_window(sx, zc)


var _sky_tex: ImageTexture
var _moon_tex: ImageTexture


## سماء ليلية متدرّجة مع نجوم (بدل لون مسطح واحد)
func _make_sky_texture() -> ImageTexture:
	if _sky_tex:
		return _sky_tex
	var w := 96
	var h := 160
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var top := Color(0.015, 0.025, 0.07)
	var bot := Color(0.09, 0.13, 0.22)
	for y in h:
		var row := top.lerp(bot, float(y) / float(h))
		for x in w:
			img.set_pixel(x, y, row)
	var rng := RandomNumberGenerator.new()
	rng.seed = 918
	for i in 55:
		var sx2 := rng.randi_range(0, w - 1)
		var sy2 := rng.randi_range(0, int(h * 0.7))
		var b := rng.randf_range(0.5, 1.0)
		img.set_pixel(sx2, sy2, Color(b, b, minf(1.0, b * 0.95 + 0.05)))
	_sky_tex = ImageTexture.create_from_image(img)
	return _sky_tex


## قمر بسطح وفوهات محفورة خفيفة (بدل كرة بيضاء مسطحة اللون)
func _make_moon_texture() -> ImageTexture:
	if _moon_tex:
		return _moon_tex
	var s := 48
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var craters: Array = []
	for i in 8:
		craters.append(Vector2(rng.randf_range(s * 0.2, s * 0.8), rng.randf_range(s * 0.2, s * 0.8)))
	var c := Vector2(s, s) * 0.5
	for y in s:
		for x in s:
			var p := Vector2(x, y)
			var d := p.distance_to(c) / (s * 0.5)
			if d > 1.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var shade := 0.94 - 0.22 * d
			for cr in craters:
				var cd: float = p.distance_to(cr) / (s * 0.1)
				if cd < 1.0:
					shade -= (1.0 - cd) * 0.16
			shade = clampf(shade, 0.4, 1.0)
			img.set_pixel(x, y, Color(shade * 0.9, shade * 0.93, shade, 1.0))
	_moon_tex = ImageTexture.create_from_image(img)
	return _moon_tex


func _window(sx: float, zc: float) -> void:
	var wood := P2.dark_wood()
	var xin := sx * 7.04
	Build.box(self, Vector3(0.34, 0.06, 1.36), Vector3(sx * 6.9, 0.98, zc), wood, false)
	Build.box(self, Vector3(0.08, 2.3, 0.06), Vector3(sx * 7.12, 2.1, zc), wood, false)
	for y in [1.72, 2.5]:
		Build.box(self, Vector3(0.08, 0.05, 1.2), Vector3(sx * 7.12, y, zc), wood, false)
	for dz in [-0.6, 0.6]:
		Build.box(self, Vector3(0.12, 2.3, 0.07), Vector3(xin, 2.1, zc + dz), wood, false)
	Build.box(self, Vector3(0.12, 0.07, 1.27), Vector3(xin, 3.27, zc), wood, false)
	# سماء الليل خلف النافذة: تدرّج ونجوم حقيقية بدل لون مسطح واحد
	var sky := StandardMaterial3D.new()
	sky.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sky.albedo_texture = _make_sky_texture()
	var sky_quad := QuadMesh.new()
	sky_quad.size = Vector2(2.2, 3.4)
	var sky_mi := MeshInstance3D.new()
	sky_mi.mesh = sky_quad
	sky_mi.material_override = sky
	sky_mi.position = Vector3(sx * 7.7, 2.0, zc)
	sky_mi.rotation_degrees = Vector3(0, -90.0 * sx, 0)
	sky_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sky_mi)
	# قمر بسطح وفوهات بدل كرة بيضاء مصمتة
	var moon := StandardMaterial3D.new()
	moon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	moon.albedo_texture = _make_moon_texture()
	Build.sphere(self, 0.28, Vector3(sx * 7.6, 2.9, zc + 0.15), moon)
	# أفق مبانٍ/أشجار عارية بعيدة بين الزجاج والسماء (عمق واقعي بدل الفراغ)
	var sil := StandardMaterial3D.new()
	sil.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sil.albedo_color = Color(0.015, 0.02, 0.035)
	var rb := RandomNumberGenerator.new()
	rb.seed = 7 + int(sx * 3.0 + zc)
	for i in 6:
		var bw := rb.randf_range(0.22, 0.5)
		var bh := rb.randf_range(0.22, 0.68)
		Build.box(self, Vector3(0.03, bh, bw), Vector3(sx * 7.5, 1.02 + bh / 2.0, zc - 0.9 + float(i) * 0.36 + bw / 2.0),
			sil, false)
	# ضوء القمر عبر النافذة (ظلال القضبان على الأرض عند الجودة الأعلى)
	var l := SpotLight3D.new()
	l.light_color = Color(0.55, 0.68, 1.0)
	l.light_energy = 2.3
	l.spot_range = 9.5
	l.spot_angle = 52.0
	l.spot_angle_attenuation = 1.0
	l.light_specular = 0.3
	l.shadow_enabled = App.quality > (0 if zc > 0.0 else 1)
	add_child(l)
	l.look_at_from_position(Vector3(sx * 7.35, 2.5, zc), Vector3(sx * 3.2, 0.0, zc), Vector3.UP)
	# ستائر مخملية
	P2.curtain(self, Vector3(sx * 6.9, 0.0, zc - 0.82), 3.3, -sx * 90.0)
	P2.curtain(self, Vector3(sx * 6.9, 0.0, zc + 0.82), 3.3, -sx * 90.0)


func _build_secret() -> void:
	var st := P2.stone()
	Build.box(self, Vector3(1.4, 0.2, 3.6), Vector3(4.2, -0.1, -7.6), P2.floor_wood())
	Build.box(self, Vector3(1.4, 0.2, 3.6), Vector3(4.2, 2.7, -7.6), st)
	Build.box(self, Vector3(0.2, 2.6, 3.6), Vector3(3.4, 1.3, -7.6), st)
	Build.box(self, Vector3(0.2, 2.6, 3.6), Vector3(5.0, 1.3, -7.6), st)
	Build.box(self, Vector3(1.8, 2.6, 0.2), Vector3(4.2, 1.3, -9.5), st)
	_secret_pivot = _node3d(Vector3(4.9, 0.0, -5.62))
	P2.shelf_unit(_secret_pivot, Vector3(-0.7, 0, 0), 0.0, 1.4, 2.4, 0.26, 91, -1, 0.0, 0.0, false)
	Build.interact_body(_secret_pivot, "secret", Vector3(1.4, 2.45, 0.3), Vector3(-0.7, 1.22, 0.0))
	_secret_light = OmniLight3D.new()
	_secret_light.position = Vector3(4.2, 1.8, -8.0)
	_secret_light.light_color = Color(1.0, 0.28, 0.1)
	_secret_light.light_energy = 0.0
	_secret_light.omni_range = 5.0
	add_child(_secret_light)
	_exit_zone = _make_area(Vector3(4.2, 1.0, -7.4), Vector3(1.2, 2.0, 2.4))
	Build.label3d(self, "الغرفة 3", Vector3(4.2, 1.7, -9.38), 90, Color(0.9, 0.3, 0.2), Vector3.ZERO, false, 0.0024, App.font_sign)
	Build.label3d(self, "قريباً", Vector3(4.2, 1.35, -9.38), 50, Color(0.75, 0.55, 0.45), Vector3.ZERO, false, 0.0022, App.font_hand)


func _make_area(pos: Vector3, size: Vector3) -> Area3D:
	var a := Area3D.new()
	a.position = pos
	a.collision_layer = 0
	a.collision_mask = 4
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	a.add_child(cs)
	add_child(a)
	return a


func _build_shelves() -> void:
	var xs := [-2.05, -3.95, -5.85]
	for i in xs.size():
		var x: float = xs[i]
		P2.shelf_unit(self, Vector3(x, 0, 5.29), 180.0, 1.9, 3.1, 0.42, 10 + i)
		P2.shelf_unit(self, Vector3(-x, 0, 5.29), 180.0, 1.9, 3.1, 0.42, 20 + i)
	P2.shelf_unit(self, Vector3(-5.85, 0, -5.29), 0.0, 1.9, 3.1, 0.42, 31)
	var b := P2.shelf_unit(self, Vector3(-3.95, 0, -5.29), 0.0, 1.9, 3.1, 0.42, 32, 2, 0.0, 0.56)
	_book_base = Vector3(-3.95, float((b["ys"] as Array)[2]), -5.29)
	P2.shelf_unit(self, Vector3(1.5, 0, -5.29), 0.0, 1.9, 3.1, 0.42, 33)
	P2.shelf_unit(self, Vector3(2.95, 0, -5.29), 0.0, 1.0, 3.1, 0.42, 34)
	P2.shelf_unit(self, Vector3(5.95, 0, -5.29), 0.0, 2.1, 3.1, 0.42, 35)


func _uv_glow(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _scrawl(text: String, pos: Vector3, rot_deg: Vector3, size := 90, a := 0.85) -> void:
	Build.label3d(self, text, pos, size, Color(0.5, 0.03, 0.03, a), rot_deg, true, 0.0016, App.font_hand_ink)


## كتابة بالحبر الخفي (تظهر لحامل المصباح فقط)
func _uv_text(text: String, pos: Vector3, rot_deg: Vector3, size := 90) -> void:
	var l := Build.label3d(_uv_extra, text, pos, size, UV_INK, rot_deg, false, 0.0016, App.font_hand_ink)
	l.outline_size = 0
	l.visible = false
	_uv_text_nodes.append(l)


func _build_furniture() -> void:
	var wood := P2.dark_wood()
	# --- طاولة القراءة وما عليها
	var tbl := P2.reading_table(self, Vector3(0, 0, 2.4), 2.8, 1.1)
	var top: float = tbl["top"] + 0.004
	P2.wood_chair(self, Vector3(-0.7, 0, 3.25), 180.0)
	P2.wood_chair(self, Vector3(0.7, 0, 3.25), 180.0)
	P2.wood_chair(self, Vector3(0.2, 0, 1.55), 0.0)
	var head := P2.banker_lamp(self, Vector3(-1.0, top, 2.2))
	var lamp := SpotLight3D.new()
	lamp.position = head
	lamp.rotation_degrees = Vector3(-90, 0, 0)
	lamp.light_color = Color(1.0, 0.82, 0.55)
	lamp.light_energy = 2.4
	lamp.spot_range = 3.2
	lamp.spot_angle = 58.0
	lamp.spot_angle_attenuation = 1.5
	lamp.light_specular = 0.3
	lamp.shadow_enabled = App.quality > 0
	add_child(lamp)
	# سجلّ أمين المكتبة (كتاب جلدي)
	var dos := _node3d(Vector3(-0.35, top, 2.3), Vector3(0, 15, 0))
	Build.box(dos, Vector3(0.27, 0.04, 0.35), Vector3(0, 0.02, 0), P2.velvet(Color(0.3, 0.05, 0.05)), false)
	Build.box(dos, Vector3(0.25, 0.03, 0.33), Vector3(0.0, 0.021, 0.0), Build.mat("paper"), false)
	Build.box(dos, Vector3(0.26, 0.012, 0.34), Vector3(0, 0.046, 0), P2.velvet(Color(0.34, 0.06, 0.06)), false)
	Build.label3d(dos, "سجلّ", Vector3(0, 0.053, 0), 54, Color(0.9, 0.72, 0.35), Vector3(-90, 0, 0), true, 0.0013, App.font_sign)
	Build.interact_body(self, "dossier", Vector3(0.36, 0.14, 0.44), Vector3(-0.35, top + 0.05, 2.3))
	# حامل المصباح فوق البنفسجي
	var stand := Vector3(0.8, top, 2.4)
	Build.box(self, Vector3(0.2, 0.03, 0.12), stand + Vector3(0, 0.015, 0), wood, false, Vector3(0, 20, 0))
	Build.interact_body(self, "uvstand", Vector3(0.3, 0.12, 0.22), stand + Vector3(0, 0.05, 0)).collision_layer = 2
	_uv = P2.uv_lamp()
	_uv_node = _uv["node"]
	_uv_light = _uv["light"]
	add_child(_uv_node)
	_uv_rest = stand + Vector3(0, 0.055, 0)
	_uv_node.global_transform = Transform3D(Basis(Vector3.UP, 0.35), _uv_rest)
	_uv_body = Build.interact_body(_uv_node, "uv", Vector3(0.12, 0.1, 0.34), Vector3(0, 0, -0.1))
	_uv_body.collision_layer = 2
	# شمعدان وأوراق مبعثرة
	var cd := P2.candelabra(self, Vector3(1.15, top, 2.0), 3)
	_flickers.append({"light": cd["light"], "base": 0.9, "ph": 1.3, "flames": cd["flames"]})
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for k in 7:
		Build.box(self, Vector3(0.21, 0.002, 0.297), Vector3(rng.randf_range(-0.9, 0.5), top + 0.001 + float(k) * 0.0015, rng.randf_range(1.95, 2.8)),
			Build.mat("paper"), false, Vector3(0, rng.randf_range(0, 180), 0))
	Build.model(self, "teaset", Vector3(0.1, top, 2.65), 0.0, Vector3(0.3, 0.14, 0.3))
	Build.model(self, "magnifier", Vector3(-0.05, top, 2.0), 40.0, Vector3(0.14, 0.04, 0.2))
	Build.model(self, "encyclopedia", Vector3(-0.8, top, 2.7), 10.0, Vector3(0.3, 0.25, 0.2))
	# ثريّا فوق الطاولة
	var ch := P2.chandelier(self, Vector3(0, 3.0, 2.4), H)
	_flickers.append({"light": ch["light"], "base": 0.8, "ph": 0.4, "flames": ch["flames"]})
	var ch2 := P2.chandelier(self, Vector3(0, 3.0, -3.4), H)
	_flickers.append({"light": ch2["light"], "base": 0.7, "ph": 2.2, "flames": ch2["flames"]})
	# --- الباب المغلق (مكان الدخول) والمؤقت فوقه
	P2.big_door(self, Vector3(0, 0, 5.5), 180.0, 1.7, 2.7)
	Build.interact_body(self, "door_in", Vector3(1.9, 2.7, 0.3), Vector3(0, 1.35, 5.4))
	_scrawl("لا مخرج", Vector3(0, 1.75, 5.41), Vector3(0, 180, 0), 100, 0.8)
	var tl := Build.label3d(self, "00:00", Vector3(0, 3.28, 5.485), 90, Color(0.95, 0.8, 0.45), Vector3(0, 180, 0), false, 0.0018, App.font_sign)
	_timer_labels.append(tl)
	# --- الأرشيف: علبة العرض وأثاث ولوحة ومدفأة وساعة
	_case = P2.display_case(self, Vector3(0, 0, -3.6))
	var fp := P2.fireplace(self, Vector3(-1.9, 0, -5.5), H)
	_fire_flames = fp["fire"]
	var fl := OmniLight3D.new()
	fl.position = Vector3(-1.9, 0.55, -4.9)
	fl.light_color = Color(1.0, 0.38, 0.12)
	fl.light_energy = 2.3
	fl.omni_range = 6.0
	fl.omni_attenuation = 1.2
	add_child(fl)
	_flickers.append({"light": fl, "base": 2.3, "ph": 4.1, "flames": []})
	var mc := P2.candelabra(self, Vector3(-1.5, 1.88, -5.18), 3)
	_flickers.append({"light": mc["light"], "base": 0.6, "ph": 3.0, "flames": mc["flames"]})
	Build.model(self, "oillamp", Vector3(-2.4, 1.88, -5.18), 0.0, Vector3(0.16, 0.3, 0.16))
	_portrait = P2.portrait(self, Vector3(-1.9, 2.8, -5.14), 0.0, 0.9)
	for p: MeshInstance3D in _portrait["pupils"]:
		_pupil_base.append(p.position)
	_clock = P2.grandfather_clock(self, Vector3(-0.3, 0, -5.5), 0.0)
	var cl := OmniLight3D.new()
	cl.position = Vector3(-0.3, 2.5, -4.5)
	cl.light_color = Color(1.0, 0.8, 0.55)
	cl.light_energy = 0.5
	cl.omni_range = 3.6
	add_child(cl)
	# مفتاح نحاسي داخل العلبة
	_key = P2.brass_key()
	add_child(_key)
	_key.global_transform = Transform3D(Basis(Vector3.UP, 0.6), _case["key_pos"] as Vector3)
	_key_body = Build.interact_body(_key, "key", Vector3(0.24, 0.12, 0.14), Vector3.ZERO)
	_key_body.collision_layer = 2
	# كراسٍ ومقتنيات
	if Build.model(self, "armchair", Vector3(-6.0, 0, -3.4), 90.0, Vector3(0.9, 0.95, 0.9), true) == null:
		P2.armchair(self, Vector3(-6.0, 0, -3.4), 90.0)
	if Build.model(self, "armchair", Vector3(6.0, 0, -3.4), -90.0, Vector3(0.9, 0.95, 0.9), true) == null:
		P2.armchair(self, Vector3(6.0, 0, -3.4), -90.0)
	Build.model(self, "trunk", Vector3(-6.3, 0, -0.5), 90.0, Vector3(0.6, 0.5, 0.9), true)
	Build.box(self, Vector3(0.4, 0.9, 0.4), Vector3(6.4, 0.45, 4.5), P2.stone(), true)
	Build.model(self, "bust", Vector3(6.4, 0.9, 4.5), 200.0, Vector3(0.38, 0.5, 0.34))
	# أوراق وكتب ساقطة على الأرض
	for k in 9:
		Build.box(self, Vector3(0.21, 0.002, 0.297), Vector3(rng.randf_range(-3.0, 3.0), 0.016 + float(k) * 0.001, rng.randf_range(0.0, 5.0)),
			Build.mat("paper"), false, Vector3(0, rng.randf_range(0, 180), 0))
	Build.box(self, Vector3(0.18, 0.04, 0.26), Vector3(-2.3, 0.02, 0.6), P2.velvet(Color(0.25, 0.1, 0.08)), false, Vector3(0, 35, 0))
	Build.box(self, Vector3(0.18, 0.04, 0.26), Vector3(-2.15, 0.06, 0.55), P2.velvet(Color(0.1, 0.2, 0.15)), false, Vector3(0, 8, 0))


func _build_puzzles() -> void:
	var gold := P2.brass()
	# --- الكتب الخمسة التفاعلية في الأرشيف
	var brng := RandomNumberGenerator.new()
	brng.seed = 42
	for i in 5:
		var bn := Node3D.new()
		var rest := _book_base + Vector3(-0.24 + float(i) * 0.12, 0.0, 0.0)
		bn.position = rest
		add_child(bn)
		var col: Color = BOOK_COLORS[i]
		var bh := 0.355 + brng.randf_range(-0.012, 0.014)
		var bm := StandardMaterial3D.new()
		# جلد قديم: لون مُعتّق مختلف قليلاً لكل كتاب، بلا لمعان بلاستيكي موحّد
		bm.albedo_color = col.darkened(0.42 + brng.randf_range(-0.05, 0.05)).lerp(Color(0.1, 0.08, 0.06), 0.25)
		bm.roughness = 0.72 + brng.randf_range(-0.08, 0.08)
		bm.metallic = 0.0
		Build.box(bn, Vector3(0.085, bh, 0.26), Vector3(0, bh / 2.0, 0.02), bm, false)
		# شرائط ذهبية علوية وسفلية، وضلوع جلدية بارزة بينها (تجليد قديم حقيقي)
		Build.box(bn, Vector3(0.088, 0.016, 0.002), Vector3(0, bh - 0.03, 0.152), gold, false)
		Build.box(bn, Vector3(0.088, 0.016, 0.002), Vector3(0, 0.04, 0.152), gold, false)
		var rib_m := bm.duplicate() as StandardMaterial3D
		rib_m.albedo_color = bm.albedo_color.lightened(0.08)
		for rk in 3:
			var ry := 0.1 + bh * 0.22 * float(rk)
			Build.box(bn, Vector3(0.09, 0.014, 0.264), Vector3(0, ry, 0.0), rib_m, false)
		# لوحة عنوان داكنة غائرة خلف الرمز الذهبي المذهّب (عمق حقيقي لا رمز طافٍ)
		Build.box(bn, Vector3(0.082, 0.07, 0.004), Vector3(0, bh * 0.52, 0.149), Build.mat("metal_dark"), false)
		var sym := MeshInstance3D.new()
		sym.mesh = Build.poly_mesh(Build.symbol_points(int(BOOK_SYMBOLS[i])), 0.022)
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.88, 0.72, 0.38)
		sm.metallic = 0.75
		sm.roughness = 0.32
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sym.material_override = sm
		sym.position = Vector3(0, bh * 0.52, 0.1535)
		bn.add_child(sym)
		Build.interact_body(bn, "book_%d" % i, Vector3(0.1, 0.38, 0.3), Vector3(0, 0.19, 0.03)).collision_layer = 2
		_books.append(bn)
		_book_rest.append(rest)
		_book_out.append(false)
	# --- السجادة الجدارية (الغربية) واللوحة البحرية (الشرقية)
	var tp := P2.tapestry(self, Vector3(-6.97, 1.75, 3.3), 90.0)
	_tap_slots = tp["slots"]
	_mural_root = Node3D.new()
	(tp["root"] as Node3D).add_child(_mural_root)
	_mural_root.visible = false
	_uv_groups.append(_mural_root)
	for fx: float in [-5.7, 5.7]:
		var fill := OmniLight3D.new()
		fill.position = Vector3(fx, 2.3, 3.3)
		fill.light_color = Color(1.0, 0.78, 0.55)
		fill.light_energy = 0.4
		fill.omni_range = 3.4
		fill.shadow_enabled = false
		add_child(fill)
	var sea := _node3d(Vector3(6.97, 1.75, 3.3), Vector3(0, -90, 0))
	var canvas := StandardMaterial3D.new()
	canvas.albedo_color = Color(0.05, 0.08, 0.12)
	canvas.roughness = 0.5
	Build.box(sea, Vector3(1.5, 1.05, 0.02), Vector3(0, 0, 0.01), canvas, false)
	var fr := Color(0.6, 0.45, 0.18)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = fr
	fm.metallic = 0.6
	fm.roughness = 0.4
	Build.box(sea, Vector3(1.64, 0.07, 0.06), Vector3(0, 0.56, 0.03), fm, false)
	Build.box(sea, Vector3(1.64, 0.07, 0.06), Vector3(0, -0.56, 0.03), fm, false)
	Build.box(sea, Vector3(0.07, 1.05, 0.06), Vector3(0.785, 0, 0.03), fm, false)
	Build.box(sea, Vector3(0.07, 1.05, 0.06), Vector3(-0.785, 0, 0.03), fm, false)
	# سفينة بسيطة على اللوحة
	var hull := StandardMaterial3D.new()
	hull.albedo_color = Color(0.12, 0.08, 0.05)
	var sail := StandardMaterial3D.new()
	sail.albedo_color = Color(0.55, 0.5, 0.42)
	Build.box(sea, Vector3(0.4, 0.07, 0.004), Vector3(-0.1, -0.15, 0.022), hull, false)
	Build.box(sea, Vector3(0.012, 0.4, 0.004), Vector3(-0.1, 0.07, 0.023), hull, false)
	Build.box(sea, Vector3(0.22, 0.26, 0.003), Vector3(-0.04, 0.1, 0.021), sail, false)
	_clue_root = Node3D.new()
	sea.add_child(_clue_root)
	_clue_root.visible = false
	_uv_groups.append(_clue_root)
	# كتابات خفية مخيفة في أرجاء المكتبة — كل واحدة تُكشف وحدها عند تصويب الشعاع عليها تحديداً
	_uv_extra = Node3D.new()
	add_child(_uv_extra)
	_uv_text("لا تثقوا بالمشرف", Vector3(-6.98, 1.5, -0.5), Vector3(0, 90, 0), 90)
	_uv_text("هو يراكم الآن", Vector3(-6.98, 1.6, -2.2), Vector3(0, 90, 0), 80)
	_uv_text("ساعدونا", Vector3(6.98, 1.5, -0.5), Vector3(0, -90, 0), 100)
	_uv_text("لا تنظروا خلفكم", Vector3(6.98, 1.6, -2.2), Vector3(0, -90, 0), 80)
	_uv_text("كنا مثلكم", Vector3(0.0, 2.7, 5.4), Vector3(0, 180, 0), 90)
	# --- اللوحان الحجريان
	var plate_pos := [Vector3(-5.6, 0, 1.0), Vector3(5.6, 0, 1.0)]
	for i in 2:
		var pp: Vector3 = plate_pos[i]
		var pd := P2.stone_plate(self, pp, 2 + i)
		_plates.append({"ring": pd["ring"], "halo": pd["halo_mat"], "pos": pp + Vector3(0, 0.1, 0)})
		_plate_areas.append(_make_area(pp + Vector3(0, 0.8, 0), Vector3(0.9, 1.6, 0.9)))
	if Net.solo:
		# في اللعب الفردي: اللوح الشرقي مثقّل بكومة كتب ضخمة
		for k in 3:
			Build.box(self, Vector3(0.5 - float(k) * 0.06, 0.1, 0.38), Vector3(5.6, 0.085 + float(k) * 0.1, 1.0),
				P2.velvet(Color(0.25 + float(k) * 0.05, 0.08, 0.08)), false, Vector3(0, float(k) * 17.0, 0))
	_refresh_mural()
	_refresh_clue()


func _refresh_mural() -> void:
	if _mural_root == null:
		return
	for c in _mural_root.get_children():
		c.queue_free()
	var code: Array = state["bcode"]
	for j in code.size():
		var idx := int(code[j])
		var slot: Vector3 = _tap_slots[j]
		var mi := MeshInstance3D.new()
		mi.mesh = Build.poly_mesh(Build.symbol_points(idx), 0.11)
		mi.material_override = _uv_glow(BOOK_COLORS[idx])
		mi.position = slot + Vector3(0, 0, 0.004)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mural_root.add_child(mi)
		Build.label3d(_mural_root, str(j + 1), slot + Vector3(0, -0.29, 0.004), 70, UV_INK, Vector3.ZERO, false, 0.002, App.font_hand_ink)


func _refresh_clue() -> void:
	if _clue_root == null:
		return
	for c in _clue_root.get_children():
		c.queue_free()
	var tc: Array = state["tcode"]
	var txt := "%02d:%02d" % [int(tc[0]), int(tc[1]) * 5]
	Build.label3d(_clue_root, "وقفت الساعة عند", Vector3(0, 0.33, 0.03), 50, UV_INK, Vector3.ZERO, false, 0.0017, App.font_hand_ink)
	Build.label3d(_clue_root, txt, Vector3(0, -0.12, 0.03), 120, UV_INK, Vector3.ZERO, false, 0.002, App.font_bold)


func _build_atmosphere() -> void:
	var p := CPUParticles3D.new()
	p.amount = 140 if App.quality > 0 else 40
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.position = Vector3(0, 1.8, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(6.6, 1.7, 5.2)
	p.direction = Vector3(0.2, 0.1, 0.1)
	p.spread = 180.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.01
	p.initial_velocity_max = 0.05
	var q := QuadMesh.new()
	q.size = Vector2(0.01, 0.01)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.92, 0.8, 0.22)
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	# بقع قدم وظلال أركان
	Build.stain(self, Vector3(-3.6, 0.008, -3.6), Vector2(2.2, 1.6), Vector3(-90, 0, 0), Color(0.0, 0.0, 0.0, 0.35))
	Build.stain(self, Vector3(3.8, 0.008, 3.4), Vector2(2.0, 1.4), Vector3(-90, 0, 20), Color(0.0, 0.0, 0.0, 0.3))
	Build.stain(self, Vector3(-5.0, 0.008, 4.4), Vector2(2.0, 1.2), Vector3(-90, 0, 0), Color(0.1, 0.02, 0.02, 0.28))
