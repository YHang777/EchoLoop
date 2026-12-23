class_name PropLib
extends RefCounted
## The set-dressing library: one builder per prop, each cached as {"main": ArrayMesh,
## "detail": ArrayMesh} (detail = small stuff that stops drawing far away; see PropBatch).
## Built from PropMesh primitives (bevelled, proportioned, trimmed); colours are vertex
## colours, materials are PropMesh slots (restyle them there).
##
## Wall props (get(kind, variant)) are authored in "human" metres, standing on the floor
## with their back against the wall at z = 0 and facing +Z; Heist3D scales them by PROP_K.
## They stick out at most 0.44 m (0.32 m in the world): a crew member's body never gets
## that close to a wall, so nothing here ever blocks a walkable cell.
##
## Furniture (furniture(kind, theme, cells)) dresses free-standing wall cells (the
## generator's counters, partitions, racks, plinths, pillars): world metres, centred on
## the cells, filling their whole footprint and as tall as a person or more, so they read
## as solid (they block movement and sight exactly as the grid says).

static var _cache := {}

# palette (sRGB)
const INK := Color(0.07, 0.07, 0.08)
const STEEL := Color(0.62, 0.64, 0.68)
const DARK_STEEL := Color(0.22, 0.23, 0.26)
const BRASS := Color(0.86, 0.66, 0.32)
const CHROME := Color(0.85, 0.86, 0.88)
const OFFWHITE := Color(0.9, 0.89, 0.85)
const WALNUT := Color(0.36, 0.22, 0.13)
const OAK := Color(0.62, 0.45, 0.28)
const PINE := Color(0.74, 0.58, 0.38)
const LEAF := Color(0.2, 0.36, 0.17)
const LEAF2 := Color(0.3, 0.45, 0.2)
const SOIL := Color(0.16, 0.11, 0.08)
const PAPER := Color(0.95, 0.94, 0.9)
const CRATE := Color(0.62, 0.43, 0.27)    # crate timber, matched to the scanned sea chests


static func _make(key: String, fn: Callable) -> Dictionary:
	if _cache.has(key):
		return _cache[key]
	var m := PropMesh.new()
	var d := PropMesh.new()
	if Art.new_look():
		m.soft = 0.012
		d.soft = 0.006
		m.round_k = 2.6
		d.round_k = 1.6
	fn.call(m, d)
	var out := {"main": m.commit() if not m.is_empty() else null, "detail": d.commit() if not d.is_empty() else null,
		"tris": m.tri_count() + d.tri_count()}
	_cache[key] = out
	return out


## Wall prop by kind ("plant", "painting", ...). `v` picks a variant (any int).
## Old colour in the old look, `nu` in the new one (red, amber and ice blue are kept for
## threat: docs/ART_BIBLE.md "Palette").
static func _nl(old: Color, nu: Color) -> Color:
	return nu if Art.new_look() else old


## Old size in the old look, the chunkier toy size in the new one.
static func _tk(old, nu):
	return nu if Art.new_look() else old


static func get_prop(kind: String, v := 0) -> Dictionary:
	match kind:
		"plant": return _make("plant%d" % (v % 3), func(m, d): _plant(m, d, v % 3))
		"painting": return _make("painting%d" % (v % 8), func(m, d): _painting(m, d, v % 8, false))
		"museum_painting": return _make("mpainting%d" % (v % 8), func(m, d): _painting(m, d, v % 8, true))
		"sign_plate": return _make("signplate%d" % (v % 2), func(m, d): _sign_plate(m, d, v % 2))
		"bench": return _make("bench%d" % (v % 3), func(m, d): _bench(m, d, v % 3))
		"water": return _make("water", func(m, d): _water(m, d))
		"crate": return _make("crate%d" % (v % 3), func(m, d): _crate_stack(m, d, v % 3))
		"barrel": return _make("barrel%d" % (v % 3), func(m, d): _barrels(m, d, v % 3))
		"lockers": return _make("lockers", func(m, d): _lockers(m, d))
		"vending": return _make("vending", func(m, d): _vending(m, d))
		"pedestal": return _make("pedestal%d" % (v % 3), func(m, d): _vitrine(m, d, v % 3))
		"exhibit": return _make("exhibit", func(m, d): _stanchions(m, d))
		"gold": return _make("goldpile", func(m, d): _gold_pile(m, d))
		"sconce": return _make("sconce", func(m, d): _sconce(m, d))
		"filing": return _make("filing%d" % (v % 2), func(m, d): _filing(m, d, v % 2))
		"atm": return _make("atm", func(m, d): _atm(m, d))
		"extinguisher": return _make("extinguisher", func(m, d): _extinguisher(m, d))
		"clock": return _make("clock", func(m, d): _clock(m, d))
		"slot": return _make("wallslot%d" % (v % 3), func(m, d): _slot_machine(m, d, v % 3, true))
		"pallet": return _make("pallet%d" % (v % 2), func(m, d): _pallet_stack(m, d, v % 2))
		"cylinders": return _make("cylinders", func(m, d): _gas_cylinders(m, d))
		"toolboard": return _make("toolboard", func(m, d): _toolboard(m, d))
		"radiator": return _make("radiator", func(m, d): _radiator(m, d))
		"cabinet": return _make("cabinet", func(m, d): _curio(m, d))
	return {}


# ================================================================ shared parts

## Gilt / timber picture frame (w x h outer, facing +Z, back at z = 0).
static func _frame(m: PropMesh, w: float, h: float, bar: float, depth: float, c: Color, slot := "gold", y := 0.0) -> void:
	m.col = c
	var z := depth / 2.0
	m.box(slot, Vector3(w, bar, depth), Vector3(0, y + h / 2 - bar / 2, z), bar * 0.25)
	m.box(slot, Vector3(w, bar, depth), Vector3(0, y - h / 2 + bar / 2, z), bar * 0.25)
	m.box(slot, Vector3(bar, h - bar * 2, depth), Vector3(-w / 2 + bar / 2, y, z), bar * 0.25)
	m.box(slot, Vector3(bar, h - bar * 2, depth), Vector3(w / 2 - bar / 2, y, z), bar * 0.25)
	# inner lip, a step down
	var ib := bar * 0.35
	m.col = c.darkened(0.25)
	m.box(slot, Vector3(w - bar * 2, ib, depth * 0.6), Vector3(0, y + h / 2 - bar - ib / 2, depth * 0.3), ib * 0.3)
	m.box(slot, Vector3(w - bar * 2, ib, depth * 0.6), Vector3(0, y - h / 2 + bar + ib / 2, depth * 0.3), ib * 0.3)
	m.box(slot, Vector3(ib, h - bar * 2 - ib * 2, depth * 0.6), Vector3(-w / 2 + bar + ib / 2, y, depth * 0.3), ib * 0.3)
	m.box(slot, Vector3(ib, h - bar * 2 - ib * 2, depth * 0.6), Vector3(w / 2 - bar - ib / 2, y, depth * 0.3), ib * 0.3)


static func _screw(d: PropMesh, p: Vector3, r := 0.012) -> void:
	d.col = CHROME
	d.cyl("metal", r, 0.008, p, 8, Vector3(PI / 2, 0, 0))


## A small screen (bezel + glowing panel) facing +Z.
static func _screen(m: PropMesh, w: float, h: float, pos: Vector3, glow: Color, energy := 1.6, bezel := 0.025) -> void:
	m.col = INK
	m.box("gloss", Vector3(w + bezel * 2, h + bezel * 2, 0.03), pos, 0.008)
	m.col = Color.WHITE
	m.panel("glow:%s:%s" % [glow.to_html(false), str(energy)], w, h, pos + Vector3(0, 0, 0.0155))


## Paper stack (detail).
static func _papers(d: PropMesh, pos: Vector3, n := 6, rot := 0.0) -> void:
	for k in n:
		d.col = PAPER.darkened(0.04 * (k % 3))
		d.box("matte", Vector3(0.21, 0.004, 0.297), pos + Vector3(0.003 * (k % 2), 0.002 + k * 0.004, 0), 0.0, Vector3(0, rot + 0.04 * ((k * 7) % 5 - 2), 0))


## Flat monitor on a stand facing +Z, base at pos.
static func _monitor(m: PropMesh, d: PropMesh, pos: Vector3, glow := Color(0.35, 0.6, 1.0), w := 0.52) -> void:
	m.col = DARK_STEEL
	m.box("paint", Vector3(0.2, 0.015, 0.16), pos + Vector3(0, 0.008, 0), 0.006)
	m.box("paint", Vector3(0.04, 0.26, 0.03), pos + Vector3(0, 0.14, -0.04), 0.01)
	m.col = INK
	m.box("paint", Vector3(w + 0.03, w * 0.6 + 0.03, 0.035), pos + Vector3(0, 0.24 + w * 0.3, -0.02), 0.01)
	m.col = Color.WHITE
	m.panel("glow:%s:1.4" % glow.to_html(false), w, w * 0.56, pos + Vector3(0, 0.24 + w * 0.3, -0.0015))
	# a few window lines on the screen
	for k in 3:
		d.col = Color(1, 1, 1)
		d.panel("glow:%s:2.2" % glow.lightened(0.5).to_html(false), w * (0.7 - k * 0.15), 0.012,
			pos + Vector3(-w * 0.1 + k * 0.03, 0.24 + w * 0.42 - k * 0.05, 0.0))


static func _keyboard(d: PropMesh, pos: Vector3, rot := 0.0) -> void:
	d.push_at(pos, Vector3(0, rot, 0))
	d.col = Color(0.15, 0.15, 0.17)
	d.box("paint", Vector3(0.44, 0.02, 0.15), Vector3(0, 0.01, 0), 0.006)
	d.col = Color(0.32, 0.32, 0.35)
	for r in 4:
		d.box("paint", Vector3(0.4, 0.008, 0.026), Vector3(0, 0.024, -0.05 + r * 0.033), 0.002)
	d.col = Color(0.2, 0.2, 0.22)
	d.box("paint", Vector3(0.06, 0.02, 0.1), Vector3(0.32, 0.01, 0.02), 0.012)    # mouse
	d.pop()


static func _mug(d: PropMesh, pos: Vector3, c: Color) -> void:
	d.col = c
	d.lathe("gloss", [Vector2(0.035, 0.0), Vector2(0.04, 0.01), Vector2(0.04, 0.095), Vector2(0.034, 0.095), Vector2(0.034, 0.02)], pos, 12)
	d.torus("gloss", 0.025, 0.007, pos + Vector3(0.045, 0.05, 0), 10, 6, Vector3(PI / 2, 0, 0))


static func _desk_lamp(d: PropMesh, pos: Vector3, rot := 0.0) -> void:
	d.push_at(pos, Vector3(0, rot, 0))
	d.col = Color(0.12, 0.3, 0.18)
	d.cyl("gloss", 0.07, 0.02, Vector3(0, 0.01, 0), 14, Vector3.ZERO, -1.0, Color(-1, 0, 0), 0.006)
	d.col = BRASS
	d.tube("gold", Vector3(0, 0.02, 0), Vector3(0, 0.34, -0.02), 0.008)
	d.tube("gold", Vector3(0, 0.34, -0.02), Vector3(0, 0.36, 0.1), 0.008)
	d.col = Color(0.12, 0.38, 0.2)
	d.lathe("gloss", [Vector2(0.03, 0.0), Vector2(0.1, -0.03), Vector2(0.1, -0.06)], Vector3(0, 0.38, 0.12), 14, 40.0, Vector3(PI / 2 - 0.3, 0, 0))
	d.col = Color.WHITE
	d.cyl("glow:fff0c8:4.0", 0.09, 0.005, Vector3(0, 0.355, 0.135), 12, Vector3(-0.3, 0, 0))
	d.pop()


# ================================================================ wall props

