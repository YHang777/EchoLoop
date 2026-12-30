class_name FloorArt
extends RefCounted
## Flat centrepieces for the big floors (docs/ART_BIBLE.md "Round 11"): a brass medallion in the
## bank, painted bay markings in the docks, a parquet star in the museum, card suits in the
## casino. Render only and paper-thin (TOP): nothing here can be mistaken for cover, a plate or a
## wall. Vertex-coloured PropMesh slots: no new shaders.

const BASE := 0.009         # m: the carpet's top is at 0.005
const STEP := 0.004         # m between the layers of one piece
const TOP := BASE + STEP * 3.0
const MAX := 4              # pieces per map


## Where the pieces go: [position (m), radius (m), variant]. One per open area: its middle, clear of
## walls and of everything in `keep` (plates, consoles, doors, spawns...) by a cell or more.
static func places(level, keep: Dictionary) -> Array:
	var clear := {}
	for y in level.h:
		for x in level.w:
			var c := Vector2i(x, y)
			var r := 0
			while r < 4 and _ring_free(level, keep, c, r):
				r += 1
			clear[c] = r - 1      # cells all round that are free (-1: not even this one)
	var seen := {}
	var out: Array = []
	for want in [3, 2, 1]:
		for y in level.h:
			for x in level.w:
				var c0 := Vector2i(x, y)
				if seen.has(c0) or int(clear[c0]) != want:
					continue
				var area: Array = [c0]
				seen[c0] = true
				var i := 0
				var sum := Vector2.ZERO
				while i < area.size():
					var c: Vector2i = area[i]
					i += 1
					sum += Vector2(c)
					for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						if not seen.has(c + d) and int(clear.get(c + d, -1)) == want:
							seen[c + d] = true
							area.append(c + d)
				var mid := sum / area.size()
				if int(clear.get(Vector2i(mid.round()), -1)) < want:
					mid = Vector2(c0)      # (an L-shaped room's middle is a corner)
				var p := Vector3((mid.x + 0.5) * 2.0, 0.0, (mid.y + 0.5) * 2.0)
				var rad: float = [0.0, 1.5, 2.3, 3.0][want]
				var free := true
				for o in out:
					if (o[0] as Vector3).distance_to(p) < rad + float(o[1]) + 3.0:
						free = false
				if free:
					out.append([p, rad, out.size()])
				if out.size() >= MAX:
					return out
	return out


## The floor cells the job's devices use (belts, scales, mirrors, beams...): kept clear.
static func device_cells(level) -> Dictionary:
	var out := {}
	var dev = level.dev
	if dev != null:
		for cells: Dictionary in [dev.belts, dev.scale_at]:
			for c in cells:
				out[c] = true
		for list: Array in [dev.emitters, dev.mirrors, dev.receivers, dev.twins, dev.readers, dev.tapes, dev.fuses, dev.fusemaps,
				dev.relays, dev.radios, dev.rings, dev.sights]:
			for e in list:
				out[e["cell"]] = true
		for b in dev.beams:
			for c in b.get("cells", []):
				out[c] = true
	for t in level.talks + level.crates:
		out[t["cell"]] = true
	return out


static func _ring_free(level, keep: Dictionary, c: Vector2i, r: int) -> bool:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if maxi(absi(dx), absi(dy)) == r:
				var n := c + Vector2i(dx, dy)
				if level.tile_at(n) != Level.FLOOR or keep.has(n):
					return false
	return true


## The piece for a theme, 1 m in radius (cached by PropLib).
static func piece(th: String, v: int) -> Dictionary:
	match th:
		"docks": return PropLib._make("floor_docks%d" % (v % 3), func(m, _d): _docks(m, v % 3))
		"museum": return PropLib._make("floor_museum", func(m, _d): _museum(m))
		"casino": return PropLib._make("floor_casino%d" % (v % 4), func(m, _d): _casino(m, v % 4))
	return PropLib._make("floor_bank", func(m, _d): _bank(m))


