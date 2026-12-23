class_name Look
extends RefCounted
## The heist's cinematic look, render side only (nothing here is read by the simulation):
## colour-grading LUTs per building theme and alarm state, the camera post layer
## (vignette + film grain) and the GLSL snippets the procedural materials share.

enum { CALM, POLICE, ALARM }

## Grade per building theme: shadow tint, highlight tint, saturation, contrast.
const GRADES := {
	"bank": {"sh": Color(-0.02, 0.01, 0.02), "hi": Color(0.035, 0.015, -0.03), "sat": 0.92, "con": 1.06},
	"docks": {"sh": Color(0.0, -0.005, 0.012), "hi": Color(0.06, 0.025, -0.05), "sat": 0.94, "con": 1.07},
	"museum": {"sh": Color(0.02, 0.0, -0.01), "hi": Color(0.04, 0.02, -0.03), "sat": 0.94, "con": 1.05},
	"casino": {"sh": Color(0.03, -0.015, 0.03), "hi": Color(0.05, 0.025, -0.035), "sat": 1.04, "con": 1.07},
	# toy-diorama look (docs/ART_BIBLE.md): teal shadows, warm sodium highlights, a firmer S-curve
	"docks_toy": {"sh": Color(-0.025, 0.012, 0.03), "hi": Color(0.045, 0.02, -0.04), "sat": 1.02, "con": 1.1},
	"bank_toy": {"sh": Color(-0.012, 0.012, 0.008), "hi": Color(0.045, 0.024, -0.035), "sat": 1.04, "con": 1.08},
	"museum_toy": {"sh": Color(-0.015, 0.008, 0.025), "hi": Color(0.045, 0.02, -0.03), "sat": 1.03, "con": 1.08},
	"casino_toy": {"sh": Color(0.0, -0.01, 0.03), "hi": Color(0.05, 0.022, -0.035), "sat": 1.04, "con": 1.09},
}
const LUT_N := 17

static var _luts := {}


## A 17^3 colour-grading LUT (Environment.adjustment_color_correction), cached.
static func lut(theme_id: String, state := CALM) -> Texture3D:
	var key := "%s/%d" % [theme_id, state]
	if _luts.has(key):
		return _luts[key]
	var g: Dictionary = GRADES.get(theme_id, GRADES["bank"])
	var sh: Color = g["sh"]
	var hi: Color = g["hi"]
	var sat: float = g["sat"]
	var con: float = g["con"]
	if state == ALARM:
		sh = Color(0.09, -0.015, -0.012)
		hi = Color(0.05, -0.012, -0.025)
		sat *= 0.75
		con += 0.09
	elif state == POLICE:
		sh = Color(-0.03, 0.0, 0.07)
		hi = Color(0.03, -0.005, -0.01)
		sat *= 0.86
		con += 0.05
	var imgs: Array[Image] = []
	for zb in LUT_N:
		var img := Image.create(LUT_N, LUT_N, false, Image.FORMAT_RGB8)
		for yg in LUT_N:
			for xr in LUT_N:
				var c := Vector3(xr, yg, zb) / float(LUT_N - 1)
				var lum := c.dot(Vector3(0.2126, 0.7152, 0.0722))
				# saturation around the luminance, then a gentle S-curve around mid grey
				c = Vector3(lum, lum, lum).lerp(c, sat)
				c = (c - Vector3.ONE * 0.42) * con + Vector3.ONE * 0.42
				var ks := (1.0 - lum) * (1.0 - lum)
				var kh := lum * lum
				c += Vector3(sh.r, sh.g, sh.b) * ks + Vector3(hi.r, hi.g, hi.b) * kh
				c = c.clamp(Vector3.ZERO, Vector3.ONE)
				img.set_pixel(xr, yg, Color(c.x, c.y, c.z))
		imgs.append(img)
	var tex := ImageTexture3D.new()
	tex.create(Image.FORMAT_RGB8, LUT_N, LUT_N, LUT_N, false, imgs)
	_luts[key] = tex
	return tex


