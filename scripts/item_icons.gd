class_name ItemIcons
extends RefCounted
## Clean line glyphs for the item catalog (hideout, payout, HUD chips).
## Every glyph is drawn in a box of size `s` centred on `c`, in one colour.


static func draw(ci: CanvasItem, id: String, c: Vector2, s: float, col: Color) -> void:
	var u := s / 24.0          # glyphs are designed on a 24-unit grid
	var w := maxf(1.5, 1.8 * u)
	var p := func(x: float, y: float) -> Vector2: return c + Vector2(x, y) * u
	if GadgetIcons.draw(ci, id, c, s, col):   # the gadget roster, Mk II upgrades, guard types
		return
	match id:
		"smoke_charge":
			ci.draw_rect(Rect2(p.call(-4, -2), Vector2(8, 11) * u), col, false, w)
			ci.draw_line(p.call(-2, -4), p.call(2, -4), col, w)
			ci.draw_line(p.call(0, -4), p.call(0, -2), col, w)
			ci.draw_arc(p.call(-5, -8), 3.2 * u, PI * 0.5, PI * 2.0, 14, col, w)
			ci.draw_arc(p.call(1, -9.5), 3.8 * u, PI, PI * 2.2, 14, col, w)
			ci.draw_arc(p.call(6.5, -7), 2.8 * u, PI * 1.2, PI * 2.6, 12, col, w)
		"door_wedge":
			ci.draw_colored_polygon(PackedVector2Array([p.call(-10, 6), p.call(10, 6), p.call(10, -3)]), Color(col, 0.25))
			ci.draw_polyline(PackedVector2Array([p.call(-10, 6), p.call(10, 6), p.call(10, -3), p.call(-10, 6)]), col, w)
			ci.draw_line(p.call(-6, -9), p.call(-6, 3), Color(col, 0.6), w)
			ci.draw_line(p.call(-6, -9), p.call(4, -9), Color(col, 0.6), w)
		"tension_wrench":
			ci.draw_polyline(PackedVector2Array([p.call(-9, -7), p.call(-9, 6), p.call(-3, 6)]), col, w * 1.3)
			ci.draw_line(p.call(-4, -2), p.call(9, -2), col, w)
			ci.draw_polyline(PackedVector2Array([p.call(5, -2), p.call(7, -5), p.call(9, -2)]), col, w)
			ci.draw_circle(p.call(-9, -8.5), 1.6 * u, col)
		"contact_mic":
			ci.draw_circle(p.call(-2, 0), 4.5 * u, Color(col, 0.25))
			ci.draw_arc(p.call(-2, 0), 4.5 * u, 0, TAU, 20, col, w)
			ci.draw_line(p.call(-2, 4.5), p.call(-2, 9), col, w)
			ci.draw_arc(p.call(-2, 0), 8 * u, -0.7, 0.7, 10, col, w)
			ci.draw_arc(p.call(-2, 0), 11.5 * u, -0.6, 0.6, 10, Color(col, 0.6), w)
		"carry_harness":
			ci.draw_line(p.call(-8, -9), p.call(8, 9), col, w * 1.3)
			ci.draw_line(p.call(8, -9), p.call(-8, 9), col, w * 1.3)
			ci.draw_rect(Rect2(p.call(-3.5, -3.5), Vector2(7, 7) * u), Color(0, 0, 0, 0.6))
			ci.draw_rect(Rect2(p.call(-3.5, -3.5), Vector2(7, 7) * u), col, false, w)
		"police_scanner":
			ci.draw_rect(Rect2(p.call(-5, -3), Vector2(10, 13) * u), col, false, w)
			ci.draw_line(p.call(3, -3), p.call(3, -10), col, w)
			ci.draw_line(p.call(-2, 2), p.call(2, 2), col, w)
			ci.draw_line(p.call(-2, 5.5), p.call(2, 5.5), col, w)
			ci.draw_arc(p.call(3, -10), 4 * u, -1.2, 0.0, 8, Color(col, 0.7), w)
			ci.draw_arc(p.call(3, -10), 7 * u, -1.1, -0.1, 8, Color(col, 0.45), w)
		"echo_trim":
			ci.draw_arc(p.call(-6, 5), 3 * u, 0, TAU, 14, col, w)
			ci.draw_arc(p.call(6, 5), 3 * u, 0, TAU, 14, col, w)
			ci.draw_line(p.call(-4, 3), p.call(6, -9), col, w)
			ci.draw_line(p.call(4, 3), p.call(-6, -9), col, w)
		"delay_line":
			ci.draw_arc(c, 9 * u, 0, TAU, 28, col, w)
			ci.draw_line(c, p.call(0, -6), col, w)
			ci.draw_line(c, p.call(4.5, 2.5), col, w)
			ci.draw_arc(c, 12 * u, -2.2, -1.0, 10, Color(col, 0.5), w)
		"paradox_damper":
			var sh := PackedVector2Array([p.call(0, -10), p.call(8, -6), p.call(7, 3), p.call(0, 10), p.call(-7, 3), p.call(-8, -6), p.call(0, -10)])
			ci.draw_colored_polygon(sh, Color(col, 0.18))
			ci.draw_polyline(sh, col, w)
			ci.draw_polyline(PackedVector2Array([p.call(-4, -2), p.call(-1, 2), p.call(1, -3), p.call(4, 1)]), col, w)
		"extra_loop_cell":
			ci.draw_rect(Rect2(p.call(-7, -9), Vector2(14, 19) * u), col, false, w)
			ci.draw_line(p.call(-3, -11), p.call(3, -11), col, w * 1.3)
			ci.draw_arc(p.call(0, 0.5), 4 * u, -PI * 0.3, PI * 1.5, 16, col, w)
			ci.draw_colored_polygon(PackedVector2Array([p.call(1.5, -5.5), p.call(4.5, -3.5), p.call(1, -2)]), col)
		"blueprint":
			ci.draw_rect(Rect2(p.call(-9, -8), Vector2(18, 16) * u), Color(col, 0.15))
			ci.draw_rect(Rect2(p.call(-9, -8), Vector2(18, 16) * u), col, false, w)
			ci.draw_polyline(PackedVector2Array([p.call(-9, -1), p.call(-2, -1), p.call(-2, -8)]), col, w * 0.8)
			ci.draw_polyline(PackedVector2Array([p.call(2, 8), p.call(2, 2), p.call(9, 2)]), col, w * 0.8)
			ci.draw_line(p.call(-2, 3), p.call(-2, 8), Color(col, 0.6), w * 0.8)
		"guard_schedule":
			for q in [[-9, 6], [-4, 2], [1, 4], [6, -1]]:
				ci.draw_circle(p.call(q[0], q[1]), 1.4 * u, Color(col, 0.7))
			ci.draw_arc(p.call(4, -5), 5.5 * u, 0, TAU, 20, col, w)
			ci.draw_line(p.call(4, -5), p.call(4, -8.5), col, w)
			ci.draw_line(p.call(4, -5), p.call(6.5, -4), col, w)
			ci.draw_circle(p.call(-8, -6), 2.6 * u, col)
		"camera_feed":
			ci.draw_rect(Rect2(p.call(-8, -5), Vector2(12, 9) * u), col, false, w)
			ci.draw_colored_polygon(PackedVector2Array([p.call(4, -2), p.call(9, -5), p.call(9, 4), p.call(4, 1)]), Color(col, 0.5))
			ci.draw_circle(p.call(-2, -0.5), 2 * u, col)
			ci.draw_line(p.call(-5, 4), p.call(-5, 9), col, w)
			ci.draw_line(p.call(-8, 9), p.call(-2, 9), col, w)
		"insider_tip":
			var bub := PackedVector2Array([p.call(-9, -8), p.call(9, -8), p.call(9, 4), p.call(-1, 4), p.call(-6, 9), p.call(-5, 4), p.call(-9, 4), p.call(-9, -8)])
			ci.draw_colored_polygon(bub, Color(col, 0.15))
			ci.draw_polyline(bub, col, w)
			ci.draw_arc(p.call(0, -3.5), 2.4 * u, PI, TAU + 0.6, 10, col, w)
			ci.draw_line(p.call(1.4, -1.6), p.call(0, 0.2), col, w)
			ci.draw_circle(p.call(0, 2.2), 0.9 * u, col)
		"quick_fingers":
			ci.draw_line(p.call(-8, 8), p.call(5, -5), col, w * 1.3)
			ci.draw_polyline(PackedVector2Array([p.call(5, -5), p.call(8, -5), p.call(8, -8)]), col, w)
			ci.draw_circle(p.call(-8, 8), 2.4 * u, col)
			for a in [0.0, PI / 2, PI, PI * 1.5]:
				ci.draw_line(p.call(-3, -6) + Vector2.from_angle(a) * 1.5 * u, p.call(-3, -6) + Vector2.from_angle(a) * 4 * u, Color(col, 0.8), w * 0.8)
		"soft_step":
			Gfx.ellipse(ci, p.call(-2, 3), Vector2(4.2, 6.5) * u, Color(col, 0.85))
			for q in [[-5, -6], [-2, -7.5], [1, -6.5], [3, -4]]:
				ci.draw_circle(p.call(q[0], q[1]), 1.4 * u, col)
			ci.draw_arc(p.call(3, 3), 6 * u, -0.8, 0.8, 10, Color(col, 0.35), w * 0.8)
			ci.draw_arc(p.call(3, 3), 9 * u, -0.7, 0.7, 10, Color(col, 0.2), w * 0.8)
		"packmule":
			Gfx.ellipse(ci, p.call(0, 4), Vector2(7, 7) * u, Color(col, 0.2))
			ci.draw_arc(p.call(0, 4), 7 * u, 0, TAU, 22, col, w)
			ci.draw_line(p.call(-3, -3), p.call(3, -3), col, w)
			ci.draw_line(p.call(0, -11), p.call(0, -5), col, w)
			ci.draw_polyline(PackedVector2Array([p.call(-3, -8), p.call(0, -11), p.call(3, -8)]), col, w)
		"cool_head":
			for i in 3:
				var a := PI / 3.0 * i
				var d := Vector2.from_angle(a) * 9.5 * u
				ci.draw_line(c - d, c + d, col, w)
				for sgn in [-1.0, 1.0]:
					var tip: Vector2 = c + d * sgn * 0.62
					ci.draw_line(tip, tip + Vector2.from_angle(a + 0.7 * sgn + (PI if sgn < 0 else 0.0)) * 3.0 * u, col, w * 0.8)
					ci.draw_line(tip, tip + Vector2.from_angle(a - 0.7 * sgn + (PI if sgn < 0 else 0.0)) * 3.0 * u, col, w * 0.8)
		_:
			_category(ci, Progression.item(id).get("cat", ""), c, u, w, col)