static func _plant(m: PropMesh, d: PropMesh, v: int) -> void:
	var z := 0.24
	var pot_c: Color = [Color(0.14, 0.14, 0.15), Color(0.86, 0.84, 0.8), Color(0.78, 0.6, 0.3)][v]
	var pot_slot: String = ["gloss", "gloss", "gold"][v]
	m.col = pot_c
	if Art.new_look():     # a chunky toy pot: a soft foot, a belly, a fat rolled rim
		m.lathe(pot_slot, [Vector2(0.12, 0.0), Vector2(0.155, 0.02), Vector2(0.175, 0.08), Vector2(0.2, 0.3), Vector2(0.205, 0.37),
			Vector2(0.235, 0.39), Vector2(0.245, 0.43), Vector2(0.235, 0.47), Vector2(0.2, 0.48), Vector2(0.185, 0.45)],
			Vector3(0, 0, z), 20, 50.0, Vector3.ZERO, false)
	else:
		m.lathe(pot_slot, [Vector2(0.13, 0.0), Vector2(0.15, 0.03), Vector2(0.19, 0.42), Vector2(0.205, 0.44), Vector2(0.2, 0.47),
			Vector2(0.18, 0.47), Vector2(0.18, 0.44)], Vector3(0, 0, z), 20, 35.0, Vector3.ZERO, false)
	m.col = SOIL
	m.cyl("matte", 0.18, 0.02, Vector3(0, 0.43, z), 16)
	match v:
		0:  # snake plant: upright blades, two greens with yellow edges
			for i in 11:
				var a := float(i) / 11.0 * TAU + 0.3
				var hgt := 0.55 + float((i * 37) % 5) * 0.08
				var lean := 0.1 + 0.08 * ((i * 13) % 3)
				m.col = LEAF if i % 2 == 0 else Color(0.26, 0.38, 0.18)
				var base := Vector3(cos(a) * 0.05, 0.44, z + sin(a) * 0.05)
				m.push(Transform3D(Basis.from_euler(Vector3(sin(a) * lean, -a, cos(a) * lean)), base))
				m.extrude("leaf", PackedVector2Array([Vector2(-0.035, 0), Vector2(0.035, 0), Vector2(0.04, hgt * 0.55),
					Vector2(0.0, hgt), Vector2(-0.04, hgt * 0.55)]), 0.012)
				m.pop()
		1:  # fiddle-leaf fig: a trunk with big oval leaves
			m.col = Color(0.35, 0.25, 0.16)
			m.pipe("wood", [Vector3(0, 0.44, z), Vector3(0.02, 0.8, z + 0.02), Vector3(-0.02, 1.15, z)], 0.018, 8)
			for i in 16:
				var a := float(i) * 2.4
				var y := 0.7 + float(i) / 16.0 * 0.6
				var rr := 0.12 + 0.06 * sin(i * 1.7)
				m.col = LEAF.lerp(LEAF2, float((i * 5) % 7) / 7.0)
				var p := Vector3(cos(a) * rr, y, z + clampf(sin(a) * rr, -0.15, 0.17))
				m.push(Transform3D(Basis.from_euler(Vector3(0.5 * sin(a), -a, 0.35)), p))
				m.sphere("leaf", 0.1, Vector3(0.07, 0, 0), 8, 5, Color(-1, 0, 0), Vector3(1.0, 0.18, 0.62))
				m.pop()
		_:  # palm: arching fronds
			m.col = Color(0.45, 0.33, 0.2)
			m.cyl("wood", 0.035, 0.5, Vector3(0, 0.68, z), 8, Vector3.ZERO, 0.025)
			for i in 9:
				var a := float(i) / 9.0 * TAU
				var dir := Vector3(cos(a), 0, sin(a) * 0.75)
				for k in 7:
					var t := float(k) / 7.0
					var p := Vector3(0, 0.92, z) + dir * (0.07 + t * 0.48) + Vector3(0, 0.22 * sin(t * 2.4) - t * 0.18, 0)
					m.col = LEAF2.lerp(LEAF, t)
					m.push(Transform3D(Basis.from_euler(Vector3(0, -a, 0.3 - t * 0.6)), p))
					m.sphere("leaf", 0.07 * (1.0 - t * 0.5), Vector3.ZERO, 6, 4, Color(-1, 0, 0), Vector3(1.2, 0.12, 1.6))
					m.pop()


## Abstract / landscape canvases in a frame. Museum ones are big, in heavy gilt, with a
## brass picture light over them.
static func _painting(m: PropMesh, d: PropMesh, v: int, museum: bool) -> void:
	if museum and v % 4 == 3:
		# an old master in a carved gilt frame (scan), with its picture light
		var sz := PropModels.fitted("fancy_picture_frame_01", 1.45, "w")
		if sz != Vector3.ZERO:
			m.model("fancy_picture_frame_01", Vector3(0, 1.62 - sz.y / 2, sz.z / 2), Vector3.ZERO, 1.45, "w")
			_museum_trim(d, 1.62, sz.x, sz.y)
			return
	var w := 1.0 + (v % 3) * 0.22 if not museum else 1.35 + (v % 2) * 0.35
	var h := 0.78 if not museum else 1.0 + (v % 3) * 0.12
	var y := 1.72 if not museum else 1.62
	var bar := 0.07 if not museum else 0.11
	var fc := Color(0.08, 0.08, 0.09) if (not museum and v % 2 == 0) else Color(0.8, 0.62, 0.3)
	_frame(m, w, h, bar, 0.06 if not museum else 0.08, fc, "gold" if fc.r > 0.5 else "paint", y)
	var cw := w - bar * 2.4
	var ch := h - bar * 2.4
	var hue := fmod(v * 0.137 + 0.05, 1.0)
	var ground := Color.from_hsv(hue, 0.18, 0.86)
	var a := Color.from_hsv(fmod(hue + 0.5, 1.0), 0.45, 0.55)
	var b := Color.from_hsv(fmod(hue + 0.08, 1.0), 0.35, 0.3)
	var c := Color.from_hsv(fmod(hue + 0.25, 1.0), 0.5, 0.8)
	var z := 0.035
	m.col = ground
	m.panel("matte", cw, ch, Vector3(0, y, z))
	match v % 4:
		0:  # landscape: sky, hills, a sun
			m.col = Color.from_hsv(0.58, 0.25, 0.85)
			m.panel("matte", cw, ch * 0.55, Vector3(0, y + ch * 0.225, z + 0.001))
			m.col = Color(0.32, 0.45, 0.28)
			m.extrude("matte", PackedVector2Array([Vector2(-cw / 2, -ch / 2), Vector2(cw / 2, -ch / 2), Vector2(cw / 2, 0.02),
				Vector2(cw * 0.15, ch * 0.12), Vector2(-cw * 0.2, -0.02), Vector2(-cw / 2, ch * 0.08)]), 0.002, Vector3(0, y, z + 0.002))
			m.col = Color(0.95, 0.8, 0.45)
			m.cyl("matte", ch * 0.08, 0.002, Vector3(cw * 0.25, y + ch * 0.28, z + 0.002), 16, Vector3(PI / 2, 0, 0))
		1:  # colour fields
			m.col = a
			m.panel("matte", cw * 0.9, ch * 0.42, Vector3(0, y + ch * 0.22, z + 0.001))
			m.col = b
			m.panel("matte", cw * 0.9, ch * 0.36, Vector3(0, y - ch * 0.24, z + 0.001))
		2:  # still life: a vase and fruit
			m.col = b
			m.panel("matte", cw, ch * 0.3, Vector3(0, y - ch * 0.35, z + 0.001))
			m.col = a
			m.lathe("matte", [Vector2(0.04, 0), Vector2(0.09, 0.08), Vector2(0.05, 0.2), Vector2(0.06, 0.24)], Vector3(-cw * 0.1, y - ch * 0.25, z), 10, 60.0, Vector3.ZERO, true, Color(-1, 0, 0), PI)
			m.col = c
			m.sphere("matte", 0.04, Vector3(cw * 0.15, y - ch * 0.2, z), 8, 5, Color(-1, 0, 0), Vector3(1, 1, 0.2))
			m.sphere("matte", 0.035, Vector3(cw * 0.22, y - ch * 0.19, z), 8, 5, Color(-1, 0, 0), Vector3(1, 1, 0.2))
		_:  # portrait: a figure against a dark ground
			m.col = Color(0.15, 0.13, 0.12)
			m.panel("matte", cw, ch, Vector3(0, y, z + 0.0005))
			m.col = a.darkened(0.3)
			m.sphere("matte", ch * 0.3, Vector3(0, y - ch * 0.38, z), 12, 6, Color(-1, 0, 0), Vector3(1.0, 0.8, 0.1))
			m.col = Color(0.85, 0.7, 0.58)
			m.sphere("matte", ch * 0.13, Vector3(0, y + ch * 0.05, z), 12, 6, Color(-1, 0, 0), Vector3(0.85, 1.0, 0.12))
	if museum:
		_museum_trim(d, y, w, h)


## A museum painting's brass picture light and caption card (painting centred at y, w x h).
static func _museum_trim(d: PropMesh, y: float, w: float, h: float) -> void:
	# brass picture light
	d.col = BRASS
	d.tube("gold", Vector3(0, y + h / 2 + 0.02, 0.0), Vector3(0, y + h / 2 + 0.1, 0.16), 0.01, 8)
	d.cyl("gold", 0.035, w * 0.55, Vector3(0, y + h / 2 + 0.1, 0.18), 12, Vector3(0, 0, PI / 2))
	d.col = Color.WHITE
	d.box("glow:fff2d0:3.0", Vector3(w * 0.5, 0.008, 0.03), Vector3(0, y + h / 2 + 0.07, 0.18))
	# a small caption card beside it
	d.col = OFFWHITE
	d.box("matte", Vector3(0.16, 0.1, 0.01), Vector3(w / 2 + 0.18, y - h * 0.25, 0.005), 0.002)
	d.col = Color(0.3, 0.3, 0.3)
	for k in 3:
		d.panel("matte", 0.11 - k * 0.02, 0.008, Vector3(w / 2 + 0.17, y - h * 0.25 + 0.025 - k * 0.022, 0.0105))


## Plaque behind a wall sign's text (the Label3D is added by Heist3D): v 0 brass on a dark
## board, 1 enamel with a coloured edge. Text area 1.4 x 0.3 at y 1.9, z 0.05.
static func _sign_plate(m: PropMesh, d: PropMesh, v: int) -> void:
	if v == 0:
		m.col = Color(0.16, 0.2, 0.3)
		m.box("gloss", Vector3(1.5, 0.38, 0.035), Vector3(0, 1.9, 0.02), 0.01)
		m.col = BRASS
		m.box("gold", Vector3(1.54, 0.42, 0.012), Vector3(0, 1.9, 0.006), 0.004)
	else:
		m.col = Color(0.96, 0.94, 0.88)
		m.box("gloss", Vector3(1.5, 0.38, 0.03), Vector3(0, 1.9, 0.02), 0.012)
		m.col = Color(0.12, 0.3, 0.25)
		m.box("paint", Vector3(1.5, 0.035, 0.032), Vector3(0, 1.9 - 0.16, 0.021), 0.006)
	for x in [-0.7, 0.7]:
		_screw(d, Vector3(x, 2.05, 0.04))
		_screw(d, Vector3(x, 1.75, 0.04))


static func _bench(m: PropMesh, d: PropMesh, v: int) -> void:
	match v:
		0:  # leather bench on chrome sled legs
			m.col = Color(0.2, 0.12, 0.08)
			m.box("leather", Vector3(1.5, 0.12, 0.4), Vector3(0, 0.45, 0.23), 0.04)
			m.col = Color(0.15, 0.09, 0.06)
			for k in 3:
				m.box("leather", Vector3(0.47, 0.012, 0.36), Vector3(-0.5 + k * 0.5, 0.513, 0.23), 0.004)
			m.col = CHROME
			for x in [-0.62, 0.62]:
				m.pipe("metal", [Vector3(x, 0.0, 0.06), Vector3(x, 0.39, 0.06), Vector3(x, 0.39, 0.4), Vector3(x, 0.0, 0.4), Vector3(x, 0.0, 0.06)], 0.016, 8)
			m.box("metal", Vector3(1.24, 0.02, 0.03), Vector3(0, 0.395, 0.23))
		1:  # gallery settee: an antique sofa (scan)
			var sz := PropModels.fitted("Sofa_01", 1.3, "w")
			if sz != Vector3.ZERO:
				m.model("Sofa_01", Vector3(0, 0, sz.z / 2 + 0.01), Vector3.ZERO, 1.3, "w", Color(0.95, 0.9, 0.85))
				return
			# fallback: oak slats on a black steel frame
			m.col = Color(0.08, 0.08, 0.09)
			for x in [-0.6, 0.6]:
				m.box("paint", Vector3(0.05, 0.4, 0.05), Vector3(x, 0.2, 0.1), 0.008)
				m.box("paint", Vector3(0.05, 0.4, 0.05), Vector3(x, 0.2, 0.38), 0.008)
				m.box("paint", Vector3(0.05, 0.04, 0.33), Vector3(x, 0.38, 0.24), 0.008)
			m.col = OAK
			for k in 5:
				m.box("wood", Vector3(1.5, 0.035, 0.065), Vector3(0, 0.42, 0.08 + k * 0.075), 0.01)
		_:  # velvet banquette with a tufted back
			m.col = Color(0.45, 0.06, 0.1)
			m.box("fabric", Vector3(1.6, 0.2, 0.42), Vector3(0, 0.36, 0.22), 0.06)
			m.box("fabric", Vector3(1.6, 0.55, 0.14), Vector3(0, 0.75, 0.07), 0.06)
			m.col = Color(0.08, 0.06, 0.06)
			m.box("wood", Vector3(1.62, 0.26, 0.4), Vector3(0, 0.13, 0.21), 0.02)
			m.col = BRASS
			m.box("gold", Vector3(1.64, 0.025, 0.42), Vector3(0, 0.265, 0.21), 0.006)
			d.col = Color(0.3, 0.04, 0.07)
			for r in 2:
				for k in 6:
					d.sphere("fabric", 0.018, Vector3(-0.62 + k * 0.25 + r * 0.125, 0.66 + r * 0.17, 0.14), 6, 4)


