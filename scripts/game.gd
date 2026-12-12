extends Node3D
## الغرفة الأولى: «غرفة الملاحظة». منطق الألغاز يعمل على المضيف ويُزامن مع الجميع.
##
## تسلسل الألغاز (تعاون إجباري):
##  1) الغرفة مقسومة بحاجز زجاجي. الفيوز في الجهة (أ) ولوحة الكهرباء في الجهة (ب)
##     ← يُمرَّر الفيوز عبر فتحة التمرير في الزجاج.
##  2) بعد عودة الكهرباء: ورقة الرموز في الجهة (أ) ولوحة المفاتيح في الجهة (ب)
##     ← يجب أن يصف أحدهم الرموز للآخر بالكلام.
##  3) الحاجز يُفتح، ثم رافعتان في طرفي الغرفة يجب سحبهما في نفس اللحظة.

const Build := preload("res://scripts/build.gd")
const PlayerScript := preload("res://scripts/player.gd")
const HudScript := preload("res://scripts/hud.gd")
const Props := preload("res://scripts/props.gd")

const CLOCK_START := 11220.0 # 03:07

const HINT_DELAY := 110.0 # ثوانٍ بلا تقدّم قبل أن يلمّح المشرف
const LEVER_WINDOW := 1.2
const LEVER_WINDOW_SOLO := 10.0

var hud
var local_player
var players_node: Node3D
var spawner: MultiplayerSpawner

var state := {
	"fuse": "shelf", "power": false, "code": [], "entered": 0, "glass": false,
	"lever_a": false, "lever_b": false, "exit": false, "done": false, "go2": false, "hints": 0,
}

# المضيف فقط
var _loaded := {}
var _spawned := false
var _entered: Array = []
var _lever_t := {"a": -100.0, "b": -100.0}

# عناصر مرئية
var _focus := ""
var _fuse: Node3D
var _fuse_body: StaticBody3D
var _fuse_spots := {}
var _ceiling: Array = [] # [{light, mat, delay}]
var _desk_lamp: SpotLight3D
var _desk_bulb: StandardMaterial3D
var _hum: AudioStreamPlayer3D
var _key_sym_mat: StandardMaterial3D
var _key_sym_mats: Array = []
var _key_rest := {}
var _key_tw := {}
var _key_lock := 0.0
var _door2_pivot: Node3D
var _door2_wheel: Node3D
var _door2_lamps: Array = []
var _door2_light: OmniLight3D
var _airlock: Area3D
var _go_t := 0.0
var _leds: Array = []
var _glass_door: Node3D
var _levers := {}
var _exit_pivot: Node3D
var _exit_sign_mat: StandardMaterial3D
var _wrong_t := 0.0
var _paper_root: Node3D
var _timer_label: Array = []
var _timer_running := false
var _elapsed := 0.0
var _status_mat: StandardMaterial3D
var _status_label: Label3D
var _exit_light: OmniLight3D
var _lift: MeshInstance3D
var _flicker_light: OmniLight3D
var _creak_t := 14.0
var _key_nodes := {}
var _desk_a := {}
var _desk_b := {}
var _fb := {}
var _fans: Array = []
var _cams: Array = []
var _clock := {}
var _clock_t := 0.0
var _sec_ticks := int(CLOCK_START)
var _lever_lamps := {}
var _speaker_led: StandardMaterial3D
var _names := {}
var _hint_t := 0.0
var _drip_t := 6.0
var _scare_t := 30.0


var _play_time := 0.0


func _ready() -> void:
	App.apply_quality(get_viewport())
	if not get_tree().root.has_meta("shots"):
		App.stat_add("games")
	_build_environment()
	_build_room()
	_build_partition()
	_build_decor()
	_build_puzzles()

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
	hud.closed.connect(_drop_paper)
	_update_objective()
	if not get_tree().root.has_meta("shots"):
		_fade_in()

	multiplayer.peer_disconnected.connect(_on_peer_left)

	if multiplayer.is_server():
		var pool := [0, 1, 2, 3, 4, 5]
		pool.shuffle()
		state["code"] = pool.slice(0, 4)
		if Net.solo:
			state["glass"] = true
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
	var spots_a := [Vector3(-3.0, 0, 0.8), Vector3(-4.6, 0, -0.6)]
	var spots_b := [Vector3(3.0, 0, 0.8), Vector3(4.6, 0, -0.6)]
	for i in ids.size():
		var id: int = ids[i]
		var side_a := i % 2 == 0
		var list: Array = spots_a if side_a else spots_b
		var pos: Vector3 = list[(i / 2) % list.size()]
		spawner.spawn({
			"id": id, "name": Net.players[id]["name"], "char": Net.players[id]["char"],
			"pos": pos, "yaw": -PI / 2.0 if side_a else PI / 2.0,
		})
	get_tree().create_timer(2.5).timeout.connect(func() -> void:
		_say.rpc("أهلاً بكم في SHARED MIND. الحاجز الزجاجي يفصل بينكم... لكن عقولكم يجب أن تعمل كعقل واحد. تحدّثوا مع بعضكم."))


## ظهور تدريجي من العتمة عند بدء اللعبة
func _fade_in() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(black)
	var t := create_tween()
	t.tween_interval(0.35)
	t.tween_property(black, "color:a", 0.0, 2.2)
	t.tween_callback(layer.queue_free)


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
					else "للحركة: \u2066WASD\u2069\nللنظر: الفأرة\nللتفاعل: \u2066E\u2069 أو النقر", 9.0))
	return p


func _on_peer_left(id: int) -> void:
	if not multiplayer.is_server():
		return
	var n := players_node.get_node_or_null(str(id))
	if n:
		n.queue_free()
	if state["fuse"] == "p%d" % id:
		_put("fuse", "shelf")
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
	if _speaker_led:
		_speaker_led.emission_energy_multiplier = 4.0
		create_tween().tween_property(_speaker_led, "emission_energy_multiplier", 0.0, 3.5).set_delay(1.2)


@rpc("authority", "call_local", "reliable")
func _event(what: String) -> void:
	match what:
		"wrong":
			_wrong_t = 0.8
			App.sfx("wrong")
		"key":
			App.sfx("key")
		"lever_fail":
			App.sfx("wrong", -6.0)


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


