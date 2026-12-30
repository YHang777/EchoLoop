class_name WallArt
extends RefCounted
## The hideout's posters, city map and tool board (docs/ART_BIBLE.md "Round 13"): flat paper
## shapes in a picture's own space (x right, y up, z out of the wall). Render only; everything
## lands in the PropMesh slots the wall already uses, so no new draw calls or shaders.

const Z := 0.036            # m: just off the poster's paper
const STEP := 0.0012        # m between the layers of one picture

const INK := Color(0.12, 0.1, 0.12)
const CREAM := Color(0.97, 0.89, 0.7)


# ---------------------------------------------------------------- shapes

## A flat polygon facing out of the wall (concave is fine), either way round.
static func shape(m: PropMesh, pts: PackedVector2Array, layer: int, col: Color) -> void:
	var z := Z + STEP * layer
	var idx := Geometry2D.triangulate_polygon(pts)
	for k in range(0, idx.size(), 3):
		var a := pts[idx[k]]
		var b := pts[idx[k + 1]]
		var c := pts[idx[k + 2]]
		if (b - a).cross(c - a) < 0.0:
			var t := b
			b = c
			c = t
		m.tri("matte", Vector3(a.x, a.y, z), Vector3(b.x, b.y, z), Vector3(c.x, c.y, z), Vector3.BACK, Vector3.BACK, Vector3.BACK, col)


static func disc(m: PropMesh, c: Vector2, r: Vector2, layer: int, col: Color, n := 24) -> void:
	var pts := PackedVector2Array()
	for i in n:
		pts.append(c + Vector2.from_angle(TAU * i / n) * r)
	shape(m, pts, layer, col)


static func bar(m: PropMesh, a: Vector2, b: Vector2, w: float, layer: int, col: Color) -> void:
	var n := (b - a).normalized().orthogonal() * w * 0.5
	shape(m, PackedVector2Array([a + n, b + n, b - n, a - n]), layer, col)


static func path(m: PropMesh, pts: Array, w: float, layer: int, col: Color) -> void:
	for i in pts.size() - 1:
		bar(m, pts[i], pts[i + 1], w, layer, col)
		if i > 0:
			disc(m, pts[i], Vector2.ONE * w * 0.5, layer, col, 10)


## The crew egg's half width at height y (-1.2 r .. 1.2 r): fuller below the middle.
static func _half(y: float, r: float) -> float:
	var k := clampf(y / (r * 1.2), -1.0, 1.0)
	return r * sqrt(1.0 - k * k) * (1.0 - 0.1 * k)


## A slice of the egg between two heights.
static func _band(m: PropMesh, at: Vector2, r: float, y0: float, y1: float, layer: int, col: Color, grow := 0.0) -> void:
	var pts := PackedVector2Array()
	var n := maxi(3, int((y1 - y0) / r * 12.0))
	for i in n + 1:
		var y := lerpf(y0, y1, float(i) / n)
		pts.append(at + Vector2(_half(y, r) + grow, y))
	for i in n + 1:
		var y := lerpf(y1, y0, float(i) / n)
		pts.append(at + Vector2(-_half(y, r) - grow, y))
	shape(m, pts, layer, col)


