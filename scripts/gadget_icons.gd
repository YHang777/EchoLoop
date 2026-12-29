class_name GadgetIcons
extends RefCounted
## Line glyphs for the gadget roster, their Mk II upgrades, the Kit Bag and the guard
## archetypes ("guard_sleepy"...). Same rules as ItemIcons: a 24-unit grid centred on c,
## one colour (fills are the same colour, faded). ItemIcons.draw() asks here first.


static func draw(ci: CanvasItem, id: String, c: Vector2, s: float, col: Color) -> bool:
	var u := s / 24.0
	var w := maxf(1.5, 1.9 * u)
	var p := func(x: float, y: float) -> Vector2: return c + Vector2(x, y) * u
	var fill := Color(col, col.a * 0.26)
	if id.ends_with("_mk2"):
		ItemIcons.draw(ci, id.trim_suffix("_mk2"), c + Vector2(-2, 1) * u, s * 0.86, col)   # (smoke, wedge live there)
		# two upgrade chevrons in the corner
		for i in 2:
			var y := -6.5 + i * 3.5
			ci.draw_polyline(PackedVector2Array([p.call(7, y + 2.5), p.call(9.5, y), p.call(12, y + 2.5)]), col, w * 0.9, true)
		return true
	# gadget pictograms: one stroke weight (w), one corner radius (R), a soft fill under every
	# outline, and the gadget's accent (GadgetModels.ACCENT) on one detail (its LED / core)
	var acc := Color(GadgetModels.accent(id), col.a) if GadgetModels.ACCENT.has(id) and col.a > 0.9 else col   # dim / empty: no accent
	const R := 2.5
	match id:
		"smoke_charge":
			_rr(ci, p, Rect2(-5, -3, 10, 13), R, col, fill, w)
			_rr(ci, p, Rect2(-2.5, -6.5, 5, 3.5), 1.2, col, fill, w)
			ci.draw_line(p.call(-5, 3.5), p.call(5, 3.5), acc, w * 1.2, true)
			ci.draw_polyline(PackedVector2Array([p.call(2.5, -5), p.call(6.5, -4), p.call(6.5, 1)]), col, w, true)
			_ring(ci, p.call(5.5, -9.5), 2.6 * u, col, Color(col, 0.0), w * 0.85)
			_ring(ci, p.call(9.5, -7), 1.8 * u, Color(col, col.a * 0.7), Color(col, 0.0), w * 0.8)
			_ring(ci, p.call(1.5, -11), 1.5 * u, Color(col, col.a * 0.5), Color(col, 0.0), w * 0.7)
		"door_wedge":
			_poly(ci, [p.call(-10, 7), p.call(10, 7), p.call(10, 3), p.call(-10, -4)], col, fill, w)
			for i in 3:
				var x := -5.0 + i * 4.5
				var yy := -4.0 + (x + 10.0) / 20.0 * 7.0
				ci.draw_line(p.call(x, yy + 1.6), p.call(x + 1.6, yy + 2.6), acc, w, true)
			ci.draw_line(p.call(10, -10), p.call(10, 1), Color(col, col.a * 0.55), w, true)
		"decoy_egg":
			var egg := PackedVector2Array()
			for i in 24:
				var a := TAU * i / 24.0
				var r := Vector2(6.2, 7.6 + (1.4 if sin(a) < 0 else 0.0))
				egg.append(p.call(-2 + cos(a) * r.x, 3 + sin(a) * r.y))
			_poly(ci, egg, col, fill, w)
			ci.draw_line(p.call(-8, 4), p.call(4, 4), Color(col, col.a * 0.6), w * 0.8, true)
			ci.draw_circle(p.call(-2, -6.2), 1.8 * u, acc)
			ci.draw_arc(p.call(-2, 2), 11 * u, -1.15, -0.25, 10, col, w, true)
			ci.draw_arc(p.call(-2, 2), 14.5 * u, -1.0, -0.35, 10, Color(col, col.a * 0.55), w, true)
		"emp_puck":
			_rr(ci, p, Rect2(-10, 3, 20, 6), R, col, fill, w)
			ci.draw_line(p.call(-6, 3), p.call(6, 3), acc, w * 1.3, true)
			_poly(ci, [p.call(1, -11), p.call(-4.5, -3.5), p.call(-0.5, -3.5), p.call(-2.5, 1.5), p.call(4.5, -5.5),
				p.call(0.5, -5.5), p.call(3, -11)], acc, Color(acc, acc.a * 0.85), w * 0.6)
			ci.draw_arc(p.call(0, 6), 12 * u, PI + 0.35, TAU - 0.35, 12, Color(col, col.a * 0.45), w * 0.8, true)
		"tranq_dart":
			ci.draw_line(p.call(-3, 3), p.call(9.5, -9.5), col, w, true)
			_poly(ci, [p.call(-9, 9), p.call(-11, 3.5), p.call(-6.5, 6.5)], col, fill, w * 0.8)
			_poly(ci, [p.call(-9, 9), p.call(-3.5, 11), p.call(-6.5, 6.5)], col, fill, w * 0.8)
			var body := [p.call(-7, 5), p.call(-4.5, 2.5), p.call(2, -4), p.call(4.5, -1.5), p.call(-2, 5), p.call(-4.5, 7.5)]
			_poly(ci, body, col, fill, w)
			ci.draw_line(p.call(-2.5, 2.8), p.call(0.8, -0.5), acc, w * 1.6, true)
			_z(ci, p.call(-7, -7), 3.2 * u, Color(col, col.a * 0.8), w * 0.8)
		"grapple_line":
			# a three-prong grappling hook flying up-right on its rope, a coil at the far end
			ci.draw_polyline(PackedVector2Array([p.call(-8.5, 7.5), p.call(-5, 5), p.call(-3, 1), p.call(1.5, -1.5)]), Color(col, col.a * 0.8), w, true)
			_ring(ci, p.call(-8.5, 8.5), 2.6 * u, Color(col, col.a * 0.8), Color(col, 0.0), w * 0.9)
			ci.draw_line(p.call(1.5, -1.5), p.call(6.5, -6.5), col, w * 1.2, true)
			ci.draw_line(p.call(3.5, -9.5), p.call(9.5, -3.5), col, w, true)
			ci.draw_polyline(PackedVector2Array([p.call(3.5, -9.5), p.call(4.5, -12), p.call(7, -12.2)]), col, w, true)
			ci.draw_polyline(PackedVector2Array([p.call(9.5, -3.5), p.call(12, -4.5), p.call(12.2, -7)]), col, w, true)
			ci.draw_line(p.call(6.5, -6.5), p.call(10, -10), col, w, true)
			ci.draw_circle(p.call(6.5, -6.5), 1.7 * u, acc)
		"bump_key":
			_ring(ci, p.call(-6, 0), 4.6 * u, col, fill, w)
			ci.draw_circle(p.call(-6, 0), 1.6 * u, acc)
			_poly(ci, [p.call(-1.5, -1.6), p.call(10, -1.6), p.call(10, 1.6), p.call(9, 4), p.call(7.5, 1.6), p.call(6, 4),
				p.call(4.5, 1.6), p.call(3, 4), p.call(1.5, 1.6), p.call(-1.5, 1.6)], col, fill, w * 0.9)
			for i in 3:
				ci.draw_line(p.call(-7 + i * 4, -7), p.call(-8.5 + i * 4, -10.5), Color(col, col.a * 0.6), w * 0.85, true)
		"sticky_cam":
			_rr(ci, p, Rect2(-9, -5, 12, 10), R, col, fill, w)
			_ring(ci, p.call(-3, 0), 2.8 * u, col, Color(col, 0.0), w * 0.8)
			ci.draw_circle(p.call(-3, 0), 1.5 * u, acc)
			_poly(ci, [p.call(4, -2), p.call(11, -6.5), p.call(11, 6.5), p.call(4, 2)], Color(col, col.a * 0.55), Color(col, col.a * 0.15), w * 0.8)
			for x in [-7.0, -3.0, 1.0]:
				ci.draw_line(p.call(x, 5), p.call(x - 0.8, 8.5), Color(GadgetModels.accent("sticky_goo") if col.a > 0.9 else col, col.a * 0.8), w * 0.8, true)
		"speed_skates":
			_poly(ci, [p.call(-7, -9), p.call(-1, -9), p.call(-1, -3), p.call(8, 0), p.call(9, 4), p.call(-7, 4)], col, fill, w)
			ci.draw_line(p.call(-8, 6.5), p.call(10, 6.5), col, w, true)
			for x in [-4.5, 1.0, 6.5]:
				ci.draw_circle(p.call(x, 9), 2.2 * u, acc)
			for i in 3:
				ci.draw_line(p.call(-12, -5 + i * 3.5), p.call(-9.5, -5 + i * 3.5), Color(col, col.a * 0.5), w * 0.8, true)
		"cardboard_box":
			var top := [p.call(-9, -3), p.call(0, -8), p.call(9, -3), p.call(0, 2)]
			_poly(ci, [p.call(-9, -3), p.call(0, 2), p.call(9, -3), p.call(9, 6), p.call(0, 11), p.call(-9, 6)], col, fill, w)
			_poly(ci, top, col, Color(col, col.a * 0.4), w)
			ci.draw_line(p.call(0, 2), p.call(0, 11), col, w, true)
			ci.draw_line(p.call(-4.5, -5.5), p.call(4.5, -0.5), acc, w * 1.1, true)
			ci.draw_circle(p.call(-5.5, 4.2), 1.1 * u, col)
			ci.draw_circle(p.call(-3, 5.4), 1.1 * u, col)
		"echo_anchor":
			_ring(ci, p.call(0, -8), 2.4 * u, col, fill, w)
			ci.draw_line(p.call(0, -5.6), p.call(0, 9), col, w * 1.1, true)
			ci.draw_line(p.call(-4.5, -2.5), p.call(4.5, -2.5), col, w, true)
			ci.draw_arc(p.call(0, 2), 7.5 * u, 0.2, PI - 0.2, 16, col, w, true)
			_poly(ci, [p.call(7.3, 3.5), p.call(9.5, 0.5), p.call(5.0, 1.0)], col, col, w * 0.6)
			_poly(ci, [p.call(-7.3, 3.5), p.call(-9.5, 0.5), p.call(-5.0, 1.0)], col, col, w * 0.6)
			ci.draw_circle(p.call(0, 9.3), 1.7 * u, acc)
			ci.draw_arc(c, 11.8 * u, -2.5, -0.65, 12, Color(acc, acc.a * 0.6), w * 0.8, true)
		"ghost_veil":
			var ghost: Array = [p.call(-7, 9), p.call(-7, -2)]
			for i in 9:
				var a := PI + PI * i / 8.0
				ghost.append(p.call(cos(a) * 7, -2 + sin(a) * 7))
			ghost.append_array([p.call(7, 9), p.call(4.5, 7), p.call(2, 9), p.call(-0.5, 7), p.call(-3, 9), p.call(-5, 7)])
			_poly(ci, ghost, Color(col, col.a * 0.75), fill, w)
			ci.draw_circle(p.call(-2.5, -2), 1.4 * u, acc)
			ci.draw_circle(p.call(2.5, -2), 1.4 * u, acc)
			ci.draw_arc(c + Vector2(0, 1) * u, 11.5 * u, -2.7, -0.45, 14, col, w * 0.85, true)
		"magnet_glove":
			ci.draw_arc(p.call(-1, -1), 6.5 * u, PI * 0.5, PI * 1.5, 16, col, w * 2.4, true)
			ci.draw_line(p.call(-1, -7.5), p.call(4, -7.5), col, w * 2.4, true)
			ci.draw_line(p.call(-1, 5.5), p.call(4, 5.5), col, w * 2.4, true)
			ci.draw_line(p.call(4, -7.5), p.call(7, -7.5), acc, w * 2.4, true)
			ci.draw_line(p.call(4, 5.5), p.call(7, 5.5), acc, w * 2.4, true)
			for i in 2:
				ci.draw_arc(p.call(7, -1), (4.5 + i * 3.5) * u, -0.6, 0.6, 8, Color(col, col.a * (0.65 - i * 0.25)), w * 0.8, true)
		"signal_jammer":
			_rr(ci, p, Rect2(-6, -2, 12, 12), R, col, fill, w)
			_rr(ci, p, Rect2(-3.5, 0.5, 7, 4), 1.0, acc, Color(acc, acc.a * 0.5), w * 0.6)
			ci.draw_line(p.call(-3, -2), p.call(-4, -9), col, w, true)
			ci.draw_line(p.call(3, -2), p.call(5, -7), col, w, true)
			ci.draw_circle(p.call(-4, -9.5), 1.4 * u, acc)
			ci.draw_line(p.call(-10, -11), p.call(10, 9), Color(col, col.a * 0.95), w * 1.1, true)
		"sticky_goo":
			var goo := PackedVector2Array()
			for i in 16:
				var a := TAU * i / 16.0
				var r := 8.5 + (1.8 if i % 4 == 0 else 0.0) - (1.2 if i % 4 == 2 else 0.0)
				goo.append(p.call(cos(a) * r, 5 + sin(a) * r * 0.45))
			_poly(ci, goo, col, Color(acc, acc.a * 0.35), w)
			ci.draw_line(p.call(-2, 2), p.call(-2, -5), col, w, true)
			ci.draw_circle(p.call(-2, -7), 2.0 * u, acc)
			ci.draw_line(p.call(4, 3), p.call(4, -1), Color(col, col.a * 0.6), w, true)
			ci.draw_circle(p.call(4, -2), 1.2 * u, Color(acc, acc.a * 0.8))
		"laser_pointer":
			# a pen tilted up-right, its beam, and the dot with a little glow
			_poly(ci, [p.call(-11, 9), p.call(-2.5, 0.5), p.call(0.5, 3.5), p.call(-8, 12)], col, fill, w)
			ci.draw_line(p.call(-6.5, 7.5), p.call(-4.5, 5.5), acc, w * 1.3, true)
			ci.draw_line(p.call(0, 2), p.call(7, -5), Color(acc, acc.a * 0.75), w * 0.7, true)
			ci.draw_circle(p.call(8.5, -6.5), 2.6 * u, acc)
			ci.draw_arc(p.call(8.5, -6.5), 5.0 * u, 0, TAU, 14, Color(acc, acc.a * 0.45), w * 0.7, true)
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
		"guard_cat":
			ci.draw_arc(p.call(0, 3), 7.5 * u, 0, TAU, 22, col, w)
			ci.draw_polyline(PackedVector2Array([p.call(-6.5, -1), p.call(-6, -10), p.call(-1.5, -4.5)]), col, w)
			ci.draw_polyline(PackedVector2Array([p.call(6.5, -1), p.call(6, -10), p.call(1.5, -4.5)]), col, w)
			ci.draw_line(p.call(-3, 1), p.call(-3, 4), col, w)
			ci.draw_line(p.call(3, 1), p.call(3, 4), col, w)
			for sx in [-1.0, 1.0]:
				ci.draw_line(p.call(sx * 5, 6), p.call(sx * 11, 5), Color(col, 0.7), w * 0.7)
				ci.draw_line(p.call(sx * 5, 7.5), p.call(sx * 11, 8.5), Color(col, 0.7), w * 0.7)
		_:
			return false
	return true


