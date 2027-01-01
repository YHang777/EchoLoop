class_name PropMesh
extends RefCounted
## Procedural prop geometry. Primitives (bevelled boxes, lathes, cylinders, tubes, tori,
## spheres) are appended under a transform stack into material SLOTS; commit() turns every
## slot into one surface of an ArrayMesh. A prop is a handful of surfaces, not dozens of
## nodes, so it batches well (MultiMesh, scripts/props/prop_batch.gd).
##
## Colour lives in the vertex colours; the slot only says what the surface is made of
## (painted, metal, wood, glass ...). Slot materials are shared by every prop and are
## exposed in MATS so the lighting / materials pass can restyle them in one place:
##     PropMesh.mat("wood").roughness = 0.4
## Emissive parts use "glow:<html colour>:<energy>" slots (cached the same way).
##
## Geometry only: props never touch the simulation (collision stays the Level grid).

## slot -> StandardMaterial3D (built on first use, shared by every prop of every level)
static var MATS := {}
static var _noise := {}

## Material recipes: slot -> [roughness, metallic, extra]. extra: "grain" / "weave" / "veins"
## (triplanar procedural detail), "glass" / "frost" (transparent), "clear" (clearcoat).
const RECIPES := {
	"paint": [0.55, 0.0, ""],        # painted / powder-coated surfaces, plastics
	"matte": [0.9, 0.0, ""],         # paper, card, plaster, rubber
	"gloss": [0.22, 0.0, "clear"],   # lacquer, glazed ceramic, enamel, car paint
	"metal": [0.32, 0.85, ""],       # steel, chrome-ish hardware
	"brushed": [0.48, 0.75, ""],     # brushed steel / aluminium panels
	"gold": [0.22, 1.0, ""],         # brass, gilt trims
	"gilt": [0.4, 0.25, "clear"],   # gilded columns / large brass surfaces: part metal so the colour shows in dim rooms
	"loot_gold": [0.3, 0.7, "loot"], # gold-bar loot: faint warm glow so it reads as gold in dim rooms
	"wood": [0.5, 0.0, "grain"],     # varnished timber
	"rough_wood": [0.85, 0.0, "grain"],   # crates, pallets
	"fabric": [0.95, 0.0, "weave"],  # upholstery, felt, carpet runners
	"leather": [0.42, 0.0, "clear"],
	"marble": [0.18, 0.0, "veins"],
	"concrete": [0.92, 0.0, "veins"],
	"glass": [0.04, 0.0, "glass"],
	"frost": [0.45, 0.0, "frost"],
	"leaf": [0.6, 0.0, ""],
}

## Scanned surface detail (CC0, ambientCG / Poly Haven: docs/ASSETS.md; derived maps in assets/textures/props/) for the slots that have it:
## slot -> [texture name in assets/textures/ambientcg/, triplanar repeats per metre, normal depth].
## A greyscale detail map (multiplied into the vertex colour) plus its normal map, so a
## procedural crate reads as the same timber as a scanned one.
const SCANS := {
	"wood": ["wood", 1.1, 0.5],
	"rough_wood": ["rough_wood", 1.3, 0.9],
	"fabric": ["fabric", 3.0, 0.8],
	"leather": ["leather", 2.5, 0.7],
	"marble": ["marble", 0.9, 0.3],
	"brushed": ["brushed", 1.5, 0.25],
	"metal": ["metal", 1.5, 0.25],
	"concrete": ["concrete", 0.8, 0.6],   # same worn slab as the docks floors (Look.TEX_SETS)
	"paint": ["paint", 0.9, 0.25],        # a faint plaster tooth, so painted panels never read as flat placeholders
}
const SCAN_DIR := "res://assets/textures/props/%s_%s.jpg"

