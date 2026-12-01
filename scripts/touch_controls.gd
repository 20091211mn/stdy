extends Control
## تحكم اللمس: عصا تحكم ديناميكية يساراً، سحب للنظر يميناً، وزر تفاعل وزر جري.

var player
var enabled := true

var _move_idx := -1
var _move_origin := Vector2.ZERO
var _move_pos := Vector2.ZERO
var _look_idx := -1
var _look_last := Vector2.ZERO
var _btn_idx := {}
var _interact_flash := 0.0
var _look_start := Vector2.ZERO
var _look_time := 0
var _look_moved := 0.0

const STICK_R := 90.0
const LOOK_SENS := 0.0055


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _btn_interact() -> Rect2:
	var s := get_viewport_rect().size
	return Rect2(s.x - 220, s.y - 230, 170, 170)


func _btn_run() -> Rect2:
	var s := get_viewport_rect().size
	return Rect2(s.x - 190, s.y - 190, 130, 130)


func _input(event: InputEvent) -> void:
	if not enabled or not is_instance_valid(player):
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if _btn_run().grow(15).has_point(t.position):
				_btn_idx[t.index] = "run"
				player.sprint_toggle = not player.sprint_toggle
			elif t.position.x < get_viewport_rect().size.x * 0.45 and _move_idx == -1:
				_move_idx = t.index
				_move_origin = t.position
				_move_pos = t.position
			elif _look_idx == -1 and t.position.y > 90:
				_look_idx = t.index
				_look_last = t.position
				_look_start = t.position
				_look_time = Time.get_ticks_msec()
				_look_moved = 0.0
		else:
			if t.index == _move_idx:
				_move_idx = -1
				player.touch_move = Vector2.ZERO
			elif t.index == _look_idx:
				_look_idx = -1
				# لمسة قصيرة بدون سحب = تفاعل مع الشيء تحت الإصبع
				if _look_moved < 18.0 and Time.get_ticks_msec() - _look_time < 350:
					if player.game and player.game.is_inspecting():
						player.game.inspect_tap()
					else:
						player.tap(t.position)
			_btn_idx.erase(t.index)
		queue_redraw()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _move_idx:
			_move_pos = d.position
			var v := (_move_pos - _move_origin) / STICK_R
			player.touch_move = v.limit_length(1.0)
			queue_redraw()
		elif d.index == _look_idx:
			var rel := d.position - _look_last
			_look_moved += rel.length()
			if player.game and player.game.is_inspecting():
				player.game.inspect_rotate(rel * 0.01)
			else:
				player.look(rel * LOOK_SENS)
			_look_last = d.position


func release_all() -> void:
	_move_idx = -1
	_look_idx = -1
	if is_instance_valid(player):
		player.touch_move = Vector2.ZERO
	queue_redraw()


func _process(delta: float) -> void:
	if _interact_flash > 0.0:
		_interact_flash -= delta
		queue_redraw()


func _draw() -> void:
	if not enabled:
		return
	var white := Color(1, 1, 1, 0.22)
	if _move_idx != -1:
		draw_circle(_move_origin, STICK_R, Color(1, 1, 1, 0.08))
		draw_arc(_move_origin, STICK_R, 0, TAU, 48, white, 3.0, true)
		var knob := _move_origin + (_move_pos - _move_origin).limit_length(STICK_R)
		draw_circle(knob, 38, Color(1, 1, 1, 0.3))
	else:
		var s := get_viewport_rect().size
		var hint := Vector2(170, s.y - 170)
		draw_arc(hint, STICK_R, 0, TAU, 48, Color(1, 1, 1, 0.1), 2.0, true)
		draw_circle(hint, 30, Color(1, 1, 1, 0.08))

	var rr := _btn_run()
	var on: bool = is_instance_valid(player) and player.sprint_toggle
	var rc := Color(0.6, 0.9, 1.0, 0.6 if on else 0.25)
	draw_circle(rr.get_center(), rr.size.x / 2.0, Color(0, 0, 0, 0.25))
	draw_arc(rr.get_center(), rr.size.x / 2.0, 0, TAU, 40, rc, 3.0, true)
	# أيقونة جري: سهمان
	var c := rr.get_center()
	for k in 2:
		var o := Vector2(-12 + k * 16, 0)
		draw_polyline(PackedVector2Array([c + o + Vector2(-8, -16), c + o + Vector2(8, 0), c + o + Vector2(-8, 16)]), rc, 5.0, true)


func _draw_hand(c: Vector2, col: Color) -> void:
	# يد مفتوحة مبسطة
	draw_circle(c + Vector2(0, 14), 26, col)
	for i in 4:
		var x := -21.0 + i * 14.0
		draw_line(c + Vector2(x, 4), c + Vector2(x, -30 + absf(i - 1.5) * 6.0), col, 10.0, true)
	draw_line(c + Vector2(24, 18), c + Vector2(40, -2), col, 10.0, true)