## A crew egg's portrait: `r` its half width, `fade` 0..1 blends it into `paper` (an echo).
static func egg(m: PropMesh, at: Vector2, r: float, col: Color, layer: int, paper := Color.WHITE, fade := 0.0) -> void:
	var c := func(k: Color) -> Color: return k.lerp(paper, fade)
	for s in [-1.0, 1.0]:       # shoes
		disc(m, at + Vector2(s * r * 0.38, -r * 1.2), Vector2(r * 0.3, r * 0.15), layer, c.call(INK))
	_band(m, at, r, -r * 1.199, r * 1.199, layer + 1, c.call(CREAM.lightened(0.4)))
	for k in 3:
		var y := -r * (0.92 - k * 0.42)
		_band(m, at, r, y, y + r * 0.21, layer + 2, c.call(col))
	_band(m, at, r, r * 0.2, r * 0.6, layer + 2, c.call(INK), r * 0.02)      # the mask
	for s in [-1.0, 1.0]:
		disc(m, at + Vector2(s * r * 0.33, r * 0.38), Vector2(r * 0.21, r * 0.23), layer + 3, c.call(Color.WHITE), 18)
		disc(m, at + Vector2(s * r * 0.3, r * 0.35), Vector2(r * 0.12, r * 0.14), layer + 4, c.call(INK), 14)
		disc(m, at + Vector2(s * r * 0.3 + r * 0.05, r * 0.41), Vector2.ONE * r * 0.04, layer + 5, c.call(Color.WHITE), 8)
	# the beanie: dome, cuff, bobble
	var dome := PackedVector2Array()
	for i in 15:
		dome.append(at + Vector2(0, r * 0.78) + Vector2.from_angle(PI * i / 14.0) * Vector2(r * 0.8, r * 0.62))
	shape(m, dome, layer + 2, c.call(col.darkened(0.12)))
	bar(m, at + Vector2(-r * 0.84, r * 0.76), at + Vector2(r * 0.84, r * 0.76), r * 0.22, layer + 3, c.call(CREAM))
	disc(m, at + Vector2(0, r * 1.45), Vector2.ONE * r * 0.17, layer + 3, c.call(CREAM), 14)


# ---------------------------------------------------------------- the pictures (sz = the paper)

## The crew's own gig poster: a masked egg in the sun's rays.
static func gig(m: PropMesh, sz: Vector2, paper: Color) -> void:
	var c := Vector2(0, sz.y * 0.1)
	var lim := sz * 0.5 - Vector2.ONE * 0.03
	for k in 12:                # rays out to the paper's margin
		var tri := PackedVector2Array([c])
		for e in [0.0, 0.5]:
			var d := Vector2.from_angle(TAU * (k + e) / 12.0)
			tri.append(c + d * 3.0)
		for part in Geometry2D.intersect_polygons(tri, PackedVector2Array([-lim, Vector2(lim.x, -lim.y), lim, Vector2(-lim.x, lim.y)])):
			shape(m, part, 0, paper.lightened(0.28))
	disc(m, c, Vector2.ONE * sz.x * 0.36, 1, Color(1.0, 0.72, 0.3), 40)
	egg(m, c + Vector2(0, -sz.x * 0.02), sz.x * 0.2, Gfx.PLAYER["A"], 2)
	shape(m, PackedVector2Array([Vector2(-lim.x, -lim.y), Vector2(lim.x, -lim.y), Vector2(lim.x, -sz.y * 0.27), Vector2(-lim.x, -sz.y * 0.27)]), 2, INK)


## A night print: one egg out for a stroll, the loops before it fading behind.
static func echoes(m: PropMesh, sz: Vector2) -> void:
	var night := Color(0.11, 0.17, 0.33)
	var lim := sz * 0.5 - Vector2.ONE * 0.035
	shape(m, PackedVector2Array([-lim, Vector2(lim.x, -lim.y), lim, Vector2(-lim.x, lim.y)]), 0, night)
	disc(m, Vector2(sz.x * 0.27, sz.y * 0.2), Vector2.ONE * sz.y * 0.17, 1, Color(0.98, 0.9, 0.66), 32)
	disc(m, Vector2(sz.x * 0.235, sz.y * 0.225), Vector2.ONE * sz.y * 0.14, 2, night, 32)
	for k in 9:                 # stars
		var p := Vector2(sin(k * 2.4) * 0.42, 0.12 + 0.3 * absf(sin(k * 1.7 + 0.4))) * sz
		disc(m, p, Vector2.ONE * (0.006 + 0.003 * (k % 3)), 1, CREAM, 8)
	var x := -lim.x             # the rooftops they walk on
	for k in 8:
		var w := lim.x * 2.0 / 8.0
		var h: float = sz.y * [0.1, 0.17, 0.12, 0.2, 0.09, 0.15, 0.11, 0.18][k]
		shape(m, PackedVector2Array([Vector2(x, -lim.y), Vector2(x + w, -lim.y), Vector2(x + w, -lim.y + h), Vector2(x, -lim.y + h)]), 1, Color(0.2, 0.3, 0.5))
		if k % 2 == 1:
			disc(m, Vector2(x + w * 0.5, -lim.y + h * 0.6), Vector2(0.012, 0.016), 2, Color(1.0, 0.8, 0.4), 4)
		x += w
	for k in 3:
		egg(m, Vector2(-sz.x * 0.3 + k * sz.x * 0.2, -sz.y * 0.06), sz.y * 0.17, Gfx.PLAYER["A"], 3 + k * 7, Color(0.24, 0.42, 0.66), [0.8, 0.5, 0.0][k])


