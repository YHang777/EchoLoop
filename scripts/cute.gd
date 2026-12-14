class_name Cute
extends RefCounted
## Character and prop building blocks.
##
## Characters are the chibi crew of the first edition, refined into designer-toy
## figures: non-human egg bodies, satin "vinyl" shading with a soft fresnel rim (no ink
## outlines), glossy eyes with one crisp highlight, blinks, look-around and moods.
##   thief - striped egg in the player's colour: mask band with knotted tails, big eyes,
##           ribbed knit beanie with a small pompom, earpiece, floating mittens,
##           two-tone sneakers, a "$" loot sack on the back while carrying the money
##   guard - round navy guard: peaked cap, badge, belt, walkie-talkie, flashlight
##   ghost - the same thief, washed out, self-lit and wrapped in a hologram shell
## Models are built in the first edition's units and scaled up uniformly (THIEF_SCALE /
## GUARD_SCALE) to sit in the adult-scale world seen from the 1.62 m first-person eye.
## First-person view: fp_mitt() floating mittens and an fp_belly() body hint.
##
## Meshes and materials are cached and shared (one per parameter set); tiny parts get
## fewer segments. Props use plain PBR via pbr() / toon().

const THIEF_SCALE := 1.0     # the first edition's size: 1.29 m to the pompom, small and round
const GUARD_SCALE := 0.72    # 2.1 m model -> ~1.5 m: a bit bigger than the crew, not towering

const STRIPES := """
shader_type spatial;
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 stripe_col : source_color = vec4(1.0);
uniform float stripes = 0.0;
uniform float roughness = 0.6;
uniform float metallic = 0.0;
varying vec3 lpos;
void vertex() { lpos = VERTEX; }
void fragment() {
	ALBEDO = mix(albedo.rgb, stripe_col.rgb, step(0.5, fract((lpos.y + lpos.x) * stripes)));
	ROUGHNESS = roughness;
	METALLIC = metallic;
}
"""

## Character "vinyl": satin PBR, anti-aliased horizontal stripes or vertical knit ribs,
## slightly rougher stripes, a soft fresnel glow + a little self-light so figures read
## in dark rooms.
const SATIN := """
shader_type spatial;
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 stripe_col : source_color = vec4(1.0);
uniform float stripes = 0.0;
uniform float ribs = 0.0;
uniform float rough = 0.5;
uniform float spec = 0.5;
uniform float rim_glow = 0.3;
uniform float lift = 0.05;
instance uniform float fade = 1.0;   // < 1: screen-door dither (crew close to / in front of a camera)
varying vec3 lpos;
void vertex() { lpos = VERTEX; }
float bayer4(vec2 p) {
	int i = int(mod(p.x, 4.0)) + int(mod(p.y, 4.0)) * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}
float band(float x) {
	float w = max(fwidth(x), 0.001);
	float d = abs(fract(x) - 0.75);
	return 1.0 - smoothstep(0.25 - w, 0.25 + w, d);
}
void fragment() {
	if (fade < 0.999 && fade <= bayer4(FRAGCOORD.xy)) {
		discard;
	}
	vec3 c = albedo.rgb;
	float r = rough;
	if (stripes > 0.0) {
		float k = band(lpos.y * stripes);
		c = mix(c, stripe_col.rgb, k);
		r += 0.12 * k;
	}
	if (ribs > 0.0) {
		float k = band(atan(lpos.x, lpos.z) / 6.2831853 * ribs);
		c = mix(c, stripe_col.rgb, k);
		r += 0.1 * k;
	}
	ALBEDO = c;
	ROUGHNESS = clamp(r, 0.05, 1.0);
	SPECULAR = spec;
	RIM = 0.25;
	RIM_TINT = 0.4;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = c * (lift + fres * rim_glow);
}
"""

## Ghost hologram shell: additive fresnel glow, fine scan lines and a rising band.
const HOLO := """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_add, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.4, 0.75, 1.0, 1.0);
uniform float seed = 0.0;
instance uniform float fade = 1.0;
void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float lines = 0.75 + 0.25 * sin(wp.y * 140.0 - TIME * 6.0);
	float sweep = exp(-pow((fract(wp.y * 0.4 - TIME * 0.3 + seed) - 0.5) * 14.0, 2.0));
	ALBEDO = tint.rgb * (0.03 + fres * 1.0 + sweep * 0.25) * lines * fade;
}
"""

static var _meshes := {}
static var _mats := {}
static var _stripe_shader: Shader
static var _holo_shader: Shader


