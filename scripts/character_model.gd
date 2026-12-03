extends Node3D
## مجسّم الشخصية. يحمّل أفاتاراً بشرياً واقعياً من assets/characters/<رقم>.glb (يُحمَّل أثناء البناء)،
## ويحرّك عظامه برمجياً (وقوف/مشي) دون الحاجة إلى ملفات حركة. وإن لم يتوفر النموذج
## يبني جسماً بشرياً بديلاً بنسب حقيقية (1.75م).

## إعداد كل أفاتار: طوله في الملف "h" والطول المطلوب "want"، ما يُخفى، وتبديل ألوان بعض الملابس
const AVATARS := {
	0: {"h": 1.815, "want": 1.80, "hide": [], "tint": {"outfit_top": Color(0.2, 0.27, 0.33)}},
	1: {"h": 1.873, "want": 1.70, "hide": [], "tint": {}},
	2: {"h": 1.80, "want": 1.78, "hide": ["headwear"],
		"tint": {"outfit_top": Color(0.17, 0.19, 0.23), "outfit_bottom": Color(0.09, 0.09, 0.11)}},
	3: {"h": 1.766, "want": 1.66, "hide": [], "tint": {}},
}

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
var _avatar := false
var _meshes: Array[GeometryInstance3D] = []

# --- أفاتار GLB ---
var _holder: Node3D
var _skel: Skeleton3D
var _bones := {}
var _rig_ok := false
var _fwd := 1.0 # اتجاه نظر النموذج على محور Z في فضاء الهيكل
var _hips_pos := Vector3.ZERO
var _arm_info := {}
var _t := 0.0


func setup(char_index: int) -> void:
	var path := "res://assets/characters/%d.glb" % char_index
	if ResourceLoader.exists(path):
		var scene := load(path) as PackedScene
		if scene:
			var inst := scene.instantiate()
			if inst is Node3D and _setup_avatar(inst as Node3D, char_index):
				return
			inst.queue_free()
	_build(LOOKS[char_index % LOOKS.size()])


func _setup_avatar(inst: Node3D, idx: int) -> bool:
	var cfg: Dictionary = AVATARS.get(idx, {"h": 1.8, "want": 1.75, "hide": [], "tint": {}})
	_holder = Node3D.new()
	_holder.name = "Holder"
	add_child(_holder)
	_holder.add_child(inst)
	_skel = _find_skel(inst)
	if _skel == null:
		_holder.queue_free()
		_holder = null
		return false
	_collect(inst)
	_dress(inst, cfg)
	_rig_ok = _init_rig()
	_holder.scale = Vector3.ONE * (float(cfg["want"]) / float(cfg["h"]))
	if _fwd > 0.0:
		_holder.rotation.y = PI # النموذج ينظر نحو +Z بينما اللاعب نحو -Z
	_avatar = true
	return true


