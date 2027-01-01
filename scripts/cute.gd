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
const RIM_TOY := Color(0.1, 0.15, 0.24)   # toy look: the cool rim every character gets (SATIN rim_add)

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
render_mode diffuse_lambert_wrap;
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 stripe_col : source_color = vec4(1.0);
uniform float stripes = 0.0;
uniform float ribs = 0.0;
uniform float rough = 0.5;
uniform float spec = 0.5;
uniform float rim_glow = 0.3;
uniform float lift = 0.05;
uniform int pattern = 0;             // wardrobe: 0 none, 1 polka dots, 2 camo (cosmetics.gd)
uniform vec4 pat_col : source_color = vec4(1.0);
uniform vec4 pat_col2 : source_color = vec4(1.0);
uniform float pat_scale = 5.0;
uniform float pat_around = 14.0;
uniform float knit = 0.0;            // > 0: knitted stitch relief, rows per metre of mesh height
uniform float fuzz = 0.0;            // fabric: soft sheen at grazing angles instead of a plastic shine
instance uniform float fade = 1.0;   // < 1: screen-door dither (crew close to / in front of a camera)
uniform vec3 rim_add = vec3(0.0);    // toy look (Art.new_look): a cool moonlight rim that cuts figures out of warm rooms
instance uniform vec3 rim_tint = vec3(0.0);   // per figure: guards get a warm "opposition" rim (Heist3D._make_guard)
varying vec3 lpos;
void vertex() { lpos = VERTEX; }
float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float bayer4(vec2 p) {
	int i = int(mod(p.x, 4.0)) + int(mod(p.y, 4.0)) * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}
float knit_h(vec3 p, float rows) {
	float cols = floor(rows * 2.6);
	vec2 st = vec2(atan(p.x, p.z) / 6.2831853 * cols, p.y * rows);
	vec2 f = fract(st) - 0.5;
	float ax = abs(f.x);
	vec2 q = vec2(ax - 0.25, f.y - ax * 0.9 + 0.12);
	float h = 1.0 - smoothstep(0.0, 0.34, length(q * vec2(2.2, 1.6)));
	float fw = length(fwidth(st));
	return h * (1.0 - smoothstep(0.12, 0.4, fw));
}
vec3 bump(vec3 N, vec3 pos, float h) {
	vec3 dpdx = dFdx(pos); vec3 dpdy = dFdy(pos);
	vec3 r1 = cross(dpdy, N); vec3 r2 = cross(N, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	return normalize(abs(det) * N - grad);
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
	if (pattern == 1) {
		float v = lpos.y * pat_scale;
		float u = atan(lpos.x, lpos.z) / 6.2831853 * pat_around + mod(floor(v), 2.0) * 0.5;
		float d = length(fract(vec2(u, v)) - 0.5);
		float w = max(fwidth(d), 0.001);
		float k = 1.0 - smoothstep(0.24 - w, 0.24 + w, d);
		c = mix(c, pat_col.rgb, k);
		r += 0.08 * k;
	} else if (pattern == 2) {
		vec3 q = lpos * pat_scale;
		float n = noise3(q) * 0.65 + noise3(q * 2.3 + 7.1) * 0.35;
		float n2 = noise3(q * 1.3 + 31.7) * 0.65 + noise3(q * 2.9 + 3.3) * 0.35;
		float w = max(fwidth(n), 0.002);
		c = mix(c, pat_col.rgb, smoothstep(0.55 - w, 0.55 + w, n));
		c = mix(c, pat_col2.rgb, smoothstep(0.58 - w, 0.58 + w, n2) * (1.0 - smoothstep(0.5, 0.56, n)));
	}
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	if (knit > 0.0) {
		float kh = knit_h(lpos, knit);
		c *= 0.86 + 0.18 * kh;
		NORMAL = bump(NORMAL, VERTEX, kh * 0.0016);
	}
	ALBEDO = c;
	ROUGHNESS = clamp(r, 0.05, 1.0);
	SPECULAR = spec;
	RIM = 0.25 + fuzz * 0.5;
	RIM_TINT = 0.4 + fuzz * 0.3;
	BACKLIGHT = c * 0.18 * fuzz;
	EMISSION = c * (lift + fres * rim_glow * (1.0 - fuzz * 0.5)) + (rim_add + rim_tint) * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
}
// Lambert wrap + a normalised Blinn-Phong lobe + a soft rim, like the built-in shading, but
// every light's intensity passes a soft knee first: a white hat right under a ceiling lamp
// (0.9 m away, ~5x the floor pool) reads as a lit hat instead of a blown-out blob.
uniform float light_knee = 2.2;
void light() {
	vec3 li = LIGHT_COLOR * ATTENUATION;
	float m = max(li.r, max(li.g, li.b));
	if (m > light_knee) {
		float e = m - light_knee;
		li *= (light_knee + e / (1.0 + e / light_knee)) / m;
	}
	float ndl = dot(NORMAL, LIGHT);
	float wrap = clamp((ndl + 0.3) / 1.3, 0.0, 1.0);
	DIFFUSE_LIGHT += li * wrap / PI;
	vec3 h = normalize(VIEW + LIGHT);
	float gloss = exp2(10.0 * (1.0 - ROUGHNESS) + 1.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0) * clamp(ndl + 0.5, 0.0, 1.0);
	DIFFUSE_LIGHT += li * rim * (0.25 + fuzz * 0.5) * 0.35 / PI;
	SPECULAR_LIGHT += li * spec * 0.5 * pow(clamp(dot(NORMAL, h), 0.0, 1.0), gloss) * (gloss + 8.0) / (8.0 * PI) * clamp(ndl, 0.0, 1.0);
}
"""

## Ghost hologram shell: additive fresnel glow, fine scan lines and a rising band.
const HOLO := """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_add, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.4, 0.75, 1.0, 1.0);
uniform float seed = 0.0;
instance uniform float fade = 1.0;
instance uniform float echo_k = 0.0;   // which loop the echo is from (0 = loop 1): the tint ladder
void fragment() {
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 2.0);
	float rim = pow(1.0 - ndv, 5.0);                 // a soft, bright edge on top
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float lines = 0.75 + 0.25 * sin(wp.y * 140.0 - TIME * 6.0);
	float sweep = exp(-pow((fract(wp.y * 0.4 - TIME * 0.3 + seed) - 0.5) * 14.0, 2.0));
	// a few twinkles drifting up through the shell (math only: no texture samples)
	vec3 cell = floor(vec3(wp.x * 9.0, wp.y * 9.0 - TIME * 0.8, wp.z * 9.0));
	float h = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	float tw = step(0.965, h) * (0.5 + 0.5 * sin(TIME * 5.0 + h * 40.0));
	// the ladder: loop 1 the echo tint, then periwinkle, violet, pink (never threat or loot colours)
	vec3 l1 = mix(tint.rgb, vec3(0.45, 0.5, 1.0), 0.85);
	vec3 l2 = mix(tint.rgb, vec3(0.75, 0.38, 1.0), 0.9);
	vec3 l3 = mix(tint.rgb, vec3(1.0, 0.45, 0.85), 0.9);
	vec3 col = echo_k < 0.5 ? tint.rgb : (echo_k < 1.5 ? l1 : (echo_k < 2.5 ? l2 : l3));
	ALBEDO = col * (0.03 + fres * 0.85 + rim * 0.9 + sweep * 0.25 + tw * 0.6) * lines * fade;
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
		lift := 0.05, rim_glow := 0.3, spec := 0.5, knit := 0.0, fuzz := 0.0) -> ShaderMaterial:
	var key := ["satin", col, snappedf(rough, 0.01), stripe, snappedf(stripes, 0.01), snappedf(ribs, 0.1),
		snappedf(lift, 0.001), snappedf(rim_glow, 0.01), snappedf(spec, 0.01), snappedf(knit, 0.1), snappedf(fuzz, 0.01)]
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
	m.set_shader_parameter("knit", knit)
	m.set_shader_parameter("fuzz", fuzz)
	if Art.new_look():
		m.set_shader_parameter("rim_add", RIM_TOY * (1.0 - 0.6 * fuzz))
	_mats[key] = m
	return m


## The same satin with a wardrobe pattern (1 polka dots, 2 camo). Cached.
static func satin_pattern(col: Color, pattern: int, pcol: Color, pcol2 := Color.WHITE, scale := 5.0, around := 14.0,
		rough := 0.5, lift := 0.05) -> ShaderMaterial:
	var key := ["satpat", col, pattern, pcol, pcol2, snappedf(scale, 0.01), snappedf(around, 0.01), snappedf(rough, 0.01),
		snappedf(lift, 0.001)]
	if _mats.has(key):
		return _mats[key]
	var m := satin(col, rough, Color.WHITE, 0.0, 0.0, lift).duplicate() as ShaderMaterial
	m.set_shader_parameter("pattern", pattern)
	m.set_shader_parameter("pat_col", pcol)
	m.set_shader_parameter("pat_col2", pcol2)
	m.set_shader_parameter("pat_scale", scale)
	m.set_shader_parameter("pat_around", around)
	_mats[key] = m
	return m


## Ghost hologram shell in exactly this colour (the wardrobe's echo trail colours).
static func holo_raw(col: Color, seed := 0.0) -> ShaderMaterial:
	var key := ["holoraw", col, snappedf(seed, 0.01)]
	if _mats.has(key):
		return _mats[key]
	var m := holo(col, seed).duplicate() as ShaderMaterial
	m.set_shader_parameter("tint", col)
	_mats[key] = m
	return m


static var _top_shader: Shader


## In front of the world, yet right among themselves: their depth is squeezed to just behind the
## lens. (Without a depth test the far side of a thumb was painted over the palm.)
const TOP_VERTEX := "void vertex() {\n\tlpos = VERTEX;\n\tPOSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));\n\tPOSITION.z = mix(POSITION.w, POSITION.z, 0.02);\n}"


## The same satin, drawn over the world (first-person mittens and belly): a wall right
## in front of your face can't slice through your own body. Cached per material.
static func on_top(m: ShaderMaterial) -> ShaderMaterial:
	var key := ["top", m.get_instance_id()]
	if _mats.has(key):
		return _mats[key]
	if _top_shader == null:
		_top_shader = Shader.new()
		_top_shader.code = SATIN.replace("render_mode diffuse_lambert_wrap;", "render_mode diffuse_lambert_wrap, depth_draw_always;") \
			.replace("void vertex() { lpos = VERTEX; }", TOP_VERTEX) \
			.replace("ALBEDO = c;", "ALBEDO = c;\n\tALPHA = 1.0;")
	var t := m.duplicate() as ShaderMaterial
	t.shader = _top_shader
	t.render_priority = 10
	# first-person mittens ride a few cm under the lens, often right below a ceiling lamp (and
	# their own fill light): a lower knee keeps them white instead of a glowing blob
	t.set_shader_parameter("light_knee", 0.9)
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


## The resting face: a small sly smile facing -z, thick in the middle and curling up at the ends
## (a straight tilted line read as a worried frown). Bent round the belly. Cached.
static func smirk_mesh() -> Mesh:
	var key := ["smirk"]
	if not _meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_normal(Vector3.FORWARD)
		var n := 12
		var at := func(i: int, up: float) -> Vector3:
			var u := 2.0 * i / n - 1.0
			var x := u * 0.056
			var y := 0.024 * (u * u - 0.5) + up * (0.0095 * sqrt(maxf(0.0, 1.0 - u * u * 0.86)))
			return Vector3(x, y, x * x * 1.3)
		for i in n:
			for v in [[i, -1.0], [i + 1, 1.0], [i, 1.0], [i, -1.0], [i + 1, -1.0], [i + 1, 1.0]]:
				st.add_vertex(at.call(v[0], v[1]))
		_meshes[key] = st.commit()
	return _meshes[key]


## An open smile facing -z: a straight lip on top, a round chin of a mouth under it, bent round the
## egg's belly. `w` its half width, `h` its depth, `out` m in front of the face. Cached.
static func grin_mesh(w: float, h: float, out: float) -> Mesh:
	var key := ["grin", w, h, out]
	if not _meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_normal(Vector3.FORWARD)
		var at := func(p: Vector2) -> Vector3: return Vector3(p.x, p.y, p.x * p.x * 1.3 - p.y * p.y * 0.4 - out)
		var rim: Array = []
		for i in 17:
			var a := PI * i / 16.0
			rim.append(Vector2(-cos(a) * w, -sin(a) * h + 0.16 * h * cos(a) * cos(a)))      # (the corners turn up)
		var mid := Vector2(0, -h * 0.35)
		for i in rim.size():
			var a: Vector2 = rim[i]
			var b: Vector2 = rim[(i + 1) % rim.size()]
			st.add_vertex(at.call(mid))
			st.add_vertex(at.call(a))
			st.add_vertex(at.call(b))
		_meshes[key] = st.commit()
	return _meshes[key]


## The mitten as ONE mesh (one surface, one draw): a round palm and a stubby thumb that
## stands up on the inner side, so a thumbs-up reads (`side` -1 left, 1 right). Cached.
static func mitt_mesh(side: float) -> Mesh:
	var key := ["mitt2", side]
	if not _meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.append_from(csphere(0.095), 0, Transform3D(Basis.from_scale(Vector3(0.9, 1.05, 0.88)), Vector3.ZERO))
		var tb := Basis.from_euler(Vector3(-0.25, 0.0, 0.42 * side)) * Basis.from_scale(Vector3(0.82, 1.65, 0.82))
		st.append_from(csphere(0.046), 0, Transform3D(tb, Vector3(-0.058 * side, 0.072, -0.045)))
		_meshes[key] = st.commit()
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


static func _thief_palette(col: Color, ghost: bool, tint := Gfx.GHOST_TINT) -> Dictionary:
	var base := col.lerp(tint, 0.45).lightened(0.15) if ghost else col
	var lift := 0.4 if ghost else 0.05
	if Art.new_look():
		# designer-toy vinyl (docs/ART_BIBLE.md "Crew"): smooth satin body with crisp painted
		# stripes (no stitch relief: it shimmered at a distance), a soft brushed-felt beanie,
		# graphite heist gloves and soles, glossy eyes
		return {
			"body": satin(base, 0.4, CREAM, 6.5, 0.0, lift, 0.2, 0.5),
			"band": satin(Color(0.1, 0.1, 0.13), 0.22, Color.WHITE, 0.0, 0.0, lift, 0.3, 0.7),
			"white": satin(Color(0.98, 0.97, 0.95), 0.08, Color.WHITE, 0.0, 0.0, maxf(lift, 0.14), 0.05, 0.8),
			"ink": satin(INK, 0.06, Color.WHITE, 0.0, 0.0, 0.0, 0.1, 0.9),
			"iris": satin(base.darkened(0.45).lerp(INK, 0.35), 0.1, Color.WHITE, 0.0, 0.0, 0.02, 0.1, 0.9),
			"glint": eye_mat(Color.WHITE, 2.6),
			"hat": satin(base.darkened(0.22), 0.85, base.darkened(0.32), 0.0, 22.0, lift, 0.2, 0.25, 0.0, 0.8),
			"cuff": satin(CREAM.darkened(0.04), 0.85, CREAM.darkened(0.14), 0.0, 30.0, lift, 0.2, 0.25, 0.0, 0.8),
			"pom": satin(CREAM, 0.95, Color.WHITE, 0.0, 0.0, lift, 0.2, 0.25, 0.0, 1.0),
			"mitt": satin(Art.GRAPHITE if not ghost else base.darkened(0.2), 0.5, Color.WHITE, 0.0, 0.0, lift + 0.02, 0.25, 0.55),
			"glove_cuff": satin(base, 0.45, Color.WHITE, 0.0, 0.0, lift, 0.2, 0.5),
			"shoe": satin(Art.GRAPHITE, 0.38, Color.WHITE, 0.0, 0.0, lift, 0.25, 0.6),
			"sole": satin(CREAM, 0.6, Color.WHITE, 0.0, 0.0, lift),
			"toe": satin(base, 0.4, Color.WHITE, 0.0, 0.0, lift),
			"bag": satin(Color(0.7, 0.55, 0.34), 0.85, Color.WHITE, 0.0, 0.0, lift),
			"led": eye_mat(col.lerp(Color.WHITE, 0.25), 3.0),
		}
	return {
		"body": satin(base, 0.74, CREAM, 6.5, 0.0, lift, 0.22, 0.32, 0.0 if ghost else 46.0, 0.0 if ghost else 0.8),
		"band": satin(Color(0.15, 0.15, 0.19), 0.3, Color.WHITE, 0.0, 0.0, lift, 0.35, 0.6),
		"white": satin(Color(0.97, 0.97, 0.98), 0.12, Color.WHITE, 0.0, 0.0, maxf(lift, 0.16), 0.1, 0.7),
		"ink": satin(INK, 0.08, Color.WHITE, 0.0, 0.0, 0.0, 0.15, 0.8),
		"glint": eye_mat(Color.WHITE, 2.2),
		"hat": satin(base.darkened(0.2), 0.8, base.darkened(0.3), 0.0, 40.0, lift, 0.2, 0.3, 0.0 if ghost else 90.0, 0.9),
		"cuff": satin(CREAM, 0.8, CREAM.darkened(0.1), 0.0, 56.0, lift, 0.2, 0.3, 0.0 if ghost else 110.0, 0.9),
		"pom": satin(CREAM, 0.95, Color.WHITE, 0.0, 0.0, lift, 0.2, 0.25, 0.0, 1.0),
		"mitt": satin(Color(0.97, 0.96, 0.94), 0.78, Color.WHITE, 0.0, 0.0, lift + 0.03, 0.22, 0.3, 0.0, 0.9),
		"shoe": satin(Color(0.22, 0.22, 0.27), 0.42, Color.WHITE, 0.0, 0.0, lift),
		"sole": satin(CREAM, 0.65, Color.WHITE, 0.0, 0.0, lift),
		"bag": satin(Color(0.68, 0.54, 0.34), 0.85, Color.WHITE, 0.0, 0.0, lift),
		"led": eye_mat(col.lerp(Color.WHITE, 0.25), 3.0),
	}


