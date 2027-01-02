class_name PropParts
extends RefCounted
## Meshes for the gameplay objects (safe, doors, vault door, cameras, laser posts, plates,
## terminal, loot). Heist3D keeps its node layout (slab / hinge / head / beams / top move as
## before); only the geometry inside each moving part comes from here. Same conventions
## as PropLib: {"main", "detail"} meshes, PropMesh slots, cached.

const INK := PropLib.INK
const STEEL := PropLib.STEEL
const DARK := PropLib.DARK_STEEL
const BRASS := PropLib.BRASS
const CHROME := PropLib.CHROME

const KINDS := ["safe", "safe_lid", "vault_slab", "vault_wheel", "door", "door_frame", "camera_mount", "camera_head",
	"laser_post", "plate_base", "plate_top", "terminal", "loot_bag", "gold_bar", "gem"]


static func has(k: String) -> bool:
	return k in KINDS


## `col` tints the parts that carry a channel colour (door slab, plate top).
static func get_part(k: String, col := Color(0.6, 0.62, 0.66)) -> Dictionary:
	var key := "part_%s_%s" % [k, col.to_html()]
	match k:
		"safe": return PropLib._make(key, func(m, d): _safe(m, d))
		"safe_lid": return PropLib._make(key, func(m, d): _safe_lid(m, d))
		"vault_slab": return PropLib._make(key, func(m, d): _vault_slab(m, d))
		"vault_wheel": return PropLib._make(key, func(m, d): _vault_wheel(m, d))
		"door": return PropLib._make(key, func(m, d): _door(m, d, col))
		"door_frame": return PropLib._make(key, func(m, d): _door_frame(m, d))
		"camera_mount": return PropLib._make(key, func(m, d): _camera_mount(m, d))
		"camera_head": return PropLib._make(key, func(m, d): _camera_head(m, d))
		"laser_post": return PropLib._make(key, func(m, d): _laser_post(m, d))
		"plate_base": return PropLib._make(key, func(m, d): _plate_base(m, d))
		"plate_top": return PropLib._make(key, func(m, d): _plate_top(m, d, col))
		"terminal": return PropLib._make(key, func(m, d): _terminal(m, d))
		"loot_bag": return PropLib._make(key, func(m, d): _loot_bag(m, d))
		"gold_bar": return PropLib._make(key, func(m, d): _gold_bar(m, d))
		"gem": return PropLib._make(key, func(m, d): _gem(m, d))
	return {}


## Adds a part's meshes as MeshInstance3D children of `parent` (shared meshes).
static func attach(parent: Node3D, p: Dictionary, pos := Vector3.ZERO, rot := Vector3.ZERO) -> Array:
	var out: Array = []
	for k in ["main", "detail"]:
		if p.get(k) != null:
			var mi := MeshInstance3D.new()
			mi.mesh = p[k]
			mi.position = pos
			mi.rotation = rot
			if k == "detail":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_end = PropBatch.DETAIL_RANGE
			parent.add_child(mi)
			out.append(mi)
	return out


# ---------------------------------------------------------------- safe (1 m cube, base at 0)

