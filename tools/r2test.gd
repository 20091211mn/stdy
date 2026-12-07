extends SceneTree
## اختبار محلي/CI سريع: يحمّل الغرفتين بدون رسم ويطبع الأزمنة والأخطاء.

func _initialize() -> void:
	root.set_meta("shots", true)
	_run()


func _run() -> void:
	await create_timer(0.5).timeout
	var t0 := Time.get_ticks_msec()
	root.get_node("Net").call("host_game", true)
	root.get_node("Net").call("start_game")
	await create_timer(2.0).timeout
	for i in 3:
		var g0 := Time.get_ticks_msec()
		await process_frame
		print("R2TEST r1 frame ", i, " ms=", Time.get_ticks_msec() - g0)
	print("R2TEST room1 loaded: ", current_scene.name, " t=", Time.get_ticks_msec() - t0)
	root.get_node("Net").call("goto_room2", 0.0)
	await create_timer(1.0).timeout
	print("R2TEST scene now: ", current_scene.name if current_scene else "null", " t=", Time.get_ticks_msec() - t0)
	await create_timer(4.0).timeout
	for i in 4:
		var f0 := Time.get_ticks_msec()
		await process_frame
		print("R2TEST frame ", i, " ms=", Time.get_ticks_msec() - f0)
	print("R2TEST after wait: ", current_scene.name if current_scene else "null", " t=", Time.get_ticks_msec() - t0)
	quit()