func _lift_paper(tint := Color(0.86, 0.84, 0.76)) -> void:
	if not local_player or is_instance_valid(_lift):
		return
	_lift = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.21, 0.297, 0.004)
	_lift.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = 0.9
	_lift.material_override = m
	local_player.camera.add_child(_lift)
	_lift.position = Vector3(0.25, -0.45, -0.7)
	_lift.rotation_degrees = Vector3(-70, 20, 15)
	var t := create_tween().set_parallel(true)
	t.tween_property(_lift, "position", Vector3(0, 0.02, -0.42), 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(_lift, "rotation_degrees", Vector3(0, 0, 0), 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _drop_paper() -> void:
	if not is_instance_valid(_lift):
		return
	var l := _lift
	_lift = null
	var t := create_tween().set_parallel(true)
	t.tween_property(l, "position", Vector3(0.25, -0.5, -0.7), 0.3)
	t.tween_property(l, "rotation_degrees", Vector3(-70, 20, 15), 0.3)
	t.chain().tween_callback(l.queue_free)


func _press_anim(iid: String) -> void:
	var n: Node3D = _key_nodes.get(iid)
	if n == null:
		return
	var rest: float = _key_rest.get(iid, n.position.z)
	var old = _key_tw.get(iid)
	if old != null and old.is_valid():
		old.kill()
	var t := create_tween()
	_key_tw[iid] = t
	t.tween_property(n, "position:z", rest - 0.014, 0.05)
	t.tween_property(n, "position:z", rest, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _flash_key(iid: String) -> void:
	var idx := int(iid.substr(4))
	if idx < 0 or idx >= _key_sym_mats.size():
		return
	var m: StandardMaterial3D = _key_sym_mats[idx]
	m.emission_energy_multiplier = 5.0
	var base := 1.6 if state["power"] else 0.15
	create_tween().tween_property(m, "emission_energy_multiplier", base, 0.4)


func _key_sound(iid: String, ok := true) -> void:
	var n: Node3D = _key_nodes.get(iid)
	var pos := n.global_position if n else Vector3(3.6, 1.38, -3.9)
	var id := "denied"
	if ok:
		id = "key%d" % int(iid.substr(4))
	App.sfx_at(id, self, pos, 3.0)


func interact_pressed() -> void:
	if _focus == "" or (hud and hud.is_blocking()):
		return
	if _focus in ["note", "clipboard", "scratch"]:
		_lift_paper()
	if _focus.begins_with("key_"):
		# استجابة فورية عند اللاعب نفسه (حركة + صوت) دون انتظار المضيف
		_press_anim(_focus)
		_key_sound(_focus, state["power"] and not state["glass"])
	match _focus:
		"note":
			hud.show_note_symbols(state["code"],
				"ورقة ملاحظات على المكتب:\n«رمز لوحة الحاجز — اضغطوا الرموز بحسب الأرقام الموضوعة تحت كل رمز (1 ثم 2 ثم 3 ثم 4)»")
		"clipboard":
			hud.show_text("دليل غرفة الألغاز", _clipboard_text())
		"scratch":
			hud.show_text("لوحة تلميحات", "• ما تراه أنت قد لا يراه زميلك.\n• صِف الأشياء بدقة: الشكل، العدد، الترتيب.\n• فتحة التمرير في الزجاج تنقل الأغراض بين الجهتين.")
		_:
			_request.rpc_id(1, _focus)


func _clipboard_text() -> String:
	var names := PackedStringArray()
	for id in Net.players:
		var c: Dictionary = App.CHARACTERS[int(Net.players[id]["char"])]
		names.append("• %s — %s" % [c["name"], c["desc"]])
	return "الفريق:\n%s\n\nالغرفة 1: المختبر\n1) أعيدوا الكهرباء إلى لوحة الرموز.\n2) افتحوا الحاجز الزجاجي بالرمز الصحيح.\n3) افتحوا باب الخروج.\n\nكل لغز يحتاج الجهتين معاً. حظاً موفقاً!" % "\n".join(names)


func _prompt_for(iid: String) -> String:
	var me := "p%d" % multiplayer.get_unique_id()
	var holding: bool = state["fuse"] == me
	match iid:
		"fuse":
			return "التقط الفيوز"
		"hatch":
			if holding:
				return "ضع الفيوز في فتحة التمرير"
			if state["fuse"] == "hatch":
				return "خذ الفيوز من فتحة التمرير"
			return "فتحة تمرير في الزجاج"
		"fusebox":
			if state["power"]:
				return "لوحة الكهرباء تعمل"
			return "ركّب الفيوز" if holding else "لوحة الكهرباء: مكان الفيوز فارغ"
		"note":
			return "اقرأ الورقة"
		"clipboard":
			return "اقرأ الملف"
		"scratch":
			return "اقرأ التلميحات"
		"glassdoor":
			return "باب زجاجي مقفل إلكترونياً" if not state["glass"] else ""
		"exit":
			return "باب حديدي مقفل بإحكام" if not state["exit"] else ""
		"door2":
			return "باب ثقيل مقفل" if not state["done"] else ""
		"lever_a", "lever_b":
			if state["exit"]:
				return ""
			if not state["power"]:
				return "الرافعة لا تتحرك (لا توجد كهرباء)"
			return "اسحب الرافعة"
	if iid.begins_with("key_"):
		if not state["power"]:
			return "اللوحة مطفأة"
		if state["glass"]:
			return "تم فتح الباب"
		return "اضغط الزر"
	return ""


@rpc("any_peer", "call_local", "reliable")
func _request(iid: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	var me := "p%d" % sender
	var fuse: String = state["fuse"]

	match iid:
		"fuse":
			if fuse == "shelf" or fuse == "hatch":
				_put("fuse", me)
		"hatch":
			if fuse == me:
				_put("fuse", "hatch")
			elif fuse == "hatch":
				_put("fuse", me)
		"fusebox":
			if fuse == me and not state["power"]:
				_put("fuse", "box")
				_put("power", true)
				get_tree().create_timer(3.0).timeout.connect(func() -> void:
					_say.rpc("رائع! لوحة الرموز تعمل الآن. الورقة على المكتب في الجهة (أ)، وأزرار الرموز في الجهة (ب)."))
		"lever_a", "lever_b":
			_pull_lever(iid.substr(6))
	if iid.begins_with("key_"):
		_key_request(iid, sender)


func _key_request(iid: String, sender: int) -> void:
	if not state["power"] or state["glass"]:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now < _key_lock:
		return # أثناء وميض الخطأ تُتجاهل الضغطات
	_entered.append(int(iid.substr(4)))
	_key_fx.rpc(iid, sender)
	_put("entered", _entered.size())
	if _entered.size() >= (state["code"] as Array).size():
		if _entered == state["code"]:
			_put("glass", true)
			get_tree().create_timer(2.0).timeout.connect(func() -> void:
				_say.rpc("أحسنتم! الحاجز مفتوح. اللغز الأخير: رافعتان في طرفي الغرفة — اسحبوهما معاً. عدّوا: ثلاثة، اثنان، واحد!"))
		else:
			_event.rpc("wrong")
			_key_lock = now + 0.9
			_put("entered", 0)
		_entered.clear()


## تأثير ضغطة زر عند باقي اللاعبين (اللاعب الضاغط أدّاه محلياً فور الضغط)
@rpc("authority", "call_local", "reliable")
func _key_fx(iid: String, presser: int) -> void:
	_flash_key(iid)
	if presser == multiplayer.get_unique_id():
		return
	_press_anim(iid)
	_key_sound(iid, true)


func _pull_lever(side: String) -> void:
	if not state["power"] or state["exit"] or state["lever_" + side]:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var window := LEVER_WINDOW_SOLO if Net.solo else LEVER_WINDOW
	_lever_t[side] = now
	var stamp := now
	_put("lever_" + side, true)
	var other := "b" if side == "a" else "a"
	if state["lever_" + other] and now - float(_lever_t[other]) <= window:
		_put("exit", true)
		get_tree().create_timer(1.5).timeout.connect(func() -> void:
			_say.rpc("ممتاز! الباب مفتوح. اخرجوا عبر الممر لإنهاء الغرفة."))
		return
	get_tree().create_timer(window).timeout.connect(func() -> void:
		if not state["exit"] and state["lever_" + side] and is_equal_approx(float(_lever_t[side]), stamp):
			_put("lever_" + side, false)
			_event.rpc("lever_fail"))


func _on_exit_body(body: Node3D) -> void:
	if not multiplayer.is_server():
		return
	if state["exit"] and not state["done"] and body.has_method("try_interact"):
		_put("done", true)
		get_tree().create_timer(1.2).timeout.connect(func() -> void:
			_say.rpc("أحسنتم! المختبر خلفكم. الباب الثاني يُفتح الآن... المكتبة تنتظركم. ادخلوا جميعاً معاً."))


# ================================================================ تحديث المرئيات

func _on_state(key: String, value: Variant, quiet: bool) -> void:
	match key:
		"code":
			_refresh_paper()
		"fuse":
			if not quiet and (str(value).begins_with("p") or value == "hatch"):
				App.sfx("pickup", -4.0)
			if hud:
				hud.set_held("تحمل: فيوز زجاجي (30 أمبير)" if str(value) == "p%d" % multiplayer.get_unique_id() else "")
		"power":
			if value:
				if not quiet:
					App.sfx("power")
				if _hum and not _hum.playing:
					_hum.play()
				_key_sym_mat.emission_energy_multiplier = 1.6
				for km: StandardMaterial3D in _key_sym_mats:
					km.emission_energy_multiplier = 1.6
				_power_visuals(not quiet)
		"entered":
			for i in _leds.size():
				var m: StandardMaterial3D = _leds[i]
				var on := i < int(value)
				m.emission = Color(1.0, 0.6, 0.1) if on else Color(0.1, 0.05, 0.0)
		"glass":
			if value:
				for m: StandardMaterial3D in _leds:
					m.emission = Color(0.1, 1.0, 0.3)
				var t := create_tween()
				t.tween_property(_glass_door, "position:z", 2.3 + 1.35, 0.1 if quiet else 2.2) \
					.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
				if not quiet:
					App.sfx_at("door", self, Vector3(0, 1.2, 2.3))
		"lever_a", "lever_b":
			var pivot: Node3D = _levers.get(key.substr(6))
			if pivot:
				var t := create_tween()
				t.tween_property(pivot, "rotation:x", 2.55 if value else 0.55, 0.12 if value else 0.4)
				if not quiet:
					App.sfx_at("lever", self, pivot.global_position)
		"exit":
			if value:
				var t := create_tween()
				t.tween_property(_exit_pivot, "rotation:y", deg_to_rad(100), 0.1 if quiet else 2.5) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				_exit_sign_mat.emission_energy_multiplier = 3.0
				_status_mat.albedo_color = Color(0.1, 0.9, 0.3)
				_status_mat.emission = Color(0.1, 0.9, 0.3)
				if _status_label:
					_status_label.text = "مفتوح"
					_status_label.modulate = Color(0.4, 1.0, 0.55)
				if _exit_light:
					_exit_light.light_energy = 0.7
				if not quiet:
					App.sfx_at("door", self, Vector3(-3.5, 1.2, -4.0), 4.0)
		"done":
			if value:
				_door2_open(quiet)
		"go2":
			if value:
				_slam_door2(quiet)
	_update_lamps()
	_update_objective()


## الباب الثاني يُفتح: تدور العجلة ثم ينفتح الجناح الثقيل وتتحول المصابيح إلى الأخضر
func _door2_open(quiet: bool) -> void:
	if _door2_pivot == null:
		return
	for k in _door2_lamps.size():
		(_door2_lamps[k] as StandardMaterial3D).emission_energy_multiplier = 0.15 if k != 2 else 3.0
	if _door2_light:
		_door2_light.light_color = Color(0.5, 1.0, 0.65)
		_door2_light.light_energy = 0.7
	if quiet:
		_door2_wheel.rotation.z = -TAU * 1.5
		_door2_pivot.rotation.y = deg_to_rad(-100.0)
		return
	App.sfx_at("wheel", self, Vector3(-3.5, 1.1, -6.9), 3.0)
	(_door2_lamps[1] as StandardMaterial3D).emission_energy_multiplier = 3.0
	var t := create_tween()
	t.tween_property(_door2_wheel, "rotation:z", -TAU * 1.5, 1.4).set_trans(Tween.TRANS_SINE)
	t.tween_callback(func() -> void:
		App.sfx_at("door", self, Vector3(-3.5, 1.2, -7.0), 5.0)
		(_door2_lamps[1] as StandardMaterial3D).emission_energy_multiplier = 0.15)
	t.tween_property(_door2_pivot, "rotation:y", deg_to_rad(-100.0), 3.2) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)


## الجميع في غرفة العبور: يُصفق الباب خلفهم وتعتم الشاشة ثم تُحمَّل المكتبة
func _slam_door2(quiet: bool) -> void:
	if quiet or _door2_pivot == null:
		return
	if local_player:
		local_player.input_locked = true
	var t := create_tween()
	t.tween_property(_door2_pivot, "rotation:y", 0.0, 0.32).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		App.sfx_at("slam", self, Vector3(-3.5, 1.2, -7.0), 8.0)
		(_door2_lamps[0] as StandardMaterial3D).emission_energy_multiplier = 3.0
		(_door2_lamps[2] as StandardMaterial3D).emission_energy_multiplier = 0.15
		if _door2_light:
			_door2_light.light_color = Color(1.0, 0.1, 0.06))
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var black := ColorRect.new()
	black.color = Color(0, 0, 0, 0)
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(black)
	var ft := create_tween()
	ft.tween_interval(0.9)
	ft.tween_property(black, "color:a", 1.0, 1.4)
	if multiplayer.is_server():
		get_tree().create_timer(2.8).timeout.connect(func() -> void:
			Net.goto_room2(_elapsed))


func _check_airlock() -> void:
	if _airlock == null or state["go2"] or not state["done"]:
		return
	var inside := _airlock.get_overlapping_bodies()
	var need := 0
	var have := 0
	for pl in players_node.get_children():
		need += 1
		if pl in inside:
			have += 1
	if need > 0 and have == need:
		_put("go2", true)


func _power_visuals(animate: bool) -> void:
	if _fb.is_empty():
		return
	var led: StandardMaterial3D = _fb["led"]
	led.albedo_color = Color(0.1, 0.95, 0.3)
	led.emission = Color(0.1, 0.95, 0.3)
	var tg: Node3D = (_fb["toggles"] as Array)[0]
	var t := create_tween()
	t.tween_property(tg, "position:y", -0.06 + 0.028, 0.18 if animate else 0.01)
	if animate:
		App.sfx_at("lever", self, tg.global_position, -8.0)


## باب خروج طوارئ حديدي: لوح مفصلي، نافذة زجاج مسلّح، قضيب دفع أحمر، مفصلات،
## ذراع إغلاق، لوحة LED للحالة ولافتة «مخرج» مضيئة فوق الباب.
func _build_exit_door() -> void:
	var paint := Build.mat("metal_green")
	var dark := Build.mat("metal_dark")
	var alu := Build.mat("aluminum")
	_exit_pivot = Node3D.new()
	_exit_pivot.position = Vector3(-4.05, 0, -4.02)
	add_child(_exit_pivot)
	var door := Build.box(_exit_pivot, Vector3(1.1, 2.18, 0.06), Vector3(0.55, 1.09, 0), paint)
	var door_body: StaticBody3D = door.get_child(0)
	door_body.set_meta("iid", "exit")
	door_body.collision_layer = 3
	var z0 := 0.032
	# تقادم واقعي: صدأ متسرّب من الحواف وبقع اتساخ، لا طلاء جديد مثالي
	var rust := StandardMaterial3D.new()
	rust.albedo_color = Color(0.32, 0.15, 0.06)
	rust.roughness = 0.92
	var drng := RandomNumberGenerator.new()
	drng.seed = 311
	for k in 6:
		Build.box(_exit_pivot, Vector3(drng.randf_range(0.025, 0.06), drng.randf_range(0.05, 0.15), 0.003),
			Vector3(drng.randf_range(0.12, 0.98), drng.randf_range(0.15, 2.0), z0 + 0.002), rust, false,
			Vector3(0, 0, drng.randf_range(-12, 12)))
	Build.stain(_exit_pivot, Vector3(0.55, 0.22, z0 + 0.0025), Vector2(0.9, 0.55), Vector3.ZERO, Color(0.04, 0.03, 0.02, 0.35))
	Build.stain(_exit_pivot, Vector3(0.82, 1.4, z0 + 0.0025), Vector2(0.3, 0.6), Vector3.ZERO, Color(0.06, 0.04, 0.03, 0.22))
	# حشوة غائرة سفلية
	var panel := StandardMaterial3D.new()
	panel.albedo_color = Color(0.27, 0.39, 0.3)
	panel.roughness = 0.65
	panel.metallic = 0.1
	Build.box(_exit_pivot, Vector3(0.86, 0.5, 0.006), Vector3(0.55, 0.68, z0), panel, false)
	Build.box(_exit_pivot, Vector3(0.86, 0.012, 0.01), Vector3(0.55, 0.93, z0), alu, false)
	Build.box(_exit_pivot, Vector3(0.86, 0.012, 0.01), Vector3(0.55, 0.43, z0), alu, false)
	# صفيحة حماية من الركل
	Build.box(_exit_pivot, Vector3(0.98, 0.22, 0.008), Vector3(0.55, 0.12, z0 + 0.003), alu, false)
	# نافذة زجاج مسلّح (شبكة أسلاك)
	Build.box(_exit_pivot, Vector3(0.36, 0.62, 0.012), Vector3(0.55, 1.65, z0 + 0.003), dark, false)
	var wired := StandardMaterial3D.new()
	wired.albedo_color = Color(0.14, 0.2, 0.22)
	wired.metallic = 0.3
	wired.roughness = 0.1
	Build.box(_exit_pivot, Vector3(0.28, 0.54, 0.004), Vector3(0.55, 1.65, z0 + 0.011), wired, false)
	var wire := StandardMaterial3D.new()
	wire.albedo_color = Color(0.55, 0.57, 0.55)
	wire.metallic = 0.4
	wire.roughness = 0.4
	for wx in [-0.09, 0.0, 0.09]:
		Build.box(_exit_pivot, Vector3(0.004, 0.54, 0.002), Vector3(0.55 + wx, 1.65, z0 + 0.014), wire, false)
	for wy in [-0.2, -0.1, 0.0, 0.1, 0.2]:
		Build.box(_exit_pivot, Vector3(0.28, 0.004, 0.002), Vector3(0.55, 1.65 + wy, z0 + 0.014), wire, false)
	# قضيب الدفع (Panic bar)
	for bx in [0.15, 0.95]:
		Build.box(_exit_pivot, Vector3(0.06, 0.1, 0.02), Vector3(bx, 1.05, z0 + 0.01), alu, false)
		Build.box(_exit_pivot, Vector3(0.035, 0.035, 0.05), Vector3(bx, 1.05, z0 + 0.04), dark, false)
	Build.cyl(_exit_pivot, 0.022, 0.86, Vector3(0.55, 1.05, z0 + 0.07), Build.mat("red_plastic"), Vector3(0, 0, 90))
	Props.sign_plate(_exit_pivot, "ادفع", Vector3(0.55, 1.26, z0 + 0.006), Vector2(0.3, 0.07),
		Color(0.7, 0.07, 0.05), Color(0.96, 0.94, 0.9), 34)
	# مفصّلات (على حافة التعليق) وحافة القفل
	for hy in [0.3, 1.1, 1.9]:
		Build.cyl(_exit_pivot, 0.02, 0.16, Vector3(0.012, hy, 0.034), dark)
	Build.box(_exit_pivot, Vector3(0.02, 2.14, 0.07), Vector3(1.09, 1.09, 0.0), dark, false)
	# ذراع إغلاق هيدروليكي أعلى الباب
	Build.box(_exit_pivot, Vector3(0.3, 0.07, 0.07), Vector3(0.3, 2.1, 0.075), dark, false)
	Build.box(_exit_pivot, Vector3(0.36, 0.016, 0.016), Vector3(0.68, 2.12, 0.07), dark, false, Vector3(0, 0, 6))

	# إطار الباب وعتبة معدنية
	Build.box(self, Vector3(0.08, 2.24, 0.26), Vector3(-4.12, 1.12, -4.1), dark, false)
	Build.box(self, Vector3(0.08, 2.24, 0.26), Vector3(-2.88, 1.12, -4.1), dark, false)
	Build.box(self, Vector3(1.32, 0.08, 0.26), Vector3(-3.5, 2.22, -4.1), dark, false)
	Build.box(self, Vector3(1.2, 0.02, 0.26), Vector3(-3.5, 0.01, -4.1), alu, false)

	# لافتة «مخرج» مضيئة فوق الباب
	Build.box(self, Vector3(0.64, 0.2, 0.07), Vector3(-3.5, 2.56, -3.955), dark, false)
	_exit_sign_mat = Build.emissive(Color(0.1, 0.85, 0.3), 1.2)
	Build.box(self, Vector3(0.58, 0.15, 0.004), Vector3(-3.5, 2.56, -3.918), _exit_sign_mat, false)
	Build.label3d(self, "مخرج", Vector3(-3.5, 2.56, -3.914), 52, Color(0.02, 0.1, 0.04))

	# لوحة حالة (LED) بجانب الباب: أحمر = مقفل، أخضر = مفتوح
	Build.box(self, Vector3(0.13, 0.26, 0.03), Vector3(-2.7, 1.4, -3.985), dark, false)
	_status_mat = Build.emissive(Color(0.9, 0.15, 0.1), 2.0)
	Build.cyl(self, 0.017, 0.012, Vector3(-2.7, 1.47, -3.966), _status_mat, Vector3(90, 0, 0))
	_status_label = Build.label3d(self, "مقفل", Vector3(-2.7, 1.38, -3.968), 26, Color(0.8, 0.5, 0.45))
	_exit_light = OmniLight3D.new()
	_exit_light.position = Vector3(-3.5, 2.2, -3.6)
	_exit_light.light_color = Color(0.3, 1.0, 0.5)
	_exit_light.light_energy = 0.0
	_exit_light.omni_range = 3.2
	add_child(_exit_light)

	# إضاءة الممر خلف الباب (خافتة): بدونها يصبح الممر أسود تماماً
	Build.box(self, Vector3(0.9, 0.05, 0.16), Vector3(-3.5, 2.17, -5.6), Build.mat("metal"), false)
	Build.box(self, Vector3(0.8, 0.02, 0.1), Vector3(-3.5, 2.14, -5.6), Build.emissive(Color(0.8, 0.9, 1.0), 1.5), false)
	var corridor := OmniLight3D.new()
	corridor.position = Vector3(-3.5, 1.95, -5.6)
	corridor.light_color = Color(0.8, 0.9, 1.0)
	corridor.light_energy = 0.45
	corridor.omni_range = 4.2
	add_child(corridor)


func _update_lamps() -> void:
	for side in ["a", "b"]:
		var m: StandardMaterial3D = _lever_lamps.get(side)
		if m == null:
			continue
		var c := Color(0.5, 0.05, 0.03)
		var e := 0.6
		if state["exit"]:
			c = Color(0.1, 0.95, 0.3)
			e = 3.0
		elif state["lever_" + side]:
			c = Color(1.0, 0.85, 0.1)
			e = 3.0
		elif state["power"]:
			c = Color(1.0, 0.4, 0.05)
			e = 1.8
		m.albedo_color = c
		m.emission = c
		m.emission_energy_multiplier = e


func _update_clock(delta: float) -> void:
	if _clock.is_empty():
		return
	_clock_t += delta
	var t := CLOCK_START + _clock_t
	var ticks := int(t)
	if ticks != _sec_ticks:
		_sec_ticks = ticks
		var sec: Node3D = _clock["sec"]
		var tw := create_tween()
		tw.tween_property(sec, "rotation:z", -deg_to_rad((ticks - int(CLOCK_START)) * 6.0), 0.2) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		App.sfx_at("tick", self, Vector3(-2.5, 2.2, 3.9), -20.0)
	(_clock["min"] as Node3D).rotation.z = -deg_to_rad(fmod(t / 60.0, 60.0) * 6.0)
	(_clock["hour"] as Node3D).rotation.z = -deg_to_rad(fmod(t / 3600.0, 12.0) * 30.0)


func _time_text() -> String:
	return _fmt_time(_elapsed)


func _fmt_time(t: float) -> String:
	var sec := int(t)
	return "%02d:%02d" % [sec / 60, sec % 60]


## زر الرجوع في أندرويد: إغلاق الورقة المفتوحة أو إيقاف مؤقت
func on_back() -> void:
	if not hud:
		return
	if hud.is_overlay_open():
		hud.close_overlay()
	else:
		hud.toggle_pause()


## تلميح تدريجي من المشرف عندما يتأخر الفريق في اللغز الحالي (على المضيف فقط)
func _give_hint() -> void:
	var text := ""
	var fuse: String = state["fuse"]
	if not state["power"]:
		if fuse == "shelf":
			text = "تلميح: الفيوز الزجاجي موجود على الرف المعدني في الجهة (أ). التقطوه ومرّروه عبر فتحة التمرير."
		elif fuse == "hatch":
			text = "تلميح: الفيوز الآن في فتحة التمرير. فليأخذه من في الجهة (ب) ويركّبه في لوحة الكهرباء."
		else:
			text = "تلميح: لوحة الكهرباء على الجدار الشرقي في الجهة (ب). ضعوا الفيوز في مكانه الفارغ."
	elif not state["glass"]:
		text = "تلميح: الورقة على المكتب في الجهة (أ). من يقرؤها يصف الرموز بالترتيب لمن عند لوحة الرموز في الجهة (ب)."
	elif not state["exit"]:
		text = "تلميح: على كل جدار جانبي رافعة. اتفقوا على عدّ تنازلي ثم اسحبوهما معاً في نفس اللحظة."
	elif not state["done"]:
		text = "تلميح: باب الخروج المفتوح على الجدار الشمالي. ادخلوا الممر خلفه."
	elif not state["go2"]:
		text = "تلميح: ادخلوا جميعاً عبر الباب الثقيل في نهاية الممر. يجب أن يكون الجميع داخل الغرفة الصغيرة خلفه."
	if text != "":
		_put("hints", int(state["hints"]) + 1)
		_say.rpc(text)


func _update_objective() -> void:
	if not hud:
		return
	var t := ""
	if not state["power"]:
		t = "اللغز 1/3: الفيوز على الرف في الجهة (أ) ولوحة الكهرباء في الجهة (ب) — مرّروه عبر فتحة التمرير في الزجاج."
	elif not state["glass"]:
		t = "اللغز 2/3: الورقة في الجهة (أ) ولوحة الرموز في الجهة (ب). صِفوا الرموز لبعضكم بالترتيب."
	elif not state["exit"]:
		t = "اللغز 3/3: اسحبوا الرافعتين على الجدارين المتقابلين في نفس اللحظة."
	elif not state["done"]:
		t = "الباب مفتوح. اخرجوا عبر الممر!"
	elif not state["go2"]:
		t = "المرحلة 2: ادخلوا جميعاً عبر الباب الثقيل إلى المكتبة."
	hud.set_objective(t)


func _exit_tree() -> void:
	if _play_time > 1.0 and not get_tree().root.has_meta("shots"):
		App.stat_add("play_time", _play_time)
		App.save_settings()


func _process(delta: float) -> void:
	_play_time += delta
	# التلميح
	if hud:
		hud.show_prompt(_prompt_for(_focus) if _focus != "" and not hud.is_blocking() else "")

	# موقع الفيوز
	var f: String = state["fuse"]
	if f.begins_with("p"):
		var holder = players_node.get_node_or_null(f.substr(1))
		if holder:
			_fuse.global_transform = holder.hand.global_transform.rotated_local(Vector3.UP, 0.3)
		_fuse_body.collision_layer = 0
	elif _fuse_spots.has(f):
		var target: Transform3D = _fuse_spots[f]
		_fuse.global_transform = _fuse.global_transform.interpolate_with(target, minf(1.0, delta * 12.0))
		_fuse_body.collision_layer = 0 if f == "box" else 2

	# رمشة ضوء + صرير بعيد
	if _flicker_light:
		var tt := Time.get_ticks_msec() / 1000.0
		_flicker_light.light_energy = 1.0 * (0.35 if fmod(tt, 9.0) < 0.18 and randf() > 0.3 else 1.0)
	_creak_t -= delta
	if _creak_t <= 0.0:
		_creak_t = randf_range(18.0, 40.0)
		App.sfx("creak", -16.0)
	_drip_t -= delta
	if _drip_t <= 0.0:
		_drip_t = randf_range(7.0, 18.0)
		App.sfx_at("drip", self, Vector3(randf_range(-5.0, 5.0), 2.4, randf_range(-3.0, 3.0)), -12.0)
	# أحداث مرعبة نادرة: همس، ضربة بعيدة، رنين معدني من خلف الجدران
	_scare_t -= delta
	if _scare_t <= 0.0:
		_scare_t = randf_range(22.0, 48.0)
		var ids := ["whisper", "far_thump", "far_clang", "whisper", "amb", "creak2", "far_thump"]
		var pick: String = ids[randi() % ids.size()]
		var side := -1.0 if randf() < 0.5 else 1.0
		App.sfx_at(pick, self, Vector3(side * randf_range(5.0, 6.5), 1.6, randf_range(-3.0, 3.0)),
			-9.0 if pick == "whisper" else -7.0)
	# مراوح التهوية وكاميرات المراقبة والساعة
	for fan: Node3D in _fans:
		fan.rotation.z -= delta * 3.2
	var t2 := Time.get_ticks_msec() / 1000.0
	for i in _cams.size():
		var cd: Dictionary = _cams[i]
		(cd["pan"] as Node3D).rotation.y = sin(t2 * 0.32 + i * 2.1) * 0.85
		(cd["led"] as StandardMaterial3D).emission_energy_multiplier = 3.0 if fmod(t2 + i * 0.5, 1.7) < 0.2 else 0.0
	_update_clock(delta)
	# تلميح المشرف عند التعثر
	if multiplayer.is_server() and _spawned and state["done"]:
		_check_airlock()
	if multiplayer.is_server() and _spawned and not state["go2"]:
		_hint_t += delta
		if _hint_t >= HINT_DELAY:
			_hint_t = 0.0
			_give_hint()
	# المؤقت
	if _timer_running:
		_elapsed += delta
	for l: Label3D in _timer_label:
		l.text = _time_text()

	# وميض الخطأ
	if _wrong_t > 0.0:
		_wrong_t -= delta
		var red := fmod(_wrong_t, 0.2) < 0.1
		for m: StandardMaterial3D in _leds:
			m.emission = Color(1, 0.05, 0.05) if red else Color(0.1, 0, 0)
		if _wrong_t <= 0.0:
			_on_state("entered", int(state["entered"]), true)



# ================================================================ البناء

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.14, 0.15, 0.17) # تنعكس على المعادن بدل السواد
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.74)
	env.ambient_light_energy = 0.22
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.2
	# ضباب عمق خفيف (يعمل على هواتف Mobile أيضاً)
	env.fog_enabled = true
	env.fog_light_color = Color(0.2, 0.22, 0.25)
	env.fog_density = 0.012
	env.glow_enabled = App.quality > 0
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.2
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.8
	env.adjustment_contrast = 1.12
	var we := WorldEnvironment.new()
	we.environment = env
	var attrs := CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = false
	we.camera_attributes = attrs
	add_child(we)