static func _water(m: PropMesh, d: PropMesh) -> void:
	var z := 0.22
	m.col = OFFWHITE
	m.box("gloss", Vector3(0.34, 0.95, 0.36), Vector3(0, 0.475, z), 0.03)
	m.col = Color(0.75, 0.76, 0.78)
	m.box("paint", Vector3(0.24, 0.26, 0.04), Vector3(0, 0.72, z + 0.165), 0.02)        # recess
	m.col = Color(0.3, 0.3, 0.32)
	m.box("paint", Vector3(0.2, 0.025, 0.1), Vector3(0, 0.6, z + 0.15), 0.008)          # drip tray
	m.col = Color(0.2, 0.2, 0.22)
	m.box("paint", Vector3(0.36, 0.05, 0.38), Vector3(0, 0.025, z), 0.01)               # plinth
	for x in [-0.06, 0.06]:
		d.col = Color(0.85, 0.15, 0.15) if x > 0 else Color(0.15, 0.4, 0.9)
		d.box("gloss", Vector3(0.035, 0.05, 0.05), Vector3(x, 0.8, z + 0.17), 0.01)
	# the bottle (blue glass) on its collar
	m.col = Color(0.85, 0.85, 0.88)
	m.cyl("paint", 0.13, 0.04, Vector3(0, 0.97, z), 16)
	m.col = Color(0.45, 0.7, 0.95, 0.45)
	m.lathe("glass", [Vector2(0.03, 0.97), Vector2(0.03, 1.02), Vector2(0.14, 1.08), Vector2(0.145, 1.2), Vector2(0.14, 1.32),
		Vector2(0.145, 1.42), Vector2(0.13, 1.47)], Vector3.ZERO + Vector3(0, 0, z), 18, 40.0)
	# a wet-floor sign (scan) by the cooler
	d.model("WetFloorSign_01", Vector3(0.48, 0, 0.24), Vector3(0, 0.5, 0), 0.6)
	# cup dispenser on the side
	d.col = Color(0.85, 0.85, 0.87)
	d.cyl("paint", 0.04, 0.3, Vector3(0.21, 0.7, z), 10)
	d.col = PAPER
	d.cyl("matte", 0.035, 0.04, Vector3(0.21, 0.53, z), 10, Vector3.ZERO, 0.025)


## One planked crate (size s, centred at x, base y), boards on every visible face.
static func _crate(m: PropMesh, d: PropMesh, s: Vector3, pos: Vector3, c: Color, rot := 0.0) -> void:
	m.push_at(pos, Vector3(0, rot, 0))
	m.col = c.darkened(0.35)
	m.box("rough_wood", s - Vector3(0.02, 0.02, 0.02), Vector3(0, s.y / 2, 0))
	var planks := 4
	m.col = c
	for k in planks:      # boards on the front, back, top and sides
		var ph := (s.y - 0.02) / planks
		var y := 0.01 + ph * (k + 0.5)
		var cc := c.darkened(0.06 * ((k * 3) % 4))
		m.box("rough_wood", Vector3(s.x - 0.1, ph - 0.012, 0.02), Vector3(0, y, s.z / 2), 0.004, Vector3.ZERO, cc)
		m.box("rough_wood", Vector3(0.02, ph - 0.012, s.z - 0.1), Vector3(s.x / 2, y, 0), 0.004, Vector3.ZERO, cc)
		m.box("rough_wood", Vector3(0.02, ph - 0.012, s.z - 0.1), Vector3(-s.x / 2, y, 0), 0.004, Vector3.ZERO, cc)
		var pw := (s.z - 0.02) / planks
		m.box("rough_wood", Vector3(s.x - 0.1, 0.02, pw - 0.012), Vector3(0, s.y, -s.z / 2 + 0.01 + pw * (k + 0.5)), 0.004, Vector3.ZERO, cc)
	# corner battens
	m.col = c.darkened(0.2)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			m.box("rough_wood", Vector3(0.07, s.y + 0.01, 0.07), Vector3(sx * (s.x / 2 - 0.025), s.y / 2, sz * (s.z / 2 - 0.025)), 0.006)
	# a diagonal brace on the front, a stencil and nails
	var diag := Vector2(s.x - 0.14, s.y - 0.14)
	m.box("rough_wood", Vector3(diag.length(), 0.07, 0.02), Vector3(0, s.y / 2, s.z / 2 + 0.018), 0.004, Vector3(0, 0, atan2(diag.y, diag.x)))
	d.col = Color(0.12, 0.1, 0.08)
	d.panel("matte", s.x * 0.35, 0.05, Vector3(-s.x * 0.18, s.y * 0.8, s.z / 2 + 0.0105))
	d.panel("matte", s.x * 0.2, 0.04, Vector3(-s.x * 0.24, s.y * 0.7, s.z / 2 + 0.0105))
	m.pop()


## Wooden shipping crates (scans) stacked against the wall; v 2 adds plastic crates on a pallet.
## Shipping crates and sea chests (scans) stacked against the wall; v 2 adds plastic
## crates on a pallet. The planked crates are procedural, in the same scanned timber.
static func _crate_stack(m: PropMesh, d: PropMesh, v: int) -> void:
	var big := PropModels.fitted("wooden_crate_02", 0.8, "d")      # long side along X once turned
	match v:
		0:
			_crate(m, d, Vector3(0.72, 0.62, 0.42), Vector3(-0.2, 0, 0.22), CRATE)
			m.model("wooden_crate_01", Vector3(-0.2, 0.62, 0.22), Vector3(0, 0.06, 0), 0.6, "w")
			m.model("wooden_crate_02", Vector3(0.5, 0, 0.22), Vector3(0, PI / 2 - 0.05, 0), 0.62, "d")
		1:
			m.model("wooden_crate_02", Vector3(-0.15, 0, 0.22), Vector3(0, PI / 2, 0), 0.8, "d")
			m.model("wooden_crate_02", Vector3(-0.12, big.y, 0.22), Vector3(0, PI / 2 + 0.07, 0), 0.76, "d")
			_crate(m, d, Vector3(0.44, 0.4, 0.4), Vector3(0.52, 0, 0.22), CRATE.darkened(0.12), -0.08)
		_:
			_crate(m, d, Vector3(0.72, 0.62, 0.42), Vector3(-0.25, 0, 0.22), CRATE)
			_pallet(m, d, Vector3(0.6, 0, 0.22), 0.7, 0.42)
			var pc := PropModels.fitted("plastic_crate_02", 0.6, "w")
			m.model("plastic_crate_02", Vector3(0.6, 0.14, 0.22), Vector3(0, 0.05, 0), 0.6, "w", Color(0.85, 0.85, 0.85))
			m.model("plastic_crate_02", Vector3(0.6, 0.14 + pc.y, 0.22), Vector3(0, -0.06, 0), 0.6, "w", Color(0.85, 0.85, 0.85))


static func _pallet(m: PropMesh, d: PropMesh, pos: Vector3, w: float, dp: float) -> void:
	m.col = Color(0.66, 0.52, 0.34)
	for k in 5:
		m.box("rough_wood", Vector3(w, 0.02, dp / 5 - 0.02), pos + Vector3(0, 0.13, -dp / 2 + dp / 10 + k * dp / 5), 0.003)
	for x in [-w / 2 + 0.05, 0.0, w / 2 - 0.05]:
		m.box("rough_wood", Vector3(0.09, 0.1, dp), pos + Vector3(x, 0.07, 0), 0.004)
	for k in 3:
		m.box("rough_wood", Vector3(w, 0.02, 0.08), pos + Vector3(0, 0.01, -dp / 2 + 0.04 + k * (dp - 0.08) / 2), 0.003)


static func _drum(m: PropMesh, d: PropMesh, pos: Vector3, c: Color, r := 0.2, h := 0.62) -> void:
	m.col = c
	m.lathe("gloss", [Vector2(r - 0.01, 0.0), Vector2(r, 0.015), Vector2(r, h * 0.3), Vector2(r + 0.012, h * 0.31), Vector2(r + 0.012, h * 0.34),
		Vector2(r, h * 0.35), Vector2(r, h * 0.65), Vector2(r + 0.012, h * 0.66), Vector2(r + 0.012, h * 0.69), Vector2(r, h * 0.7),
		Vector2(r, h - 0.015), Vector2(r + 0.01, h - 0.01), Vector2(r + 0.01, h), Vector2(r - 0.015, h), Vector2(r - 0.02, h - 0.01)],
		pos, 20, 30.0)
	m.col = c.darkened(0.2)
	m.cyl("gloss", r - 0.02, 0.004, pos + Vector3(0, h - 0.008, 0), 18)
	d.col = DARK_STEEL
	d.cyl("metal", 0.03, 0.015, pos + Vector3(r * 0.5, h, -0.03), 10)
	d.cyl("metal", 0.02, 0.015, pos + Vector3(-r * 0.5, h, 0.04), 10)
	# a hazard label
	d.col = Color(0.95, 0.85, 0.2)
	d.lathe("matte", [Vector2(r + 0.002, h * 0.42), Vector2(r + 0.002, h * 0.58)], pos, 20, 30.0, Vector3(0, 2.0, 0), false, Color(-1, 0, 0), 0.9)


## Oil drums / plastic barrels (scans), two side by side; v 1 has a third on top.
static func _barrels(m: PropMesh, d: PropMesh, v: int) -> void:
	var kinds := ["Barrel_02", "barrel_03", "Barrel_02"] if Art.new_look() else ["Barrel_01", "barrel_03", "Barrel_02"]
	m.model(kinds[v], Vector3(-0.23, 0, 0.22), Vector3(0, 0.4 + v, 0), 0.64, "h",
		_nl(Color.WHITE, Color(0.55, 1.0, 0.85)))                           # teal, not a second blue
	m.model(kinds[(v + 1) % 3], Vector3(0.22, 0, 0.22), Vector3(0, 2.1 + v, 0), 0.64)
	if v == 1:
		m.model(kinds[(v + 2) % 3], Vector3(0.0, 0.64, 0.22), Vector3(0, 1.0, 0), 0.6)


static func _lockers(m: PropMesh, d: PropMesh) -> void:
	var body := Color(0.32, 0.45, 0.58)
	m.col = Color(0.15, 0.17, 0.2)
	m.box("paint", Vector3(1.52, 0.1, 0.4), Vector3(0, 0.05, 0.2), 0.01)
	m.col = body
	m.box("paint", Vector3(1.52, 1.86, 0.42), Vector3(0, 1.03, 0.21), 0.015)
	if Art.new_look():     # a chunky cap with an overhang
		m.col = body.darkened(0.25)
		m.box("paint", Vector3(1.6, 0.08, 0.48), Vector3(0, 1.98, 0.23), 0.03)
	for i in 4:
		var x := -0.57 + i * 0.38
		m.col = body.lightened(0.06)
		m.box("paint", Vector3(0.355, 1.78, 0.02), Vector3(x, 1.03, 0.425), 0.008)
		d.col = Color(0.08, 0.1, 0.12)
		for k in 5:
			d.box("paint", Vector3(0.2, 0.012, 0.01), Vector3(x, 1.75 - k * 0.035, 0.437))
			d.box("paint", Vector3(0.2, 0.012, 0.01), Vector3(x, 0.35 - k * 0.035, 0.437))
		d.col = CHROME
		d.box("metal", Vector3(0.03, 0.12, 0.03), Vector3(x + 0.13, 1.05, 0.445), 0.008)
		d.col = Color(0.92, 0.92, 0.88)
		d.box("matte", Vector3(0.08, 0.04, 0.004), Vector3(x, 1.55, 0.437))
		if i % 2 == 0:
			d.col = Color(0.75, 0.6, 0.2)
			d.box("gold", Vector3(0.04, 0.05, 0.02), Vector3(x + 0.13, 0.96, 0.455), 0.006)
			d.torus("metal", 0.015, 0.004, Vector3(x + 0.13, 0.995, 0.455), 10, 5, Vector3(PI / 2, 0, 0), CHROME)