var _slots := {}       # slot -> [PackedVector3Array verts, PackedVector3Array normals, PackedColorArray colours]
var _mdl := {}         # model material -> {"mat", "v", "n", "t", "uv", "i"} (PropModels parts, textured)
var xf := Transform3D.IDENTITY
var col := Color.WHITE
## Toy look ("every edge has a radius", docs/ART_BIBLE.md): a box asked for with no bevel
## gets this one (clamped to its size; slabs thinner than 16 mm stay crisp). 0 = off.
var soft := 0.0
## Toy look: bevels asked for are multiplied by this (chunkier, rounder silhouettes; the
## bevelled box has the same triangles whatever its bevel). Capped at 45% of the thinnest
## half-extent so slabs never turn into pillows. 1 = off.
var round_k := 1.0
var _stack: Array = []


# ---------------------------------------------------------------- materials

static func mat(slot: String) -> Material:
	if MATS.has(slot):
		return MATS[slot]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	if slot.begins_with("glow:"):
		var p := slot.split(":")
		var c := Color.html(p[1])
		m.albedo_color = Color(0.25, 0.25, 0.25)
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = float(p[2]) if p.size() > 2 else 2.0
		m.roughness = 0.3
		MATS[slot] = m
		return m
	var r: Array = RECIPES.get(slot, RECIPES["paint"])
	m.roughness = r[0]
	m.metallic = r[1]
	# toy look (docs/ART_BIBLE.md): no photo scans on small props, only the soft procedural detail
	if SCANS.has(slot) and not Art.new_look() and _scan(m, SCANS[slot]):
		r = [r[0], r[1], "clear" if r[2] == "clear" else ""]
	match r[2]:
		"clear":
			m.clearcoat_enabled = true
			m.clearcoat = 0.6
			m.clearcoat_roughness = 0.15
		"grain":
			_detail(m, "grain", Vector3(0.6, 5.0, 0.6))
		"weave":
			_detail(m, "weave", Vector3(9.0, 9.0, 9.0))
		"veins":
			_detail(m, "veins", Vector3(0.7, 0.7, 0.7))
		"glass":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.metallic_specular = 0.9
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"loot":
			m.emission_enabled = true
			m.emission = Color(1.0, 0.7, 0.22)
			m.emission_energy_multiplier = 0.35
		"frost":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
	MATS[slot] = m
	return m


static func _scan(m: StandardMaterial3D, sc: Array) -> bool:
	var dp := SCAN_DIR % [sc[0], "detail"]
	var np := SCAN_DIR % [sc[0], "normal"]
	if not ResourceLoader.exists(dp):
		return false
	m.albedo_texture = load(dp)
	if ResourceLoader.exists(np):
		m.normal_enabled = true
		m.normal_texture = load(np)
		m.normal_scale = sc[2]
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	m.uv1_triplanar_sharpness = 4.0
	m.uv1_scale = Vector3.ONE * float(sc[1])
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return true


## Subtle procedural surface detail (wood grain, fabric weave, stone veins): a small
## seamless noise texture multiplied into the albedo, mapped triplanar (no UVs needed).
static func _detail(m: StandardMaterial3D, kind: String, scl: Vector3) -> void:
	if not _noise.has(kind):
		var n := FastNoiseLite.new()
		var tex := NoiseTexture2D.new()
		tex.width = 128
		tex.height = 128
		tex.seamless = true
		var ramp := Gradient.new()
		match kind:
			"grain":
				n.noise_type = FastNoiseLite.TYPE_PERLIN
				n.frequency = 0.03
				n.fractal_octaves = 3
				ramp.colors = PackedColorArray([Color(0.72, 0.72, 0.72), Color(1, 1, 1)])
			"weave":
				n.noise_type = FastNoiseLite.TYPE_CELLULAR
				n.frequency = 0.12
				ramp.colors = PackedColorArray([Color(0.82, 0.82, 0.82), Color(1, 1, 1)])
			_:
				n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
				n.frequency = 0.02
				n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
				n.fractal_octaves = 4
				ramp.colors = PackedColorArray([Color(0.8, 0.8, 0.8), Color(1, 1, 1)])
		tex.noise = n
		tex.color_ramp = ramp
		_noise[kind] = tex
	m.albedo_texture = _noise[kind]
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	m.uv1_scale = scl


