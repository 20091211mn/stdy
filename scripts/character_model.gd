extends Node3D
## مجسّم الشخصية. يحمّل نموذجاً واقعياً من assets/characters/<رقم>.glb إن وُجد،
## وإلا يبني جسماً بشرياً بديلاً بنسب حقيقية (1.75م) مع حركة مشي.

const LOOKS := [
	{"skin": Color(0.72, 0.53, 0.4), "hair": Color(0.05, 0.04, 0.035), "top": Color(0.38, 0.39, 0.41),
		"pants": Color(0.16, 0.22, 0.36), "shoes": Color(0.85, 0.85, 0.83), "style": "short"},
	{"skin": Color(0.82, 0.64, 0.52), "hair": Color(0.12, 0.13, 0.2), "top": Color(0.9, 0.9, 0.88),
		"pants": Color(0.12, 0.12, 0.14), "shoes": Color(0.1, 0.1, 0.1), "style": "hijab"},
	{"skin": Color(0.55, 0.38, 0.27), "hair": Color(0.04, 0.03, 0.03), "top": Color(0.14, 0.2, 0.32),
		"pants": Color(0.14, 0.2, 0.32), "shoes": Color(0.2, 0.13, 0.08), "style": "beard"},
	{"skin": Color(0.78, 0.58, 0.45), "hair": Color(0.25, 0.15, 0.08), "top": Color(0.72, 0.55, 0.18),
		"pants": Color(0.08, 0.08, 0.09), "shoes": Color(0.35, 0.25, 0.2), "style": "long"},
]

var _hip_l: Node3D
var _hip_r: Node3D
var _sh_l: Node3D
var _sh_r: Node3D
var _torso: Node3D
var _phase := 0.0
var _anim: AnimationPlayer
var _custom := false
var _meshes: Array[GeometryInstance3D] = []


func setup(char_index: int) -> void:
	var path := "res://assets/characters/%d.glb" % char_index
	if ResourceLoader.exists(path):
		var scene: PackedScene = load(path)
		var inst := scene.instantiate()
		add_child(inst)
		var n3 := inst as Node3D
		if n3:
			n3.rotation_degrees.y = 180.0 # نماذج Mixamo تنظر نحو +Z
		_anim = _find_anim(inst)
		_custom = true
		_collect(inst)
		return
	_build(LOOKS[char_index % LOOKS.size()])


func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_anim(c)
		if r:
			return r
	return null


func _collect(n: Node) -> void:
	if n is GeometryInstance3D:
		_meshes.append(n)
	for c in n.get_children():
		_collect(c)


## للاعب المحلي: يظهر ظله فقط (منظور الشخص الأول)
func shadow_only() -> void:
	for m in _meshes:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func animate(delta: float, speed: float) -> void:
	if _custom:
		if _anim:
			var want := ""
			for a in _anim.get_animation_list():
				var l := a.to_lower()
				if speed > 0.3 and (l.contains("walk") or l.contains("run")):
					want = a
					break
				if speed <= 0.3 and l.contains("idle"):
					want = a
					break
			if want != "" and _anim.current_animation != want:
				_anim.play(want, 0.25)
		return
	var k := clampf(speed / 2.6, 0.0, 1.4)
	if k > 0.05:
		_phase += delta * (5.0 + speed * 1.6)
	else:
		_phase = lerpf(_phase, roundf(_phase / PI) * PI, delta * 6.0)
	var s := sin(_phase) * 0.55 * k
	_hip_l.rotation.x = s
	_hip_r.rotation.x = -s
	_sh_l.rotation.x = -s * 0.8
	_sh_r.rotation.x = s * 0.8
	var breathe := 1.0 + sin(Time.get_ticks_msec() / 700.0) * 0.012
	_torso.scale = Vector3(1.0, breathe, 1.0)
	_torso.position.y = absf(sin(_phase)) * 0.025 * k