static func _vending(m: PropMesh, d: PropMesh) -> void:
	var red := _nl(Color(0.72, 0.12, 0.14), Color(0.13, 0.4, 0.45))
	# a shell (back, sides, top, base, control column) round a lit window of products
	m.col = red
	m.box("gloss", Vector3(1.0, 1.95, 0.06), Vector3(0, 0.975, 0.03), 0.02)            # back
	for x in [-0.48, 0.48]:
		m.box("gloss", Vector3(0.04, 1.95, 0.44), Vector3(x, 0.975, 0.22), 0.015)     # sides
	m.box("gloss", Vector3(1.0, 0.22, 0.44), Vector3(0, 1.84, 0.22), 0.025)            # header
	m.box("gloss", Vector3(1.0, 0.42, 0.44), Vector3(0, 0.21, 0.22), 0.025)            # base
	m.box("gloss", Vector3(0.24, 1.32, 0.44), Vector3(0.36, 1.08, 0.22), 0.015)        # control column
	m.col = Color(0.92, 0.92, 0.95)
	m.box("paint", Vector3(0.7, 1.32, 0.02), Vector3(-0.12, 1.08, 0.07))               # lit back panel
	m.col = Color(0.15, 0.15, 0.17)
	m.box("paint", Vector3(0.6, 0.14, 0.04), Vector3(-0.12, 0.24, 0.43), 0.02)         # pickup flap
	m.col = Color(0.28, 0.28, 0.3)
	m.box("paint", Vector3(0.18, 1.0, 0.02), Vector3(0.36, 1.25, 0.445), 0.01)         # control panel
	m.col = Color.WHITE
	m.panel("glow:fff4e0:2.5", 0.92, 0.14, Vector3(0, 1.85, 0.441))                   # header light
	m.box("glow:e8f4ff:1.2", Vector3(0.66, 0.012, 0.02), Vector3(-0.12, 1.73, 0.4))    # strip light over the window
	_screen(m, 0.12, 0.06, Vector3(0.36, 1.62, 0.455), Color(0.3, 1.0, 0.5), 2.0, 0.01)
	d.col = Color(0.6, 0.6, 0.62)
	for r in 4:
		for c in 3:
			d.box("paint", Vector3(0.035, 0.03, 0.012), Vector3(0.32 + c * 0.04, 1.48 - r * 0.045, 0.455), 0.004)
	d.col = INK
	d.box("paint", Vector3(0.04, 0.08, 0.01), Vector3(0.36, 1.2, 0.455))
	# products on five shelves behind the glass, with spiral coils
	var pc := [_nl(Color(0.9, 0.2, 0.2), Color(0.95, 0.5, 0.62)), Color(0.95, 0.75, 0.15), Color(0.2, 0.55, 0.9), Color(0.25, 0.75, 0.35), Color(0.9, 0.45, 0.15), Color(0.7, 0.3, 0.75)]
	for r in 5:
		m.col = Color(0.7, 0.7, 0.72)
		m.box("metal", Vector3(0.68, 0.012, 0.32), Vector3(-0.12, 0.45 + r * 0.26, 0.24))
		for k in 5:
			var cc: Color = pc[(r * 2 + k) % pc.size()]
			d.col = cc
			for q in 2:
				var zz := 0.18 + q * 0.14
				if (r + k) % 3 == 0:
					d.cyl("gloss", 0.035, 0.13, Vector3(-0.38 + k * 0.13, 0.525 + r * 0.26, zz), 10)
				else:
					d.box("gloss", Vector3(0.09, 0.15, 0.05), Vector3(-0.38 + k * 0.13, 0.535 + r * 0.26, zz), 0.008)
	m.col = Color(0.75, 0.88, 1.0, 0.18)
	m.panel("glass", 0.7, 1.32, Vector3(-0.12, 1.08, 0.43))


## Museum vitrine on a plinth: v 0 a vase, 1 a bust, 2 a gem on a cushion.
static func _vitrine(m: PropMesh, d: PropMesh, v: int) -> void:
	var z := 0.24
	m.col = Color(0.93, 0.92, 0.88)
	m.box("paint", Vector3(0.42, 0.95, 0.42), Vector3(0, 0.475, z), 0.012)
	m.col = Color(0.2, 0.2, 0.2)
	m.box("paint", Vector3(0.44, 0.05, 0.44), Vector3(0, 0.025, z), 0.008)
	m.col = BRASS
	m.box("gold", Vector3(0.44, 0.03, 0.44), Vector3(0, 0.965, z), 0.006)
	match v:
		0:  # a blue-and-white porcelain vase (scan)
			m.model("antique_ceramic_vase_01", Vector3(0, 0.98, z), Vector3(0, 0.6, 0), 0.38)
		1:  # a marble bust (scan) on a small dark socle
			m.col = Color(0.12, 0.11, 0.1)
			m.box("gloss", Vector3(0.16, 0.04, 0.16), Vector3(0, 1.0, z), 0.006)
			m.model("marble_bust_01", Vector3(0, 1.02, z), Vector3.ZERO, 0.42, "h", Color(0.95, 0.93, 0.9), -1.0, 3000)
		_:
			m.col = Color(0.5, 0.06, 0.1)
			m.box("fabric", Vector3(0.22, 0.05, 0.22), Vector3(0, 1.005, z), 0.02)
			m.col = Color.WHITE
			m.sphere("glow:9fe6ff:2.2", 0.06, Vector3(0, 1.09, z), 6, 3, Color(-1, 0, 0), Vector3(1, 0.8, 1))
	# glass hood with brass corner posts
	m.col = BRASS
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			m.box("gold", Vector3(0.015, 0.5, 0.015), Vector3(sx * 0.19, 1.23, z + sz * 0.19))
	m.box("gold", Vector3(0.4, 0.02, 0.4), Vector3(0, 1.48, z), 0.004)
	m.col = Color(0.85, 0.95, 1.0, 0.16)
	m.box("glass", Vector3(0.38, 0.48, 0.38), Vector3(0, 1.23, z))
	d.col = Color(0.12, 0.12, 0.12)
	d.box("matte", Vector3(0.16, 0.06, 0.005), Vector3(0, 0.75, z + 0.212), 0.002)


## Brass stanchions with a velvet rope (in front of a painting).
static func _stanchions(m: PropMesh, d: PropMesh) -> void:
	for x in [-0.7, 0.0, 0.7]:
		m.col = BRASS
		m.lathe("gold", [Vector2(0.11, 0.0), Vector2(0.11, 0.02), Vector2(0.03, 0.05), Vector2(0.018, 0.08), Vector2(0.018, 0.82),
			Vector2(0.03, 0.85), Vector2(0.035, 0.9), Vector2(0.0, 0.94)], Vector3(x, 0, 0.32), 14, 40.0)
	m.col = _nl(Color(0.55, 0.06, 0.1), Color(0.15, 0.2, 0.42))      # velvet rope
	for k in 2:
		var x0 := -0.7 + k * 0.7
		var pts: Array = []
		for i in 7:
			var t := float(i) / 6.0
			pts.append(Vector3(x0 + t * 0.7, 0.86 - sin(t * PI) * 0.12, 0.32))
		m.pipe("fabric", pts, 0.02, 8)


static func _gold_bar(m: PropMesh, pos: Vector3, rot := 0.0, scl := 1.0) -> void:
	m.push_at(pos, Vector3(0, rot, 0), Vector3.ONE * scl)
	m.col = Color(1.0, 0.76, 0.28)
	m.frustum("loot_gold", Vector2(0.24, 0.1), Vector2(0.19, 0.065), 0.055)
	m.col = Color(0.93, 0.68, 0.24)
	m.box("loot_gold", Vector3(0.1, 0.004, 0.035), Vector3(0, 0.056, 0))
	m.pop()


static func _cash(m: PropMesh, pos: Vector3, rot := 0.0) -> void:
	m.push_at(pos, Vector3(0, rot, 0))
	var h: float = _tk(0.045, 0.06)        # a chunkier bundle in the new look, a fat paper band
	m.col = Color(0.55, 0.7, 0.5)
	m.box("matte", Vector3(0.16, h, _tk(0.07, 0.08)), Vector3(0, h / 2.0, 0), 0.004)
	m.col = Color(0.92, 0.88, 0.7)
	m.box("matte", Vector3(_tk(0.03, 0.045), h + 0.004, _tk(0.072, 0.084)), Vector3(0, h / 2.0, 0))
	m.pop()


## Gold bars stacked on a pallet with bundles of cash (by the loot).
static func _gold_pile(m: PropMesh, d: PropMesh) -> void:
	_pallet(m, d, Vector3(-0.15, 0, 0.22), 0.9, 0.4)
	var y := 0.14
	for row in 3:
		var n := 4 - row
		for i in n:
			for k in 2:
				_gold_bar(m, Vector3(-0.15 + (i - (n - 1) / 2.0) * 0.21, y + row * 0.055, 0.14 + k * 0.15))
	for i in 3:
		for k in 2:
			_cash(m, Vector3(0.55, i * 0.046, 0.15 + k * 0.12), 0.05 * (i - 1))


static func _sconce(m: PropMesh, d: PropMesh) -> void:
	m.push_at(Vector3(0.95, 2.05, 0))
	m.col = BRASS
	m.box("gold", Vector3(0.1, 0.2, 0.02), Vector3(0, 0, 0.01), 0.008)
	m.tube("gold", Vector3(0, 0, 0.02), Vector3(0, 0.03, 0.12), 0.01)
	m.col = Color(1.0, 0.95, 0.85)
	m.lathe("glow:ffe6b4:2.5", [Vector2(0.03, 0.0), Vector2(0.07, 0.08), Vector2(0.075, 0.1)], Vector3(0, 0.02, 0.13), 14, 40.0, Vector3.ZERO, false)
	m.pop()


static func _filing(m: PropMesh, d: PropMesh, v: int) -> void:
	var c := Color(0.55, 0.57, 0.6) if v == 0 else Color(0.3, 0.33, 0.3)
	for k in 2:
		var x := -0.24 + k * 0.48
		m.col = c
		m.box("paint", Vector3(0.46, 1.32, 0.42), Vector3(x, 0.66, 0.21), 0.012)
		if Art.new_look():
			m.col = c.darkened(0.3)
			m.box("paint", Vector3(0.5, 0.06, 0.46), Vector3(x, 1.33, 0.22), 0.025)
			m.box("paint", Vector3(0.44, 0.05, 0.4), Vector3(x, 0.025, 0.21), 0.02)
			m.col = c
		for r in 4:
			var y := 0.18 + r * 0.32
			m.col = c.lightened(0.05)
			m.box("paint", Vector3(0.42, 0.29, 0.02), Vector3(x, y, 0.425), 0.008)
			d.col = CHROME
			d.box("metal", Vector3(0.14, 0.022, 0.025), Vector3(x, y + 0.05, 0.445), 0.008)
			d.col = PAPER
			d.box("matte", Vector3(0.08, 0.035, 0.004), Vector3(x, y + 0.1, 0.437))
	# a box file and a plant on top
	d.col = Color(0.2, 0.3, 0.55)
	d.box("paint", Vector3(0.08, 0.3, 0.26), Vector3(-0.35, 1.47, 0.2), 0.008)
	d.col = Color(0.55, 0.2, 0.18)
	d.box("paint", Vector3(0.08, 0.3, 0.26), Vector3(-0.26, 1.47, 0.2), 0.008)
	_papers(d, Vector3(0.22, 1.32, 0.22), 8, 0.1)


static func _atm(m: PropMesh, d: PropMesh) -> void:
	m.col = Color(0.62, 0.64, 0.68)
	m.box("brushed", Vector3(1.0, 1.9, 0.08), Vector3(0, 0.95, 0.04), 0.01)   # surround panel
	m.col = Color(0.15, 0.3, 0.55)
	m.box("gloss", Vector3(0.7, 0.24, 0.1), Vector3(0, 1.72, 0.05), 0.02)
	m.col = Color.WHITE
	m.panel("glow:dfeaff:1.6", 0.6, 0.14, Vector3(0, 1.72, 0.1005))
	m.col = Color(0.28, 0.29, 0.32)
	m.box("paint", Vector3(0.62, 0.36, 0.2), Vector3(0, 1.08, 0.1), 0.03, Vector3(-0.25, 0, 0))
	_screen(m, 0.32, 0.22, Vector3(0, 1.32, 0.12), Color(0.35, 0.65, 1.0), 1.5, 0.02)
	m.col = Color(0.22, 0.22, 0.25)
	m.box("paint", Vector3(0.62, 0.05, 0.36), Vector3(0, 0.92, 0.18), 0.015)
	d.col = Color(0.8, 0.8, 0.82)
	for r in 4:
		for c in 3:
			d.box("metal", Vector3(0.045, 0.012, 0.035), Vector3(-0.09 + c * 0.055, 0.954, 0.14 + r * 0.045), 0.004)
	d.col = INK
	d.box("paint", Vector3(0.1, 0.012, 0.03), Vector3(0.2, 1.1, 0.24))       # card slot
	d.box("paint", Vector3(0.26, 0.015, 0.03), Vector3(0, 0.82, 0.1))       # cash slot
	d.col = Color(0.3, 1.0, 0.5)
	d.box("glow:4dff80:3.0", Vector3(0.012, 0.012, 0.006), Vector3(0.27, 1.1, 0.24))