## Returns a dictionary of parts so the game can animate them. Forward is -Z.
## `look` (optional): a wardrobe look from Cosmetics.outfit_look() (hat, mask, body pattern,
## mittens, back accessory, echo-trail tint). {} = the classic crew look. Visual only.
static func thief(col: Color, ghost: bool, look := {}) -> Dictionary:
	var root := Node3D.new()
	var model := _joint(root, Vector3.ZERO)
	model.scale = Vector3.ONE * THIEF_SCALE
	var pivot := _joint(model, Vector3.ZERO)       # squash & stretch around the feet
	var tint: Color = look.get("trail", Gfx.GHOST_TINT) if ghost else Gfx.GHOST_TINT
	var m := _thief_palette(col, ghost, tint)
	var seed := fmod(col.h * 7.0, 1.0)
	var lift := 0.4 if ghost else 0.05
	var base := col.lerp(tint, 0.45).lightened(0.15) if ghost else col
	# a wardrobe colour, washed into the echo tint on ghosts
	var wc := func(c: Color) -> Color: return c.lerp(tint, 0.45).lightened(0.15) if ghost else c
	if ghost:
		var shell := holo(col, seed) if tint == Gfx.GHOST_TINT else holo_raw(tint.lerp(col, 0.2), seed)
		_mi(csphere(0.52), shell, pivot, Vector3(0, 0.66, 0), Vector3(1.05, 1.25, 1.05))
		var tail := _mi(cyl(0.3, 0.35, 0.02), shell, pivot, Vector3(0, 0.12, 0))
		tail.name = "tail"
	var body_mat: Material = m["body"]
	match look.get("body", "stripes"):
		"pinstripe":
			body_mat = satin(base, 0.72, wc.call(CREAM), 13.0, 0.0, lift, 0.22, 0.32, 64.0, 0.8)
		"solid":
			body_mat = satin(base, 0.32, CREAM, 0.0, 0.0, lift, 0.35, 0.65)
		"dots":
			body_mat = satin_pattern(base, 1, wc.call(CREAM), Color.WHITE, 5.2, 13.0, 0.5, lift)
		"camo":
			body_mat = satin_pattern(base, 2, base.darkened(0.42), base.lerp(Color(0.95, 0.92, 0.8), 0.35), 4.6, 14.0, 0.62, lift)
	var body := _mi(csphere(0.42), body_mat, pivot, Vector3(0, 0.56, 0), Vector3(1.0, 1.12, 0.95))
	var tails := _mask(pivot, look, m, wc, lift)
	# glossy eyes with one crisp highlight (the pupils move: look-around, moods)
	var eyes: Array = []
	var pupils: Array = []
	for x in [-0.14, 0.14]:
		var eye := _joint(pivot, Vector3(x, 0.75, -0.335))
		_mi(csphere(0.105), m["white"], eye, Vector3.ZERO, Vector3(1, 1.1, 0.62))
		var pupil := _joint(eye, Vector3(0, -0.005, -0.052))
		if m.has("iris"):
			# toy look: a tinted iris round a deep pupil, a big key glint and a small bounce glint
			_mi(csphere(0.066), m["iris"], pupil, Vector3.ZERO, Vector3(1, 1.15, 0.5))
			_mi(csphere(0.045), m["ink"], pupil, Vector3(0, 0, -0.008), Vector3(1, 1.15, 0.5))
			_mi(csphere(0.022), m["glint"], pupil, Vector3(0.024, 0.034, -0.03))
			_mi(csphere(0.009), m["glint"], pupil, Vector3(-0.022, -0.026, -0.03))
		else:
			_mi(csphere(0.062), m["ink"], pupil, Vector3.ZERO, Vector3(1, 1.15, 0.55))
			_mi(csphere(0.019), m["glint"], pupil, Vector3(0.022, 0.032, -0.03))
		eyes.append(eye)
		pupils.append(pupil)
	# a small sly smile; an "o" only when startled
	var smirk := _mi(smirk_mesh(), m["ink"], pivot, Vector3(0.012, 0.588, -0.402), Vector3.ONE, Vector3(0, 0, 0.14))
	var mouth := _mi(torus(0.022, 0.04), m["ink"], pivot, Vector3(0, 0.56, -0.39), Vector3(1, 0.8, 1), Vector3(PI / 2, 0, 0))
	mouth.visible = false
	# the open grin (a win, a grab, a happy emote): a D on its back with a tongue in it
	var grin := _mi(grin_mesh(0.082, 0.085, 0.0), m["ink"], pivot, Vector3(0, 0.6, -0.399))
	if not ghost:      # (an echo is see-through: a solid tongue would float in it)
		_mi(grin_mesh(0.05, 0.036, 0.003), pbr(Color(0.93, 0.42, 0.42), 0.6), grin, Vector3(0, -0.046, 0))
	grin.visible = false
	# the hat (default: ribbed knit beanie, worn a little back, small pompom)
	var hat := _joint(pivot, Vector3(0, 0.93, 0.02))
	hat.rotation.x = 0.1
	var hat_kind: String = look.get("hat", "beanie")
	var pom := _hat(hat, hat_kind, look, m, wc, base, lift)
	# earpiece with a status light (under headphones it would only clip)
	if hat_kind != "phones":
		_mi(csphere(0.055), m["shoe"], pivot, Vector3(0.405, 0.77, 0.02), Vector3(0.55, 1, 0.9))
		_mi(csphere(0.014), m["led"], pivot, Vector3(0.434, 0.79, 0.0))
	# floating mittens with a thumb
	var mitt_mat: Material = m["mitt"]
	var cuff_mat: Material = null
	var jet_cuff: Material = null
	# the starter item resolves to the default glove (toy look: graphite + crew-colour cuff)
	var plain_mitt: bool = look.get("mitt_col", Color(0, 0, 0, 0)).a <= 0.0 \
		or (m.has("glove_cuff") and Color(look["mitt_col"]).is_equal_approx(Art.GRAPHITE))
	match look.get("mitt", "mitt"):
		"mitt":
			if not plain_mitt:
				mitt_mat = satin(wc.call(look["mitt_col"]), 0.78, Color.WHITE, 0.0, 0.0, lift + 0.03, 0.22, 0.3, 0.0, 0.9)
		"jet":
			# premium: glossy jet-black lacquer with a slight sheen and a polished gold cuff
			mitt_mat = satin(wc.call(look.get("mitt_col", Color(0.035, 0.035, 0.045))), 0.1, Color.WHITE, 0.0, 0.0, lift + 0.02, 0.12, 0.9)
			var gc: Color = look.get("mitt_col2", Color(0.95, 0.74, 0.34))
			jet_cuff = satin(wc.call(gc), 0.3, Color.WHITE, 0.0, 0.0, lift, 0.2, 0.6) if ghost else pbr(gc.lightened(0.08), 0.28, 0.7)
		"knit":
			var kc: Color = wc.call(look.get("mitt_col", Color(0.86, 0.3, 0.32)))
			mitt_mat = satin(kc, 0.8, kc.darkened(0.16), 0.0, 22.0, lift + 0.03, 0.2, 0.3, 120.0, 0.9)
			cuff_mat = satin(wc.call(look.get("mitt_col2", CREAM)), 0.8, CREAM.darkened(0.1), 0.0, 40.0, lift + 0.03, 0.2, 0.3, 120.0, 0.9)
	var hands: Array = []
	for sx in [-1.0, 1.0]:
		var h := _joint(pivot, Vector3(0.45 * sx, 0.47, 0))
		_mi(mitt_mesh(sx), mitt_mat, h, Vector3.ZERO)          # palm + thumb: one draw
		if cuff_mat:
			_mi(cyl(0.062, 0.05, 0.07), cuff_mat, h, Vector3(0, -0.085, 0.0))
		elif jet_cuff:
			_mi(torus(0.052, 0.088), jet_cuff, h, Vector3(0, -0.07, 0.01), Vector3(1, 1.3, 1))
		elif m.has("glove_cuff") and look.get("mitt", "mitt") == "mitt" and plain_mitt:
			_mi(torus(0.052, 0.088), m["glove_cuff"], h, Vector3(0, -0.07, 0.01), Vector3(1, 1.3, 1))   # crew-colour glove cuff
		hands.append(h)
	# two-tone sneakers
	var feet: Array = []
	for x in [-0.16, 0.16]:
		var f := _joint(model, Vector3(x, 0.06, -0.03))
		_mi(csphere(0.11), m["shoe"], f, Vector3(0, 0.012, 0), Vector3(1, 0.62, 1.4))
		_mi(csphere(0.112), m["sole"], f, Vector3(0, -0.028, 0), Vector3(1.04, 0.3, 1.43))
		if m.has("toe"):
			_mi(csphere(0.07), m["toe"], f, Vector3(0, 0.01, -0.095), Vector3(1.25, 0.6, 0.9))   # crew-colour toe cap
		feet.append(f)
	# small back accessory (hidden while the loot sack is on)
	var back := _back(pivot, look, wc, lift)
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
	sign.position = Vector3(0, 0, 0.215)     # (its face outward, +z)
	bag.add_child(sign)
	bag.visible = false
	if ghost:
		for f in feet:
			f.visible = false
	return {"root": root, "model": model, "pivot": pivot, "body": body, "eyes": eyes, "pupils": pupils,
		"mouth": mouth, "smirk": smirk, "grin": grin, "hands": hands, "feet": feet, "bag": bag, "pom": pom, "hat": hat,
		"tails": tails, "back": back, "phase": 0.0, "amp": 0.0, "alert_k": 0.0, "ghost": ghost, "tint": tint}


## The mask over the eyes (wardrobe). Returns the two knot-tail joints (animated; empty
## joints when the mask has no tails).
static func _mask(pivot: Node3D, look: Dictionary, m: Dictionary, wc: Callable, lift: float) -> Array:
	var kind: String = look.get("mask", "band")
	var tails: Array = []
	var band_mat: Material = m["band"]
	var tail_scale := 1.0
	match kind:
		"domino":
			var dc: Color = wc.call(look.get("mask_col", Color(0.1, 0.09, 0.12)))
			band_mat = satin(dc, 0.18, Color.WHITE, 0.0, 0.0, lift, 0.35, 0.8)
			var rib := satin(wc.call(look.get("mask_col2", Color(0.62, 0.2, 0.42))), 0.5, Color.WHITE, 0.0, 0.0, lift)
			# a thin ribbon round the head, two glossy patches hugging the eyes, a little bridge
			_mi(cyl(0.392, 0.035, 0.405), rib, pivot, Vector3(0, 0.79, 0), Vector3(1.0, 1, 0.955))
			for sx in [-1.0, 1.0]:
				_mi(csphere(0.12), band_mat, pivot, Vector3(0.152 * sx, 0.758, -0.322), Vector3(1.42, 1.08, 0.34),
					Vector3(0, -0.42 * sx, 0.22 * sx))
			_mi(csphere(0.05), band_mat, pivot, Vector3(0, 0.78, -0.37), Vector3(1.2, 0.62, 0.5))
			band_mat = rib
			tail_scale = 0.8
		"bandana":
			var bc: Color = wc.call(look.get("mask_col", Color(0.8, 0.16, 0.2)))
			band_mat = satin_pattern(bc, 1, wc.call(look.get("mask_col2", CREAM)), Color.WHITE, 30.0, 52.0, 0.8, lift)
			_mi(cyl(0.374, 0.15, 0.42), band_mat, pivot, Vector3(0, 0.745, 0), Vector3(1.0, 1, 0.955))
			_mi(csphere(0.055), band_mat, pivot, Vector3(0, 0.75, 0.395), Vector3(1.3, 1, 0.75))
			tail_scale = 1.45
		"visor":
			var vc: Color = wc.call(look.get("mask_col", Color(0.88, 0.9, 0.95)))
			var glow: Color = look.get("mask_col2", Color(0.35, 0.95, 1.0))
			band_mat = satin(vc, 0.14, Color.WHITE, 0.0, 0.0, lift, 0.3, 0.9)
			_mi(cyl(0.378, 0.13, 0.42), band_mat, pivot, Vector3(0, 0.745, 0), Vector3(1.0, 1, 0.955))
			# glowing brow light across the front, a dark trim, tiny side pods with an LED
			var trim := satin(Color(0.16, 0.17, 0.22), 0.3, Color.WHITE, 0.0, 0.0, lift)
			_mi(cyl(0.384, 0.016, 0.39), eye_mat(glow, 2.4), pivot, Vector3(0, 0.818, 0), Vector3(1.0, 1, 0.955))
			_mi(cyl(0.424, 0.012, 0.426), trim, pivot, Vector3(0, 0.682, 0), Vector3(1.0, 1, 0.955))
			for sx in [-1.0, 1.0]:
				_mi(csphere(0.06), trim, pivot, Vector3(0.405 * sx, 0.75, 0.0), Vector3(0.55, 1, 1))
				_mi(csphere(0.016), eye_mat(glow, 3.0), pivot, Vector3(0.438 * sx, 0.765, -0.02))
			for sx in [-1.0, 1.0]:
				tails.append(_joint(pivot, Vector3(0.04 * sx, 0.75, 0.385)))     # no tails: empty joints
			return tails
		_:
			pass
	if kind == "band" or kind not in ["domino", "bandana"]:
		# robber mask band (follows the egg's oval section), knotted at the back with two tails
		_mi(cyl(0.378, 0.13, 0.42), band_mat, pivot, Vector3(0, 0.745, 0), Vector3(1.0, 1, 0.955))
		_mi(csphere(0.04), band_mat, pivot, Vector3(0, 0.75, 0.39), Vector3(1.3, 1, 0.7))
	var ty := 0.79 if kind == "domino" else 0.75
	for sx in [-1.0, 1.0]:
		var tl := _joint(pivot, Vector3(0.04 * sx, ty, 0.385))
		_mi(capsule(0.022 * (0.7 if kind == "domino" else 1.0), 0.13 * tail_scale), band_mat, tl,
			Vector3(0, -0.05 * tail_scale, 0), Vector3(1.7 * (1.25 if kind == "bandana" else 1.0), 1, 0.45))
		tl.rotation = Vector3(-0.5, 0, 0.85 * sx)
		tails.append(tl)
	return tails


