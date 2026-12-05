extends Control
## أيقونات القائمة الجانبية مرسومة برمجياً (بلا ملفات صور ولا خط رموز).

var kind := "play"
var color := Color(0.85, 0.85, 0.85)


func _init(k := "play", c := Color(0.85, 0.85, 0.85)) -> void:
	kind = k
	color = c
	custom_minimum_size = Vector2(34, 34)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout_direction = Control.LAYOUT_DIRECTION_LTR


func set_color(c: Color) -> void:
	color = c
	queue_redraw()


func _draw() -> void:
	var s := minf(size.x, size.y)
	var o := Vector2((size.x - s) / 2.0, (size.y - s) / 2.0)
	var c := o + Vector2(s, s) / 2.0
	var w := maxf(2.0, s * 0.075)
	match kind:
		"play":
			draw_colored_polygon(PackedVector2Array([
				o + Vector2(s * 0.28, s * 0.14), o + Vector2(s * 0.86, s * 0.5), o + Vector2(s * 0.28, s * 0.86)]), color)
		"rooms":
			# باب مفتوح قليلاً
			draw_rect(Rect2(o + Vector2(s * 0.2, s * 0.1), Vector2(s * 0.6, s * 0.8)), color, false, w)
			draw_colored_polygon(PackedVector2Array([
				o + Vector2(s * 0.2, s * 0.1), o + Vector2(s * 0.58, s * 0.2),
				o + Vector2(s * 0.58, s * 0.8), o + Vector2(s * 0.2, s * 0.9)]), Color(color.r, color.g, color.b, color.a * 0.55))
			draw_circle(o + Vector2(s * 0.5, s * 0.52), s * 0.045, color)
		"friends":
			for k in 2:
				var cx := s * (0.36 if k == 0 else 0.68)
				var cy := s * (0.34 if k == 0 else 0.4)
				var r := s * (0.15 if k == 0 else 0.12)
				draw_circle(o + Vector2(cx, cy), r, color)
				draw_arc(o + Vector2(cx, cy + r * 2.9), r * 2.0, PI * 1.1, PI * 1.9, 16, color, w)
		"stats":
			var hs := [0.38, 0.62, 0.84]
			for k in 3:
				var bx := s * (0.18 + k * 0.26)
				draw_rect(Rect2(o + Vector2(bx, s * (0.92 - hs[k])), Vector2(s * 0.18, s * hs[k] - s * 0.04)), color)
		"settings":
			draw_arc(c, s * 0.28, 0.0, TAU, 28, color, w)
			draw_circle(c, s * 0.09, color)
			for k in 8:
				var a := TAU * k / 8.0
				var d := Vector2(cos(a), sin(a))
				draw_line(c + d * s * 0.3, c + d * s * 0.43, color, w * 1.5)
		"howto":
			draw_arc(c, s * 0.4, 0.0, TAU, 28, color, w)
			draw_arc(c + Vector2(0, -s * 0.06), s * 0.13, PI * 1.1, PI * 2.45, 14, color, w)
			draw_line(c + Vector2(s * 0.115, s * 0.02), c + Vector2(0, s * 0.14), color, w)
			draw_circle(c + Vector2(0, s * 0.27), w * 0.7, color)
		"quit":
			draw_arc(c + Vector2(0, s * 0.04), s * 0.3, -PI * 0.3, PI * 1.3 + PI * 0.0, 24, color, w)
			draw_line(c + Vector2(0, -s * 0.42), c + Vector2(0, -s * 0.06), color, w * 1.3)
		"update":
			draw_arc(c, s * 0.3, PI * 0.15, PI * 1.75, 24, color, w)
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(s * 0.3, -s * 0.2), c + Vector2(s * 0.3, s * 0.1), c + Vector2(s * 0.02, -s * 0.06)]), color)
		_:
			draw_circle(c, s * 0.3, color)
