class_name SpeechBubble
extends RefCounted
## The guards' speech ("Control, I've got one in cuffs!", "Who left this open?") on a cute
## rounded bubble: a dark translucent pill with a soft light rim and a little tail down at
## the speaker, sized to the line. Render only (reads the text it is given, nothing else).
##
## The bubble is one quad under the line's Label3D, drawn by a shader (a rounded-box SDF
## smoothly merged with a tail triangle, anti-aliased with fwidth): no textures are baked,
## so a new line costs nothing on the CPU, and it is crisp at any size. The quad is a
## billboard with the label's fixed screen size (the same pixel_size), so it matches the
## text in every view; it never tests depth, like the label (speech reads through a lamp
## or a wall corner), and draws just under the text (render_priority).
## Phones (Ui.compact, where the UI canvas is the screen's size): the line is sized to read
## like the HUD's own text at 844 x 390 and 568 x 320 (font_size from the view's height).

const FONT := 26            # label pixels (pixel_size 0.0011, fixed size)
const COMPACT_EM := 14.0     # phones: the line's size on the UI canvas (the HUD's tips are 15)
const PAD_X := 15.0          # around the text, label pixels
const PAD_Y := 7.0
const TAIL := 11.0           # the tail's length below the body
const EDGE := 14.0            # kept between the body and the side of the picture
const MARGIN := 3.0          # room round the shape for its anti-aliased edge

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_mix, fog_disabled;
uniform vec2 body = vec2(120.0, 40.0);     // label pixels
uniform float tail = 11.0;
uniform float margin = 3.0;
uniform float px = 0.0011;
uniform float lift = 0.0;                  // label pixels (Label3D.offset.y: pushed down under the sign)
uniform float slide = 0.0;                 // label pixels (Label3D.offset.x: slid in from the side of the picture)
uniform vec4 fill : source_color = vec4(0.05, 0.058, 0.078, 0.8);
uniform vec4 rim : source_color = vec4(1.0, 1.0, 1.0, 0.3);
varying vec2 lp;

