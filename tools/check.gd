extends SceneTree
## يحمّل كل سكربتات اللعبة لإظهار أخطاء الصياغة والأنواع مبكراً على CI (قبل التقاط الصور).


func _initialize() -> void:
	var bad := 0
	for dir_path in ["res://scripts", "res://tools"]:
		var d := DirAccess.open(dir_path)
		if d == null:
			continue
		for f in d.get_files():
			if not f.ends_with(".gd"):
				continue
			var path: String = dir_path + "/" + f
			var s = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
			if s == null:
				bad += 1
				print("CHECK FAIL ", path)
	print("CHECK DONE bad=", bad)
	quit(1 if bad > 0 else 0)