func _m(c: Color, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _part(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	_meshes.append(mi)
	return mi


func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 16
	c.rings = 6
	return c


func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 18
	s.rings = 10
	return s


func _boxm(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _build(look: Dictionary) -> void:
	var skin := _m(look["skin"], 0.55)
	skin.subsurf_scatter_enabled = true
	skin.subsurf_scatter_strength = 0.3
	var hair := _m(look["hair"], 0.7)
	var top := _m(look["top"], 0.9)
	var pants := _m(look["pants"], 0.85)
	var shoes := _m(look["shoes"], 0.6)
	var style: String = look["style"]

	# الساقان
	_hip_l = Node3D.new()
	_hip_l.position = Vector3(-0.095, 0.92, 0)
	add_child(_hip_l)
	_hip_r = Node3D.new()
	_hip_r.position = Vector3(0.095, 0.92, 0)
	add_child(_hip_r)
	for hip in [_hip_l, _hip_r]:
		_part(hip, _capsule(0.075, 0.86), Vector3(0, -0.43, 0), pants)
		_part(hip, _boxm(Vector3(0.1, 0.08, 0.26)), Vector3(0, -0.88, -0.04), shoes)

	# الجذع
	_torso = Node3D.new()
	add_child(_torso)
	_part(_torso, _capsule(0.16, 0.42), Vector3(0, 0.98, 0), pants, Vector3(1.15, 1, 0.75))
	var long_coat := style == "hijab"
	_part(_torso, _capsule(0.17, 0.66 if not long_coat else 0.95), Vector3(0, 1.2 if not long_coat else 1.08, 0), top, Vector3(1.15, 1, 0.72))
	_part(_torso, _capsule(0.045, 0.14), Vector3(0, 1.5, 0), skin if style != "hijab" else hair)

	# الذراعان
	_sh_l = Node3D.new()
	_sh_l.position = Vector3(-0.225, 1.43, 0)
	_torso.add_child(_sh_l)
	_sh_r = Node3D.new()
	_sh_r.position = Vector3(0.225, 1.43, 0)
	_torso.add_child(_sh_r)
	for sh in [_sh_l, _sh_r]:
		_part(sh, _capsule(0.055, 0.5), Vector3(0, -0.24, 0), top)
		_part(sh, _capsule(0.045, 0.2), Vector3(0, -0.5, 0), skin)
		_part(sh, _sphere(0.048), Vector3(0, -0.62, 0), skin, Vector3(0.8, 1.1, 0.6))

	# الرأس (الوجه نحو -Z)
	var head := Node3D.new()
	head.position = Vector3(0, 1.64, 0)
	_torso.add_child(head)
	_part(head, _sphere(0.105), Vector3.ZERO, skin, Vector3(0.92, 1.12, 1.0))
	_part(head, _sphere(0.022), Vector3(0, -0.01, -0.105), skin, Vector3(0.8, 1.2, 1.0)) # الأنف
	var eye_white := _m(Color(0.92, 0.9, 0.86), 0.3)
	var iris := _m(Color(0.12, 0.07, 0.04), 0.2)
	for x in [-0.036, 0.036]:
		_part(head, _sphere(0.014), Vector3(x, 0.02, -0.092), eye_white)
		_part(head, _sphere(0.008), Vector3(x, 0.02, -0.103), iris)
		_part(head, _boxm(Vector3(0.035, 0.007, 0.01)), Vector3(x, 0.045, -0.098), hair) # الحاجب
	_part(head, _boxm(Vector3(0.04, 0.006, 0.01)), Vector3(0, -0.055, -0.097), _m(look["skin"].darkened(0.35), 0.5)) # الفم
	for x in [-0.098, 0.098]:
		_part(head, _sphere(0.022), Vector3(x, 0.0, 0.0), skin, Vector3(0.5, 1.0, 0.8)) # الأذنان

	match style:
		"short", "beard":
			_part(head, _sphere(0.11), Vector3(0, 0.035, 0.012), hair, Vector3(0.95, 0.85, 1.0))
			if style == "beard":
				_part(head, _sphere(0.085), Vector3(0, -0.06, -0.035), hair, Vector3(1.0, 0.7, 0.85))
		"long":
			_part(head, _sphere(0.115), Vector3(0, 0.03, 0.015), hair, Vector3(0.98, 0.9, 1.0))
			_part(head, _capsule(0.09, 0.34), Vector3(0, -0.14, 0.06), hair, Vector3(1.1, 1, 0.6))
		"hijab":
			# حجاب يغطي الرأس والرقبة ويترك الوجه
			_part(head, _sphere(0.122), Vector3(0, 0.01, 0.045), hair, Vector3(1.0, 1.1, 0.9))
			_part(head, _capsule(0.12, 0.3), Vector3(0, -0.15, 0.02), hair, Vector3(1.15, 1, 0.95))
