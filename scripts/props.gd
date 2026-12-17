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

## لافتة معدنية مطلية بنص مطبوع (بدل نص عائم على الجدار): خط حبر خشن، اتساخ وصدأ خفيف
static func sign_plate(parent: Node3D, text: String, pos: Vector3, size: Vector2, bg: Color, fg: Color,
		font_px := 80, sub := "", rot_deg := Vector3.ZERO) -> Node3D:
	var root := _node(parent, pos, rot_deg)
	Build.box(root, Vector3(size.x, size.y, 0.014), Vector3(0, 0, 0.007), _mat(bg, 0.55, 0.15), false)
	_frame(root, size.x, size.y, 0.014, 0.022, 0.011, _mat(bg.darkened(0.45), 0.5, 0.25))
	_screws(root, size.x, size.y, 0.032, 0.016)
	# تسرّب داكن أسفل اللافتة وبقعة صدأ في الزاوية
	Build.stain(root, Vector3(0, -size.y * 0.34, 0.0152), Vector2(size.x * 0.96, size.y * 0.55), Vector3.ZERO,
		Color(0.02, 0.015, 0.01, 0.4))
	Build.stain(root, Vector3(size.x * 0.34, size.y * 0.12, 0.0153), Vector2(size.x * 0.3, size.y * 0.6), Vector3.ZERO,
		Color(0.3, 0.12, 0.03, 0.2))
	var ty := 0.0 if sub == "" else size.y * 0.1
	var fs := Build.fit_size(text, App.font_sign, font_px, 0.0016, size.x * 0.86)
	Build.label3d(root, text, Vector3(0, ty, 0.0158), fs, fg, Vector3.ZERO, true, 0.0016, App.font_sign)
	if sub != "":
		Build.label3d(root, sub, Vector3(0, -size.y * 0.27, 0.0158), int(font_px * 0.4), fg.darkened(0.12),
			Vector3.ZERO, true, 0.0016, App.font_bold)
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