# ---------------------------------------------------------------- transform stack

func push(t: Transform3D) -> PropMesh:
	_stack.push_back(xf)
	xf = xf * t
	return self


func push_at(pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> PropMesh:
	return push(Transform3D(Basis.from_euler(rot).scaled(scl), pos))


func pop() -> void:
	xf = _stack.pop_back()


static func T(pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> Transform3D:
	return Transform3D(Basis.from_euler(rot).scaled(scl), pos)


# ---------------------------------------------------------------- low level

func _arr(slot: String) -> Array:
	if not _slots.has(slot):
		_slots[slot] = [[], [], []]     # plain Arrays while building (packed ones would copy on every append)
	return _slots[slot]


## One triangle in local space, a b c counter-clockwise seen from the front (outside).
## Godot's front faces are clockwise, so they are written c b a.
func tri(slot: String, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, cl := Color(-1, 0, 0)) -> void:
	var s := _arr(slot)
	var cc := col if cl.r < 0.0 else cl
	var nb_ := xf.basis.inverse().transposed()
	var v: Array = s[0]
	var n: Array = s[1]
	var k: Array = s[2]
	# the drawn side is the one the normals point to, whichever way round the corners came
	# (every lathe, pipe and ball used to be inside out: tests/prop_faces_test.gd)
	var face := (b - a).cross(c - a).dot(na + nb + nc)
	var keep := face < 0.0 if absf(face) > 1e-12 else false
	if keep != (xf.basis.determinant() < 0.0):
		v.append_array([xf * a, xf * b, xf * c])
		n.append_array([(nb_ * na).normalized(), (nb_ * nb).normalized(), (nb_ * nc).normalized()])
	else:
		v.append_array([xf * c, xf * b, xf * a])
		n.append_array([(nb_ * nc).normalized(), (nb_ * nb).normalized(), (nb_ * na).normalized()])
	k.append_array([cc, cc, cc])


## A truncated pyramid (ingot, plinth, hopper): bottom rectangle `bot` (x, z), top `top`,
## height h, base centred at pos. Flat-shaded, closed.
func frustum(slot: String, bot: Vector2, top: Vector2, h: float, pos := Vector3.ZERO, cl := Color(-1, 0, 0)) -> void:
	var b := bot * 0.5
	var t := top * 0.5
	var B := [pos + Vector3(-b.x, 0, -b.y), pos + Vector3(b.x, 0, -b.y), pos + Vector3(b.x, 0, b.y), pos + Vector3(-b.x, 0, b.y)]
	var T := [pos + Vector3(-t.x, h, -t.y), pos + Vector3(t.x, h, -t.y), pos + Vector3(t.x, h, t.y), pos + Vector3(-t.x, h, t.y)]
	quad(slot, T[0], T[3], T[2], T[1], cl)
	quad(slot, B[0], B[1], B[2], B[3], cl)
	quad(slot, B[3], B[2], T[2], T[3], cl)
	quad(slot, B[1], B[0], T[0], T[1], cl)
	quad(slot, B[2], B[1], T[1], T[2], cl)
	quad(slot, B[0], B[3], T[3], T[0], cl)


## Flat quad a b c d (counter-clockwise from the front).
func quad(slot: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, cl := Color(-1, 0, 0)) -> void:
	var nrm := (b - a).cross(c - a)
	if nrm.length_squared() < 1e-12:
		nrm = (c - a).cross(d - a)
	nrm = nrm.normalized()
	tri(slot, a, b, c, nrm, nrm, nrm, cl)
	tri(slot, a, c, d, nrm, nrm, nrm, cl)


# ---------------------------------------------------------------- primitives

## Box centred on `pos` with chamfered edges (bevel in metres; 0 = sharp). Flat-shaded:
## the 45-degree chamfers catch the light along every edge.
func box(slot: String, size: Vector3, pos := Vector3.ZERO, bevel := 0.0, rot := Vector3.ZERO, cl := Color(-1, 0, 0)) -> void:
	var h := size * 0.5
	var mh := minf(h.x, minf(h.y, h.z))
	if bevel <= 0.0 and soft > 0.0 and mh > 0.008:
		bevel = minf(soft, mh * 0.4)
	elif bevel > 0.0 and round_k != 1.0:
		bevel = maxf(bevel, minf(bevel * round_k, mh * 0.45))
	var b := minf(bevel, mh * 0.95)
	push_at(pos, rot)
	if b <= 0.0005:
		var p := [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
			Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]
		quad(slot, p[4], p[5], p[6], p[7], cl)   # +z
		quad(slot, p[1], p[0], p[3], p[2], cl)   # -z
		quad(slot, p[5], p[1], p[2], p[6], cl)   # +x
		quad(slot, p[0], p[4], p[7], p[3], cl)   # -x
		quad(slot, p[7], p[6], p[2], p[3], cl)   # +y
		quad(slot, p[0], p[1], p[5], p[4], cl)   # -y
		pop()
		return
	var i := h - Vector3(b, b, b)     # inner half extents
	# faces
	for ax in 3:
		for sg in [-1.0, 1.0]:
			var u := (ax + 1) % 3
			var w := (ax + 2) % 3
			var pts: Array = []
			for k in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var v := Vector3.ZERO
				v[ax] = h[ax] * sg
				v[u] = i[u] * k[0]
				v[w] = i[w] * k[1]
				pts.append(v)
			if sg > 0:
				quad(slot, pts[0], pts[1], pts[2], pts[3], cl)
			else:
				quad(slot, pts[3], pts[2], pts[1], pts[0], cl)
	# edges: between axis a (sign sa) and axis c (sign sc), running along axis e
	for e in 3:
		var a := (e + 1) % 3
		var c := (e + 2) % 3
		for sa in [-1.0, 1.0]:
			for sc in [-1.0, 1.0]:
				var p := []
				for se in [-1.0, 1.0]:
					var v1 := Vector3.ZERO
					v1[e] = i[e] * se
					v1[a] = h[a] * sa
					v1[c] = i[c] * sc
					var v2 := Vector3.ZERO
					v2[e] = i[e] * se
					v2[a] = i[a] * sa
					v2[c] = h[c] * sc
					p.append([v1, v2])
				var q0: Vector3 = p[0][0]
				var q1: Vector3 = p[1][0]
				var q2: Vector3 = p[1][1]
				var q3: Vector3 = p[0][1]
				var out := Vector3.ZERO
				out[a] = sa
				out[c] = sc
				var nrm := (q1 - q0).cross(q2 - q0)
				if nrm.dot(out) >= 0.0:
					quad(slot, q0, q1, q2, q3, cl)
				else:
					quad(slot, q3, q2, q1, q0, cl)
	# corners
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var a1 := Vector3(h.x * sx, i.y * sy, i.z * sz)
				var a2 := Vector3(i.x * sx, h.y * sy, i.z * sz)
				var a3 := Vector3(i.x * sx, i.y * sy, h.z * sz)
				var out := Vector3(sx, sy, sz)
				var nrm := (a2 - a1).cross(a3 - a1).normalized()
				if nrm.dot(out) >= 0.0:
					tri(slot, a1, a2, a3, nrm, nrm, nrm, cl)
				else:
					tri(slot, a1, a3, a2, -nrm, -nrm, -nrm, cl)
	pop()


## Surface of revolution around local +Y. `profile`: Vector2(radius, y) points, bottom to
## top. Corners sharper than `smooth_deg` stay hard; caps close automatically when the
## profile starts / ends off the axis (cap = true).
func lathe(slot: String, profile: Array, pos := Vector3.ZERO, segs := 16, smooth_deg := 40.0, rot := Vector3.ZERO,
		cap := true, cl := Color(-1, 0, 0), arc := TAU) -> void:
	push_at(pos, rot)
	var pr: Array = profile.duplicate()
	if cap:
		if pr[0].x > 0.0001:
			pr.insert(0, Vector2(0.0, pr[0].y))
		if pr[-1].x > 0.0001:
			pr.append(Vector2(0.0, pr[-1].y))
	var n := pr.size()
	# per-segment 2D normals (outward: r up when going upward... rotate the tangent)
	var seg_n: Array = []
	for k in n - 1:
		var t: Vector2 = (pr[k + 1] - pr[k])
		if t.length_squared() < 1e-12:
			t = Vector2(0, 1)
		t = t.normalized()
		seg_n.append(Vector2(t.y, -t.x))      # (dr, dy) -> outward normal in (r, y)
	var cos_lim := cos(deg_to_rad(smooth_deg))
	var full := is_equal_approx(arc, TAU)
	for k in n - 1:
		var n0: Vector2 = seg_n[k]
		var n1: Vector2 = seg_n[k]
		if k > 0 and (seg_n[k - 1] as Vector2).dot(seg_n[k]) > cos_lim:
			n0 = ((seg_n[k - 1] as Vector2) + seg_n[k]).normalized()
		if k < n - 2 and (seg_n[k + 1] as Vector2).dot(seg_n[k]) > cos_lim:
			n1 = ((seg_n[k + 1] as Vector2) + seg_n[k]).normalized()
		var p0: Vector2 = pr[k]
		var p1: Vector2 = pr[k + 1]
		for s in segs:
			var a0 := arc * s / segs
			var a1 := arc * (s + 1) / segs
			if full and s == segs - 1:
				a1 = 0.0
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var v00 := d0 * p0.x + Vector3(0, p0.y, 0)
			var v01 := d1 * p0.x + Vector3(0, p0.y, 0)
			var v10 := d0 * p1.x + Vector3(0, p1.y, 0)
			var v11 := d1 * p1.x + Vector3(0, p1.y, 0)
			var m00 := d0 * n0.x + Vector3(0, n0.y, 0)
			var m01 := d1 * n0.x + Vector3(0, n0.y, 0)
			var m10 := d0 * n1.x + Vector3(0, n1.y, 0)
			var m11 := d1 * n1.x + Vector3(0, n1.y, 0)
			# (angle grows from +x towards +z: seen from outside that is clockwise, so the
			# counter-clockwise order is v00, v10, v11 / v00, v11, v01 mirrored)
			if p0.x > 0.00001:
				tri(slot, v00, v01, v11, m00, m01, m11, cl)
			if p1.x > 0.00001:
				tri(slot, v00, v11, v10, m00, m11, m10, cl)
	pop()


## Cylinder (or cone frustum) standing on local Y, centred on pos.
func cyl(slot: String, r: float, h: float, pos := Vector3.ZERO, segs := 16, rot := Vector3.ZERO, r_top := -1.0,
		cl := Color(-1, 0, 0), bevel := 0.0) -> void:
	var rt := r if r_top < 0.0 else r_top
	var y0 := -h / 2.0
	var y1 := h / 2.0
	if bevel > 0.0:
		var b := minf(bevel, minf(minf(r, rt) * 0.5, h * 0.3))
		lathe(slot, [Vector2(r - b, y0), Vector2(r, y0 + b), Vector2(rt, y1 - b), Vector2(rt - b, y1)], pos, segs, 30.0, rot, true, cl)
	else:
		lathe(slot, [Vector2(r, y0), Vector2(rt, y1)], pos, segs, 30.0, rot, true, cl)


## Cylinder from a to b (pipes, legs, rails, handles).
func tube(slot: String, a: Vector3, b: Vector3, r: float, segs := 10, cl := Color(-1, 0, 0), cap := true) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.0001:
		return
	var y := d / l
	var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	push(Transform3D(Basis(x, y, z), (a + b) / 2.0))
	lathe(slot, [Vector2(r, -l / 2.0), Vector2(r, l / 2.0)], Vector3.ZERO, segs, 30.0, Vector3.ZERO, cap, cl)
	pop()


## A polyline of tubes with rounded joints (bent pipe, rails, wires).
func pipe(slot: String, pts: Array, r: float, segs := 10, cl := Color(-1, 0, 0)) -> void:
	for k in pts.size() - 1:
		tube(slot, pts[k], pts[k + 1], r, segs, cl, k == 0 or k == pts.size() - 2)
		if k > 0:
			sphere(slot, r, pts[k], segs, maxi(segs / 2, 4), cl)


func sphere(slot: String, r: float, pos := Vector3.ZERO, segs := 14, rings := 8, cl := Color(-1, 0, 0), scl := Vector3.ONE) -> void:
	var pr: Array = []
	for k in rings + 1:
		var a := -PI / 2.0 + PI * k / rings
		pr.append(Vector2(cos(a) * r, sin(a) * r))
	pr[0].x = 0.0
	pr[-1].x = 0.0
	push_at(pos, Vector3.ZERO, scl)
	lathe(slot, pr, Vector3.ZERO, segs, 80.0, Vector3.ZERO, false, cl)
	pop()


## Torus around local Y: ring radius R, tube radius r.
func torus(slot: String, R: float, r: float, pos := Vector3.ZERO, segs := 20, sides := 8, rot := Vector3.ZERO, cl := Color(-1, 0, 0)) -> void:
	var pr: Array = []
	for k in sides + 1:
		var a := -PI / 2.0 + TAU * k / sides     # bottom, outside, top, inside, bottom
		pr.append(Vector2(R + cos(a) * r, sin(a) * r))
	lathe(slot, pr, pos, segs, 80.0, rot, false, cl)


## Extruded flat polygon (counter-clockwise points in XY) from z = -depth/2 to +depth/2.
func extrude(slot: String, poly: PackedVector2Array, depth: float, pos := Vector3.ZERO, rot := Vector3.ZERO, cl := Color(-1, 0, 0)) -> void:
	push_at(pos, rot)
	var z := depth / 2.0
	var idx := Geometry2D.triangulate_polygon(poly)
	for k in range(0, idx.size(), 3):
		var a := poly[idx[k]]
		var b := poly[idx[k + 1]]
		var c := poly[idx[k + 2]]
		var A := Vector3(a.x, a.y, z)
		var B := Vector3(b.x, b.y, z)
		var C := Vector3(c.x, c.y, z)
		var nf := (B - A).cross(C - A)
		if nf.z < 0.0:
			var t := B
			B = C
			C = t
		tri(slot, A, B, C, Vector3.BACK, Vector3.BACK, Vector3.BACK, cl)
		tri(slot, Vector3(A.x, A.y, -z), Vector3(C.x, C.y, -z), Vector3(B.x, B.y, -z), Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD, cl)
	var ccw := 0.0
	for k in poly.size():
		var p := poly[k]
		var q := poly[(k + 1) % poly.size()]
		ccw += p.x * q.y - q.x * p.y
	for k in poly.size():
		var p := poly[k]
		var q := poly[(k + 1) % poly.size()]
		if ccw < 0.0:
			var t := p
			p = q
			q = t
		quad(slot, Vector3(p.x, p.y, -z), Vector3(q.x, q.y, -z), Vector3(q.x, q.y, z), Vector3(p.x, p.y, z), cl)
	pop()


## A flat panel facing +Z (screens, labels, paintings): width x height, centred on pos.
func panel(slot: String, w: float, h: float, pos := Vector3.ZERO, rot := Vector3.ZERO, cl := Color(-1, 0, 0)) -> void:
	push_at(pos, rot)
	quad(slot, Vector3(-w / 2, -h / 2, 0), Vector3(w / 2, -h / 2, 0), Vector3(w / 2, h / 2, 0), Vector3(-w / 2, h / 2, 0), cl)
	pop()


# ---------------------------------------------------------------- output

func is_empty() -> bool:
	return _slots.is_empty() and _mdl.is_empty()


func tri_count() -> int:
	var n := 0
	for s in _slots.values():
		n += (s[0] as Array).size() / 3
	for g in _mdl.values():
		n += (g["i"] as PackedInt32Array).size() / 3
	return n


# ---------------------------------------------------------------- models

## A scanned model (PropModels, assets/models/) placed under the transform stack: centred
## at `pos`, standing on it, `size` metres high (or wide / deep / largest: fit "w" "d" "max"),
## its albedo tinted to the palette. Same model + tint in one prop = one surface.
func model(name: String, pos := Vector3.ZERO, rot := Vector3.ZERO, size := 1.0, how := "h", tint := Color.WHITE,
		rough := -1.0, budget := PropModels.BUDGET) -> void:
	var src := PropModels.source(name, budget)
	if src.is_empty():
		return
	var t := xf * Transform3D(Basis.from_euler(rot), pos) * PropModels.fit(src, size, how)
	var nb := t.basis.inverse().transposed()
	var flip := t.basis.determinant() < 0.0
	for s in src["surfs"]:
		var arr: Array = s[0]
		var mat := PropModels.material(s[1], tint, rough)
		var key := mat.get_instance_id()
		if not _mdl.has(key):
			_mdl[key] = {"mat": mat, "v": PackedVector3Array(), "n": PackedVector3Array(), "t": PackedFloat32Array(),
				"uv": PackedVector2Array(), "i": PackedInt32Array()}
		var g: Dictionary = _mdl[key]
		var base: int = (g["v"] as PackedVector3Array).size()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var uv = arr[Mesh.ARRAY_TEX_UV]
		var tg = arr[Mesh.ARRAY_TANGENT]
		var gv: PackedVector3Array = g["v"]
		var gn: PackedVector3Array = g["n"]
		var gt: PackedFloat32Array = g["t"]
		var guv: PackedVector2Array = g["uv"]
		var gi: PackedInt32Array = g["i"]
		for k in v.size():
			gv.append(t * v[k])
			gn.append((nb * n[k]).normalized())
			if uv is PackedVector2Array and k < (uv as PackedVector2Array).size():
				guv.append(uv[k])
			else:
				guv.append(Vector2.ZERO)
			if tg is PackedFloat32Array and (tg as PackedFloat32Array).size() >= (k + 1) * 4:
				var a := (t.basis * Vector3(tg[k * 4], tg[k * 4 + 1], tg[k * 4 + 2])).normalized()
				gt.append_array([a.x, a.y, a.z, -tg[k * 4 + 3] if flip else tg[k * 4 + 3]])
			else:
				gt.append_array([1.0, 0.0, 0.0, 1.0])
		var idx = arr[Mesh.ARRAY_INDEX]
		if not (idx is PackedInt32Array) or (idx as PackedInt32Array).is_empty():
			idx = PackedInt32Array(range(v.size()))
		var ii: PackedInt32Array = idx
		for k in range(0, ii.size(), 3):
			if flip:
				gi.append_array([base + ii[k], base + ii[k + 2], base + ii[k + 1]])
			else:
				gi.append_array([base + ii[k], base + ii[k + 1], base + ii[k + 2]])
		g["v"] = gv
		g["n"] = gn
		g["t"] = gt
		g["uv"] = guv
		g["i"] = gi


func commit() -> ArrayMesh:
	var m := ArrayMesh.new()
	var names := _slots.keys()
	names.sort()
	for slot in names:
		var s: Array = _slots[slot]
		if (s[0] as Array).is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(s[0])
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(s[1])
		arrays[Mesh.ARRAY_COLOR] = PackedColorArray(s[2])
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		m.surface_set_material(m.get_surface_count() - 1, mat(slot))
		m.surface_set_name(m.get_surface_count() - 1, slot)
	for g in _mdl.values():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g["v"]
		arrays[Mesh.ARRAY_NORMAL] = g["n"]
		arrays[Mesh.ARRAY_TANGENT] = g["t"]
		arrays[Mesh.ARRAY_TEX_UV] = g["uv"]
		arrays[Mesh.ARRAY_INDEX] = g["i"]
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		m.surface_set_material(m.get_surface_count() - 1, g["mat"])
		m.surface_set_name(m.get_surface_count() - 1, "model")
	return m
