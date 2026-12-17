extends RefCounted
## عناصر المكتبة (الغرفة 2): رفوف وكتب مدمجة في شبكة واحدة، شبكة حديدية، شموع وثريّا، مدفأة،
## ساعة جد، لوح حجري، علبة عرض، لوحة شخصية «عيونها تتبعك»، مصباح فوق بنفسجي...
## كل الدوال تبني داخل أب محلي: +Z هو وجه العنصر الأمامي (نحو الغرفة)، +Y للأعلى.

const Build := preload("res://scripts/build.gd")

static var _c := {}

## (العمودي، المحور الأول، المحور الثاني) لكل وجه من وجوه الصندوق، بحيث t1 × t2 = العمودي
const FACES := [
	[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)],
	[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
	[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],
	[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
	[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
	[Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)],
]


# ------------------------------------------------------------------ مواد

static func _m(color: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


static func dark_wood() -> StandardMaterial3D:
	if _c.has("dwood"):
		return _c["dwood"]
	var m := Build.mat("wood").duplicate() as StandardMaterial3D
	m.albedo_color = Color(0.5, 0.36, 0.27)
	m.roughness = 0.55
	_c["dwood"] = m
	return m


static func back_wood() -> StandardMaterial3D:
	if _c.has("bwood"):
		return _c["bwood"]
	var m := _m(Color(0.09, 0.06, 0.045), 0.9)
	_c["bwood"] = m
	return m


static func floor_wood() -> StandardMaterial3D:
	if _c.has("fwood"):
		return _c["fwood"]
	var m := Build.mat("wood").duplicate() as StandardMaterial3D
	m.albedo_color = Color(0.6, 0.47, 0.38)
	m.roughness = 0.42
	m.uv1_scale = Vector3(0.7, 0.7, 0.7)
	_c["fwood"] = m
	return m


static func plaster() -> StandardMaterial3D:
	if _c.has("plaster"):
		return _c["plaster"]
	var m := _m(Color(0.24, 0.2, 0.16), 0.95)
	_c["plaster"] = m
	return m


static func brass() -> StandardMaterial3D:
	if _c.has("brass"):
		return _c["brass"]
	var m := _m(Color(0.88, 0.68, 0.3), 0.36, 0.7)
	_c["brass"] = m
	return m


static func iron() -> StandardMaterial3D:
	if _c.has("iron"):
		return _c["iron"]
	var m := _m(Color(0.1, 0.1, 0.105), 0.5, 0.55)
	_c["iron"] = m
	return m


static func stone() -> StandardMaterial3D:
	if _c.has("stone"):
		return _c["stone"]
	var m := Build.mat("concrete").duplicate() as StandardMaterial3D
	m.albedo_color = Color(0.8, 0.76, 0.68)
	_c["stone"] = m
	return m


static func velvet(c: Color) -> StandardMaterial3D:
	var key := "velvet_%d" % c.to_rgba32()
	if _c.has(key):
		return _c[key]
	var m := _m(c, 0.95)
	m.rim_enabled = true
	m.rim = 0.5
	m.rim_tint = 0.4
	_c[key] = m
	return m


static func wallpaper() -> StandardMaterial3D:
	if _c.has("wallpaper"):
		return _c["wallpaper"]
	var w := 128
	var img := Image.create(w, w, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for y in w:
		for x in w:
			var u := float(x % 32) - 16.0
			var v := float(y % 32) - 16.0
			var d := absf(u) + absf(v)
			var c := Color(0.1, 0.17, 0.13)
			if d < 11.0 and d > 9.0:
				c = Color(0.3, 0.24, 0.12)
			elif d < 5.0:
				c = Color(0.15, 0.25, 0.19)
			elif d < 2.0:
				c = Color(0.28, 0.23, 0.12)
			if x % 32 == 0 or x % 32 == 31:
				c = Color(0.24, 0.2, 0.1)
			var n := rng.randf_range(-0.02, 0.02)
			img.set_pixel(x, y, Color(c.r + n, c.g + n, c.b + n))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.9
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(1.3, 1.3, 1.3)
	_c["wallpaper"] = m
	return m


static func book_mat() -> StandardMaterial3D:
	if _c.has("bookmat"):
		return _c["bookmat"]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.78
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_c["bookmat"] = m
	return m


static func glass() -> StandardMaterial3D:
	if _c.has("glass"):
		return _c["glass"]
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.74, 0.86, 0.88, 0.17)
	m.roughness = 0.04
	m.metallic_specular = 0.9
	# لمعان حوافّ (Fresnel) وطبقة لمعة إضافية فوق السطح — زجاج حقيقي لا بلاستيك شفاف مسطّح
	m.rim_enabled = true
	m.rim = 0.55
	m.rim_tint = 0.85
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.03
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_c["glass"] = m
	return m


static func flame_mat() -> StandardMaterial3D:
	if _c.has("flame"):
		return _c["flame"]
	var m := Build.emissive(Color(1.0, 0.74, 0.32), 4.5)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_c["flame"] = m
	return m


static func solid(parent: Node3D, size: Vector3, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	parent.add_child(body)
	return body


static func _node(parent: Node3D, pos: Vector3, rot_deg := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees = rot_deg
	parent.add_child(n)
	return n


# ------------------------------------------------------------------ كتب ورفوف

static func _add_box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color, rot_z := 0.0) -> void:
	var b := Basis(Vector3(0, 0, 1), rot_z)
	var h := s / 2.0
	for f in FACES:
		var n: Vector3 = f[0]
		var t1: Vector3 = f[1]
		var t2: Vector3 = f[2]
		var fc: Vector3 = c + b * (n * h)
		var a1: Vector3 = b * (t1 * h)
		var a2: Vector3 = b * (t2 * h)
		var wn: Vector3 = b * n
		var p0: Vector3 = fc - a1 - a2
		var p1: Vector3 = fc + a1 - a2
		var p2: Vector3 = fc + a1 + a2
		var p3: Vector3 = fc - a1 + a2
		var order: Array = [p0, p2, p1, p0, p3, p2]
		for p: Vector3 in order:
			st.set_color(col)
			st.set_normal(wn)
			st.add_vertex(p)


## صف كتب واقف على رف (مدمج في شبكة واحدة بألوان رؤوس). pos = منتصف الصف على سطح الرف.
static func book_row(parent: Node3D, pos: Vector3, width: float, depth: float, hmax: float, seed_v: int) -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pal: Array = [Color(0.36, 0.07, 0.06), Color(0.07, 0.2, 0.12), Color(0.1, 0.13, 0.3), Color(0.3, 0.19, 0.08),
		Color(0.16, 0.15, 0.14), Color(0.36, 0.28, 0.14), Color(0.24, 0.07, 0.17), Color(0.12, 0.23, 0.24),
		Color(0.45, 0.35, 0.22), Color(0.5, 0.12, 0.1)]
	var gold := Color(0.78, 0.6, 0.24)
	var label := Color(0.78, 0.72, 0.55)
	var x := -width / 2.0 + 0.01
	while x < width / 2.0 - 0.07:
		if rng.randf() < 0.05 and x < width / 2.0 - 0.4:
			# كتب مرصوصة أفقياً
			var n := rng.randi_range(2, 4)
			var sw := rng.randf_range(0.2, 0.28)
			var yy := 0.0
			for k in n:
				var th := rng.randf_range(0.03, 0.055)
				var col: Color = pal[rng.randi() % pal.size()]
				var bd2 := depth * rng.randf_range(0.8, 0.95)
				_add_box(st, Vector3(x + sw / 2.0 + rng.randf_range(-0.01, 0.01), yy + th / 2.0, (depth - bd2) / 2.0 - 0.01),
					Vector3(sw, th, bd2), col, 0.0)
				yy += th
			x += sw + 0.03
			continue
		var bw := rng.randf_range(0.022, 0.058)
		var bh := hmax * rng.randf_range(0.62, 1.0)
		var bd := depth * rng.randf_range(0.8, 0.96)
		var col2: Color = pal[rng.randi() % pal.size()]
		col2 = col2.lightened(rng.randf_range(-0.04, 0.08))
		var cz := (depth - bd) / 2.0 - rng.randf_range(0.0, 0.025)
		var lean := 0.0
		if rng.randf() < 0.05:
			lean = rng.randf_range(-0.2, 0.2)
		var pivot := Vector3(x + bw / 2.0, 0.0, cz)
		var center: Vector3 = pivot + Basis(Vector3(0, 0, 1), lean) * Vector3(0, bh / 2.0, 0)
		_add_box(st, center, Vector3(bw, bh, bd), col2, lean)
		if absf(lean) < 0.001:
			var zf := cz + bd / 2.0 + 0.001
			var r := rng.randf()
			if r < 0.55:
				_add_box(st, Vector3(pivot.x, bh * 0.88, zf), Vector3(bw * 1.01, 0.012, 0.003), gold, 0.0)
				_add_box(st, Vector3(pivot.x, bh * 0.1, zf), Vector3(bw * 1.01, 0.012, 0.003), gold, 0.0)
			if r > 0.45 and bw > 0.03:
				_add_box(st, Vector3(pivot.x, bh * 0.55, zf), Vector3(bw * 0.72, 0.05, 0.003), label, 0.0)
		x += bw + rng.randf_range(0.0, 0.004)
		if rng.randf() < 0.025:
			x += rng.randf_range(0.05, 0.16)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = book_mat()
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## وحدة رفوف مكتبة (الواجهة نحو +Z المحلي). gap_row/gap_x/gap_w: فجوة في رف معيّن لوضع كتب تفاعلية.
static func shelf_unit(parent: Node3D, pos: Vector3, yaw_deg: float, w := 1.9, h := 3.1, d := 0.42, seed_v := 1,
		gap_row := -1, gap_x := 0.0, gap_w := 0.0, solid_body := true) -> Dictionary:
	var root := _node(parent, pos, Vector3(0, yaw_deg, 0))
	var wood := dark_wood()
	var t := 0.045
	Build.box(root, Vector3(t, h, d), Vector3(-w / 2.0 + t / 2.0, h / 2.0, 0.0), wood, false)
	Build.box(root, Vector3(t, h, d), Vector3(w / 2.0 - t / 2.0, h / 2.0, 0.0), wood, false)
	Build.box(root, Vector3(w, h, 0.02), Vector3(0, h / 2.0, -d / 2.0 + 0.01), back_wood(), false)
	Build.box(root, Vector3(w, 0.12, d + 0.02), Vector3(0, 0.06, 0.01), wood, false)
	Build.box(root, Vector3(w + 0.08, 0.07, d + 0.06), Vector3(0, h + 0.035, 0.02), wood, false)
	Build.box(root, Vector3(w + 0.14, 0.03, d + 0.1), Vector3(0, h + 0.085, 0.03), wood, false)
	var rows := 5
	var step := (h - 0.12) / float(rows)
	var ys: Array = []
	var rw := w - 2.0 * t - 0.03
	for i in rows:
		var y := 0.12 + step * float(i)
		ys.append(y)
		Build.box(root, Vector3(w - 2.0 * t, 0.025, d - 0.02), Vector3(0, y - 0.0125, 0.0), wood, false)
		var hmax := step - 0.07
		if i == gap_row:
			var left_w := (gap_x - gap_w / 2.0) + rw / 2.0
			var right_w := rw / 2.0 - (gap_x + gap_w / 2.0)
			if left_w > 0.1:
				book_row(root, Vector3(-rw / 2.0 + left_w / 2.0, y, 0.0), left_w, d - 0.06, hmax, seed_v * 31 + i)
			if right_w > 0.1:
				book_row(root, Vector3(rw / 2.0 - right_w / 2.0, y, 0.0), right_w, d - 0.06, hmax, seed_v * 37 + i)
		else:
			book_row(root, Vector3(0, y, 0.0), rw, d - 0.06, hmax, seed_v * 29 + i)
	Build.box(root, Vector3(w - 2.0 * t, 0.03, d - 0.02), Vector3(0, h - 0.015, 0.0), wood, false)
	if solid_body:
		solid(root, Vector3(w, h, d), Vector3(0, h / 2.0, 0))
	return {"root": root, "ys": ys, "w": w, "h": h, "d": d}


# ------------------------------------------------------------------ شبكة حديدية

## قضبان رأسية متتابعة بين x0 و x1 عند z (MultiMesh: رسمة واحدة) مع رؤوس رمحية
static func bar_set(parent: Node3D, x0: float, x1: float, z: float, h: float, spacing := 0.12) -> void:
	var count := int(floor((x1 - x0) / spacing)) + 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var cm := CylinderMesh.new()
	cm.top_radius = 0.014
	cm.bottom_radius = 0.014
	cm.height = h
	cm.radial_segments = 8
	cm.rings = 1
	mm.mesh = cm
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x0 + float(i) * spacing, h / 2.0, z)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = iron()
	parent.add_child(mi)
	var mm2 := MultiMesh.new()
	mm2.transform_format = MultiMesh.TRANSFORM_3D
	var tip := CylinderMesh.new()
	tip.top_radius = 0.0
	tip.bottom_radius = 0.026
	tip.height = 0.1
	tip.radial_segments = 8
	tip.rings = 1
	mm2.mesh = tip
	mm2.instance_count = count
	for i in count:
		mm2.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x0 + float(i) * spacing, h + 0.05, z)))
	var mi2 := MultiMeshInstance3D.new()
	mi2.multimesh = mm2
	mi2.material_override = iron()
	parent.add_child(mi2)