## صندوق رافعة صناعي: هيكل فولاذي بجوانب وواجهة، مجرى بقضبان كروم ونقاط توقف، محور بمسامير،
## ذراع كروم بمقبض مطاطي أحمر، مصباح حالة داخل قفص حماية، لافتة وملصق خطر. تعيد {pivot, lamp}
static func lever_panel(parent: Node3D, tag: String) -> Dictionary:
	var steel := _mat(Color(0.3, 0.33, 0.34), 0.5, 0.5)
	var steel_d := _mat(Color(0.16, 0.18, 0.19), 0.6, 0.4)
	var chrome := _mat(Color(0.82, 0.84, 0.86), 0.2, 0.9)
	var rubber := Build.mat("rubber")
	var W := 0.34
	var H := 0.7
	var D := 0.075
	var T := 0.012
	# الهيكل: ظهر + أربعة جوانب + واجهة
	Build.box(parent, Vector3(W, H, T), Vector3(0, 0, T / 2.0), steel_d, false)
	Build.box(parent, Vector3(T, H, D), Vector3(-W / 2.0 + T / 2.0, 0, D / 2.0), steel, false)
	Build.box(parent, Vector3(T, H, D), Vector3(W / 2.0 - T / 2.0, 0, D / 2.0), steel, false)
	Build.box(parent, Vector3(W, T, D), Vector3(0, H / 2.0 - T / 2.0, D / 2.0), steel, false)
	Build.box(parent, Vector3(W, T, D), Vector3(0, -H / 2.0 + T / 2.0, D / 2.0), steel, false)
	Build.box(parent, Vector3(W - 0.02, H - 0.02, T), Vector3(0, 0, D - T / 2.0), steel, false)
	_screws(parent, W, H, 0.03, D + 0.002)
	# شريط تحذير في الأعلى
	var haz := Build.mat("hazard").duplicate() as StandardMaterial3D
	haz.uv1_scale = Vector3(W / 0.12, 0.07 / 0.12, 1.0)
	Build.box(parent, Vector3(W - 0.03, 0.07, 0.004), Vector3(0, H / 2.0 - 0.065, D + 0.002), haz, false)
	# المجرى: فتحة سوداء مع قضيبين من الكروم ونقطتي توقف مطاطيتين
	Build.box(parent, Vector3(0.06, 0.42, 0.006), Vector3(0, -0.02, D + 0.003), Build.mat("plastic"), false)
	for sx in [-1.0, 1.0]:
		Build.box(parent, Vector3(0.006, 0.43, 0.01), Vector3(sx * 0.034, -0.02, D + 0.005), chrome, false)
	Build.box(parent, Vector3(0.05, 0.02, 0.016), Vector3(0, 0.185, D + 0.008), rubber, false)
	Build.box(parent, Vector3(0.05, 0.02, 0.016), Vector3(0, -0.225, D + 0.008), rubber, false)
	# تدريج جانبي
	for k in 7:
		var ty := -0.2 + k * 0.065
		Build.box(parent, Vector3(0.022 if k % 3 == 0 else 0.012, 0.003, 0.002), Vector3(0.075, ty, D + 0.001),
			_mat(Color(0.9, 0.9, 0.86), 0.5), false)
	Build.label3d(parent, "أعلى", Vector3(-0.095, 0.17, D + 0.0015), 30, Color(0.92, 0.9, 0.84), Vector3.ZERO, true, 0.0011, App.font_sign)
	Build.label3d(parent, "أسفل", Vector3(-0.095, -0.2, D + 0.0015), 30, Color(0.92, 0.9, 0.84), Vector3.ZERO, true, 0.0011, App.font_sign)
	# محور الذراع: قرص كروم بستة مسامير سداسية
	Build.cyl(parent, 0.052, 0.014, Vector3(0, 0, D + 0.007), steel_d, Vector3(90, 0, 0), false, 24)
	Build.cyl(parent, 0.042, 0.012, Vector3(0, 0, D + 0.017), chrome, Vector3(90, 0, 0), false, 24)
	for k in 6:
		var a := TAU * k / 6.0
		Build.cyl(parent, 0.0055, 0.008, Vector3(cos(a) * 0.03, sin(a) * 0.03, D + 0.025), steel_d,
			Vector3(90, 0, 0), false, 6)
	var pivot := _node(parent, Vector3(0, 0, D + 0.035))
	pivot.rotation.x = 0.55
	# قياس الذراع محسوب بحيث يبقى طرفها داخل حدود الإطار والمجرى عند طرفي الحركة
	# (0.55rad أعلى و2.55rad أسفل) ولا تحجب مصباح الحالة/الملصق المثلثي عند y≈0.275
	Build.cyl(pivot, 0.016, 0.085, Vector3(0, 0.0425, 0), chrome, Vector3.ZERO, false, 14)
	Build.cyl(pivot, 0.024, 0.03, Vector3(0, 0.015, 0), chrome, Vector3.ZERO, false, 14)
	Build.cyl(pivot, 0.026, 0.065, Vector3(0, 0.115, 0), Build.mat("red_plastic"), Vector3.ZERO, false, 16)
	Build.sphere(pivot, 0.026, Vector3(0, 0.155, 0), Build.mat("red_plastic"))
	for k in 4:
		Build.cyl(pivot, 0.0285, 0.005, Vector3(0, 0.088 + k * 0.016, 0), _mat(Color(0.3, 0.03, 0.02), 0.5),
			Vector3.ZERO, false, 16)
	# مصباح الحالة داخل قفص حماية
	var lamp := Build.emissive(Color(1, 0.4, 0.05), 1.5)
	Build.cyl(parent, 0.036, 0.018, Vector3(0, 0.275, D + 0.009), steel_d, Vector3(90, 0, 0), false, 18)
	Build.sphere(parent, 0.024, Vector3(0, 0.275, D + 0.028), lamp)
	for k in 4:
		var a2 := TAU * k / 4.0 + PI / 4.0
		Build.cyl(parent, 0.0022, 0.05, Vector3(cos(a2) * 0.03, 0.275 + sin(a2) * 0.03, D + 0.034), chrome,
			Vector3(0, 0, 0), false, 6)
	Build.cyl(parent, 0.034, 0.004, Vector3(0, 0.275, D + 0.058), chrome, Vector3(90, 0, 0), false, 18)
	# ملصق خطر مثلث
	var tri := PackedVector2Array([Vector2(0, 1), Vector2(-0.9, -0.7), Vector2(0.9, -0.7)])
	var mi := MeshInstance3D.new()
	mi.mesh = Build.poly_mesh(tri, 0.035)
	mi.material_override = _mat(Color(0.88, 0.66, 0.06), 0.6)
	mi.position = Vector3(0.095, 0.275, D + 0.0022)
	parent.add_child(mi)
	Build.label3d(parent, "!", Vector3(0.095, 0.268, D + 0.0028), 26, Color(0.06, 0.05, 0.04), Vector3.ZERO, true, 0.0011, App.font_sign)
	# لافتة اسم الرافعة
	sign_plate(parent, tag, Vector3(0, -0.305, D - 0.004), Vector2(0.27, 0.065), Color(0.34, 0.05, 0.04),
		Color(0.94, 0.9, 0.84), 44)
	# تقادم واقعي: صدأ متسرّب من البراغي والحواف، وبقعة اتساخ عامة، وخدوش على المقبض
	# (نفس أسلوب تآكل الأبواب، بذرة ثابتة مشتقة من اسم اللافتة حتى تختلف كل رافعة قليلاً)
	var wrng := RandomNumberGenerator.new()
	wrng.seed = hash(tag)
	var rust := _mat(Color(0.33, 0.15, 0.06), 0.92, 0.0)
	for k in 5:
		var rx := wrng.randf_range(-W / 2.0 + 0.02, W / 2.0 - 0.02)
		var ry := wrng.randf_range(-H / 2.0 + 0.03, H / 2.0 - 0.06)
		Build.box(parent, Vector3(wrng.randf_range(0.01, 0.028), wrng.randf_range(0.015, 0.05), 0.0025),
			Vector3(rx, ry, D + 0.0015), rust, false, Vector3(0, 0, wrng.randf_range(-20, 20)))
	Build.stain(parent, Vector3(0, -H * 0.22, D + 0.002), Vector2(W * 0.85, H * 0.4), Vector3.ZERO,
		Color(0.03, 0.025, 0.018, 0.38))
	# خدوش وتلميع باهت على المقبض الكرومي (ليس جديداً لامعاً تماماً)
	for k in 4:
		var sa := wrng.randf_range(0.0, TAU)
		var sy := wrng.randf_range(-0.03, 0.09)
		Build.box(pivot, Vector3(0.003, wrng.randf_range(0.012, 0.03), 0.0018),
			Vector3(cos(sa) * 0.015, 0.0425 + sy, 0.0165), _mat(Color(0.5, 0.5, 0.52), 0.75, 0.3), false,
			Vector3(0, 0, rad_to_deg(sa)))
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
	Build.label3d(s1, "تلميحات", Vector3(0, 0.165, 0.004), 62, ink, Vector3.ZERO, true, 0.0011, App.font_hand_ink)
	Build.label3d(s1, "• صِف ما تراه\n• العدد والترتيب\n• اسأل زميلك", Vector3(0, 0.03, 0.004), 42, ink,
		Vector3.ZERO, true, 0.0011, App.font_hand)
	Build.sphere(s1, 0.013, Vector3(0, 0.2, 0.008), pin_r)
	# ورقة لاصقة صفراء
	var s2 := _node(parent, Vector3(0.06, 0.13, 0.016), Vector3(0, 0, -5.0))
	Build.box(s2, Vector3(0.2, 0.2, 0.003), Vector3(0, 0, 0.0015), sticky, false)
	Build.label3d(s2, "المشرف\nيراقبنا", Vector3(0, 0.0, 0.004), 50, Color(0.5, 0.03, 0.03), Vector3.ZERO, true, 0.0011, App.font_hand_ink)
	Build.sphere(s2, 0.011, Vector3(0, 0.085, 0.008), pin_b)
	# ورقة ثالثة
	var s3 := _node(parent, Vector3(0.3, -0.07, 0.016), Vector3(0, 0, 5.5))
	Build.box(s3, Vector3(0.24, 0.32, 0.003), Vector3(0, 0, 0.0015), pale, false)
	Build.label3d(s3, "كنتُ هنا\nمن قبل؟", Vector3(0, 0.02, 0.004), 46, ink, Vector3.ZERO, true, 0.0011, App.font_hand)
	Build.sphere(s3, 0.012, Vector3(0, 0.15, 0.008), pin_r)
	# ورقة صغيرة مائلة
	var s4 := _node(parent, Vector3(0.08, -0.2, 0.016), Vector3(0, 0, -9.0))
	Build.box(s4, Vector3(0.18, 0.12, 0.003), Vector3(0, 0, 0.0015), paper, false)
	Build.label3d(s4, "الباب ليس\nالمخرج", Vector3(0, 0.0, 0.004), 40, Color(0.5, 0.03, 0.03), Vector3.ZERO, true, 0.0011, App.font_hand_ink)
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


