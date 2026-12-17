class_name GadgetIcons
extends RefCounted
## Line glyphs for the gadget roster, their Mk II upgrades, the Kit Bag and the guard
## archetypes ("guard_sleepy"...). Same rules as ItemIcons: a 24-unit grid centred on c,
## one colour (fills are the same colour, faded). ItemIcons.draw() asks here first.


static func draw(ci: CanvasItem, id: String, c: Vector2, s: float, col: Color) -> bool:
	var u := s / 24.0
	var w := maxf(1.5, 1.8 * u)
	var p := func(x: float, y: float) -> Vector2: return c + Vector2(x, y) * u
	var fill := Color(col, 0.22)
	if id.ends_with("_mk2"):
		ItemIcons.draw(ci, id.trim_suffix("_mk2"), c + Vector2(-2, 1) * u, s * 0.86, col)   # (smoke, wedge live there)
		# two upgrade chevrons in the corner
		for i in 2:
			var y := -6.5 + i * 3.5
			ci.draw_polyline(PackedVector2Array([p.call(7, y + 2.5), p.call(9.5, y), p.call(12, y + 2.5)]), col, w * 0.9)
		return true
	match id:
		"decoy_egg":
			Gfx.ellipse(ci, p.call(-2, 2), Vector2(6, 7.5) * u, fill)
			var egg := PackedVector2Array()
			for i in 25:
				var a := TAU * i / 24.0
				var r := Vector2(6.0, 7.5 + (1.2 if sin(a) < 0 else 0.0))
				egg.append(p.call(-2 + cos(a) * r.x, 2 + sin(a) * r.y))
			ci.draw_polyline(egg, col, w)
			ci.draw_arc(p.call(-2, 2), 11 * u, -1.1, -0.2, 8, col, w)
			ci.draw_arc(p.call(-2, 2), 14.5 * u, -1.0, -0.3, 8, Color(col, 0.55), w)
		"emp_puck":
			Gfx.ellipse(ci, p.call(0, 4), Vector2(8, 3.5) * u, fill)
			ci.draw_arc(p.call(0, 4), 8 * u, 0, TAU, 22, col, w)
			ci.draw_polyline(PackedVector2Array([p.call(-1, -11), p.call(-4, -4), p.call(1, -5), p.call(-2, 2)]), col, w * 1.1)
			ci.draw_arc(p.call(0, 4), 11.5 * u, PI + 0.4, TAU - 0.4, 10, Color(col, 0.5), w * 0.8)
		"tranq_dart":
			ci.draw_line(p.call(-9, 9), p.call(6, -6), col, w * 1.2)
			ci.draw_colored_polygon(PackedVector2Array([p.call(10, -10), p.call(4, -7.5), p.call(7.5, -4)]), col)
			ci.draw_colored_polygon(PackedVector2Array([p.call(-9, 9), p.call(-11, 3), p.call(-6, 6)]), Color(col, 0.6))
			ci.draw_colored_polygon(PackedVector2Array([p.call(-9, 9), p.call(-3, 11), p.call(-6, 6)]), Color(col, 0.6))
			_z(ci, p.call(-6, -7), 3.5 * u, col, w * 0.8)
		"grapple_line":
			ci.draw_line(p.call(-10, 8), p.call(4, -5), col, w)
			ci.draw_line(p.call(4, -5), p.call(4, -10), col, w * 1.2)
			ci.draw_arc(p.call(1, -6), 3.5 * u, PI * 0.6, PI * 1.4, 8, col, w)
			ci.draw_arc(p.call(7, -6), 3.5 * u, -PI * 0.4, PI * 0.4, 8, col, w)
			for i in 3:
				ci.draw_line(p.call(-10 + i * 2.5, 11), p.call(-10 + i * 2.5 + 1.5, 11), Color(col, 0.5), w)
		"bump_key":
			ci.draw_arc(p.call(-6, 0), 4 * u, 0, TAU, 16, col, w)
			ci.draw_line(p.call(-2, 0), p.call(10, 0), col, w)
			for x in [3.0, 6.0, 9.0]:
				ci.draw_line(p.call(x, 0), p.call(x, 3), col, w)
			for i in 3:
				ci.draw_line(p.call(-6 + i * 4, -6), p.call(-8 + i * 4, -10), Color(col, 0.6), w * 0.8)
		"sticky_cam":
			ci.draw_rect(Rect2(p.call(-8, -4), Vector2(11, 8) * u), fill)
			ci.draw_rect(Rect2(p.call(-8, -4), Vector2(11, 8) * u), col, false, w)
			ci.draw_circle(p.call(-2.5, 0), 2.2 * u, col)
			ci.draw_colored_polygon(PackedVector2Array([p.call(3, -1.5), p.call(11, -6), p.call(11, 6), p.call(3, 1.5)]), Color(col, 0.3))
			for x in [-7.0, -3.0, 1.0]:
				ci.draw_line(p.call(x, 4), p.call(x - 1, 8), Color(col, 0.6), w * 0.8)
		"speed_skates":
			ci.draw_polyline(PackedVector2Array([p.call(-6, -9), p.call(-6, 2), p.call(8, 2), p.call(8, -1), p.call(0, -3), p.call(0, -9)]), col, w)
			ci.draw_line(p.call(-8, 5), p.call(10, 5), col, w)
			ci.draw_circle(p.call(-4, 8), 2 * u, col)
			ci.draw_circle(p.call(5, 8), 2 * u, col)
			for i in 3:
				ci.draw_line(p.call(-11, -4 + i * 3), p.call(-8.5, -4 + i * 3), Color(col, 0.5), w * 0.8)
		"cardboard_box":
			var top := PackedVector2Array([p.call(-9, -3), p.call(0, -8), p.call(9, -3), p.call(0, 2), p.call(-9, -3)])
			ci.draw_colored_polygon(top, fill)
			ci.draw_polyline(top, col, w)
			ci.draw_polyline(PackedVector2Array([p.call(-9, -3), p.call(-9, 6), p.call(0, 11), p.call(9, 6), p.call(9, -3)]), col, w)
			ci.draw_line(p.call(0, 2), p.call(0, 11), col, w)
			ci.draw_circle(p.call(-4.5, 4), 1.2 * u, col)
			ci.draw_circle(p.call(-2, 5.3), 1.2 * u, col)
		"echo_anchor":
			ci.draw_arc(p.call(0, -7), 2.5 * u, 0, TAU, 12, col, w)
			ci.draw_line(p.call(0, -4.5), p.call(0, 9), col, w)
			ci.draw_line(p.call(-4, -2), p.call(4, -2), col, w)
			ci.draw_arc(p.call(0, 2), 7 * u, 0.25, PI - 0.25, 14, col, w)
			ci.draw_arc(c, 11.5 * u, 0, TAU, 28, Color(col, 0.3), w * 0.8)
		"ghost_veil":
			var ghost := PackedVector2Array([p.call(-7, 9), p.call(-7, -2)])
			for i in 9:
				var a := PI + PI * i / 8.0
				ghost.append(p.call(cos(a) * 7, -2 + sin(a) * 7))
			ghost.append_array(PackedVector2Array([p.call(7, 9), p.call(4.5, 7), p.call(2, 9), p.call(-0.5, 7), p.call(-3, 9), p.call(-5, 7), p.call(-7, 9)]))
			ci.draw_colored_polygon(ghost, fill)
			ci.draw_polyline(ghost, Color(col, 0.55), w)
			ci.draw_circle(p.call(-2.5, -2), 1.3 * u, col)
			ci.draw_circle(p.call(2.5, -2), 1.3 * u, col)
			ci.draw_arc(c, 11.5 * u, -2.6, -0.5, 10, col, w * 0.8)
		"magnet_glove":
			ci.draw_arc(p.call(-2, -1), 7 * u, PI * 0.5, PI * 1.5, 14, col, w * 2.0)
			ci.draw_line(p.call(-2, -8), p.call(4, -8), col, w * 2.0)
			ci.draw_line(p.call(-2, 6), p.call(4, 6), col, w * 2.0)
			ci.draw_line(p.call(4, -8), p.call(6, -8), Color(col, 0.5), w * 2.0)
			ci.draw_line(p.call(4, 6), p.call(6, 6), Color(col, 0.5), w * 2.0)
			for i in 2:
				ci.draw_arc(p.call(6, -1), (4 + i * 3.5) * u, -0.7, 0.7, 6, Color(col, 0.6 - i * 0.2), w * 0.8)
		"signal_jammer":
			ci.draw_rect(Rect2(p.call(-5, -2), Vector2(10, 11) * u), col, false, w)
			ci.draw_line(p.call(0, -2), p.call(0, -9), col, w)
			ci.draw_line(p.call(-8, -11), p.call(8, 5), Color(col, 0.9), w * 1.2)
			ci.draw_arc(p.call(0, -9), 4 * u, -2.4, -0.7, 8, Color(col, 0.5), w * 0.8)
			ci.draw_circle(p.call(-2, 3), 1.2 * u, col)
		"sticky_goo":
			var goo := PackedVector2Array()
			for i in 17:
				var a := TAU * i / 16.0
				var r := 8.0 + (1.8 if i % 4 == 0 else 0.0) - (1.2 if i % 4 == 2 else 0.0)
				goo.append(p.call(cos(a) * r, 4 + sin(a) * r * 0.45))
			ci.draw_colored_polygon(goo, fill)
			ci.draw_polyline(goo, col, w)
			ci.draw_line(p.call(-2, 1), p.call(-2, -6), col, w)
			ci.draw_circle(p.call(-2, -7.5), 1.8 * u, col)
			ci.draw_line(p.call(4, 2), p.call(4, -2), Color(col, 0.6), w)
		"kit_bag":
			var bag := PackedVector2Array([p.call(-9, -3), p.call(9, -3), p.call(8, 9), p.call(-8, 9), p.call(-9, -3)])
			ci.draw_colored_polygon(bag, fill)
			ci.draw_polyline(bag, col, w)
			ci.draw_arc(p.call(0, -3), 5 * u, PI, TAU, 12, col, w)
			ci.draw_line(p.call(-3, 3), p.call(3, 3), col, w)
			ci.draw_line(p.call(0, 0), p.call(0, 6), col, w)
		"guard_sleepy":
			ci.draw_arc(p.call(-2, 3), 7.5 * u, 0, TAU, 22, col, w)
			ci.draw_arc(p.call(-5, 3), 1.8 * u, 0.2, PI - 0.2, 6, col, w * 0.8)
			ci.draw_arc(p.call(1, 3), 1.8 * u, 0.2, PI - 0.2, 6, col, w * 0.8)
			_z(ci, p.call(7, -7), 4.0 * u, col, w * 0.9)
			_z(ci, p.call(3, -11), 2.6 * u, Color(col, 0.6), w * 0.7)
		"guard_hound":
			ci.draw_polyline(PackedVector2Array([p.call(-10, 2), p.call(-10, -2), p.call(4, -2), p.call(6, -7), p.call(11, -4),
				p.call(11, 0), p.call(7, 1), p.call(6, 4), p.call(-10, 4)]), col, w)
			ci.draw_line(p.call(-8, 4), p.call(-8, 9), col, w)
			ci.draw_line(p.call(3, 4), p.call(3, 9), col, w)
			ci.draw_line(p.call(-10, -1), p.call(-13, -5), col, w)
			for i in 3:
				ci.draw_circle(p.call(13 + i * 0, -9 - i * 2.5), (0.8 + i * 0.3) * u, Color(col, 0.7 - i * 0.2))
		"guard_chief":
			ci.draw_arc(p.call(0, 4), 7 * u, 0, TAU, 20, col, w)
			ci.draw_rect(Rect2(p.call(-6, -6), Vector2(12, 3.5) * u), col)
			ci.draw_line(p.call(5, -3), p.call(9, -11), col, w)
			ci.draw_circle(p.call(9, -11), 1.5 * u, col)
			ci.draw_arc(p.call(9, -11), 4 * u, -2.2, -0.4, 6, Color(col, 0.6), w * 0.8)
		"guard_drone":
			ci.draw_rect(Rect2(p.call(-5, -5), Vector2(10, 5) * u), col, false, w)
			for x in [-9.0, 9.0]:
				ci.draw_line(p.call(x * 0.55, -3), p.call(x, -7), col, w)
				ci.draw_line(p.call(x - 3.5, -8), p.call(x + 3.5, -8), col, w)
			ci.draw_colored_polygon(PackedVector2Array([p.call(-2, 0), p.call(2, 0), p.call(7, 10), p.call(-7, 10)]), Color(col, 0.3))
		"guard_watcher":
			ci.draw_arc(p.call(0, 2), 8.5 * u, 0, TAU, 22, col, w)
			ci.draw_arc(p.call(-3.5, 1), 2.8 * u, 0, TAU, 10, col, w)
			ci.draw_arc(p.call(3.5, 1), 2.8 * u, 0, TAU, 10, col, w)
			ci.draw_circle(p.call(-3.5, 1), 1.1 * u, col)
			ci.draw_circle(p.call(3.5, 1), 1.1 * u, col)
			ci.draw_polyline(PackedVector2Array([p.call(-7, -5), p.call(-6, -10), p.call(-3, -6)]), col, w)
			ci.draw_polyline(PackedVector2Array([p.call(7, -5), p.call(6, -10), p.call(3, -6)]), col, w)
		_:
			return false
	return true


static func _z(ci: CanvasItem, c: Vector2, r: float, col: Color, w: float) -> void:
	ci.draw_polyline(PackedVector2Array([c + Vector2(-r, -r), c + Vector2(r, -r), c + Vector2(-r, r), c + Vector2(r, r)]), col, w)