## The hat (wardrobe), built under the hat joint. Returns the "pom" node: the pompom /
## stem / button the animation bobs (an empty joint when the hat has none).
static func _hat(hat: Node3D, kind: String, look: Dictionary, m: Dictionary, wc: Callable, base: Color, lift: float) -> Node3D:
	var hc: Color = look.get("hat_col", Color(0, 0, 0, 0))
	var hc2: Color = look.get("hat_col2", Color(0, 0, 0, 0))
	var knit: Material = m["hat"]
	var cuff: Material = m["cuff"]
	var pom_mat: Material = m["pom"]
	if hc.a > 0.0:
		var c: Color = wc.call(hc)
		knit = satin(c, 0.8, c.darkened(0.12), 0.0, 40.0, lift, 0.2, 0.3, 90.0, 0.9)
		var c2: Color = wc.call(hc2) if hc2.a > 0.0 else wc.call(CREAM)
		cuff = satin(c2, 0.8, c2.darkened(0.1), 0.0, 56.0, lift, 0.2, 0.3, 110.0, 0.9)
		pom_mat = satin(c2, 0.95, Color.WHITE, 0.0, 0.0, lift, 0.2, 0.25, 0.0, 1.0)
	var pom := _joint(hat, Vector3(0, 0.26, 0.01))
	match kind:
		"beret":
			var c: Color = wc.call(hc if hc.a > 0.0 else Color(0.13, 0.12, 0.15))
			var felt := satin(c, 0.85, Color.WHITE, 0.0, 0.0, lift, 0.25, 0.3, 0.0, 0.9)
			_mi(csphere(0.3), felt, hat, Vector3(0, 0.05, 0), Vector3(1, 0.5, 1))
			var tilt := _joint(hat, Vector3(0.05, 0.13, 0.0))
			tilt.rotation = Vector3(0.05, 0, -0.22)
			_mi(csphere(0.37), felt, tilt, Vector3.ZERO, Vector3(1.08, 0.27, 1.06))
			_mi(cyl(0.31, 0.05), satin(wc.call(hc2 if hc2.a > 0.0 else c.darkened(0.3)), 0.6), hat, Vector3(0, 0.0, 0))
			pom.position.x = 0.02
			_mi(cyl(0.014, 0.07), felt, pom, Vector3(0, -0.015, 0), Vector3.ONE, Vector3(0, 0, -0.3))
		"bucket":
			var c: Color = wc.call(hc if hc.a > 0.0 else Color(0.78, 0.7, 0.52))
			var canvas := satin(c, 0.9, c.darkened(0.08), 0.0, 70.0, lift, 0.3)
			_mi(cyl(0.25, 0.2, 0.31), canvas, hat, Vector3(0, 0.1, 0))
			_mi(csphere(0.25), canvas, hat, Vector3(0, 0.2, 0), Vector3(1, 0.32, 1))
			_mi(cyl(0.312, 0.05, 0.318), satin(wc.call(hc2 if hc2.a > 0.0 else c.darkened(0.3)), 0.7), hat, Vector3(0, 0.03, 0))
			_mi(cyl(0.33, 0.05, 0.47), canvas, hat, Vector3(0, -0.02, 0))
		"cap":
			var c: Color = wc.call(hc if hc.a > 0.0 else Color(0.2, 0.36, 0.74))
			var c2: Color = wc.call(hc2 if hc2.a > 0.0 else CREAM)
			var twill := satin(c, 0.6, c.darkened(0.15), 0.0, 6.0, lift)
			_mi(csphere(0.335), twill, hat, Vector3(0, 0.03, 0), Vector3(1, 0.62, 1))
			_mi(cyl(0.338, 0.04), satin(c.darkened(0.2), 0.6), hat, Vector3(0, -0.01, 0))
			var bill := _joint(hat, Vector3(0, -0.005, -0.3))
			bill.rotation.x = 0.12
			_mi(csphere(0.22), satin(c2, 0.55), bill, Vector3.ZERO, Vector3(1.0, 0.11, 0.95))
			pom.position.y = 0.24
			_mi(csphere(0.032), satin(c2, 0.55), pom, Vector3(0, -0.04, 0))
			_mi(csphere(0.034), twill, hat, Vector3(0, 0.18, 0), Vector3(1, 0.4, 1))
		"officer":      # a guard player's peaked cap: navy, a band in the seat's colour, a gold badge
			var navy := satin(Color(0.13, 0.19, 0.36), 0.55, Color.WHITE, 0.0, 0.0, lift)
			var peak := satin(Color(0.05, 0.06, 0.1), 0.25, Color.WHITE, 0.0, 0.0, lift, 0.35, 0.8)
			_mi(cyl(0.33, 0.1, 0.36), satin(hc2, 0.5, Color.WHITE, 0.0, 0.0, lift), hat, Vector3(0, 0.0, 0))
			_mi(csphere(0.42), navy, hat, Vector3(0, 0.13, 0.01), Vector3(1, 0.36, 1))
			_mi(csphere(0.27), peak, hat, Vector3(0, -0.02, -0.3), Vector3(1.1, 0.12, 0.8))
			_mi(csphere(0.07), satin(Color(1.0, 0.78, 0.3), 0.25), hat, Vector3(0, 0.1, -0.385), Vector3(1, 1.15, 0.4))
			pom.visible = false
		"cat":
			_mi(csphere(0.33), knit, hat, Vector3(0, 0.05, 0), Vector3(1, 0.62, 1))
			_mi(cyl(0.345, 0.09), cuff, hat, Vector3.ZERO)
			var inner := satin(wc.call(hc2 if hc2.a > 0.0 else Color(1.0, 0.68, 0.74)), 0.6, Color.WHITE, 0.0, 0.0, lift)
			for sx in [-1.0, 1.0]:
				var ear := _joint(hat, Vector3(0.19 * sx, 0.18, 0.0))
				ear.rotation = Vector3(0.0, 0.0, -0.42 * sx)
				_mi(cyl(0.018, 0.17, 0.1), knit, ear, Vector3(0, 0.07, 0), Vector3(1, 1, 0.55))
				_mi(csphere(0.019), knit, ear, Vector3(0, 0.155, 0))
				_mi(cyl(0.01, 0.12, 0.062), inner, ear, Vector3(0, 0.06, -0.035), Vector3(1, 1, 0.3))
		"phones":
			var acc: Color = wc.call(hc if hc.a > 0.0 else Color(0.98, 0.6, 0.3))
			var dark := satin(wc.call(hc2 if hc2.a > 0.0 else Color(0.2, 0.2, 0.24)), 0.35, Color.WHITE, 0.0, 0.0, lift, 0.3, 0.6)
			var shell := satin(acc, 0.28, Color.WHITE, 0.0, 0.0, lift, 0.35, 0.7)
			_mi(csphere(0.33), m["hat"], hat, Vector3(0, 0.05, 0), Vector3(1, 0.62, 1))
			_mi(cyl(0.345, 0.09), m["cuff"], hat, Vector3.ZERO)
			# the band arches over the beanie; chunky cups over the ears
			_mi(torus(0.34, 0.4), dark, hat, Vector3(0, -0.04, 0.0), Vector3(1.0, 1.0, 0.8), Vector3(PI / 2, 0, 0))
			for sx in [-1.0, 1.0]:
				_mi(cyl(0.105, 0.07), dark, hat, Vector3(0.365 * sx, -0.07, 0), Vector3.ONE, Vector3(0, 0, PI / 2))
				_mi(csphere(0.1), shell, hat, Vector3(0.405 * sx, -0.07, 0), Vector3(0.45, 1, 1))
		"party", "antenna", "propeller", "chef", "top", "crown", "flower", "halo":
			_trophy_hat(hat, pom, kind, hc, hc2, wc, lift)
		_:
			_mi(csphere(0.33), knit, hat, Vector3(0, 0.05, 0), Vector3(1, 0.62, 1))
			_mi(cyl(0.345, 0.09), cuff, hat, Vector3.ZERO)
			_mi(csphere(0.065), pom_mat, pom, Vector3.ZERO)
			pom.position.y = 0.26
	return pom


## A shiny gold for crowns and halos (washed into the echo tint on ghosts).
static func _gold(c: Color, _ghost: bool, lift: float) -> Material:
	return satin(c, 0.28, Color.WHITE, 0.0, 0.0, lift, 0.3, 0.85)     # (satin, not metal: a metal crown reads brown in dim rooms)


## The trophy hats (cosmetics.gd "trophy" items, unlocked on the hideout's trophy shelf).
## Sized to the egg's crown (about 0.26 m across at the hat joint, the top of the head
## 0.1 m above it); small and toy-like, nothing human. The propeller marks its spinning part
## with the hat's "spin" meta (animate_thief turns it).
static func _trophy_hat(hat: Node3D, pom: Node3D, kind: String, hc: Color, hc2: Color, wc: Callable, lift: float) -> void:
	var ghost := lift > 0.2
	var c: Color = wc.call(hc)
	var c2: Color = wc.call(hc2)
	match kind:
		"party":
			# a striped paper cone worn at a jaunty angle, a fluffy pompom on the tip
			var tilt := _joint(hat, Vector3(0.04, 0.05, 0.0))
			tilt.rotation = Vector3(0.05, 0, -0.28)
			_mi(cyl(0.012, 0.36, 0.19), satin(c, 0.55, c2, 16.0, 0.0, lift, 0.3, 0.5), tilt, Vector3(0, 0.18, 0))
			_mi(torus(0.17, 0.205), satin(c2, 0.6, Color.WHITE, 0.0, 0.0, lift), tilt, Vector3(0, 0.005, 0), Vector3(1, 0.7, 1))
			_mi(csphere(0.05), satin(c2.lightened(0.1), 0.95, Color.WHITE, 0.0, 0.0, lift, 0.2, 0.25, 0.0, 1.0), tilt, Vector3(0, 0.37, 0))
		"antenna":
			# a headband with two springy boppers (glowing tips) that sway with the bounce
			var band := satin(c, 0.4, Color.WHITE, 0.0, 0.0, lift, 0.3, 0.6)
			_mi(torus(0.27, 0.31), band, hat, Vector3(0, -0.035, 0), Vector3(1, 1.4, 0.96))
			for sx in [-1.0, 1.0]:
				_mi(csphere(0.035), band, hat, Vector3(0.13 * sx, 0.06, 0.0), Vector3(1, 0.6, 1))
				var st := _joint(pom, Vector3(0.11 * sx, -0.21, 0.0))
				st.rotation = Vector3(0.12, 0, -0.38 * sx)
				_mi(cyl(0.009, 0.22), band, st, Vector3(0, 0.11, 0))
				_mi(csphere(0.045), eye_mat(c2, 1.3) if not ghost else satin(c2, 0.3, Color.WHITE, 0.0, 0.0, lift), st, Vector3(0, 0.24, 0))
				_mi(csphere(0.014), satin(Color(1, 1, 1), 0.2, Color.WHITE, 0.0, 0.0, lift), st, Vector3(-0.015 * sx, 0.255, -0.03))
		"propeller":
			# a four-panel beanie cap with a brim band and a spinning two-blade propeller
			var dome := satin(c, 0.6, c.darkened(0.12), 0.0, 4.0, lift, 0.25, 0.4)
			_mi(csphere(0.33), dome, hat, Vector3(0, 0.04, 0), Vector3(1, 0.6, 1))
			_mi(cyl(0.34, 0.06), satin(c2, 0.55, Color.WHITE, 0.0, 0.0, lift), hat, Vector3(0, -0.005, 0))
			var bill := _joint(hat, Vector3(0, -0.01, -0.29))
			bill.rotation.x = 0.1
			_mi(csphere(0.16), satin(c2, 0.55, Color.WHITE, 0.0, 0.0, lift), bill, Vector3.ZERO, Vector3(1.0, 0.1, 0.8))
			var metal := satin(wc.call(Color(0.85, 0.86, 0.9)), 0.3, Color.WHITE, 0.0, 0.0, lift, 0.3, 0.8)
			_mi(cyl(0.016, 0.07), metal, pom, Vector3(0, 0.0, 0))
			var spin := _joint(pom, Vector3(0, 0.04, 0))
			_mi(csphere(0.03), satin(wc.call(Color(0.95, 0.3, 0.3)), 0.4, Color.WHITE, 0.0, 0.0, lift), spin, Vector3(0, 0.012, 0))
			for k in 2:
				var blade := _joint(spin, Vector3.ZERO)
				blade.rotation = Vector3(0.0, k * PI, 0.0)
				_mi(capsule(0.05, 0.27), satin(c2 if k == 0 else wc.call(Color(0.95, 0.3, 0.3)), 0.45, Color.WHITE, 0.0, 0.0, lift),
					blade, Vector3(0.15, 0, 0), Vector3(0.3, 1, 1), Vector3(0.55, 0, PI / 2))
			hat.set_meta("spin", spin)
		"chef":
			# a puffy toque: a pleated band and a cloud of soft puffs
			var cloth := satin(c, 0.92, c.darkened(0.06), 0.0, 30.0, lift, 0.25, 0.25, 0.0, 0.6)
			_mi(cyl(0.285, 0.15, 0.27), cloth, hat, Vector3(0, 0.06, 0))
			var puff := satin(c, 0.95, Color.WHITE, 0.0, 0.0, lift, 0.25, 0.25, 0.0, 0.7)
			for k in 5:
				var a := TAU * k / 5.0 + 0.3
				_mi(sphere(0.15), puff, hat, Vector3(cos(a) * 0.15, 0.22, sin(a) * 0.15), Vector3(1, 0.85, 1))
			_mi(sphere(0.18), puff, hat, Vector3(0, 0.27, 0), Vector3(1, 0.85, 1))
		"top":
			# a small velvet top hat, perched and tipped, with a coloured band
			var tilt := _joint(hat, Vector3(-0.03, 0.06, 0.0))
			tilt.rotation = Vector3(0.0, 0, 0.18)
			var felt := satin(c, 0.45, Color.WHITE, 0.0, 0.0, lift, 0.3, 0.55)
			_mi(cyl(0.3, 0.022), felt, tilt, Vector3(0, 0.0, 0))
			_mi(cyl(0.18, 0.27, 0.165), felt, tilt, Vector3(0, 0.145, 0))
			_mi(cyl(0.172, 0.055), satin(c2, 0.4, Color.WHITE, 0.0, 0.0, lift, 0.3, 0.6), tilt, Vector3(0, 0.045, 0))
		"crown":
			# a tiny gold crown with five round-tipped points and jewels, worn a touch askew
			var tilt := _joint(hat, Vector3(0.02, 0.1, 0.0))
			tilt.rotation = Vector3(0.0, 0, -0.14)
			var gold := _gold(c, ghost, lift)
			_mi(sphere(0.16), satin(wc.call(Color(0.62, 0.12, 0.2)), 0.85, Color.WHITE, 0.0, 0.0, lift, 0.2, 0.3, 0.0, 0.8), tilt,
				Vector3(0, 0.0, 0), Vector3(1, 0.62, 1))
			_mi(cyl(0.2, 0.1, 0.18), gold, tilt, Vector3(0, 0.0, 0))
			var gem := satin(c2, 0.15, Color.WHITE, 0.0, 0.0, lift, 0.4, 0.9)
			for k in 5:
				var a := TAU * k / 5.0 + PI / 2.0
				var p := Vector3(cos(a) * 0.19, 0.08, sin(a) * 0.19)
				_mi(cyl(0.004, 0.09, 0.05), gold, tilt, p)
				_mi(sphere(0.024), gold, tilt, p + Vector3(0, 0.055, 0))
				_mi(sphere(0.025), gem, tilt, Vector3(cos(a + PI / 5.0) * 0.198, 0.0, sin(a + PI / 5.0) * 0.198), Vector3(1, 1, 0.6))
		"flower":
			# a ring of little five-petal blossoms on a green vine
			var vine := satin(c2, 0.7, Color.WHITE, 0.0, 0.0, lift)
			_mi(torus(0.28, 0.31), vine, hat, Vector3(0, -0.02, 0), Vector3(1, 1.2, 0.96))
			var petals := [satin(c, 0.7, Color.WHITE, 0.0, 0.0, lift, 0.3, 0.3), satin(wc.call(Color(0.98, 0.97, 0.94)), 0.7, Color.WHITE, 0.0, 0.0, lift, 0.3, 0.3),
				satin(wc.call(Color(1.0, 0.86, 0.4)), 0.7, Color.WHITE, 0.0, 0.0, lift, 0.3, 0.3)]
			var heart := satin(wc.call(Color(1.0, 0.76, 0.2)), 0.6, Color.WHITE, 0.0, 0.0, lift)
			for k in 8:
				var a := TAU * k / 8.0 + PI / 8.0
				var f := _joint(hat, Vector3(cos(a) * 0.3, -0.01 + 0.015 * (k % 2), sin(a) * 0.29))
				f.rotation = Vector3(-0.25, atan2(cos(a), sin(a)), 0)
				var pm: Material = petals[k % 3]
				var big := 1.0 if k % 2 == 0 else 0.8
				for q in 5:
					var b := TAU * q / 5.0
					_mi(sphere(0.034 * big), pm, f, Vector3(cos(b), sin(b), 0) * 0.036 * big, Vector3(1, 1, 0.4))
				_mi(sphere(0.022 * big), heart if k % 3 != 2 else petals[0], f, Vector3(0, 0, 0.012))
		"halo":
			# a softly glowing ring floating over the head (it bobs with the pompom spring)
			var ring: Material = eye_mat(hc.darkened(0.1), 0.45) if not ghost else satin(c, 0.3, Color.WHITE, 0.0, 0.0, lift, 0.4, 0.8)
			_mi(torus(0.155, 0.19), ring, pom, Vector3(0, 0.035, 0.02), Vector3(1, 1.1, 1), Vector3(0.12, 0, 0))