static func _board_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var n := FastNoiseLite.new()
	n.seed = 33
	n.frequency = 0.012
	n.fractal_octaves = 3
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 340
	t.noise = n
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0.8, 0.82, 0.84), Color(0.9, 0.91, 0.92), Color(0.96, 0.96, 0.95)])
	t.color_ramp = g
	m.albedo_texture = t
	m.roughness = 0.45
	m.metallic_specular = 0.3
	return m


## لوحة بيضاء بخط يد (رقعة) وأقلام وبقع ممسوحة، مع إضاءة علوية تعطي تدرّجاً واقعياً
static func whiteboard(parent: Node3D) -> void:
	var w := 1.3
	var h := 0.85
	Build.box(parent, Vector3(w, h, 0.02), Vector3(0, 0, 0.01), _board_material(), false)
	_frame(parent, w + 0.05, h + 0.05, 0.03, 0.04, 0.02, Build.mat("aluminum"))
	Build.box(parent, Vector3(w * 0.72, 0.03, 0.07), Vector3(0, -h / 2.0 - 0.03, 0.035), Build.mat("aluminum"), false)
	var cols := [Color(0.7, 0.05, 0.05), Color(0.08, 0.2, 0.65), Color(0.05, 0.05, 0.05)]
	for k in 3:
		Build.cyl(parent, 0.009, 0.12, Vector3(-0.2 + k * 0.18, -h / 2.0 - 0.005, 0.07), _mat(cols[k], 0.4),
			Vector3(0, 0, 90), false, 8)
	var blue := Color(0.07, 0.17, 0.55)
	var ink := Color(0.07, 0.07, 0.1)
	var red := Color(0.62, 0.03, 0.03)
	var z := 0.0215
	# آثار كتابة قديمة ممسوحة وبقع طباشير/ممحاة
	Build.label3d(parent, "المعادلة ٢ ← تذكّروا الناتج", Vector3(-0.18, -0.24, z), 46, Color(0.4, 0.42, 0.46, 0.2),
		Vector3(0, 0, 3), true, 0.0013, App.font_hand)
	Build.label3d(parent, "٤٢ ؟", Vector3(0.36, 0.08, z), 56, Color(0.4, 0.42, 0.46, 0.16), Vector3(0, 0, -8), true,
		0.0013, App.font_hand)
	Build.stain(parent, Vector3(0.28, 0.12, z + 0.0002), Vector2(0.5, 0.22), Vector3.ZERO, Color(0.45, 0.47, 0.5, 0.1))
	Build.stain(parent, Vector3(-0.3, -0.18, z + 0.0002), Vector2(0.6, 0.2), Vector3(0, 0, 8), Color(0.45, 0.47, 0.5, 0.08))
	Build.stain(parent, Vector3(0, 0.33, z + 0.0002), Vector2(0.9, 0.12), Vector3.ZERO, Color(0.5, 0.5, 0.52, 0.07))
	# الكتابة الحالية
	Build.label3d(parent, "تجربة 7 — تفاعل المحاليل", Vector3(0, 0.3, z), 64, blue, Vector3(0, 0, 1.2), true, 0.0013,
		App.font_hand)
	Build.label3d(parent, "A + B  →  C\nالناتج: ؟؟؟", Vector3(0, 0.1, z), 56, ink, Vector3(0, 0, -1.0), true, 0.0013,
		App.font_hand)
	Build.label3d(parent, "لا تفتح الأنبوب الأحمر!", Vector3(0.0, -0.06, z), 66, red, Vector3(0, 0, 1.8), true,
		0.0013, App.font_hand_ink)
	var rm := _mat(red, 0.5)
	Build.box(parent, Vector3(0.5, 0.006, 0.001), Vector3(0.0, -0.135, z), rm, false, Vector3(0, 0, -1.0))
	Build.box(parent, Vector3(0.46, 0.005, 0.001), Vector3(0.02, -0.147, z), rm, false, Vector3(0, 0, 0.8))
	# تقطّر الحبر الأحمر من الكتابة (لمسة رعب)
	for dd in [[-0.18, 0.07], [-0.03, 0.15], [0.12, 0.05], [0.25, 0.11]]:
		var dl: float = dd[1]
		Build.cyl(parent, 0.0028, dl, Vector3(float(dd[0]), -0.14 - dl / 2.0, z + 0.0004), rm, Vector3.ZERO, false, 6)
		Build.sphere(parent, 0.0042, Vector3(float(dd[0]), -0.14 - dl, z + 0.0006), rm)
	Build.label3d(parent, "٣ : ٠٧", Vector3(0.38, -0.3, z), 62, red, Vector3(0, 0, -3), true, 0.0013, App.font_hand_ink)
	# إضاءة علوية مثبتة فوق اللوحة
	var bar := _mat(Color(0.2, 0.2, 0.22), 0.4, 0.4)
	Build.box(parent, Vector3(0.04, 0.2, 0.03), Vector3(0, h / 2.0 + 0.13, 0.04), bar, false)
	Build.box(parent, Vector3(0.56, 0.04, 0.06), Vector3(0, h / 2.0 + 0.23, 0.09), bar, false)
	Build.box(parent, Vector3(0.5, 0.008, 0.04), Vector3(0, h / 2.0 + 0.208, 0.095), Build.emissive(Color(1.0, 0.94, 0.82), 2.2), false)
	var sp := SpotLight3D.new()
	sp.position = Vector3(0, h / 2.0 + 0.2, 0.1)
	sp.rotation_degrees = Vector3(-72, 0, 0)
	sp.light_color = Color(1.0, 0.93, 0.8)
	sp.spot_range = 1.7
	sp.spot_angle = 44.0
	sp.spot_angle_attenuation = 1.3
	sp.light_energy = 1.5
	sp.light_specular = 0.25
	parent.add_child(sp)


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
	var w := 0.58
	var h := 0.42
	var hh := 0.075
	var yh := h / 2.0 - hh / 2.0
	# لوحة بلاستيكية مطفية مع إطار ألمنيوم مؤكسد ومسامير — شكل لافتة سلامة حقيقية مطبوعة
	Build.box(parent, Vector3(w, h, 0.01), Vector3(0, 0, 0.005), _mat(Color(0.86, 0.88, 0.86), 0.85), false)
	_frame(parent, w + 0.032, h + 0.032, 0.016, 0.02, 0.011, _mat(Color(0.5, 0.52, 0.53), 0.3, 0.75))
	_screws(parent, w + 0.016, h + 0.016, 0.022, 0.0105)
	Build.box(parent, Vector3(w, hh, 0.003), Vector3(0, yh, 0.0105), _mat(Color(0.08, 0.42, 0.22), 0.55), false)
	Build.label3d(parent, "مخطط الإخلاء", Vector3(0, yh + 0.005, 0.0125), 32, Color(0.97, 0.98, 0.96),
		Vector3.ZERO, true, 0.0012, App.font_bold)
	Build.label3d(parent, "EVACUATION PLAN", Vector3(0, yh - 0.021, 0.0125), 13, Color(0.8, 0.92, 0.84),
		Vector3.ZERO, true, 0.0012, App.font_bold)
	var ink := _mat(Color(0.12, 0.12, 0.15), 0.75)
	var w2 := 0.5
	var h2 := 0.28
	var y2 := -0.035
	# مخطط أرضي حقيقي: جدران خارجية + فاصل بين الغرفتين بفتحة باب واضحة بدل خط متصل
	_frame(parent, w2, h2, 0.009, 0.002, 0.0105, ink)
	var gap := 0.055
	var top_h := (h2 / 2.0 - gap / 2.0)
	Build.box(parent, Vector3(0.0035, top_h, 0.0018), Vector3(0, y2 + gap / 2.0 + top_h / 2.0, 0.0105), ink, false)
	Build.box(parent, Vector3(0.0035, top_h, 0.0018), Vector3(0, y2 - gap / 2.0 - top_h / 2.0, 0.0105), ink, false)
	# ورقة باب مفتوحة عند الفتحة (خط مائل يوحي بمصراع الباب)
	Build.box(parent, Vector3(0.002, gap * 0.9, 0.0016), Vector3(-0.016, y2 - 0.01, 0.0106), ink, false,
		Vector3(0, 0, 52))
	Build.label3d(parent, "أ", Vector3(-w2 / 4.0, y2, 0.0115), 26, ink.albedo_color, Vector3.ZERO, true, 0.0011, App.font_bold)
	Build.label3d(parent, "ب", Vector3(w2 / 4.0, y2, 0.0115), 26, ink.albedo_color, Vector3.ZERO, true, 0.0011, App.font_bold)
	# فتحة خروج خضراء بحافة الجدار الأيسر (جهة الغرفة أ) + سهم عريض يوجّه نحوها
	var exit_y := y2 + gap / 2.0 + top_h * 0.55
	Build.box(parent, Vector3(0.014, 0.05, 0.004), Vector3(-w2 / 2.0, exit_y, 0.0115), _mat(Color(0.1, 0.68, 0.32), 0.55), false)
	var arrow := PackedVector2Array([Vector2(1, 0), Vector2(-0.55, 0.62), Vector2(-0.2, 0), Vector2(-0.55, -0.62)])
	var mi := MeshInstance3D.new()
	mi.mesh = Build.poly_mesh(arrow, 0.034)
	mi.material_override = _mat(Color(0.1, 0.68, 0.32), 0.5)
	mi.position = Vector3(-w2 / 4.0, exit_y, 0.0115)
	mi.rotation_degrees = Vector3(0, 0, 90)
	parent.add_child(mi)
	Build.label3d(parent, "خروج", Vector3(-w2 / 2.0 - 0.015, exit_y - 0.045, 0.0115), 16,
		Color(0.08, 0.42, 0.22), Vector3.ZERO, true, 0.0011, App.font_bold)
	# علامة "أنتم هنا": قرص أحمر + نجمة صغيرة بدل نقطة نصية مسطحة
	var here_pos := Vector3(w2 / 4.0, y2 - gap / 2.0 - top_h * 0.5, 0.012)
	Build.cyl(parent, 0.016, 0.003, here_pos, _mat(Color(0.82, 0.08, 0.06), 0.5), Vector3(90, 0, 0), false, 20)
	var star := PackedVector2Array()
	for k in 10:
		var ang := TAU * k / 10.0 - PI / 2.0
		var rr := 0.011 if k % 2 == 0 else 0.0045
		star.append(Vector2(cos(ang) * rr, sin(ang) * rr))
	var sm := MeshInstance3D.new()
	sm.mesh = Build.poly_mesh(star, 1.0)
	sm.material_override = _mat(Color(0.98, 0.95, 0.85), 0.4)
	sm.position = here_pos + Vector3(0, 0, 0.0006)
	parent.add_child(sm)
	Build.label3d(parent, "أنتم هنا", here_pos + Vector3(0.09, 0, -0.0005), 20, Color(0.7, 0.06, 0.05),
		Vector3.ZERO, true, 0.0011, App.font_bold)