static func _safe(m: PropMesh, d: PropMesh) -> void:
	var body := Color(0.24, 0.27, 0.32)
	m.col = body
	m.box("gloss", Vector3(0.95, 0.8, 0.95), Vector3(0, 0.45, 0), 0.05)
	m.col = INK
	for x in [-0.36, 0.36]:
		for z in [-0.36, 0.36]:
			m.cyl("paint", 0.06, 0.06, Vector3(x, 0.03, z), 12, Vector3.ZERO, -1.0, Color(-1, 0, 0), 0.01)
	for sgn in [-1.0, 1.0]:
		m.push_at(Vector3(0, 0, 0.0), Vector3(0, 0.0 if sgn > 0 else PI, 0))
		# recessed door panel with hinges, a combination dial and a spoked handle
		m.col = body.lightened(0.08)
		m.box("gloss", Vector3(0.78, 0.64, 0.03), Vector3(0, 0.45, 0.48), 0.015)
		m.col = DARK
		for y in [0.25, 0.65]:
			m.cyl("metal", 0.025, 0.12, Vector3(-0.4, y, 0.48), 10)
		m.col = BRASS
		m.cyl("gold", 0.1, 0.035, Vector3(0.05, 0.55, 0.51), 24, Vector3(PI / 2, 0, 0), -1.0, Color(-1, 0, 0), 0.008)
		m.col = INK
		m.cyl("paint", 0.07, 0.04, Vector3(0.05, 0.55, 0.515), 20, Vector3(PI / 2, 0, 0))
		d.col = Color(0.9, 0.85, 0.7)
		for k in 12:
			var a := TAU * k / 12.0
			d.box("paint", Vector3(0.006, 0.018, 0.004), Vector3(0.05 + sin(a) * 0.085, 0.55 + cos(a) * 0.085, 0.53), 0.0, Vector3(0, 0, -a))
		m.col = CHROME
		m.cyl("metal", 0.03, 0.05, Vector3(0.05, 0.3, 0.52), 12, Vector3(PI / 2, 0, 0))
		for k in 3:
			var a := TAU * k / 3.0
			m.tube("metal", Vector3(0.05, 0.3, 0.54), Vector3(0.05 + cos(a) * 0.1, 0.3 + sin(a) * 0.1, 0.54), 0.01, 8)
			m.sphere("metal", 0.018, Vector3(0.05 + cos(a) * 0.1, 0.3 + sin(a) * 0.1, 0.54), 8, 4)
		d.col = BRASS
		d.box("gold", Vector3(0.18, 0.04, 0.006), Vector3(0.05, 0.72, 0.5), 0.003)
		m.pop()


static func _safe_lid(m: PropMesh, d: PropMesh) -> void:
	# the lid hinges at the back edge (origin), extends towards +z
	m.col = Color(0.27, 0.3, 0.35)
	m.box("gloss", Vector3(0.97, 0.1, 0.97), Vector3(0, 0.05, 0.48), 0.04)
	m.col = Color(0.33, 0.36, 0.42)
	m.box("gloss", Vector3(0.8, 0.03, 0.8), Vector3(0, 0.11, 0.48), 0.012)


# ---------------------------------------------------------------- vault door (2 m wide cell)

static func _vault_slab(m: PropMesh, d: PropMesh) -> void:
	var steel := Color(0.5, 0.52, 0.56)
	m.col = steel.darkened(0.2)
	m.box("brushed", Vector3(2.0, 2.3, 0.3), Vector3(0, 1.15, 0), 0.02)
	for side in [-1.0, 1.0]:
		m.push_at(Vector3.ZERO, Vector3(0, 0 if side > 0 else PI, 0))
		# the round door: stepped rings, a ring of locking bolts, hinge blocks
		m.col = steel
		m.cyl("brushed", 0.95, 0.06, Vector3(0, 1.2, 0.17), 40, Vector3(PI / 2, 0, 0), -1.0, Color(-1, 0, 0), 0.015)
		m.col = steel.lightened(0.1)
		m.cyl("brushed", 0.82, 0.05, Vector3(0, 1.2, 0.22), 40, Vector3(PI / 2, 0, 0), -1.0, Color(-1, 0, 0), 0.012)
		m.col = Color(0.85, 0.66, 0.3)
		m.torus("gold", 0.88, 0.02, Vector3(0, 1.2, 0.2), 40, 6, Vector3(PI / 2, 0, 0))
		m.col = CHROME
		for k in 16:
			var a := TAU * k / 16.0
			m.cyl("metal", 0.04, 0.04, Vector3(cos(a) * 0.72, 1.2 + sin(a) * 0.72, 0.26), 10, Vector3(PI / 2, 0, 0), -1.0, Color(-1, 0, 0), 0.01)
		m.col = DARK
		for y in [0.65, 1.75]:
			m.box("metal", Vector3(0.22, 0.3, 0.14), Vector3(-0.92, y, 0.2), 0.03)
			m.cyl("metal", 0.05, 0.4, Vector3(-0.96, y, 0.26), 12)
		m.col = Color(0.85, 0.66, 0.3)
		m.cyl("gold", 0.2, 0.05, Vector3(0, 1.2, 0.26), 24, Vector3(PI / 2, 0, 0), -1.0, Color(-1, 0, 0), 0.01)
		# a brass keyhole plate and a maker's plaque
		m.box("gold", Vector3(0.16, 0.24, 0.02), Vector3(0.55, 1.2, 0.25), 0.01)
		d.col = INK
		d.box("paint", Vector3(0.03, 0.08, 0.01), Vector3(0.55, 1.2, 0.262))
		d.col = Color(0.85, 0.66, 0.3)
		d.box("gold", Vector3(0.5, 0.12, 0.01), Vector3(0, 0.3, 0.155), 0.004)
		m.pop()