## Small back accessory (wardrobe): a mini duffel or a toy jetpack. null for none.
static func _back(pivot: Node3D, look: Dictionary, wc: Callable, lift: float) -> Node3D:
	var kind: String = look.get("back", "none")
	if kind not in ["duffel", "jetpack"]:
		return null
	var c: Color = wc.call(look.get("back_col", Color(0.24, 0.3, 0.42)))
	var c2: Color = wc.call(look.get("back_col2", Color(0.95, 0.78, 0.36)))
	var back := _joint(pivot, Vector3(0, 0.6, 0.4))
	if kind == "duffel":
		var cloth := satin(c, 0.7, c.darkened(0.1), 0.0, 0.0, lift)
		var trim := satin(c2, 0.4, Color.WHITE, 0.0, 0.0, lift, 0.3, 0.6)
		_mi(capsule(0.135, 0.46), cloth, back, Vector3(0, 0.0, 0.08), Vector3(1, 1, 0.82), Vector3(0, 0, PI / 2))
		for sx in [-1.0, 1.0]:
			_mi(torus(0.115, 0.14), trim, back, Vector3(0.14 * sx, 0.0, 0.08), Vector3(1, 1, 0.82), Vector3(0, 0, PI / 2))
		_mi(torus(0.035, 0.055), trim, back, Vector3(0, 0.125, 0.08), Vector3(1, 1, 1), Vector3(PI / 2, 0, 0))
		_mi(box(Vector3(0.05, 0.06, 0.012)), trim, back, Vector3(0.1, -0.05, 0.195))
	else:
		var plastic := satin(c, 0.25, Color.WHITE, 0.0, 0.0, lift, 0.35, 0.7)
		var tank := satin(c2, 0.22, Color.WHITE, 0.0, 0.0, lift, 0.35, 0.75)
		var dark := satin(Color(0.2, 0.2, 0.25), 0.35, Color.WHITE, 0.0, 0.0, lift)
		_mi(csphere(0.19), plastic, back, Vector3(0, 0.0, 0.02), Vector3(1.05, 1.15, 0.45))
		for sx in [-1.0, 1.0]:
			_mi(capsule(0.085, 0.34), tank, back, Vector3(0.11 * sx, 0.01, 0.1))
			_mi(csphere(0.03), plastic, back, Vector3(0.11 * sx, 0.19, 0.1))
			_mi(cyl(0.045, 0.06, 0.06), dark, back, Vector3(0.11 * sx, -0.18, 0.1))
			_mi(cyl(0.05, 0.12, 0.004), eye_mat(Color(1.0, 0.62, 0.2), 1.6), back, Vector3(0.11 * sx, -0.27, 0.1), Vector3.ONE,
				Vector3(PI, 0, 0))
			_mi(cyl(0.028, 0.07, 0.003), eye_mat(Color(1.0, 0.92, 0.5), 2.2), back, Vector3(0.11 * sx, -0.25, 0.1), Vector3.ONE,
				Vector3(PI, 0, 0))
		_mi(csphere(0.035), eye_mat(Color(0.4, 1.0, 0.6), 2.0), back, Vector3(0, 0.08, 0.1))
	return back


## Round navy security guard: peaked cap, badge, belt, walkie-talkie (left hand),
## flashlight (right hand: the spot light hangs off "rhand"). Relaxed half-lidded eyes
## that open wide when suspicious.
static func guard() -> Dictionary:
	var root := Node3D.new()
	var model := _joint(root, Vector3.ZERO)
	model.scale = Vector3.ONE * GUARD_SCALE
	var pivot := _joint(model, Vector3.ZERO)
	var uni := satin(Color(0.24, 0.31, 0.56), 0.72, Color.WHITE, 0.0, 0.0, 0.05, 0.2, 0.32, 0.0, 0.7)
	var dark := satin(Color(0.11, 0.11, 0.14), 0.32, Color.WHITE, 0.0, 0.0, 0.05, 0.3, 0.6)
	var skin := satin(Color(0.98, 0.78, 0.64), 0.6, Color.WHITE, 0.0, 0.0, 0.06, 0.25, 0.4, 0.0, 0.5)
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
	_mi(cyl(0.052, 0.01), load("res://scripts/heist3d.gd").glow_mat(Color(1.0, 0.95, 0.8), 4.0), rhand, Vector3(0, 0, -0.302), Vector3.ONE, Vector3(PI / 2, 0, 0))
	var feet: Array = []
	for x in [-0.2, 0.2]:
		var f := _joint(model, Vector3(x, 0.07, -0.04))
		_mi(csphere(0.13), dark, f, Vector3(0, 0.01, 0), Vector3(1, 0.6, 1.4))
		feet.append(f)
	return {"root": root, "model": model, "pivot": pivot, "head": head, "lids": lids, "eyes": eyes, "feet": feet,
		"rhand": rhand, "lhand": lhand, "radio": radio, "donut": radio, "phase": 0.0}


# ---------------------------------------------------------------- threat lights (ART_BIBLE.md "Guards")

## Two emissive materials for a guard's threat lights: [LED pills, siren bulb]. Each guard
## owns its own (threat_update recolours them).
static func threat_mats() -> Array:
	var led := StandardMaterial3D.new()
	led.albedo_color = Color(0.05, 0.05, 0.06)
	led.emission_enabled = true
	led.emission = Art.THREAT_CALM
	led.emission_energy_multiplier = 2.6
	var bulb := led.duplicate() as StandardMaterial3D
	bulb.albedo_color = Color(0.3, 0.3, 0.32)
	bulb.emission_energy_multiplier = 1.6
	return [led, bulb]


## A black glass visor band with two LED pills (every guard type wears one in the toy look):
## the pills carry the threat colour and shape. Fills c["threat"], c["pills"], c["threat_col"].
## `bend`: the radius of the brow it wraps round (0 = a flat bar).
static func threat_band(c: Dictionary, parent: Node3D, pos: Vector3, w: float, bulb: Material = null, bend := 0.0) -> void:
	if not c.has("threat"):
		var tm := threat_mats()
		c["threat"] = [tm[0]] if bulb == null else [tm[0], bulb]
		c["pills"] = []
		c["threat_col"] = Art.THREAT_CALM
	var glass := satin(Color(0.025, 0.03, 0.04), 0.05, Color.WHITE, 0.0, 0.0, 0.0, 0.35, 1.0)
	if bend > 0.0:
		_mi(visor_mesh(w, bend), glass, parent, pos)
	else:
		_mi(ArtKit.squircle(0.5, 5.0), glass, parent, pos, Vector3(w, 0.13, 0.08))
	for x in [-w * 0.24, w * 0.24]:
		var pill := _joint(parent, pos + Vector3(x, 0.0, -0.042 + (bend - sqrt(bend * bend - x * x) if bend > 0.0 else 0.0)))
		if bend > 0.0:
			pill.rotation.y = -asin(x / bend)
		_mi(capsule(0.03, 0.11), c["threat"][0], pill, Vector3.ZERO, Vector3(1, 1, 0.4), Vector3(0, 0, PI / 2))
		c["pills"].append(pill)


## The visor band curved round a brow of radius `bend` (cached): a flat bar on a round head
## stuck out at both ends.
static func visor_mesh(w: float, bend: float) -> Mesh:
	var key := ["visor", snappedf(w, 0.001), snappedf(bend, 0.001)]
	if not _meshes.has(key):
		var arr := ArtKit.squircle(0.5, 5.0).surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in v.size():
			var x := v[i].x * w
			var a := asin(clampf(x / bend, -0.98, 0.98))
			v[i] = Vector3(x, v[i].y * 0.13, bend - bend * cos(a) + v[i].z * 0.08)
			n[i] = Basis(Vector3.UP, -a) * (n[i] / Vector3(w, 0.13, 0.08)).normalized()
		var out: Array = []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = v
		out[Mesh.ARRAY_NORMAL] = n
		out[Mesh.ARRAY_INDEX] = arr[Mesh.ARRAY_INDEX]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
		_meshes[key] = m
	return _meshes[key]


## Recolours a guard's threat lights toward Art.threat(sus, alarm); the bulb flashes on alarm;
## the pills open with suspicion and blink.
static func threat_update(c: Dictionary, delta: float, t: float, alarm: bool, sus: float, blink: bool) -> void:
	if not c.has("threat"):
		return
	var open := 1.0 if alarm else clampf(sus * 1.5, 0.0, 1.0)
	var want := Art.threat(sus, alarm)
	var cur: Color = c["threat_col"]
	if not cur.is_equal_approx(want):
		cur = cur.lerp(want, minf(1.0, delta * 8.0))
		c["threat_col"] = cur
		for m: StandardMaterial3D in c["threat"]:
			m.emission = cur
	var flash := 0.6 + 0.4 * absf(sin(t * 9.0)) if alarm else 1.0
	if c["threat"].size() > 1:
		(c["threat"][1] as StandardMaterial3D).emission_energy_multiplier = (1.0 + 2.4 * open) * flash
	var sh := 0.12 if blink else 0.42 + 0.58 * open
	for p: Node3D in c["pills"]:
		p.scale = Vector3(1.0 + 0.15 * open, sh, 1.0)



## The toy look's night watchman (docs/ART_BIBLE.md "Guards"): not a person. A stout stack
## of rounded cubes (square = authority, against the crew's round eggs) in navy vinyl with a
## reflective hi-vis band, a peaked cap with a siren bulb, and a black glass visor where the
## face would be: two LED eye-slits behind it carry the threat colour (calm ice-blue,
## curious amber, alarm red) and its shape (sleepy slit / open / wide). Same keys as guard().
static func watchman() -> Dictionary:
	var root := Node3D.new()
	var model := _joint(root, Vector3.ZERO)
	model.scale = Vector3.ONE * GUARD_SCALE
	var pivot := _joint(model, Vector3.ZERO)
	var navy := satin(Color(0.11, 0.14, 0.27), 0.46, Color.WHITE, 0.0, 0.0, 0.04, 0.25, 0.5)
	var navy2 := satin(Color(0.14, 0.18, 0.33), 0.42, Color.WHITE, 0.0, 0.0, 0.04, 0.25, 0.5)
	var dark := satin(Color(0.08, 0.085, 0.1), 0.3, Color.WHITE, 0.0, 0.0, 0.03, 0.3, 0.6)
	var glass := satin(Color(0.025, 0.03, 0.04), 0.05, Color.WHITE, 0.0, 0.0, 0.0, 0.35, 1.0)
	var hivis := satin(Color(0.82, 0.86, 0.9), 0.25, Color.WHITE, 0.0, 0.0, 0.12, 0.4, 0.8)
	var glove := satin(Color(0.12, 0.13, 0.16), 0.45, Color.WHITE, 0.0, 0.0, 0.04, 0.25, 0.55)
	var gold := pbr(Color(1.0, 0.78, 0.3), 0.25, 0.85)
	# threat lights: own materials per guard (animate_guard recolours them)
	var tm := threat_mats()
	var led: StandardMaterial3D = tm[0]
	var bulb: StandardMaterial3D = tm[1]
	# body: one big rounded cube, a hi-vis band, a belt with a buckle, a shield badge
	_mi(ArtKit.squircle(0.5, 3.4, 40), navy, pivot, Vector3(0, 0.74, 0), Vector3(1.14, 1.12, 0.92))
	_mi(ArtKit.squircle(0.5, 3.4, 40), hivis, pivot, Vector3(0, 0.9, 0), Vector3(1.155, 0.1, 0.935))
	_mi(ArtKit.squircle(0.5, 3.4, 40), dark, pivot, Vector3(0, 0.46, 0), Vector3(1.165, 0.1, 0.945))
	_mi(ArtKit.squircle(0.06, 3.0), gold, pivot, Vector3(0, 0.46, -0.47), Vector3(1.3, 0.9, 0.5))
	_mi(ArtKit.squircle(0.07, 2.6), gold, pivot, Vector3(-0.24, 1.05, -0.45), Vector3(0.9, 1.1, 0.35))
	# shoulder pads: wider than the body, so the outline is a "top-heavy" uniform, never an egg
	_mi(ArtKit.squircle(0.32, 3.0), dark, pivot, Vector3(0, 1.26, -0.01), Vector3(1.28, 0.22, 1.0) if Art.new_look() else Vector3(1.05, 0.2, 0.95))
	# head: a smaller rounded cube with the visor, the cap and the siren bulb
	var head := _joint(pivot, Vector3(0, 1.5, -0.02))
	_mi(ArtKit.squircle(0.31, 3.6), navy2, head, Vector3.ZERO, Vector3(1.06, 0.92, 0.96))
	_mi(ArtKit.squircle(0.31, 5.0), glass, head, Vector3(0, -0.01, -0.17), Vector3(0.92, 0.46, 0.5))
	var eyes: Array = []
	var pills: Array = []
	for x in [-0.11, 0.11]:
		var eye := _joint(head, Vector3(x, 0.0, -0.335))
		var pill := _joint(eye, Vector3.ZERO)
		_mi(capsule(0.038, 0.15), led, pill, Vector3.ZERO, Vector3(1, 1, 0.4), Vector3(0, 0, PI / 2))
		eyes.append(eye)
		pills.append(pill)
	var lids: Array = [Node3D.new(), Node3D.new()]     # the visor has no lids: the pills narrow instead
	for l in lids:
		head.add_child(l)
	var cap := _joint(head, Vector3(0, 0.23, 0.0))
	var tall := Art.new_look()    # the peaked-cap silhouette: a flat crown wider than the head, a long peak
	_mi(ArtKit.squircle(0.31, 3.0), navy, cap, Vector3(0, 0.09, 0.03) if tall else Vector3(0, 0.06, 0.02),
		Vector3(1.2, 0.5, 1.16) if tall else Vector3(1.06, 0.42, 1.06))
	_mi(ArtKit.squircle(0.31, 3.0), dark, cap, Vector3(0, -0.02, 0.0), Vector3(1.09, 0.12, 1.09))
	_mi(ArtKit.squircle(0.27, 3.0), glass, cap, Vector3(0, -0.05, -0.32) if tall else Vector3(0, -0.05, -0.29),
		Vector3(1.04, 0.1, 0.75) if tall else Vector3(1.0, 0.1, 0.55))
	_mi(ArtKit.squircle(0.05, 2.6), gold, cap, Vector3(0, 0.06, -0.33), Vector3(1, 1.1, 0.4))
	_mi(cyl(0.012, 0.16), dark, cap, Vector3(0.12, 0.23, 0.08))
	_mi(csphere(0.05), bulb, cap, Vector3(0.12, 0.33, 0.08))
	# left hand: walkie-talkie; right hand: flashlight (chunky graphite gloves, no arms)
	var lhand := _joint(pivot, Vector3(-0.58, 0.75, -0.15))
	_mi(ArtKit.squircle(0.12, 3.0), glove, lhand, Vector3.ZERO)
	var radio := _joint(lhand, Vector3(0.02, 0.07, -0.1))
	_mi(ArtKit.squircle(0.07, 4.0), dark, radio, Vector3.ZERO, Vector3(0.75, 1.5, 0.6))
	_mi(cyl(0.01, 0.1), dark, radio, Vector3(0.025, 0.14, 0))
	_mi(csphere(0.014), eye_mat(Color(0.4, 1.0, 0.5), 3.0), radio, Vector3(-0.02, 0.06, -0.04))
	var rhand := _joint(pivot, Vector3(0.58, 0.85, -0.2))
	_mi(ArtKit.squircle(0.12, 3.0), glove, rhand, Vector3.ZERO)
	_mi(cyl(0.055, 0.3), dark, rhand, Vector3(0, 0, -0.12), Vector3.ONE, Vector3(PI / 2, 0, 0))
	_mi(cyl(0.07, 0.07, 0.055), satin(Color(0.75, 0.77, 0.8), 0.22, Color.WHITE, 0.0, 0.0, 0.05, 0.3, 0.8), rhand,
		Vector3(0, 0, -0.28), Vector3.ONE, Vector3(PI / 2, 0, 0))
	_mi(cyl(0.06, 0.01), load("res://scripts/heist3d.gd").glow_mat(Color(1.0, 0.95, 0.8), 4.0), rhand, Vector3(0, 0, -0.317), Vector3.ONE, Vector3(PI / 2, 0, 0))
	var feet: Array = []
	for x in [-0.22, 0.22]:
		var f := _joint(model, Vector3(x, 0.07, -0.04))
		_mi(ArtKit.squircle(0.14, 3.0), dark, f, Vector3(0, 0.01, 0), Vector3(1, 0.6, 1.35))
		feet.append(f)
	return {"root": root, "model": model, "pivot": pivot, "head": head, "lids": lids, "eyes": eyes, "feet": feet,
		"rhand": rhand, "lhand": lhand, "radio": radio, "donut": radio, "phase": 0.0,
		"threat": [led, bulb], "pills": pills, "threat_col": Art.THREAT_CALM}


## The finger direction of the first-person mitten, in its own space (forward and up).
const FP_REACH := Vector3(0.0, 0.73, -0.683)


static func _fp_capsule(p: Vector3, a: Vector3, b: Vector3, r0: float, r1: float) -> float:
	var ab := b - a
	var k := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * k) - lerpf(r0, r1, k)


## How far a point is from the mitten's skin (x: the side away from the thumb, y: towards the
## fingers, z: the back of the hand): a flat, rounded palm and a thumb that flow into each other.
static func _fp_skin(p: Vector3) -> float:
	var palm := _fp_capsule(Vector3(p.x, p.y, p.z * 1.15), Vector3(0, -0.025, 0), Vector3(0.004, 0.045, 0), 0.084, 0.095) / 1.15
	var thumb := _fp_capsule(p, Vector3(-0.06, -0.01, 0.0), Vector3(-0.118, 0.036, 0.004), 0.038, 0.036)
	var h := clampf(0.5 + 0.5 * (thumb - palm) / 0.022, 0.0, 1.0)
	return lerpf(thumb, palm, h) - 0.022 * h * (1.0 - h)