## The city: a river, a park, blocks between the streets, and tonight's way in and out.
static func city(m: PropMesh, sz: Vector2) -> void:
	var street := Color(0.93, 0.89, 0.78)
	var lim := sz * 0.5 - Vector2.ONE * 0.035
	shape(m, PackedVector2Array([-lim, Vector2(lim.x, -lim.y), lim, Vector2(-lim.x, lim.y)]), 0, street)
	var cols := 8
	var rows := 6
	var cell := Vector2(lim.x * 2.0 / cols, lim.y * 2.0 / rows)
	for y in rows:
		for i in cols:
			var o := -lim + Vector2(i, y) * cell + cell * 0.09
			var e := cell * 0.82
			var park := (i == 1 or i == 2) and (y == 3 or y == 4)
			var col := Color(0.5, 0.66, 0.42) if park else Color(0.8, 0.71, 0.55).darkened(0.05 * ((i * 5 + y * 3) % 4))
			if (i * 3 + y * 7) % 5 == 0 and not park:      # a block cut in two by an alley
				shape(m, PackedVector2Array([o, o + Vector2(e.x * 0.42, 0), o + Vector2(e.x * 0.42, e.y), o + Vector2(0, e.y)]), 1, col)
				o.x += e.x * 0.56
				e.x *= 0.44
			shape(m, PackedVector2Array([o, o + Vector2(e.x, 0), o + e, o + Vector2(0, e.y)]), 1, col)
	path(m, [Vector2(-lim.x, -lim.y * 0.42), Vector2(-lim.x * 0.5, -lim.y * 0.56), Vector2(-lim.x * 0.05, -lim.y * 0.3),
		Vector2(lim.x * 0.42, -lim.y * 0.44), Vector2(lim.x - 0.03, -lim.y * 0.12)], 0.07, 2, Color(0.42, 0.62, 0.74))
	for bx in [-0.62, 0.18]:     # two bridges
		bar(m, Vector2(lim.x * bx, -lim.y * 0.72), Vector2(lim.x * bx, -lim.y * 0.2), 0.022, 3, street)
	var red := Color(0.8, 0.16, 0.13)
	var way := [Vector2(-0.75, 0.0), Vector2(-0.25, 0.0), Vector2(-0.25, 0.67), Vector2(0.25, 0.67), Vector2(0.25, 0.335), Vector2(0.62, 0.335)]
	for i in way.size() - 1:     # the route, dashed
		var a: Vector2 = way[i] * lim
		var b: Vector2 = way[i + 1] * lim
		var n := maxi(1, int(a.distance_to(b) / 0.045))
		for k in n:
			bar(m, a.lerp(b, (k + 0.15) / n), a.lerp(b, (k + 0.75) / n), 0.012, 4, red)
	var goal: Vector2 = way[-1] * lim
	for s in [-1.0, 1.0]:        # X marks the vault
		bar(m, goal + Vector2(-0.035 * s, -0.035), goal + Vector2(0.035 * s, 0.035), 0.014, 5, red)
	for p in [way[0], Vector2(0.6, -0.72), Vector2(-0.5, 0.8)]:
		var q: Vector2 = p * lim
		m.sphere("gloss", 0.016, Vector3(q.x, q.y, 0.05), 10, 6, red)