## Closed shape: soft fill + outline (same weight everywhere).
static func _poly(ci: CanvasItem, pts: Variant, col: Color, fill: Color, w: float) -> void:
	var pa := PackedVector2Array(pts)
	if fill.a > 0.0:
		ci.draw_colored_polygon(pa, fill)
	pa.append(pa[0])
	ci.draw_polyline(pa, col, w, true)


## Rounded rectangle in icon units (r = corner radius): fill + outline.
static func _rr(ci: CanvasItem, p: Callable, r: Rect2, rad: float, col: Color, fill: Color, w: float) -> void:
	var pts: Array = []
	var cs := [Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.end.x - rad, r.end.y - rad),
		Vector2(r.position.x + rad, r.end.y - rad), Vector2(r.position.x + rad, r.position.y + rad)]
	var a0 := [-PI / 2, 0.0, PI / 2, PI]
	for k in 4:
		for i in 4:
			var a: float = a0[k] + PI / 2 * i / 3.0
			pts.append(p.call(cs[k].x + cos(a) * rad, cs[k].y + sin(a) * rad))
	_poly(ci, pts, col, fill, w)


static func _ring(ci: CanvasItem, c: Vector2, r: float, col: Color, fill: Color, w: float) -> void:
	if fill.a > 0.0:
		ci.draw_circle(c, r, fill)
	ci.draw_arc(c, r, 0, TAU, 20, col, w, true)


static func _z(ci: CanvasItem, c: Vector2, r: float, col: Color, w: float) -> void:
	ci.draw_polyline(PackedVector2Array([c + Vector2(-r, -r), c + Vector2(r, -r), c + Vector2(-r, r), c + Vector2(r, r)]), col, w)