## The first-person mitten, seen from behind the wrist half a metre away: one smooth skin (three
## balls stuck together looked like lumps), the finger end forward, the thumb on the inner side.
static func fp_mitt_mesh(side: float) -> Mesh:
	var key := ["fpmitt", side]
	if not _meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var hand := Basis(Vector3.RIGHT, FP_REACH, Vector3.RIGHT.cross(FP_REACH))
		var mid := Vector3(-0.022, 0.018, 0.0)
		var rows := 22
		var cols := 36
		for i in rows + 1:
			for j in cols + 1:
				var th := PI * i / rows
				var ph := TAU * j / cols
				var d := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))
				var r := 0.2
				for n in 14:      # from outside in, until it touches the skin
					r -= _fp_skin(mid + d * r) * 0.9
				var p := mid + d * r
				var e := 0.002
				var nm := Vector3(_fp_skin(p + Vector3(e, 0, 0)) - _fp_skin(p - Vector3(e, 0, 0)), _fp_skin(p + Vector3(0, e, 0)) - _fp_skin(p - Vector3(0, e, 0)),
					_fp_skin(p + Vector3(0, 0, e)) - _fp_skin(p - Vector3(0, 0, e))).normalized()
				p.x *= side
				nm.x *= side
				st.set_normal(hand * nm)
				st.set_uv(Vector2(float(j) / cols, float(i) / rows))
				st.add_vertex(hand * p)
		for i in rows:
			for j in cols:
				var q := i * (cols + 1) + j
				var w := q + cols + 1
				for v in ([q, w, q + 1, q + 1, w, w + 1] if side > 0.0 else [q, q + 1, w, q + 1, w + 1, w]):
					st.add_index(v)
		_meshes[key] = st.commit()
	return _meshes[key]


## First-person floating mitten: the crew's third-person mitten, posed for the eye
## (fp_mitt_mesh), no arm: the crew have none. Game shows them only while they do something. `side` -1 left / +1 right; the thumb points inward,
## as on the figure. Built at model scale: the caller scales it down to FP_MITT_SCALE.
## Children: "squash" (scaled for squash & stretch) holding the mitten, and "pick", a
## small lock pick (hidden) for the lock-picking pose. A little extra self-light keeps
## it readable in dark rooms.
static func fp_mitt(col: Color, side: float, look := {}) -> Node3D:
	var root := Node3D.new()
	var sq := _joint(root, Vector3.ZERO)
	sq.name = "squash"
	var toy := Art.new_look()
	var mitt := on_top(satin(Color(0.97, 0.96, 0.94), 0.78, Color.WHITE, 0.0, 0.0, 0.09, 0.3, 0.3, 0.0, 0.9))
	if toy:
		# graphite heist glove, a crew-colour cuff (same as the figure's): reads on any floor
		# (matte: a hard highlight on a dark ball was the brightest thing in the lower screen)
		mitt = on_top(satin(Art.GRAPHITE.lightened(0.13), 0.68, Color.WHITE, 0.0, 0.0, 0.08, 0.5, 0.35))
	# the wardrobe (Cosmetics.look_of): the same mitts the figure wears, so what you bought shows
	# where you see it most. A little more self-light than the figure's, for dark rooms.
	var kind: String = look.get("mitt", "mitt")
	var mc: Color = look.get("mitt_col", Color(0, 0, 0, 0))
	var cuff: Material = on_top(satin(col, 0.45, Color.WHITE, 0.0, 0.0, 0.1, 0.3, 0.5)) if toy else null
	var knit_cuff := false
	match kind:
		"jet":
			mitt = on_top(satin(look.get("mitt_col", Color(0.035, 0.035, 0.045)), 0.1, Color.WHITE, 0.0, 0.0, 0.05, 0.14, 0.9))
			cuff = on_top(satin(look.get("mitt_col2", Color(0.95, 0.74, 0.34)), 0.28, Color.WHITE, 0.0, 0.0, 0.12, 0.3, 0.8))
		"knit":
			var kc: Color = look.get("mitt_col", Color(0.86, 0.3, 0.32))
			mitt = on_top(satin(kc, 0.8, kc.darkened(0.16), 0.0, 22.0, 0.1, 0.2, 0.3, 120.0, 0.9))
			cuff = on_top(satin(look.get("mitt_col2", CREAM), 0.8, CREAM.darkened(0.1), 0.0, 40.0, 0.1, 0.2, 0.3, 120.0, 0.9))
			knit_cuff = true
		_:
			if mc.a > 0.0 and not (toy and mc.is_equal_approx(Art.GRAPHITE)):
				mitt = on_top(satin(mc, 0.78, Color.WHITE, 0.0, 0.0, 0.1, 0.22, 0.3, 0.0, 0.9))
				cuff = null        # (as on the figure: a coloured mitt has no crew cuff)
	_mi(fp_mitt_mesh(side), mitt, sq, Vector3.ZERO)
	# the cuff: a soft round band over the wrist
	var wrist := FP_REACH * -0.084
	var along := Basis(Vector3.RIGHT, FP_REACH, Vector3.RIGHT.cross(FP_REACH)).get_euler()
	var band := cuff if cuff != null else mitt
	for c in [0.0, -0.03] if knit_cuff else [0.0]:
		_mi(csphere(0.084), band, sq, wrist + FP_REACH * c, Vector3(1.04, 0.34, 0.96), along)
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
static func fp_belly(col: Color, look := {}) -> Node3D:
	var root := Node3D.new()
	var m := _thief_palette(col, false)
	var sq := _joint(root, Vector3.ZERO)
	sq.name = "squash"
	var body: ShaderMaterial = m["body"]
	match look.get("body", "stripes"):      # the wardrobe's body pattern, as on the figure
		"pinstripe":
			body = satin(col, 0.72, CREAM, 13.0, 0.0, 0.05, 0.22, 0.32, 64.0, 0.8)
		"solid":
			body = satin(col, 0.32, CREAM, 0.0, 0.0, 0.05, 0.35, 0.65)
		"dots":
			body = satin_pattern(col, 1, CREAM, Color.WHITE, 5.2, 13.0, 0.5, 0.05)
		"camo":
			body = satin_pattern(col, 2, col.darkened(0.42), col.lerp(Color(0.95, 0.92, 0.8), 0.35), 4.6, 14.0, 0.62, 0.05)
	_mi(csphere(0.42), on_top(body), sq, Vector3.ZERO, Vector3(1.0, 1.12, 0.95))
	return root


# ---------------------------------------------------------------- animation (visual only)

## Hop / squash walk, idle breathing and look-around, blinks and moods. Visual only.
## `alert`: startled (big eyes, hands up, "o" mouth); `cuffed`: hands behind, dizzy eyes;
## `focus`: squinting down (lock-picking); `holding`: mittens forward around an item.
## Reactions (render-only): seconds since each one started, kept in the character's dict.
## animate_thief starts the ones it can see from its own inputs (walk start / stop, spotted,
## loot grabbed); Heist3D starts the rest from sim state it only reads (jump, land, shove,
## toss, bump, echo pop-in). Absent = long ago. Never written back to the sim.
const RX := ["spot", "loot", "pop", "start", "stop", "jump", "land", "shove", "toss", "bump", "huh", "startle", "em",
	"yawn", "scratch", "caught", "gotcha", "bonked", "high5", "meet", "dizzy", "watch", "stretch", "busted", "cheer", "tipout", "spill", "ohno"]
## Emotes (docs/ART_BIBLE.md section 7): kind -> seconds. "busted" is held instead (set_slump).
## The last eight are the emote wheel's (hold T), in wheel order (WHEEL; Actor.emote_bits).
const EMOTES := {"wave": 1.3, "thumbs": 1.0, "shh": 1.3, "victory": 1.1,
	"faint": 2.4, "twirl": 1.4, "bonk": 1.0, "sideeye": 1.9, "roll": 1.2, "slide": 1.7, "party": 1.3, "flex": 1.7}
## The emote wheel, clockwise from the top: [kind, label]. The index is the kind sent in the
## input frame (0-7), so this order is part of the recording format: append, never reorder.
const WHEEL := [["party", "Party"], ["twirl", "Twirl"], ["flex", "Flex"], ["slide", "Smug slide"],
	["faint", "Faint"], ["roll", "Egg roll"], ["sideeye", "Side-eye"], ["bonk", "Bonk"]]
const WHEEL_BODY := ["faint", "roll", "slide"]   # these move the whole figure (model transform)


## Play an emote (render only). One at a time: a new one replaces the one playing.
static func emote(c: Dictionary, kind: String) -> void:
	if not EMOTES.has(kind):
		return
	c["em"] = kind
	trigger(c, "em")


## Which way the faint keels over: always away from the third-person camera, which sits
## over the right shoulder (+1 swung the body into the camera).
static func _faint_side(_c: Dictionary) -> float:
	return -1.0


## The faint's keel-over, 0 standing .. 1 flat on its side.
static func _faint_k(ex: float) -> float:
	var k := smoothstep(0.25, 0.62, ex)
	return k * k * (1.0 - smoothstep(1.85, 2.3, ex))


## The emotes that move the whole figure (faint, egg roll, smug slide) turn and shift the
## model node (the feet included); written only while one plays, reset once after.
static func _em_body(c: Dictionary, em: String, ex: float, edur: float) -> void:
	var on := ex < edur and em in WHEEL_BODY
	if not on and not c.get("em_body", false):
		return
	var model: Node3D = c["model"]
	var pos := Vector3.ZERO
	var rot := Vector3.ZERO
	if c.has("soul") and (not on or em != "faint"):
		(c["soul"] as Node3D).visible = false
	if on:
		match em:
			"faint":       # keels over sideways (so a third-person camera behind sees it, not a back)
				var k := _faint_k(ex)
				var d := _faint_side(c)
				var th := 1.5 * k - 0.12 * _kick(ex - 0.62, 0.4, 2.0) * k
				rot.z = th * d
				pos.y = 0.5 * sin(th)
				# the tiny ghost puff that floats up while out cold (desktop: a new part)
				if not lite and not c["ghost"]:
					var soul := _soul(c)
					var u := clampf((ex - 0.7) / 1.2, 0.0, 1.0)
					soul.visible = u > 0.0 and u < 1.0
					if soul.visible:
						soul.position = Vector3(-d * 0.55 + 0.08 * sin(u * 9.0), 0.85 + 0.7 * u, 0.0)
						soul.scale = Vector3.ONE * (0.6 + 0.5 * sin(u * PI)) * (1.0 - smoothstep(0.8, 1.0, u))
			"roll":
				var u := smoothstep(0.15, 0.86, ex)
				var th := -TAU * u
				var h := 0.55
				rot.x = th
				pos = Vector3(0.0, h * (1.0 - cos(th)) + 0.18 * sin(u * PI), -h * sin(th))
			"slide":
				pos.z = 0.55 * smoothstep(0.1, 1.25, ex) * (1.0 - smoothstep(1.3, 1.65, ex))
				pos.y = 0.08 * _bump(ex - 1.3, 0.3)
	model.position = pos
	model.rotation = rot
	c["em_body"] = on


## The faint's ghost puff: a small echo-tinted wisp with two dot eyes, made the first time
## (desktop only; one alpha-blended, unshaded material, no shadow).
static func _soul(c: Dictionary) -> Node3D:
	if c.has("soul"):
		return c["soul"]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(Gfx.GHOST_TINT.lightened(0.5), 0.72)
	var eye_m := StandardMaterial3D.new()
	eye_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye_m.albedo_color = Color(0.1, 0.12, 0.2)
	var j := _joint(c["root"], Vector3.ZERO)
	var b := _mi(csphere(0.11), m, j, Vector3.ZERO, Vector3(1.0, 1.15, 0.9))
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tail := _mi(csphere(0.06), m, j, Vector3(0.03, -0.11, 0.0), Vector3(0.8, 1.2, 0.8))
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for sx in [-0.04, 0.04]:
		var e := _mi(csphere(0.016), eye_m, j, Vector3(sx, 0.02, -0.095), Vector3(1.0, 1.4, 0.5))
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	j.visible = false
	_same_layer(c, j)
	c["soul"] = j
	return j


## True while an emote is playing.
static func emoting(c: Dictionary) -> bool:
	return c.has("em") and _rx(c, "em") < float(EMOTES.get(c["em"], 0.0))


## Sitting (the hideout sofa): held while `on`; the body sits `lift` m up, feet dangling.
static func set_sit(c: Dictionary, on: bool, lift := 0.4) -> void:
	c["sit"] = on
	c["sit_lift"] = lift


## The slumped "busted" pose, held while `on` (the fail card); eases in and out.
static func set_slump(c: Dictionary, on: bool) -> void:
	c["slump"] = on


static func trigger(c: Dictionary, kind: String) -> void:
	c[_key(kind)] = 0.0
	c["rx_live"] = true


## "rx_<kind>", built once per kind (the per-frame paths used to build ~40 strings per figure).
static var _rx_keys := {}
static func _key(kind: String) -> String:
	var k = _rx_keys.get(kind)
	if k == null:
		k = "rx_" + kind
		_rx_keys[kind] = k
	return k


static func _rx(c: Dictionary, kind: String) -> float:
	return float(c.get(_key(kind), 99.0))


const RX_EXPIRE := 5.0    # s: every reaction is over by then (the longest, the yawn, is 2.2 s)


## Advance the reaction timers. A timer past RX_EXPIRE is dropped (reads as "long ago", 99),
## so an idle figure with nothing playing costs one lookup here.
static func _tick_rx(c: Dictionary, delta: float) -> void:
	if not c.get("rx_live", false):
		return
	var any := false
	for k: String in RX:
		var key := _key(k)
		if c.has(key):
			var t: float = float(c[key]) + delta
			if t > RX_EXPIRE:
				c.erase(key)
			else:
				c[key] = t
				any = true
	c["rx_live"] = any


## 0 -> 1 -> 0 over `dur` seconds (a smooth bump), 0 outside.
static func _bump(x: float, dur: float) -> float:
	return sin(x / dur * PI) if x > 0.0 and x < dur else 0.0


## A settling wobble: starts at 0, swings `freq` half-cycles and dies out over `dur`.
static func _kick(x: float, dur: float, freq := 3.0) -> float:
	if x <= 0.0 or x >= dur:
		return 0.0
	var u := x / dur
	return sin(u * PI * freq) * (1.0 - u) * (1.0 - u)


## The sweat drop and the dizzy stars: made the first time they are needed (hidden parts
## cost no draws), on the character's pivot.
static func _fx_parts(c: Dictionary) -> Dictionary:
	if c.has("fx"):
		return c["fx"]
	var pivot: Node3D = c["pivot"]
	var drop_m := StandardMaterial3D.new()
	drop_m.albedo_color = Color(0.62, 0.86, 1.0)
	drop_m.roughness = 0.08
	drop_m.emission_enabled = true
	drop_m.emission = Color(0.35, 0.6, 0.9)
	drop_m.emission_energy_multiplier = 0.5
	var drop := _mi(csphere(0.05), drop_m, pivot, Vector3(0.3, 0.98, -0.22), Vector3(0.8, 1.25, 0.8))
	drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drop.visible = false
	var star_m := StandardMaterial3D.new()
	star_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_m.albedo_color = Color(1.0, 0.86, 0.4)
	var ring := _joint(pivot, Vector3(0, 1.2, 0))
	for i in 3:
		var st := _mi(csphere(0.04), star_m, ring, Vector3(cos(i * TAU / 3.0), 0, sin(i * TAU / 3.0)) * 0.26,
			Vector3(1.0, 1.0, 0.45))
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visible = false
	# the loot twinkle: four little gold glints spiralling up off the lifted loot
	var tw := _joint(pivot, Vector3(0, 0.95, -0.25))
	for i in 4:
		var g := _mi(csphere(0.06), star_m, tw, Vector3.ZERO, Vector3(1.0, 1.0, 0.4))
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tw.visible = false
	c["fx"] = {"drop": drop, "stars": ring, "twinkle": tw}
	_same_layer(c, drop)
	_same_layer(c, ring)
	_same_layer(c, tw)
	return c["fx"]


## Parts made after the figure got its render layer (Heist3D sets c["layer"]: your own body is
## on a layer your first-person camera never draws) join that layer too, so a sweat drop,
## dizzy stars or the faint's ghost puff never float in your own first-person view.
static func _same_layer(c: Dictionary, n: Node) -> void:
	var lay: int = c.get("layer", 1)
	if lay != 1:
		load("res://scripts/heist3d.gd").set_layers(n, lay)     # (by path: scripts/web_loader.gd)


## The echo's "materialise" ring: a thin ghost-tinted ring on the floor that spreads and
## fades as the echo pops in (made once per echo, hidden after).
static func _pop_ring(c: Dictionary) -> MeshInstance3D:
	if c.has("pop_ring"):
		return c["pop_ring"]
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.5
	tm.rings = 24
	tm.ring_segments = 4
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.no_depth_test = false
	var col: Color = c.get("tint", Gfx.GHOST_TINT)
	m.albedo_color = Color(col.r, col.g, col.b, 0.0)
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(1.0, 0.08, 1.0)
	mi.position.y = 0.03
	(c["root"] as Node3D).add_child(mi)
	c["pop_ring"] = mi
	return mi