static func _extinguisher(m: PropMesh, d: PropMesh) -> void:
	m.col = Color(0.8, 0.12, 0.1)
	m.lathe("gloss", [Vector2(0.075, 0.45), Vector2(0.085, 0.47), Vector2(0.085, 0.92), Vector2(0.06, 0.98), Vector2(0.02, 1.0)], Vector3(0, 0, 0.12), 16, 40.0)
	m.col = INK
	m.box("paint", Vector3(0.04, 0.06, 0.05), Vector3(0, 1.02, 0.12), 0.01)
	m.box("paint", Vector3(0.12, 0.015, 0.03), Vector3(0.03, 1.06, 0.12), 0.005)
	m.pipe("paint", [Vector3(0.02, 1.02, 0.14), Vector3(0.1, 0.95, 0.2), Vector3(0.1, 0.7, 0.2)], 0.01, 6)
	m.col = DARK_STEEL
	m.box("metal", Vector3(0.06, 0.08, 0.05), Vector3(0, 0.75, 0.03), 0.01)
	d.col = OFFWHITE
	d.lathe("matte", [Vector2(0.0865, 0.6), Vector2(0.0865, 0.75)], Vector3(0, 0, 0.12), 16, 30.0, Vector3(0, 1.0, 0), false, Color(-1, 0, 0), 1.6)
	# a manual call point (scan) beside it
	var fa := PropModels.fitted("fire_alarm", 0.24, "h")
	d.model("fire_alarm", Vector3(0.34, 1.2, fa.z / 2), Vector3.ZERO, 0.24)
	# the red FIRE sign above
	d.col = Color(0.8, 0.12, 0.1)
	d.box("gloss", Vector3(0.2, 0.2, 0.01), Vector3(0, 1.3, 0.005), 0.004)
	d.col = OFFWHITE
	d.panel("matte", 0.12, 0.03, Vector3(0, 1.3, 0.0105))


static func _clock(m: PropMesh, d: PropMesh) -> void:
	var y := 1.95
	var sz := PropModels.fitted("wall_clock", 0.38, "w")
	if sz != Vector3.ZERO:
		m.model("wall_clock", Vector3(0, y - sz.y / 2, sz.z / 2), Vector3.ZERO, 0.38, "w")
		return
	m.col = Color(0.1, 0.1, 0.1)
	m.torus("paint", 0.17, 0.025, Vector3(0, y, 0.04), 28, 8, Vector3(PI / 2, 0, 0))
	m.col = OFFWHITE
	m.cyl("matte", 0.17, 0.02, Vector3(0, y, 0.03), 28, Vector3(PI / 2, 0, 0))
	d.col = INK
	for k in 12:
		var a := TAU * k / 12.0
		d.box("paint", Vector3(0.012, 0.03 if k % 3 == 0 else 0.018, 0.004), Vector3(sin(a) * 0.14, y + cos(a) * 0.14, 0.041), 0.0, Vector3(0, 0, -a))
	d.box("paint", Vector3(0.012, 0.09, 0.004), Vector3(0.03, y + 0.03, 0.045), 0.0, Vector3(0, 0, -0.8))
	d.box("paint", Vector3(0.008, 0.13, 0.004), Vector3(-0.04, y + 0.05, 0.047), 0.0, Vector3(0, 0, 0.7))


## A slot machine (wall-backed: depth 0.44; free-standing banks use the same body).
static func _slot_machine(m: PropMesh, d: PropMesh, v: int, wall: bool) -> void:
	var accents := [_nl(Color(0.85, 0.12, 0.2), Color(0.85, 0.25, 0.6)), Color(0.15, 0.4, 0.9), Color(0.55, 0.2, 0.75)]
	var a: Color = accents[v]
	var z := 0.22 if wall else 0.0
	var dp := 0.44
	m.col = Color(0.1, 0.1, 0.12)
	m.box("gloss", Vector3(0.7, 0.75, dp), Vector3(0, 0.375, z), 0.02)              # base cabinet
	m.col = a
	m.box("gloss", Vector3(0.72, 0.05, dp + 0.02), Vector3(0, 0.77, z), 0.015)
	m.col = Color(0.12, 0.12, 0.14)
	m.box("gloss", Vector3(0.7, 0.85, dp * 0.8), Vector3(0, 1.22, z - dp * 0.1), 0.02)   # upper cabinet
	m.box("paint", Vector3(0.7, 0.12, 0.3), Vector3(0, 0.86, z + 0.1), 0.03, Vector3(-0.35, 0, 0))   # button deck
	# reel window with three reels
	m.col = Color(0.9, 0.88, 0.82)
	for k in 3:
		m.cyl("gloss", 0.1, 0.14, Vector3(-0.17 + k * 0.17, 1.1, z + dp * 0.26), 16, Vector3(0, 0, PI / 2))
	m.col = BRASS
	m.box("gold", Vector3(0.62, 0.025, 0.04), Vector3(0, 1.235, z + dp * 0.28), 0.008)
	m.box("gold", Vector3(0.62, 0.025, 0.04), Vector3(0, 0.965, z + dp * 0.28), 0.008)
	_screen(m, 0.5, 0.26, Vector3(0, 1.45, z + dp * 0.3), a.lightened(0.35), 1.8, 0.02)
	# topper: a glowing marquee
	m.col = a
	m.box("gloss", Vector3(0.74, 0.3, dp * 0.6), Vector3(0, 1.82, z - dp * 0.15), 0.06)
	m.col = Color.WHITE
	m.panel("glow:%s:2.6" % a.lightened(0.5).to_html(false), 0.6, 0.18, Vector3(0, 1.82, z + dp * 0.151))
	d.col = Color(1.0, 0.85, 0.3)
	for k in 3:
		d.cyl("glow:ffd860:3.0", 0.028, 0.02, Vector3(-0.2 + k * 0.2, 0.9, z + 0.2), 10, Vector3(0.9, 0, 0))
	d.col = CHROME
	d.tube("metal", Vector3(0.37, 1.0, z), Vector3(0.45, 1.0, z), 0.015, 8)
	d.tube("metal", Vector3(0.45, 1.0, z), Vector3(0.45, 1.3, z), 0.012, 8)
	d.sphere("gloss", 0.04, Vector3(0.45, 1.32, z), 10, 6, _nl(Color(0.85, 0.1, 0.1), Color(0.62, 0.32, 0.88)))


static func _pallet_stack(m: PropMesh, d: PropMesh, v: int) -> void:
	_pallet(m, d, Vector3(0, 0, 0.22), 1.0, 0.42)
	if v == 1:   # sacks of cement (scan), laid flat in a cross-stacked pile
		for r in 3:
			for k in 2:
				m.model("cement_bag", Vector3(-0.245 + k * 0.49, 0.14 + r * PropModels.fitted("cement_bag", 0.47, "d").y, 0.22),
					Vector3(0, PI / 2 + 0.05 * ((r + k) % 3 - 1), 0), 0.47, "d", Color(0.9, 0.9, 0.9))
		return
	# shrink-wrapped cartons
	var cc := Color(0.7, 0.55, 0.36)
	for r in (3 if v == 0 else 2):
		for k in 3:
			m.col = cc.darkened(0.05 * ((r + k) % 3))
			m.box("matte", Vector3(0.3, 0.26, 0.38), Vector3(-0.32 + k * 0.32, 0.29 + r * 0.27, 0.22), 0.01)
			d.col = Color(0.85, 0.75, 0.55)
			d.box("matte", Vector3(0.302, 0.03, 0.06), Vector3(-0.32 + k * 0.32, 0.29 + r * 0.27 + 0.12, 0.22), 0.002)
	m.col = Color(0.85, 0.9, 0.95, 0.25)
	m.box("glass", Vector3(1.0, 0.27 * (3 if v == 0 else 2) + 0.02, 0.42), Vector3(0, 0.16 + 0.135 * (3 if v == 0 else 2), 0.22), 0.02)


static func _gas_cylinders(m: PropMesh, d: PropMesh) -> void:
	var cols := [Color(0.2, 0.45, 0.25), Color(0.2, 0.2, 0.22), Color(0.85, 0.85, 0.85)]
	for k in 3:
		var x := -0.3 + k * 0.3
		m.col = cols[k]
		m.lathe("gloss", [Vector2(0.11, 0.0), Vector2(0.12, 0.02), Vector2(0.12, 1.15), Vector2(0.09, 1.25), Vector2(0.03, 1.3)], Vector3(x, 0, 0.16), 16, 40.0)
		d.col = BRASS
		d.cyl("gold", 0.025, 0.1, Vector3(x, 1.35, 0.16), 8)
		d.box("gold", Vector3(0.08, 0.02, 0.02), Vector3(x, 1.38, 0.16))
	m.model("propane_tank", Vector3(0.66, 0, 0.2), Vector3(0, 2.4, 0), 0.5)
	m.col = Color(0.85, 0.7, 0.15)
	m.box("paint", Vector3(1.0, 0.05, 0.03), Vector3(0, 0.9, 0.3), 0.01)
	for x in [-0.48, 0.48]:
		m.box("paint", Vector3(0.04, 0.06, 0.3), Vector3(x, 0.9, 0.15), 0.01)


static func _toolboard(m: PropMesh, d: PropMesh) -> void:
	m.col = Color(0.55, 0.45, 0.32)
	m.box("matte", Vector3(1.2, 0.8, 0.025), Vector3(0, 1.45, 0.02), 0.006)
	m.col = Color(0.15, 0.15, 0.15)
	m.box("paint", Vector3(1.24, 0.04, 0.035), Vector3(0, 1.87, 0.02), 0.008)
	d.col = Color(0.3, 0.24, 0.18)
	for r in 8:
		for c in 12:
			d.panel("matte", 0.012, 0.012, Vector3(-0.55 + c * 0.1, 1.1 + r * 0.1, 0.0335))
	# tools: wrench, hammer, screwdriver, saw outlines
	d.col = CHROME
	d.box("metal", Vector3(0.03, 0.3, 0.01), Vector3(-0.4, 1.5, 0.04), 0.004, Vector3(0, 0, 0.1))
	d.torus("metal", 0.035, 0.012, Vector3(-0.385, 1.66, 0.04), 10, 5, Vector3(PI / 2, 0, 0))
	d.col = Color(0.75, 0.2, 0.15)
	d.box("paint", Vector3(0.035, 0.26, 0.03), Vector3(-0.15, 1.42, 0.045), 0.01)
	d.col = DARK_STEEL
	d.box("metal", Vector3(0.16, 0.05, 0.04), Vector3(-0.15, 1.57, 0.045), 0.01)
	d.col = Color(0.95, 0.75, 0.15)
	d.box("paint", Vector3(0.03, 0.12, 0.03), Vector3(0.1, 1.55, 0.045), 0.01)
	d.col = CHROME
	d.box("metal", Vector3(0.01, 0.16, 0.01), Vector3(0.1, 1.41, 0.045))
	d.col = CHROME
	d.box("metal", Vector3(0.36, 0.1, 0.004), Vector3(0.36, 1.35, 0.04))
	d.col = Color(0.15, 0.35, 0.65)
	d.box("paint", Vector3(0.1, 0.12, 0.03), Vector3(0.58, 1.35, 0.045), 0.01)
	# a workbench shelf under it with a toolbox
	m.col = Color(0.3, 0.3, 0.33)
	m.box("metal", Vector3(1.2, 0.04, 0.4), Vector3(0, 0.85, 0.2), 0.01)
	for x in [-0.56, 0.56]:
		m.box("metal", Vector3(0.04, 0.85, 0.04), Vector3(x, 0.425, 0.36), 0.008)
	m.col = _nl(Color(0.75, 0.12, 0.1), Color(0.95, 0.72, 0.16))     # toolbox: safety yellow
	m.box("gloss", Vector3(0.45, 0.2, 0.22), Vector3(-0.25, 0.97, 0.2), 0.02)
	m.col = INK
	m.tube("paint", Vector3(-0.38, 1.1, 0.2), Vector3(-0.12, 1.1, 0.2), 0.012)


static func _radiator(m: PropMesh, d: PropMesh) -> void:
	m.col = OFFWHITE
	for k in 12:
		m.box("gloss", Vector3(0.06, 0.6, 0.12), Vector3(-0.36 + k * 0.066, 0.45, 0.1), 0.025)
	m.box("gloss", Vector3(0.8, 0.04, 0.06), Vector3(0, 0.2, 0.1), 0.015)
	m.box("gloss", Vector3(0.8, 0.04, 0.06), Vector3(0, 0.72, 0.1), 0.015)
	d.col = CHROME
	d.pipe("metal", [Vector3(-0.42, 0.25, 0.1), Vector3(-0.48, 0.25, 0.1), Vector3(-0.48, 0.0, 0.1)], 0.015, 8)
	d.cyl("metal", 0.03, 0.06, Vector3(0.44, 0.7, 0.1), 10, Vector3(0, 0, PI / 2))


