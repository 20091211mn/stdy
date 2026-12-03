extends RefCounted
## عناصر ديكور مفصّلة للغرفة: ساعة، لوحة كهرباء بباب، تهوية بمروحة، لافتات،
## لوحة فلين، رافعة، كاميرا مراقبة، سماعة المشرف.
## كل دالة تبني داخل «جذر جدار» محلي: +Z يخرج من الجدار نحو الغرفة، و +Y للأعلى.

const Build := preload("res://scripts/build.gd")

static var _dial: ImageTexture


static func _mat(color: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


static func _node(parent: Node3D, pos: Vector3, rot_deg := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees = rot_deg
	parent.add_child(n)
	return n


## إطار مستطيل من أربعة أضلاع (بروز d)
static func _frame(parent: Node3D, w: float, h: float, t: float, d: float, z: float, m: Material) -> void:
	Build.box(parent, Vector3(w, t, d), Vector3(0, h / 2.0 - t / 2.0, z), m, false)
	Build.box(parent, Vector3(w, t, d), Vector3(0, -h / 2.0 + t / 2.0, z), m, false)
	Build.box(parent, Vector3(t, h - 2.0 * t, d), Vector3(w / 2.0 - t / 2.0, 0, z), m, false)
	Build.box(parent, Vector3(t, h - 2.0 * t, d), Vector3(-w / 2.0 + t / 2.0, 0, z), m, false)


static func _screws(parent: Node3D, w: float, h: float, inset: float, z: float) -> void:
	var m := Build.mat("metal")
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			Build.cyl(parent, 0.007, 0.006, Vector3(sx * (w / 2.0 - inset), sy * (h / 2.0 - inset), z), m,
				Vector3(90, 0, 0), false, 8)


# ------------------------------------------------------------------ لافتات

## لافتة معدنية مطلية بنص مطبوع (بدل نص عائم على الجدار)
static func sign_plate(parent: Node3D, text: String, pos: Vector3, size: Vector2, bg: Color, fg: Color,
		font_px := 80, sub := "", rot_deg := Vector3.ZERO) -> Node3D:
	var root := _node(parent, pos, rot_deg)
	Build.box(root, Vector3(size.x, size.y, 0.014), Vector3(0, 0, 0.007), _mat(bg, 0.55, 0.15), false)
	_frame(root, size.x, size.y, 0.014, 0.022, 0.011, _mat(bg.darkened(0.45), 0.5, 0.25))
	_screws(root, size.x, size.y, 0.032, 0.016)
	var ty := 0.0 if sub == "" else size.y * 0.1
	Build.label3d(root, text, Vector3(0, ty, 0.0155), font_px, fg, Vector3.ZERO, true, 0.0016)
	if sub != "":
		Build.label3d(root, sub, Vector3(0, -size.y * 0.27, 0.0155), int(font_px * 0.4), fg.darkened(0.12),
			Vector3.ZERO, true, 0.0016)
	return root


# ------------------------------------------------------------------ الساعة

static func _dial_texture() -> ImageTexture:
	if _dial:
		return _dial
	var sz := 256
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := sz / 2.0
	for y in sz:
		for x in sz:
			var d := Vector2(x + 0.5 - half, y + 0.5 - half)
			var r := d.length() / half
			var col := Color(0, 0, 0, 0)
			if r <= 1.0:
				col = Color(0.93, 0.91, 0.84, 1.0)
				col = col.darkened(clampf((r - 0.5) * 0.4, 0.0, 0.2))
				var deg := rad_to_deg(fposmod(atan2(d.x, -d.y), TAU))
				var hf := deg / 30.0
				var hd := absf(hf - roundf(hf)) * 30.0
				var arc_px := r * half * deg_to_rad(hd)
				var major := int(roundf(hf)) % 3 == 0
				if r > 0.76 and r < 0.93 and arc_px < (4.2 if major else 2.2) and (major or r > 0.82):
					col = Color(0.06, 0.06, 0.07)
				else:
					var md := absf(deg / 6.0 - roundf(deg / 6.0)) * 6.0
					var marc := r * half * deg_to_rad(md)
					if r > 0.88 and r < 0.93 and marc < 0.9:
						col = Color(0.25, 0.25, 0.25)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	_dial = ImageTexture.create_from_image(img)
	return _dial


static func _hand(parent: Node3D, m: Material, length: float, w: float, tail: float, z: float) -> Node3D:
	var pivot := _node(parent, Vector3(0, 0, z))
	var pts := PackedVector2Array([Vector2(-w, tail), Vector2(-w * 0.3, -length), Vector2(w * 0.3, -length), Vector2(w, tail)])
	var mi := MeshInstance3D.new()
	mi.mesh = Build.poly_mesh(pts, 1.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi)
	return pivot


## ساعة حائط: وجه برقم/علامات، إطار، ثلاثة عقارب. تعيد {hour, min, sec}.
static func wall_clock(parent: Node3D) -> Dictionary:
	var plastic := Build.mat("plastic")
	Build.cyl(parent, 0.205, 0.03, Vector3(0, 0, 0.015), plastic, Vector3(90, 0, 0), false, 32)
	var face := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.4, 0.4)
	face.mesh = q
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = _dial_texture()
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	fm.alpha_scissor_threshold = 0.5
	fm.roughness = 0.45
	face.material_override = fm
	face.position = Vector3(0, 0, 0.0305)
	parent.add_child(face)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.182
	tm.outer_radius = 0.212
	tm.rings = 40
	tm.ring_segments = 10
	ring.mesh = tm
	ring.material_override = plastic
	ring.rotation_degrees = Vector3(90, 0, 0)
	ring.position = Vector3(0, 0, 0.034)
	parent.add_child(ring)

	var hm := _mat(Color(0.04, 0.04, 0.05), 0.45)
	hm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var sm := _mat(Color(0.8, 0.07, 0.04), 0.4)
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var hour := _hand(parent, hm, 0.095, 0.011, 0.025, 0.036)
	var minute := _hand(parent, hm, 0.15, 0.008, 0.03, 0.039)
	var sec := _hand(parent, sm, 0.165, 0.003, 0.05, 0.042)
	Build.sphere(parent, 0.012, Vector3(0, 0, 0.044), sm)
	return {"hour": hour, "min": minute, "sec": sec}


# ------------------------------------------------------------------ التهوية

## فتحة تهوية جدارية: إطار مطلي، شرائح مائلة، مروحة تدور خلفها. تعيد عقدة المروحة.
static func wall_vent(parent: Node3D, w := 0.72, h := 0.46) -> Node3D:
	var paint := _mat(Color(0.7, 0.71, 0.7), 0.5, 0.2)
	var dark := _mat(Color(0.012, 0.012, 0.016), 0.95)
	var t := 0.045
	_frame(parent, w, h, t, 0.05, 0.025, paint)
	Build.box(parent, Vector3(w - 2.0 * t, h - 2.0 * t, 0.01), Vector3(0, 0, 0.01), dark, false)
	# حلقة غلاف المروحة
	var housing := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.15
	tm.outer_radius = 0.172
	tm.rings = 28
	tm.ring_segments = 6
	housing.mesh = tm
	housing.material_override = _mat(Color(0.3, 0.31, 0.33), 0.5, 0.3)
	housing.rotation_degrees = Vector3(90, 0, 0)
	housing.position = Vector3(0, 0, 0.022)
	parent.add_child(housing)
	var fan := _node(parent, Vector3(0, 0, 0.026))
	var blade_m := _mat(Color(0.34, 0.35, 0.37), 0.5, 0.3)
	for k in 5:
		var arm := _node(fan, Vector3.ZERO, Vector3(0, 0, k * 72.0))
		Build.box(arm, Vector3(0.1, 0.045, 0.004), Vector3(0.075, 0, 0), blade_m, false, Vector3(28, 0, 0))
	Build.cyl(fan, 0.028, 0.02, Vector3.ZERO, _mat(Color(0.18, 0.18, 0.2), 0.5, 0.4), Vector3(90, 0, 0), false, 14)
	# شرائح مائلة أمام المروحة
	var inner_h := h - 2.0 * t
	var n := 6
	for k in n:
		var y := -inner_h / 2.0 + (k + 0.5) * inner_h / n
		Build.box(parent, Vector3(w - 2.0 * t, 0.014, 0.034), Vector3(0, y, 0.048), paint, false, Vector3(-38, 0, 0))
	_screws(parent, w, h, 0.02, 0.052)
	# أثر رطوبة/اتساخ تحت الفتحة
	Build.stain(parent, Vector3(0, -h / 2.0 - 0.18, 0.004), Vector2(0.95, 0.55), Vector3.ZERO, Color(0.05, 0.04, 0.03, 0.42))
	return fan


## مخرج تهوية سقفي (يُبنى حول (0,0,0) والوجه نحو الأسفل)
static func ceiling_vent(parent: Node3D, pos: Vector3, size := 0.62) -> void:
	var root := _node(parent, pos)
	var paint := _mat(Color(0.72, 0.72, 0.7), 0.5, 0.15)
	var dark := _mat(Color(0.012, 0.012, 0.016), 0.95)
	Build.box(root, Vector3(size, 0.01, size), Vector3(0, -0.004, 0), dark, false)
	Build.box(root, Vector3(size, 0.03, 0.035), Vector3(0, -0.015, size / 2.0 - 0.0175), paint, false)
	Build.box(root, Vector3(size, 0.03, 0.035), Vector3(0, -0.015, -size / 2.0 + 0.0175), paint, false)
	Build.box(root, Vector3(0.035, 0.03, size), Vector3(size / 2.0 - 0.0175, -0.015, 0), paint, false)
	Build.box(root, Vector3(0.035, 0.03, size), Vector3(-size / 2.0 + 0.0175, -0.015, 0), paint, false)
	for k in 7:
		var x := -size / 2.0 + 0.06 + k * (size - 0.12) / 6.0
		Build.box(root, Vector3(0.012, 0.026, size - 0.07), Vector3(x, -0.018, 0), paint, false, Vector3(0, 0, 28))
	Build.stain(root, Vector3(0, -0.03, 0), Vector2(1.5, 1.5), Vector3(90, 0, 0), Color(0.05, 0.04, 0.03, 0.3))


# ------------------------------------------------------------------ لوحة الكهرباء

## صندوق قواطع حقيقي: هيكل بجوانب وخلفية، لوحة تركيب داخلية، قواطع بمقابض، مكان فيوز فارغ
## بمشبكين، أسلاك، مصباح حالة، وباب بمفصلة على الحافة اليسرى (متصل بالصندوق).
## يعيد {door, toggles, led, slot, door_open, door_body}
static func fuse_box(parent: Node3D) -> Dictionary:
	var W := 0.5
	var H := 0.66
	var D := 0.11
	var T := 0.014
	var body := _mat(Color(0.42, 0.5, 0.47), 0.5, 0.3)
	var inner := _mat(Color(0.1, 0.1, 0.115), 0.7, 0.2)
	var plastic := Build.mat("plastic")
	var chrome := Build.mat("metal")
	# الهيكل
	Build.box(parent, Vector3(W, H, T), Vector3(0, 0, T / 2.0), body, false)
	Build.box(parent, Vector3(T, H, D), Vector3(-W / 2.0 + T / 2.0, 0, D / 2.0), body, false)
	Build.box(parent, Vector3(T, H, D), Vector3(W / 2.0 - T / 2.0, 0, D / 2.0), body, false)
	Build.box(parent, Vector3(W, T, D), Vector3(0, H / 2.0 - T / 2.0, D / 2.0), body, false)
	Build.box(parent, Vector3(W, T, D), Vector3(0, -H / 2.0 + T / 2.0, D / 2.0), body, false)
	Build.box(parent, Vector3(W - 0.05, H - 0.05, 0.006), Vector3(0, 0, T + 0.003), inner, false)

	# حامل الفيوز الفارغ (أعلى اللوحة)
	var slot_y := 0.15
	Build.box(parent, Vector3(0.26, 0.09, 0.03), Vector3(0, slot_y, 0.035), plastic, false)
	for sx in [-1.0, 1.0]:
		Build.box(parent, Vector3(0.024, 0.075, 0.04), Vector3(sx * 0.088, slot_y, 0.07), chrome, false)
		Build.box(parent, Vector3(0.008, 0.075, 0.02), Vector3(sx * 0.079, slot_y, 0.088), chrome, false, Vector3(0, sx * 18.0, 0))
	Build.label3d(parent, "F1 — 30A", Vector3(0, slot_y + 0.068, 0.052), 34, Color(0.95, 0.8, 0.2),
		Vector3.ZERO, false, 0.0013)
	# شريط سكة DIN وقواطع
	Build.box(parent, Vector3(0.44, 0.024, 0.01), Vector3(0, -0.06, T + 0.011), chrome, false)
	var toggles: Array = []
	for i in 4:
		var x := -0.15 + i * 0.1
		Build.box(parent, Vector3(0.078, 0.12, 0.05), Vector3(x, -0.06, T + 0.031), Build.mat("plastic_light"), false)
		Build.box(parent, Vector3(0.05, 0.012, 0.008), Vector3(x, -0.06, T + 0.058), plastic, false)
		var tg := _node(parent, Vector3(x, -0.06, T + 0.063))
		Build.box(tg, Vector3(0.022, 0.04, 0.022), Vector3(0, 0, 0.0), plastic, false)
		tg.position.y = -0.06 + (0.028 if i > 0 else -0.028)
		toggles.append(tg)
	# أسلاك ملوّنة تنزل من القواطع وتخرج من أسفل الصندوق
	var wires := [Color(0.75, 0.08, 0.06), Color(0.1, 0.2, 0.7), Color(0.9, 0.75, 0.1), Color(0.05, 0.05, 0.05), Color(0.1, 0.5, 0.2)]
	for i in 5:
		var wx := -0.17 + i * 0.085
		Build.cyl(parent, 0.0075, 0.2, Vector3(wx, -0.23, 0.028), _mat(wires[i], 0.6), Vector3.ZERO, false, 6)
	# مصباح الحالة
	var led := Build.emissive(Color(0.95, 0.1, 0.05), 2.5)
	Build.cyl(parent, 0.02, 0.012, Vector3(0.185, 0.275, 0.026), plastic, Vector3(90, 0, 0), false, 12)
	Build.sphere(parent, 0.014, Vector3(0.185, 0.275, 0.036), led)
	Build.label3d(parent, "POWER", Vector3(0.185, 0.238, 0.022), 20, Color(0.8, 0.8, 0.78), Vector3.ZERO, false, 0.0011)

	# الباب: مفصّلة على الحافة اليسرى، مفتوح قليلاً
	var door := _node(parent, Vector3(-W / 2.0, 0, D))
	Build.box(door, Vector3(W - 0.004, H - 0.004, 0.012), Vector3(W / 2.0, 0, 0.006), body, false)
	_frame(door, W - 0.02, H - 0.02, 0.012, 0.006, 0.014, _mat(Color(0.34, 0.4, 0.38), 0.5, 0.3))
	Build.box(door, Vector3(0.022, 0.09, 0.02), Vector3(W - 0.04, 0, 0.022), chrome, false)
	Build.cyl(door, 0.012, 0.014, Vector3(0.0, H / 2.0 - 0.07, 0.006), chrome, Vector3(0, 0, 0), false, 8)
	Build.cyl(door, 0.012, 0.014, Vector3(0.0, -H / 2.0 + 0.07, 0.006), chrome, Vector3(0, 0, 0), false, 8)
	# ملصق داخل الباب (يواجه الغرفة عند الفتح)
	var sticker := _node(door, Vector3(W / 2.0, 0.02, -0.0015), Vector3(0, 180, 0))
	Build.box(sticker, Vector3(0.34, 0.44, 0.002), Vector3(0, 0, -0.001), _mat(Color(0.86, 0.84, 0.74), 0.9), false)
	Build.label3d(sticker, "مخطط الدوائر", Vector3(0, 0.17, 0.0005), 36, Color(0.12, 0.12, 0.15), Vector3.ZERO, true, 0.0012)
	Build.label3d(sticker, "الفيوز الرئيسي\n٣٠ أمبير\nالإنارة\nباب الحاجز\nاحتياط", Vector3(0, -0.02, 0.0005),
		26, Color(0.15, 0.15, 0.18), Vector3.ZERO, true, 0.0012)
	var door_open := deg_to_rad(-102.0)
	door.rotation.y = door_open
	# جسم تفاعل للباب (يُلمس كما يُلمس الصندوق)
	var dbody := Build.interact_body(door, "fusebox", Vector3(W, H, 0.05), Vector3(W / 2.0, 0, 0.01))

	# لافتة خطر فوق الصندوق
	sign_plate(parent, "خطر — كهرباء", Vector3(0, H / 2.0 + 0.1, 0.0), Vector2(0.36, 0.1), Color(0.88, 0.66, 0.06),
		Color(0.06, 0.05, 0.04), 22)
	return {"door": door, "toggles": toggles, "led": led, "slot": Vector3(0, slot_y, 0.076),
		"door_open": door_open, "door_body": dbody}


# ------------------------------------------------------------------ الرافعة

## لوحة رافعة من الألمنيوم بإطار تحذيري. تعيد {pivot, lamp}
static func lever_panel(parent: Node3D, tag: String) -> Dictionary:
	var al := Build.mat("aluminum")
	var yel := Build.mat("yellow")
	var dark := Build.mat("metal_dark")
	Build.box(parent, Vector3(0.32, 0.64, 0.025), Vector3(0, 0, 0.0125), al, false)
	_frame(parent, 0.32, 0.64, 0.016, 0.012, 0.027, yel)
	_screws(parent, 0.32, 0.64, 0.045, 0.027)
	# مجرى الرافعة
	Build.box(parent, Vector3(0.05, 0.4, 0.01), Vector3(0, -0.02, 0.027), Build.mat("plastic"), false)
	Build.label3d(parent, "أعلى", Vector3(0.095, 0.17, 0.0275), 30, Color(0.08, 0.08, 0.1), Vector3.ZERO, true, 0.0011)
	Build.label3d(parent, "أسفل", Vector3(0.095, -0.17, 0.0275), 30, Color(0.08, 0.08, 0.1), Vector3.ZERO, true, 0.0011)
	Build.label3d(parent, tag, Vector3(0, -0.285, 0.0275), 32, Color(0.5, 0.05, 0.04), Vector3.ZERO, true, 0.0011)
	# محور وذراع
	Build.cyl(parent, 0.034, 0.03, Vector3(0, 0, 0.04), dark, Vector3(90, 0, 0), false, 16)
	var pivot := _node(parent, Vector3(0, 0, 0.056))
	pivot.rotation.x = 0.55
	Build.cyl(pivot, 0.018, 0.32, Vector3(0, 0.16, 0), Build.mat("metal"), Vector3.ZERO, false, 12)
	Build.sphere(pivot, 0.04, Vector3(0, 0.33, 0), Build.mat("red_plastic"))
	# مصباح الحالة
	var lamp := Build.emissive(Color(1, 0.4, 0.05), 1.5)
	Build.cyl(parent, 0.032, 0.02, Vector3(0, 0.375, 0.02), dark, Vector3(90, 0, 0), false, 14)
	Build.sphere(parent, 0.026, Vector3(0, 0.375, 0.03), lamp)
	return {"pivot": pivot, "lamp": lamp}


# ------------------------------------------------------------------ لوحة الفلين

static func corkboard(parent: Node3D) -> void:
	var w := 1.0
	var h := 0.66
	var wood := Build.mat("wood")
	Build.box(parent, Vector3(w, h, 0.014), Vector3(0, 0, 0.007), Build.mat("cork"), false)
	_frame(parent, w + 0.07, h + 0.07, 0.04, 0.034, 0.017, wood)
	var paper := _mat(Color(0.88, 0.86, 0.78), 0.9)
	var sticky := _mat(Color(0.93, 0.84, 0.4), 0.9)
	var pale := _mat(Color(0.8, 0.84, 0.88), 0.9)
	var ink := Color(0.1, 0.1, 0.14)
	var pin_r := _mat(Color(0.75, 0.08, 0.06), 0.3)
	var pin_b := _mat(Color(0.1, 0.25, 0.7), 0.3)
	# ورقة التلميحات الرئيسية
	var s1 := _node(parent, Vector3(-0.27, 0.0, 0.016), Vector3(0, 0, 2.5))
	Build.box(s1, Vector3(0.3, 0.42, 0.003), Vector3(0, 0, 0.0015), paper, false)
	Build.label3d(s1, "تلميحات", Vector3(0, 0.165, 0.004), 56, ink, Vector3.ZERO, true, 0.0011)
	Build.label3d(s1, "• صِف ما تراه\n• العدد والترتيب\n• اسأل زميلك", Vector3(0, 0.03, 0.004), 38, ink,
		Vector3.ZERO, true, 0.0011)
	Build.sphere(s1, 0.013, Vector3(0, 0.2, 0.008), pin_r)
	# ورقة لاصقة صفراء
	var s2 := _node(parent, Vector3(0.06, 0.13, 0.016), Vector3(0, 0, -5.0))
	Build.box(s2, Vector3(0.2, 0.2, 0.003), Vector3(0, 0, 0.0015), sticky, false)
	Build.label3d(s2, "المشرف\nيراقبنا", Vector3(0, 0.0, 0.004), 42, Color(0.45, 0.05, 0.04), Vector3.ZERO, true, 0.0011)
	Build.sphere(s2, 0.011, Vector3(0, 0.085, 0.008), pin_b)
	# ورقة ثالثة
	var s3 := _node(parent, Vector3(0.3, -0.07, 0.016), Vector3(0, 0, 5.5))
	Build.box(s3, Vector3(0.24, 0.32, 0.003), Vector3(0, 0, 0.0015), pale, false)
	Build.label3d(s3, "كنتُ هنا\nمن قبل؟", Vector3(0, 0.02, 0.004), 40, ink, Vector3.ZERO, true, 0.0011)
	Build.sphere(s3, 0.012, Vector3(0, 0.15, 0.008), pin_r)
	# ورقة صغيرة مائلة
	var s4 := _node(parent, Vector3(0.08, -0.2, 0.016), Vector3(0, 0, -9.0))
	Build.box(s4, Vector3(0.18, 0.12, 0.003), Vector3(0, 0, 0.0015), paper, false)
	Build.label3d(s4, "الباب ليس\nالمخرج", Vector3(0, 0.0, 0.004), 34, ink, Vector3.ZERO, true, 0.0011)
	Build.sphere(s4, 0.01, Vector3(0, 0.05, 0.008), pin_b)


# ------------------------------------------------------------------ كاميرا مراقبة

## كاميرا مراقبة سقفية تدور ببطء. تعيد {pan, led}. الجذر: نقطة التثبيت على الزاوية.
static func security_camera(parent: Node3D, pos: Vector3, yaw_deg: float) -> Dictionary:
	var root := _node(parent, pos, Vector3(0, yaw_deg, 0))
	var grey := _mat(Color(0.72, 0.73, 0.73), 0.45, 0.2)
	var dark := Build.mat("plastic")
	Build.box(root, Vector3(0.16, 0.025, 0.16), Vector3(0, 0, 0), grey, false)
	Build.cyl(root, 0.025, 0.12, Vector3(0, -0.06, 0), dark, Vector3.ZERO, false, 10)
	var pan := _node(root, Vector3(0, -0.12, 0))
	Build.box(pan, Vector3(0.1, 0.1, 0.26), Vector3(0, -0.04, 0.08), grey, false, Vector3(12, 0, 0))
	Build.cyl(pan, 0.042, 0.06, Vector3(0, -0.06, 0.225), dark, Vector3(78, 0, 0), false, 14)
	Build.sphere(pan, 0.03, Vector3(0, -0.062, 0.255), _mat(Color(0.02, 0.03, 0.06), 0.1, 0.6))
	var led := Build.emissive(Color(1, 0.05, 0.03), 3.0)
	Build.sphere(pan, 0.009, Vector3(0.035, 0.0, 0.18), led)
	return {"pan": pan, "led": led}


# ------------------------------------------------------------------ سماعة المشرف

## سماعة جدارية يومض مصباحها عندما يتكلم المشرف. تعيد مادة المصباح.
static func speaker(parent: Node3D) -> StandardMaterial3D:
	var grey := _mat(Color(0.25, 0.26, 0.28), 0.5, 0.3)
	Build.box(parent, Vector3(0.34, 0.22, 0.07), Vector3(0, 0, 0.035), grey, false)
	for k in 6:
		Build.box(parent, Vector3(0.28, 0.008, 0.01), Vector3(0, -0.07 + k * 0.028, 0.073), Build.mat("plastic"), false)
	var led := Build.emissive(Color(0.1, 0.8, 0.9), 0.0)
	Build.sphere(parent, 0.011, Vector3(0.13, 0.085, 0.075), led)
	return led


# ------------------------------------------------------------------ معدات السلامة والتفاصيل الجدارية

## صندوق إسعافات أولية: أخضر بصليب أبيض
static func first_aid(parent: Node3D) -> void:
	var green := _mat(Color(0.12, 0.42, 0.24), 0.4, 0.05)
	var white := _mat(Color(0.93, 0.93, 0.9), 0.45)
	Build.box(parent, Vector3(0.38, 0.3, 0.1), Vector3(0, 0, 0.05), green, false)
	_frame(parent, 0.38, 0.3, 0.012, 0.108, 0.054, _mat(Color(0.07, 0.28, 0.16), 0.4, 0.1))
	Build.box(parent, Vector3(0.14, 0.04, 0.006), Vector3(0, 0.035, 0.103), white, false)
	Build.box(parent, Vector3(0.04, 0.14, 0.006), Vector3(0, 0.035, 0.103), white, false)
	Build.box(parent, Vector3(0.06, 0.02, 0.014), Vector3(0, -0.075, 0.107), Build.mat("aluminum"), false)
	Build.label3d(parent, "إسعافات أولية", Vector3(0, -0.12, 0.104), 26, Color(0.93, 0.93, 0.9),
		Vector3.ZERO, true, 0.0011)


## مقبس كهربائي مزدوج
static func outlet(parent: Node3D) -> void:
	var plate := _mat(Color(0.9, 0.89, 0.84), 0.5)
	var hole := _mat(Color(0.04, 0.04, 0.04), 0.8)
	Build.box(parent, Vector3(0.09, 0.15, 0.012), Vector3(0, 0, 0.006), plate, false)
	for sy in [-1.0, 1.0]:
		Build.cyl(parent, 0.02, 0.004, Vector3(0, sy * 0.036, 0.0125), hole, Vector3(90, 0, 0), false, 16)
		for sx in [-1.0, 1.0]:
			Build.box(parent, Vector3(0.004, 0.016, 0.004), Vector3(sx * 0.008, sy * 0.036, 0.0145),
				Build.mat("aluminum"), false)
	Build.cyl(parent, 0.005, 0.004, Vector3(0, 0, 0.013), Build.mat("aluminum"), Vector3(90, 0, 0), false, 8)


## مفتاح إنارة
static func light_switch(parent: Node3D) -> void:
	var plate := _mat(Color(0.9, 0.89, 0.84), 0.5)
	Build.box(parent, Vector3(0.08, 0.12, 0.012), Vector3(0, 0, 0.006), plate, false)
	Build.box(parent, Vector3(0.03, 0.055, 0.014), Vector3(0, 0.0, 0.017), _mat(Color(0.82, 0.81, 0.76), 0.4),
		false, Vector3(-12, 0, 0))


## إنذار حريق: صندوق أحمر بذراع سحب
static func fire_alarm(parent: Node3D) -> void:
	var red := Build.mat("red_plastic")
	Build.box(parent, Vector3(0.12, 0.17, 0.045), Vector3(0, 0, 0.0225), red, false)
	Build.box(parent, Vector3(0.07, 0.05, 0.012), Vector3(0, 0.02, 0.051), _mat(Color(0.93, 0.93, 0.9), 0.4), false)
	Build.box(parent, Vector3(0.05, 0.012, 0.02), Vector3(0, -0.04, 0.052), _mat(Color(0.93, 0.93, 0.9), 0.4), false)
	Build.label3d(parent, "FIRE", Vector3(0, 0.02, 0.058), 26, Color(0.6, 0.06, 0.04), Vector3.ZERO, true, 0.0009)


## لوحة بيضاء بخط يد وأقلام
static func whiteboard(parent: Node3D) -> void:
	var w := 1.3
	var h := 0.85
	var board := _mat(Color(0.9, 0.91, 0.92), 0.22)
	Build.box(parent, Vector3(w, h, 0.02), Vector3(0, 0, 0.01), board, false)
	_frame(parent, w + 0.05, h + 0.05, 0.03, 0.04, 0.02, Build.mat("aluminum"))
	Build.box(parent, Vector3(w * 0.72, 0.03, 0.07), Vector3(0, -h / 2.0 - 0.03, 0.035), Build.mat("aluminum"), false)
	var cols := [Color(0.7, 0.05, 0.05), Color(0.08, 0.2, 0.65), Color(0.05, 0.05, 0.05)]
	for k in 3:
		Build.cyl(parent, 0.009, 0.12, Vector3(-0.2 + k * 0.18, -h / 2.0 - 0.005, 0.07), _mat(cols[k], 0.4),
			Vector3(0, 0, 90), false, 8)
	var blue := Color(0.08, 0.2, 0.62)
	Build.label3d(parent, "تجربة 7 — تفاعل المحاليل", Vector3(0, 0.3, 0.0215), 54, blue, Vector3.ZERO, true, 0.0013)
	Build.label3d(parent, "A + B  →  C\nالناتج: ؟؟؟\nلا تفتح الأنبوب الأحمر!", Vector3(0, 0.03, 0.0215), 46,
		Color(0.1, 0.1, 0.14), Vector3.ZERO, true, 0.0013)
	Build.label3d(parent, "٣ : ٠٧", Vector3(0.38, -0.3, 0.0215), 40, Color(0.7, 0.05, 0.05), Vector3.ZERO, true, 0.0013)
	# خط دائرة بالطباشير الأحمر حول كلمة مهمة
	Build.box(parent, Vector3(0.5, 0.006, 0.001), Vector3(0, -0.09, 0.0215), _mat(Color(0.7, 0.05, 0.05), 0.5),
		false, Vector3(0, 0, -1.5))


## ملصق إرشادات سلامة
static func safety_poster(parent: Node3D) -> void:
	var w := 0.5
	var h := 0.7
	Build.box(parent, Vector3(w, h, 0.008), Vector3(0, 0, 0.004), _mat(Color(0.92, 0.9, 0.84), 0.9), false)
	_frame(parent, w + 0.03, h + 0.03, 0.015, 0.018, 0.009, _mat(Color(0.15, 0.15, 0.17), 0.5, 0.2))
	Build.box(parent, Vector3(w, 0.13, 0.002), Vector3(0, h / 2.0 - 0.065, 0.009), _mat(Color(0.82, 0.55, 0.05), 0.6), false)
	Build.label3d(parent, "إرشادات السلامة", Vector3(0, h / 2.0 - 0.065, 0.011), 46, Color(0.08, 0.06, 0.04),
		Vector3.ZERO, true, 0.0011)
	Build.label3d(parent, "• لا تركض داخل المختبر\n• أبلغ عن أي عطل كهربائي\n• أبقِ الممرات خالية\n• لا تعمل وحدك أبداً",
		Vector3(0, 0.0, 0.0105), 34, Color(0.1, 0.1, 0.14), Vector3.ZERO, true, 0.0011)
	# أيقونة تحذير مثلثة
	var tri := PackedVector2Array([Vector2(0, 1), Vector2(-0.9, -0.7), Vector2(0.9, -0.7)])
	var mi := MeshInstance3D.new()
	mi.mesh = Build.poly_mesh(tri, 0.07)
	mi.material_override = _mat(Color(0.82, 0.55, 0.05), 0.6)
	mi.position = Vector3(0, -0.24, 0.0105)
	parent.add_child(mi)
	Build.label3d(parent, "!", Vector3(0, -0.27, 0.0112), 52, Color(0.08, 0.06, 0.04), Vector3.ZERO, true, 0.0011)


## مخطط الإخلاء: مخطط مبسّط للغرفة وسهم نحو باب الخروج
static func evac_plan(parent: Node3D) -> void:
	var w := 0.56
	var h := 0.4
	Build.box(parent, Vector3(w, h, 0.008), Vector3(0, 0, 0.004), _mat(Color(0.9, 0.92, 0.9), 0.9), false)
	_frame(parent, w + 0.03, h + 0.03, 0.015, 0.018, 0.009, _mat(Color(0.12, 0.35, 0.2), 0.5, 0.2))
	Build.box(parent, Vector3(w, 0.07, 0.002), Vector3(0, h / 2.0 - 0.035, 0.009), _mat(Color(0.12, 0.45, 0.25), 0.6), false)
	Build.label3d(parent, "مخطط الإخلاء", Vector3(0, h / 2.0 - 0.035, 0.011), 34, Color(0.95, 0.97, 0.95),
		Vector3.ZERO, true, 0.0011)
	var ink := _mat(Color(0.12, 0.12, 0.15), 0.7)
	# مخطط الغرفة
	_frame(parent, 0.44, 0.22, 0.008, 0.002, 0.0095, ink)
	Build.box(parent, Vector3(0.004, 0.22, 0.002), Vector3(0, -0.02, 0.0095), ink, false)
	Build.label3d(parent, "أ", Vector3(-0.11, -0.02, 0.0105), 28, ink.albedo_color, Vector3.ZERO, true, 0.0011)
	Build.label3d(parent, "ب", Vector3(0.11, -0.02, 0.0105), 28, ink.albedo_color, Vector3.ZERO, true, 0.0011)
	var arrow := PackedVector2Array([Vector2(1, 0), Vector2(-0.5, 0.7), Vector2(-0.5, -0.7)])
	var mi := MeshInstance3D.new()
	mi.mesh = Build.poly_mesh(arrow, 0.03)
	mi.material_override = _mat(Color(0.1, 0.65, 0.3), 0.5)
	mi.position = Vector3(-0.16, 0.098, 0.0105)
	mi.rotation_degrees = Vector3(0, 0, 90)
	parent.add_child(mi)
	Build.label3d(parent, "أنتم هنا ●", Vector3(0.12, -0.15, 0.0105), 24, Color(0.7, 0.05, 0.05), Vector3.ZERO, true, 0.001)


## رأس رشاش إطفاء في السقف (الجذر: السقف، يتدلى للأسفل)
static func sprinkler(parent: Node3D, pos: Vector3) -> void:
	var m := Build.mat("aluminum")
	Build.cyl(parent, 0.016, 0.03, pos + Vector3(0, -0.015, 0), m, Vector3.ZERO, false, 10)
	Build.cyl(parent, 0.012, 0.045, pos + Vector3(0, -0.05, 0), m, Vector3.ZERO, false, 10)
	Build.cyl(parent, 0.03, 0.005, pos + Vector3(0, -0.078, 0), m, Vector3.ZERO, false, 14)
	Build.sphere(parent, 0.011, pos + Vector3(0, -0.062, 0), Build.mat("red_plastic"))