static func animate_thief(c: Dictionary, delta: float, t: float, walking: bool, alert: bool, carrying_loot: bool,
		holding := false, cuffed := false, focus := false) -> void:
	var seed: float = c.get("seed", 0.0)
	# reactions: edges this function can see for itself (only when time runs: the cutscenes
	# pose with delta 0 and stay exactly as they were)
	if delta > 0.0:
		_tick_rx(c, delta)
		if c.has("was_walk") and walking != c["was_walk"] and not cuffed:
			trigger(c, "start" if walking else "stop")
		if alert and not cuffed and not c.get("was_alert", true):
			trigger(c, "spot")
		if carrying_loot and not c.get("was_loot", true):
			trigger(c, "loot")
			c["bag_n"] = int(c.get("bag_n", 0)) + 1      # every grab this loop: the bag fills out
		c["was_walk"] = walking
		c["was_alert"] = alert and not cuffed
		c["was_loot"] = carrying_loot
		var still: float = c.get("still", 0.0)
		var posed: bool = c.get("pose", "") in ["nap", "feed"]     # hideout idlers: no fidgets
		c["still"] = 0.0 if (walking or alert or cuffed or holding or focus or posed) else still + delta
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
	var sy := 1.0 + 0.06 * s * amp - 0.1 * land + breathe + 0.04 * ak
	var pivot: Node3D = c["pivot"]
	var hop := 0.12 * pow(s, 0.8) * amp          # a little hop in every step
	if c["ghost"]:
		hop += 0.1 + sin(t * 2.4 + seed) * 0.04  # ghosts float
	var look := sin(t * 0.45 + seed * 3.0)
	var idle := (1.0 - amp) * (1.0 - ak)
	var look_k := signf(look) * smoothstep(0.55, 0.95, absf(look)) * idle
	var rot := Vector3(-0.1 * amp - (0.06 if focus else 0.0), look_k * 0.3,
		sin(ph) * 0.07 * amp + 0.02 * sin(t * 0.8 + seed) * idle)
	if cuffed:
		rot.z += 0.12 + 0.1 * sin(t * 3.2)         # dizzy rocking
		rot.x += 0.05 * sin(t * 2.1)
	# --- reactions on the body: squash & stretch, anticipation, landing bounce
	var x := _rx(c, "start")                      # set off: a quick crouch, then a stretch into the lean
	sy += -0.1 * _bump(x, 0.08) + 0.08 * _bump(x - 0.07, 0.16)
	rot.x += -0.14 * _bump(x - 0.05, 0.22)
	x = _rx(c, "stop")                            # pull up: tip forward, squash, settle
	sy += -0.1 * _kick(x, 0.55, 2.0)
	rot.x += -0.2 * _kick(x, 0.55, 2.0)
	x = _rx(c, "jump")                            # anticipation crouch before the hop up
	sy += -0.22 * _bump(x, 0.12) + 0.2 * _bump(x - 0.1, 0.26)
	x = _rx(c, "land")                            # landing bounce
	sy += -0.24 * _bump(x, 0.12) + 0.08 * _kick(x - 0.1, 0.45, 2.0)
	x = _rx(c, "spot")                            # spotted: a startled jump (feet and all)
	var rhop := 0.3 * _bump(x, 0.36)
	sy += 0.16 * _bump(x, 0.2) - 0.18 * _bump(x - 0.32, 0.14) + 0.05 * _kick(x - 0.44, 0.4, 2.0)
	x = _rx(c, "loot")                            # loot grabbed: a happy squish and a bounce
	sy += -0.17 * _bump(x, 0.12) + 0.12 * _kick(x - 0.1, 0.7, 2.5)
	rhop += 0.13 * _bump(x - 0.1, 0.26)
	x = _rx(c, "shove")                           # rear back, then lunge
	rot.x += 0.16 * _bump(x, 0.08) - 0.3 * _bump(x - 0.07, 0.2)
	x = _rx(c, "bump")                            # shoved: a stumble wobble
	rot.z += 0.36 * _kick(x, 0.7, 3.0)
	rot.x += 0.12 * _bump(x, 0.25)
	sy += -0.1 * _bump(x, 0.1)
	x = _rx(c, "caught")                          # cuffed: a startled pop up, a big squash, a wobbly settle
	rhop += 0.2 * _bump(x, 0.22)
	sy += 0.14 * _bump(x, 0.14) - 0.3 * _bump(x - 0.2, 0.18) + 0.1 * _kick(x - 0.36, 0.7, 2.5)
	rot.z += 0.2 * _kick(x - 0.3, 0.9, 3.5)
	# --- idle fidgets after ~3 s standing still: look around, wobble, stretch, a little hop
	var still: float = c.get("still", 0.0)
	var fid := -1
	var fx := 0.0
	var fenv := 0.0
	if still > 3.0:
		fx = fposmod(still - 3.0, 4.5)
		var n := int(floorf((still - 3.0) / 4.5))
		fid = int(n + seed * 7.0) % 7
		fenv = _bump(fx, 1.6)
		if fid >= 4:          # some fidgets are emotes: a wave, a thumbs-up, a "shh"
			if c.get("fid_n", -1) != n and delta > 0.0 and not emoting(c):     # (never over a wheel emote)
				emote(c, ["wave", "thumbs", "shh"][fid - 4])
			fid = -1
		c["fid_n"] = n
		match fid:
			0:
				rot.y += sin(fx / 1.6 * TAU) * 0.55 * fenv
			1:
				rot.z += sin(fx * 9.0) * 0.08 * fenv
			2:
				sy += 0.12 * fenv
			3:
				if c.get("sit", false):
					pass                     # seated: a foot swing instead (feet, below)
				else:
					var hp := absf(sin(fx / 1.6 * TAU))
					rhop += 0.1 * hp * fenv
					sy += -0.08 * pow(1.0 - hp, 6.0) * fenv
	# --- emotes (wave, thumbs-up, shh, victory hop) and the held "busted" slump
	var em: String = c.get("em", "")
	var ex := _rx(c, "em")
	var edur: float = EMOTES.get(em, 0.0)
	var eenv := 0.0
	if ex < edur:
		eenv = smoothstep(0.0, 0.15, ex) * (1.0 - smoothstep(edur - 0.25, edur, ex))
		match em:
			"wave":
				rot.z += -0.08 * eenv + 0.05 * sin(ex * 7.0) * eenv     # sway with the wave
				sy += 0.04 * eenv
			"thumbs":
				sy += -0.08 * _bump(ex, 0.12) + 0.08 * _kick(ex - 0.1, 0.7, 2.0)
				rot.x += -0.06 * eenv
			"shh":
				sy += -0.06 * eenv
				rot.x += -0.1 * eenv
				rot.y += 0.25 * sin(ex * 4.0) * eenv
			"victory":
				sy += -0.2 * _bump(ex, 0.14) + 0.18 * _bump(ex - 0.12, 0.3) - 0.14 * _bump(ex - 0.55, 0.12)
				rhop += 0.38 * _bump(ex - 0.12, 0.45)
				rot.y += TAU * smoothstep(0.15, 0.6, ex) * (1.0 if seed < 0.5 else -1.0)   # a twirl
			"faint":       # a wobble, a stiff keel over backwards, legs up, then a sheepish spring back
				rot.z += 0.16 * _kick(ex, 0.4, 3.0)
				sy += 0.06 * _bump(ex, 0.25)
			"twirl":       # spin-to-win: two turns on one toe, arms out, a hop and a squashy landing
				rot.y += 2.0 * TAU * smoothstep(0.08, 1.1, ex) * (1.0 if seed < 0.5 else -1.0)
				rhop += 0.22 * _bump(ex - 0.1, 1.0)
				sy += 0.08 * _bump(ex - 0.1, 1.0) - 0.16 * _bump(ex - 1.08, 0.2)
				rot.z += 0.12 * sin(ex * 9.0) * _bump(ex - 0.1, 1.0)
			"bonk":        # wind up (lean back), then a bop forward
				rot.x += 0.14 * _bump(ex, 0.3) - 0.24 * _bump(ex - 0.28, 0.3)
				sy += 0.06 * _bump(ex, 0.3) - 0.1 * _bump(ex - 0.32, 0.16)
			"sideeye":     # a slow suspicious lean, a sidelong squint
				var sd := 1.0 if seed < 0.5 else -1.0
				rot.z += 0.24 * sd * eenv
				rot.y += -0.32 * sd * eenv
				rot.x += -0.05 * eenv
				sy += -0.03 * eenv
			"roll":        # tuck, then a forward roll (the model turns; see below)
				sy += -0.2 * _bump(ex, 0.18) - 0.12 * smoothstep(0.1, 0.2, ex) * (1.0 - smoothstep(0.8, 0.9, ex)) \
					- 0.14 * _bump(ex - 0.86, 0.16) + 0.06 * _kick(ex - 1.0, 0.2, 2.0)
			"slide":       # leaning back, smug, gliding backwards
				rot.x += 0.12 * eenv
				rot.z += 0.06 * sin(ex * 4.5) * eenv
			"party":       # crouch, then a big jump with both arms up
				sy += -0.22 * _bump(ex, 0.14) + 0.18 * _bump(ex - 0.12, 0.3) - 0.14 * _bump(ex - 0.6, 0.14)
				rhop += 0.42 * _bump(ex - 0.12, 0.48)
			"flex":        # chest out, belly puffed, pulsing with each flex
				sy += -0.17 * eenv + 0.03 * sin(ex * 14.0) * eenv
				rot.x += 0.1 * eenv
				rhop += 0.08 * _bump(ex, 0.22)
		# every wheel emote: a small anticipation squash going in and a springy settle coming out
		if em in ["twirl", "flex", "slide", "sideeye", "bonk"]:
			sy += -0.07 * _bump(ex, 0.1)
		if em in WHEEL_BODY or em in ["twirl", "flex", "party", "sideeye", "bonk"]:
			sy += 0.05 * _kick(ex - (edur - 0.28), 0.45, 2.0)
	x = _rx(c, "loot") - 0.5                      # ...then a proud chest-out for a second
	rot.x += 0.12 * _bump(x, 1.1)
	sy += 0.04 * _bump(x, 1.1)
	x = _rx(c, "meet")                            # an echo bumping into its own player: "eep!"
	rhop += 0.22 * _bump(x, 0.3)
	sy += 0.12 * _bump(x, 0.14) - 0.14 * _bump(x - 0.28, 0.14)
	rot.x += 0.12 * _bump(x, 0.4)
	x = _rx(c, "busted")                          # caught out: the egg rocks side to side and settles
	rot.z += 0.2 * sin(x * 8.0) * exp(-x * 1.6) * smoothstep(0.0, 0.08, x)
	sy += -0.1 * _bump(x, 0.25)
	x = _rx(c, "cheer")                           # the win: a big crouch, a leap, arms flung up
	sy += -0.16 * _bump(x, 0.18) + 0.1 * _bump(x - 0.2, 0.35) + 0.05 * _kick(x - 0.75, 0.5, 2.0)
	rhop += 0.5 * _bump(x - 0.16, 0.55)
	rot.x += -0.12 * _bump(x - 0.16, 0.55)
	x = _rx(c, "ohno")                            # a crewmate's "oh no!": a gasp back, a worried sway
	rot.x += 0.1 * _bump(x, 0.3) * 1.0
	rot.z += 0.06 * sin(x * 5.0) * _bump(x - 0.2, 2.2)
	sy += 0.06 * _bump(x, 0.25) - 0.04 * _bump(x - 0.3, 2.0)
	x = _rx(c, "tipout")                          # tipping the bag out: lean forward, shake shake
	rot.x += 0.22 * _bump(x, 1.6) + 0.04 * sin(x * 30.0) * _bump(x - 0.3, 1.1)
	x = _rx(c, "dizzy")                           # the rewind: a woozy wobble
	rot.z += 0.16 * sin(x * 11.0) * _bump(x, 1.4)
	x = _rx(c, "high5")                           # high five: lean in towards the partner
	rot.z += -0.24 * float(c.get("h5_side", 1.0)) * _bump(x, 0.7)
	sy += -0.12 * _bump(x - 0.28, 0.12) + 0.05 * _kick(x - 0.36, 0.4, 2.0)
	x = _rx(c, "bonked") - 0.33                   # bonked by a crewmate: squashed flat, a dizzy wobble
	sy += -0.3 * _bump(x, 0.16) + 0.1 * _kick(x - 0.14, 0.6, 3.0)
	rot.z += 0.22 * _kick(x - 0.1, 0.9, 3.5)
	var slump_k: float = move_toward(float(c.get("slump_k", 0.0)), 1.0 if c.get("slump", false) else 0.0,
		maxf(delta, 0.0) * 2.5)
	c["slump_k"] = slump_k
	if slump_k > 0.0:
		sy += (-0.13 + 0.02 * sin(t * 1.3 + seed)) * slump_k        # a slow sigh
		rot.x += 0.16 * slump_k                                     # sits back on its bottom (face stays up)
		rot.z += (0.17 + 0.05 * sin(t * 0.9 + seed)) * slump_k      # a sulky sideways tilt
	var sit_k: float = move_toward(float(c.get("sit_k", 0.0)), 1.0 if c.get("sit", false) else 0.0, maxf(delta, 0.0) * 3.0)
	c["sit_k"] = sit_k
	var sit_y := float(c.get("sit_lift", 0.4)) / THIEF_SCALE * smoothstep(0.0, 1.0, sit_k)
	if sit_k > 0.0:
		rot.x += 0.14 * sit_k                     # leaning back into the cushions
		sy += -0.05 * sit_k
	var pose: String = c.get("pose", "")        # hideout idlers (HideoutWorld): held poses
	if pose == "nap":                            # dozing on the sofa: slow deep breaths, head lolling
		sy += 0.035 * sin(t * 1.1 + seed)
		rot.z += 0.2 + 0.03 * sin(t * 0.55 + seed)
		rot.x += 0.12
	elif pose == "ponder":                       # reading the map: a thoughtful lean
		rot.x += -0.06
		rot.z += 0.06 * sin(t * 0.4 + seed)
	elif pose == "feed":                         # leaning over the tank
		rot.x += -0.12
	pivot.position.y = hop + rhop + sit_y
	pivot.scale = Vector3(1.0 / sqrt(sy), sy, 1.0 / sqrt(sy))
	pivot.rotation = rot
	# echo spawn: a soft pop-in with a little overshoot
	x = _rx(c, "pop")
	if x < 0.45:
		var u := x / 0.45
		var k := 1.0 - pow(1.0 - u, 3.0) + 0.22 * sin(u * TAU) * (1.0 - u)
		(c["model"] as Node3D).scale = Vector3.ONE * THIEF_SCALE * maxf(0.01, k)
	elif x < 99.0 and c.get("popped") != true:
		(c["model"] as Node3D).scale = Vector3.ONE * THIEF_SCALE
		c["popped"] = true
	_em_body(c, em, ex, edur)
	var feet: Array = c["feet"]
	for i in 2:
		var sw := sin(ph) * (1.0 if i == 0 else -1.0)
		var f: Node3D = feet[i]
		# every frame from the rest pose under the body: the Faint's legs-up blend below used to
		# leave both feet stuck out to one side, turned on edge, for good once it ended
		f.position.x = 0.16 * (-1.0 if i == 0 else 1.0)
		f.position.y = 0.06 + maxf(0.0, sw) * 0.09 * amp + rhop * 0.85
		f.position.z = -0.03 + sw * 0.16 * amp
		f.rotation = Vector3(maxf(0.0, sw) * 0.35 * amp, 0.0, 0.0)
		if fid == 1 and i == 0:
			f.rotation.x += absf(sin(fx * 9.0)) * 0.3 * fenv      # a toe tap while wobbling
		if eenv > 0.0 and em == "slide":   # feet slide alternately, one up on its toe
			var fs := sin(ex * 9.0 + i * PI)
			f.position.z += 0.14 * fs * eenv
			f.position.y += 0.05 * maxf(0.0, -fs) * eenv
			f.rotation.x += 0.5 * maxf(0.0, -fs) * eenv
		elif em == "faint" and ex < edur:     # legs in the air (model +x·side is up once keeled over), kicking
			var lk := _faint_k(ex)
			var d := _faint_side(c)
			f.position = f.position.lerp(Vector3(d * (0.36 + 0.05 * sin(t * 15.0 + i * PI) * smoothstep(0.7, 0.9, ex)),
				0.14, 0.13 * (-1.0 if i == 0 else 1.0)), lk)
			f.rotation = f.rotation.lerp(Vector3(0, 0, d * 1.4), lk)
		if sit_k > 0.0:       # seated: feet out in front, dangling (a little swing now and then)
			var swing := sin(t * 5.0 + i * PI) * 0.06 * (fenv if fid == 3 else 0.15)
			f.position = f.position.lerp(Vector3(f.position.x, sit_y + 0.02, -0.36 + swing), sit_k)
			f.rotation.x = lerpf(f.rotation.x, -0.5, sit_k)
	var hands: Array = c["hands"]
	var cheer := _bump(_rx(c, "loot"), 0.7) + _bump(_rx(c, "spot"), 0.5) * 0.6
	var shove_k := _bump(_rx(c, "shove") - 0.05, 0.26)
	var toss_x := _rx(c, "toss")
	for i in 2:
		var sx := -1.0 if i == 0 else 1.0
		var p := Vector3(0.45 * sx, 0.47 + 0.015 * sin(t * 2.2 + seed + i) * (1.0 - amp) - 0.03 * land,
			sin(ph) * 0.14 * amp * sx)
		p.y += 0.25 * ak + 0.32 * cheer + (0.28 * fenv if fid == 2 else 0.0)
		p.x += 0.04 * sx * ak
		if cuffed:
			p = Vector3(0.2 * sx, 0.5, 0.36)
		elif holding:
			p = Vector3(0.3 * sx, 0.58, -0.36)
		elif focus:
			p = Vector3(0.22 * sx, 0.55 + 0.01 * sin(t * 9.0 + i * 2.0), -0.4)
		p = p.lerp(Vector3(0.24 * sx, 0.58, -0.5), shove_k)       # both mitts forward
		if eenv > 0.0:
			match em:
				"wave":
					if i == 1:
						p = p.lerp(Vector3(0.56 + 0.11 * sin(ex * 14.0), 1.12, -0.12), eenv)
				"thumbs":
					if i == 1:
						p = p.lerp(Vector3(0.5, 0.62 + 0.05 * _kick(ex - 0.1, 0.7, 2.0), -0.3), eenv)
				"shh":
					if i == 1:
						p = p.lerp(Vector3(0.06, 0.66, -0.47), eenv)
				"victory":
					p = p.lerp(Vector3(0.42 * sx, 1.08, -0.05), eenv)
				"faint":       # a hand to the brow on the way down, then arms flopped out
					var lk := _faint_k(ex)
					if i == 1:
						p = p.lerp(Vector3(0.22, 1.0, -0.42), _bump(ex, 0.6))
					p = p.lerp(Vector3(0.62 * sx, 0.55, -0.1), lk)
				"twirl":
					p = p.lerp(Vector3(0.66 * sx, 0.78, 0.0), eenv)
				"bonk":        # the right mitt up behind the head, then down on the crewmate in front
					if i == 1:
						p = p.lerp(Vector3(0.3, 1.25, 0.18), _bump(ex, 0.34))
						p = p.lerp(Vector3(0.18, 0.86, -0.72), _bump(ex - 0.28, 0.5))
				"sideeye":
					p = p.lerp(Vector3(0.38 * sx, 0.5, -0.32), eenv)     # mitts together: scheming
				"roll":
					var rk := smoothstep(0.1, 0.2, ex) * (1.0 - smoothstep(0.82, 0.92, ex))
					p = p.lerp(Vector3(0.3 * sx, 0.55, -0.3), rk)
					p = p.lerp(Vector3(0.6 * sx, 0.95, -0.1), _bump(ex - 0.88, 0.32))   # ta-da
				"slide":
					p = p.lerp(Vector3(0.5 * sx, 0.5 + 0.04 * sin(ex * 9.0 + i * PI), 0.1), eenv)
				"party":
					p = p.lerp(Vector3(0.52 * sx, 1.15 + 0.05 * sin(ex * 26.0 + i * PI), -0.1), eenv)
				"flex":        # arms bent at the shoulders, mitts pumping in turn
					var pump := maxf(0.0, sin(ex * 7.0 + (0.0 if i == 0 else PI)))
					p = p.lerp(Vector3(0.6 * sx, 0.74 + 0.07 * pump, 0.02 - 0.04 * pump), eenv)
		var chx := _rx(c, "cheer")
		if chx < 1.0:
			p = p.lerp(Vector3(0.62 * sx, 1.08, -0.05), _bump(chx - 0.12, 0.8))     # (beside the hat: higher, they left the body)
		var ohx := _rx(c, "ohno")
		if ohx < 2.6:                                                # mitts to the cheeks
			p = p.lerp(Vector3(0.3 * sx, 0.86, -0.36), _bump(ohx - 0.05, 2.5))
		var tox := _rx(c, "tipout")
		if tox < 1.6:                                                # both mitts up holding the bag over the head
			p = p.lerp(Vector3(0.24 * sx, 1.35 + 0.03 * sin(tox * 30.0), -0.1), _bump(tox, 1.6))
		var h5x := _rx(c, "high5")
		if h5x < 0.75 and sx == float(c.get("h5_side", 1.0)):        # the slap: up, out, smack
			p = p.lerp(Vector3(0.95 * sx, 1.02, -0.08), _bump(h5x, 0.75))
		elif h5x < 0.75:                                             # the other mitt: a fist pump
			p = p.lerp(Vector3(0.3 * sx, 0.78, -0.3), _bump(h5x, 0.75))
		if slump_k > 0.0:
			p = p.lerp(Vector3(0.4 * sx, 0.3, -0.08), slump_k)       # arms hang
		if sit_k > 0.0 and eenv <= 0.0 and fid != 2:
			p = p.lerp(Vector3(0.42 * sx, 0.4, -0.12), sit_k * 0.7)  # mitts resting on the seat
		if eenv <= 0.0 and i == 1:
			if pose == "nap":
				p = Vector3(0.22, 0.42 + 0.02 * sin(t * 1.1 + seed), -0.36)       # on the belly
			elif pose == "ponder":
				p = Vector3(0.12, 0.62, -0.46)                                       # mitt to the chin
			elif pose == "tinker":                                                   # tapping at the bench
				p = Vector3(0.2, 0.86 + 0.03 * absf(sin(t * 7.0 + seed)), -0.5)
			elif pose == "feed":                                                     # sprinkling flakes
				p = Vector3(0.2 + 0.03 * sin(t * 2.0), 0.98 + 0.025 * absf(sin(t * 11.0)), -0.5)
		elif eenv <= 0.0 and pose == "nap":
			p = Vector3(-0.3, 0.42 + 0.02 * sin(t * 1.1 + seed), -0.3)
		elif eenv <= 0.0 and pose == "tinker":
			p = Vector3(-0.22, 0.84, -0.46 + 0.02 * sin(t * 3.0))           # holding the work steady
		if i == 1 and toss_x < 0.35:                               # wind up back, then fling forward
			p = p.lerp(Vector3(0.38, 0.85, 0.25), _bump(toss_x, 0.1))
			p = p.lerp(Vector3(0.3, 0.7, -0.5), _bump(toss_x - 0.08, 0.25))
		hands[i].position = p
		hands[i].rotation = Vector3(0.0, 0.0, -0.4 * sx * maxf(ak, cheer))
		hands[i].scale = Vector3.ONE * (1.0 + 0.3 * eenv if i == 1 and (em == "wave" or em == "thumbs") else 1.0)
		if eenv > 0.0 and em == "flex":
			hands[i].scale = Vector3.ONE * (1.0 + (0.4 + 0.18 * maxf(0.0, sin(ex * 7.0 + (0.0 if i == 0 else PI)))) * eenv)
			hands[i].rotation.z += 0.6 * sx * eenv
		elif eenv > 0.0 and em == "bonk" and i == 1:
			hands[i].scale = Vector3.ONE * (1.0 + 0.35 * eenv)
		if i == 1 and eenv > 0.0:
			if em == "wave":
				hands[i].rotation.z += (0.5 * sin(ex * 16.0) - 0.3) * eenv
			elif em == "thumbs":
				hands[i].rotation = hands[i].rotation.lerp(Vector3(-0.1, 0.25, -0.45), eenv)   # thumb straight up
	# eyes: blink, squint when focused, squash then pop wide when startled, happy arcs on
	# loot, dizzy when cuffed; the pupils lead into a turn
	var bt := fposmod(t + seed * 1.37, 3.4)
	var blink := bt < 0.11 or (fposmod(t * 0.29 + seed, 1.0) < 0.3 and bt > 0.22 and bt < 0.31)
	var open := 0.55 if focus else 1.0
	if blink and ak < 0.5:
		open = 0.1
	var spot_x := _rx(c, "spot")
	var happy := _bump(_rx(c, "loot"), 1.0)
	if eenv > 0.0 and em != "shh" and em != "sideeye" and em != "faint" and em != "bonk" and em != "slide":
		happy = maxf(happy, eenv)
	if em == "shh":
		open *= 1.0 - 0.3 * eenv                                    # a sly half-look
	elif em == "sideeye" or em == "slide":
		open *= 1.0 - 0.55 * eenv                                   # narrowed: suspicious / smug
	elif em == "bonk":
		open *= 1.0 - 0.35 * _bump(ex - 0.2, 0.5)
	elif em == "faint" and ex < edur:
		open = lerpf(open, 0.08, _faint_k(ex))                      # out cold
	if c.get("pose", "") == "nap":
		open = 0.08                                                 # fast asleep
	elif c.get("pose", "") == "feed":
		open *= 0.8
	open *= 1.0 - 0.45 * _bump(spot_x, 0.07)                       # squash first...
	var big := 1.0 + 0.3 * ak + 0.25 * _bump(spot_x - 0.05, 0.8)  # ...then pop wide
	open = lerpf(open, 0.32, smoothstep(0.0, 0.3, happy))
	var turn := 0.0
	var root: Node3D = c.get("root")
	if delta > 0.0 and root != null:
		var yaw := root.rotation.y
		var dy := wrapf(yaw - float(c.get("yaw_prev", yaw)), -PI, PI) / delta
		c["yaw_prev"] = yaw
		c["turn"] = lerpf(float(c.get("turn", 0.0)), clampf(dy * 0.3, -1.0, 1.0), minf(1.0, delta * 12.0))
	turn = c.get("turn", 0.0)
	var off := Vector2(look_k * 0.025 + sin(t * 0.37 + seed) * 0.006 * idle - turn * 0.03,
		0.004 * sin(t * 0.7 + seed) - 0.008 * amp)
	if fid == 0:
		off.x -= sin(fx / 1.6 * TAU) * 0.03 * fenv
	if focus:
		off = Vector2(0.0, -0.025)
	elif cuffed:
		off = Vector2(cos(t * 6.0), sin(t * 6.0)) * 0.024
	off.y += 0.02 * happy
	if em == "shh":
		off.x += 0.03 * sin(ex * 4.0) * eenv
	elif em == "sideeye":
		off.x += 0.045 * (1.0 if seed < 0.5 else -1.0) * smoothstep(0.2, 0.6, ex) * eenv
		off.y -= 0.01 * eenv
	if c.get("pose", "") == "feed":
		off.y -= 0.02                                               # watching the fish
	if c.has("glance_t") and delta > 0.0:                          # a glance at a crewmate nearby
		c["glance"] = lerpf(float(c.get("glance", 0.0)), float(c["glance_t"]), minf(1.0, delta * 6.0))
	var glc: float = c.get("glance", 0.0)
	if absf(glc) > 0.01 and not focus and not cuffed:
		off.x += 0.035 * glc
		(c["pivot"] as Node3D).rotation.y -= 0.2 * glc
	var dz := _bump(_rx(c, "dizzy"), 1.4)
	if dz > 0.0:                                                  # pupils spin, then a slow blink
		off = off.lerp(Vector2(cos(t * 9.0), sin(t * 9.0)) * 0.024, dz)
		open *= 1.0 - 0.8 * _bump(_rx(c, "dizzy") - 1.0, 0.3)
	var bx := _rx(c, "busted")
	if bx < 2.4:                                                  # big wet eyes, then a sad squint
		big *= 1.0 + 0.2 * _bump(bx, 0.6)
		open *= 1.0 - 0.35 * smoothstep(0.6, 1.0, bx) * (1.0 - smoothstep(2.0, 2.4, bx))
		off.y -= 0.02 * smoothstep(0.0, 0.4, bx)
	var ohk := _bump(_rx(c, "ohno"), 2.6)
	if ohk > 0.0:
		big *= 1.0 + 0.22 * ohk
	var mt := _bump(_rx(c, "meet"), 0.6)
	if mt > 0.0:
		big *= 1.0 + 0.3 * mt
	var bonked := _bump(_rx(c, "bonked") - 0.33, 0.9)
	var bonk_stars := bonked > 0.0 and not lite      # (the browser keeps the squash, not the extra stars)
	if bonked > 0.0:
		open *= 1.0 - 0.5 * bonked
	if slump_k > 0.0:
		open *= 1.0 - 0.5 * slump_k
		off.y -= 0.03 * slump_k
	for i in 2:
		c["eyes"][i].scale = Vector3(big, big * open, big)
		var pu: Node3D = c["pupils"][i]
		pu.position = Vector3(off.x, -0.005 + off.y, -0.052)
		pu.scale = Vector3.ONE * (1.0 - 0.25 * ak - 0.15 * _bump(spot_x - 0.05, 0.6))
	c["mouth"].visible = (ak > 0.3 or cuffed or slump_k > 0.5 or (em == "faint" and _faint_k(ex) > 0.3)) and happy < 0.2
	c["mouth"].scale = Vector3(1.0, 0.8, 1.0) * (0.7 if cuffed else 1.0 + 0.5 * ak)
	# the grin opens for a happy moment and stays for as long as `joy` is set (the win scene)
	var joy := 0.0
	if c.has("joy"):
		c["joy_k"] = move_toward(float(c.get("joy_k", 0.0)), float(c["joy"]), delta * 5.0)
		joy = c["joy_k"]
		if joy > 0.4:
			c["mouth"].visible = false
	var grin_k := maxf(happy, joy)
	var grin: Node3D = c["grin"]
	var grins: bool = grin_k > 0.15 and not c["mouth"].visible
	if grin.visible != grins:
		grin.visible = grins
	if grins:           # (a chuckle runs through it)
		grin.scale = Vector3(0.7 + 0.3 * grin_k, grin_k * (0.92 + 0.08 * sin(t * 9.0 + seed * 7.0)), 1.0)
	c["smirk"].visible = not c["mouth"].visible and not grins
	# the sweat drop (spotted) and the dizzy stars (cuffed)
	var drop_x := minf(spot_x, _rx(c, "caught"))   # spotted or cuffed: the sweat drop
	var need_drop := drop_x < 1.3
	var tear_x := _rx(c, "busted") - 0.5          # a fail: one fat tear rolls down the cheek
	var tear := tear_x > 0.0 and tear_x < 1.6
	if tear:
		need_drop = true
	if _rx(c, "busted") < 2.2 and not lite:
		bonk_stars = true                         # ... under a little ring of dizzy stars
	var loot_x := _rx(c, "loot")
	if loot_x < 0.8 and not c.has("fx"):
		_fx_parts(c)
	if c["ghost"] and _rx(c, "pop") < 0.7:
		var pr := _pop_ring(c)
		var u := _rx(c, "pop") / 0.7
		pr.visible = true
		pr.scale = Vector3(0.4 + 1.1 * (1.0 - pow(1.0 - u, 2.0)), 0.08, 0.4 + 1.1 * (1.0 - pow(1.0 - u, 2.0)))
		var rm: StandardMaterial3D = pr.material_override
		rm.albedo_color.a = 0.9 * (1.0 - u) * smoothstep(0.0, 0.08, u)
	elif c.has("pop_ring") and c["pop_ring"].visible:
		c["pop_ring"].visible = false
	if need_drop or cuffed or bonk_stars or c.has("fx"):
		var fxp := _fx_parts(c)
		var seen: bool = float(c.get("fade", 1.0)) > 0.5
		var drop: Node3D = fxp["drop"]
		drop.visible = need_drop and seen and (drop_x > 0.12 or tear)
		if tear and drop.visible and drop_x >= 1.3:
			var tk := clampf(tear_x / 1.6, 0.0, 1.0)
			drop.position = Vector3(0.12, 0.83 - 0.3 * tk * tk, -0.38 + 0.06 * tk)
			drop.scale = Vector3(0.7, 1.1, 0.7) * smoothstep(0.0, 0.1, tk) * (1.0 - smoothstep(0.8, 1.0, tk))
		elif drop.visible:
			var dk := clampf((drop_x - 0.12) / 1.1, 0.0, 1.0)
			drop.position = Vector3(0.3 + 0.04 * dk, 0.86 - 0.24 * dk * dk, -0.27)
			drop.scale = Vector3(0.8, 1.25, 0.8) * (1.0 - smoothstep(0.75, 1.0, dk))
		var tw: Node3D = fxp["twinkle"]
		tw.visible = loot_x < 0.8 and seen
		if tw.visible:
			var u := loot_x / 0.8
			tw.position = Vector3(0.0, 0.95 + 0.5 * u, -0.25)
			tw.rotation.y = u * 5.0
			var gl := tw.get_children()
			for i in gl.size():
				var a := TAU * i / gl.size()
				var r := 0.12 + 0.3 * u
				(gl[i] as Node3D).position = Vector3(cos(a) * r, 0.1 * sin(a * 2.0 + u * 9.0), sin(a) * r)
				(gl[i] as Node3D).scale = Vector3(1.0, 1.0, 0.4) * (1.0 - u) * (0.7 + 0.5 * absf(sin(u * 14.0 + i)))
		var stars: Node3D = fxp["stars"]
		stars.visible = (cuffed or bonk_stars) and seen
		if stars.visible:
			stars.rotation.y = t * 3.5
			stars.position.y = 1.2 + 0.03 * sin(t * 5.0)
	# beanie, pompom and mask tails follow the bounce
	c["hat"].rotation = Vector3(0.1 + 0.04 * land + 0.12 * _bump(spot_x, 0.4), 0.0, -sin(ph) * 0.05 * amp)
	c["pom"].position.y = 0.26 - 0.03 * land + 0.015 * s * amp
	if c["hat"].has_meta("spin"):      # the propeller cap: a lazy spin standing, a whirr on the run
		var spin: Node3D = c["hat"].get_meta("spin")
		spin.rotation.y = fmod(spin.rotation.y + delta * (4.0 + 22.0 * amp), TAU)
	var tails: Array = c["tails"]
	var springs := secondary and not lite
	var sp := _overlap(c, delta, hop, amp) if springs else Vector3.ZERO
	for i in 2:
		tails[i].rotation.x = -0.5 - 0.35 * amp - 0.1 * s * amp + 0.06 * sin(t * 9.0 + i) * amp - 2.5 * sp.y
		if springs:
			tails[i].rotation.z = clampf(sp.x * 8.0, -0.8, 0.8)       # the mask tails swing out on a turn
	if springs:
		var pom: Node3D = c["pom"]
		if not c.has("pom_xz"):
			c["pom_xz"] = Vector2(pom.position.x, pom.position.z)
		var pxz: Vector2 = c["pom_xz"]
		pom.position = Vector3(pxz.x + sp.x, pom.position.y + sp.y, pxz.y + sp.z)
		var bag: Node3D = c["bag"]
		if carrying_loot:
			if not c.has("bag_rot"):
				c["bag_rot"] = bag.rotation
			var br: Vector3 = c["bag_rot"]
			# the haul sways with the waddle, lags a turn and thumps after each hop
			bag.rotation = br + Vector3(-0.2 * s * amp + 4.0 * sp.y, 0.0, sin(ph) * 0.22 * amp + sp.x * 5.0)
	var bagn: Node3D = c["bag"]
	var spx := _rx(c, "spill")
	var spilled := spx < 5.0                    # the dropped bag stays on the floor for the rest of the scene
	bagn.visible = carrying_loot or spilled
	if not c.has("bag_pos"):
		c["bag_pos"] = bagn.position
	var bp: Vector3 = c["bag_pos"]
	var tox2 := _rx(c, "tipout")
	if tox2 < 1.6:           # the win: the bag hoisted over the head, mouth down, shaken out
		var k := _bump(tox2, 1.6)
		bagn.position = bp + Vector3(0, 0.75 * k, -0.45 * k)
		bagn.rotation = Vector3(PI * 0.85 * k + 0.12 * sin(tox2 * 30.0) * k, 0, 0.1 * sin(tox2 * 17.0) * k)
	elif spilled:            # caught: the bag slips off to the side, bounces once and tips over
		var u := minf(spx / 0.9, 1.0)
		var y := -0.5 * u * u + 0.12 * _bump(u - 0.55, 0.3)
		bagn.position = bp + Vector3(0.7 * u, maxf(y, -0.5), -0.3 * u)
		bagn.rotation = Vector3(0.4 * u, 0.0, 1.4 * u)
		bagn.scale = Vector3.ONE
	elif c.get("bag_moved", false):
		bagn.position = bp
		bagn.rotation = c.get("bag_rot", Vector3.ZERO)
		bagn.scale = Vector3.ONE
	c["bag_moved"] = tox2 < 1.6 or spilled
	if carrying_loot and not spilled and tox2 >= 1.6:   # the bag pops on as the loot lands, fuller with every grab
		var full := 1.0 + 0.08 * clampf(float(c.get("bag_n", 1)) - 1.0, 0.0, 5.0)
		var lx := _rx(c, "loot")
		var pop := 1.0 if lx > 1.0 else (0.05 if lx < 0.28 else 1.0 + 0.3 * _bump(lx - 0.28, 0.4))
		var bs := Vector3(full * pop, full * pop * (1.0 - 0.12 * _bump(lx - 0.42, 0.25)), full * pop)
		if not bagn.scale.is_equal_approx(bs):
			bagn.scale = bs
	if c.get("back") != null:
		c["back"].visible = not carrying_loot