# ---------------------------------------------------------------- shapes (y = the layer)

static func _y(layer: int) -> float:
	return BASE + STEP * layer


## A flat polygon that every point of can be seen from `mid`.
static func _fan(m: PropMesh, slot: String, pts: Array, layer: int, mid := Vector2.ZERO) -> void:
	var y := _y(layer)
	var area := 0.0
	for i in pts.size():
		area += (pts[i] as Vector2).cross(pts[(i + 1) % pts.size()])
	for i in pts.size():
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % pts.size()]
		if area > 0.0:
			var s := a
			a = b
			b = s
		m.tri(slot, Vector3(mid.x, y, mid.y), Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3.UP, Vector3.UP, Vector3.UP)


static func _circle(r: float, n := 48, c := Vector2.ZERO) -> Array:
	var out: Array = []
	for i in n:
		out.append(c + Vector2.from_angle(TAU * i / n) * r)
	return out


static func _ring(m: PropMesh, slot: String, r0: float, r1: float, layer: int, n := 48) -> void:
	var y := _y(layer)
	for i in n:
		var a := Vector2.from_angle(TAU * i / n)
		var b := Vector2.from_angle(TAU * (i + 1) / n)
		m.quad(slot, Vector3(a.x * r0, y, a.y * r0), Vector3(b.x * r0, y, b.y * r0), Vector3(b.x * r1, y, b.y * r1),
			Vector3(a.x * r1, y, a.y * r1))


static func _star(m: PropMesh, slot: String, r: float, inner: float, points: int, layer: int, turn := 0.0) -> void:
	var pts: Array = []
	for i in points * 2:
		pts.append(Vector2.from_angle(turn - PI / 2 + PI * i / points) * (r if i % 2 == 0 else inner))
	_fan(m, slot, pts, layer)


static func _bar(m: PropMesh, slot: String, a: Vector2, b: Vector2, w: float, layer: int) -> void:
	var n := (b - a).normalized().orthogonal() * w * 0.5
	_fan(m, slot, [a + n, b + n, b - n, a - n], layer, (a + b) * 0.5)


# ---------------------------------------------------------------- the pieces

## A marble medallion with a brass compass star and a coin at its heart.
static func _bank(m: PropMesh) -> void:
	m.col = Color(0.8, 0.75, 0.65)
	_fan(m, "marble", _circle(0.94), 0)
	m.col = Color(0.8, 0.6, 0.28)
	_ring(m, "gilt", 0.94, 1.0, 0)
	_ring(m, "gilt", 0.72, 0.75, 1)
	m.col = Color(0.12, 0.3, 0.22)
	_star(m, "paint", 0.7, 0.2, 4, 1, PI / 4)
	m.col = Color(0.8, 0.6, 0.28)
	_star(m, "gilt", 0.88, 0.16, 4, 2)
	m.col = Color(0.93, 0.76, 0.42)
	_fan(m, "gilt", _circle(0.17, 32), 3)


