extends RefCounted
## أدوات بناء المشهد: مواد PBR بقوام مولّد برمجياً + أشكال هندسية + رموز الألغاز.

static var _cache := {}
const PH_SLOTS := {"tiles": "floor", "paint_wall": "wall", "concrete": "concrete",
	"wood": "wood", "metal": "metal", "metal_green": "metal_green"}
const PH_TINT := {"tiles": Color(1.0, 0.97, 0.93), "paint_wall": Color(0.9, 0.88, 0.82), "wood": Color(0.8, 0.7, 0.6),
	"metal_green": Color(1.2, 1.4, 1.25), "metal": Color(1.15, 1.16, 1.18)}

## الرموز الستة للوحة المفاتيح (مضلعات في المجال [-1, 1])
static func symbol_points(i: int) -> PackedVector2Array:
	var p := PackedVector2Array()
	match i:
		0: # مثلث
			p = PackedVector2Array([Vector2(0, -1), Vector2(0.95, 0.75), Vector2(-0.95, 0.75)])
		1: # مربع
			p = PackedVector2Array([Vector2(-0.8, -0.8), Vector2(0.8, -0.8), Vector2(0.8, 0.8), Vector2(-0.8, 0.8)])
		2: # دائرة
			for k in 28:
				var a := TAU * k / 28.0
				p.append(Vector2(cos(a), sin(a)) * 0.9)
		3: # معيّن
			p = PackedVector2Array([Vector2(0, -1), Vector2(0.7, 0), Vector2(0, 1), Vector2(-0.7, 0)])
		4: # صليب
			var a := 0.3
			p = PackedVector2Array([Vector2(-a, -1), Vector2(a, -1), Vector2(a, -a), Vector2(1, -a), Vector2(1, a),
				Vector2(a, a), Vector2(a, 1), Vector2(-a, 1), Vector2(-a, a), Vector2(-1, a), Vector2(-1, -a), Vector2(-a, -a)])
		5: # نجمة
			for k in 10:
				var ang := -PI / 2.0 + TAU * k / 10.0
				var r := 1.0 if k % 2 == 0 else 0.42
				p.append(Vector2(cos(ang), sin(ang)) * r)
	return p


## شبكة مسطحة من مضلع (الوجه نحو +Z)
static func poly_mesh(points: PackedVector2Array, scale: float) -> ArrayMesh:
	var idx := Geometry2D.triangulate_polygon(points)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in range(0, idx.size(), 3):
		# عكس الترتيب ليكون الوجه الأمامي نحو +Z
		for j in [0, 2, 1]:
			var v := points[idx[i + j]]
			verts.append(Vector3(v.x * scale, -v.y * scale, 0))
			normals.append(Vector3(0, 0, 1))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


# ------------------------------------------------------------ القوام والمواد

static func _noise_tex(sd: int, freq: float, colors: Array, offsets: Array, normal := false,
		bump := 1.0, octaves := 5) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = sd
	n.frequency = freq
	n.fractal_octaves = octaves
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.noise = n
	if normal:
		t.as_normal_map = true
		t.bump_strength = bump
	elif colors.size() > 0:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array(offsets)
		g.colors = PackedColorArray(colors)
		t.color_ramp = g
	return t