const GUARD_RIM := Color(0.34, 0.14, 0.08)   # guards' warm rim (SATIN rim_tint); the crew's is cool (RIM_TOY)


## The opposition reads at a glance in the dark: a warm coral rim on every satin part of a
## guard, against the crew's cool one. An instance uniform: no new draw, no new material.
static func guard_rim(root: Node3D, on := true) -> void:
	var v := Vector3(GUARD_RIM.r, GUARD_RIM.g, GUARD_RIM.b) if on else Vector3.ZERO
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if m.material_override is ShaderMaterial and (m.material_override as ShaderMaterial).shader == _satin_shader:
			m.set_instance_shader_parameter("rim_tint", v)


## Secondary motion on/off (the review sheets render a "before" with it off). Render only.
static var secondary := true
## The browser build: per-frame extras (the overlap springs) are skipped there (CPU budget).
static var lite := OS.has_feature("web")


## Overlapping action for the crew's soft bits: one damped spring, driven by turning (the
## pompom and the mask tails swing out the other way) and by the hop (they lag, then catch up).
## Returns the spring's offset (m, model space). Gentler under Reduce motion. Render only.
static func _overlap(c: Dictionary, delta: float, hop: float, amp: float) -> Vector3:
	if delta <= 0.0:
		return c.get("ov_x", Vector3.ZERO)
	var root: Node3D = c["root"]
	var yaw := root.rotation.y
	var yaw_rate := wrapf(yaw - float(c.get("ov_yaw", yaw)), -PI, PI) / delta
	c["ov_yaw"] = yaw
	var hop_v := (hop - float(c.get("ov_hop", hop))) / delta
	c["ov_hop"] = hop
	var calm := 0.4 if Ui.calm_motion else 1.0
	var target := Vector3(clampf(-yaw_rate * 0.03, -0.14, 0.14), clampf(-hop_v * 0.02, -0.07, 0.07), 0.04 * amp) * calm
	var x: Vector3 = c.get("ov_x", Vector3.ZERO)
	var v: Vector3 = c.get("ov_v", Vector3.ZERO)
	var dt := minf(delta, 1.0 / 30.0)
	v += ((target - x) * 140.0 - v * 11.0) * dt          # stiff enough to be springy, damped so it settles
	x += v * dt
	c["ov_x"] = x
	c["ov_v"] = v
	return x