func _find_skel(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skel(c)
		if r:
			return r
	return null


func _collect(n: Node) -> void:
	if n is GeometryInstance3D:
		_meshes.append(n)
	for c in n.get_children():
		_collect(c)


func _dress(n: Node, cfg: Dictionary) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var nm := str(mi.name).to_lower()
		for h in cfg["hide"]:
			if nm.contains(str(h)):
				mi.visible = false
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tint: Dictionary = cfg["tint"]
		for key in tint.keys():
			if nm.contains(str(key)):
				var m := StandardMaterial3D.new()
				m.albedo_color = tint[key]
				m.roughness = 0.88
				mi.material_override = m
	for c in n.get_children():
		_dress(c, cfg)


func _bone_key(n: String) -> String:
	var s := n.to_lower()
	for pre in ["mixamorig:", "mixamorig_", "mixamorig"]:
		if s.begins_with(pre):
			s = s.substr(pre.length())
			break
	return s.replace("_", "").replace(".", "").replace(":", "").replace(" ", "")


func _rest(i: int) -> Transform3D:
	return _skel.get_bone_global_rest(i)


func _init_rig() -> bool:
	for i in _skel.get_bone_count():
		_bones[_bone_key(_skel.get_bone_name(i))] = i
	for k in ["hips", "leftupleg", "leftleg", "leftfoot", "rightupleg", "rightleg", "rightfoot",
			"leftarm", "leftforearm", "lefthand", "rightarm", "rightforearm", "righthand"]:
		if not _bones.has(k):
			return false
	_skel.reset_bone_poses()
	_hips_pos = _skel.get_bone_rest(int(_bones["hips"])).origin
	# اتجاه النظر: أصابع القدم أمام الكاحل
	var toe := -1
	for tk in ["lefttoebase", "lefttoe", "lefttoes"]:
		if _bones.has(tk):
			toe = int(_bones[tk])
			break
	if toe >= 0:
		var dz := _rest(toe).origin.z - _rest(int(_bones["leftfoot"])).origin.z
		_fwd = 1.0 if dz >= 0.0 else -1.0
	var hips_x := _rest(int(_bones["hips"])).origin.x
	for side in ["left", "right"]:
		var a := int(_bones[side + "arm"])
		var f := int(_bones[side + "forearm"])
		var h := int(_bones[side + "hand"])
		var sx := signf(_rest(a).origin.x - hips_x)
		if sx == 0.0:
			sx = 1.0
		_arm_info[side] = {
			"sx": sx,
			"d_arm": (_rest(f).origin - _rest(a).origin).normalized(),
			"d_fore": (_rest(h).origin - _rest(f).origin).normalized(),
		}
	return true


## للاعب المحلي: يظهر ظله فقط (منظور الشخص الأول)
func shadow_only() -> void:
	for m in _meshes:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func _rotx(theta: float) -> Quaternion:
	# theta موجب = تحريك الطرف نحو الخلف (بعكس اتجاه نظر النموذج)
	return Quaternion(Vector3.RIGHT, theta * _fwd)


func _set_global(i: int, b: Basis) -> void:
	var p := _skel.get_bone_parent(i)
	var pb := Basis.IDENTITY
	if p >= 0:
		pb = _skel.get_bone_global_pose(p).basis.orthonormalized()
	var lb := pb.inverse() * b.orthonormalized()
	_skel.set_bone_pose_rotation(i, lb.get_rotation_quaternion())


func _pose_leg(side: String, theta: float, flex: float) -> void:
	var u := int(_bones[side + "upleg"])
	var l := int(_bones[side + "leg"])
	var f := int(_bones[side + "foot"])
	_set_global(u, Basis(_rotx(theta)) * _rest(u).basis)
	_set_global(l, Basis(_rotx(theta + flex)) * _rest(l).basis)
	_set_global(f, Basis(_rotx(theta * 0.15)) * _rest(f).basis) # القدم شبه مسطحة


func _pose_arm(side: String, swing: float, bend: float) -> void:
	var info: Dictionary = _arm_info[side]
	var a := int(_bones[side + "arm"])
	var f := int(_bones[side + "forearm"])
	var sx: float = info["sx"]
	var d_arm: Vector3 = info["d_arm"]
	var d_fore: Vector3 = info["d_fore"]
	# إنزال الذراع من وضع الحرف T إلى جانب الجسم
	var down := Vector3(sx * 0.13, -1.0, _fwd * 0.04).normalized()
	var q_arm := _rotx(swing) * Quaternion(d_arm, down)
	_set_global(a, Basis(q_arm) * _rest(a).basis)
	# ثني المرفق قليلاً نحو الأمام
	var d1 := q_arm * d_fore
	var target := Vector3(sx * 0.06, -0.8, _fwd * 0.6).normalized()
	var mid := d1.slerp(target, clampf(bend, 0.0, 1.0)).normalized()
	var q_el := Quaternion(d1, mid) * q_arm
	_set_global(f, Basis(q_el) * _rest(f).basis)


func _animate_avatar(delta: float, speed: float) -> void:
	_t += delta
	var k := clampf(speed / 2.6, 0.0, 1.4)
	if k > 0.05:
		_phase += delta * (5.0 + speed * 1.6)
	else:
		_phase = lerpf(_phase, roundf(_phase / PI) * PI, delta * 6.0)
	var sw := sin(_phase)
	var cw := cos(_phase)
	var breathe := sin(_t * 1.7)
	# الورك: ارتفاع خفيف أثناء الخطو وتمايل بسيط
	var bob := -absf(sw) * 0.022 * k + breathe * 0.0015
	_skel.set_bone_pose_position(int(_bones["hips"]), _hips_pos + Vector3(0, bob, 0))
	var th := sw * 0.52 * k
	_pose_leg("left", th, 0.1 * k + 0.85 * k * maxf(0.0, -cw))
	_pose_leg("right", -th, 0.1 * k + 0.85 * k * maxf(0.0, cw))
	var idle := breathe * 0.03
	_pose_arm("left", -th * 0.8 + idle, 0.45 + 0.25 * k * maxf(0.0, cw))
	_pose_arm("right", th * 0.8 - idle, 0.45 + 0.25 * k * maxf(0.0, -cw))


func animate(delta: float, speed: float) -> void:
	if _avatar:
		if _rig_ok and is_instance_valid(_skel):
			_animate_avatar(delta, speed)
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