## رأس رشاش إطفاء في السقف (الجذر: السقف، يتدلى للأسفل)
static func sprinkler(parent: Node3D, pos: Vector3) -> void:
	var m := Build.mat("aluminum")
	Build.cyl(parent, 0.016, 0.03, pos + Vector3(0, -0.015, 0), m, Vector3.ZERO, false, 10)
	Build.cyl(parent, 0.012, 0.045, pos + Vector3(0, -0.05, 0), m, Vector3.ZERO, false, 10)
	Build.cyl(parent, 0.03, 0.005, pos + Vector3(0, -0.078, 0), m, Vector3.ZERO, false, 14)
	Build.sphere(parent, 0.011, pos + Vector3(0, -0.062, 0), Build.mat("red_plastic"))


# ------------------------------------------------------------------ زجاجيات مختبر

static var _lab := {}


static func _glass() -> StandardMaterial3D:
	if _lab.has("glass"):
		return _lab["glass"]
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.84, 0.93, 0.95, 0.2)
	m.roughness = 0.05
	m.metallic_specular = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_lab["glass"] = m
	return m


static func _liquid(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(c.r, c.g, c.b, 0.8)
	m.roughness = 0.12
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 0.3
	return m


## أسطوانة/مخروط بنصفي قطر مختلفين (تُستعمل للدوارق)
static func cone(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, m: Material,
		sides := 24) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = sides
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## كأس مخبري بسائل وتدريج
static func beaker(parent: Node3D, pos: Vector3, r: float, h: float, liquid: Color, fill := 0.55) -> Node3D:
	var n := _node(parent, pos, Vector3(0, randf() * 360.0, 0))
	cone(n, r, r, 0.004, Vector3(0, 0.002, 0), _glass())
	cone(n, r, r, h, Vector3(0, h / 2.0, 0), _glass())
	if fill > 0.0:
		var lh := h * fill
		cone(n, r * 0.93, r * 0.93, lh, Vector3(0, 0.005 + lh / 2.0, 0), _liquid(liquid))
	var white := _mat(Color(0.92, 0.92, 0.9), 0.5)
	for k in 5:
		Build.box(n, Vector3(0.016 if k % 2 == 0 else 0.01, 0.0015, 0.002), Vector3(0, h * (0.2 + k * 0.15), r * 0.99),
			white, false)
	Build.cyl(n, r * 1.04, 0.003, Vector3(0, h, 0), _glass(), Vector3.ZERO, false, 24)
	return n


## دورق مخروطي (إرلنماير) بسائل
static func flask(parent: Node3D, pos: Vector3, r: float, h: float, liquid: Color, fill := 0.4) -> Node3D:
	var n := _node(parent, pos, Vector3(0, randf() * 360.0, 0))
	var neck_h := h * 0.38
	var body_h := h - neck_h
	cone(n, r * 0.2, r, body_h, Vector3(0, body_h / 2.0, 0), _glass())
	cone(n, r * 0.22, r * 0.2, neck_h, Vector3(0, body_h + neck_h / 2.0, 0), _glass(), 16)
	cone(n, r * 0.28, r * 0.22, 0.006, Vector3(0, h, 0), _glass(), 16)
	var lh := body_h * fill
	var rt := lerpf(r * 0.93, r * 0.2, fill)
	cone(n, rt, r * 0.93, lh, Vector3(0, 0.004 + lh / 2.0, 0), _liquid(liquid))
	return n


## حامل أنابيب اختبار من الخشب بعدة أنابيب ملونة
static func test_tube_rack(parent: Node3D, pos: Vector3, colors: Array) -> Node3D:
	var n := _node(parent, pos, Vector3(0, -6, 0))
	var wood := Build.mat("wood")
	var count := colors.size()
	var span := 0.036 * count
	Build.box(n, Vector3(span + 0.03, 0.008, 0.06), Vector3(0, 0.004, 0), wood, false)
	Build.box(n, Vector3(span + 0.03, 0.008, 0.06), Vector3(0, 0.07, 0), wood, false)
	for sx in [-1.0, 1.0]:
		Build.box(n, Vector3(0.008, 0.075, 0.06), Vector3(sx * (span / 2.0 + 0.011), 0.037, 0), wood, false)
	for i in count:
		var x := -span / 2.0 + 0.018 + i * 0.036
		cone(n, 0.0105, 0.0105, 0.115, Vector3(x, 0.062, 0), _glass(), 14)
		var lh := 0.03 + 0.012 * (i % 3)
		cone(n, 0.0088, 0.0088, lh, Vector3(x, 0.012 + lh / 2.0, 0), _liquid(colors[i]), 12)
	return n


## ثلاثة أطباق بتري مكدّسة مع آجار
static func petri_stack(parent: Node3D, pos: Vector3) -> Node3D:
	var n := _node(parent, pos)
	for i in 3:
		cone(n, 0.045, 0.045, 0.009, Vector3(0, 0.0045 + i * 0.0105, 0), _glass())
		cone(n, 0.041, 0.041, 0.004, Vector3(0, 0.004 + i * 0.0105, 0), _liquid(Color(0.85, 0.7, 0.25)))
	return n


## كوب قهوة بارد بحلقة على الطاولة
static func mug(parent: Node3D, pos: Vector3, tint := Color(0.88, 0.87, 0.82)) -> Node3D:
	var n := _node(parent, pos, Vector3(0, randf() * 360.0, 0))
	var ceramic := _mat(tint, 0.25)
	cone(n, 0.04, 0.036, 0.09, Vector3(0, 0.045, 0), ceramic)
	cone(n, 0.034, 0.034, 0.002, Vector3(0, 0.082, 0), _mat(Color(0.12, 0.07, 0.04), 0.1))
	Build.box(n, Vector3(0.008, 0.05, 0.03), Vector3(0.05, 0.05, 0), ceramic, false)
	Build.box(n, Vector3(0.02, 0.008, 0.03), Vector3(0.044, 0.07, 0), ceramic, false)
	Build.box(n, Vector3(0.02, 0.008, 0.03), Vector3(0.044, 0.03, 0), ceramic, false)
	Build.stain(parent, pos + Vector3(0.0, 0.0015, 0.0), Vector2(0.14, 0.14), Vector3(-90, 0, 0), Color(0.18, 0.1, 0.04, 0.3))
	return n


## قلم رصاص/حبر موضوع على الطاولة
static func pen(parent: Node3D, pos: Vector3, yaw: float, color: Color) -> void:
	var n := _node(parent, pos, Vector3(0, yaw, 0))
	cone(n, 0.0035, 0.0035, 0.14, Vector3(0, 0.0035, 0), _mat(color, 0.35)).rotation_degrees = Vector3(0, 0, 90)