## Guards' reactions to their own state (render-only, after the type's animation): a "huh?"
## double take when they turn suspicious, a startled jump when they go to alert, and a
## forward lean while on alert. `n` is the guard's dict (Watchman or GuardModels archetype).
static func guard_react(n: Dictionary, delta: float, sus: float, alarm: bool, out: bool) -> void:
	_tick_rx(n, delta)
	var lvl := 0 if out else (2 if alarm or sus >= 0.999 else (1 if sus > 0.3 else 0))
	var was: int = n.get("rx_lvl", lvl)
	if lvl > was:
		trigger(n, "startle" if lvl == 2 else "huh")
	elif was == 1 and lvl == 0 and not out:
		trigger(n, "scratch")             # "huh?" timed out: a puzzled head-scratch
	n["rx_lvl"] = lvl
	# a calm patrol fidgets now and then (every 14-30 s, per guard): a yawn, a look at the
	# watch, a big stretch, in turn
	var calm_t: float = n.get("calm_t", 0.0)
	calm_t = calm_t + delta if lvl == 0 and not out else 0.0
	var gseed: float = n.get("seed", 0.0)
	if calm_t > 14.0 + fposmod(gseed * 37.0 + float(n.get("yawns", 0)) * 11.0, 16.0):
		trigger(n, ["yawn", "watch", "stretch"][(int(n.get("yawns", 0)) + int(gseed * 3.0)) % 3])
		n["yawns"] = int(n.get("yawns", 0)) + 1
		calm_t = 0.0
	n["calm_t"] = calm_t
	# idle early-out: nothing playing, calm, and the figure already back at rest
	if lvl == 0 and not n.get("rx_live", false) and n.get("rx_rest", false):
		return
	# on the model node (no type animates it): set absolutely from its rest scale each frame
	var model: Node3D = n["model"]
	if not n.has("rx_scale"):
		n["rx_scale"] = model.scale
	var head: Node3D = n.get("head")
	var x := _rx(n, "huh")
	var y := 0.09 * _bump(x, 0.22)
	if head != null:
		head.rotation.x += -0.4 * _kick(x, 0.6, 2.0)      # a double take
		head.rotation.z += 0.25 * _bump(x - 0.15, 0.45)
	x = _rx(n, "startle")
	y += 0.24 * _bump(x, 0.3)
	var st := 1.0 + 0.14 * _bump(x, 0.16) - 0.13 * _bump(x - 0.27, 0.13) + 0.04 * _kick(x - 0.38, 0.4, 2.0)
	var lean: float = lerpf(float(n.get("rx_lean", 0.0)), -0.09 if lvl == 2 else 0.0, minf(1.0, delta * 6.0))
	n["rx_lean"] = lean
	# emotes on the free (left) hand, the head and the body; the right hand holds the
	# flashlight and is never moved. Render only: what a guard sees comes from the sim.
	var hand_t := Vector3.ZERO
	var hand_k := 0.0
	var ax := x - 0.22                                # "aha!": point at who it spotted
	if ax > 0.0 and ax < 1.3:
		hand_k = smoothstep(0.0, 0.15, ax) * (1.0 - smoothstep(1.0, 1.3, ax))
		hand_t = Vector3(-0.3, 1.25 + 0.03 * _kick(ax, 0.5, 2.0), -0.8)
	x = _rx(n, "scratch")                             # puzzled head-scratch
	if x < 1.6:
		var k := smoothstep(0.0, 0.25, x) * (1.0 - smoothstep(1.3, 1.6, x))
		if k > hand_k:
			hand_k = k
			hand_t = Vector3(-0.26 + 0.05 * sin(x * 22.0), 1.86, -0.02)
		if head != null:
			head.rotation.z += 0.18 * k
			head.rotation.x += 0.08 * k
	x = _rx(n, "gotcha")                              # "gotcha!": a fist pump and a smug little hop
	if x < 1.1:
		var k := smoothstep(0.0, 0.12, x) * (1.0 - smoothstep(0.85, 1.1, x))
		if k > hand_k:
			hand_k = k
			hand_t = Vector3(-0.42, 1.4 + 0.09 * absf(sin(x * 16.0)), -0.32)
		y += 0.1 * _bump(x, 0.24) + 0.05 * _bump(x - 0.3, 0.2)
		st *= 1.0 - 0.08 * _bump(x - 0.22, 0.12)
		if head != null:
			head.rotation.z += -0.15 * k
	x = _rx(n, "yawn")                                # yawn: mitt to the mouth, head back, a stretch
	if x < 2.2:
		var k := smoothstep(0.0, 0.3, x) * (1.0 - smoothstep(1.7, 2.2, x))
		if k > hand_k:
			hand_k = k
			hand_t = Vector3(-0.16, 1.38, -0.42)
		if head != null:
			head.rotation.x += -0.3 * k
		st *= 1.0 + 0.07 * _bump(x - 0.2, 1.4)
		lean += 0.05 * k
		if k > 0.5 and n.has("lids") and not n.has("lid_y"):       # the Night Watchman's visor: eyes shut
			for l in n["lids"]:
				(l as Node3D).position.y = 0.035
	x = _rx(n, "watch")                               # a look at the watch: wrist up, head down, a tap
	if x < 2.0:
		var k := smoothstep(0.0, 0.3, x) * (1.0 - smoothstep(1.6, 2.0, x))
		if k > hand_k:
			hand_k = k
			hand_t = Vector3(-0.1, 1.22 + 0.015 * _bump(fposmod(x, 0.5), 0.12), -0.5)
		if head != null:
			head.rotation.x += 0.28 * k
			head.rotation.y += 0.2 * k
	x = _rx(n, "stretch")                             # a big stretch up on tiptoe, then a shake out
	if x < 2.0:
		var k := smoothstep(0.0, 0.4, x) * (1.0 - smoothstep(1.3, 1.7, x))
		if k > hand_k:
			hand_k = k
			hand_t = Vector3(-0.32, 2.05, 0.05)
		st *= 1.0 + 0.1 * k
		y += 0.06 * k
		lean += 0.08 * k + 0.05 * _kick(x - 1.4, 0.6, 3.0)
	var spin := 0.0                                   # "gotcha!" ends in a smug little twirl
	x = _rx(n, "gotcha")
	if x < 1.1:
		spin = TAU * smoothstep(0.4, 0.85, x)
	var lh: Node3D = n.get("lhand")
	if lh != null:
		var last: Vector3 = n.get("lh_off", Vector3.ZERO)
		var base := lh.position - last
		var off := (hand_t - base) * hand_k
		lh.position = base + off
		n["lh_off"] = off
	model.position.y = y
	model.rotation.x = lean
	model.rotation.y = spin
	model.scale = (n["rx_scale"] as Vector3) * Vector3(1.0 / sqrt(st), st, 1.0 / sqrt(st))
	n["rx_rest"] = lvl == 0 and hand_k == 0.0 and absf(lean) < 0.0005 and absf(y) < 0.0001 and absf(st - 1.0) < 0.0001 \
		and spin == 0.0


## A walk from the ground covered, not the clock: advances c["phase"] by half a turn per
## `stride` metres and returns how much of a walk it is (0 standing .. 1), eased. `c["pace"]`
## (m/s) stands in for the movement on the review sheets, where nobody goes anywhere.
static func gait(c: Dictionary, delta: float, stride: float, out: bool) -> float:
	var at: Vector3 = (c["root"] as Node3D).position
	var d := Vector2(at.x, at.z).distance_to(c.get("gait_at", Vector2(at.x, at.z)))
	c["gait_at"] = Vector2(at.x, at.z)
	if c.has("pace"):
		d = float(c["pace"]) * delta
	if d > 1.5:
		d = 0.0                        # put somewhere else (a new loop), not walked there
	if not out:
		c["phase"] = fposmod(float(c["phase"]) + d / stride * PI, TAU)
	var speed := d / maxf(delta, 0.0001)
	var amp := move_toward(float(c.get("gait_k", 0.0)), 0.0 if out else clampf(speed / 0.7, 0.0, 1.0), delta * 5.0)
	c["gait_k"] = amp
	return amp


## One foot of a walk: flat on the ground and carried back for half the cycle, then peeled
## off heel first, swung forward and set down toe up.
static func step_foot(f: Node3D, rest: Vector3, ph: float, swing: float, lift: float, amp: float) -> void:
	var u := fposmod(ph / TAU, 1.0)
	var z := 0.0
	var y := 0.0
	var tip := 0.0
	if u < 0.5:
		z = lerpf(-swing, swing, u * 2.0)
	else:
		var w := (u - 0.5) * 2.0
		z = lerpf(swing, -swing, smoothstep(0.0, 1.0, w))
		y = lift * sin(w * PI)
		tip = lerpf(-0.6, 0.6, w) * sin(w * PI)
	f.position = rest + Vector3(0, y, z) * amp
	f.rotation.x = tip * amp


static func animate_guard(c: Dictionary, delta: float, t: float, alarm: bool, sus: float) -> void:
	# a patrol strut driven by the ground covered: planted feet, up over the standing leg, a
	# squash as each boot lands; standing still he breathes (he used to march on the spot)
	var amp := gait(c, delta, 0.62, false)
	var ph: float = c["phase"]
	var s := absf(sin(ph))
	var roll := sin(ph) * 0.065 * amp
	var pivot: Node3D = c["pivot"]
	var sy := 1.0 + amp * (0.025 * s - 0.045 * pow(1.0 - s, 5.0)) + 0.01 * sin(t * 1.8 + float(c.get("seed", 0.0)) * 5.0) * (1.0 - amp)
	pivot.position = Vector3(-roll * 0.4, 0.045 * pow(s, 0.8) * amp, 0.0)
	pivot.scale = Vector3(1.0 / sqrt(sy), sy, 1.0 / sqrt(sy))
	pivot.rotation.z = roll
	var feet: Array = c["feet"]
	for i in 2:
		step_foot(feet[i], Vector3(feet[i].position.x, 0.07, -0.04), ph + PI * i, 0.18, 0.09, amp)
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
	head.rotation = Vector3(0.06 * open, sin(t * 0.5) * 0.22 * (1.0 - open), 0.12 * open * sin(t * 3.0) * (0.0 if alarm else 1.0) - roll * 0.7)
	# radio check now and then; on alarm the walkie-talkie stays up at the mouth
	var talk := alarm or (fmod(t, 6.0) > 5.0 and sus == 0.0)
	var lh: Node3D = c["lhand"]
	lh.position = lh.position.lerp(Vector3(-0.3, 1.32, -0.35) if talk else Vector3(-0.58, 0.75 + 0.03 * s * amp, -0.15 + 0.17 * sin(ph) * amp), minf(1.0, delta * 10.0))
	threat_update(c, delta, t, alarm, sus, blink)
