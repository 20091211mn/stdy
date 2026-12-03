extends CharacterBody3D
## اللاعب: منظور الشخص الأول، كشاف يدوي، تفاعل، ومزامنة عبر الشبكة.

const ModelScript := preload("res://scripts/character_model.gd")

const WALK := 2.3
const RUN := 3.9
const GRAVITY := 9.8
const EYE := 1.62

var peer_id := 1
var char_index := 0
var pname := ""
var game

var head: Node3D
var camera: Camera3D
var flashlight: SpotLight3D
var hand: Node3D
var ray: RayCast3D
var model: Node3D
var name_tag: Label3D

## تُزامن عبر الشبكة لتحريك أطراف الشخصية عند الآخرين
var anim_speed := 0.0
var touch_move := Vector2.ZERO
var sprint_toggle := false
var input_locked := false

var _step_dist := 0.0
var _bob := 0.0
var _breath_t := 0.0
var _fatigue := 0.0
var _breath_snd := 0.0


func setup(data: Dictionary) -> void:
	peer_id = int(data["id"])
	char_index = int(data["char"])
	pname = str(data["name"])
	name = str(peer_id)
	position = data["pos"]
	rotation.y = float(data.get("yaw", 0.0))
	collision_layer = 4
	collision_mask = 1 | 4

	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)

	model = ModelScript.new()
	model.name = "Model"
	add_child(model)
	model.setup(char_index)
	_add_contact_shadow()

	head = Node3D.new()
	head.name = "Head"
	head.position.y = EYE
	add_child(head)

	camera = Camera3D.new()
	camera.fov = 72.0
	camera.near = 0.04
	camera.far = 80.0
	head.add_child(camera)

	flashlight = SpotLight3D.new()
	flashlight.position = Vector3(0.18, -0.15, -0.1)
	flashlight.light_color = Color(1.0, 0.94, 0.82)
	flashlight.light_energy = 3.2
	flashlight.spot_range = 11.0
	flashlight.spot_angle = 27.0
	flashlight.spot_angle_attenuation = 1.6
	flashlight.light_volumetric_fog_energy = 0.6
	flashlight.visible = false # الغرفة مضاءة، لا حاجة للكشاف
	head.add_child(flashlight)

	hand = Node3D.new()
	hand.position = Vector3(0.24, -0.3, -0.48)
	head.add_child(hand)

	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -2.4)
	ray.collision_mask = 1 | 2
	ray.add_exception(self)
	camera.add_child(ray)

	name_tag = Label3D.new()
	name_tag.text = pname
	name_tag.font = App.font
	name_tag.font_size = 40
	name_tag.pixel_size = 0.004
	name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_tag.modulate = Color(1, 1, 1, 0.85)
	name_tag.outline_size = 8
	name_tag.position.y = 2.02
	name_tag.no_depth_test = false
	add_child(name_tag)

	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	var cfg := SceneReplicationConfig.new()
	for prop in [NodePath(".:position"), NodePath(".:rotation"), NodePath("Head:rotation"), NodePath(".:anim_speed")]:
		cfg.add_property(prop)
		cfg.property_set_spawn(prop, true)
		cfg.property_set_replication_mode(prop, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	sync.replication_config = cfg
	add_child(sync)

	set_multiplayer_authority(peer_id)


## ظل تلامس ناعم تحت القدمين: يثبّت الشخصية على الأرض حتى حيث لا تصلها ظلال الإضاءة
func _add_contact_shadow() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.62))
	g.set_color(1, Color(0, 0, 0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 96
	gt.height = 96
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = gt
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var q := QuadMesh.new()
	q.size = Vector2(0.95, 0.95)
	q.orientation = PlaneMesh.FACE_Y
	var mi := MeshInstance3D.new()
	mi.name = "ContactShadow"
	mi.mesh = q
	mi.material_override = m
	mi.position.y = 0.012
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func is_local() -> bool:
	return is_multiplayer_authority()


func _ready() -> void:
	if is_local():
		camera.current = true
		model.shadow_only()
		var cs_node := get_node_or_null("ContactShadow")
		if cs_node:
			cs_node.visible = false # ظل جسمك الحقيقي يكفي في منظور الشخص الأول
		name_tag.visible = false
		flashlight.shadow_enabled = App.quality > 0
		if not _is_touch():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		camera.current = false


func _is_touch() -> bool:
	return DisplayServer.is_touchscreen_available()


func look(delta: Vector2) -> void:
	rotate_y(-delta.x)
	head.rotation.x = clampf(head.rotation.x - delta.y, -1.35, 1.35)


func _unhandled_input(event: InputEvent) -> void:
	if not is_local() or input_locked:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look((event as InputEventMouseMotion).relative * 0.0024 * App.sens)
	elif event is InputEventMouseButton and event.is_pressed() and not _is_touch():
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			try_interact()


func _physics_process(delta: float) -> void:
	if not is_local():
		model.animate(delta, anim_speed)
		return

	var inp := Vector2.ZERO
	if not input_locked:
		inp = Input.get_vector("move_left", "move_right", "move_forward", "move_back") + touch_move
		inp = inp.limit_length(1.0)
	var running := Input.is_action_pressed("sprint") or sprint_toggle
	var speed := RUN if running else WALK
	var dir := transform.basis * Vector3(inp.x, 0, inp.y)
	var target := dir * speed
	var accel := 10.0 if inp.length() > 0.01 else 12.0
	velocity.x = lerpf(velocity.x, target.x, accel * delta)
	velocity.z = lerpf(velocity.z, target.z, accel * delta)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = -0.5
	move_and_slide()

	var hv := Vector2(velocity.x, velocity.z).length()
	anim_speed = hv
	model.animate(delta, hv)

	# اهتزاز خفيف للكاميرا وصوت خطوات
	if hv > 0.3:
		_bob += delta * hv * 3.3
		_step_dist += hv * delta
		if _step_dist > (0.75 if running else 0.62):
			_step_dist = 0.0
			App.sfx("step", -10.0)
	# تنفّس الكاميرا (مثل الألعاب الكبيرة): أقوى بعد الجري
	if running and hv > 2.5:
		_fatigue = minf(1.0, _fatigue + delta * 0.18)
	else:
		_fatigue = maxf(0.0, _fatigue - delta * 0.07)
	_breath_t += delta * (1.4 + _fatigue * 2.2)
	var amp := 0.004 + _fatigue * 0.012
	var walk_k := minf(hv, 1.0)
	var target_y := sin(_bob * 2.0) * 0.025 * walk_k + sin(_breath_t) * amp
	var target_x := cos(_bob) * 0.015 * walk_k
	camera.position.y = lerpf(camera.position.y, target_y, delta * 10.0)
	camera.position.x = lerpf(camera.position.x, target_x, delta * 10.0)
	camera.rotation.x = lerpf(camera.rotation.x, sin(_breath_t) * amp * 0.9, delta * 6.0)
	camera.rotation.z = lerpf(camera.rotation.z, sin(_breath_t * 0.5) * amp * 0.6 + cos(_bob) * 0.006 * walk_k, delta * 6.0)
	_breath_snd -= delta
	if _fatigue > 0.45 and _breath_snd <= 0.0:
		_breath_snd = 2.6 - _fatigue
		App.sfx("breath", -14.0 + _fatigue * 8.0)

	# البحث عن شيء أمام اللاعب للتفاعل معه
	var focus := ""
	if ray.is_colliding():
		var c := ray.get_collider()
		if c and c.has_meta("iid"):
			focus = str(c.get_meta("iid"))
	if game:
		game.set_focus(focus)
	if Input.is_action_just_pressed("interact") and not input_locked:
		try_interact()


func try_interact() -> void:
	if game:
		game.interact_pressed()


## لمس مباشر على الشاشة: يبحث عن الشيء تحت إصبع اللاعب
func tap(screen_pos: Vector2) -> void:
	if not game or input_locked:
		return
	var from := camera.project_ray_origin(screen_pos)
	var to := from + camera.project_ray_normal(screen_pos) * 2.8
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var c: Object = hit["collider"]
	if c and c.has_meta("iid"):
		game.set_focus(str(c.get_meta("iid")))
		game.interact_pressed()