## A glass-fronted curio cabinet (museum archive / office): antiques on three shelves.
static func _curio(m: PropMesh, d: PropMesh) -> void:
	m.col = WALNUT
	m.box("wood", Vector3(1.0, 1.9, 0.42), Vector3(0, 0.95, 0.21), 0.015)
	m.col = WALNUT.darkened(0.3)
	m.box("wood", Vector3(0.9, 1.55, 0.02), Vector3(0, 1.08, 0.38))
	m.col = WALNUT.lightened(0.1)
	m.box("wood", Vector3(1.06, 0.06, 0.45), Vector3(0, 1.93, 0.22), 0.015)
	m.box("wood", Vector3(1.04, 0.1, 0.44), Vector3(0, 0.05, 0.22), 0.015)
	for r in 3:
		var y := 0.42 + r * 0.5
		m.col = WALNUT
		m.box("wood", Vector3(0.9, 0.02, 0.36), Vector3(0, y, 0.22))
		var cs := [Color(0.2, 0.35, 0.6), Color(0.75, 0.55, 0.25), Color(0.6, 0.25, 0.2), Color(0.85, 0.85, 0.8)]
		for k in 3:
			d.col = cs[(r + k) % 4]
			var x := -0.28 + k * 0.28
			match (r * 3 + k) % 3:
				0: d.model("brass_vase_03", Vector3(x, y + 0.01, 0.22), Vector3(0, k, 0), 0.26, "h", Color.WHITE, -1.0, 700)
				1: d.model("carved_wooden_elephant", Vector3(x, y + 0.01, 0.22), Vector3(0, 0.5 - r * 0.4, 0), 0.2, "w", Color.WHITE, -1.0, 700)
				_: d.model("antique_ceramic_vase_01", Vector3(x, y + 0.01, 0.22), Vector3(0, r, 0), 0.24, "h", Color.WHITE, -1.0, 700)
	m.col = BRASS
	m.box("gold", Vector3(0.015, 1.5, 0.02), Vector3(0, 1.08, 0.425))
	m.col = Color(0.85, 0.95, 1.0, 0.14)
	m.panel("glass", 0.9, 1.52, Vector3(0, 1.08, 0.425))


# ================================================================ furniture (world metres)

## kind: "column", "plinth", "cubicle", "slots", "counter", "rack", "containers"; n = cells
## long (along local +X), centred on the origin; local Z is the short (2 m) side.
static func furniture(kind: String, theme: String, n := 1, v := 0) -> Dictionary:
	var key := "f_%s_%s_%d" % [kind, theme, n]
	if kind == "plinth":
		v = v % 4
		key += "_%d" % v
	match kind:
		"column": return _make(key, func(m, d): _f_column(m, d, theme))
		"plinth": return _make(key, func(m, d): _f_plinth(m, d, n, v))
		"cubicle": return _make(key, func(m, d): _f_cubicle(m, d, theme, n))
		"slots": return _make(key, func(m, d): _f_slots(m, d, n))
		"counter": return _make(key, func(m, d): _f_counter(m, d, theme, n))
		"rack": return _make(key, func(m, d): _f_rack(m, d, theme, n))
		"containers": return _make(key, func(m, d): _f_containers(m, d, n))
	return {}


## Lobby column rising out of a square planter (bank / museum: marble; casino: gilt and
## mirror with a banquette; docks: concrete with crash guards and crates).
static func _f_column(m: PropMesh, d: PropMesh, theme: String) -> void:
	var top := 2.3
	match theme:
		"docks":
			# a steel box column (painted dock-blue plate, angle-iron corners, bolted bands)
			m.col = Color(0.24, 0.29, 0.34)
			m.box("paint", Vector3(0.86, top, 0.86), Vector3(0, top / 2, 0), 0.01)
			m.col = Color(0.42, 0.44, 0.46)
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					m.box("brushed", Vector3(0.09, top, 0.09), Vector3(sx * 0.42, top / 2, sz * 0.42), 0.006)
			for y in [1.05, 1.75]:
				m.col = Color(0.3, 0.35, 0.4)
				m.box("paint", Vector3(0.92, 0.07, 0.92), Vector3(0, y, 0), 0.008)
				d.col = DARK_STEEL
				for k in 4:
					var a := k * PI / 2.0
					for q in [-0.25, 0.0, 0.25]:
						d.cyl("metal", 0.016, 0.02, Vector3(sin(a) * 0.465 + cos(a) * q, y, cos(a) * 0.465 - sin(a) * q), 6,
							Vector3(PI / 2, a, 0))
			m.col = Color(0.36, 0.36, 0.35)
			m.box("concrete", Vector3(0.98, 0.12, 0.98), Vector3(0, 0.06, 0), 0.02)
			m.col = Color(0.9, 0.72, 0.12)
			m.box("paint", Vector3(0.94, 0.5, 0.94), Vector3(0, 0.25, 0), 0.02)
			d.col = INK
			for k in 4:
				d.box("paint", Vector3(0.95, 0.06, 0.95), Vector3(0, 0.08 + k * 0.12, 0))
			_crate(m, d, Vector3(0.95, 0.8, 0.9), Vector3(-0.45, 0, 0.5), CRATE, 0.0)
			_crate(m, d, Vector3(0.9, 0.7, 0.95), Vector3(0.5, 0, -0.45), CRATE.darkened(0.1), 0.0)
			_pallet(m, d, Vector3(0.5, 0, 0.5), 0.95, 0.95)
			_pallet(m, d, Vector3(-0.5, 0, -0.5), 0.95, 0.95)
			m.model("Barrel_02" if Art.new_look() else "Barrel_01", Vector3(-0.7, 0.15, -0.7), Vector3(0, 0.8, 0), 0.8)
			m.model("wooden_crate_01", Vector3(0.62, 0.15, 0.5), Vector3(0, PI / 2 + 0.05, 0), 0.7, "w")
			m.col = Color(0.9, 0.72, 0.12)
			for p in [Vector3(0.88, 0, 0.88), Vector3(-0.88, 0, 0.88), Vector3(0.88, 0, -0.88), Vector3(-0.88, 0, -0.88)]:
				m.cyl("gloss", 0.07, 0.9, p + Vector3(0, 0.45, 0), 12, Vector3.ZERO, -1.0, Color(-1, 0, 0), 0.02)
		"casino":
			# a round banquette in red velvet around a gilt column
			m.col = Color(0.1, 0.06, 0.06)
			m.cyl("wood", 0.97, 0.25, Vector3(0, 0.125, 0), 32, Vector3.ZERO, -1.0, Color(-1, 0, 0), 0.02)
			m.col = Color(0.48, 0.06, 0.1)
			m.cyl("fabric", 0.98, 0.18, Vector3(0, 0.33, 0), 32, Vector3.ZERO, -1.0, Color(-1, 0, 0), 0.06)
			m.cyl("fabric", 0.58, 0.5, Vector3(0, 0.62, 0), 28, Vector3.ZERO, 0.52, Color(-1, 0, 0), 0.08)
			m.col = BRASS
			m.cyl("gold", 0.99, 0.03, Vector3(0, 0.255, 0), 32)
			m.col = Color(0.98, 0.8, 0.45)
			m.cyl("gilt", 0.38, top - 0.8, Vector3(0, 0.8 + (top - 0.8) / 2, 0), 24)
			m.col = Color(0.9, 0.75, 0.4)
			for y in [1.0, 1.6, 2.15]:
				m.torus("gilt", 0.39, 0.025, Vector3(0, y, 0), 28, 6)
			m.col = Color.WHITE
			m.lathe("glow:ffcf80:3.5", [Vector2(0.39, 1.22), Vector2(0.39, 1.36)], Vector3.ZERO, 24, 30.0, Vector3.ZERO, false)
			d.col = Color(0.3, 0.04, 0.07)
			for k in 16:
				var a := TAU * k / 16.0
				d.sphere("fabric", 0.02, Vector3(cos(a) * 0.56, 0.75, sin(a) * 0.56), 6, 4)
		_:
			var marble := Color(0.9, 0.88, 0.84) if theme != "museum" else Color(0.86, 0.82, 0.74)
			# square planter box, full footprint, with box hedging
			m.col = Color(0.25, 0.24, 0.24)
			m.box("marble", Vector3(1.96, 0.55, 1.96), Vector3(0, 0.275, 0), 0.03)
			m.col = BRASS
			m.box("gold", Vector3(1.98, 0.03, 1.98), Vector3(0, 0.555, 0), 0.01)
			m.col = Color(0.18, 0.32, 0.17)
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					m.sphere("leaf", 0.32, Vector3(sx * 0.55, 0.62, sz * 0.55), 10, 6, Color(-1, 0, 0), Vector3(1.1, 0.75, 1.1))
			for k in 4:
				var a := TAU * k / 4.0 + PI / 4.0
				m.col = LEAF2
				m.sphere("leaf", 0.22, Vector3(cos(a) * 0.82, 0.6, sin(a) * 0.82) * Vector3(0.0, 1, 0) + Vector3(cos(a + PI / 4) * 0.8, 0, sin(a + PI / 4) * 0.8), 8, 5, Color(-1, 0, 0), Vector3(1.0, 0.7, 1.0))
			# the column: base mouldings, fluted shaft, capital
			m.col = marble
			m.lathe("marble", [Vector2(0.55, 0.55), Vector2(0.55, 0.65), Vector2(0.5, 0.7), Vector2(0.47, 0.74), Vector2(0.44, 0.8)], Vector3.ZERO, 28, 30.0)
			m.lathe("marble", [Vector2(0.42, 0.8), Vector2(0.4, top - 0.3)], Vector3.ZERO, 28, 30.0, Vector3.ZERO, false)
			m.lathe("marble", [Vector2(0.4, top - 0.3), Vector2(0.44, top - 0.24), Vector2(0.48, top - 0.18), Vector2(0.5, top - 0.12)], Vector3.ZERO, 28, 30.0, Vector3.ZERO, false)
			m.box("marble", Vector3(1.1, 0.12, 1.1), Vector3(0, top - 0.06, 0), 0.02)
			m.col = marble.darkened(0.12)
			for k in 20:
				var a := TAU * k / 20.0
				m.box("marble", Vector3(0.035, top - 1.2, 0.03), Vector3(cos(a) * 0.405, 0.8 + (top - 1.1) / 2, sin(a) * 0.405), 0.01, Vector3(0, -a, 0))
			m.col = BRASS
			m.torus("gold", 0.43, 0.015, Vector3(0, 0.82, 0), 28, 6)


## Museum plinth with a glass display case and an exhibit (n = 1 cell).
static func _f_plinth(m: PropMesh, d: PropMesh, n: int, v := 0) -> void:
	m.col = Color(0.94, 0.93, 0.9)
	m.box("paint", Vector3(1.9, 0.9, 1.9), Vector3(0, 0.45, 0), 0.02)
	m.col = Color(0.15, 0.15, 0.15)
	m.box("paint", Vector3(1.94, 0.06, 1.94), Vector3(0, 0.03, 0), 0.01)
	m.col = BRASS
	m.box("gold", Vector3(1.92, 0.03, 1.92), Vector3(0, 0.905, 0), 0.008)
	m.col = Color(0.12, 0.12, 0.13)
	m.box("paint", Vector3(1.5, 0.06, 1.5), Vector3(0, 0.95, 0), 0.01)
	# the exhibit (v): an amphora, a bronze whale, a marble bust or a carved elephant
	match v:
		0:
			m.col = Color(0.65, 0.35, 0.18)
			m.lathe("gloss", [Vector2(0.08, 0.98), Vector2(0.18, 1.05), Vector2(0.3, 1.3), Vector2(0.28, 1.5), Vector2(0.14, 1.72), Vector2(0.1, 1.8),
				Vector2(0.15, 1.86), Vector2(0.14, 1.88)], Vector3.ZERO, 24, 45.0)
			m.col = Color(0.1, 0.08, 0.07)
			m.lathe("gloss", [Vector2(0.302, 1.36), Vector2(0.295, 1.45)], Vector3.ZERO, 24, 30.0, Vector3.ZERO, false)
			m.col = Color(0.65, 0.35, 0.18)
			for s in [-1.0, 1.0]:
				m.pipe("gloss", [Vector3(0.13 * s, 1.78, 0), Vector3(0.26 * s, 1.76, 0), Vector3(0.24 * s, 1.58, 0)], 0.018, 8)
		1:
			m.model("bronze_whale_statue", Vector3(0, 0.98, 0), Vector3(0, 0.5, 0), 0.95, "max", Color(1.1, 1.0, 0.85), -1.0, 4000)
		2:
			m.col = Color(0.1, 0.1, 0.1)
			m.box("gloss", Vector3(0.36, 0.08, 0.36), Vector3(0, 1.02, 0), 0.01)
			m.model("marble_bust_01", Vector3(0, 1.06, 0), Vector3.ZERO, 0.85, "h", Color(0.95, 0.93, 0.9), -1.0, 6000)
		_:
			m.model("carved_wooden_elephant", Vector3(0, 0.98, 0), Vector3(0, 0.7, 0), 0.75, "h", Color.WHITE, -1.0, 3000)
	# case: brass frame + glass, a label rail
	m.col = BRASS
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			m.box("gold", Vector3(0.03, 1.12, 0.03), Vector3(sx * 0.8, 1.5, sz * 0.8))
	for sz in [-1.0, 1.0]:
		m.box("gold", Vector3(1.66, 0.04, 0.04), Vector3(0, 2.07, sz * 0.8), 0.008)
		m.box("gold", Vector3(0.04, 0.04, 1.66), Vector3(sz * 0.8, 2.07, 0), 0.008)
	m.col = Color(0.85, 0.95, 1.0, 0.14)
	m.box("glass", Vector3(1.6, 1.1, 1.6), Vector3(0, 1.5, 0))
	d.col = Color(0.1, 0.1, 0.1)
	for s in [Vector3(0, 0.7, 0.955), Vector3(0, 0.7, -0.955)]:
		d.box("matte", Vector3(0.36, 0.14, 0.01), s, 0.003)
	d.col = OFFWHITE
	for z in [0.961, -0.961]:
		for k in 2:
			d.box("matte", Vector3(0.26 - k * 0.08, 0.012, 0.002), Vector3(0, 0.72 - k * 0.03, z))
	# a small downlight glow on the top
	d.col = Color.WHITE
	d.box("glow:fff2d6:2.0", Vector3(1.4, 0.01, 0.04), Vector3(0, 2.045, 0))