## إطار الشبكة: سكك أفقية
static func grille_rails(parent: Node3D, x0: float, x1: float, z: float, h: float) -> void:
	var m := iron()
	var cx := (x0 + x1) / 2.0
	var len := x1 - x0
	for y in [0.12, 0.9, 1.8, h - 0.06]:
		Build.box(parent, Vector3(len, 0.05, 0.05), Vector3(cx, y, z), m, false)


## البوابة المنزلقة: أصل المحور عند مركز الأسفل. تُرفع للأعلى عند الفتح.
static func iron_gate(parent: Node3D, pos: Vector3, width: float, h: float) -> Node3D:
	var g := _node(parent, pos)
	var m := iron()
	var n := int(width / 0.12)
	for i in n + 1:
		var x := -width / 2.0 + float(i) * (width / float(n))
		Build.cyl(g, 0.016, h, Vector3(x, h / 2.0, 0), m, Vector3.ZERO, false, 8)
		var tip := Build.cyl(g, 0.001, 0.1, Vector3(x, h + 0.05, 0), m, Vector3.ZERO, false, 8)
		(tip.mesh as CylinderMesh).bottom_radius = 0.026
	for y in [0.12, 0.9, 1.8, h - 0.06]:
		Build.box(g, Vector3(width, 0.06, 0.06), Vector3(0, y, 0), m, false)
	# قفل نحاسي كبير في المنتصف
	var br := brass()
	Build.box(g, Vector3(0.3, 0.3, 0.05), Vector3(0, 0.9, 0.0), m, false)
	Build.cyl(g, 0.1, 0.06, Vector3(0, 0.9, 0.03), br, Vector3(90, 0, 0), false, 20)
	Build.cyl(g, 0.018, 0.07, Vector3(0, 0.9, 0.065), iron(), Vector3(90, 0, 0), false, 10)
	solid(g, Vector3(width, h, 0.12), Vector3(0, h / 2.0, 0))
	return g


# ------------------------------------------------------------------ إضاءة بالشموع

static func _flame(parent: Node3D, pos: Vector3) -> MeshInstance3D:
	var f := Build.sphere(parent, 0.011, pos, flame_mat())
	f.scale = Vector3(0.7, 1.7, 0.7)
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Build.glow_sprite(parent, pos + Vector3(0, 0.004, 0), 0.13, Color(1.0, 0.65, 0.3, 0.5))
	return f