static func _vault_wheel(m: PropMesh, d: PropMesh) -> void:
	# a 5-spoke helm, axis on local Z (faces -Z like the old wheel)
	m.col = CHROME
	m.torus("metal", 0.42, 0.035, Vector3.ZERO, 32, 8, Vector3(PI / 2, 0, 0))
	for k in 5:
		var a := TAU * k / 5.0
		m.tube("metal", Vector3.ZERO, Vector3(cos(a), sin(a), 0) * 0.42, 0.022, 8)
		m.sphere("metal", 0.04, Vector3(cos(a), sin(a), 0) * 0.5, 10, 6)
		m.tube("metal", Vector3(cos(a), sin(a), 0) * 0.42, Vector3(cos(a), sin(a), 0) * 0.5, 0.018, 8)
	m.col = Color(0.85, 0.66, 0.3)
	m.cyl("gold", 0.1, 0.08, Vector3.ZERO, 20, Vector3(PI / 2, 0, 0), -1.0, Color(-1, 0, 0), 0.015)


# ---------------------------------------------------------------- doors

## Security door slab (2 m wide, WALL_H tall, 0.32 thick) in the channel colour.
static func _door(m: PropMesh, d: PropMesh, col: Color) -> void:
	var body := col.lerp(Color(0.85, 0.86, 0.88), 0.45)
	m.col = body
	m.box("paint", Vector3(1.96, 2.28, 0.3), Vector3(0, 1.14, 0), 0.02)
	for side in [-1.0, 1.0]:
		m.push_at(Vector3.ZERO, Vector3(0, 0 if side > 0 else PI, 0))
		# two raised leaves with a centre seam, kick plates, push bars, a wired-glass window
		for x in [-0.49, 0.49]:
			m.col = body.lightened(0.06)
			m.box("paint", Vector3(0.9, 2.1, 0.025), Vector3(x, 1.12, 0.155), 0.012)
			m.col = Color(0.7, 0.72, 0.75)
			m.box("brushed", Vector3(0.84, 0.25, 0.012), Vector3(x, 0.2, 0.172), 0.004)
			m.col = INK
			m.box("gloss", Vector3(0.36, 0.5, 0.015), Vector3(x, 1.55, 0.17), 0.01)
			m.col = Color(0.65, 0.8, 0.9, 0.4)
			m.panel("glass", 0.3, 0.44, Vector3(x, 1.55, 0.179))
			d.col = Color(0.35, 0.4, 0.42)
			for k in 3:
				d.box("paint", Vector3(0.3, 0.004, 0.002), Vector3(x, 1.4 + k * 0.15, 0.18))
				d.box("paint", Vector3(0.004, 0.44, 0.002), Vector3(x - 0.1 + k * 0.1, 1.55, 0.18))
		m.col = CHROME
		m.tube("metal", Vector3(-0.85, 0.95, 0.24), Vector3(0.85, 0.95, 0.24), 0.025, 10)
		for x in [-0.85, 0.85]:
			m.box("metal", Vector3(0.06, 0.1, 0.09), Vector3(x, 0.95, 0.2), 0.012)
		m.col = INK
		m.box("paint", Vector3(0.012, 2.1, 0.03), Vector3(0, 1.12, 0.16))
		# hazard stripe at the bottom in the channel colour
		m.col = col
		m.box("gloss", Vector3(1.96, 0.06, 0.02), Vector3(0, 0.38, 0.168), 0.006)
		m.pop()