func _wall_root(pos: Vector3, yaw_deg: float) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees.y = yaw_deg
	add_child(n)
	return n


func _build_room() -> void:
	var tiles := Build.mat("tiles")
	var wall := Build.mat("paint_wall")
	var conc := Build.mat("concrete")
	var ceil_m := Build.mat("ceiling")

	Build.box(self, Vector3(12.4, 0.2, 8.4), Vector3(0, -0.1, 0), tiles)
	Build.box(self, Vector3(12.4, 0.2, 8.4), Vector3(0, 3.1, 0), ceil_m)
	# الجدران
	Build.box(self, Vector3(12.4, 3.0, 0.2), Vector3(0, 1.5, 4.1), wall)
	Build.box(self, Vector3(0.2, 3.0, 8.4), Vector3(6.1, 1.5, 0), wall)
	Build.box(self, Vector3(0.2, 3.0, 8.4), Vector3(-6.1, 1.5, 0), wall)
	# الجدار الشمالي مع فتحة باب الخروج (x من -4.1 إلى -2.9)
	Build.box(self, Vector3(2.1, 3.0, 0.2), Vector3(-5.15, 1.5, -4.1), wall)
	Build.box(self, Vector3(9.1, 3.0, 0.2), Vector3(1.65, 1.5, -4.1), wall)
	Build.box(self, Vector3(1.2, 0.8, 0.2), Vector3(-3.5, 2.6, -4.1), wall)
	# طلاء سفلي بلون مختلف (ارتفاع 1م)
	var teal := Build.mat("paint_teal")
	Build.box(self, Vector3(12, 1.0, 0.02), Vector3(0, 0.5, 3.99), teal, false)
	Build.box(self, Vector3(0.02, 1.0, 8), Vector3(5.99, 0.5, 0), teal, false)
	Build.box(self, Vector3(0.02, 1.0, 8), Vector3(-5.99, 0.5, 0), teal, false)
	Build.box(self, Vector3(1.9, 1.0, 0.02), Vector3(-5.05, 0.5, -3.99), teal, false)
	Build.box(self, Vector3(8.9, 1.0, 0.02), Vector3(1.55, 0.5, -3.99), teal, false)
	Build.box(self, Vector3(12, 0.03, 0.03), Vector3(0, 1.0, 3.98), Build.mat("wood"), false)
	Build.box(self, Vector3(0.03, 0.03, 8), Vector3(5.98, 1.0, 0), Build.mat("wood"), false)
	Build.box(self, Vector3(0.03, 0.03, 8), Vector3(-5.98, 1.0, 0), Build.mat("wood"), false)
	# إزار سفلي داكن
	var base := Build.mat("metal_dark")
	Build.box(self, Vector3(12, 0.12, 0.03), Vector3(0, 0.06, 3.985), base, false)
	Build.box(self, Vector3(0.03, 0.12, 8), Vector3(5.985, 0.06, 0), base, false)
	Build.box(self, Vector3(0.03, 0.12, 8), Vector3(-5.985, 0.06, 0), base, false)

	# الممر خلف باب الخروج
	Build.box(self, Vector3(1.6, 0.2, 3.2), Vector3(-3.5, -0.1, -5.6), conc)
	Build.box(self, Vector3(1.6, 0.2, 3.2), Vector3(-3.5, 2.3, -5.6), conc)
	Build.box(self, Vector3(0.2, 2.4, 3.2), Vector3(-4.3, 1.1, -5.6), conc)
	Build.box(self, Vector3(0.2, 2.4, 3.2), Vector3(-2.7, 1.1, -5.6), conc)
	# نهاية الممر: ركيزتان وعتبة علوية حول الباب الثقيل (فتحة 1م × 2م)
	Build.box(self, Vector3(0.3, 2.4, 0.2), Vector3(-4.15, 1.1, -7.1), conc)
	Build.box(self, Vector3(0.3, 2.4, 0.2), Vector3(-2.85, 1.1, -7.1), conc)
	Build.box(self, Vector3(1.0, 0.4, 0.2), Vector3(-3.5, 2.2, -7.1), conc)
	_build_door2()
	_build_ao()