static func mat(key: String) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	match key:
		"concrete":
			m.albedo_texture = _noise_tex(3, 0.02, [Color(0.36, 0.36, 0.35), Color(0.52, 0.51, 0.49), Color(0.6, 0.59, 0.57)], [0.0, 0.55, 1.0])
			m.normal_enabled = true
			m.normal_texture = _noise_tex(4, 0.06, [], [], true, 3.0)
			m.roughness = 0.92
			m.uv1_scale = Vector3(0.5, 0.5, 0.5)
			m.uv1_triplanar = true
		"paint_wall":
			m.albedo_texture = _noise_tex(5, 0.008, [Color(0.86, 0.83, 0.77), Color(0.9, 0.88, 0.82), Color(0.93, 0.91, 0.86)], [0.0, 0.6, 1.0], false, 1.0, 3)
			m.normal_enabled = true
			m.normal_texture = _noise_tex(6, 0.12, [], [], true, 1.2)
			m.normal_scale = 0.4
			m.roughness = 0.8
			m.uv1_scale = Vector3(0.35, 0.35, 0.35)
			m.uv1_triplanar = true
		"paint_teal":
			m.albedo_color = Color(0.2, 0.47, 0.47)
			m.normal_enabled = true
			m.normal_texture = _noise_tex(15, 0.12, [], [], true, 1.2)
			m.normal_scale = 0.3
			m.roughness = 0.7
			m.uv1_scale = Vector3(0.35, 0.35, 0.35)
			m.uv1_triplanar = true
		"tiles":
			m.albedo_texture = _tile_texture()
			m.normal_enabled = true
			m.normal_texture = _noise_tex(7, 0.05, [], [], true, 1.5)
			m.normal_scale = 0.5
			m.roughness_texture = _noise_tex(8, 0.03, [Color(0.25, 0.25, 0.25), Color(0.6, 0.6, 0.6)], [0.0, 1.0])
			m.uv1_scale = Vector3(0.5, 0.5, 0.5)
			m.uv1_triplanar = true
		"ceiling":
			m.albedo_texture = _ceiling_texture()
			m.normal_enabled = true
			m.normal_texture = _noise_tex(9, 0.35, [], [], true, 1.2)
			m.normal_scale = 0.5
			m.roughness = 0.95
			m.uv1_scale = Vector3(0.83, 0.83, 0.83)
			m.uv1_triplanar = true
		"wood":
			m.albedo_texture = _noise_tex(10, 0.03, [Color(0.25, 0.14, 0.07), Color(0.4, 0.24, 0.12), Color(0.33, 0.19, 0.09)], [0.0, 0.5, 1.0])
			m.normal_enabled = true
			m.normal_texture = _noise_tex(11, 0.05, [], [], true, 1.0)
			m.roughness = 0.6
			m.uv1_scale = Vector3(2.0, 0.25, 2.0)
			m.uv1_triplanar = true
		"metal":
			m.albedo_color = Color(0.66, 0.67, 0.68)
			m.metallic = 0.2
			m.roughness_texture = _noise_tex(12, 0.04, [Color(0.25, 0.25, 0.25), Color(0.55, 0.55, 0.55)], [0.0, 1.0])
			m.uv1_triplanar = true
		"metal_dark":
			m.albedo_color = Color(0.26, 0.27, 0.29)
			m.metallic = 0.15
			m.roughness = 0.5
		"aluminum":
			m.albedo_color = Color(0.72, 0.73, 0.74)
			m.metallic = 0.2
			m.roughness_texture = _noise_tex(16, 0.08, [Color(0.3, 0.3, 0.3), Color(0.6, 0.6, 0.6)], [0.0, 1.0])
		"plastic":
			m.albedo_color = Color(0.08, 0.08, 0.09)
			m.roughness = 0.45
		"plastic_light":
			m.albedo_color = Color(0.78, 0.78, 0.76)
			m.roughness = 0.5
		"yellow":
			m.albedo_color = Color(0.88, 0.66, 0.06)
			m.roughness = 0.5
		"hazard":
			m.albedo_texture = _hazard_texture()
			m.roughness = 0.55
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		"cork":
			m.albedo_texture = _noise_tex(17, 0.09, [Color(0.5, 0.35, 0.2), Color(0.66, 0.5, 0.31), Color(0.78, 0.62, 0.4)], [0.0, 0.55, 1.0], false, 1.0, 4)
			m.normal_enabled = true
			m.normal_texture = _noise_tex(18, 0.2, [], [], true, 3.0)
			m.roughness = 1.0
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(1.6, 1.6, 1.6)
		"metal_green":
			m.albedo_color = Color(0.3, 0.42, 0.35)
			m.metallic = 0.12
			m.roughness_texture = _noise_tex(13, 0.05, [Color(0.35, 0.35, 0.35), Color(0.7, 0.7, 0.7)], [0.0, 1.0])
			m.uv1_triplanar = true
		"glass":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(0.75, 0.85, 0.85, 0.16)
			m.metallic = 0.6
			m.roughness = 0.04
			m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"paper":
			m.albedo_color = Color(0.86, 0.84, 0.76)
			m.roughness = 0.9
		"ink":
			m.albedo_color = Color(0.08, 0.07, 0.1)
			m.roughness = 0.6
		"rubber":
			m.albedo_color = Color(0.06, 0.06, 0.06)
			m.roughness = 0.85
		"red_plastic":
			m.albedo_color = Color(0.6, 0.06, 0.04)
			m.roughness = 0.35
		"mattress":
			m.albedo_color = Color(0.5, 0.55, 0.6)
			m.normal_enabled = true
			m.normal_texture = _noise_tex(14, 0.3, [], [], true, 1.0)
			m.roughness = 1.0
			m.uv1_triplanar = true
		_:
			m.albedo_color = Color.MAGENTA
	var slot: String = PH_SLOTS.get(key, "")
	if slot != "" and ResourceLoader.exists("res://assets/ph/tex/%s_diff.jpg" % slot):
		m.albedo_texture = load("res://assets/ph/tex/%s_diff.jpg" % slot)
		m.albedo_color = PH_TINT.get(key, Color(0.75, 0.73, 0.7))
		if ResourceLoader.exists("res://assets/ph/tex/%s_nor.jpg" % slot):
			m.normal_enabled = true
			m.normal_texture = load("res://assets/ph/tex/%s_nor.jpg" % slot)
		if ResourceLoader.exists("res://assets/ph/tex/%s_rough.jpg" % slot):
			m.roughness_texture = load("res://assets/ph/tex/%s_rough.jpg" % slot)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.45, 0.45, 0.45)
		if key.begins_with("metal"):
			m.metallic = 0.1
	_cache[key] = m
	return m