## Steel frame round a doorway (stays put while the slab lifts): jambs and a header.
static func _door_frame(m: PropMesh, d: PropMesh) -> void:
	m.col = Color(0.3, 0.31, 0.34)
	for x in [-0.97, 0.97]:
		m.box("metal", Vector3(0.08, 2.3, 0.42), Vector3(x, 1.15, 0), 0.015)
	m.box("metal", Vector3(2.0, 0.1, 0.42), Vector3(0, 2.25, 0), 0.015)
	m.col = Color(0.85, 0.7, 0.15)
	for side in [-1.0, 1.0]:
		for k in 6:
			m.box("paint", Vector3(0.082, 0.1, 0.01), Vector3(-0.97, 0.1 + k * 0.25, 0.211 * side))
			m.box("paint", Vector3(0.082, 0.1, 0.01), Vector3(0.97, 0.1 + k * 0.25, 0.211 * side))


# ---------------------------------------------------------------- camera (mount at ceiling)

static func _camera_mount(m: PropMesh, d: PropMesh) -> void:
	m.col = Color(0.9, 0.9, 0.92)
	m.cyl("paint", 0.12, 0.03, Vector3(0, 0.38, 0), 20, Vector3.ZERO, -1.0, Color(-1, 0, 0), 0.008)
	m.col = Color(0.75, 0.76, 0.78)
	m.tube("metal", Vector3(0, 0.37, 0), Vector3(0, 0.08, 0), 0.03, 10)
	m.sphere("metal", 0.05, Vector3(0, 0.07, 0), 12, 6)
	d.col = INK
	d.pipe("paint", [Vector3(0.08, 0.38, 0.0), Vector3(0.08, 0.3, 0.02), Vector3(0.04, 0.12, 0.04)], 0.008, 6)


static func _camera_head(m: PropMesh, d: PropMesh) -> void:
	# a bullet camera looking along -Z with a sun hood and a lens
	m.col = Color(0.94, 0.94, 0.96)
	m.box("gloss", Vector3(0.22, 0.2, 0.46), Vector3(0, 0, -0.2), 0.06)
	m.col = Color(0.85, 0.85, 0.88)
	m.box("paint", Vector3(0.26, 0.025, 0.5), Vector3(0, 0.115, -0.24), 0.01)
	m.col = INK
	m.cyl("gloss", 0.085, 0.04, Vector3(0, 0, -0.44), 20, Vector3(PI / 2, 0, 0), -1.0, Color(-1, 0, 0), 0.01)
	m.col = Color(0.05, 0.08, 0.14)
	m.sphere("glass", 0.06, Vector3(0, 0, -0.455), 14, 6, Color(0.1, 0.15, 0.25, 0.9), Vector3(1, 1, 0.5))
	d.col = Color(0.12, 0.12, 0.14)
	for k in 3:
		d.box("paint", Vector3(0.226, 0.008, 0.02), Vector3(0, -0.04 + k * 0.04, -0.05))


# ---------------------------------------------------------------- lasers, plates

## A laser emitter column (1.8 m), emitter lenses on +X face are added glowing by Heist3D.
static func _laser_post(m: PropMesh, d: PropMesh) -> void:
	m.col = INK
	m.box("gloss", Vector3(0.22, 0.06, 0.22), Vector3(0, 0.03, 0), 0.015)
	m.col = Color(0.78, 0.8, 0.84)
	m.box("brushed", Vector3(0.12, 1.86, 0.12), Vector3(0, 0.96, 0), 0.03)
	m.col = INK
	m.box("gloss", Vector3(0.13, 1.7, 0.05), Vector3(0, 0.98, 0.0), 0.01)
	m.col = Color(0.3, 0.3, 0.33)
	m.box("paint", Vector3(0.16, 0.08, 0.16), Vector3(0, 1.88, 0), 0.02)
	d.col = Color(0.85, 0.7, 0.15)
	for k in 4:
		d.box("paint", Vector3(0.123, 0.04, 0.123), Vector3(0, 0.12 + k * 0.08, 0), 0.0, Vector3(0, 0, 0.0))