static func _candle_light(parent: Node3D, pos: Vector3, energy: float, rng_m: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = Color(1.0, 0.7, 0.4)
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.3
	l.light_specular = 0.5
	parent.add_child(l)
	return l


## شمعدان بنحاسي بعدة شموع. يعيد {node, light, flames}
static func candelabra(parent: Node3D, pos: Vector3, arms := 3) -> Dictionary:
	var n := _node(parent, pos)
	var br := brass()
	var wax := _m(Color(0.9, 0.85, 0.7), 0.7)
	Build.cyl(n, 0.09, 0.025, Vector3(0, 0.0125, 0), br, Vector3.ZERO, false, 16)
	Build.cyl(n, 0.045, 0.03, Vector3(0, 0.04, 0), br, Vector3.ZERO, false, 12)
	Build.cyl(n, 0.014, 0.34, Vector3(0, 0.2, 0), br, Vector3.ZERO, false, 10)
	Build.sphere(n, 0.03, Vector3(0, 0.17, 0), br)
	var span := float(arms - 1) * 0.11
	Build.cyl(n, 0.007, span + 0.02, Vector3(0, 0.36, 0), br, Vector3(0, 0, 90), false, 8)
	var flames: Array = []
	var wrng := RandomNumberGenerator.new()
	wrng.seed = 909
	for k in arms:
		var x := (float(k) - float(arms - 1) / 2.0) * 0.11
		Build.cyl(n, 0.018, 0.012, Vector3(x, 0.366, 0), br, Vector3.ZERO, false, 10)
		var ch := 0.08 + 0.025 * float(k % 2)
		Build.cyl(n, 0.011, ch, Vector3(x, 0.372 + ch / 2.0, 0), wax, Vector3.ZERO, false, 10)
		# قطرات شمع ذائب متجمّدة على جانب الشمعة — تفصيل واقعي يكسر الملاسة المثالية
		for d in wrng.randi_range(2, 3):
			var da := wrng.randf_range(0.0, TAU)
			var dh := wrng.randf_range(ch * 0.25, ch * 0.75)
			Build.cyl(n, 0.0035, dh, Vector3(x + cos(da) * 0.011, 0.372 + ch - dh / 2.0 - wrng.randf_range(0.0, 0.015), sin(da) * 0.011),
				wax, Vector3.ZERO, false, 5)
		flames.append(_flame(n, Vector3(x, 0.372 + ch + 0.016, 0)))
	# بركة شمع صغيرة سالت فوق القاعدة النحاسية حول الذراع الوسطى
	Build.cyl(n, 0.065, 0.004, Vector3(0, 0.0255, 0), wax, Vector3.ZERO, false, 14)
	var light := _candle_light(n, Vector3(0, 0.55, 0), 0.9, 4.8)
	return {"node": n, "light": light, "flames": flames}


## ثريّا حديدية بحلقة وثماني شموع. pos = موضع الحلقة. تتدلّى بسلاسل نحو السقف عند y = ceil_y.
static func chandelier(parent: Node3D, pos: Vector3, ceil_y: float) -> Dictionary:
	var n := _node(parent, pos)
	var m := iron()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.5
	tm.outer_radius = 0.57
	tm.rings = 28
	tm.ring_segments = 8
	var ring := MeshInstance3D.new()
	ring.mesh = tm
	ring.material_override = m
	n.add_child(ring)
	var drop := ceil_y - pos.y
	var apex := Vector3(0, drop * 0.75, 0)
	Build.cyl(n, 0.012, drop - apex.y + 0.05, Vector3(0, (apex.y + drop) / 2.0, 0), m, Vector3.ZERO, false, 6)
	for k in 4:
		var a := TAU * float(k) / 4.0
		var pp := Vector3(cos(a) * 0.53, 0.0, sin(a) * 0.53)
		var dirv := apex - pp
		var ch := Build.cyl(n, 0.006, dirv.length(), (pp + apex) / 2.0, m, Vector3.ZERO, false, 5)
		ch.basis = Basis(Quaternion(Vector3.UP, dirv.normalized()))
	var wax := _m(Color(0.9, 0.85, 0.7), 0.7)
	var flames: Array = []
	for k in 8:
		var a2 := TAU * float(k) / 8.0
		var cp := Vector3(cos(a2) * 0.535, 0.0, sin(a2) * 0.535)
		Build.cyl(n, 0.017, 0.02, cp + Vector3(0, 0.02, 0), brass(), Vector3.ZERO, false, 8)
		Build.cyl(n, 0.012, 0.1, cp + Vector3(0, 0.08, 0), wax, Vector3.ZERO, false, 8)
		flames.append(_flame(n, cp + Vector3(0, 0.146, 0)))
	var light := _candle_light(n, Vector3(0, 0.3, 0), 1.0, 8.5)
	return {"node": n, "light": light, "flames": flames}


# ------------------------------------------------------------------ مدفأة

## مدفأة حجرية مطفأة بجمر متوهج، ملاصقة للجدار عند z=0 (+Z نحو الغرفة)
static func fireplace(parent: Node3D, pos: Vector3, ceil_y: float) -> Dictionary:
	var n := _node(parent, pos)
	var st := stone()
	var wood := dark_wood()
	Build.box(n, Vector3(0.38, 1.55, 0.5), Vector3(-0.76, 0.775, 0.25), st, true)
	Build.box(n, Vector3(0.38, 1.55, 0.5), Vector3(0.76, 0.775, 0.25), st, true)
	Build.box(n, Vector3(1.9, 0.26, 0.5), Vector3(0, 1.68, 0.25), st, false)
	Build.box(n, Vector3(2.2, 0.07, 0.62), Vector3(0, 1.845, 0.3), wood, false)
	Build.box(n, Vector3(1.9, ceil_y - 1.88, 0.34), Vector3(0, 1.88 + (ceil_y - 1.88) / 2.0, 0.17), st, false)
	Build.box(n, Vector3(1.14, 1.4, 0.03), Vector3(0, 0.72, 0.03), _m(Color(0.02, 0.018, 0.016), 1.0), false)
	Build.box(n, Vector3(2.1, 0.04, 0.9), Vector3(0, 0.02, 0.62), st, false)
	# كتيفتان حجريتان تحت الرف (مظهر منحوت بدل رف عائم)
	for sx in [-1.0, 1.0]:
		Build.box(n, Vector3(0.12, 0.12, 0.3), Vector3(sx * 0.92, 1.78, 0.25), st, false, Vector3(0, 0, 45))
	# شبكة حديد زهر أمام الموقد (سياج واقٍ واقعي)
	var ir := iron()
	for k in 5:
		Build.cyl(n, 0.011, 0.44, Vector3(-0.38 + k * 0.19, 0.265, 0.34), ir, Vector3(90, 0, 0), false, 8)
	Build.cyl(n, 0.016, 0.84, Vector3(0, 0.045, 0.34), ir, Vector3(0, 0, 90), false, 10)
	Build.cyl(n, 0.016, 0.84, Vector3(0, 0.485, 0.34), ir, Vector3(0, 0, 90), false, 10)
	# حطب متفحم وجمر
	var log_m := _m(Color(0.04, 0.03, 0.025), 0.95)
	Build.cyl(n, 0.07, 0.8, Vector3(0, 0.1, 0.25), log_m, Vector3(0, 0, 90), false, 8)
	Build.cyl(n, 0.06, 0.7, Vector3(0.05, 0.19, 0.2), log_m, Vector3(0, 25, 90), false, 8)
	var ember := Build.emissive(Color(1.0, 0.32, 0.06), 1.6)
	for k in 7:
		var e := Build.sphere(n, 0.045, Vector3(-0.32 + float(k) * 0.11, 0.045, 0.22 + float(k % 3) * 0.05), ember)
		e.scale = Vector3(1.0, 0.45, 0.8)
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# ألسنة لهب متراقصة: قاعدة برتقالية كبيرة + لُب أصفر-أبيض ساطع لكل لسان، بتمايل أفقي وميل عضوي
	var fire_a := Build.emissive(Color(0.95, 0.34, 0.04), 2.8)
	fire_a.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var fire_core := Build.emissive(Color(1.0, 0.86, 0.42), 4.6)
	fire_core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var fire_tip := Build.emissive(Color(1.0, 0.95, 0.75), 3.4)
	fire_tip.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var flames: Array = []
	var spec := [[-0.3, 0.19, 0.5], [-0.17, 0.22, 0.68], [-0.02, 0.2, 0.58], [0.1, 0.23, 0.72],
		[0.24, 0.2, 0.52], [0.34, 0.16, 0.38], [-0.08, 0.15, 0.34], [0.17, 0.14, 0.3]]

	var add_flame := func(sp: Array, mat: StandardMaterial3D, base_pos: Vector3, w_mul: float, h_mul: float, ph_off: float) -> MeshInstance3D:
		var f := Build.sphere(n, 0.1, base_pos, mat)
		f.scale = Vector3(float(sp[1]) * w_mul, float(sp[2]) * h_mul, 0.8 * w_mul / 4.0)
		f.set_meta("bs", f.scale)
		f.set_meta("bp", base_pos)
		f.set_meta("ph", float(sp[0]) * 7.0 + ph_off)
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return f
	for k in spec.size():
		var sp: Array = spec[k]
		var base_pos := Vector3(float(sp[0]), 0.14 + float(sp[2]) * 0.46, 0.24 + (0.03 if k % 2 == 0 else -0.02))
		# القاعدة البرتقالية العريضة
		flames.append(add_flame.call(sp, fire_a, base_pos, 4.0, 5.0, float(k) * 1.7))
		# لُب داخلي أسطع وأصغر وأعلى قليلاً لكل لسان، وطرف شديد السطوع لبعضها
		var core_pos: Vector3 = base_pos + Vector3(0, float(sp[2]) * 0.16, 0.012)
		flames.append(add_flame.call(sp, fire_core, core_pos, 2.1, 3.0, float(k) * 1.7 + 0.9))
		if k % 2 == 0:
			var tip_pos: Vector3 = base_pos + Vector3(0, float(sp[2]) * 0.32, 0.02)
			flames.append(add_flame.call(sp, fire_tip, tip_pos, 1.1, 1.6, float(k) * 1.7 + 1.6))
	Build.glow_sprite(n, Vector3(0, 0.45, 0.2), 1.7, Color(1.0, 0.5, 0.15, 0.55))
	# فتحة الأسود على الأرضية أمام المدفأة
	Build.stain(n, Vector3(0, 0.045, 0.7), Vector2(1.6, 0.9), Vector3(-90, 0, 0), Color(0.0, 0.0, 0.0, 0.5))
	return {"node": n, "ember": ember, "fire": flames}


# ------------------------------------------------------------------ ساعة الجد

## ساعة جد كاملة. يعيد {root, hand_h, hand_m, door, door_body, pendulum, wheel_h, wheel_m, bodies}
static func grandfather_clock(parent: Node3D, pos: Vector3, yaw_deg := 0.0) -> Dictionary:
	var root := _node(parent, pos, Vector3(0, yaw_deg, 0))
	var wood := dark_wood()
	var br := brass()
	var dark := _m(Color(0.04, 0.03, 0.025), 0.9)
	# قاعدة وجسم مجوّف
	Build.box(root, Vector3(0.66, 0.24, 0.4), Vector3(0, 0.12, 0.2), wood, false)
	Build.box(root, Vector3(0.72, 0.04, 0.44), Vector3(0, 0.26, 0.2), wood, false)
	for sx in [-1.0, 1.0]:
		Build.box(root, Vector3(0.035, 1.12, 0.3), Vector3(sx * 0.2375, 0.84, 0.17), wood, false)
	Build.box(root, Vector3(0.5, 1.12, 0.02), Vector3(0, 0.84, 0.03), dark, false)
	Build.box(root, Vector3(0.5, 0.03, 0.3), Vector3(0, 0.285, 0.17), wood, false)
	Build.box(root, Vector3(0.5, 0.03, 0.3), Vector3(0, 1.385, 0.17), wood, false)
	solid(root, Vector3(0.66, 2.2, 0.4), Vector3(0, 1.1, 0.2))
	# باب زجاجي بمفصلة على الجانب الأيسر
	var door := _node(root, Vector3(-0.22, 0.84, 0.325))
	Build.box(door, Vector3(0.44, 0.03, 0.03), Vector3(0.22, 0.545, 0), wood, false)
	Build.box(door, Vector3(0.44, 0.03, 0.03), Vector3(0.22, -0.545, 0), wood, false)
	Build.box(door, Vector3(0.03, 1.12, 0.03), Vector3(0.015, 0, 0), wood, false)
	Build.box(door, Vector3(0.03, 1.12, 0.03), Vector3(0.425, 0, 0), wood, false)
	Build.box(door, Vector3(0.4, 1.06, 0.006), Vector3(0.22, 0, 0.002), glass(), false)
	Build.cyl(door, 0.022, 0.01, Vector3(0.38, 0.0, 0.025), br, Vector3(90, 0, 0), false, 12)
	Build.cyl(door, 0.006, 0.012, Vector3(0.38, 0.0, 0.03), dark, Vector3(90, 0, 0), false, 8)
	var door_body := Build.interact_body(door, "clock_door", Vector3(0.44, 1.1, 0.08), Vector3(0.22, 0, 0))
	# الداخل: بندول وثقلان
	var pend := _node(root, Vector3(0, 1.34, 0.12))
	Build.cyl(pend, 0.004, 0.6, Vector3(0, -0.3, 0), br, Vector3.ZERO, false, 6)
	Build.cyl(pend, 0.085, 0.012, Vector3(0, -0.6, 0), br, Vector3(90, 0, 0), false, 24)
	Build.cyl(pend, 0.05, 0.016, Vector3(0, -0.6, 0.004), brass(), Vector3(90, 0, 0), false, 16)
	for sx in [-1.0, 1.0]:
		Build.cyl(root, 0.034, 0.22, Vector3(sx * 0.14, 0.78, 0.07), br, Vector3.ZERO, false, 12)
		Build.cyl(root, 0.003, 0.5, Vector3(sx * 0.14, 1.14, 0.07), br, Vector3.ZERO, false, 4)
	# عجلتا الضبط (خلف الزجاج): الساعات يساراً والدقائق يميناً
	var wheels: Array = []
	for k in 2:
		var sx := -1.0 if k == 0 else 1.0
		var wn := _node(root, Vector3(sx * 0.11, 0.45, 0.16))
		Build.cyl(wn, 0.065, 0.03, Vector3.ZERO, br, Vector3(90, 0, 0), false, 20)
		Build.cyl(wn, 0.03, 0.04, Vector3(0, 0, 0.02), br, Vector3(90, 0, 0), false, 12)
		Build.box(wn, Vector3(0.14, 0.014, 0.014), Vector3(0, 0, 0.04), br, false)
		Build.box(wn, Vector3(0.014, 0.14, 0.014), Vector3(0, 0, 0.04), br, false)
		wheels.append(wn)
	var bodies: Array = []
	bodies.append(Build.interact_body(root, "clock_h", Vector3(0.17, 0.17, 0.09), Vector3(-0.11, 0.45, 0.2)))
	bodies.append(Build.interact_body(root, "clock_m", Vector3(0.17, 0.17, 0.09), Vector3(0.11, 0.45, 0.2)))
	Build.label3d(root, "ساعات", Vector3(-0.11, 0.57, 0.2), 26, Color(0.95, 0.8, 0.45), Vector3.ZERO, false, 0.0013)
	Build.label3d(root, "دقائق", Vector3(0.11, 0.57, 0.2), 26, Color(0.95, 0.8, 0.45), Vector3.ZERO, false, 0.0013)
	# المقدمة العلوية (الغطاء) وقرص الساعة
	Build.box(root, Vector3(0.62, 0.62, 0.38), Vector3(0, 1.7, 0.19), wood, false)
	Build.box(root, Vector3(0.74, 0.07, 0.46), Vector3(0, 2.04, 0.2), wood, false)
	Build.box(root, Vector3(0.52, 0.06, 0.4), Vector3(0, 2.1, 0.2), wood, false)
	Build.sphere(root, 0.035, Vector3(0, 2.17, 0.2), br)
	for sx in [-1.0, 1.0]:
		Build.sphere(root, 0.025, Vector3(sx * 0.3, 2.1, 0.2), br)
		Build.cyl(root, 0.03, 0.55, Vector3(sx * 0.33, 1.7, 0.4), wood, Vector3.ZERO, false, 10)
	Build.cyl(root, 0.255, 0.03, Vector3(0, 1.72, 0.395), br, Vector3(90, 0, 0), false, 32)
	Build.cyl(root, 0.225, 0.034, Vector3(0, 1.72, 0.396), _m(Color(0.86, 0.82, 0.68), 0.6), Vector3(90, 0, 0), false, 32)
	var roman: Array = ["XII", "I", "II", "III", "IIII", "V", "VI", "VII", "VIII", "IX", "X", "XI"]
	for k in 12:
		var a := TAU * float(k) / 12.0
		Build.label3d(root, str(roman[k]), Vector3(sin(a) * 0.178, 1.72 + cos(a) * 0.178, 0.4142), 20,
			Color(0.1, 0.07, 0.05), Vector3.ZERO, false, 0.0011)
	var hand_m := _node(root, Vector3(0, 1.72, 0.416))
	Build.box(hand_m, Vector3(0.011, 0.17, 0.003), Vector3(0, 0.07, 0), dark, false)
	var hand_h := _node(root, Vector3(0, 1.72, 0.4195))
	Build.box(hand_h, Vector3(0.019, 0.11, 0.003), Vector3(0, 0.04, 0), dark, false)
	Build.sphere(root, 0.014, Vector3(0, 1.72, 0.422), br)
	return {"root": root, "hand_h": hand_h, "hand_m": hand_m, "door": door, "door_body": door_body,
		"pendulum": pend, "wheel_h": wheels[0], "wheel_m": wheels[1], "bodies": bodies}


# ------------------------------------------------------------------ ألغاز: لوح حجري، علبة عرض، مفتاح، مصباح فوق بنفسجي

## لوح حجري على الأرض بحلقة متوهجة. يعيد {root, ring}
## يرسم محيط رمز (symbol_points) كخط متوهج منقوش بدل أيقونة مسطحة مصمتة (يبدو كنقش لا كواجهة لعبة)
static func _rune_outline(parent: Node3D, points: PackedVector2Array, scale: float, pos: Vector3, mat: Material) -> void:
	var holder := _node(parent, pos, Vector3(-90, 0, 0))
	var cnt := points.size()
	for i in cnt:
		var a: Vector2 = points[i] * scale
		var b: Vector2 = points[(i + 1) % cnt] * scale
		var seg := b - a
		var ln := seg.length()
		if ln < 0.001:
			continue
		var mid := (a + b) * 0.5
		var bm := BoxMesh.new()
		bm.size = Vector3(ln + 0.012, 0.016, 0.016)
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = mat
		mi.position = Vector3(mid.x, mid.y, 0)
		mi.rotation_degrees = Vector3(0, 0, rad_to_deg(seg.angle()))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
		var sm := SphereMesh.new()
		sm.radius = 0.009
		sm.height = 0.018
		var sv := MeshInstance3D.new()
		sv.mesh = sm
		sv.material_override = mat
		sv.position = Vector3(a.x, a.y, 0)
		sv.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(sv)


static func stone_plate(parent: Node3D, pos: Vector3, glyph: int) -> Dictionary:
	var n := _node(parent, pos)
	var st := stone()
	Build.box(n, Vector3(1.1, 0.02, 1.1), Vector3(0, 0.01, 0), st, false)
	Build.box(n, Vector3(1.0, 0.032, 1.0), Vector3(0, 0.016, 0), st, false)
	# حفرة ضحلة محفورة في الحجر يجلس فيها الرمز (نقش حجري حقيقي خشن، لا قرص معدني لامع)
	var dish_m := _m(Color(0.065, 0.06, 0.055), 0.05)
	dish_m.roughness = 0.92
	Build.cyl(n, 0.37, 0.008, Vector3(0, 0.029, 0), dish_m, Vector3.ZERO, false, 28)
	# تشققات وتآكل حجري قديم حول الحفرة
	var crack_m := _m(Color(0.03, 0.028, 0.025), 0.9)
	var crng := RandomNumberGenerator.new()
	crng.seed = glyph * 97 + 11
	for k in 5:
		var ca := TAU * float(k) / 5.0 + crng.randf_range(-0.3, 0.3)
		var cr := crng.randf_range(0.4, 0.49)
		Build.box(n, Vector3(0.012, 0.003, crng.randf_range(0.1, 0.22)), Vector3(cos(ca) * cr, 0.0205, sin(ca) * cr),
			crack_m, false, Vector3(0, -rad_to_deg(ca), 0))
	var ring_m := Build.emissive(Color(1.0, 0.55, 0.15), 0.0)
	ring_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var tm := TorusMesh.new()
	tm.inner_radius = 0.3
	tm.outer_radius = 0.35
	tm.rings = 32
	tm.ring_segments = 12
	var ring := MeshInstance3D.new()
	ring.mesh = tm
	ring.material_override = ring_m
	ring.position = Vector3(0, 0.034, 0)
	ring.scale = Vector3(1.0, 0.2, 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(ring)
	_rune_outline(n, Build.symbol_points(glyph), 0.17, Vector3(0, 0.0345, 0), ring_m)
	for k in 4:
		var a := TAU * float(k) / 4.0 + PI / 4.0
		Build.box(n, Vector3(0.05, 0.004, 0.14), Vector3(cos(a) * 0.43, 0.034, sin(a) * 0.43), ring_m, false,
			Vector3(0, -rad_to_deg(a), 0))
	# كسور حجرية تقطع الحلقة في نقاط عشوائية: دائرة أثر قديم بالية، لا حلقة واجهة لعبة ناعمة
	for k in 7:
		var ba := TAU * float(k) / 7.0 + crng.randf_range(-0.12, 0.12)
		Build.box(n, Vector3(0.1, 0.012, 0.03), Vector3(cos(ba) * 0.325, 0.036, sin(ba) * 0.325), dish_m, false,
			Vector3(0, -rad_to_deg(ba), 0))
	# توهّج أرضي ناعم ينبثق من الحجر عند التفعيل، بدل الحلقة المسطحة وحدها
	var halo := Build.glow_sprite(n, Vector3(0, 0.05, 0), 1.3, Color(1.0, 0.55, 0.18, 0.0))
	var halo_mat := halo.material_override as StandardMaterial3D
	return {"root": n, "ring": ring_m, "halo_mat": halo_mat}


## علبة عرض زجاجية على قاعدة، يرتفع غطاؤها. يعيد {root, lid, lid_body, key_pos}
static func display_case(parent: Node3D, pos: Vector3) -> Dictionary:
	var n := _node(parent, pos)
	var wood := dark_wood()
	var br := brass()
	Build.box(n, Vector3(0.74, 0.1, 0.74), Vector3(0, 0.05, 0), wood, false)
	Build.box(n, Vector3(0.6, 0.78, 0.6), Vector3(0, 0.49, 0), wood, false)
	Build.box(n, Vector3(0.74, 0.06, 0.74), Vector3(0, 0.91, 0), wood, false)
	solid(n, Vector3(0.74, 0.94, 0.74), Vector3(0, 0.47, 0))
	Build.box(n, Vector3(0.34, 0.04, 0.24), Vector3(0, 0.96, 0), velvet(Color(0.45, 0.05, 0.08)), false)
	var lid := _node(n, Vector3(0, 0.94, 0))
	Build.box(lid, Vector3(0.6, 0.4, 0.6), Vector3(0, 0.2, 0), glass(), false)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			Build.box(lid, Vector3(0.025, 0.4, 0.025), Vector3(sx * 0.3, 0.2, sz * 0.3), br, false)
	for sx in [-1.0, 1.0]:
		Build.box(lid, Vector3(0.025, 0.025, 0.63), Vector3(sx * 0.3, 0.4, 0), br, false)
	for sz in [-1.0, 1.0]:
		Build.box(lid, Vector3(0.63, 0.025, 0.025), Vector3(0, 0.4, sz * 0.3), br, false)
	var lid_body := solid(lid, Vector3(0.62, 0.42, 0.62), Vector3(0, 0.21, 0))
	lid_body.collision_layer = 1
	Build.box(n, Vector3(0.12, 0.05, 0.004), Vector3(0, 0.12, 0.372), br, false)
	return {"root": n, "lid": lid, "lid_body": lid_body, "key_pos": pos + Vector3(0, 0.99, 0)}


## مفتاح نحاسي قديم عتيق (الأصل عند منتصفه، رأسه نحو -X): سبيكة باتينا داكنة وأسنان أكثر تفصيلاً
static func brass_key() -> Node3D:
	var k := Node3D.new()
	# نحاس عتيق داكن قليلاً عن نحاس المقابض اللامع — مفتاح قديم مستعمل لا إكسسوار جديد
	var br := _m(Color(0.62, 0.46, 0.22), 0.35, 0.85)
	var br_dark := _m(Color(0.38, 0.27, 0.13), 0.55, 0.65)
	var bow := TorusMesh.new()
	bow.inner_radius = 0.019
	bow.outer_radius = 0.037
	bow.rings = 16
	bow.ring_segments = 8
	var bm := MeshInstance3D.new()
	bm.mesh = bow
	bm.material_override = br
	bm.position = Vector3(-0.075, 0, 0)
	bm.rotation_degrees = Vector3(90, 0, 0)
	k.add_child(bm)
	# زخرفة صغيرة داكنة في مركز الحلقة (ملمح مفاتيح عتيقة مزخرفة)
	Build.cyl(k, 0.012, 0.004, Vector3(-0.075, 0, 0.002), br_dark, Vector3(90, 0, 0), false, 6)
	Build.cyl(k, 0.007, 0.13, Vector3(0.0, 0, 0), br, Vector3(0, 0, 90), false, 8)
	# طوق فاصل بين الساق والأسنان
	Build.cyl(k, 0.011, 0.012, Vector3(0.028, 0, 0), br_dark, Vector3(0, 0, 90), false, 8)
	# أسنان أكثر تدرّجاً وعمقاً — شكل مفتاح قفل حقيقي لا نتوءين بسيطين
	Build.box(k, Vector3(0.02, 0.034, 0.007), Vector3(0.05, -0.017, 0), br, false)
	Build.box(k, Vector3(0.016, 0.024, 0.007), Vector3(0.033, -0.012, 0), br, false)
	Build.box(k, Vector3(0.012, 0.015, 0.007), Vector3(0.017, -0.0075, 0), br_dark, false)
	Build.box(k, Vector3(0.008, 0.009, 0.007), Vector3(0.062, -0.0045, 0), br_dark, false)
	return k


## مصباح فوق بنفسجي يدوي: الأمام هو -Z. يعيد {node, light, lens}
static func uv_lamp() -> Dictionary:
	var n := Node3D.new()
	var body := _m(Color(0.05, 0.05, 0.06), 0.4, 0.4)
	Build.cyl(n, 0.022, 0.16, Vector3(0, 0, -0.07), body, Vector3(90, 0, 0), false, 14)
	Build.cyl(n, 0.034, 0.06, Vector3(0, 0, -0.18), body, Vector3(90, 0, 0), false, 16)
	Build.cyl(n, 0.026, 0.05, Vector3(0, -0.04, 0.0), _m(Color(0.02, 0.02, 0.02), 0.9), Vector3(0, 0, 0), false, 10)
	var lens := Build.emissive(Color(0.62, 0.3, 1.0), 4.0)
	lens.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	Build.cyl(n, 0.03, 0.006, Vector3(0, 0, -0.212), lens, Vector3(90, 0, 0), false, 16)
	Build.box(n, Vector3(0.012, 0.01, 0.02), Vector3(0, 0.026, -0.03), _m(Color(0.7, 0.1, 0.1), 0.4), false)
	var light := SpotLight3D.new()
	light.position = Vector3(0, 0, -0.22)
	light.light_color = Color(0.55, 0.22, 1.0)
	light.light_energy = 4.5
	light.spot_range = 8.0
	light.spot_angle = 30.0
	light.spot_angle_attenuation = 1.2
	light.light_specular = 0.2
	light.visible = false
	n.add_child(light)
	return {"node": n, "light": light, "lens": lens}


# ------------------------------------------------------------------ لوحات

static func portrait_texture() -> ImageTexture:
	if _c.has("portrait_tex"):
		return _c["portrait_tex"]
	var w := 224
	var h := 288
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	# شقوق لوحة زيتية قديمة متفرعة (خطوط عشوائية مُقطَّعة مُحسَبة مسبقاً لتسريع الفحص)
	var crack_segs: Array = []
	for _i in 7:
		var cur := Vector2(rng.randf_range(0.1, 0.9), rng.randf_range(0.06, 0.95))
		var ang := rng.randf_range(0.0, TAU)
		for _s in 4:
			ang += rng.randf_range(-0.85, 0.85)
			var nxt: Vector2 = cur + Vector2(cos(ang), sin(ang) * 1.25) * rng.randf_range(0.025, 0.055)
			var sv: Vector2 = nxt - cur
			crack_segs.append([cur, sv, sv.length_squared()])
			cur = nxt
	const CRACK_R2 := 0.0022 * 0.0022
	for y in h:
		for x in w:
			var fx := float(x) / float(w)
			var fy := float(y) / float(h)
			var p := Vector2(fx, fy)
			# عدم تناظر خفيف في نصف الوجه الأيمن — ملمح "غير سليم" مقلق دون أن يكون كرتونياً
			var fxa := fx + (fy - 0.3) * 0.022 if fx > 0.5 else fx
			var c := Color(0.12, 0.095, 0.06).lerp(Color(0.03, 0.03, 0.03), fy)
			if fy > 0.62 and absf(fx - 0.5) < 0.12 + (fy - 0.62) * 0.9:
				c = Color(0.02, 0.02, 0.025)
			if fy > 0.6 and fy < 0.69 and absf(fx - 0.5) < 0.085:
				c = Color(0.6, 0.57, 0.5)
			var hx := (fxa - 0.5) / 0.17
			var hy := (fy - 0.37) / 0.23
			var hd := hx * hx + hy * hy
			if hd < 1.0:
				var shade := clampf(1.0 - hd, 0.0, 1.0)
				# بشرة شاحبة مريضة رمادية-خضراء بدل اللون الدافئ الصحي
				c = Color(0.3, 0.32, 0.27).lerp(Color(0.56, 0.54, 0.45), shade * 0.75 + (0.5 - fx) * 0.3)
				if fy < 0.25:
					c = Color(0.045, 0.04, 0.035)
				# تجاويف خدّين غائرة
				if Vector2(fxa - 0.37, fy - 0.47).length() < 0.095 or Vector2(fxa - 0.63, fy - 0.47).length() < 0.095:
					c = c.darkened(0.32)
			for ex: float in [0.435, 0.565]:
				var dx := (fxa - ex) / 0.036
				var dy := (fy - 0.345) / 0.021
				if dx * dx + dy * dy < 1.0:
					# بياض عين مُصفرّ مُتعب، مع عروق دم خفيفة عشوائية
					c = Color(0.7, 0.66, 0.52)
					if rng.randf() < 0.12:
						c = c.lerp(Color(0.5, 0.07, 0.05), 0.45)
				# محجر غائر وداكن جداً حول العين — أهمّ ملمح الرعب في الوجه
				var sx := (fxa - ex) / 0.054
				var sy := (fy - 0.321) / 0.021
				if sx * sx + sy * sy < 1.0:
					c = Color(0.045, 0.032, 0.028)
				# ظل كيس تحت العين
				var ux := (fxa - ex) / 0.05
				var uy := (fy - 0.366) / 0.013
				if ux * ux + uy * uy < 1.0:
					c = c.darkened(0.35)
			# فم مشدود صارم، مائل قليلاً وغير متناظر
			var mouth_y := 0.465 + (fxa - 0.5) * 0.06
			if absf(fy - mouth_y) < 0.007 and absf(fxa - 0.5) < 0.055:
				c = Color(0.1, 0.045, 0.035)
			if absf(fxa - 0.5) < 0.008 and fy > 0.35 and fy < 0.43:
				c = c.darkened(0.3)
			# خطوط شقوق اللوحة
			for seg: Array in crack_segs:
				var a: Vector2 = seg[0]
				var sv: Vector2 = seg[1]
				var len2: float = seg[2]
				if len2 < 0.00001:
					continue
				var t := clampf((p - a).dot(sv) / len2, 0.0, 1.0)
				if p.distance_squared_to(a + sv * t) < CRACK_R2:
					c = c.darkened(0.55)
					break
			# تظليل الحواف (لوحة زيتية قديمة) ونسيج قماش خفيف
			var edge_d := Vector2(fx - 0.5, fy - 0.42).length()
			c = c.darkened(clampf((edge_d - 0.3) * 1.6, 0.0, 0.45))
			var weave := 0.012 * sin(float(x) * 1.9) * sin(float(y) * 1.9)
			var n := rng.randf_range(-0.025, 0.025) + weave
			img.set_pixel(x, y, Color(c.r + n, c.g + n, c.b + n))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_c["portrait_tex"] = tex
	return tex


## يحاول استخدام لوحة حقيقية (مُنزَّلة أثناء البناء من Wikimedia Commons: "Malle Babbe"
## لفرانس هالس، ملك عام) بدل النسيج المُولَّد برمجياً؛ القصّ يتم عبر إزاحة/تحجيم UV على
## بطاقة الخامة فقط (بلا أي قراءة لبكسلات الصورة) حتى يعمل حتى لو كانت الخامة مضغوطة GPU
## في النسخة المُصدَّرة. يعيد {mat, eye_y} أو قاموساً فارغاً إن تعذّر تحميلها.
static func _real_portrait(target_ratio: float) -> Dictionary:
	if _c.has("real_portrait"):
		return _c["real_portrait"]
	var result := {}
	var path := "res://assets/ph/portrait/portrait.jpg"
	if ResourceLoader.exists(path):
		var tex2d := load(path) as Texture2D
		if tex2d != null and tex2d.get_width() > 32 and tex2d.get_height() > 32:
			var sw := float(tex2d.get_width())
			var sh := float(tex2d.get_height())
			var frac_h := 1.0
			var frac_v := 1.0
			if sh >= sw * target_ratio:
				frac_v = (sw * target_ratio) / sh
			else:
				frac_h = (sh / target_ratio) / sw
			var canvas := StandardMaterial3D.new()
			canvas.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			canvas.albedo_texture = tex2d
			canvas.uv1_scale = Vector3(frac_h, frac_v, 1.0)
			canvas.uv1_offset = Vector3((1.0 - frac_h) * 0.5, 0.0, 0.0)
			# تغميق/تبريد خفيف يوحّد اللوحة مع إضاءة المكتبة الباهتة (ضرب لوني فقط، بلا تظليل)
			canvas.albedo_color = Color(0.72, 0.7, 0.64)
			# تقدير موضع الوجه تقريبياً (أعلى اللوحة) — تقدير هندسي قابل للتعديل لاحقاً
			result = {"mat": canvas, "eye_y": 0.27}
	_c["real_portrait"] = result
	return result


## لوحة شخصية بإطار مذهّب؛ بؤبؤا العينين يتحرّكان لتتبّع اللاعب. يعيد {root, pupils}
static func portrait(parent: Node3D, pos: Vector3, yaw_deg: float, w := 0.9) -> Dictionary:
	var n := _node(parent, pos, Vector3(0, yaw_deg, 0))
	var h := w * 1.3
	var gold := _m(Color(0.62, 0.46, 0.18), 0.4, 0.6)
	var real := _real_portrait(h / w)
	var canvas: StandardMaterial3D
	var eye_fy := 0.345
	if not real.is_empty():
		canvas = real["mat"]
		eye_fy = real["eye_y"]
	else:
		# غير مُظلَّلة لإظهار تفاصيل الوجه كما رُسمت تماماً بلا اعتماد على إضاءة المشهد
		# المظلمة أو توهّج قد يحرق التفاصيل (bloom) — نتيجة أكثر ثباتاً وواقعية لوحة مضاءة بوضوح
		canvas = StandardMaterial3D.new()
		canvas.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		canvas.albedo_texture = portrait_texture()
	# لوحة اللوحة الفعلية: Quad مسطح وليس صندوقاً رقيقاً — تغليف BoxMesh لصندوق رفيع جداً
	# (عمق 0.02م مقابل عرض/ارتفاع ~1م) ينتج خريطة UV غير متناسبة تُظهر التكستشر كأسود تماماً.
	var canvas_q := QuadMesh.new()
	canvas_q.size = Vector2(w, h)
	var canvas_mi := MeshInstance3D.new()
	canvas_mi.mesh = canvas_q
	canvas_mi.material_override = canvas
	canvas_mi.position = Vector3(0, 0, 0.021)
	canvas_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(canvas_mi)
	# دعامة خلفية رفيعة (عمق اللوحة + ظل) خلف الـ Quad
	Build.box(n, Vector3(w, h, 0.018), Vector3(0, 0, 0.009), _m(Color(0.05, 0.04, 0.03), 0.8), false)
	var fw := 0.07
	Build.box(n, Vector3(w + fw * 2.0, fw, 0.06), Vector3(0, h / 2.0 + fw / 2.0, 0.03), gold, false)
	Build.box(n, Vector3(w + fw * 2.0, fw, 0.06), Vector3(0, -h / 2.0 - fw / 2.0, 0.03), gold, false)
	Build.box(n, Vector3(fw, h, 0.06), Vector3(w / 2.0 + fw / 2.0, 0, 0.03), gold, false)
	Build.box(n, Vector3(fw, h, 0.06), Vector3(-w / 2.0 - fw / 2.0, 0, 0.03), gold, false)
	var pupils: Array = []
	var pm := _m(Color(0.01, 0.01, 0.01), 0.3)
	for ex in [0.435, 0.565]:
		var q := QuadMesh.new()
		q.size = Vector2(0.022, 0.022)
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = pm
		mi.position = Vector3((float(ex) - 0.5) * w, (0.5 - eye_fy) * h, 0.0215)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
		pupils.append(mi)
	return {"root": n, "pupils": pupils}


## سجّادة جدارية داكنة بخمس ميداليات ذهبية فارغة (تظهر عليها رموز الأشعة). يعيد {root, slots}
static func tapestry(parent: Node3D, pos: Vector3, yaw_deg: float) -> Dictionary:
	var n := _node(parent, pos, Vector3(0, yaw_deg, 0))
	var gold := _m(Color(0.7, 0.52, 0.2), 0.45, 0.5)
	Build.box(n, Vector3(2.6, 1.3, 0.03), Vector3(0, 0, 0.015), velvet(Color(0.28, 0.04, 0.06)), false)
	Build.box(n, Vector3(2.6, 0.05, 0.04), Vector3(0, 0.625, 0.02), gold, false)
	Build.box(n, Vector3(2.6, 0.05, 0.04), Vector3(0, -0.625, 0.02), gold, false)
	Build.box(n, Vector3(0.05, 1.3, 0.04), Vector3(1.275, 0, 0.02), gold, false)
	Build.box(n, Vector3(0.05, 1.3, 0.04), Vector3(-1.275, 0, 0.02), gold, false)
	Build.cyl(n, 0.025, 2.8, Vector3(0, 0.72, 0.04), dark_wood(), Vector3(0, 0, 90), false, 8)
	for sx in [-1.0, 1.0]:
		Build.sphere(n, 0.04, Vector3(sx * 1.42, 0.72, 0.04), gold)
	var slots: Array = []
	var dark := _m(Color(0.05, 0.02, 0.03), 0.9)
	for i in 5:
		var x := -0.96 + float(i) * 0.48
		Build.cyl(n, 0.2, 0.012, Vector3(x, 0.0, 0.036), gold, Vector3(90, 0, 0), false, 28)
		Build.cyl(n, 0.17, 0.014, Vector3(x, 0.0, 0.038), dark, Vector3(90, 0, 0), false, 28)
		slots.append(Vector3(x, 0.0, 0.048))
	var frng := RandomNumberGenerator.new()
	frng.seed = 515
	for i in 18:
		var fx := -1.2 + float(i) * 0.141
		# شراشيب مهترئة متدلّية بأطوال غير منتظمة بدل أعمدة ذهبية صلبة متطابقة
		var flen := 0.09 + frng.randf_range(-0.02, 0.03)
		Build.cyl(n, 0.006, flen, Vector3(fx, -0.625 - flen / 2.0, 0.015), gold, Vector3(0, 0, frng.randf_range(-4, 4)), false, 5)
	# بقع تآكل/ثقوب عثّة داكنة صغيرة متناثرة على القماش
	var moth := _m(Color(0.04, 0.015, 0.02), 0.85)
	for i in 9:
		Build.cyl(n, frng.randf_range(0.006, 0.016), 0.006, Vector3(frng.randf_range(-1.2, 1.2), frng.randf_range(-0.55, 0.55), 0.031),
			moth, Vector3(90, 0, 0), false, 8)
	Build.stain(n, Vector3(frng.randf_range(-0.6, 0.6), -0.25, 0.032), Vector2(0.9, 1.0), Vector3.ZERO, Color(0.02, 0.01, 0.01, 0.3))
	return {"root": n, "slots": slots}


# ------------------------------------------------------------------ أثاث وأبواب

static func curtain(parent: Node3D, pos: Vector3, h: float, yaw_deg: float) -> void:
	var n := _node(parent, pos, Vector3(0, yaw_deg, 0))
	var v := velvet(Color(0.32, 0.04, 0.06))
	for k in 4:
		Build.box(n, Vector3(0.09, h - float(k) * 0.03, 0.06 + float(k % 2) * 0.05), Vector3(-0.15 + float(k) * 0.1, (h - float(k) * 0.03) / 2.0 + 0.02, 0.04), v, false)
	Build.cyl(n, 0.018, 0.7, Vector3(0.0, h + 0.05, 0.05), brass(), Vector3(0, 0, 90), false, 8)


static func armchair(parent: Node3D, pos: Vector3, yaw_deg: float) -> Node3D:
	var n := _node(parent, pos, Vector3(0, yaw_deg, 0))
	var v := velvet(Color(0.3, 0.07, 0.08))
	var w := dark_wood()
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			Build.cyl(n, 0.025, 0.2, Vector3(sx * 0.3, 0.1, sz * 0.3), w, Vector3.ZERO, false, 8)
	Build.box(n, Vector3(0.7, 0.22, 0.7), Vector3(0, 0.31, 0), v, false)
	Build.box(n, Vector3(0.7, 0.62, 0.14), Vector3(0, 0.72, -0.3), v, false, Vector3(-8, 0, 0))
	for sx in [-1.0, 1.0]:
		Build.box(n, Vector3(0.12, 0.28, 0.66), Vector3(sx * 0.4, 0.5, 0.0), v, false)
	solid(n, Vector3(0.9, 0.9, 0.72), Vector3(0, 0.45, 0))
	return n


## طاولة قراءة كبيرة. يعيد {root, top}
static func reading_table(parent: Node3D, pos: Vector3, w: float, d: float) -> Dictionary:
	var n := _node(parent, pos)
	var wood := dark_wood()
	var top := 0.78
	Build.box(n, Vector3(w, 0.06, d), Vector3(0, top - 0.03, 0), wood, false)
	Build.box(n, Vector3(w - 0.1, 0.12, d - 0.1), Vector3(0, top - 0.12, 0), wood, false)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			Build.box(n, Vector3(0.1, top - 0.06, 0.1), Vector3(sx * (w / 2.0 - 0.1), (top - 0.06) / 2.0, sz * (d / 2.0 - 0.1)), wood, false)
			Build.sphere(n, 0.05, Vector3(sx * (w / 2.0 - 0.1), 0.22, sz * (d / 2.0 - 0.1)), wood)
	# سطح جلدي أخضر مع إطار محفور ذهبي (توشيح) وتآكل/خدوش استخدام واقعية
	var leather := _m(Color(0.07, 0.2, 0.12), 0.75)
	Build.box(n, Vector3(w - 0.3, 0.004, d - 0.3), Vector3(0, top + 0.002, 0), leather, false)
	var gold_trim := _m(Color(0.55, 0.42, 0.16), 0.4, 0.55)
	var bw := 0.025
	for sx in [-1.0, 1.0]:
		Build.box(n, Vector3(bw, 0.0045, d - 0.34), Vector3(sx * (w / 2.0 - 0.17), top + 0.0025, 0), gold_trim, false)
	for sz in [-1.0, 1.0]:
		Build.box(n, Vector3(w - 0.34, 0.0045, bw), Vector3(0, top + 0.0025, sz * (d / 2.0 - 0.17)), gold_trim, false)
	var trng := RandomNumberGenerator.new()
	trng.seed = 646
	for k in 5:
		Build.stain(n, Vector3(trng.randf_range(-(w - 0.6) / 2.0, (w - 0.6) / 2.0), top + 0.0035, trng.randf_range(-(d - 0.6) / 2.0, (d - 0.6) / 2.0)),
			Vector2(trng.randf_range(0.1, 0.3), trng.randf_range(0.08, 0.22)), Vector3(-90, 0, trng.randf_range(0, 360)),
			Color(0.03, 0.02, 0.01, 0.3))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			Build.stain(n, Vector3(sx * (w / 2.0 - 0.22), top + 0.0035, sz * (d / 2.0 - 0.22)), Vector2(0.16, 0.14),
				Vector3(-90, 0, 0), Color(0.25, 0.22, 0.12, 0.25))
	solid(n, Vector3(w, top, d), Vector3(0, top / 2.0, 0))
	return {"root": n, "top": top}


## كرسي خشبي بسيط
static func wood_chair(parent: Node3D, pos: Vector3, yaw_deg: float) -> void:
	var n := _node(parent, pos, Vector3(0, yaw_deg, 0))
	var w := dark_wood()
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			Build.box(n, Vector3(0.04, 0.45, 0.04), Vector3(sx * 0.2, 0.225, sz * 0.2), w, false)
	Build.box(n, Vector3(0.46, 0.04, 0.46), Vector3(0, 0.46, 0), w, false)
	Build.box(n, Vector3(0.44, 0.46, 0.035), Vector3(0, 0.72, -0.21), w, false, Vector3(-6, 0, 0))
	solid(n, Vector3(0.5, 0.95, 0.5), Vector3(0, 0.47, 0))


## مصباح مكتب أخضر قديم (ظل زجاجي أخضر). يعيد موضع الرأس (بفضاء الأب)
static func banker_lamp(parent: Node3D, pos: Vector3) -> Vector3:
	var n := _node(parent, pos)
	var br := brass()
	Build.cyl(n, 0.09, 0.02, Vector3(0, 0.01, 0), br, Vector3.ZERO, false, 16)
	Build.cyl(n, 0.012, 0.3, Vector3(0, 0.17, 0), br, Vector3.ZERO, false, 8)
	# مظلة قبابية مخروطية (الشكل الحقيقي لمصباح المكتب الأخضر) بدل صندوق مسطح
	var shade := _m(Color(0.1, 0.45, 0.25, 0.88), 0.2)
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.emission_enabled = true
	shade.emission = Color(0.2, 0.9, 0.45)
	shade.emission_energy_multiplier = 0.35
	var cm := CylinderMesh.new()
	cm.top_radius = 0.07
	cm.bottom_radius = 0.145
	cm.height = 0.11
	cm.radial_segments = 22
	var sh := MeshInstance3D.new()
	sh.mesh = cm
	sh.material_override = shade
	sh.position = Vector3(0, 0.335, 0)
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(sh)
	Build.cyl(n, 0.147, 0.01, Vector3(0, 0.282, 0), br, Vector3.ZERO, false, 22)
	Build.cyl(n, 0.07, 0.01, Vector3(0, 0.39, 0), br, Vector3.ZERO, false, 22)
	Build.sphere(n, 0.016, Vector3(0, 0.4, 0), br)
	Build.glow_sprite(n, Vector3(0, 0.3, 0), 0.3, Color(1.0, 0.8, 0.45, 0.35))
	return pos + Vector3(0, 0.3, 0)


## بابان ثقيلان من الخشب والحديد (مغلقان). الأصل عند منتصف عتبة الأرض، +Z نحو الغرفة.
static func big_door(parent: Node3D, pos: Vector3, yaw_deg: float, w := 1.7, h := 2.7) -> Node3D:
	var n := _node(parent, pos, Vector3(0, yaw_deg, 0))
	var wood := dark_wood()
	var ir := iron()
	var fr := stone()
	Build.box(n, Vector3(0.22, h + 0.2, 0.3), Vector3(-w / 2.0 - 0.11, (h + 0.2) / 2.0, 0.0), fr, false)
	Build.box(n, Vector3(0.22, h + 0.2, 0.3), Vector3(w / 2.0 + 0.11, (h + 0.2) / 2.0, 0.0), fr, false)
	Build.box(n, Vector3(w + 0.66, 0.24, 0.32), Vector3(0, h + 0.1, 0.0), fr, false)
	for sx in [-1.0, 1.0]:
		Build.box(n, Vector3(w / 2.0 - 0.02, h, 0.12), Vector3(sx * (w / 4.0), h / 2.0, 0.0), wood, true)
		for py in [0.7, 1.9]:
			Build.box(n, Vector3(w / 2.0 - 0.34, 0.8 if py < 1.0 else 0.62, 0.02),
				Vector3(sx * (w / 4.0), py, 0.068), wood, false)
		for sy in [0.3, 1.35, 2.4]:
			Build.box(n, Vector3(w / 2.0 - 0.02, 0.1, 0.03), Vector3(sx * (w / 4.0), sy, 0.08), ir, false)
			for r in 4:
				Build.cyl(n, 0.014, 0.02, Vector3(sx * (w / 4.0) + (float(r) - 1.5) * 0.18, sy, 0.1), ir, Vector3(90, 0, 0), false, 8)
		var ringm := TorusMesh.new()
		ringm.inner_radius = 0.07
		ringm.outer_radius = 0.09
		ringm.rings = 20
		ringm.ring_segments = 6
		var rmi := MeshInstance3D.new()
		rmi.mesh = ringm
		rmi.material_override = ir
		rmi.position = Vector3(sx * 0.14, 1.25, 0.11)
		rmi.rotation_degrees = Vector3(90, 0, 0)
		n.add_child(rmi)
	# سلسلة وقفل تمر بين المقبضين
	Build.cyl(n, 0.012, 0.34, Vector3(0, 1.2, 0.13), ir, Vector3(0, 0, 90), false, 6)
	Build.box(n, Vector3(0.12, 0.14, 0.05), Vector3(0, 1.1, 0.14), brass(), false)
	return n