## الباب الثقيل المؤدي إلى الغرفة الثانية + غرفة العبور خلفه (يجب أن يدخلها الجميع)
func _build_door2() -> void:
	var conc := Build.mat("concrete")
	var green := Build.mat("metal_green")
	var dark := Build.mat("metal_dark")
	var steel := Build.mat("metal")
	var rust := StandardMaterial3D.new()
	rust.albedo_color = Color(0.3, 0.14, 0.06)
	rust.roughness = 0.9
	# غرفة العبور (خلف الباب)
	Build.box(self, Vector3(1.6, 0.2, 3.3), Vector3(-3.5, -0.1, -8.85), conc)
	Build.box(self, Vector3(1.6, 0.2, 3.3), Vector3(-3.5, 2.3, -8.85), conc)
	Build.box(self, Vector3(0.2, 2.4, 3.3), Vector3(-4.3, 1.1, -8.85), conc)
	Build.box(self, Vector3(0.2, 2.4, 3.3), Vector3(-2.7, 1.1, -8.85), conc)
	Build.box(self, Vector3(1.6, 2.4, 0.2), Vector3(-3.5, 1.1, -10.6), conc)
	Build.box(self, Vector3(1.3, 0.05, 0.12), Vector3(-3.5, 2.17, -8.8), steel, false)
	Build.box(self, Vector3(1.2, 0.02, 0.08), Vector3(-3.5, 2.145, -8.8), Build.emissive(Color(1.0, 0.7, 0.4), 1.4), false)
	var al := OmniLight3D.new()
	al.position = Vector3(-3.5, 1.9, -8.8)
	al.light_color = Color(1.0, 0.72, 0.45)
	al.light_energy = 0.55
	al.omni_range = 3.6
	add_child(al)
	Build.tape(self, Vector3(-3.5, 0.011, -8.85), 3.0, 0.14)
	Props.sign_plate(self, "المكتبة", Vector3(-3.5, 1.65, -10.485), Vector2(1.2, 0.34),
		Color(0.2, 0.09, 0.07), Color(0.95, 0.9, 0.8), 100, "الغرفة 2")
	_scrawl("ما كان يجب أن تفتحوه", Vector3(-4.19, 1.3, -9.4), Vector3(0, 90, 0), 80)
	# منطقة العبور: عندما يدخلها جميع اللاعبين يُغلق الباب خلفهم وتبدأ المرحلة الثانية
	_airlock = Area3D.new()
	_airlock.position = Vector3(-3.5, 1.0, -8.85)
	_airlock.collision_mask = 4
	var acs := CollisionShape3D.new()
	var ash := BoxShape3D.new()
	ash.size = Vector3(1.3, 2.0, 2.5)
	acs.shape = ash
	_airlock.add_child(acs)
	add_child(_airlock)

	# حلق الباب: قوائم معدنية ثقيلة وعتبة
	Build.box(self, Vector3(0.07, 2.06, 0.3), Vector3(-4.035, 1.03, -7.02), dark, false)
	Build.box(self, Vector3(0.07, 2.06, 0.3), Vector3(-2.965, 1.03, -7.02), dark, false)
	Build.box(self, Vector3(1.1, 0.07, 0.3), Vector3(-3.5, 2.035, -7.02), dark, false)
	Build.box(self, Vector3(1.0, 0.025, 0.3), Vector3(-3.5, 0.012, -7.02), steel, false)

	# جناح الباب: مفصلة على الحافة اليمنى (x = -3.0) ويمتد نحو -x
	_door2_pivot = Node3D.new()
	_door2_pivot.position = Vector3(-3.0, 0, -6.98)
	add_child(_door2_pivot)
	var leaf := Build.box(_door2_pivot, Vector3(0.98, 2.0, 0.1), Vector3(-0.49, 1.0, 0), green)
	var lb: StaticBody3D = leaf.get_child(0)
	lb.set_meta("iid", "door2")
	lb.collision_layer = 3
	# تقادم إضافي: بقع رطوبة وتسرّب صدأ حول المفصلات والحافة السفلية
	var drng2 := RandomNumberGenerator.new()
	drng2.seed = 707
	for k in 5:
		Build.box(_door2_pivot, Vector3(drng2.randf_range(0.02, 0.05), drng2.randf_range(0.08, 0.2), 0.003),
			Vector3(-0.08 - drng2.randf_range(0.0, 0.3), drng2.randf_range(0.1, 1.9), 0.054), rust, false,
			Vector3(0, 0, drng2.randf_range(-10, 10)))
	Build.stain(_door2_pivot, Vector3(-0.49, 0.3, 0.054), Vector2(0.8, 0.5), Vector3.ZERO, Color(0.03, 0.025, 0.02, 0.4))
	var c := Node3D.new()
	c.position = Vector3(-0.49, 1.0, 0.052)
	_door2_pivot.add_child(c)
	# إطار بارز وحشوتان غائرتان
	Props._frame(c, 0.86, 1.88, 0.05, 0.016, 0.008, dark)
	Build.box(c, Vector3(0.78, 0.6, 0.006), Vector3(0, -0.5, 0.004), rust, false)
	Build.box(c, Vector3(0.78, 0.5, 0.006), Vector3(0, 0.6, 0.004), Build.mat("metal_dark"), false)
	# مسامير برشام على حواف الإطار
	for k in 8:
		var rx := -0.375 + k * 0.107
		for ry in [-0.9, 0.9]:
			Build.cyl(c, 0.011, 0.012, Vector3(rx, ry, 0.02), steel, Vector3(90, 0, 0), false, 8)
	for k in 14:
		var ry2 := -0.82 + k * 0.126
		for rx2 in [-0.41, 0.41]:
			Build.cyl(c, 0.011, 0.012, Vector3(rx2, ry2, 0.02), steel, Vector3(90, 0, 0), false, 8)
	# عجلة الإغلاق: طوق + أربعة أذرع + محور
	_door2_wheel = Node3D.new()
	_door2_wheel.position = Vector3(0, 0.1, 0.03)
	c.add_child(_door2_wheel)
	var tm := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.135
	tor.outer_radius = 0.17
	tor.rings = 24
	tor.ring_segments = 10
	tm.mesh = tor
	tm.material_override = Build.mat("red_plastic")
	tm.rotation_degrees = Vector3(90, 0, 0)
	_door2_wheel.add_child(tm)
	for k in 4:
		Build.box(_door2_wheel, Vector3(0.31, 0.03, 0.03), Vector3.ZERO, Build.mat("red_plastic"), false, Vector3(0, 0, k * 45.0))
	Build.cyl(_door2_wheel, 0.045, 0.05, Vector3(0, 0, 0.0), steel, Vector3(90, 0, 0), false, 16)
	# شريط تحذير سفلي ولافتة «ممنوع الدخول» وكوّة مراقبة
	var haz := Build.mat("hazard").duplicate() as StandardMaterial3D
	haz.uv1_scale = Vector3(0.9 / 0.14, 0.12 / 0.14, 1.0)
	Build.box(c, Vector3(0.9, 0.12, 0.004), Vector3(0, -0.82, 0.03), haz, false)
	Props.sign_plate(c, "ممنوع الدخول", Vector3(0, 0.72, 0.018), Vector2(0.7, 0.16), Color(0.55, 0.05, 0.04),
		Color(0.96, 0.92, 0.86), 60)
	Build.box(c, Vector3(0.3, 0.075, 0.02), Vector3(0, 0.46, 0.02), dark, false)
	Build.box(c, Vector3(0.26, 0.045, 0.004), Vector3(0, 0.46, 0.032), Build.emissive(Color(0.9, 0.35, 0.1), 0.35), false)
	# أثر مخالب على الباب (من الداخل؟)
	for k in 5:
		Build.box(c, Vector3(0.007, 0.36 + k * 0.02, 0.003), Vector3(0.1 + k * 0.032, -0.3 + k * 0.01, 0.014),
			_mat_scratch(), false, Vector3(0, 0, -6 + k * 1.5))
	# مفصلات ثقيلة
	for hy in [0.35, 1.0, 1.65]:
		Build.cyl(_door2_pivot, 0.035, 0.22, Vector3(0.0, hy, 0.0), dark, Vector3.ZERO, false, 12)
	# لافتة فوق الباب ولوحة مصابيح الحالة (أحمر مقفل ← كهرماني ← أخضر مفتوح)
	Props.sign_plate(self, "الغرفة 2 — المكتبة", Vector3(-3.5, 2.22, -6.98), Vector2(0.96, 0.3),
		Color(0.09, 0.1, 0.11), Color(0.92, 0.9, 0.84), 70)
	var sp := _wall_root(Vector3(-2.795, 1.45, -6.35), -90)
	Build.box(sp, Vector3(0.16, 0.44, 0.04), Vector3(0, 0, 0.02), dark, false)
	var lcols := [Color(0.95, 0.1, 0.06), Color(1.0, 0.6, 0.05), Color(0.1, 0.9, 0.25)]
	for k in 3:
		var lm := Build.emissive(lcols[k], 0.15)
		Build.cyl(sp, 0.024, 0.012, Vector3(0, 0.13 - k * 0.1, 0.045), dark, Vector3(90, 0, 0), false, 14)
		Build.sphere(sp, 0.019, Vector3(0, 0.13 - k * 0.1, 0.052), lm)
		_door2_lamps.append(lm)
	(_door2_lamps[0] as StandardMaterial3D).emission_energy_multiplier = 3.0
	# ضوء طوارئ أحمر عند الباب
	var rl := OmniLight3D.new()
	rl.position = Vector3(-3.5, 2.0, -6.5)
	rl.light_color = Color(1.0, 0.15, 0.1)
	rl.light_energy = 0.5
	rl.omni_range = 2.6
	add_child(rl)
	_door2_light = rl
	# كتابات على الجدران
	_scrawl("لا تفتحوا الباب", Vector3(-4.19, 1.25, -5.4), Vector3(0, 90, 0), 100)
	_scrawl("أنا حاولت…", Vector3(-2.81, 0.7, -6.3), Vector3(0, -90, 0), 78, 0.7)