static func _plate_base(m: PropMesh, d: PropMesh) -> void:
	m.col = Color(0.2, 0.21, 0.23)
	m.lathe("metal", [Vector2(0.84, 0.0), Vector2(0.84, 0.025), Vector2(0.8, 0.045), Vector2(0.7, 0.045), Vector2(0.7, 0.02)], Vector3.ZERO, 40, 30.0)
	m.col = Color(0.85, 0.7, 0.15)
	for k in 12:
		var a := TAU * k / 12.0
		m.box("paint", Vector3(0.1, 0.006, 0.05), Vector3(cos(a) * 0.77, 0.046, sin(a) * 0.77), 0.0, Vector3(0, -a, 0))
	d.col = CHROME
	for k in 8:
		var a := TAU * k / 8.0 + 0.2
		d.cyl("metal", 0.012, 0.006, Vector3(cos(a) * 0.81, 0.03, sin(a) * 0.81), 8)


static func _plate_top(m: PropMesh, d: PropMesh, col: Color) -> void:
	var c := col.lerp(Color.WHITE, 0.25)
	m.col = c
	m.lathe("gloss", [Vector2(0.66, -0.06), Vector2(0.66, 0.03), Vector2(0.63, 0.06), Vector2(0.0, 0.06)], Vector3.ZERO, 40, 30.0)
	# a grippy diamond-plate tread
	d.col = c.darkened(0.2)
	for i in 9:
		for j in 9:
			var p := Vector2(-0.48 + i * 0.12, -0.48 + j * 0.12)
			if p.length() < 0.55:
				d.box("gloss", Vector3(0.06, 0.008, 0.018), Vector3(p.x, 0.064, p.y), 0.0, Vector3(0, 0.78 if (i + j) % 2 == 0 else -0.78, 0))


# ---------------------------------------------------------------- terminal

static func _terminal(m: PropMesh, d: PropMesh) -> void:
	# a steel console desk with a monitor (the glowing screen is added by Heist3D at y 1.0)
	m.col = Color(0.35, 0.37, 0.4)
	m.box("paint", Vector3(0.95, 0.05, 0.6), Vector3(0, 0.74, 0), 0.015)
	m.box("paint", Vector3(0.3, 0.7, 0.56), Vector3(-0.31, 0.36, 0), 0.012)
	m.box("paint", Vector3(0.04, 0.7, 0.56), Vector3(0.44, 0.36, 0), 0.008)
	m.col = CHROME
	for k in 3:
		m.box("metal", Vector3(0.1, 0.015, 0.02), Vector3(-0.31, 0.6 - k * 0.2, 0.285), 0.005)
	m.col = INK
	m.box("gloss", Vector3(0.66, 0.46, 0.06), Vector3(0, 1.0, -0.13), 0.015)
	m.box("paint", Vector3(0.06, 0.2, 0.05), Vector3(0, 0.84, -0.15), 0.01)
	m.box("paint", Vector3(0.24, 0.02, 0.16), Vector3(0, 0.775, -0.15), 0.008)
	PropLib._keyboard(d, Vector3(0, 0.765, 0.1))
	PropLib._mug(d, Vector3(0.33, 0.765, 0.05), Color(0.8, 0.2, 0.2))
	PropLib._papers(d, Vector3(-0.3, 0.765, 0.05), 4, 0.3)


# ---------------------------------------------------------------- loot

static func _loot_bag(m: PropMesh, d: PropMesh) -> void:
	var cloth := Color(0.6, 0.48, 0.3)
	m.col = cloth
	m.lathe("fabric", [Vector2(0.0, -0.26), Vector2(0.2, -0.24), Vector2(0.3, -0.12), Vector2(0.31, 0.02), Vector2(0.24, 0.16),
		Vector2(0.1, 0.24), Vector2(0.08, 0.27), Vector2(0.12, 0.36), Vector2(0.06, 0.38), Vector2(0.0, 0.38)], Vector3.ZERO, 18, 50.0)
	m.col = Color(0.35, 0.22, 0.1)
	m.torus("fabric", 0.09, 0.025, Vector3(0, 0.25, 0), 16, 6)
	d.col = Color(0.35, 0.22, 0.1)
	d.pipe("fabric", [Vector3(0.09, 0.25, 0), Vector3(0.14, 0.15, 0.05), Vector3(0.12, 0.08, 0.1)], 0.012, 6)
	# a few banknotes poking out
	d.col = Color(0.55, 0.72, 0.5)
	d.box("matte", Vector3(0.12, 0.004, 0.06), Vector3(0.02, 0.37, 0.02), 0.0, Vector3(0.4, 0.3, 0.2))
	d.box("matte", Vector3(0.12, 0.004, 0.06), Vector3(-0.03, 0.36, -0.02), 0.0, Vector3(-0.5, -0.6, 0.1))