# ---------------------------------------------------------------- materials

## Plain PBR material, cached by its parameters (shared between all users).
static func pbr(col: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var key := ["pbr", col, snappedf(rough, 0.01), snappedf(metal, 0.01)]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	_mats[key] = m
	return m


## Compatibility wrapper used by the props: a clean PBR surface (no toon ramp, no
## ink outline). `gloss` 0..1 maps to roughness; stripes use a small shared shader.
static func toon(col: Color, stripe := Color.WHITE, stripes := 0.0, gloss := 0.4, _outline := true) -> Material:
	var rough := clampf(0.92 - gloss * 0.7, 0.2, 0.95)
	var metal := 0.6 if gloss > 0.85 else 0.0
	if stripes <= 0.0:
		return pbr(col, rough, metal)
	var key := ["stripe", col, stripe, stripes, rough]
	if _mats.has(key):
		return _mats[key]
	if _stripe_shader == null:
		_stripe_shader = Shader.new()
		_stripe_shader.code = STRIPES
	var m := ShaderMaterial.new()
	m.shader = _stripe_shader
	m.set_shader_parameter("albedo", col)
	m.set_shader_parameter("stripe_col", stripe)
	m.set_shader_parameter("stripes", stripes)
	m.set_shader_parameter("roughness", rough)
	_mats[key] = m
	return m


## Ghost hologram shell material (cached per colour / seed).
static func holo(col: Color, seed := 0.0) -> ShaderMaterial:
	var key := ["holo", col, snappedf(seed, 0.01)]
	if _mats.has(key):
		return _mats[key]
	if _holo_shader == null:
		_holo_shader = Shader.new()
		_holo_shader.code = HOLO
	var m := ShaderMaterial.new()
	m.shader = _holo_shader
	m.set_shader_parameter("tint", col.lerp(Gfx.GHOST_TINT, 0.35))
	m.set_shader_parameter("seed", seed)
	_mats[key] = m
	return m


static var _satin_shader: Shader


## Character satin material (cached). `stripes`: horizontal stripes per metre of mesh
## height; `ribs`: vertical knit ribs around the Y axis.
static func satin(col: Color, rough := 0.5, stripe := Color.WHITE, stripes := 0.0, ribs := 0.0,
		lift := 0.05, rim_glow := 0.3, spec := 0.5) -> ShaderMaterial:
	var key := ["satin", col, snappedf(rough, 0.01), stripe, snappedf(stripes, 0.01), snappedf(ribs, 0.1),
		snappedf(lift, 0.001), snappedf(rim_glow, 0.01), snappedf(spec, 0.01)]
	if _mats.has(key):
		return _mats[key]
	if _satin_shader == null:
		_satin_shader = Shader.new()
		_satin_shader.code = SATIN
	var m := ShaderMaterial.new()
	m.shader = _satin_shader
	m.set_shader_parameter("albedo", col)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("stripe_col", stripe)
	m.set_shader_parameter("stripes", stripes)
	m.set_shader_parameter("ribs", ribs)
	m.set_shader_parameter("lift", lift)
	m.set_shader_parameter("rim_glow", rim_glow)
	m.set_shader_parameter("spec", spec)
	_mats[key] = m
	return m


static var _top_shader: Shader


## The same satin, drawn over the world (first-person mittens and belly): a wall right
## in front of your face can't slice through your own body. Cached per material.
static func on_top(m: ShaderMaterial) -> ShaderMaterial:
	var key := ["top", m.get_instance_id()]
	if _mats.has(key):
		return _mats[key]
	if _top_shader == null:
		_top_shader = Shader.new()
		_top_shader.code = SATIN.replace("shader_type spatial;", "shader_type spatial;\nrender_mode depth_test_disabled;") \
			.replace("ALBEDO = c;", "ALBEDO = c;\n\tALPHA = 1.0;")
	var t := m.duplicate() as ShaderMaterial
	t.shader = _top_shader
	t.render_priority = 10
	_mats[key] = t
	return t


# ---------------------------------------------------------------- shared meshes

static func _seg(r: float) -> int:
	return 8 if r < 0.04 else (12 if r < 0.12 else (16 if r < 0.3 else 24))


static func sphere(r: float) -> SphereMesh:
	var key := ["s", snappedf(r, 0.001)]
	if not _meshes.has(key):
		var s := SphereMesh.new()
		s.radius = r
		s.height = r * 2.0
		s.radial_segments = _seg(r)
		s.rings = maxi(_seg(r) / 2, 4)
		_meshes[key] = s
	return _meshes[key]


static func cyl(r: float, h: float, rb := -1.0) -> CylinderMesh:
	var key := ["c", snappedf(r, 0.001), snappedf(h, 0.001), snappedf(rb, 0.001)]
	if not _meshes.has(key):
		var c := CylinderMesh.new()
		c.top_radius = r
		c.bottom_radius = r if rb < 0.0 else rb
		c.height = h
		c.radial_segments = _seg(maxf(r, rb))
		c.rings = 1
		_meshes[key] = c
	return _meshes[key]


static func capsule(r: float, h: float) -> CapsuleMesh:
	var key := ["p", snappedf(r, 0.001), snappedf(h, 0.001)]
	if not _meshes.has(key):
		var c := CapsuleMesh.new()
		c.radius = r
		c.height = maxf(h, r * 2.0)
		c.radial_segments = _seg(r) + 4
		c.rings = 4
		_meshes[key] = c
	return _meshes[key]


static func box(size: Vector3) -> BoxMesh:
	var key := ["b", size.snappedf(0.001)]
	if not _meshes.has(key):
		var b := BoxMesh.new()
		b.size = size
		_meshes[key] = b
	return _meshes[key]


static func torus(inner: float, outer: float) -> TorusMesh:
	var key := ["t", snappedf(inner, 0.001), snappedf(outer, 0.001)]
	if not _meshes.has(key):
		var t := TorusMesh.new()
		t.inner_radius = inner
		t.outer_radius = outer
		t.rings = 16
		t.ring_segments = 8
		_meshes[key] = t
	return _meshes[key]


static func _mi(mesh: Mesh, mat: Material, parent: Node3D, pos: Vector3, scl := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _joint(parent: Node3D, pos: Vector3) -> Node3D:
	var j := Node3D.new()
	j.position = pos
	parent.add_child(j)
	return j


# ---------------------------------------------------------------- character materials

## Stylised satin/vinyl surface with a soft fresnel rim, so figures pop from the
## background in dim rooms. Cached by parameters.
static func vinyl(col: Color, rough := 0.55, rim := 0.4) -> StandardMaterial3D:
	var key := ["vinyl", col, snappedf(rough, 0.01), snappedf(rim, 0.01)]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.rim_enabled = true
	m.rim = rim
	m.rim_tint = 0.55
	_mats[key] = m
	return m


## Self-lit eye / visor light.
static func eye_mat(col: Color, energy := 1.4) -> StandardMaterial3D:
	var key := ["eye", col, snappedf(energy, 0.01)]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.2
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	_mats[key] = m
	return m


# ---------------------------------------------------------------- characters

const CREAM := Color(0.96, 0.94, 0.88)
const INK := Color(0.07, 0.065, 0.09)


## Character sphere: rounder than the prop spheres (these are the stars of the show).
static func csphere(r: float) -> SphereMesh:
	var seg := 40 if r >= 0.3 else (28 if r >= 0.08 else (16 if r >= 0.02 else 10))
	var key := ["cs", snappedf(r, 0.001), seg]
	if not _meshes.has(key):
		var s := SphereMesh.new()
		s.radius = r
		s.height = r * 2.0
		s.radial_segments = seg
		s.rings = seg / 2
		_meshes[key] = s
	return _meshes[key]


static func _thief_palette(col: Color, ghost: bool) -> Dictionary:
	var base := col.lerp(Gfx.GHOST_TINT, 0.45).lightened(0.15) if ghost else col
	var lift := 0.4 if ghost else 0.05
	return {
		"body": satin(base, 0.5, CREAM, 6.5, 0.0, lift),
		"band": satin(Color(0.15, 0.15, 0.19), 0.3, Color.WHITE, 0.0, 0.0, lift, 0.35, 0.6),
		"white": satin(Color(0.97, 0.97, 0.98), 0.12, Color.WHITE, 0.0, 0.0, maxf(lift, 0.16), 0.1, 0.7),
		"ink": satin(INK, 0.08, Color.WHITE, 0.0, 0.0, 0.0, 0.15, 0.8),
		"glint": eye_mat(Color.WHITE, 2.2),
		"hat": satin(base.darkened(0.2), 0.75, base.darkened(0.3), 0.0, 40.0, lift),
		"cuff": satin(CREAM, 0.75, CREAM.darkened(0.1), 0.0, 56.0, lift),
		"pom": satin(CREAM, 0.9, Color.WHITE, 0.0, 0.0, lift),
		"mitt": satin(Color(0.97, 0.96, 0.94), 0.5, Color.WHITE, 0.0, 0.0, lift + 0.03),
		"shoe": satin(Color(0.22, 0.22, 0.27), 0.42, Color.WHITE, 0.0, 0.0, lift),
		"sole": satin(CREAM, 0.65, Color.WHITE, 0.0, 0.0, lift),
		"bag": satin(Color(0.68, 0.54, 0.34), 0.85, Color.WHITE, 0.0, 0.0, lift),
		"led": eye_mat(col.lerp(Color.WHITE, 0.25), 3.0),
	}


## Returns a dictionary of parts so the game can animate them. Forward is -Z.
static func thief(col: Color, ghost: bool) -> Dictionary:
	var root := Node3D.new()
	var model := _joint(root, Vector3.ZERO)
	model.scale = Vector3.ONE * THIEF_SCALE
	var pivot := _joint(model, Vector3.ZERO)       # squash & stretch around the feet
	var m := _thief_palette(col, ghost)
	var seed := fmod(col.h * 7.0, 1.0)
	if ghost:
		var shell := holo(col, seed)
		_mi(csphere(0.52), shell, pivot, Vector3(0, 0.66, 0), Vector3(1.05, 1.25, 1.05))
		var tail := _mi(cyl(0.3, 0.35, 0.02), shell, pivot, Vector3(0, 0.12, 0))
		tail.name = "tail"
	var body := _mi(csphere(0.42), m["body"], pivot, Vector3(0, 0.56, 0), Vector3(1.0, 1.12, 0.95))
	# robber mask band (follows the egg's oval section), knotted at the back with two tails
	_mi(cyl(0.378, 0.13, 0.42), m["band"], pivot, Vector3(0, 0.745, 0), Vector3(1.0, 1, 0.955))
	_mi(csphere(0.04), m["band"], pivot, Vector3(0, 0.75, 0.39), Vector3(1.3, 1, 0.7))
	var tails: Array = []
	for sx in [-1.0, 1.0]:
		var tl := _joint(pivot, Vector3(0.04 * sx, 0.75, 0.385))
		_mi(capsule(0.022, 0.13), m["band"], tl, Vector3(0, -0.05, 0), Vector3(1.7, 1, 0.45))
		tl.rotation = Vector3(-0.5, 0, 0.85 * sx)
		tails.append(tl)
	# glossy eyes with one crisp highlight (the pupils move: look-around, moods)
	var eyes: Array = []
	var pupils: Array = []
	for x in [-0.14, 0.14]:
		var eye := _joint(pivot, Vector3(x, 0.75, -0.335))
		_mi(csphere(0.105), m["white"], eye, Vector3.ZERO, Vector3(1, 1.1, 0.62))
		var pupil := _joint(eye, Vector3(0, -0.005, -0.052))
		_mi(csphere(0.062), m["ink"], pupil, Vector3.ZERO, Vector3(1, 1.15, 0.55))
		_mi(csphere(0.019), m["glint"], pupil, Vector3(0.022, 0.032, -0.03))
		eyes.append(eye)
		pupils.append(pupil)
	# a small sly smile; an "o" only when startled
	var smirk := _mi(capsule(0.011, 0.07), m["ink"], pivot, Vector3(0.03, 0.585, -0.393), Vector3(1, 1, 0.6),
		Vector3(0, 0, PI / 2 + 0.22))
	var mouth := _mi(torus(0.022, 0.04), m["ink"], pivot, Vector3(0, 0.56, -0.39), Vector3(1, 0.8, 1), Vector3(PI / 2, 0, 0))
	mouth.visible = false
	# ribbed knit beanie, worn a little back, small pompom
	var hat := _joint(pivot, Vector3(0, 0.93, 0.02))
	hat.rotation.x = 0.1
	_mi(csphere(0.33), m["hat"], hat, Vector3(0, 0.05, 0), Vector3(1, 0.62, 1))
	_mi(cyl(0.345, 0.09), m["cuff"], hat, Vector3.ZERO)
	var pom := _mi(csphere(0.065), m["pom"], hat, Vector3(0, 0.26, 0.01))
	# earpiece with a status light
	_mi(csphere(0.055), m["shoe"], pivot, Vector3(0.405, 0.77, 0.02), Vector3(0.55, 1, 0.9))
	_mi(csphere(0.014), m["led"], pivot, Vector3(0.434, 0.79, 0.0))
	# floating mittens with a thumb
	var hands: Array = []
	for sx in [-1.0, 1.0]:
		var h := _joint(pivot, Vector3(0.45 * sx, 0.47, 0))
		_mi(csphere(0.095), m["mitt"], h, Vector3.ZERO, Vector3(0.9, 1.05, 0.88))
		_mi(csphere(0.042), m["mitt"], h, Vector3(-0.05 * sx, 0.035, -0.06), Vector3(1, 1.2, 1))
		hands.append(h)
	# two-tone sneakers
	var feet: Array = []
	for x in [-0.16, 0.16]:
		var f := _joint(model, Vector3(x, 0.06, -0.03))
		_mi(csphere(0.11), m["shoe"], f, Vector3(0, 0.012, 0), Vector3(1, 0.62, 1.4))
		_mi(csphere(0.112), m["sole"], f, Vector3(0, -0.028, 0), Vector3(1.04, 0.3, 1.43))
		feet.append(f)
	# loot sack on the back (shown while carrying loot)
	var bag := _joint(pivot, Vector3(0, 0.62, 0.42))
	_mi(csphere(0.26), m["bag"], bag, Vector3.ZERO, Vector3(1, 0.9, 0.8))
	_mi(cyl(0.07, 0.1, 0.1), m["bag"], bag, Vector3(0, 0.25, 0))
	var sign := Label3D.new()
	sign.text = "$"
	sign.font = Gfx.bold()
	sign.font_size = 72
	sign.pixel_size = 0.004
	sign.modulate = Color(0.35, 0.22, 0.05)
	sign.position = Vector3(0, 0, 0.21)
	sign.rotation.y = PI
	bag.add_child(sign)
	bag.visible = false
	if ghost:
		for f in feet:
			f.visible = false
	return {"root": root, "model": model, "pivot": pivot, "body": body, "eyes": eyes, "pupils": pupils,
		"mouth": mouth, "smirk": smirk, "hands": hands, "feet": feet, "bag": bag, "pom": pom, "hat": hat,
		"tails": tails, "phase": 0.0, "amp": 0.0, "alert_k": 0.0, "ghost": ghost}


## Round navy security guard: peaked cap, badge, belt, walkie-talkie (left hand),
## flashlight (right hand: the spot light hangs off "rhand"). Relaxed half-lidded eyes
## that open wide when suspicious.
static func guard() -> Dictionary:
	var root := Node3D.new()
	var model := _joint(root, Vector3.ZERO)
	model.scale = Vector3.ONE * GUARD_SCALE
	var pivot := _joint(model, Vector3.ZERO)
	var uni := satin(Color(0.3, 0.38, 0.68), 0.55, Color.WHITE, 0.0, 0.0, 0.06)
	var dark := satin(Color(0.11, 0.11, 0.14), 0.32, Color.WHITE, 0.0, 0.0, 0.05, 0.3, 0.6)
	var skin := satin(Color(0.98, 0.78, 0.64), 0.55, Color.WHITE, 0.0, 0.0, 0.06)
	var gold := pbr(Color(1.0, 0.78, 0.3), 0.28, 0.85)
	var ink := satin(INK, 0.08, Color.WHITE, 0.0, 0.0, 0.0, 0.15, 0.8)
	var brown := satin(Color(0.33, 0.2, 0.12), 0.7)
	_mi(csphere(0.55), uni, pivot, Vector3(0, 0.78, 0), Vector3(1.0, 1.15, 0.92))
	_mi(cyl(0.56, 0.09), dark, pivot, Vector3(0, 0.6, 0), Vector3(1, 1, 0.93))
	_mi(box(Vector3(0.1, 0.065, 0.02)), gold, pivot, Vector3(0, 0.6, -0.525))
	_mi(csphere(0.07), gold, pivot, Vector3(-0.2, 1.05, -0.425), Vector3(1, 1.1, 0.4))
	var head := _joint(pivot, Vector3(0, 1.5, -0.02))
	_mi(csphere(0.34), skin, head, Vector3.ZERO)
	for x in [-0.33, 0.33]:
		_mi(csphere(0.07), skin, head, Vector3(x, 0.0, 0.0), Vector3(0.5, 1, 0.8))
	var eyes: Array = []
	var lids: Array = []
	for x in [-0.12, 0.12]:
		var eye := _joint(head, Vector3(x, 0.04, -0.3))
		_mi(csphere(0.055), ink, eye, Vector3.ZERO, Vector3(0.9, 1.15, 0.5))
		_mi(csphere(0.014), eye_mat(Color.WHITE, 2.2), eye, Vector3(0.016, 0.022, -0.024))
		eyes.append(eye)
		lids.append(_mi(csphere(0.066), skin, head, Vector3(x, 0.1, -0.3), Vector3(1.15, 0.62, 0.62)))
	_mi(csphere(0.055), satin(Color(0.95, 0.7, 0.57), 0.55), head, Vector3(0, -0.03, -0.335))
	_mi(capsule(0.02, 0.12), brown, head, Vector3(0, -0.092, -0.32), Vector3(1, 1, 0.7), Vector3(0, 0, PI / 2))
	# peaked cap
	_mi(cyl(0.3, 0.2, 0.33), uni, head, Vector3(0, 0.3, 0))
	_mi(cyl(0.336, 0.045), dark, head, Vector3(0, 0.215, 0))
	_mi(cyl(0.36, 0.025), dark, head, Vector3(0, 0.2, -0.06), Vector3(1, 1, 1.15))
	_mi(csphere(0.055), gold, head, Vector3(0, 0.33, -0.315), Vector3(1, 1.1, 0.4))
	# left hand: walkie-talkie; right hand: flashlight
	var lhand := _joint(pivot, Vector3(-0.58, 0.75, -0.15))
	_mi(csphere(0.11), skin, lhand, Vector3.ZERO)
	var radio := _joint(lhand, Vector3(0.02, 0.06, -0.09))
	_mi(capsule(0.04, 0.17), dark, radio, Vector3.ZERO, Vector3(1.1, 1, 0.75))
	_mi(cyl(0.008, 0.09), dark, radio, Vector3(0.02, 0.12, 0))
	_mi(csphere(0.012), eye_mat(Color(0.4, 1.0, 0.5), 3.0), radio, Vector3(-0.02, 0.06, -0.03))
	var rhand := _joint(pivot, Vector3(0.58, 0.85, -0.2))
	_mi(csphere(0.11), skin, rhand, Vector3.ZERO)
	_mi(cyl(0.05, 0.3), dark, rhand, Vector3(0, 0, -0.12), Vector3.ONE, Vector3(PI / 2, 0, 0))
	_mi(cyl(0.062, 0.06, 0.05), satin(Color(0.75, 0.77, 0.8), 0.25), rhand, Vector3(0, 0, -0.27), Vector3.ONE, Vector3(PI / 2, 0, 0))
	_mi(cyl(0.052, 0.01), Heist3D.glow_mat(Color(1.0, 0.95, 0.8), 4.0), rhand, Vector3(0, 0, -0.302), Vector3.ONE, Vector3(PI / 2, 0, 0))
	var feet: Array = []
	for x in [-0.2, 0.2]:
		var f := _joint(model, Vector3(x, 0.07, -0.04))
		_mi(csphere(0.13), dark, f, Vector3(0, 0.01, 0), Vector3(1, 0.6, 1.4))
		feet.append(f)
	return {"root": root, "model": model, "pivot": pivot, "head": head, "lids": lids, "eyes": eyes, "feet": feet,
		"rhand": rhand, "lhand": lhand, "radio": radio, "donut": radio, "phase": 0.0}


## First-person floating mitten: exactly the crew's third-person mitten (same mesh,
## proportions and thumb), no arm. `side` -1 left / +1 right; the thumb points inward,
## as on the figure. Built at model scale: the caller scales it down to FP_MITT_SCALE.
## Children: "squash" (scaled for squash & stretch) holding the mitten, and "pick", a
## small lock pick (hidden) for the lock-picking pose. A little extra self-light keeps
## it readable in dark rooms.
static func fp_mitt(col: Color, side: float) -> Node3D:
	var root := Node3D.new()
	var sq := _joint(root, Vector3.ZERO)
	sq.name = "squash"
	var mitt := on_top(satin(Color(0.97, 0.96, 0.94), 0.5, Color.WHITE, 0.0, 0.0, 0.09, 0.45))
	_mi(csphere(0.095), mitt, sq, Vector3.ZERO, Vector3(0.9, 1.05, 0.88))
	_mi(csphere(0.042), mitt, sq, Vector3(-0.05 * side, 0.035, -0.06), Vector3(1, 1.2, 1))
	var pick := _joint(sq, Vector3(-0.045 * side, 0.03, -0.09))
	pick.name = "pick"
	pick.rotation = Vector3(-PI / 2 + 0.7, 0.0, 0.5 * side)
	_mi(cyl(0.014, 0.42), on_top(satin(Color(0.86, 0.88, 0.92), 0.18, Color.WHITE, 0.0, 0.0, 0.35, 0.4, 0.9)), pick, Vector3(0, 0.23, 0))
	_mi(csphere(0.022), on_top(satin(Color(0.86, 0.88, 0.92), 0.18, Color.WHITE, 0.0, 0.0, 0.35, 0.4, 0.9)), pick, Vector3(0.012 * side, 0.44, 0))
	_mi(cyl(0.028, 0.08), on_top(satin(col.darkened(0.1), 0.5, Color.WHITE, 0.0, 0.0, 0.1)), pick, Vector3(0, 0.0, 0))
	_mi(csphere(0.03), on_top(satin(col.darkened(0.1), 0.5, Color.WHITE, 0.0, 0.0, 0.1)), pick, Vector3(0, -0.04, 0))
	pick.visible = false
	return root


## First-person hint of your own round striped body along the bottom of the screen
## (the same striped satin as the figure's egg body). Built at model scale.
static func fp_belly(col: Color) -> Node3D:
	var root := Node3D.new()
	var m := _thief_palette(col, false)
	var sq := _joint(root, Vector3.ZERO)
	sq.name = "squash"
	_mi(csphere(0.42), on_top(m["body"]), sq, Vector3.ZERO, Vector3(1.0, 1.12, 0.95))
	return root


# ---------------------------------------------------------------- animation (visual only)

## Hop / squash walk, idle breathing and look-around, blinks and moods. Visual only.
## `alert`: startled (big eyes, hands up, "o" mouth); `cuffed`: hands behind, dizzy eyes;
## `focus`: squinting down (lock-picking); `holding`: mittens forward around an item.
static func animate_thief(c: Dictionary, delta: float, t: float, walking: bool, alert: bool, carrying_loot: bool,
		holding := false, cuffed := false, focus := false) -> void:
	var seed: float = c.get("seed", 0.0)
	c["amp"] = move_toward(float(c["amp"]), 1.0 if walking else 0.0, delta * 6.0)
	c["alert_k"] = move_toward(float(c["alert_k"]), 1.0 if alert and not cuffed else 0.0, delta * 9.0)
	var amp: float = c["amp"]
	var ak: float = c["alert_k"]
	if walking:
		c["phase"] = float(c["phase"]) + delta * 12.0
	else:
		c["phase"] = lerpf(c["phase"], roundf(c["phase"] / PI) * PI, minf(1.0, delta * 8.0))
	var ph: float = c["phase"]
	var s := absf(sin(ph))                       # 0 on the ground .. 1 at the top of a hop
	var land := pow(1.0 - s, 6.0) * amp          # squash right at touchdown
	var breathe := sin(t * 2.2 + seed) * 0.014 * (1.0 - amp)
	var sy := 1.0 + 0.05 * s * amp - 0.09 * land + breathe + 0.04 * ak
	var pivot: Node3D = c["pivot"]
	var hop := 0.1 * pow(s, 0.8) * amp
	if c["ghost"]:
		hop += 0.1 + sin(t * 2.4 + seed) * 0.04  # ghosts float
	pivot.position.y = hop
	pivot.scale = Vector3(1.0 / sqrt(sy), sy, 1.0 / sqrt(sy))
	var look := sin(t * 0.45 + seed * 3.0)
	var idle := (1.0 - amp) * (1.0 - ak)
	var look_k := signf(look) * smoothstep(0.55, 0.95, absf(look)) * idle
	pivot.rotation = Vector3(-0.1 * amp - (0.06 if focus else 0.0), look_k * 0.3,
		sin(ph) * 0.07 * amp + (0.12 if cuffed else 0.0) + 0.02 * sin(t * 0.8 + seed) * idle)
	var feet: Array = c["feet"]
	for i in 2:
		var sw := sin(ph) * (1.0 if i == 0 else -1.0)
		var f: Node3D = feet[i]
		f.position.y = 0.06 + maxf(0.0, sw) * 0.08 * amp
		f.position.z = -0.03 + sw * 0.16 * amp
		f.rotation.x = maxf(0.0, sw) * 0.35 * amp
	var hands: Array = c["hands"]
	for i in 2:
		var sx := -1.0 if i == 0 else 1.0
		var p := Vector3(0.45 * sx, 0.47 + 0.015 * sin(t * 2.2 + seed + i) * (1.0 - amp) - 0.03 * land,
			sin(ph) * 0.14 * amp * sx)
		p.y += 0.25 * ak
		p.x += 0.04 * sx * ak
		if cuffed:
			p = Vector3(0.2 * sx, 0.5, 0.36)
		elif holding:
			p = Vector3(0.3 * sx, 0.58, -0.36)
		elif focus:
			p = Vector3(0.22 * sx, 0.55 + 0.01 * sin(t * 9.0 + i * 2.0), -0.4)
		hands[i].position = p
		hands[i].rotation = Vector3(0.0, 0.0, -0.4 * sx * ak)
	# eyes: blink, squint when focused, pop wide when startled, dizzy when cuffed
	var bt := fposmod(t + seed * 1.37, 3.4)
	var blink := bt < 0.11 or (fposmod(t * 0.29 + seed, 1.0) < 0.3 and bt > 0.22 and bt < 0.31)
	var open := 0.55 if focus else 1.0
	if blink and ak < 0.5:
		open = 0.1
	var big := 1.0 + 0.3 * ak
	var off := Vector2(look_k * 0.025 + sin(t * 0.37 + seed) * 0.006 * idle, 0.004 * sin(t * 0.7 + seed))
	if focus:
		off = Vector2(0.0, -0.025)
	elif cuffed:
		off = Vector2(cos(t * 6.0), sin(t * 6.0)) * 0.024
	for i in 2:
		c["eyes"][i].scale = Vector3(big, big * open, big)
		var pu: Node3D = c["pupils"][i]
		pu.position = Vector3(off.x, -0.005 + off.y, -0.052)
		pu.scale = Vector3.ONE * (1.0 - 0.25 * ak)
	c["mouth"].visible = ak > 0.3 or cuffed
	c["mouth"].scale = Vector3(1.0, 0.8, 1.0) * (0.7 if cuffed else 1.0 + 0.5 * ak)
	c["smirk"].visible = not c["mouth"].visible
	# beanie, pompom and mask tails follow the bounce
	c["hat"].rotation = Vector3(0.1 + 0.04 * land, 0.0, -sin(ph) * 0.05 * amp)
	c["pom"].position.y = 0.26 - 0.03 * land + 0.015 * s * amp
	var tails: Array = c["tails"]
	for i in 2:
		tails[i].rotation.x = -0.5 - 0.35 * amp - 0.1 * s * amp + 0.06 * sin(t * 9.0 + i) * amp
	c["bag"].visible = carrying_loot


static func animate_guard(c: Dictionary, delta: float, t: float, alarm: bool, sus: float) -> void:
	c["phase"] = float(c["phase"]) + delta * 7.0
	var ph: float = c["phase"]
	var s := absf(sin(ph))
	var pivot: Node3D = c["pivot"]
	var sy := 1.0 + 0.025 * s - 0.05 * pow(1.0 - s, 6.0)
	pivot.position.y = 0.05 * pow(s, 0.8)
	pivot.scale = Vector3(1.0 / sqrt(sy), sy, 1.0 / sqrt(sy))
	pivot.rotation.z = sin(ph) * 0.05
	var feet: Array = c["feet"]
	for i in 2:
		var sw := sin(ph) * (1.0 if i == 0 else -1.0)
		feet[i].position.z = -0.04 + sw * 0.15
		feet[i].position.y = 0.07 + maxf(0.0, sw) * 0.05
	# relaxed half-lids open up when suspicious; a quick blink now and then
	var open := clampf(sus * 1.5, 0.0, 1.0)
	if alarm:
		open = 1.0
	var blink := fposmod(t * 1.0 + float(c.get("seed", 0.0)), 4.1) < 0.12
	for l in c["lids"]:
		l.position.y = 0.035 if blink else 0.1 + open * 0.065
	for e in c["eyes"]:
		e.scale = Vector3.ONE * (1.0 + 0.2 * open)
	var head: Node3D = c["head"]
	head.position.y = lerpf(head.position.y, 1.5 + (0.12 if alarm else 0.0), minf(1.0, delta * 10.0))
	head.rotation = Vector3(0.06 * open, sin(t * 0.5) * 0.22 * (1.0 - open), 0.12 * open * sin(t * 3.0) * (0.0 if alarm else 1.0))
	# radio check now and then; on alarm the walkie-talkie stays up at the mouth
	var talk := alarm or (fmod(t, 6.0) > 5.0 and sus == 0.0)
	var lh: Node3D = c["lhand"]
	lh.position = lh.position.lerp(Vector3(-0.3, 1.32, -0.35) if talk else Vector3(-0.58, 0.75, -0.15), minf(1.0, delta * 10.0))