void vertex() {
	vec2 full = body + vec2(2.0 * margin, tail + 2.0 * margin);
	lp = VERTEX.xy * full + vec2(0.0, -tail * 0.5);
	VERTEX = vec3((lp + vec2(slide, lift)) * px, 0.0);
	// a billboard with a fixed screen size (as Label3D's fixed_size: the same scaling)
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	if (PROJECTION_MATRIX[3][3] != 0.0) {
		float h = abs(1.0 / (2.0 * PROJECTION_MATRIX[1][1]));
		MODELVIEW_MATRIX[0] *= h * 2.0;
		MODELVIEW_MATRIX[1] *= h * 2.0;
		MODELVIEW_MATRIX[2] *= h * 2.0;
	} else {
		float sc = -(MODELVIEW_MATRIX)[3].z;
		MODELVIEW_MATRIX[0] *= sc;
		MODELVIEW_MATRIX[1] *= sc;
		MODELVIEW_MATRIX[2] *= sc;
	}
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

float sd_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

// isosceles triangle pointing down: tip at the origin, base q.x half-wide, q.y tall
float sd_tri(vec2 p, vec2 q) {
	p.x = abs(p.x);
	vec2 a = p - q * clamp(dot(p, q) / dot(q, q), 0.0, 1.0);
	vec2 b = p - q * vec2(clamp(p.x / q.x, 0.0, 1.0), 1.0);
	float s = -sign(q.y);
	vec2 d = min(vec2(dot(a, a), s * (p.x * q.y - p.y * q.x)), vec2(dot(b, b), s * (p.y - q.y)));
	return -sqrt(d.x) * sign(d.y);
}

void fragment() {
	vec2 hb = body * 0.5;
	float d = sd_box(lp, hb, min(hb.y, 16.0));
	// the tail: from just inside the body's bottom edge down to the speaker, a little left of centre
	vec2 tp = lp - vec2(clamp(-hb.x * 0.12 - slide, -hb.x + 20.0, hb.x - 20.0), -hb.y - tail);
	float t = sd_tri(vec2(tp.x, tp.y), vec2(7.5, tail + 5.0));
	float k = 4.0;     // a smooth union: the tail grows out of the pill, no corner
	float hh = clamp(0.5 + 0.5 * (t - d) / k, 0.0, 1.0);
	d = mix(t, d, hh) - k * hh * (1.0 - hh);
	float aa = max(fwidth(d), 0.001);
	float shape = 1.0 - smoothstep(-aa, aa, d);
	float edge = 1.0 - smoothstep(-aa, aa, abs(d + 1.1) - 1.1);     // a ~2 px rim inside the edge
	ALBEDO = mix(fill.rgb, rim.rgb, edge * rim.a);
	ALPHA = shape * mix(fill.a, 0.95, edge * rim.a);
}
"""

static var _shader: Shader
static var _quad: QuadMesh


## The backing for speech label `l` (made once, a child of the label).
static func attach(l: Label3D) -> MeshInstance3D:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	var m := MeshInstance3D.new()
	m.mesh = _quad
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("px", l.pixel_size)
	mat.set_shader_parameter("tail", TAIL)
	mat.set_shader_parameter("margin", MARGIN)
	mat.set_shader_parameter("fill", Color(Ui.INK_1, 0.84))
	mat.render_priority = -2          # under the text and its outline
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.extra_cull_margin = 4.0         # (the shader moves the quad: never culled by its 1 x 1 box)
	m.visible = false
	l.outline_size = 6                # (on the dark fill: a lighter outline is enough)
	l.render_priority = 1
	l.outline_render_priority = 0
	l.ignore_occlusion_culling = true      # (the words and their bubble together: behind a wall only the words were culled)
	m.ignore_occlusion_culling = true
	l.add_child(m)
	l.set_meta("speech_bg", m)
	return m


## Shows `text` on label `l` with its bubble, sized to the line ("" hides both). `alarm`:
## the rim turns red. Cheap when nothing changed (it compares first).
static func show(l: Label3D, text: String, alarm := false) -> void:
	if text == "" and l.text == "":
		return
	var m: MeshInstance3D = l.get_meta("speech_bg", null)
	var fs := font_for(l)
	var sig := "%s|%d|%d" % [text, fs, 1 if alarm else 0]
	if l.get_meta("speech_sig", "") == sig and l.text == text:
		return
	l.set_meta("speech_sig", sig)
	l.text = text
	l.font_size = fs
	if m == null:
		return
	m.visible = text != ""
	if text == "":
		return
	var mat := m.material_override as ShaderMaterial
	mat.set_shader_parameter("body", size_px(text, fs))
	mat.set_shader_parameter("rim", Color(Gfx.DANGER, 0.85) if alarm else Color(1.0, 0.96, 0.88, 0.32))


## Keeps the bubble clear of the guard's "?" / "!" sign above it (`sign`, a Label3D 0.25 m
## higher): far off, that gap shrinks on screen while both stay the same size, so the line is
## pushed down (in screen pixels) just enough to clear it. `cam`: the local camera's position.
static func clear_of_sign(l: Label3D, sign: Label3D, cam: Vector3) -> void:
	var m: MeshInstance3D = l.get_meta("speech_bg", null)
	var down := 0.0
	if l.text != "" and sign != null and sign.text != "" and sign.visible:
		var gap_m := sign.global_position.y - l.global_position.y
		var z := maxf(l.global_position.distance_to(cam), 0.5)
		var gap_px := gap_m / (z * l.pixel_size)
		var body := size_px(l.text, l.font_size)
		var need := sign.font_size * 0.36 * maxf(sign.scale.y, 0.5) + body.y * 0.5 + 4.0
		down = roundf(maxf(0.0, need - gap_px))
	# ...and inside the picture: near its side edge the line slides in, the tail stays at the speaker
	var side := 0.0
	var vc := l.get_viewport().get_camera_3d() if l.text != "" and l.is_inside_tree() else null
	if vc != null and not vc.is_position_behind(l.global_position):
		var at := vc.global_transform.affine_inverse() * l.global_position
		var vs := l.get_viewport().get_visible_rect().size
		var half := tan(deg_to_rad(vc.fov) * 0.5) * vs.x / maxf(vs.y, 1.0) / l.pixel_size      # half the view, label pixels
		var x := at.x / maxf(-at.z, 0.05) / l.pixel_size
		var b := size_px(l.text, l.font_size).x * 0.5
		if absf(x) < half + b:      # (the speaker well out of the picture: no line without anybody)
			side = roundf(clampf(x, -maxf(half - b - EDGE, 0.0), maxf(half - b - EDGE, 0.0)) - x)
	if absf(l.offset.y + down) < 0.5 and absf(l.offset.x - side) < 0.5:
		return
	l.offset = Vector2(side, -down)
	if m != null:
		(m.material_override as ShaderMaterial).set_shader_parameter("lift", -down)
		(m.material_override as ShaderMaterial).set_shader_parameter("slide", side)


## The line's font size: FONT, or on a phone what makes it COMPACT_EM tall on the UI canvas.
static func font_for(l: Label3D) -> int:
	if not Ui.compact or not l.is_inside_tree():
		return FONT
	var vp := l.get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null     # (null when the view renders in a SubViewport)
	var fov := cam.fov if cam != null else 70.0
	var h := l.get_tree().root.get_visible_rect().size.y     # (the UI canvas: the 3D may render smaller)
	var k := 2.0 * tan(deg_to_rad(fov) * 0.5) / (l.pixel_size * maxf(h, 200.0))
	return clampi(roundi(COMPACT_EM * k / 2.0) * 2, FONT, 64)     # (even sizes: fewer glyph caches)


## The bubble's body (label pixels) for `text` at font size `fs`.
static func size_px(text: String, fs := FONT) -> Vector2:
	var tw := Gfx.bold().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	return Vector2(ceilf(tw + 2.0 * PAD_X), ceilf(fs * 1.25 + 2.0 * PAD_Y))


## The bubble of label `l` as a screen rect in view `v` (the canvas the HUD draws on), body
## and tail; Rect2() when it isn't showing. For CoopHud's "Free B" marker, which keeps clear.
static func screen_rect(l: Label3D, v) -> Rect2:
	if l == null or not is_instance_valid(l) or l.text == "" or not l.is_visible_in_tree() or v == null or v.cam == null:
		return Rect2()
	var s: Vector3 = v.to_screen(l.global_position)
	if s.z < 0.0:
		return Rect2()
	var cam: Camera3D = v.cam
	# label pixels -> canvas units: pixel_size at a depth of one unit, over the view's height
	var k: float = l.pixel_size * float(v.rect.size.y) / (2.0 * tan(deg_to_rad(cam.fov) * 0.5))
	var b := size_px(l.text, l.font_size) * k
	var t := TAIL * k
	var cy := s.y - l.offset.y * k      # (pushed down under the sign: clear_of_sign)
	return Rect2(s.x + l.offset.x * k - b.x * 0.5 - 2.0, cy - b.y * 0.5 - 2.0, b.x + 4.0, b.y + t + 4.0)