static func _gold_bar(m: PropMesh, d: PropMesh) -> void:
	# a cast ingot: tapered on all four sides, a raised stamp with the assay lines
	if Art.new_look():     # a chunky toy ingot: the classic tapered bar, soft-cornered, a raised stamp
		m.col = Color(1.0, 0.76, 0.28)
		m.frustum("loot_gold", Vector2(0.46, 0.23), Vector2(0.36, 0.15), 0.15, Vector3(0, -0.07, 0))
		m.col = Color(0.93, 0.68, 0.24)
		m.box("loot_gold", Vector3(0.2, 0.02, 0.08), Vector3(0, 0.09, 0), 0.008)
	else:
		m.col = Color(1.0, 0.76, 0.28)
		m.frustum("loot_gold", Vector2(0.44, 0.21), Vector2(0.34, 0.13), 0.13, Vector3(0, -0.07, 0))
		m.col = Color(0.93, 0.68, 0.24)
		m.frustum("loot_gold", Vector2(0.2, 0.075), Vector2(0.19, 0.065), 0.008, Vector3(0, 0.06, 0))
	d.col = Color(0.62, 0.42, 0.12)
	for k in 3:
		d.box("loot_gold", Vector3(0.13 - k * 0.03, 0.003, 0.008), Vector3(0, 0.1015 if Art.new_look() else 0.069, -0.02 + k * 0.02))


static func _gem(m: PropMesh, d: PropMesh) -> void:
	# a brilliant cut: crown, girdle, pavilion as faceted lathes (glow material)
	m.col = Color.WHITE
	if Art.new_look():     # a chunky toy cut: a fat crown, big broad facets
		m.lathe("glow:9fe6ff:2.2", [Vector2(0.0, -0.21), Vector2(0.11, -0.11), Vector2(0.21, 0.0), Vector2(0.21, 0.035),
			Vector2(0.165, 0.1), Vector2(0.1, 0.13), Vector2(0.0, 0.13)], Vector3.ZERO, 8, 10.0)
	else:
		m.lathe("glow:9fe6ff:2.2", [Vector2(0.0, -0.22), Vector2(0.09, -0.12), Vector2(0.17, 0.0), Vector2(0.17, 0.02), Vector2(0.135, 0.07),
			Vector2(0.09, 0.1), Vector2(0.0, 0.1)], Vector3.ZERO, 12, 10.0)


static var _jewel: ArrayMesh

## The jewel on the floor: a brilliant cut whose facets each have their own blue, so it
## flashes as it turns (one glowing colour for all of it burnt out to a white blob).
static func jewel() -> ArrayMesh:
	if _jewel != null:
		return _jewel
	var blues: Array = [Color(0.10, 0.50, 0.86), Color(0.36, 0.80, 0.98), Color(0.16, 0.62, 0.92), Color(0.62, 0.93, 1.0)]
	var rings: Array = [Vector2(0.0, -0.21), Vector2(0.21, 0.0), Vector2(0.21, 0.03), Vector2(0.12, 0.12), Vector2(0.0, 0.12)]      # [radius, height]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rings.size() - 1:
		for i in 8:
			var c: Color = [blues[(i * 3) % 4], blues[3], blues[(i * 3 + 1) % 4].lightened(0.12), Color(0.86, 0.98, 1.0)][r]
			var p: Array = []
			for q in [[r, i], [r + 1, i], [r + 1, i + 1], [r, i + 1]]:
				var a: float = q[1] * TAU / 8.0
				p.append(Vector3(cos(a) * rings[q[0]].x, rings[q[0]].y, sin(a) * rings[q[0]].x))
			st.set_color(c)
			for t in [[0, 1, 2], [0, 2, 3]]:
				if (p[t[1]] - p[t[0]]).cross(p[t[2]] - p[t[0]]).length() > 0.00001:
					for v in t:
						st.add_vertex(p[v])
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	_jewel = st.commit()
	return _jewel