## Office desks back to back along a fabric partition (n cells long).
static func _f_cubicle(m: PropMesh, d: PropMesh, theme: String, n: int) -> void:
	var L := n * 2.0 - 0.06
	var fab: Color = {"bank": Color(0.36, 0.42, 0.48), "museum": Color(0.48, 0.42, 0.36), "casino": _nl(Color(0.35, 0.12, 0.14), Color(0.3, 0.17, 0.3)),
		"docks": Color(0.4, 0.42, 0.38)}.get(theme, Color(0.4, 0.44, 0.5))
	var top_c: Color = {"bank": Color(0.82, 0.8, 0.76), "museum": OAK, "casino": WALNUT, "docks": Color(0.7, 0.7, 0.68)}.get(theme, OFFWHITE)
	# partition: aluminium frame and fabric panels, 1.55 m (taller than a guard's eyes)
	m.col = fab
	for k in n * 2:
		var x := -L / 2 + (k + 0.5) * L / (n * 2)
		m.box("fabric", Vector3(L / (n * 2) - 0.05, 1.45, 0.07), Vector3(x, 0.78, 0), 0.02)
	m.col = Color(0.72, 0.74, 0.76)
	m.box("brushed", Vector3(L + 0.02, 0.05, 0.1), Vector3(0, 1.53, 0), 0.015)
	for k in n * 2 + 1:
		m.box("brushed", Vector3(0.05, 1.5, 0.09), Vector3(-L / 2 + k * L / (n * 2), 0.77, 0), 0.012)
	m.col = Color(0.85, 0.88, 0.92, 0.35)
	m.box("frost", Vector3(L, 0.3, 0.03), Vector3(0, 1.72, 0), 0.0)
	m.col = Color(0.72, 0.74, 0.76)
	m.box("brushed", Vector3(L + 0.02, 0.03, 0.06), Vector3(0, 1.88, 0), 0.01)
	for side in [-1.0, 1.0]:
		m.push_at(Vector3.ZERO, Vector3(0, 0 if side > 0 else PI, 0))
		# desk top and legs (the far side of the partition is mirrored by rotation)
		m.col = top_c
		m.box("wood" if theme in ["museum", "casino"] else "paint", Vector3(L, _tk(0.04, 0.07), 0.88), Vector3(0, _tk(0.56, 0.545), 0.5), 0.012)
		m.col = Color(0.25, 0.26, 0.28)
		for k in n + 1:
			var x := -L / 2 + 0.05 + k * (L - 0.1) / n
			var lg: float = _tk(0.05, 0.08)
			m.box("metal", Vector3(lg, 0.54, lg), Vector3(x, 0.27, 0.88), 0.01)
			m.box("metal", Vector3(lg, lg, 0.8), Vector3(x, lg / 2.0, 0.5), 0.01)
		# drawer pedestals
		for k in n:
			var x := -L / 2 + (k + 0.5) * L / n
			m.col = Color(0.32, 0.33, 0.36)
			m.box("paint", Vector3(0.4, 0.5, 0.6), Vector3(x + 0.55, 0.27, 0.42), 0.01)
			for r in 3:
				d.col = CHROME
				d.box("metal", Vector3(0.12, 0.015, 0.02), Vector3(x + 0.55, 0.45 - r * 0.15, 0.725), 0.005)
			# a chair tucked under the desk
			m.col = Color(0.12, 0.12, 0.13)
			m.box("fabric", Vector3(0.44, _tk(0.07, 0.12), 0.42), Vector3(x - 0.35, 0.4, 0.62), 0.03)
			m.box("fabric", Vector3(0.42, 0.44, _tk(0.06, 0.11)), Vector3(x - 0.35, 0.68, 0.86), 0.03, Vector3(-0.1, 0, 0))
			m.col = Color(0.2, 0.2, 0.22)
			m.cyl("metal", 0.025, 0.3, Vector3(x - 0.35, 0.22, 0.64), 8)
			for s in 5:
				var a := TAU * s / 5.0
				m.box("metal", Vector3(0.26, 0.03, 0.04), Vector3(x - 0.35 + cos(a) * 0.12, 0.05, 0.64 + sin(a) * 0.12), 0.008, Vector3(0, -a, 0))
			# work clutter
			_monitor(m, d, Vector3(x - 0.2, 0.58, 0.2), Color(0.4, 0.65, 1.0) if (k + int(side)) % 2 == 0 else Color(0.55, 0.85, 0.75))
			_keyboard(d, Vector3(x - 0.2, 0.58, 0.48))
			_papers(d, Vector3(x + 0.35, 0.58, 0.35), 5 + k % 3, 0.2)
			_mug(d, Vector3(x + 0.1, 0.58, 0.62), [_nl(Color(0.85, 0.2, 0.2), Color(0.95, 0.55, 0.45)), OFFWHITE, Color(0.2, 0.45, 0.8)][k % 3])
			if k % 2 == 0:
				_desk_lamp(d, Vector3(x + 0.7, 0.58, 0.2), -0.5)
			else:
				d.model("potted_plant_04", Vector3(x + 0.7, 0.58, 0.2), Vector3(0, k * 1.3, 0), 0.24, "h", Color.WHITE, -1.0, 900)
			# pinned notes on the partition
			d.col = Color(1.0, 0.9, 0.35)
			d.box("matte", Vector3(0.08, 0.08, 0.004), Vector3(x - 0.55, 1.1, 0.037), 0.0, Vector3(0, 0, 0.1))
			d.col = PAPER
			d.box("matte", Vector3(0.21, 0.28, 0.004), Vector3(x + 0.1, 1.15, 0.037), 0.0, Vector3(0, 0, -0.05))
		m.pop()


## Back-to-back slot machines (casino gaming floor), n cells long.
static func _f_slots(m: PropMesh, d: PropMesh, n: int) -> void:
	var L := n * 2.0 - 0.06
	m.col = Color(0.08, 0.06, 0.07)
	m.box("gloss", Vector3(L, 0.08, 1.96), Vector3(0, 0.04, 0), 0.02)
	m.col = BRASS
	m.box("gold", Vector3(L + 0.01, 0.02, 1.97), Vector3(0, 0.085, 0), 0.006)
	m.col = Color(0.1, 0.1, 0.12)
	m.box("gloss", Vector3(L, 2.05, 0.5), Vector3(0, 1.1, 0), 0.03)     # central spine: sight blocker
	m.col = Color.WHITE
	m.box("glow:ffcf70:2.2", Vector3(L, 0.04, 0.52), Vector3(0, 2.12, 0))
	var per := maxi(1, int(L / 0.66))
	var w := L / per
	for side in [-1.0, 1.0]:
		for k in per:
			var x := -L / 2 + (k + 0.5) * w
			m.push_at(Vector3(x, 0.08, side * 0.72), Vector3(0, 0 if side > 0 else PI, 0), Vector3(w / 0.74, 1.0, 1.0))
			_slot_machine(m, d, (k + (1 if side > 0 else 0)) % 3, false)
			m.pop()
	# stools at each machine (inside the footprint)
	for side in [-1.0, 1.0]:
		for k in per:
			var x := -L / 2 + (k + 0.5) * w
			m.col = Color(0.12, 0.12, 0.13)
			m.cyl("metal", 0.03, 0.5, Vector3(x, 0.33, side * 0.85), 8)
			m.col = Color(0.5, 0.06, 0.1)
			m.cyl("leather", 0.14, 0.07, Vector3(x, 0.6, side * 0.86), 16, Vector3.ZERO, -1.0, Color(-1, 0, 0), 0.025)
	# (the machines' depth plus stools fill the 2 m footprint)


## Teller / cashier counter, n cells long: panelled front on both sides, a stone top,
## a frosted glass screen to the ceiling with brass mullions and speak-through grilles.
static func _f_counter(m: PropMesh, d: PropMesh, theme: String, n: int) -> void:
	var L := n * 2.0 - 0.04
	var wood := WALNUT if theme != "casino" else Color(0.18, 0.08, 0.06)
	var stone := Color(0.85, 0.83, 0.78) if theme != "casino" else Color(0.12, 0.1, 0.1)
	m.col = wood.darkened(0.3)
	m.box("wood", Vector3(L, 0.1, 1.9), Vector3(0, 0.05, 0), 0.01)
	m.col = wood
	m.box("wood", Vector3(L, 1.0, 1.84), Vector3(0, 0.55, 0), 0.02)
	# raised panels on both faces
	var panels := maxi(1, int(L / 0.8))
	for side in [-1.0, 1.0]:
		for k in panels:
			var x := -L / 2 + (k + 0.5) * L / panels
			m.col = wood.lightened(0.08)
			m.box("wood", Vector3(L / panels - 0.12, 0.62, 0.03), Vector3(x, 0.55, side * 0.93), 0.012)
			m.col = BRASS
			m.box("gold", Vector3(L / panels - 0.08, 0.015, 0.02), Vector3(x, 0.9, side * 0.935))
	m.col = stone          # the counter top: a thick, rounded slab with an overhang in the new look
	m.box("marble", Vector3(L + _tk(0.04, 0.1), _tk(0.06, 0.1), _tk(1.98, 2.06)), Vector3(0, _tk(1.08, 1.1), 0), 0.02)
	# the screen
	m.col = BRASS
	m.box("gold", Vector3(L, 0.05, 0.08), Vector3(0, 1.135, 0), 0.01)
	m.box("gold", Vector3(L, 0.05, 0.08), Vector3(0, 2.27, 0), 0.01)
	var bays := maxi(1, int(L / 1.0))
	for k in bays + 1:
		m.box("gold", Vector3(0.05, 1.12, 0.06), Vector3(-L / 2 + k * L / bays, 1.7, 0), 0.012)
	m.col = Color(0.88, 0.92, 0.95, 0.55)
	m.box("frost", Vector3(L, 1.1, 0.02), Vector3(0, 1.7, 0))
	for k in bays:
		var x := -L / 2 + (k + 0.5) * L / bays
		d.col = BRASS
		d.cyl("gold", 0.07, 0.03, Vector3(x, 1.5, 0), 16, Vector3(PI / 2, 0, 0))
		d.col = INK
		d.cyl("paint", 0.055, 0.032, Vector3(x, 1.5, 0), 16, Vector3(PI / 2, 0, 0))
		d.col = INK
		d.box("paint", Vector3(0.4, 0.04, 0.3), Vector3(x, 1.13, 0), 0.01)      # deal tray slot
		# teller's things on one side, customer pens on the other
		for side in [-1.0, 1.0]:
			if side > 0:
				_monitor(m, d, Vector3(x - 0.15, 1.11, -0.55), Color(0.35, 0.65, 1.0), 0.36)
				_papers(d, Vector3(x + 0.25, 1.11, -0.5), 4 + k % 3, 0.3)
				_keyboard(d, Vector3(x - 0.15, 1.11, -0.25), PI)
			else:
				d.col = BRASS
				d.lathe("gold", [Vector2(0.04, 0), Vector2(0.045, 0.01), Vector2(0.03, 0.03), Vector2(0.03, 0.05), Vector2(0.0, 0.07)], Vector3(x + 0.3, 1.11, 0.55), 12, 60.0)
				d.col = INK
				d.tube("paint", Vector3(x - 0.25, 1.115, 0.6), Vector3(x - 0.1, 1.115, 0.66), 0.006, 6)
				d.col = PAPER
				d.box("matte", Vector3(0.15, 0.004, 0.1), Vector3(x - 0.2, 1.112, 0.75), 0.0, Vector3(0, 0.2, 0))