## نسيج شريط تحذير: خطوط قطرية صفراء/سوداء
static func _hazard_texture() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var stripe := int(((x + y) % 64) / 16)
			var c := Color(0.92, 0.7, 0.05) if stripe % 2 == 0 else Color(0.06, 0.06, 0.06)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## شريط تحذير ملصوق على الأرض (طوله على محور Z)
static func tape(parent: Node3D, pos: Vector3, length: float, width: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(width, length)
	mi.mesh = pm
	var m := mat("hazard").duplicate() as StandardMaterial3D
	m.uv1_scale = Vector3(width / 0.16, length / 0.16, 1.0)
	mi.material_override = m
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static var _ao_mat: StandardMaterial3D
static var _blob_mat: StandardMaterial3D


## شريط تظليل بتدرّج شفافية يقرّب حجب الضوء المحيط (AO) عند الزوايا: الحافة a-b داكنة وتتلاشى
## بعد المسافة d. لا يوجد SSAO على هواتف Mobile، فنرسمه هندسياً.
static func ao_quad(parent: Node3D, a: Vector3, b: Vector3, d: Vector3, strength: float) -> MeshInstance3D:
	if _ao_mat == null:
		_ao_mat = StandardMaterial3D.new()
		_ao_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ao_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ao_mat.vertex_color_use_as_albedo = true
		_ao_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rows := [[0.0, 1.0], [0.28, 0.38], [0.6, 0.1], [1.0, 0.0]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rows.size() - 1:
		var f0: float = rows[r][0]
		var f1: float = rows[r + 1][0]
		var c0 := Color(0, 0, 0, strength * float(rows[r][1]))
		var c1 := Color(0, 0, 0, strength * float(rows[r + 1][1]))
		var p0 := a + d * f0
		var p1 := b + d * f0
		var p2 := b + d * f1
		var p3 := a + d * f1
		st.set_color(c0)
		st.add_vertex(p0)
		st.set_color(c0)
		st.add_vertex(p1)
		st.set_color(c1)
		st.add_vertex(p2)
		st.set_color(c0)
		st.add_vertex(p0)
		st.set_color(c1)
		st.add_vertex(p2)
		st.set_color(c1)
		st.add_vertex(p3)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _ao_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## ظل تماس ناعم تحت الأثاث (على الأرض): بقعة مربعة الحواف تتلاشى نحو الخارج
static func contact_shadow(parent: Node3D, size: Vector2, y := 0.006, strength := 0.55) -> MeshInstance3D:
	if _blob_mat == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.42, 0.75, 1.0])
		g.colors = PackedColorArray([Color(0, 0, 0, 1.0), Color(0, 0, 0, 0.9), Color(0, 0, 0, 0.22), Color(0, 0, 0, 0.0)])
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_SQUARE
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 128
		gt.height = 128
		_blob_mat = StandardMaterial3D.new()
		_blob_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_blob_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_blob_mat.albedo_texture = gt
		_blob_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var q := QuadMesh.new()
	q.size = size
	q.orientation = PlaneMesh.FACE_Y
	var mi := MeshInstance3D.new()
	mi.mesh = q
	var m := _blob_mat.duplicate() as StandardMaterial3D
	m.albedo_color = Color(1, 1, 1, strength)
	mi.material_override = m
	mi.position = Vector3(0, y, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


## بلاط سقف معلّق (ألواح 60 سم مع فواصل وبقع دقيقة)
static func _ceiling_texture() -> ImageTexture:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var half := size / 2
	for y in size:
		for x in size:
			var base := 0.8 + rng.randf_range(-0.035, 0.035)
			var gx := mini(x % half, half - 1 - (x % half))
			var gy := mini(y % half, half - 1 - (y % half))
			if mini(gx, gy) < 2:
				base = 0.42
			elif mini(gx, gy) < 4:
				base = 0.7
			img.set_pixel(x, y, Color(base, base * 0.99, base * 0.95))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## بقعة اتساخ/رطوبة ناعمة (لوح شفاف بتدرج دائري). الوجه نحو +Z.
static func stain(parent: Node3D, pos: Vector3, size: Vector2, rot_deg := Vector3.ZERO,
		tint := Color(0.05, 0.035, 0.02, 0.4)) -> MeshInstance3D:
	if not _cache.has("stain_tex"):
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		g.offsets = PackedFloat32Array([0.0, 1.0])
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 128
		gt.height = 128
		_cache["stain_tex"] = gt
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_texture = _cache["stain_tex"]
	m.albedo_color = tint
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _tile_texture() -> ImageTexture:
	var size := 512
	var tiles := 4
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	img.fill(Color(0.22, 0.21, 0.2)) # الجص بين البلاط
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var step := size / tiles
	for ty in tiles:
		for tx in tiles:
			var v := rng.randf_range(-0.04, 0.04)
			var c := Color(0.62 + v, 0.6 + v, 0.55 + v)
			img.fill_rect(Rect2i(tx * step + 3, ty * step + 3, step - 6, step - 6), c)
			# بقع واتساخ خفيفة
			for k in 6:
				var r := rng.randi_range(6, 22)
				var px := tx * step + rng.randi_range(8, step - 30)
				var py := ty * step + rng.randi_range(8, step - 30)
				img.fill_rect(Rect2i(px, py, r, r), c.darkened(rng.randf_range(0.03, 0.08)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------ أشكال

static func box(parent: Node3D, size: Vector3, pos: Vector3, material: Material, collide := true,
		rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		body.add_child(cs)
		mi.add_child(body)
	return mi


static func cyl(parent: Node3D, radius: float, height: float, pos: Vector3, material: Material,
		rot_deg := Vector3.ZERO, collide := false, sides := 20) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = sides
	mi.mesh = cm
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = radius
		sh.height = height
		cs.shape = sh
		body.add_child(cs)
		mi.add_child(body)
	return mi


static func sphere(parent: Node3D, radius: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 16
	sm.rings = 8
	mi.mesh = sm
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


## جسم تفاعلي (للأشياء التي يمكن الضغط عليها)
static func interact_body(parent: Node3D, iid: String, size: Vector3, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.set_meta("iid", iid)
	body.collision_layer = 1 | 2
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	parent.add_child(body)
	return body


static func label3d(parent: Node3D, text: String, pos: Vector3, size := 48, color := Color.WHITE,
		rot_deg := Vector3.ZERO, shaded := false, px := 0.002, fnt: Font = null) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = fnt if fnt != null else App.font
	l.font_size = size
	l.pixel_size = px
	l.modulate = color
	l.outline_size = 0
	l.shaded = shaded
	l.double_sided = false
	l.position = pos
	l.rotation_degrees = rot_deg
	parent.add_child(l)
	return l


## طباعة تتبّع أثناء التصوير على CI فقط (لتحديد أي خطوة تتأخر)
static func dbg(msg: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root.has_meta("shots"):
		print("BUILD ", msg, " @", Time.get_ticks_msec())


static func has_model(slot: String) -> bool:
	return ResourceLoader.exists("res://assets/ph/models/%s/%s.gltf" % [slot, slot])


static func _mesh_aabb(n: Node, root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [n]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		for c in cur.get_children():
			stack.append(c)
		var mi := cur as MeshInstance3D
		if mi and mi.mesh:
			var local: Transform3D = root.global_transform.affine_inverse() * mi.global_transform
			var bb: AABB = local * mi.mesh.get_aabb()
			out = bb if first else out.merge(bb)
			first = false
	return out


## يضع نموذج Poly Haven داخل حدود معيّنة (يُكبَّر/يُصغَّر ليلائمها) وقدماه على الأرض.
## يعيد null إن لم يتوفر النموذج، فيُستخدم البديل المبني بالكود.
static func model(parent: Node3D, slot: String, pos: Vector3, yaw_deg: float, bounds: Vector3,
		solid := false) -> Node3D:
	if not has_model(slot):
		return null
	dbg("model %s load" % slot)
	var scene := load("res://assets/ph/models/%s/%s.gltf" % [slot, slot]) as PackedScene
	if scene == null:
		return null
	dbg("model %s loaded" % slot)
	var wrap := Node3D.new()
	wrap.position = pos
	wrap.rotation_degrees.y = yaw_deg
	parent.add_child(wrap)
	var inst := scene.instantiate() as Node3D
	if inst == null:
		wrap.queue_free()
		return null
	wrap.add_child(inst)
	dbg("model %s instanced" % slot)
	var bb := _mesh_aabb(inst, wrap)
	if bb.size.y < 0.001:
		wrap.queue_free()
		return null
	var swap := false
	var s1 := minf(minf(bounds.x / maxf(bb.size.x, 0.001), bounds.y / bb.size.y), bounds.z / maxf(bb.size.z, 0.001))
	var s2 := minf(minf(bounds.x / maxf(bb.size.z, 0.001), bounds.y / bb.size.y), bounds.z / maxf(bb.size.x, 0.001))
	if s2 > s1 * 1.15:
		swap = true
	var s := s2 if swap else s1
	if swap:
		inst.rotation_degrees.y = 90.0
		bb = _mesh_aabb(inst, wrap)
	inst.scale = Vector3.ONE * s
	var c := bb.get_center() * s
	inst.position = Vector3(-c.x, -bb.position.y * s, -c.z)
	if solid:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = bb.size * s
		cs.shape = sh
		cs.position = Vector3(0, bb.size.y * s / 2.0, 0)
		body.add_child(cs)
		wrap.add_child(body)
	if solid and pos.y < 0.05:
		contact_shadow(wrap, Vector2(bb.size.x * s + 0.5, bb.size.z * s + 0.5))
	# الأبعاد الفعلية بعد الملاءمة (في فضاء الغلاف) لوضع أغراض فوقه بدقة
	wrap.set_meta("size", bb.size * s)
	dbg("model %s done" % slot)
	return wrap


# ------------------------------------------------------------ نصوص وإضاءة وتفاصيل إضافية

## يصغّر حجم الخط حتى يتسع النص ضمن عرض معيّن (بالأمتار)
static func fit_size(text: String, fnt: Font, size: int, px: float, max_w: float) -> int:
	if fnt == null or text == "":
		return size
	var widest := 0.0
	for line in text.split("\n"):
		widest = maxf(widest, fnt.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	var w := widest * px
	if w <= max_w or w <= 0.0:
		return size
	return maxi(10, int(size * max_w / w))


## أعلى نقطة في نموذج (بفضاء الغلاف المحلي): متوسط رؤوس أعلى 5 سم. تُستعمل لوضع ضوء داخل رأس المصباح.
static func model_top(wrap: Node3D) -> Vector3:
	var maxy := -1.0e9
	var pts := PackedVector3Array()
	var inv := wrap.global_transform.affine_inverse()
	var stack: Array = [wrap]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		for c in cur.get_children():
			stack.append(c)
		var mi := cur as MeshInstance3D
		if mi and mi.mesh:
			var xf: Transform3D = inv * mi.global_transform
			for s in mi.mesh.get_surface_count():
				var arr := mi.mesh.surface_get_arrays(s)
				if arr.size() <= Mesh.ARRAY_VERTEX or arr[Mesh.ARRAY_VERTEX] == null:
					continue
				var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				for v in vs:
					var w: Vector3 = xf * v
					pts.append(w)
					maxy = maxf(maxy, w.y)
	if pts.is_empty():
		return Vector3(0, 0.4, 0)
	var sum := Vector3.ZERO
	var n := 0
	for p in pts:
		if p.y >= maxy - 0.05:
			sum += p
			n += 1
	var c := sum / maxf(1.0, float(n))
	return Vector3(c.x, maxy, c.z)


## هالة ضوء ناعمة (تظهر دائماً باتجاه الكاميرا) حول مصباح
static func glow_sprite(parent: Node3D, pos: Vector3, size: float, color: Color) -> MeshInstance3D:
	if not _cache.has("glow_tex"):
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.22, 0.55, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0.1), Color(1, 1, 1, 0)])
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 128
		gt.height = 128
		_cache["glow_tex"] = gt
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = _cache["glow_tex"]
	m.albedo_color = color
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## مخروط ضوئي خافت (شعاع ضوء مرئي) من مصباح نحو الأسفل. pos = مركز المخروط.
static func light_cone(parent: Node3D, pos: Vector3, height: float, bottom_radius: float,
		color: Color) -> MeshInstance3D:
	if not _cache.has("cone_tex"):
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.16), Color(1, 1, 1, 0.0)])
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_LINEAR
		gt.fill_from = Vector2(0, 0)
		gt.fill_to = Vector2(0, 1)
		gt.width = 4
		gt.height = 64
		_cache["cone_tex"] = gt
	var cm := CylinderMesh.new()
	cm.top_radius = 0.02
	cm.bottom_radius = bottom_radius
	cm.height = height
	cm.radial_segments = 24
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = _cache["cone_tex"]
	m.albedo_color = color
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## نسيج سجادة بزخرفة وإطار (للمكتبة)
static func carpet_texture() -> ImageTexture:
	if _cache.has("carpet_tex"):
		return _cache["carpet_tex"]
	var w := 256
	var h := 384
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var field := Color(0.36, 0.07, 0.06)
	var dark := Color(0.2, 0.04, 0.04)
	var gold := Color(0.62, 0.48, 0.2)
	var green := Color(0.1, 0.22, 0.17)
	for y in h:
		for x in w:
			var n := rng.randf_range(-0.03, 0.03)
			var c := field
			var ex := mini(x, w - 1 - x)
			var ey := mini(y, h - 1 - y)
			var e := mini(ex, ey)
			if e < 10:
				c = dark
			elif e < 14:
				c = gold
			elif e < 36:
				c = green if ((x / 12 + y / 12) % 2 == 0) else dark
			elif e < 40:
				c = gold
			else:
				# لوزة مركزية وزخارف متكررة
				var dx := absf(x - w / 2.0) / (w / 2.0)
				var dy := absf(y - h / 2.0) / (h / 2.0)
				if dx * 1.45 + dy < 0.78:
					c = dark if (int((dx + dy) * 14.0) % 2 == 0) else gold.darkened(0.25)
				elif ((x / 16) + (y / 16)) % 2 == 0:
					c = field.lightened(0.05)
			img.set_pixel(x, y, Color(c.r + n, c.g + n * 0.6, c.b + n * 0.6))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache["carpet_tex"] = tex
	return tex