func _mat_scratch() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.64, 0.64)
	m.metallic = 0.8
	m.roughness = 0.35
	return m


## كتابة بحبر أحمر داكن على جدار (لمسة رعب): +Z للنص هو اتجاه النظر
func _scrawl(text: String, pos: Vector3, rot_deg: Vector3, size := 90, a := 0.85) -> void:
	Build.label3d(self, text, pos, size, Color(0.5, 0.03, 0.03, a), rot_deg, true, 0.0016, App.font_hand_ink)


## تظليل زوايا الغرفة (حجب الضوء المحيط) بدل SSAO غير المتاح على الهاتف
func _build_ao() -> void:
	var fy := 0.007
	var cy := 2.993
	var xs := 5.975
	var zs := 3.975
	# أرضية: حول الجدران الأربعة
	Build.ao_quad(self, Vector3(-xs, fy, -zs), Vector3(xs, fy, -zs), Vector3(0, 0, 0.7), 0.5)
	Build.ao_quad(self, Vector3(-xs, fy, zs), Vector3(xs, fy, zs), Vector3(0, 0, -0.7), 0.5)
	Build.ao_quad(self, Vector3(xs, fy, -zs), Vector3(xs, fy, zs), Vector3(-0.7, 0, 0), 0.5)
	Build.ao_quad(self, Vector3(-xs, fy, -zs), Vector3(-xs, fy, zs), Vector3(0.7, 0, 0), 0.5)
	# سقف
	Build.ao_quad(self, Vector3(-xs, cy, -zs), Vector3(xs, cy, -zs), Vector3(0, 0, 0.6), 0.55)
	Build.ao_quad(self, Vector3(-xs, cy, zs), Vector3(xs, cy, zs), Vector3(0, 0, -0.6), 0.55)
	Build.ao_quad(self, Vector3(xs, cy, -zs), Vector3(xs, cy, zs), Vector3(-0.6, 0, 0), 0.55)
	Build.ao_quad(self, Vector3(-xs, cy, -zs), Vector3(-xs, cy, zs), Vector3(0.6, 0, 0), 0.55)
	# زوايا رأسية
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			Build.ao_quad(self, Vector3(sx * xs, 0.0, sz * (zs - 0.0)), Vector3(sx * xs, 3.0, sz * zs),
				Vector3(-sx * 0.5, 0, 0), 0.32)
			Build.ao_quad(self, Vector3(sx * xs, 0.0, sz * zs), Vector3(sx * xs, 3.0, sz * zs),
				Vector3(0, 0, -sz * 0.5), 0.32)
	# قاعدة الحاجز الأوسط من الجهتين
	for side in [-1.0, 1.0]:
		Build.ao_quad(self, Vector3(side * 0.08, fy, -zs), Vector3(side * 0.08, fy, 1.6), Vector3(side * 0.45, 0, 0), 0.45)
		Build.ao_quad(self, Vector3(side * 0.08, fy, 3.0), Vector3(side * 0.08, fy, zs), Vector3(side * 0.45, 0, 0), 0.45)

	# منطقة النهاية
	var area := Area3D.new()
	area.position = Vector3(-3.5, 1.0, -6.0)
	area.collision_mask = 4
	var acs := CollisionShape3D.new()
	var ash := BoxShape3D.new()
	ash.size = Vector3(1.4, 2.0, 1.4)
	acs.shape = ash
	area.add_child(acs)
	area.body_entered.connect(_on_exit_body)
	add_child(area)

	_build_exit_door()

	# إضاءة السقف (نيون)
	var spots := [Vector3(-3.0, 0, -1.6), Vector3(-3.0, 0, 1.9), Vector3(3.0, 0, -1.6), Vector3(3.0, 0, 1.9)]
	for i in spots.size():
		var p: Vector3 = spots[i]
		Build.box(self, Vector3(1.3, 0.07, 0.34), Vector3(p.x, 2.965, p.z), Build.mat("metal"), false)
		var tube := Build.emissive(Color(1.0, 0.97, 0.9), 4.0)
		Build.box(self, Vector3(1.2, 0.03, 0.24), Vector3(p.x, 2.925, p.z), tube, false)
		var l := OmniLight3D.new()
		l.position = Vector3(p.x, 2.65, p.z)
		l.light_color = Color(0.9, 0.95, 1.0)
		l.omni_range = 8.5
		l.omni_attenuation = 1.1
		l.light_energy = 1.0
		l.light_color = Color(1.0, 0.9, 0.75)
		l.light_volumetric_fog_energy = 0.8
		# عالية: ظلال لكل المصابيح الأربعة. متوسطة: لمصباحين. منخفضة: بلا ظلال
		l.shadow_enabled = App.quality >= 2 or (App.quality == 1 and (i == 0 or i == 2))
		l.shadow_blur = 1.2
		l.light_specular = 0.55
		l.shadow_opacity = 0.88
		add_child(l)
		if i == 3:
			_flicker_light = l
		_ceiling.append({"light": l, "mat": tube, "delay": 0.4 + i * 0.5 + randf() * 0.4, "energy": 1.5})

	_hum = AudioStreamPlayer3D.new()
	_hum.stream = App.stream("hum")
	_hum.position = Vector3(0, 2.8, 0)
	_hum.volume_db = -12.0
	_hum.unit_size = 6.0
	add_child(_hum)