static func _category(ci: CanvasItem, cat: String, c: Vector2, u: float, w: float, col: Color) -> void:
	match cat:
		"gadget", "consumable":
			var pts := PackedVector2Array()
			for i in 7:
				pts.append(c + Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * 9.0 * u)
			ci.draw_polyline(pts, col, w)
			ci.draw_circle(c, 2.2 * u, col)
		"tool":
			ci.draw_line(c + Vector2(-7, 7) * u, c + Vector2(3, -3) * u, col, w * 1.4)
			ci.draw_arc(c + Vector2(5, -5) * u, 4.5 * u, PI * 0.25 + 0.6, PI * 0.25 + TAU - 0.6, 16, col, w)
		"echo":
			ci.draw_arc(c, 9 * u, 0, TAU, 24, Color(col, 0.4), w)
			ci.draw_arc(c, 5.5 * u, 0, TAU, 20, Color(col, 0.7), w)
			ci.draw_circle(c, 2.2 * u, col)
		"intel":
			ci.draw_rect(Rect2(c + Vector2(-7, -9) * u, Vector2(14, 18) * u), col, false, w)
			for i in 3:
				ci.draw_line(c + Vector2(-4, -4 + i * 4) * u, c + Vector2(4, -4 + i * 4) * u, Color(col, 0.7), w * 0.8)
		"perk":
			Gfx.star(ci, c, 9.5 * u, Color(col, 0.25))
			var pts := PackedVector2Array()
			for i in 11:
				var a := -PI / 2 + TAU * i / 10.0
				pts.append(c + Vector2(cos(a), sin(a)) * (9.5 * u if i % 2 == 0 else 4.3 * u))
			ci.draw_polyline(pts, col, w)
		"cosmetic":
			Gfx.ellipse(ci, c, Vector2(9, 10) * u, Color(col, 0.18))
			ci.draw_arc(c, 9.5 * u, 0, TAU, 24, col, w)
			Gfx.ellipse(ci, c + Vector2(-3.5, -1) * u, Vector2(2.2, 1.4) * u, col)
			Gfx.ellipse(ci, c + Vector2(3.5, -1) * u, Vector2(2.2, 1.4) * u, col)
		_:
			ci.draw_arc(c, 8 * u, 0, TAU, 20, col, w)