## Archive shelving, n cells long, both faces stocked; docks gets pallet racking.
static func _f_rack(m: PropMesh, d: PropMesh, theme: String, n: int) -> void:
	var L := n * 2.0 - 0.06
	var docks := theme == "docks"
	var frame := Color(0.25, 0.4, 0.65) if docks else Color(0.55, 0.56, 0.58)
	var beam := Color(0.95, 0.5, 0.1) if docks else Color(0.6, 0.61, 0.63)
	var levels := 3 if docks else 5
	var H := 2.2
	var bays := maxi(1, int(L / (1.0 if not docks else 1.3)))
	m.col = frame
	for k in bays + 1:
		var x := -L / 2 + k * L / bays
		for z in [-0.9, 0.0, 0.9]:
			m.box("paint", Vector3(0.06, H, 0.06), Vector3(x, H / 2, z), 0.01)
		for y in [0.3, 1.1, 1.9]:
			m.box("paint", Vector3(0.03, 0.03, 1.8), Vector3(x, y, 0), 0.0)
	m.col = Color(0.4, 0.4, 0.42) if not docks else Color(0.35, 0.35, 0.37)
	m.box("paint", Vector3(L, H - 0.2, 0.02), Vector3(0, H / 2, 0))     # back panel: blocks sight
	for l in levels:
		var y := 0.08 + l * (H - 0.15) / levels
		m.col = beam
		m.box("paint" if docks else "metal", Vector3(L, 0.06 if docks else 0.025, 1.86), Vector3(0, y, 0), 0.006)
		for b in bays:
			var x0 := -L / 2 + b * L / bays
			var bw := L / bays
			for side in [-1.0, 1.0]:
				var h := _hash3(b, l, int(side))
				if docks:
					if h % 5 == 4:
						continue
					_pallet(m, d, Vector3(x0 + bw / 2, y + 0.03 - 0.13, side * 0.48), bw - 0.12, 0.84)
					var cc: Color = [Color(0.7, 0.55, 0.36), Color(0.62, 0.48, 0.3), Color(0.3, 0.42, 0.6)][h % 3]
					var bh := 0.35 + (h % 4) * 0.08
					m.col = cc
					m.box("matte", Vector3(bw - 0.2, bh, 0.8), Vector3(x0 + bw / 2, y + 0.04 + bh / 2, side * 0.48), 0.015)
					d.col = Color(0.95, 0.95, 0.95)
					d.box("matte", Vector3(0.16, 0.1, 0.004), Vector3(x0 + bw / 2 - 0.2, y + 0.04 + bh * 0.6, side * 0.883))
				else:
					# archive boxes and binders
					var x := x0 + 0.06
					var i := 0
					while x < x0 + bw - 0.1:
						var hh := _hash3(b * 31 + i, l, int(side))
						i += 1
						if hh % 7 == 0:
							x += 0.18
							continue
						if hh % 3 == 0:
							var cw := 0.3
							m.col = Color(0.78, 0.66, 0.48).darkened(0.05 * (hh % 3))
							m.box("matte", Vector3(cw - 0.02, 0.26, 0.38), Vector3(x + cw / 2, y + 0.145, side * 0.7), 0.008)
							d.col = PAPER
							d.box("matte", Vector3(0.1, 0.06, 0.004), Vector3(x + cw / 2, y + 0.18, side * 0.891))
							x += cw
						else:
							var bc: Color = [Color(0.18, 0.3, 0.55), Color(0.55, 0.15, 0.15), Color(0.2, 0.4, 0.25), Color(0.15, 0.15, 0.17), Color(0.75, 0.65, 0.3)][hh % 5]
							var cnt := 2 + hh % 4
							for q in cnt:
								m.col = bc.darkened(0.05 * (q % 2))
								m.box("paint", Vector3(0.06, 0.3, 0.3), Vector3(x + 0.035 + q * 0.065, y + 0.165, side * 0.73), 0.008)
							x += cnt * 0.065 + 0.03


## Shipping containers stacked end to end along the run (docks warehouses).
static func _f_containers(m: PropMesh, d: PropMesh, n: int) -> void:
	var cols := [_nl(Color(0.62, 0.17, 0.12), Color(0.6, 0.33, 0.18)), Color(0.12, 0.32, 0.55), Color(0.2, 0.45, 0.3), Color(0.8, 0.55, 0.12)]
	var x := -n * 1.0
	var k := 0
	while x < n * 1.0 - 0.1:
		var len := minf(4.0, n * 2.0 - (x + n * 1.0)) - 0.08
		if len < 1.0:
			break
		var c: Color = cols[(k * 3 + n) % cols.size()]
		_container(m, d, Vector3(x + 0.04 + len / 2, 0, 0), len, c)
		x += len + 0.08
		k += 1


static func _container(m: PropMesh, d: PropMesh, pos: Vector3, len: float, c: Color) -> void:
	var W := 1.86
	var H := 2.02
	m.push_at(pos)
	m.col = c.darkened(0.2)
	m.box("paint", Vector3(len, H, W - 0.06), Vector3(0, H / 2, 0), 0.02)
	# corrugation on the long sides
	m.col = c
	var ribs := int(len / 0.14)
	for side in [-1.0, 1.0]:
		for r in ribs:
			var xx := -len / 2 + 0.12 + r * (len - 0.24) / maxf(ribs - 1, 1)
			m.box("paint", Vector3(0.07, H - 0.2, 0.03), Vector3(xx, H / 2, side * (W / 2 - 0.03)), 0.008)
	# roof ribs
	for r in int(len / 0.3):
		m.box("paint", Vector3(0.1, 0.02, W - 0.16), Vector3(-len / 2 + 0.2 + r * 0.3, H + 0.005, 0), 0.004)
	# corner posts, top and bottom rails, corner castings
	m.col = c.darkened(0.35)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			m.box("paint", Vector3(0.1, H, 0.1), Vector3(sx * (len / 2 - 0.05), H / 2, sz * (W / 2 - 0.05)), 0.01)
			m.col = Color(0.2, 0.2, 0.2)
			for y in [0.06, H - 0.06]:
				m.box("metal", Vector3(0.13, 0.12, 0.13), Vector3(sx * (len / 2 - 0.06), y, sz * (W / 2 - 0.06)), 0.01)
			m.col = c.darkened(0.35)
	for sz in [-1.0, 1.0]:
		for y in [0.06, H - 0.06]:
			m.box("paint", Vector3(len - 0.1, 0.1, 0.08), Vector3(0, y, sz * (W / 2 - 0.04)), 0.01)
	# doors at one end: lock rods and handles
	m.col = c.lightened(0.05)
	m.box("paint", Vector3(0.04, H - 0.25, W - 0.25), Vector3(len / 2 + 0.005, H / 2, 0), 0.01)
	d.col = Color(0.6, 0.6, 0.6)
	for z in [-0.6, -0.25, 0.25, 0.6]:
		d.tube("metal", Vector3(len / 2 + 0.04, 0.12, z), Vector3(len / 2 + 0.04, H - 0.12, z), 0.018, 8)
		d.box("metal", Vector3(0.04, 0.3, 0.04), Vector3(len / 2 + 0.06, H * 0.45, z + 0.08), 0.01)
	# a stencilled ID on both sides
	d.col = OFFWHITE
	for side in [-1.0, 1.0]:
		d.push_at(Vector3(len * 0.18, H * 0.78, side * (W / 2 + 0.003)), Vector3(0, 0 if side > 0 else PI, 0))
		for q in 4:
			d.panel("matte", 0.13, 0.17, Vector3(-0.3 + q * 0.17, 0, 0))
		d.panel("matte", 0.6, 0.06, Vector3(-0.04, -0.2, 0))
		d.pop()
	m.pop()


static func _hash3(a: int, b: int, c: int) -> int:
	return absi((a * 73856093) ^ (b * 19349663) ^ (c * 83492791)) % 1000


# ================================================================ ceiling

## Ceiling fixture per theme (world metres, hangs from y = 0 down; the lamp's light is
## added by Heist3D). bank / museum: a recessed troffer with a louvre; casino: a crystal
## drum chandelier; docks: an industrial dome pendant.
static func ceiling_lamp(theme: String, light: Color) -> Dictionary:
	return _make("lamp_%s_%s" % [theme, light.to_html()], func(m, d): _ceiling_lamp(m, d, theme, light))


static func _ceiling_lamp(m: PropMesh, d: PropMesh, theme: String, light: Color) -> void:
	var g := "glow:%s:" % light.to_html(false)
	match theme:
		"casino":
			m.col = BRASS
			m.tube("gold", Vector3(0, 0, 0), Vector3(0, -0.2, 0), 0.012, 8)
			m.torus("gold", 0.34, 0.018, Vector3(0, -0.22, 0), 28, 6)
			m.torus("gold", 0.3, 0.015, Vector3(0, -0.42, 0), 28, 6)
			m.col = Color.WHITE
			m.lathe(g + "2.4", [Vector2(0.3, -0.42), Vector2(0.33, -0.22)], Vector3.ZERO, 20, 30.0, Vector3.ZERO, false)
			d.col = Color(0.95, 0.95, 1.0, 0.5)
			for k in 18:
				var a := TAU * k / 18.0
				d.sphere("glass", 0.02, Vector3(cos(a) * 0.36, -0.47, sin(a) * 0.36), 6, 4, Color(-1, 0, 0), Vector3(1, 2.2, 1))
		"docks":
			m.col = DARK_STEEL
			m.tube("metal", Vector3(0, 0, 0), Vector3(0, -0.4, 0), 0.01, 6)
			m.col = Color(0.3, 0.38, 0.32)
			m.lathe("gloss", [Vector2(0.04, -0.4), Vector2(0.1, -0.44), Vector2(0.26, -0.56), Vector2(0.3, -0.62), Vector2(0.29, -0.62),
				Vector2(0.25, -0.57)], Vector3.ZERO, 20, 40.0, Vector3.ZERO, false)
			m.col = Color.WHITE
			m.cyl(g + "3.0", 0.25, 0.01, Vector3(0, -0.58, 0), 20)
		_:
			m.col = OFFWHITE
			m.box("paint", Vector3(1.24, 0.03, 0.64), Vector3(0, -0.015, 0), 0.008)
			m.col = Color.WHITE
			m.box(g + "1.7", Vector3(1.12, 0.01, 0.52), Vector3(0, -0.03, 0))
			d.col = Color(0.85, 0.86, 0.88)
			for k in 5:
				d.box("metal", Vector3(1.12, 0.04, 0.012), Vector3(0, -0.05, -0.22 + k * 0.11))
			d.box("metal", Vector3(0.012, 0.04, 0.52), Vector3(0, -0.05, 0))


## Ceiling details between the lamps: an air vent grille.
static func ceiling_vent() -> Dictionary:
	return _make("ceil_vent", func(m, d):
		m.col = OFFWHITE
		m.box("paint", Vector3(0.62, 0.02, 0.62), Vector3(0, -0.01, 0), 0.006)
		m.col = Color(0.25, 0.25, 0.27)
		m.box("paint", Vector3(0.5, 0.005, 0.5), Vector3(0, -0.019, 0))
		d.col = Color(0.88, 0.88, 0.88)
		for k in 4:
			d.box("paint", Vector3(0.5 - k * 0.12, 0.03, 0.02), Vector3(0, -0.03, 0.235 - k * 0.06))
			d.box("paint", Vector3(0.5 - k * 0.12, 0.03, 0.02), Vector3(0, -0.03, -0.235 + k * 0.06))
			d.box("paint", Vector3(0.02, 0.03, 0.5 - k * 0.12), Vector3(0.235 - k * 0.06, -0.03, 0))
			d.box("paint", Vector3(0.02, 0.03, 0.5 - k * 0.12), Vector3(-0.235 + k * 0.06, -0.03, 0)))
	# (the sprinkler head that sat next to it read as a stray "T" from below: removed)


## A box mesh with chamfered edges (cached by size), for housings drawn with a material
## override (devices, co-op consoles). Very thin or cell-sized boxes stay sharp (they tile).
static var _bevel_boxes := {}


static func bevel_box(size: Vector3) -> Mesh:
	var mn := minf(size.x, minf(size.y, size.z))
	var mx := maxf(size.x, maxf(size.y, size.z))
	if mn < 0.012 or mx >= 1.9:
		return Cute.box(size)
	var key := size.snappedf(0.001)
	if not _bevel_boxes.has(key):
		var m := PropMesh.new()
		m.box("paint", size, Vector3.ZERO, clampf(mn * 0.18, 0.003, 0.025))
		_bevel_boxes[key] = m.commit()
	return _bevel_boxes[key]