func _build_partition() -> void:
	var conc := Build.mat("concrete")
	var glass := Build.mat("glass")
	var metal := Build.mat("metal_dark")
	# جدار سفلي (ارتفاع 0.95م)
	Build.box(self, Vector3(0.14, 0.95, 5.6), Vector3(0, 0.475, -1.2), conc)
	Build.box(self, Vector3(0.14, 0.95, 1.0), Vector3(0, 0.475, 3.5), conc)
	# زجاج
	Build.box(self, Vector3(0.03, 2.05, 3.55), Vector3(0, 1.975, -2.225), glass)
	Build.box(self, Vector3(0.03, 2.05, 1.15), Vector3(0, 1.975, 1.025), glass)
	Build.box(self, Vector3(0.03, 2.05, 1.0), Vector3(0, 1.975, 3.5), glass)
	Build.box(self, Vector3(0.03, 1.65, 0.9), Vector3(0, 2.175, 0), glass)
	# فوق باب الزجاج
	Build.box(self, Vector3(0.14, 0.8, 1.4), Vector3(0, 2.6, 2.3), conc)
	# إطارات معدنية
	for z in [-3.98, -0.45, 0.45, 1.6, 3.0, 3.98]:
		Build.box(self, Vector3(0.1, 2.05, 0.06), Vector3(0, 1.975, z), metal, false)
	Build.box(self, Vector3(0.18, 0.05, 5.6), Vector3(0, 0.975, -1.2), metal, false)
	Build.box(self, Vector3(0.18, 0.05, 1.0), Vector3(0, 0.975, 3.5), metal, false)
	Build.box(self, Vector3(0.12, 0.05, 8.0), Vector3(0, 2.98, 0), metal, false)

	# فتحة التمرير
	var alu := Build.mat("aluminum")
	var warn := Build.mat("yellow")
	Build.box(self, Vector3(0.6, 0.04, 0.86), Vector3(0, 1.0, 0), alu, false)
	Build.box(self, Vector3(0.6, 0.4, 0.03), Vector3(0, 1.17, -0.43), alu, false)
	Build.box(self, Vector3(0.6, 0.4, 0.03), Vector3(0, 1.17, 0.43), alu, false)
	Build.box(self, Vector3(0.6, 0.03, 0.86), Vector3(0, 1.36, 0), alu, false)
	# إطار أصفر عند فوهتي الفتحة
	for fx in [-0.305, 0.305]:
		Build.box(self, Vector3(0.012, 0.03, 0.92), Vector3(fx, 1.375, 0), warn, false)
		Build.box(self, Vector3(0.012, 0.03, 0.92), Vector3(fx, 0.985, 0), warn, false)
		Build.box(self, Vector3(0.012, 0.4, 0.03), Vector3(fx, 1.18, -0.445), warn, false)
		Build.box(self, Vector3(0.012, 0.4, 0.03), Vector3(fx, 1.18, 0.445), warn, false)
	Build.interact_body(self, "hatch", Vector3(0.62, 0.36, 0.84), Vector3(0, 1.18, 0))
	Props.sign_plate(self, "تمرير", Vector3(-0.015, 1.58, 0), Vector2(0.4, 0.1), Color(0.09, 0.1, 0.11),
		Color(0.85, 0.85, 0.8), 32, "", Vector3(0, -90, 0))
	Props.sign_plate(self, "تمرير", Vector3(0.015, 1.58, 0), Vector2(0.4, 0.1), Color(0.09, 0.1, 0.11),
		Color(0.85, 0.85, 0.8), 32, "", Vector3(0, 90, 0))

	# الباب الزجاجي المنزلق
	_glass_door = Node3D.new()
	_glass_door.position = Vector3(0.1, 0, 2.3)
	add_child(_glass_door)
	var g := Build.box(_glass_door, Vector3(0.03, 2.15, 1.36), Vector3(0, 1.1, 0), glass)
	var g_body: StaticBody3D = g.get_child(0)
	g_body.set_meta("iid", "glassdoor")
	g_body.collision_layer = 3
	Build.box(_glass_door, Vector3(0.06, 2.2, 0.05), Vector3(0, 1.1, -0.68), metal, false)
	Build.box(_glass_door, Vector3(0.06, 2.2, 0.05), Vector3(0, 1.1, 0.68), metal, false)
	Build.box(_glass_door, Vector3(0.06, 0.06, 1.4), Vector3(0, 2.18, 0), metal, false)
	Build.box(_glass_door, Vector3(0.06, 0.06, 1.4), Vector3(0, 0.03, 0), metal, false)
	Build.box(_glass_door, Vector3(0.1, 0.3, 0.03), Vector3(0, 1.05, -0.55), Build.mat("metal"), false)


func _build_puzzles() -> void:
	var metal := Build.mat("metal")
	var dark := Build.mat("metal_dark")

	# --- الفيوز (يبدأ على الرف في الجهة أ)
	_fuse = Node3D.new()
	add_child(_fuse)
	var fglass := StandardMaterial3D.new()
	fglass.albedo_color = Color(0.85, 0.8, 0.65)
	fglass.roughness = 0.2
	fglass.metallic = 0.2
	Build.cyl(_fuse, 0.022, 0.1, Vector3.ZERO, fglass, Vector3(0, 0, 90))
	Build.cyl(_fuse, 0.026, 0.025, Vector3(0.06, 0, 0), metal, Vector3(0, 0, 90))
	Build.cyl(_fuse, 0.026, 0.025, Vector3(-0.06, 0, 0), metal, Vector3(0, 0, 90))
	Build.cyl(_fuse, 0.003, 0.1, Vector3.ZERO, Build.emissive(Color(1, 0.5, 0.2), 0.6), Vector3(0, 0, 90))
	_fuse_body = Build.interact_body(_fuse, "fuse", Vector3(0.32, 0.22, 0.32), Vector3.ZERO)
	_fuse_body.collision_layer = 2
	_fuse_spots["shelf"] = Transform3D(Basis(Vector3.UP, 0.4), Vector3(-5.68, 1.09, -2.5))
	_fuse_spots["hatch"] = Transform3D(Basis(Vector3.UP, 1.2), Vector3(0, 1.05, 0))
	_fuse.global_transform = _fuse_spots["shelf"]

	# --- لوحة الكهرباء (الجدار الشرقي، الجهة ب): صندوق حقيقي بباب بمفصلة
	var fb := _wall_root(Vector3(5.99, 1.45, -2.0), -90)
	_fb = Props.fuse_box(fb)
	Build.interact_body(fb, "fusebox", Vector3(0.5, 0.66, 0.12), Vector3(0, 0, 0.06))
	_fuse_spots["box"] = Transform3D(fb.global_transform.basis, fb.to_global(_fb["slot"]))
	# صندوق كهرباء قديم إضافي (مُجسّم حقيقي من مصدر خارجي CC0) أسفل اللوحة الرئيسية — تعزيز الطابع
	# الكهربائي للجدار بصرياً دون المساس بالصندوق التفاعلي نفسه (مفاتيحه وبابه جزء من اللغز)
	Build.model(_wall_root(Vector3(5.99, 0.62, -2.35), -90), "fusebox_old", Vector3.ZERO, 0, Vector3(0.38, 0.46, 0.16))
	# قناة وكابل من اللوحة إلى السقف
	Build.cyl(self, 0.022, 1.2, Vector3(5.93, 2.4, -1.82), Build.mat("metal"), Vector3.ZERO, false, 12)
	Build.cyl(self, 0.016, 1.2, Vector3(5.93, 2.4, -2.18), Build.mat("rubber"), Vector3.ZERO, false, 8)

	# --- لوحة الرموز (الجدار الشمالي، الجهة ب): صفيحة تركيب صناعية + إطار وبراغي حقيقية
	var kp := _wall_root(Vector3(3.6, 1.38, -3.995), 0)
	# صفيحة تركيب معدنية خلفية أعرض قليلاً، ثم اللوحة الداكنة فوقها (مظهر "مُركّب" لا "طافٍ")
	Build.box(kp, Vector3(0.48, 0.64, 0.016), Vector3(0, 0, 0.008), Build.mat("metal_dark"), false)
	Build.box(kp, Vector3(0.44, 0.6, 0.04), Vector3(0, 0, 0.036), dark, false)
	Props._screws(kp, 0.48, 0.64, 0.028, 0.017)
	Build.stain(kp, Vector3(0, -0.34, 0.0165), Vector2(0.42, 0.3), Vector3.ZERO, Color(0.02, 0.015, 0.01, 0.38))
	Build.box(kp, Vector3(0.36, 0.08, 0.01), Vector3(0, 0.21, 0.062), Build.emissive(Color(0.02, 0.03, 0.02), 0.1), false)
	# توهّج العلامات كهرمانيّ خافت كالأزرار الصناعية الحقيقية، لا نيون أزرق صناعي
	_key_sym_mat = Build.emissive(Color(0.95, 0.56, 0.14), 0.22)
	_key_sym_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 4:
		var led := Build.emissive(Color(0.1, 0.05, 0.0), 2.5)
		Build.sphere(kp, 0.014, Vector3(-0.105 + i * 0.07, 0.21, 0.07), led)
		_leds.append(led)
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.045, 0.047, 0.05)
	cap_mat.roughness = 0.78
	cap_mat.metallic = 0.0
	var face_mat := StandardMaterial3D.new()
	face_mat.albedo_color = Color(0.11, 0.115, 0.12)
	face_mat.roughness = 0.55
	face_mat.metallic = 0.08
	for i in 6:
		var col := i % 3
		var row := i / 3
		var pos := Vector3(-0.12 + col * 0.12, 0.04 - row * 0.15, 0.06)
		# إطار معدني بارز ثم غطاء الزر المطاطي الذي يغوص ويعود عند الضغط
		var bez := Node3D.new()
		bez.position = pos
		kp.add_child(bez)
		Props._frame(bez, 0.118, 0.118, 0.008, 0.014, 0.007, Build.mat("metal"))
		var cap := Node3D.new()
		cap.position = pos
		kp.add_child(cap)
		Build.box(cap, Vector3(0.098, 0.098, 0.03), Vector3(0, 0, 0.015), cap_mat, false)
		Build.box(cap, Vector3(0.08, 0.08, 0.004), Vector3(0, 0, 0.031), face_mat, false)
		var sm := _key_sym_mat.duplicate() as StandardMaterial3D
		var sym := MeshInstance3D.new()
		sym.mesh = Build.poly_mesh(Build.symbol_points(i), 0.032)
		sym.material_override = sm
		sym.position = Vector3(0, 0, 0.0335)
		cap.add_child(sym)
		_key_sym_mats.append(sm)
		Build.interact_body(kp, "key_%d" % i, Vector3(0.11, 0.11, 0.08), pos + Vector3(0, 0, 0.015))
		_key_nodes["key_%d" % i] = cap
		_key_rest["key_%d" % i] = cap.position.z
	Props.sign_plate(kp, "الحاجز — أدخل الرمز", Vector3(0, 0.375, 0.02), Vector2(0.36, 0.07),
		Color(0.09, 0.1, 0.11), Color(0.85, 0.85, 0.8), 34)
	# كابل من اللوحة نحو الباب الزجاجي
	Build.box(self, Vector3(3.4, 0.03, 0.03), Vector3(1.9, 2.85, -3.97), Build.mat("rubber"), false)

	# --- الورقة (على المكتب، الجهة أ)
	var paper_pos := _on_desk(_desk_a, 0.02, -0.12) + Vector3(0, 0.001, 0)
	Build.box(self, Vector3(0.21, 0.002, 0.297), paper_pos, Build.mat("paper"), false, Vector3(0, 12, 0))
	var paper_root := Node3D.new()
	paper_root.position = paper_pos + Vector3(0, 0.002, 0)
	paper_root.rotation_degrees = Vector3(-90, 12, 0)
	add_child(paper_root)
	_paper_root = paper_root
	Build.interact_body(self, "note", Vector3(0.35, 0.12, 0.4), paper_pos)

	# --- الرافعتان
	_levers["a"] = _build_lever(Vector3(-5.99, 1.42, 1.0), 90, "lever_a", "رافعة (أ)")
	_levers["b"] = _build_lever(Vector3(5.99, 1.42, 1.0), -90, "lever_b", "رافعة (ب)")