## Camera post layer: a full-screen quad drawn last, multiplying the scene by a soft
## vignette and (optionally) a fine animated luminance grain. Only draws for the camera
## it is attached to (other split-screen cameras see it collapse off screen).
const POST_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mul, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float vignette = 0.42;
uniform float grain = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
void vertex() {
	vec3 node = NODE_POSITION_WORLD;
	if (distance(node, CAMERA_POSITION_WORLD) > 0.5) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
	}
}
float h12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
void fragment() {
	vec2 uv = SCREEN_UV - 0.5;
	uv.x *= VIEWPORT_SIZE.x / VIEWPORT_SIZE.y * 0.72;
	float v = 1.0 - vignette * smoothstep(0.18, 0.78, length(uv));
	float n = h12(FRAGCOORD.xy + fract(TIME * 7.13) * 917.0) - 0.5;
	ALBEDO = tint * v * (1.0 + n * grain);
}
"""

static var _post_shader: Shader


static func post_quad() -> MeshInstance3D:
	if _post_shader == null:
		_post_shader = Shader.new()
		_post_shader.code = POST_SHADER
	var m := ShaderMaterial.new()
	m.shader = _post_shader
	m.render_priority = 127
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var mi := MeshInstance3D.new()
	mi.name = "LookPost"
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 16384.0
	mi.position = Vector3(0, 0, -0.1)
	return mi


## Shared GLSL: hashes, value noise, fbm and derivative bump mapping (no tangents needed:
## the surface gradient of a height field from screen-space derivatives).
const GLSL_NOISE := """
float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return noise(p) * 0.55 + noise(p * 2.03 + 17.1) * 0.3 + noise(p * 4.11 + 41.7) * 0.15; }
vec3 bump(vec3 N, vec3 pos, float h) {
	vec3 dpdx = dFdx(pos); vec3 dpdy = dFdy(pos);
	vec3 r1 = cross(dpdy, N); vec3 r2 = cross(N, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	return normalize(abs(det) * N - grad);
}
// tangent-space normal from a normal-map sample (RG only: works for BC5 / RGTC imports too)
vec3 unpack_n(vec4 s, float k) {
	vec2 xy = (s.rg * 2.0 - 1.0) * k;
	return vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0)));
}
// a texture's detail relative to its own average (lowest mip): tints stay the theme's colour
vec3 detail(vec3 t, vec3 avg, float k) { return mix(vec3(1.0), t / max(avg, vec3(0.02)), k); }
"""

## Scanned PBR texture sets (CC0, docs/ASSETS.md): albedo, OpenGL normal map and a
## roughness source (Poly Haven "arm": AO / roughness / metal; ambientCG: roughness in R).
## The surface shaders sample them in world space and tint them with the building theme.
const TEX_SETS := {
	"marble": ["ambientcg/Marble021/Marble021_1K-JPG_Color.jpg", "ambientcg/Marble021/Marble021_1K-JPG_NormalGL.jpg",
		"ambientcg/Marble021/Marble021_1K-JPG_Roughness.jpg", false],
	"parquet": "polyhaven/herringbone_parquet/herringbone_parquet",
	"planks": "polyhaven/dark_wooden_planks/dark_wooden_planks",
	"concrete": "polyhaven/concrete_floor_worn_001/concrete_floor_worn_001",
	"carpet": "polyhaven/dirty_carpet/dirty_carpet",
	"damask": "polyhaven/floral_jacquard/floral_jacquard",
	"wood": "polyhaven/dark_wood/dark_wood",
	"block": "polyhaven/concrete_block_wall/concrete_block_wall",
	"corrugated": "polyhaven/corrugated_iron_02/corrugated_iron_02",
	"plaster": "polyhaven/plastered_wall_04/plastered_wall_04",
	"plate": "polyhaven/metal_plate/metal_plate",
}
const TEX_ROOT := "res://assets/textures/"

static var _tex := {}


## {"alb", "nrm", "arm", "rough_ch" (Vector4 mask of the roughness channel), "ao" (has AO in R)}
static func tex_set(id: String) -> Dictionary:
	if _tex.has(id):
		return _tex[id]
	var spec = TEX_SETS.get(id)
	var out := {}
	if spec is String:
		out = {"alb": load(TEX_ROOT + spec + "_diff_1k.jpg"), "nrm": load(TEX_ROOT + spec + "_nor_gl_1k.jpg"),
			"arm": load(TEX_ROOT + spec + "_arm_1k.jpg"), "rough_ch": Vector4(0, 1, 0, 0), "ao": 1.0}
	elif spec is Array:
		out = {"alb": load(TEX_ROOT + spec[0]), "nrm": load(TEX_ROOT + spec[1]), "arm": load(TEX_ROOT + spec[2]),
			"rough_ch": Vector4(1, 0, 0, 0), "ao": 0.0}
	_tex[id] = out
	return out


## Binds a texture set to a surface material's samplers (prefix "" or "lo_" / "up_").
static func bind(m: ShaderMaterial, id: String, prefix := "") -> void:
	var t := tex_set(id)
	if t.is_empty():
		return
	m.set_shader_parameter(prefix + "alb", t["alb"])
	m.set_shader_parameter(prefix + "nrm", t["nrm"])
	m.set_shader_parameter(prefix + "arm", t["arm"])
	m.set_shader_parameter(prefix + "rough_ch", t["rough_ch"])
	m.set_shader_parameter(prefix + "ao_k", t["ao"])
