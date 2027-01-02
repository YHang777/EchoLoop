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


## The loaf raccoon's half width at height y (-0.84 r .. 0.84 r): flat-topped, fuller below.
static func _half(y: float, r: float) -> float:
	var k := clampf(y / (r * 0.84), -1.0, 1.0)
	return r * pow(1.0 - absf(k) * absf(k) * absf(k), 0.5) * (1.0 - 0.09 * k)


## A slice of him between two heights.
static func _band(m: PropMesh, at: Vector2, r: float, y0: float, y1: float, layer: int, col: Color, grow := 0.0) -> void:
	var pts := PackedVector2Array()
	var n := maxi(3, int((y1 - y0) / r * 16.0))
	for i in n + 1:
		var y := lerpf(y0, y1, float(i) / n)
		pts.append(at + Vector2(_half(y, r) + grow, y))
	for i in n + 1:
		var y := lerpf(y1, y0, float(i) / n)
		pts.append(at + Vector2(-_half(y, r) - grow, y))
	shape(m, pts, layer, col)


## A crew portrait, the loaf raccoon: `r` his half width, `fade` 0..1 blends him into `paper` (a
## shadow of a moment ago).
static func crew(m: PropMesh, at: Vector2, r: float, col: Color, layer: int, paper := Color.WHITE, fade := 0.0) -> void:
	var c := func(k: Color) -> Color: return k.lerp(paper, fade)
	var fur: Color = c.call(Loaf.FUR.lightened(0.08))
	var dark: Color = c.call(Loaf.DARK)
	var cream: Color = c.call(CREAM.lightened(0.4))
	for s in [-1.0, 1.0]:       # feet, ears
		disc(m, at + Vector2(s * r * 0.34, -r * 0.84), Vector2(r * 0.25, r * 0.1), layer, dark)
		shape(m, PackedVector2Array([at + Vector2(s * r * 0.42, r * 0.5), at + Vector2(s * r * 0.48, r * 1.0), at + Vector2(s * r * 0.64, r * 1.06), at + Vector2(s * r * 0.86, r * 0.36)]), layer, fur)
		disc(m, at + Vector2(s * r * 0.6, r * 0.84), Vector2(r * 0.07, r * 0.12), layer + 1, dark, 12)
	_band(m, at, r, -r * 0.839, r * 0.839, layer + 1, fur)
	_band(m, at, r, -r * 0.839, -r * 0.12, layer + 2, cream)
	for k in 3:
		var y := -r * (0.72 - k * 0.24)
		_band(m, at, r, y, y + r * 0.12, layer + 3, c.call(col))
	for s in [-1.0, 1.0]:       # the face: cream round a dark mask, tiny eyes far apart
		disc(m, at + Vector2(s * r * 0.42, r * 0.24), Vector2(r * 0.48, r * 0.31), layer + 4, cream, 24)
		disc(m, at + Vector2(s * r * 0.43, r * 0.22), Vector2(r * 0.43, r * 0.235), layer + 5, dark, 24)
	disc(m, at + Vector2(0, -r * 0.02), Vector2(r * 0.29, r * 0.15), layer + 6, cream, 20)
	for s in [-1.0, 1.0]:
		disc(m, at + Vector2(s * r * 0.46, r * 0.25), Vector2.ONE * r * 0.155, layer + 6, c.call(Color.WHITE), 18)
		disc(m, at + Vector2(s * r * 0.46 + r * 0.02, r * (0.22 if s < 0.0 else 0.29)), Vector2.ONE * r * 0.075, layer + 7, c.call(INK), 14)
	disc(m, at + Vector2(0, r * 0.09), Vector2(r * 0.1, r * 0.07), layer + 7, c.call(INK), 14)
	bar(m, at + Vector2(-r * 0.06, -r * 0.06), at + Vector2(r * 0.06, -r * 0.06), r * 0.03, layer + 7, c.call(INK))
	# the beanie, a size too small: dome, cuff, bobble
	var dome := PackedVector2Array()
	for i in 15:
		dome.append(at + Vector2(0, r * 0.78) + Vector2.from_angle(PI * i / 14.0) * Vector2(r * 0.4, r * 0.34))
	shape(m, dome, layer + 2, c.call(col.darkened(0.12)))
	bar(m, at + Vector2(-r * 0.43, r * 0.77), at + Vector2(r * 0.43, r * 0.77), r * 0.14, layer + 3, c.call(CREAM))
	disc(m, at + Vector2(0, r * 1.16), Vector2.ONE * r * 0.1, layer + 3, c.call(CREAM), 14)