func _refresh_paper() -> void:
	if not _paper_root:
		return
	for c in _paper_root.get_children():
		c.queue_free()
	var code: Array = state["code"]
	for i in code.size():
		var m := MeshInstance3D.new()
		m.mesh = Build.poly_mesh(Build.symbol_points(int(code[i])), 0.018)
		var ink := Build.mat("ink")
		ink.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.material_override = ink
		m.position = Vector3(-0.07 + i * 0.047, 0.05, 0.001)
		_paper_root.add_child(m)


func _build_lever(pos: Vector3, yaw: float, iid: String, tag: String) -> Node3D:
	var root := _wall_root(pos, yaw)
	var lp := Props.lever_panel(root, tag)
	Build.interact_body(root, iid, Vector3(0.35, 0.7, 0.4), Vector3(0, 0, 0.15))
	_lever_lamps[iid.substr(6)] = lp["lamp"]
	return lp["pivot"]


func _on_desk(d: Dictionary, u: float, v: float) -> Vector3:
	## نقطة على سطح المكتب: u و v بين -0.5 و 0.5 من عرض/عمق المكتب الفعلي
	var c: Vector3 = d["pos"]
	var sz: Vector3 = d["size"]
	return Vector3(c.x + u * sz.x, float(d["top"]), c.z + v * sz.z)


func _build_decor() -> void:
	var wood := Build.mat("wood")
	var metal := Build.mat("metal")
	var dark := Build.mat("metal_dark")

	# مكتب + كرسي + مصباح (الجهة أ). كل الأغراض تُوضع بحسب سطح المكتب الفعلي
	_desk_a = _desk(Vector3(-4.5, 0, 3.25), wood, metal)
	_chair(Vector3(-4.4, 0, float(_desk_a["pos"].z) - float(_desk_a["size"].z) / 2.0 - 0.2), 0.0, dark)
	var lamp_base := _on_desk(_desk_a, -0.36, 0.2)
	var head := lamp_base + Vector3(0.17, 0.36, -0.13)
	var lamp_wrap := Build.model(self, "lamp", lamp_base, 20.0, Vector3(0.4, 0.5, 0.4))
	if lamp_wrap == null:
		Build.cyl(self, 0.07, 0.02, lamp_base + Vector3(0, 0.01, 0), dark)
		Build.cyl(self, 0.01, 0.4, lamp_base + Vector3(0.05, 0.2, -0.03), dark, Vector3(15, 0, -10))
		Build.cyl(self, 0.06, 0.1, lamp_base + Vector3(0.15, 0.4, -0.1), dark, Vector3(40, 30, 0))
	else:
		# المصباح داخل رأس المصباح الحقيقي تماماً (أعلى نقطة في النموذج ناقص ارتفاع الغطاء)
		head = lamp_wrap.to_global(Build.model_top(lamp_wrap) + Vector3(0, -0.05, 0))
	_desk_bulb = Build.emissive(Color(1, 0.88, 0.62), 5.0)
	Build.sphere(self, 0.014, head, _desk_bulb)
	Build.glow_sprite(self, head - Vector3(0, 0.01, 0), 0.22, Color(1.0, 0.7, 0.38, 0.5))
	_desk_lamp = SpotLight3D.new()
	_desk_lamp.position = head
	_desk_lamp.rotation_degrees = Vector3(-90, 0, 0)
	_desk_lamp.light_color = Color(1.0, 0.8, 0.58)
	_desk_lamp.spot_range = 2.4
	_desk_lamp.spot_angle = 50.0
	_desk_lamp.spot_angle_attenuation = 1.6
	_desk_lamp.light_energy = 2.0
	_desk_lamp.light_specular = 0.3
	_desk_lamp.shadow_enabled = App.quality > 0
	_desk_lamp.shadow_blur = 1.6
	add_child(_desk_lamp)
	if App.quality > 0:
		var drop := maxf(0.2, head.y - float(_desk_a["top"]))
		Build.light_cone(self, head - Vector3(0, drop / 2.0, 0), drop, drop * 0.62, Color(1.0, 0.78, 0.5, 0.2))
	# تفاصيل واقعية على المكتب (أ): كوب قهوة بارد وأقلام ودفتر
	Props.mug(self, _on_desk(_desk_a, 0.12, 0.2))
	Props.pen(self, _on_desk(_desk_a, 0.04, 0.1) + Vector3(0, 0.004, 0), 25.0, Color(0.1, 0.2, 0.6))
	Props.pen(self, _on_desk(_desk_a, 0.0, 0.14) + Vector3(0, 0.004, 0), -18.0, Color(0.7, 0.1, 0.08))
	Build.model(self, "notepads", _on_desk(_desk_a, -0.22, -0.28), 15.0, Vector3(0.2, 0.05, 0.28))
	Build.model(self, "micro", _on_desk(_desk_a, 0.34, 0.12), 200.0, Vector3(0.25, 0.4, 0.25))

	# رف معدني (عليه الفيوز)
	var sh := Vector3(-5.75, 0, -2.5)
	for x in [-0.55, 0.55]:
		for z in [-0.18, 0.18]:
			Build.box(self, Vector3(0.03, 1.8, 0.03), sh + Vector3(z, 0.9, x), metal, false)
	for y in [0.15, 0.6, 1.05, 1.5]:
		Build.box(self, Vector3(0.4, 0.025, 1.14), sh + Vector3(0, y, 0), metal)
	_cardboard(sh + Vector3(0, 0.3, -0.25), Vector3(0.32, 0.28, 0.4))
	_cardboard(sh + Vector3(0, 0.75, 0.3), Vector3(0.3, 0.26, 0.34))
	_cardboard(sh + Vector3(0, 1.62, 0.0), Vector3(0.34, 0.22, 0.5))

	# مكتبات ونباتات
	_bookshelf(Vector3(-1.4, 0, -3.78), 0)
	_bookshelf(Vector3(1.6, 0, -3.78), 0)
	_plant(Vector3(-0.5, 0, -3.6))
	_plant(Vector3(0.6, 0, -3.6))
	_plant(Vector3(-5.5, 0, 3.55))
	_plant(Vector3(2.6, 0, 3.6))

	# لافتات مطبوعة على لوحات معدنية (بدل نص عائم)
	Props.sign_plate(self, "الجهة (أ)", Vector3(-4.2, 2.3, 3.99), Vector2(1.3, 0.5), Color(0.1, 0.38, 0.36),
		Color(0.96, 0.96, 0.93), 130, "SECTOR A", Vector3(0, 180, 0))
	Props.sign_plate(self, "الجهة (ب)", Vector3(4.2, 2.3, 3.99), Vector2(1.3, 0.5), Color(0.66, 0.4, 0.06),
		Color(0.97, 0.96, 0.92), 130, "SECTOR B", Vector3(0, 180, 0))
	Props.sign_plate(self, "غرفة الألغاز 1 — المختبر", Vector3(-5.99, 2.3, 1.0), Vector2(1.5, 0.34),
		Color(0.16, 0.19, 0.23), Color(0.9, 0.9, 0.86), 90, "", Vector3(0, 90, 0))
	Props.sign_plate(self, "غرفة الألغاز 1 — المختبر", Vector3(5.99, 2.3, 1.0), Vector2(1.5, 0.34),
		Color(0.16, 0.19, 0.23), Color(0.9, 0.9, 0.86), 90, "", Vector3(0, -90, 0))

	# شاشتا المؤقت فوق الباب الزجاجي
	for side in [-1.0, 1.0]:
		var scr := Vector3(side * 0.08, 2.62, 2.3)
		Build.box(self, Vector3(0.02, 0.32, 0.8), scr, Build.mat("metal_dark"), false)
		var tl := Build.label3d(self, "00:00", scr + Vector3(side * 0.012, 0, 0), 120, Color(0.4, 1.0, 0.9),
			Vector3(0, side * 90.0, 0))
		_timer_label.append(tl)

	# طاولة + ملف (الجهة ب)
	_desk_b = _desk(Vector3(3.9, 0, 3.35), wood, metal)
	_chair(Vector3(3.8, 0, float(_desk_b["pos"].z) - float(_desk_b["size"].z) / 2.0 - 0.2), -10.0, dark)
	var cp := _on_desk(_desk_b, -0.27, -0.05)
	Build.box(self, Vector3(0.24, 0.012, 0.32), cp + Vector3(0, 0.006, 0), Build.mat("wood"), false, Vector3(0, -8, 0))
	Build.box(self, Vector3(0.21, 0.004, 0.28), cp + Vector3(0, 0.014, 0.01), Build.mat("paper"), false, Vector3(0, -8, 0))
	Build.box(self, Vector3(0.08, 0.02, 0.03), cp + Vector3(0, 0.02, -0.14), metal, false, Vector3(0, -8, 0))
	Build.interact_body(self, "clipboard", Vector3(0.36, 0.12, 0.42), cp + Vector3(0, 0.04, 0))
	_build_lab_table()
	# خزانة ملفات
	Build.box(self, Vector3(0.5, 1.3, 0.6), Vector3(5.65, 0.65, 3.6), Build.mat("metal_green"))
	for i in 3:
		Build.box(self, Vector3(0.44, 0.38, 0.01), Vector3(5.65, 0.25 + i * 0.42, 3.295), Build.mat("metal_green"), false)
		Build.box(self, Vector3(0.12, 0.03, 0.03), Vector3(5.65, 0.36 + i * 0.42, 3.28), metal, false)

	# أنابيب تحت السقف
	var pipe := Build.mat("metal")
	Build.cyl(self, 0.05, 12.0, Vector3(0, 2.82, 3.82), pipe, Vector3(0, 0, 90))
	Build.cyl(self, 0.035, 12.0, Vector3(0, 2.72, 3.85), Build.mat("metal_green"), Vector3(0, 0, 90))
	for x in [-5.0, -2.0, 1.0, 4.0]:
		Build.box(self, Vector3(0.04, 0.2, 0.2), Vector3(x, 2.88, 3.85), dark, false)

	# فتحات تهوية جدارية بمراوح تدور + مخارج تهوية سقفية
	for side in [-1.0, 1.0]:
		var vr := _wall_root(Vector3(side * 5.99, 2.4, -1.0), -side * 90.0)
		_fans.append(Props.wall_vent(vr))
	Props.ceiling_vent(self, Vector3(-3.0, 2.999, 0.2))
	Props.ceiling_vent(self, Vector3(3.0, 2.999, 0.2))

	# ساعة حائط تعمل
	var clk := _wall_root(Vector3(-2.5, 2.2, 3.995), 180)
	_clock = Props.wall_clock(clk)

	# لوحة تلميحات من الفلين
	var cb := _wall_root(Vector3(-0.9, 1.55, 3.99), 180)
	Props.corkboard(cb)
	Build.interact_body(self, "scratch", Vector3(1.08, 0.74, 0.15), Vector3(-0.9, 1.55, 3.93))

	# سماعة المشرف على الجدار الشمالي + كاميرتا مراقبة تدوران ببطء
	var spk := _wall_root(Vector3(0.1, 2.5, -3.995), 0)
	_speaker_led = Props.speaker(spk)
	_cams.append(Props.security_camera(self, Vector3(-5.75, 3.0, -3.75), 45.0))
	_cams.append(Props.security_camera(self, Vector3(5.75, 3.0, 3.75), -135.0))

	# كتابات مخيفة بالحبر الأحمر على الجدار الغربي بجانب الرف
	_scrawl("لا تثقوا به", Vector3(-5.985, 1.45, -3.3), Vector3(0, 90, 0), 84, 0.55)
	# سبورة وإسعافات وملصقات ومقابس (تفاصيل واقعية على الجدران)
	Props.whiteboard(_wall_root(Vector3(-5.99, 1.62, 2.6), 90))
	Props.first_aid(_wall_root(Vector3(5.99, 1.55, 2.3), -90))
	Props.safety_poster(_wall_root(Vector3(5.99, 1.95, 3.25), -90))
	var evac := _wall_root(Vector3(1.9, 1.75, 3.995), 180)
	evac.scale = Vector3.ONE * 1.45
	Props.evac_plan(evac)
	Props.outlet(_wall_root(Vector3(0.05, 0.4, -3.995), 0))
	Props.outlet(_wall_root(Vector3(-5.99, 0.4, -0.4), 90))
	Props.outlet(_wall_root(Vector3(5.99, 0.4, 1.4), -90))
	Props.light_switch(_wall_root(Vector3(-2.55, 1.25, -3.995), 0))
	Props.fire_alarm(_wall_root(Vector3(-2.2, 1.3, -3.995), 0))
	for sp in [Vector3(-1.5, 2.999, -2.4), Vector3(1.5, 2.999, -2.4), Vector3(-1.5, 2.999, 2.6), Vector3(1.5, 2.999, 2.6)]:
		Props.sprinkler(self, sp)
	# شريط تحذير أسود/أصفر عند أسفل الجدار الفاصل (منطقة ممنوع التخزين) وعلى مسار الباب المنزلق
	for tx in [-0.2, 0.2]:
		Build.tape(self, Vector3(tx, 0.011, -1.2), 5.6, 0.1)
		Build.tape(self, Vector3(tx, 0.011, 3.5), 1.0, 0.1)
	Build.tape(self, Vector3(0.0, 0.011, 2.3), 1.4, 0.12)

	# سلة مهملات ومعدات مختبر
	if not Build.model(self, "trash", Vector3(-0.6, 0, 3.6), 0.0, Vector3(0.4, 0.55, 0.4), true):
		Build.cyl(self, 0.16, 0.42, Vector3(-0.6, 0.21, 3.6), dark, Vector3.ZERO, true)
	# طفاية الحريق: مثبّتة على الجدار في حاملة معدنية حمراء، وليست ملقاة على الأرض
	var ext_y := 0.85
	Build.box(self, Vector3(0.3, 0.5, 0.02), Vector3(5.975, ext_y + 0.15, 2.3), Build.mat("red_plastic"), false)
	Build.model(self, "extinguisher", Vector3(5.85, ext_y, 2.3), 0.0, Vector3(0.25, 0.6, 0.25), true)
	Build.model(self, "cart", Vector3(5.1, 0, -3.4), 90.0, Vector3(0.9, 0.9, 0.5), true)
	_cardboard(Vector3(1.0, 0.18, 3.55), Vector3(0.5, 0.36, 0.4))
	_cardboard(Vector3(1.05, 0.48, 3.55), Vector3(0.36, 0.24, 0.3))

	# بقع اتساخ وتسرّب على الأرضية والسقف وتحت الأنابيب
	Build.stain(self, Vector3(-1.8, 0.005, -1.4), Vector2(1.8, 1.1), Vector3(-90, 0, 0), Color(0.02, 0.02, 0.02, 0.4))
	Build.stain(self, Vector3(2.4, 0.005, 0.9), Vector2(1.4, 1.0), Vector3(-90, 0, 12), Color(0.02, 0.02, 0.02, 0.35))
	Build.stain(self, Vector3(-3.4, 0.005, -3.2), Vector2(1.0, 0.8), Vector3(-90, 0, 0), Color(0.15, 0.03, 0.02, 0.3))
	Build.stain(self, Vector3(1.2, 2.998, -1.0), Vector2(2.2, 1.6), Vector3(90, 0, 0), Color(0.12, 0.09, 0.05, 0.28))
	Build.stain(self, Vector3(-3.6, 2.998, 2.8), Vector2(1.6, 1.2), Vector3(90, 0, 0), Color(0.12, 0.09, 0.05, 0.25))
	_build_dust()


