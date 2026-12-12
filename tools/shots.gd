extends SceneTree
## يلتقط صوراً للقائمة والغرفة أثناء البناء على GitHub (لا يدخل في اللعبة).
## godot --rendering-method mobile -s tools/shots.gd -- <مجلد الإخراج>

var _out := "shots_out"
var _n := 0
var _game: Node
var _mode := "main" # main = القائمة والغرفة، chars = الشخصيات فقط (تُشغَّل منفصلة لأن تحميلها يتعطل أحياناً على CI)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		_mode = args[1]
	if args.size() > 2:
		_n = int(args[2])
	DirAccess.make_dir_recursive_absolute(_out)
	root.set_meta("shots", true)
	_run()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _snap(label: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	_n += 1
	var path := "%s/%02d_%s.jpg" % [_out, _n, label]
	var err := img.save_jpg(path, 0.9)
	print("SHOT ", path, " ", img.get_size(), " err=", err)


func _shot(label: String, from: Vector3, to: Vector3, fov := 68.0, show_hud := false) -> void:
	if not is_instance_valid(_game):
		return
	var cam := Camera3D.new()
	cam.fov = fov
	cam.near = 0.04
	_game.add_child(cam)
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	cam.current = true
	var h = _game.get("hud")
	if h:
		h.visible = show_hud
	await _wait(0.8)
	await _snap(label)
	cam.queue_free()


func _run() -> void:
	var net: Node = root.get_node("Net")
	await _wait(0.5)

	# --- القائمة
	change_scene_to_file("res://scenes/main_menu.tscn")
	await _wait(3.5)
	await _snap("menu")
	var menu: Node = current_scene
	var app: Node = root.get_node("App")
	app.set("quality", 2)
	if _mode == "main" and menu and menu.has_method("_show_settings"):
		menu.call("_show_rooms", "local")
		await _wait(1.3)
		await _snap("menu_rooms")
		menu.call("_show_rooms", "ip")
		await _wait(1.0)
		await _snap("menu_rooms_ip")
		var rh: Array = [{"ip": "192.168.43.1", "name": "عمر", "ts": Time.get_unix_time_from_system() - 5400.0},
			{"ip": "192.168.1.14", "name": "ليلى", "ts": Time.get_unix_time_from_system() - 200000.0}]
		app.set("recent_hosts", rh)
		menu.call("_show_friends")
		await _wait(1.2)
		await _snap("menu_friends")
		var st: Dictionary = app.get("stats")
		st["games"] = 14.0
		st["wins"] = 6.0
		st["play_time"] = 7260.0
		st["hosted"] = 5.0
		st["joined"] = 9.0
		app.set("best_time", 412.0)
		menu.call("_show_stats")
		await _wait(1.2)
		await _snap("menu_stats")
		var up: Dictionary = app.get("update")
		up["state"] = "available"
		up["tag"] = "v0.2.99"
		up["number"] = 99
		up["notes"] = "• قائمة جديدة بخط عربي واقعي\n• ظلال وأصوات أفضل\n• تحديثات من داخل اللعبة"
		menu.call("_show_settings")
		await _wait(1.3)
		await _snap("menu_settings")
		var sc = menu.get("_screen").get_parent()
		sc.scroll_vertical = 100000
		await _wait(0.6)
		await _snap("menu_settings_bottom")
		menu.call("_show_howto")
		await _wait(1.0)
		await _snap("menu_howto")

	if _mode == "chars" and menu and menu.has_method("_set_character"):
		for ci in [1, 3]:
			menu.call("_set_character", ci)
			await _wait(4.0)
			await _snap("menu_char%d" % (ci + 1))

	# --- الغرفة (تجربة فردية)
	net.call("host_game", true)
	net.call("start_game")
	await _wait(4.0)
	_game = current_scene
	if _game == null or _game.name != "Game" or _game.get("hud") == null:
		print("SHOT game scene not found or failed to load")
		quit(1)
		return

	if _mode == "chars":
		await _characters()
		print("SHOTS DONE ", _n)
		quit()
		return

	if _mode == "room2":
		await _room2()
		return

	# منظور اللاعب كما في الهاتف (مع الواجهة)
	var h = _game.get("hud")
	if h:
		h.visible = true
	await _wait(0.5)
	await _snap("player_view")
	await _wait(3.5)
	await _snap("player_tip")

	await _shot("desk_a_overview", Vector3(-1.0, 1.7, -3.3), Vector3(-4.5, 0.8, 3.2))
	await _shot("desk_a_close", Vector3(-3.3, 1.35, 2.1), Vector3(-4.5, 0.8, 3.25), 62.0)
	await _shot("desk_b_close", Vector3(2.9, 1.35, 2.1), Vector3(3.9, 0.8, 3.35), 62.0)
	await _shot("fusebox_empty", Vector3(4.7, 1.5, -2.0), Vector3(6.0, 1.45, -2.0), 60.0)
	await _shot("vent_a", Vector3(-4.2, 2.0, -1.0), Vector3(-6.0, 2.5, -1.0), 64.0)
	await _shot("clock_and_signs", Vector3(-2.2, 1.7, 0.4), Vector3(-2.2, 2.1, 4.0), 70.0)
	await _shot("levers_a", Vector3(-4.3, 1.3, 1.0), Vector3(-6.0, 1.3, 1.0), 60.0)
	await _shot("corkboard", Vector3(-0.9, 1.5, 2.3), Vector3(-0.9, 1.5, 4.0), 58.0)
	await _shot("room_b", Vector3(0.9, 1.7, -3.3), Vector3(4.6, 1.0, 2.6))
	await _shot("exit_door", Vector3(-3.5, 1.6, -0.9), Vector3(-3.5, 1.4, -4.0), 66.0)
	await _shot("keypad", Vector3(3.6, 1.4, -2.6), Vector3(3.6, 1.38, -4.0), 58.0)

	await _shot("whiteboard", Vector3(-4.3, 1.6, 1.6), Vector3(-6.0, 1.6, 2.6), 62.0)
	await _shot("east_wall", Vector3(4.2, 1.6, 2.9), Vector3(6.0, 1.7, 2.8), 70.0)
	await _shot("evac_plan", Vector3(1.9, 1.6, 1.9), Vector3(1.9, 1.75, 4.0), 60.0)
	await _shot("north_wall", Vector3(-1.0, 1.4, -1.6), Vector3(-2.6, 1.2, -4.0), 62.0)
	await _shot("hatch", Vector3(-1.3, 1.4, -0.7), Vector3(0.0, 1.2, 0.0), 66.0)
	await _shot("door_close", Vector3(-3.5, 1.5, -2.1), Vector3(-3.5, 1.3, -4.0), 62.0)
	await _shot("tape_floor", Vector3(-1.7, 1.5, -2.6), Vector3(0.0, 0.0, -0.4), 62.0)
	await _shot("own_shadow", Vector3(-3.0, 1.62, 0.8), Vector3(-3.0, 0.0, 1.5), 72.0)

	var hh = _game.get("hud")
	hh.call("say", "هنا المشرف. الصندوق الأحمر يحتاج فيوزاً... ابحثوا جيداً.")
	await _wait(1.8)
	await _shot("intercom", Vector3(-1.0, 1.7, -3.3), Vector3(-4.5, 0.8, 3.2), 68.0, true)
	_game.get("hud").call("toggle_pause")
	await _shot("pause_menu", Vector3(-1.0, 1.7, -3.3), Vector3(-4.5, 0.8, 3.2), 68.0, true)
	_game.get("hud").call("toggle_pause")

	# --- بعد تركيب الفيوز
	_game.call("_put", "fuse", "box")
	_game.call("_put", "power", true)
	await _wait(2.5)
	await _shot("fusebox_powered", Vector3(4.7, 1.5, -2.0), Vector3(6.0, 1.45, -2.0), 60.0)
	await _shot("room_powered", Vector3(0.9, 1.7, -3.3), Vector3(4.6, 1.0, 2.6))
	_game.call("_put", "exit", true)
	await _wait(3.2)
	await _shot("door_open", Vector3(-3.5, 1.5, -1.6), Vector3(-3.5, 1.4, -4.6), 66.0)

	# --- الباب الثقيل المؤدي إلى الغرفة 2
	await _shot("door2_closed", Vector3(-3.5, 1.55, -4.6), Vector3(-3.5, 1.3, -7.0), 62.0)
	await _shot("door2_wheel", Vector3(-3.5, 1.4, -5.9), Vector3(-3.5, 1.2, -7.0), 50.0)
	_game.call("_put", "done", true)
	await _wait(6.5)
	await _shot("door2_open", Vector3(-3.5, 1.5, -5.0), Vector3(-3.5, 1.2, -9.5), 66.0)
	await _shot("airlock", Vector3(-3.5, 1.6, -7.4), Vector3(-3.5, 1.2, -10.4), 70.0)

	print("SHOTS DONE ", _n)
	quit()


func _room2() -> void:
	var net: Node = root.get_node("Net")
	# --- الغرفة 2: المكتبة
	net.call("goto_room2", 0.0)
	var t0 := Time.get_ticks_msec()
	for i in 12:
		await _wait(2.0)
		print("R2WAIT ", i, " frames=", Engine.get_frames_drawn(), " ms=", Time.get_ticks_msec() - t0,
			" scene=", current_scene.name if current_scene else "null")
		if current_scene and current_scene.name == "Room2" and i >= 2:
			break
	_game = current_scene
	if _game == null or _game.name != "Room2" or _game.get("hud") == null:
		print("SHOT room2 scene not found or failed to load")
		quit(1)
		return
	var h2 = _game.get("hud")
	h2.visible = true
	await _wait(1.0)
	await _snap("r2_player_view")
	await _shot("r2_hall", Vector3(0.0, 1.7, 4.8), Vector3(0.0, 1.3, -1.5), 70.0)
	await _shot("r2_table", Vector3(-1.4, 1.5, 3.7), Vector3(0.0, 0.8, 2.3), 58.0)
	await _shot("r2_table_far", Vector3(3.5, 1.7, 4.6), Vector3(-0.5, 1.0, 1.8), 66.0)
	await _shot("r2_grille", Vector3(0.0, 1.6, 0.9), Vector3(0.0, 1.6, -3.0), 66.0)
	await _shot("r2_archive", Vector3(0.0, 1.7, -2.0), Vector3(-1.2, 1.3, -5.0), 74.0)
	await _shot("r2_clock", Vector3(-0.3, 1.6, -3.3), Vector3(-0.3, 1.45, -5.4), 52.0)
	await _shot("r2_fireplace", Vector3(-1.9, 1.7, -2.8), Vector3(-1.9, 2.0, -5.4), 58.0)
	await _shot("r2_books", Vector3(-3.9, 1.5, -3.2), Vector3(-3.95, 1.4, -5.3), 50.0)
	await _shot("r2_window_moon", Vector3(-3.6, 1.6, 2.6), Vector3(-6.9, 1.6, 0.9), 68.0)
	await _shot("r2_tapestry", Vector3(-4.0, 1.6, 3.3), Vector3(-7.0, 1.75, 3.3), 60.0)
	await _shot("r2_door_in", Vector3(0.0, 1.6, 2.6), Vector3(0.0, 1.5, 5.5), 62.0)
	# المصباح فوق البنفسجي في يد اللاعب: يكشف الرموز والوقت المخفي
	# (في اللعب الفعلي يتطلب تصويب الشعاع فعلياً؛ هنا نفرض الكشف يدوياً لأغراض التحقق البصري فقط)
	_game.call("_put", "uv", "p1")
	_game.call("_debug_set_force_uv_reveal", true)
	await _wait(1.2)
	await _shot("r2_uv_tapestry", Vector3(-4.0, 1.6, 3.3), Vector3(-7.0, 1.75, 3.3), 60.0)
	await _shot("r2_uv_clock", Vector3(3.6, 1.6, 3.3), Vector3(7.0, 1.75, 3.3), 60.0)
	_game.call("_debug_set_force_uv_reveal", false)
	_game.call("_put", "uv", "stand")
	# بعد حل اللغز الأول: ترتفع الشبكة
	_game.call("_put", "bseq", [0, 1, 2])
	await _wait(0.6)
	await _shot("r2_books_pulled", Vector3(-3.9, 1.5, -3.2), Vector3(-3.95, 1.4, -5.3), 50.0)
	_game.call("_put", "bseq", [])
	_game.call("_put", "bdone", true)
	_game.call("_put", "gate", true)
	await _wait(4.0)
	await _shot("r2_gate_open", Vector3(0.0, 1.6, 1.0), Vector3(0.0, 1.6, -3.0), 66.0)
	_game.call("_put", "plates", 3)
	_game.call("_put", "case", true)
	await _wait(3.0)
	await _shot("r2_plate", Vector3(-3.2, 1.7, 2.4), Vector3(-5.6, 0.0, 1.0), 56.0)
	await _shot("r2_case_open", Vector3(0.0, 1.6, -2.0), Vector3(0.0, 0.9, -3.6), 46.0)
	_game.call("_put", "key", "used")
	_game.call("_put", "cdoor", true)
	await _wait(3.0)
	await _shot("r2_clock_open", Vector3(-0.3, 1.3, -3.2), Vector3(-0.3, 0.9, -5.4), 48.0)
	var tc: Array = _game.get("state")["tcode"]
	_game.call("_put", "hh", int(tc[0]))
	_game.call("_put", "mm", int(tc[1]))
	_game.call("_put", "secret", true)
	await _wait(12.0)
	await _shot("r2_secret_open", Vector3(3.0, 1.6, -2.4), Vector3(4.4, 1.3, -6.5), 70.0)
	await _shot("r2_corridor", Vector3(4.2, 1.6, -5.2), Vector3(4.2, 1.2, -9.3), 66.0)
	_game.call("_put", "done", true)
	await _wait(2.5)
	await _shot("r2_end", Vector3(0.0, 1.7, 4.8), Vector3(0.0, 1.3, -1.5), 70.0, true)

	print("SHOTS DONE ", _n)
	quit()


func _characters() -> void:
	# الشخصيات الأربع: وقوف ومشي
	var cm = load("res://scripts/character_model.gd")
	var line := []
	for i in 4:
		var m = cm.new()
		_game.add_child(m)
		m.position = Vector3(-4.5 + i * 0.95, 0, -1.2)
		m.rotation.y = PI
		m.setup(i)
		var spd := 2.3 if i % 2 == 1 else 0.0
		for k in 14:
			m.animate(0.04, spd)
		line.append(m)
	await _shot("characters", Vector3(-3.0, 1.5, 2.0), Vector3(-3.0, 0.95, -1.2), 54.0)
	await _shot("characters_close", Vector3(-3.6, 1.55, 0.2), Vector3(-3.6, 1.55, -1.2), 40.0)
	for m in line:
		m.queue_free()