# ---------------------------------------------------------------- the pictures (sz = the paper)

## The crew's own gig poster: one of them in the sun's rays.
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
	crew(m, c + Vector2(0, -sz.x * 0.03), sz.x * 0.27, Gfx.PLAYER["A"], 2)
	shape(m, PackedVector2Array([Vector2(-lim.x, -lim.y), Vector2(lim.x, -lim.y), Vector2(lim.x, -sz.y * 0.27), Vector2(-lim.x, -sz.y * 0.27)]), 2, INK)


## A night print: one of them out for a stroll, where he was a moment ago fading behind.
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
		crew(m, Vector2(-sz.x * 0.3 + k * sz.x * 0.22, -sz.y * 0.09), sz.y * 0.19, Gfx.PLAYER["A"], 3 + k * 9, Color(0.24, 0.42, 0.66), [0.8, 0.5, 0.0][k])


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


# ---------------------------------------------------------------- the heists' paintings
# The raccoon world's own old masters, drawn after long out-of-copyright classics. Canvas space again;
# everything is cut at the canvas (`lim` = half its size). Townsfolk, never the masked crew.

const MASTERS := 8


## A shape cut at the canvas's edge.
static func cut(m: PropMesh, pts: PackedVector2Array, layer: int, col: Color, lim: Vector2) -> void:
	for part in Geometry2D.intersect_polygons(pts, PackedVector2Array([-lim, Vector2(lim.x, -lim.y), lim, Vector2(-lim.x, lim.y)])):
		shape(m, part, layer, col)