## طاولة المختبر (الجهة ب): زجاجيات حقيقية بمحاليل ملونة، موقد بنزن، جهاز قياس، دفاتر وأقلام
func _build_lab_table() -> void:
	var d := _desk_b
	Props.test_tube_rack(self, _on_desk(d, 0.1, -0.2),
		[Color(0.9, 0.15, 0.1), Color(0.15, 0.4, 0.95), Color(0.2, 0.85, 0.35), Color(0.95, 0.8, 0.1), Color(0.6, 0.2, 0.8)])
	Props.flask(self, _on_desk(d, 0.33, 0.1), 0.05, 0.19, Color(0.2, 0.9, 0.4), 0.42)
	Props.flask(self, _on_desk(d, 0.24, 0.24), 0.042, 0.15, Color(0.95, 0.5, 0.1), 0.5)
	Props.beaker(self, _on_desk(d, 0.4, -0.12), 0.042, 0.11, Color(0.3, 0.6, 1.0), 0.6)
	Props.beaker(self, _on_desk(d, -0.06, 0.24), 0.034, 0.08, Color(0.9, 0.9, 0.3), 0.35)
	Props.petri_stack(self, _on_desk(d, -0.12, -0.22))
	Build.model(self, "bunsen", _on_desk(d, 0.02, 0.08), 20.0, Vector3(0.1, 0.17, 0.1))
	Build.model(self, "multimeter", _on_desk(d, 0.12, 0.25), 200.0, Vector3(0.2, 0.12, 0.14))
	Build.model(self, "notepads", _on_desk(d, -0.42, 0.28), 8.0, Vector3(0.2, 0.05, 0.28))
	Build.model(self, "stationery", _on_desk(d, -0.36, 0.0), 30.0, Vector3(0.22, 0.08, 0.16))
	Props.pen(self, _on_desk(d, -0.1, 0.12) + Vector3(0, 0.004, 0), 70.0, Color(0.05, 0.05, 0.07))
	Props.mug(self, _on_desk(d, 0.45, 0.28), Color(0.3, 0.38, 0.45))


## ذرات غبار طافية تعطي إحساس الهواء الراكد
func _build_dust() -> void:
	var p := CPUParticles3D.new()
	p.amount = 90 if App.quality > 0 else 30
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.position = Vector3(0, 1.5, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(5.8, 1.4, 3.8)
	p.direction = Vector3(0.2, 0.1, 0.1)
	p.spread = 180.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.01
	p.initial_velocity_max = 0.05
	var q := QuadMesh.new()
	q.size = Vector2(0.008, 0.008)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.95, 0.85, 0.2)
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)


func _desk(p: Vector3, wood: Material, metal: Material) -> Dictionary:
	var m := Build.model(self, "desk", p, 0.0, Vector3(2.0, 0.76, 1.1), true)
	if m:
		var sz: Vector3 = m.get_meta("size")
		return {"pos": p, "size": sz, "top": sz.y}
	# بديل مبني بالكود إن لم يتوفر النموذج
	Build.box(self, Vector3(1.4, 0.04, 0.7), p + Vector3(0, 0.76, 0), wood)
	for x in [-0.66, 0.66]:
		for z in [-0.31, 0.31]:
			Build.box(self, Vector3(0.04, 0.74, 0.04), p + Vector3(x, 0.37, z), metal, false)
	Build.box(self, Vector3(1.4, 0.74, 0.7), p + Vector3(0, 0.37, 0), metal).visible = false
	return {"pos": p, "size": Vector3(1.4, 0.78, 0.7), "top": 0.78}


func _chair(p: Vector3, yaw: float, mat: Material) -> void:
	if Build.model(self, "chair", p, yaw, Vector3(0.55, 0.95, 0.55), true):
		return
	var r := _wall_root(p, yaw)
	Build.box(r, Vector3(0.44, 0.04, 0.42), Vector3(0, 0.46, 0), mat)
	Build.box(r, Vector3(0.44, 0.42, 0.03), Vector3(0, 0.7, 0.2), mat, false, Vector3(-8, 0, 0))
	for x in [-0.2, 0.2]:
		for z in [-0.18, 0.18]:
			Build.cyl(r, 0.012, 0.46, Vector3(x, 0.23, z), Build.mat("metal"))


func _bookshelf(p: Vector3, yaw: float) -> void:
	if Build.model(self, "shelf", p + Vector3(0, 0, 0.1), yaw, Vector3(1.3, 1.95, 0.5), true):
		return
	var r := _wall_root(p, yaw)
	var wood := Build.mat("wood")
	Build.box(r, Vector3(1.2, 1.9, 0.36), Vector3(0, 0.95, 0), wood, true).visible = false
	Build.box(r, Vector3(1.2, 1.9, 0.03), Vector3(0, 0.95, -0.165), wood, false)
	for x in [-0.585, 0.585]:
		Build.box(r, Vector3(0.03, 1.9, 0.36), Vector3(x, 0.95, 0), wood, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p.x * 100)
	var colors := [Color(0.55, 0.15, 0.12), Color(0.12, 0.3, 0.5), Color(0.2, 0.45, 0.25), Color(0.75, 0.6, 0.2), Color(0.35, 0.2, 0.45)]
	for k in 5:
		var y := 0.04 + k * 0.45
		Build.box(r, Vector3(1.14, 0.03, 0.34), Vector3(0, y, 0), wood, false)
		if k == 4:
			continue
		var x := -0.54
		while x < 0.5:
			var w := rng.randf_range(0.03, 0.06)
			var h := rng.randf_range(0.24, 0.36)
			var m := StandardMaterial3D.new()
			m.albedo_color = colors[rng.randi() % colors.size()]
			m.roughness = 0.7
			Build.box(r, Vector3(w, h, 0.24), Vector3(x + w / 2.0, y + 0.015 + h / 2.0, 0.02), m, false)
			x += w + 0.004
			if rng.randf() < 0.08:
				x += 0.12


func _plant(p: Vector3) -> void:
	if Build.model(self, "plant", p, randf() * 360.0, Vector3(0.5, 1.0, 0.5), true):
		return
	var pot := StandardMaterial3D.new()
	pot.albedo_color = Color(0.72, 0.4, 0.25)
	pot.roughness = 0.8
	Build.cyl(self, 0.16, 0.34, p + Vector3(0, 0.17, 0), pot, Vector3.ZERO, true)
	Build.cyl(self, 0.15, 0.02, p + Vector3(0, 0.33, 0), Build.mat("rubber"))
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color(0.2, 0.45, 0.18)
	leaf.roughness = 0.6
	for k in 7:
		var a := TAU * k / 7.0
		var leaf_pos := p + Vector3(cos(a) * 0.12, 0.6 + (k % 3) * 0.12, sin(a) * 0.12)
		var mi := Build.sphere(self, 0.13, leaf_pos, leaf)
		mi.scale = Vector3(0.8, 1.4, 0.5)
		mi.rotation = Vector3(sin(a) * 0.5, -a, cos(a) * 0.5)


func _cardboard(p: Vector3, size: Vector3) -> void:
	if Build.model(self, "box", p - Vector3(0, size.y / 2.0, 0), randf_range(-15, 15), size, true):
		return
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.42, 0.28).darkened(randf() * 0.15)
	m.roughness = 0.95
	Build.box(self, size, p, m, true, Vector3(0, randf_range(-12, 12), 0))
	Build.box(self, Vector3(size.x * 1.01, 0.002, 0.05), p + Vector3(0, size.y / 2.0, 0),
		Build.emissive(Color(0.6, 0.55, 0.4), 0.0), false)