## The workshop's tools on their board, each with a painted outline to go back to.
## Local space: x along the board, y up, z out; the board's face is at z = 0.03.
static func tools(m: PropMesh) -> void:
	var steel := Color(0.7, 0.72, 0.75)
	var handle := Color(0.8, 0.25, 0.15)
	var wood := Color(0.72, 0.52, 0.3)
	# a hand saw
	m.extrude("metal", PackedVector2Array([Vector2(-0.2, 0.05), Vector2(0.24, 0.02), Vector2(0.24, -0.03), Vector2(-0.2, -0.09)]), 0.008, Vector3(-0.42, 1.8, 0.05), Vector3.ZERO, steel)
	m.box("paint", Vector3(0.1, 0.17, 0.03), Vector3(-0.67, 1.78, 0.05), 0.012, Vector3(0, 0, 0.2), handle)
	# a claw hammer
	m.box("wood", Vector3(0.028, 0.32, 0.024), Vector3(-0.02, 1.7, 0.055), 0.008, Vector3.ZERO, wood)
	m.box("metal", Vector3(0.12, 0.05, 0.045), Vector3(0.0, 1.87, 0.055), 0.008, Vector3.ZERO, steel.darkened(0.25))
	m.extrude("metal", PackedVector2Array([Vector2(0, 0.024), Vector2(-0.09, -0.03), Vector2(-0.08, -0.042), Vector2(0, -0.018)]), 0.035, Vector3(-0.055, 1.87, 0.055), Vector3.ZERO, steel.darkened(0.25))
	# spanners, big to small: a ring at the foot, an open jaw on top
	for k in 4:
		var s := 1.0 - k * 0.15
		var x := 0.2 + k * 0.13
		m.box("metal", Vector3(0.026, 0.22, 0.012) * s, Vector3(x, 1.75, 0.045), 0.003, Vector3.ZERO, steel)
		m.torus("metal", 0.024 * s, 0.009 * s, Vector3(x, 1.75 - 0.13 * s, 0.045), 14, 6, Vector3(PI / 2.0, 0, 0), steel)
		m.extrude("metal", PackedVector2Array([Vector2(-0.034, 0.05), Vector2(-0.04, 0.0), Vector2(-0.018, -0.03), Vector2(0.018, -0.03),
			Vector2(0.04, 0.0), Vector2(0.034, 0.05), Vector2(0.014, 0.05), Vector2(0.014, 0.012), Vector2(-0.014, 0.012), Vector2(-0.014, 0.05)]) * Transform2D.IDENTITY.scaled(Vector2(s, s)),
			0.012, Vector3(x, 1.75 + 0.13 * s, 0.045), Vector3.ZERO, steel)
	# screwdrivers with bright grips
	for k in 4:
		var x := -0.66 + k * 0.1
		m.cyl("gloss", 0.015, 0.09, Vector3(x, 1.52, 0.05), 10, Vector3.ZERO, 0.012, [handle, Color(0.95, 0.72, 0.2), Color(0.25, 0.5, 0.8), Color(0.3, 0.62, 0.4)][k])
		m.tube("metal", Vector3(x, 1.475, 0.05), Vector3(x, 1.35 + k * 0.012, 0.05), 0.005, 6, steel)
	# a coil of rope, for the vents
	for k in 3:
		m.torus("matte", 0.105 - k * 0.004, 0.012, Vector3(0.03 + k * 0.006, 1.36, 0.045 + k * 0.016), 24, 6, Vector3(PI / 2.0, 0, 0), Color(0.78, 0.66, 0.44))
	# pliers
	for s in [-1.0, 1.0]:
		m.pipe("gloss", [Vector3(0.42 + s * 0.012, 1.42, 0.05), Vector3(0.42 + s * 0.045, 1.36, 0.05), Vector3(0.42 + s * 0.035, 1.26, 0.05)], 0.011, 8, handle)
		m.box("metal", Vector3(0.02, 0.08, 0.02), Vector3(0.42 + s * 0.011, 1.46, 0.05), 0.006, Vector3(0, 0, s * 0.1), steel)
	# a roll of tape on its peg
	m.torus("matte", 0.05, 0.02, Vector3(0.64, 1.38, 0.05), 20, 8, Vector3(PI / 2.0, 0, 0), Color(0.85, 0.85, 0.82))