static func _oval(c: Vector2, r: Vector2, n := 24, turn := 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		pts.append(c + (Vector2.from_angle(TAU * i / n) * r).rotated(turn))
	return pts


## The canvas filled from `lo` to `hi` of its height (0 = bottom, 1 = top).
static func _fill(m: PropMesh, lim: Vector2, lo: float, hi: float, layer: int, col: Color) -> void:
	var a := lerpf(-lim.y, lim.y, lo)
	var b := lerpf(-lim.y, lim.y, hi)
	shape(m, PackedVector2Array([Vector2(-lim.x, a), Vector2(lim.x, a), Vector2(lim.x, b), Vector2(-lim.x, b)]), layer, col)


## Hills or waves: a ground line through `ys` (-1 .. 1 of the half height), filled down to the bottom.
static func _ridge(m: PropMesh, lim: Vector2, ys: Array, layer: int, col: Color) -> void:
	var pts := PackedVector2Array([Vector2(lim.x, -lim.y), -lim])
	var n := (ys.size() - 1) * 5
	for i in n + 1:
		var u := float(i) / 5.0
		var k := mini(int(u), ys.size() - 2)
		pts.append(Vector2(lerpf(-lim.x, lim.x, float(i) / n), lerpf(ys[k], ys[k + 1], smoothstep(0.0, 1.0, u - k)) * lim.y))
	cut(m, pts, layer, col, lim)


## A sitter: a raccoon of the town (no mask band: the markings are their own), eyes glancing
## aside by `look`, and a mouth ("smile", "o" or "line"). `skin`: the painter's light on the fur.
static func _sitter(m: PropMesh, at: Vector2, r: float, skin: Color, layer: int, lim: Vector2, look := 0.3, mouth := "smile") -> void:
	var fur := skin.lerp(Loaf.FUR, 0.62)
	var w := r * 1.12
	for s in [-1.0, 1.0]:
		cut(m, PackedVector2Array([at + Vector2(s * w * 0.42, r * 0.5), at + Vector2(s * w * 0.56, r * 1.14), at + Vector2(s * w * 0.72, r * 1.16), at + Vector2(s * w * 0.9, r * 0.36)]), layer, fur.darkened(0.12), lim)
		cut(m, _oval(at + Vector2(s * w * 0.66, r * 0.88), Vector2(r * 0.07, r * 0.14), 12), layer + 1, INK, lim)
	cut(m, _oval(at, Vector2(w, r * 0.98), 32), layer, fur.darkened(0.2), lim)
	cut(m, _oval(at + Vector2(-r * 0.06, r * 0.04), Vector2(w * 0.92, r * 0.9), 32), layer + 1, fur, lim)
	var dark := Color(0.17, 0.14, 0.17)
	for s in [-1.0, 1.0]:
		cut(m, _oval(at + Vector2(s * w * 0.42, r * 0.2), Vector2(w * 0.44, r * 0.34), 24), layer + 2, skin.lightened(0.15), lim)
		cut(m, _oval(at + Vector2(s * w * 0.43, r * 0.18), Vector2(w * 0.39, r * 0.25), 24), layer + 3, dark, lim)
	cut(m, _oval(at + Vector2(0, -r * 0.16), Vector2(w * 0.32, r * 0.22), 22), layer + 4, skin.lightened(0.2), lim)
	for s in [-1.0, 1.0]:
		var e := at + Vector2(s * w * 0.42, r * 0.2)
		disc(m, e, Vector2.ONE * r * 0.16, layer + 4, Color(0.98, 0.96, 0.92), 16)
		disc(m, e + Vector2(look * r * 0.16, -r * 0.01), Vector2.ONE * r * 0.085, layer + 5, INK, 12)
		disc(m, e + Vector2(look * r * 0.16 + r * 0.03, r * 0.035), Vector2.ONE * r * 0.025, layer + 6, Color.WHITE, 6)
	disc(m, at + Vector2(0, -r * 0.02), Vector2(r * 0.12, r * 0.08), layer + 5, INK, 12)
	var c := at + Vector2(0, -r * 0.2)
	match mouth:
		"o":
			disc(m, c - Vector2(0, r * 0.14), Vector2(r * 0.13, r * 0.2), layer + 5, INK, 14)
		"line":
			bar(m, c + Vector2(-r * 0.11, 0), c + Vector2(r * 0.11, 0), r * 0.04, layer + 5, INK)
		_:
			var arc: Array = []
			for i in 7:
				var u := i / 3.0 - 1.0
				arc.append(c + Vector2(u * r * 0.17, r * 0.07 * (u * u - 0.5)))
			path(m, arc, r * 0.04, layer + 5, INK)


## Painting number `v` on a canvas `sz` (m) centred on the origin.
static func master(m: PropMesh, v: int, sz: Vector2) -> void:
	var lim := sz * 0.5
	var h := lim.y
	match posmod(v, MASTERS):
		0:      # a starry night over a round-roofed village
			_fill(m, lim, 0.0, 1.0, 0, Color(0.13, 0.22, 0.45))
			for k in 3:       # the wind, curling
				var c := Vector2(lim.x * [-0.3, 0.12, 0.62][k], h * [0.42, 0.16, 0.05][k])
				for q in 3:
					var arc: Array = []
					for i in 12:
						var a := 0.5 + q * 2.1 + i * 0.36
						arc.append(c + Vector2.from_angle(a) * h * (0.07 + 0.024 * i) * Vector2(1.45, 0.8))
					path(m, arc.filter(func(p): return absf(p.x) < lim.x * 0.96 and absf(p.y) < h * 0.95), h * 0.035, 1 + q, [Color(0.35, 0.55, 0.78), Color(0.62, 0.76, 0.82), Color(0.24, 0.4, 0.66)][q])
			for k in 6:
				var s := Vector2(lim.x * [-0.86, -0.6, -0.1, 0.24, 0.5, 0.04][k], h * [0.55, 0.8, 0.8, 0.62, 0.78, 0.5][k])
				disc(m, s, Vector2.ONE * h * 0.085, 4, Color(0.72, 0.74, 0.5), 14)
				disc(m, s, Vector2.ONE * h * 0.045, 5, Color(1.0, 0.92, 0.6), 12)
			disc(m, Vector2(lim.x * 0.8, h * 0.68), Vector2.ONE * h * 0.17, 4, Color(0.95, 0.8, 0.4), 22)
			_ridge(m, lim, [-0.3, -0.42, -0.2, -0.36, -0.1], 5, Color(0.12, 0.2, 0.34))
			_ridge(m, lim, [-0.7, -0.62, -0.72, -0.64, -0.7], 6, Color(0.1, 0.24, 0.24))
			for k in 6:
				var b := Vector2(lim.x * (-0.42 + k * 0.23), -h * (0.72 + 0.05 * (k % 2)))
				disc(m, b, Vector2(h * 0.09, h * 0.12), 7, Color(0.28, 0.34, 0.42), 14)
				disc(m, b + Vector2(0, -h * 0.02), Vector2(h * 0.025, h * 0.035), 8, Color(1.0, 0.8, 0.4), 8)
			cut(m, PackedVector2Array([Vector2(-lim.x * 0.9, -h), Vector2(-lim.x * 0.6, -h), Vector2(-lim.x * 0.66, -h * 0.2), Vector2(-lim.x * 0.74, h * 0.5), Vector2(-lim.x * 0.82, -h * 0.2)]), 9, Color(0.07, 0.14, 0.13), lim)
		1:      # the lady with the sly smile
			_fill(m, lim, 0.0, 1.0, 0, Color(0.55, 0.6, 0.47))
			_ridge(m, lim, [0.1, 0.32, 0.12, 0.2, 0.42], 1, Color(0.42, 0.5, 0.42))
			_ridge(m, lim, [-0.22, 0.0, -0.2, -0.05, -0.28], 2, Color(0.4, 0.36, 0.22))
			path(m, [Vector2(-lim.x * 0.95, -h * 0.5), Vector2(-lim.x * 0.72, -h * 0.34), Vector2(-lim.x * 0.8, -h * 0.18), Vector2(-lim.x * 0.6, -h * 0.08)], h * 0.05, 3, Color(0.66, 0.58, 0.4))
			cut(m, _oval(Vector2(0, h * 0.06), Vector2(h * 0.56, h * 0.76), 32), 4, Color(0.2, 0.12, 0.08), lim)
			cut(m, _oval(Vector2(0, -h * 1.02), Vector2(h * 0.86, h * 0.72), 32), 5, Color(0.2, 0.22, 0.16), lim)
			_sitter(m, Vector2(0, -h * 0.02), h * 0.46, Color(0.95, 0.82, 0.6), 6, lim, 0.5)
			for s in [-1.0, 1.0]:      # the parting of her hair, and folded mitts
				cut(m, PackedVector2Array([Vector2(0, h * 0.57), Vector2(s * h * 0.3, h * 0.44), Vector2(s * h * 0.47, h * 0.06), Vector2(s * h * 0.5, h * 0.4), Vector2(s * h * 0.25, h * 0.66)]), 8, Color(0.2, 0.12, 0.08), lim)
				cut(m, _oval(Vector2(s * h * 0.14, -h * 0.8), Vector2(h * 0.2, h * 0.11), 18, s * 0.2), 8, Color(0.9, 0.76, 0.54), lim)
		2:      # still life: breakfast at the vault: fruit, an egg cup and one stray diamond
			_fill(m, lim, 0.0, 1.0, 0, Color(0.22, 0.17, 0.14))
			_fill(m, lim, 0.0, 0.34, 1, Color(0.62, 0.42, 0.24))
			cut(m, PackedVector2Array([Vector2(-lim.x * 0.6, -h * 0.32), Vector2(lim.x * 0.5, -h * 0.32), Vector2(lim.x * 0.66, -h * 0.86), Vector2(lim.x * 0.2, -h * 0.74), Vector2(-lim.x * 0.3, -h), Vector2(-lim.x * 0.72, -h * 0.8)]), 2, Color(0.9, 0.87, 0.78), lim)
			for f in [[-0.5, 0.0, 0.2, Color(0.85, 0.42, 0.16)], [-0.2, 0.02, 0.21, Color(0.72, 0.2, 0.15)], [-0.36, 0.26, 0.19, Color(0.9, 0.66, 0.2)]]:
				var c := Vector2(lim.x * f[0], h * f[1])
				disc(m, c, Vector2.ONE * h * f[2], 3, (f[3] as Color).darkened(0.25), 20)
				disc(m, c + Vector2(-h * 0.03, h * 0.03), Vector2.ONE * h * f[2] * 0.8, 4, f[3], 20)
			var bowl := PackedVector2Array()
			for i in 13:
				bowl.append(Vector2(-lim.x * 0.36, -h * 0.06) + Vector2.from_angle(PI + PI * i / 12.0) * Vector2(h * 0.56, h * 0.42))
			shape(m, bowl, 5, Color(0.3, 0.45, 0.6))
			cut(m, PackedVector2Array([Vector2(lim.x * 0.34, -h * 0.5), Vector2(lim.x * 0.58, -h * 0.5), Vector2(lim.x * 0.5, -h * 0.3), Vector2(lim.x * 0.62, -h * 0.06), Vector2(lim.x * 0.3, -h * 0.06), Vector2(lim.x * 0.42, -h * 0.3)]), 4, Color(0.8, 0.64, 0.32), lim)
			disc(m, Vector2(lim.x * 0.46, h * 0.18), Vector2(h * 0.23, h * 0.3), 3, Color(0.95, 0.88, 0.74), 24)
			var g := Vector2(lim.x * 0.1, -h * 0.62)
			shape(m, PackedVector2Array([g + Vector2(-h * 0.13, h * 0.04), g + Vector2(-h * 0.07, h * 0.11), g + Vector2(h * 0.07, h * 0.11), g + Vector2(h * 0.13, h * 0.04), g + Vector2(0, -h * 0.12)]), 5, Color(0.55, 0.82, 0.9))
			shape(m, PackedVector2Array([g + Vector2(-h * 0.05, h * 0.04), g + Vector2(h * 0.05, h * 0.04), g + Vector2(0, -h * 0.12)]), 6, Color(0.85, 0.96, 1.0))
		3:      # the great wave, and a small boat of raccoons under it
			_fill(m, lim, 0.0, 1.0, 0, Color(0.9, 0.84, 0.68))
			cut(m, PackedVector2Array([Vector2(lim.x * 0.05, -h * 0.4), Vector2(lim.x * 0.36, h * 0.12), Vector2(lim.x * 0.7, -h * 0.4)]), 1, Color(0.4, 0.5, 0.6), lim)
			cut(m, PackedVector2Array([Vector2(lim.x * 0.258, -h * 0.05), Vector2(lim.x * 0.36, h * 0.12), Vector2(lim.x * 0.47, -h * 0.05), Vector2(lim.x * 0.36, h * 0.0)]), 2, Color(0.96, 0.95, 0.9), lim)
			_ridge(m, lim, [-0.2, -0.45, -0.3, -0.5, -0.25], 3, Color(0.35, 0.52, 0.64))
			for k in 3:
				var who := Vector2(lim.x * (0.22 + k * 0.13), -h * 0.36)
				for side in [-1.0, 1.0]:
					disc(m, who + Vector2(side * h * 0.05, h * 0.08), Vector2(h * 0.02, h * 0.035), 3, Loaf.FUR.darkened(0.2), 8)
				disc(m, who, Vector2(h * 0.085, h * 0.085), 4, Loaf.FUR.lightened(0.1), 14)
				disc(m, who + Vector2(0, h * 0.02), Vector2(h * 0.075, h * 0.028), 5, INK, 12)
			cut(m, PackedVector2Array([Vector2(lim.x * 0.06, -h * 0.4), Vector2(lim.x * 0.62, -h * 0.4), Vector2(lim.x * 0.52, -h * 0.58), Vector2(lim.x * 0.16, -h * 0.58)]), 5, Color(0.66, 0.46, 0.26), lim)
			var crest := PackedVector2Array([Vector2(-lim.x, -h), Vector2(-lim.x, h * 0.1)])
			for p in [Vector2(-0.75, 0.55), Vector2(-0.45, 0.76), Vector2(-0.12, 0.7), Vector2(0.06, 0.44), Vector2(-0.12, 0.46), Vector2(-0.3, 0.3), Vector2(-0.36, 0.0), Vector2(-0.2, -0.4), Vector2(0.1, -0.68), Vector2(0.5, -0.76), Vector2(1.0, -0.6), Vector2(1.0, -1.0)]:
				crest.append(p * lim)
			cut(m, crest, 6, Color(0.14, 0.27, 0.45), lim)
			path(m, [Vector2(-lim.x * 0.92, h * 0.0), Vector2(-lim.x * 0.7, h * 0.36), Vector2(-lim.x * 0.42, h * 0.52)], h * 0.05, 7, Color(0.45, 0.63, 0.75))
			path(m, [Vector2(-lim.x * 0.82, -h * 0.4), Vector2(-lim.x * 0.62, h * 0.02), Vector2(-lim.x * 0.46, h * 0.16)], h * 0.05, 7, Color(0.45, 0.63, 0.75))
			for p in [Vector2(-0.75, 0.55), Vector2(-0.6, 0.68), Vector2(-0.45, 0.76), Vector2(-0.28, 0.75), Vector2(-0.12, 0.7), Vector2(0.0, 0.58), Vector2(0.06, 0.42), Vector2(-0.04, 0.4)]:
				disc(m, p * lim, Vector2.ONE * h * 0.09, 8, Color(0.96, 0.95, 0.9), 12)
		4:      # the raccoon with the pearl earring
			_fill(m, lim, 0.0, 1.0, 0, Color(0.09, 0.09, 0.1))
			cut(m, _oval(Vector2(-h * 0.06, -h * 1.05), Vector2(h * 0.84, h * 0.62), 28), 1, Color(0.6, 0.42, 0.18), lim)
			cut(m, PackedVector2Array([Vector2(h * 0.24, h * 0.7), Vector2(h * 0.66, h * 0.5), Vector2(h * 0.74, -h * 0.5), Vector2(h * 0.46, -h * 0.4)]), 2, Color(0.86, 0.68, 0.3), lim)
			_sitter(m, Vector2(0, -h * 0.06), h * 0.52, Color(0.96, 0.84, 0.68), 3, lim, -0.45, "line")
			var wrap := PackedVector2Array()
			for i in 15:
				wrap.append(Vector2(0, h * 0.36) + Vector2.from_angle(PI * i / 14.0) * Vector2(h * 0.55, h * 0.42))
			cut(m, wrap, 6, Color(0.27, 0.45, 0.72), lim)
			cut(m, _oval(Vector2(0, h * 0.36), Vector2(h * 0.56, h * 0.09), 24, -0.05), 7, Color(0.4, 0.6, 0.84), lim)
			disc(m, Vector2(h * 0.47, -h * 0.26), Vector2.ONE * h * 0.095, 8, Color(0.78, 0.8, 0.82), 18)
			disc(m, Vector2(h * 0.45, -h * 0.235), Vector2.ONE * h * 0.05, 9, Color.WHITE, 12)
		5:      # the general, very pleased with his hat
			_fill(m, lim, 0.0, 1.0, 0, Color(0.42, 0.36, 0.26))
			_ridge(m, lim, [0.3, 0.05, 0.35, 0.0, 0.2], 1, Color(0.34, 0.31, 0.25))
			_sitter(m, Vector2(0, -h * 0.16), h * 0.52, Color(0.93, 0.8, 0.62), 2, lim, 0.0, "line")
			cut(m, _oval(Vector2(0, -h * 0.98), Vector2(h * 0.72, h * 0.56), 28), 5, Color(0.16, 0.2, 0.36), lim)
			cut(m, PackedVector2Array([Vector2(-h * 0.13, -h * 0.44), Vector2(h * 0.13, -h * 0.44), Vector2(h * 0.09, -h), Vector2(-h * 0.09, -h)]), 6, Color(0.92, 0.9, 0.82), lim)
			for s in [-1.0, 1.0]:
				cut(m, _oval(Vector2(s * h * 0.6, -h * 0.66), Vector2(h * 0.19, h * 0.08), 16, -s * 0.35), 7, Color(0.86, 0.68, 0.3), lim)
				for k in 2:
					disc(m, Vector2(s * h * 0.2, -h * (0.62 + k * 0.18)), Vector2.ONE * h * 0.035, 7, Color(0.9, 0.74, 0.36), 10)
			var hat := PackedVector2Array([Vector2(-h * 0.84, h * 0.3), Vector2(h * 0.84, h * 0.3), Vector2(h * 0.7, h * 0.42), Vector2(h * 0.4, h * 0.72), Vector2(0, h * 0.84), Vector2(-h * 0.4, h * 0.72), Vector2(-h * 0.7, h * 0.42)])
			cut(m, hat, 7, Color(0.1, 0.1, 0.13), lim)
			path(m, [Vector2(-h * 0.7, h * 0.34), Vector2(h * 0.7, h * 0.34)], h * 0.05, 8, Color(0.86, 0.68, 0.3))
			disc(m, Vector2(h * 0.24, h * 0.56), Vector2.ONE * h * 0.09, 8, Color(0.3, 0.45, 0.72), 14)
			disc(m, Vector2(h * 0.24, h * 0.56), Vector2.ONE * h * 0.045, 9, Color(0.95, 0.93, 0.86), 12)
		6:      # the scream (someone found the vault empty)
			for k in 5:
				_ridge(m, lim, [1.0 - k * 0.24, 0.92 - k * 0.24, 1.0 - k * 0.22, 0.9 - k * 0.24, 1.0 - k * 0.25] if k > 0 else [1.0, 1.0, 1.0], k, [Color(0.8, 0.42, 0.2), Color(0.9, 0.58, 0.26), Color(0.82, 0.46, 0.24), Color(0.92, 0.7, 0.4), Color(0.3, 0.4, 0.5)][k])
			_ridge(m, lim, [-0.25, -0.05, -0.3, -0.1, 0.25], 5, Color(0.18, 0.26, 0.36))
			cut(m, PackedVector2Array([Vector2(-lim.x, -h * 0.1), Vector2(-lim.x, -h), Vector2(lim.x * 0.7, -h)]), 6, Color(0.5, 0.34, 0.22), lim)
			for k in 2:
				bar(m, Vector2(-lim.x * 0.99, h * (0.14 - k * 0.2)), Vector2(lim.x * (0.6 - k * 0.1), -h * 0.95), h * 0.045, 7, Color(0.36, 0.23, 0.15))
			cut(m, _oval(Vector2(lim.x * 0.12, -h * 0.98), Vector2(h * 0.42, h * 0.5), 24), 8, Color(0.14, 0.15, 0.2), lim)
			_sitter(m, Vector2(lim.x * 0.12, -h * 0.12), h * 0.42, Color(0.93, 0.84, 0.62), 9, lim, 0.0, "o")
			for s in [-1.0, 1.0]:
				disc(m, Vector2(lim.x * 0.12 + s * h * 0.36, -h * 0.26), Vector2(h * 0.1, h * 0.15), 12, Color(0.86, 0.74, 0.52), 16)
		_:      # the modern one: a grid (it is probably upside down)
			_fill(m, lim, 0.0, 1.0, 0, Color(0.94, 0.92, 0.86))
			for b in [[-1.0, 0.2, -0.35, 1.0, Color(0.75, 0.2, 0.15)], [0.45, -1.0, 1.0, -0.45, Color(0.2, 0.33, 0.62)], [-1.0, -1.0, -0.6, -0.5, Color(0.9, 0.72, 0.25)], [0.45, 0.55, 1.0, 1.0, Color(0.9, 0.72, 0.25)]]:
				shape(m, PackedVector2Array([Vector2(b[0], b[1]) * lim, Vector2(b[2], b[1]) * lim, Vector2(b[2], b[3]) * lim, Vector2(b[0], b[3]) * lim]), 1, b[4])
			for x in [-0.35, 0.45]:
				bar(m, Vector2(x * lim.x, -h), Vector2(x * lim.x, h), h * 0.06, 2, INK)
			for y in [0.2, -0.45]:
				bar(m, Vector2(-lim.x, y * h), Vector2(lim.x, y * h), h * 0.06, 3, INK)
			bar(m, Vector2(-0.62 * lim.x, -h), Vector2(-0.62 * lim.x, -0.45 * h), h * 0.05, 2, INK)
			bar(m, Vector2(0.45 * lim.x, 0.56 * h), Vector2(lim.x, 0.56 * h), h * 0.05, 2, INK)
			var mid := Vector2(0.05 * lim.x, -0.13 * h)      # (one of the squares has ears)
			for s in [-1.0, 1.0]:
				shape(m, PackedVector2Array([mid + Vector2(s * h * 0.06, h * 0.08), mid + Vector2(s * h * 0.17, h * 0.24), mid + Vector2(s * h * 0.19, h * 0.04)]), 2, INK)
			disc(m, mid, Vector2(h * 0.2, h * 0.14), 3, INK, 20)
			for s in [-1.0, 1.0]:
				disc(m, mid + Vector2(s * h * 0.09, h * 0.02), Vector2.ONE * h * 0.045, 4, Color.WHITE, 12)