## Painted bay markings, worn into the concrete: 0 a loading arrow in a dashed box, 1 a hatched
## keep-clear box, 2 a round turning mark.
static func _docks(m: PropMesh, v: int) -> void:
	var yellow := Color(0.72, 0.53, 0.13)
	var white := Color(0.6, 0.61, 0.6)
	if v == 2:
		m.col = yellow
		_ring(m, "paint", 0.9, 1.0, 0)
		m.col = white
		for k in 3:       # three arrows chasing each other round
			var n := 9
			for i in n:
				var a0 := TAU * (k / 3.0 + 0.24 * i / n)
				var a1 := TAU * (k / 3.0 + 0.24 * (i + 1) / n)
				var p := [Vector2.from_angle(a0) * 0.5, Vector2.from_angle(a1) * 0.5, Vector2.from_angle(a1) * 0.64, Vector2.from_angle(a0) * 0.64]
				_fan(m, "paint", p, 0, (p[0] + p[2]) * 0.5)
			var e := TAU * (k / 3.0 + 0.24)
			var tip := Vector2.from_angle(e + 0.32) * 0.57
			var q := [Vector2.from_angle(e) * 0.4, tip, Vector2.from_angle(e) * 0.74]
			_fan(m, "paint", q, 0, (q[0] + q[1] + q[2]) / 3.0)
		return
	m.col = yellow
	var s := 0.92
	for k in 4:           # corner brackets
		var r := Transform2D(PI / 2 * k, Vector2.ZERO)
		_bar(m, "paint", r * Vector2(-s, -s), r * Vector2(-s * 0.35, -s), 0.08, 0)
		_bar(m, "paint", r * Vector2(s, -s), r * Vector2(s * 0.35, -s), 0.08, 0)
	if v == 0:
		m.col = white
		_bar(m, "paint", Vector2(0, 0.6), Vector2(0, -0.1), 0.24, 0)
		_fan(m, "paint", [Vector2(-0.38, -0.1), Vector2(0, -0.62), Vector2(0.38, -0.1)], 0, Vector2(0, -0.25))
		return
	for k in range(-2, 3):      # hatching, cut at the box
		var o := k * 0.36
		var lo := maxf(-0.72, -0.72 - o)
		var hi := minf(0.72, 0.72 - o)
		_bar(m, "paint", Vector2(lo, lo + o), Vector2(hi, hi + o), 0.09, 0)


## A star of light and dark timber in the parquet.
static func _museum(m: PropMesh) -> void:
	m.col = Color(0.27, 0.16, 0.09)
	_fan(m, "wood", _circle(1.0, 8), 0)
	m.col = Color(0.62, 0.46, 0.27)
	_fan(m, "wood", _circle(0.92, 8), 1)
	m.col = Color(0.33, 0.12, 0.09)
	_star(m, "wood", 0.86, 0.42, 8, 2, PI / 8)
	m.col = Color(0.78, 0.6, 0.34)
	_star(m, "wood", 0.62, 0.2, 8, 3)


## A card suit in a ring, woven into the carpet: spade, heart, diamond, club.
static func _casino(m: PropMesh, v: int) -> void:
	var gold := Color(0.62, 0.46, 0.27)
	m.col = gold
	_ring(m, "paint", 0.95, 1.0, 0)
	_ring(m, "paint", 0.84, 0.86, 0)
	m.col = Color(0.36, 0.16, 0.34)
	_fan(m, "paint", _circle(0.84), 0)
	m.col = gold
	var k := 0.62
	if v == 2:
		_fan(m, "paint", [Vector2(0, -k), Vector2(k * 0.72, 0), Vector2(0, k), Vector2(-k * 0.72, 0)], 1)
		return
	if v == 3:
		for c in [Vector2(0, -0.3), Vector2(-0.28, 0.1), Vector2(0.28, 0.1)]:
			_fan(m, "paint", _circle(0.25, 28, c), 1, c)
		_fan(m, "paint", [Vector2(-0.14, -0.2), Vector2(0.14, -0.2), Vector2(0.2, 0.2), Vector2(-0.2, 0.2)], 1)
	else:
		var pts: Array = []
		for i in 48:
			var t := TAU * i / 48.0
			# the heart curve, point down (y grows towards the viewer); a spade is one upside down
			var p := Vector2(16.0 * pow(sin(t), 3.0), -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))) / 17.0 * k
			pts.append(p if v == 1 else Vector2(p.x, -p.y - 0.06))
		_fan(m, "paint", pts, 1, Vector2(0, 0.05 if v == 1 else -0.1))
	if v != 1:
		_fan(m, "paint", [Vector2(-0.05, 0.1), Vector2(0.05, 0.1), Vector2(0.2, 0.62), Vector2(-0.2, 0.62)], 2, Vector2(0, 0.4))
