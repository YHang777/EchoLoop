class_name Look
extends RefCounted
## The heist's cinematic look, render side only (nothing here is read by the simulation):
## colour-grading LUTs per building theme and alarm state, the camera post layer
## (vignette + film grain) and the GLSL snippets the procedural materials share.

enum { CALM, POLICE, ALARM }

## Grade per building theme: shadow tint, highlight tint, saturation, contrast.
const GRADES := {
	"bank": {"sh": Color(-0.012, 0.008, 0.022), "hi": Color(0.03, 0.012, -0.03), "sat": 0.9, "con": 1.06},
	"docks": {"sh": Color(-0.02, 0.0, 0.035), "hi": Color(0.04, 0.012, -0.04), "sat": 0.84, "con": 1.08},
	"museum": {"sh": Color(0.018, -0.008, 0.004), "hi": Color(0.03, 0.016, -0.022), "sat": 0.92, "con": 1.06},
	"casino": {"sh": Color(0.02, -0.012, 0.03), "hi": Color(0.04, 0.02, -0.03), "sat": 1.0, "con": 1.08},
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
		sh = Color(0.07, -0.012, -0.01)
		hi = Color(0.05, -0.01, -0.02)
		sat *= 0.78
		con += 0.06
	elif state == POLICE:
		sh = Color(-0.02, 0.0, 0.05)
		sat *= 0.88
		con += 0.03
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
"""
