class_name Cinematic
extends CanvasLayer
## "Second Run": the ~90 s in-engine story intro (first launch, and STORY on the title).
##
## Data-driven: SHOTS below lists every shot in order (duration, camera move, which set,
## the action method that poses the actors, captions, sound cues, screen effects). Edit
## durations / cues there; everything else is derived from it.
##
## Everything on screen is a pure function of the cinematic clock, so the film can be
## seeked (screenshots, tests) and plays identically with `--write-movie`.
## Rendering: its own SubViewport + World3D (the game's 3D world is untouched), drawn
## through a post-process shader (rain, rewind, halftone freeze-frames, fades), then a
## 2D layer for letterbox bars, comic captions and the hold-to-skip ring.

signal finished(skipped: bool)

const W := 1152.0
const H := 648.0
const BAR := (H - W / 2.39) / 2.0        # 2.39:1 letterbox
const SKIP_HOLD := 1.0
const CYAN := Color(0.5, 0.93, 1.0)       # the echo colour
const AMBER := Color(0.96, 0.74, 0.32)    # the one warm accent (Gfx.GOLD)
const INK := Color(0.03, 0.032, 0.04)
const PAPER := Color(0.95, 0.93, 0.88)
const COL_A := Color(0.36, 0.64, 0.95)    # Gfx.PLAYER["A"]
const COL_B := Color(0.95, 0.6, 0.3)      # Gfx.PLAYER["B"]

# shop layout (chibi scale: the crew are ~1.3 m round burglars)
const BENCH_Y := 0.62
const CUP_REST := Vector3(1.62, BENCH_Y, -1.2)
const A_WORK := Vector3(1.2, 0, -0.72)
const A_START := Vector3(0.15, 0, -0.55)
const B_PRESS := Vector3(-1.45, 0, -0.65)
const TV_POS := Vector3(1.3, 1.5, -2.16)
const TV_SIZE := Vector2(1.12, 0.63)
const SKY_POS := Vector3(0.0, 2.8, 0.15)
const DEV_TV_UV := Vector2(0.33, 0.55)    # where the CEO's device is on the TV picture (0..1)
const KNOCK_END := 3.0

## The film. Times are seconds. "cam": [from_pos, from_look, to_pos, to_look]; "fov": [from, to].
## "act": method posing the scene each frame (lt = local time, k = 0..1); "freeze": [a, b]
## holds the action (camera keeps drifting) under a comic panel frame; "fx": static post
## effects + fade_in / fade_out; "flash"/"shake": [at, strength]; "mix": loop volumes (dB,
## -80 = off) and the ambience loop; "cap": captions (styles: lower, panel, echo, tag, sfx);
## "sfx": [[at, sound, dB]].
const SHOTS := [
	# 0:00 Port Veyra: rain and neon over the harbour; Aurum's gold tower above everything
	{"id": "harbour", "dur": 6.0, "set": "city", "act": "_a_city",
		"cam": [Vector3(-26, 6, 40), Vector3(14, 50, -170), Vector3(-17, 9, 14), Vector3(17, 60, -170)], "fov": [52.0, 48.0],
		"fx": {"rain": 0.9, "fade_in": 1.8}, "mix": {"music": -11.0, "rain": -9.0},
		"cap": [{"at": 1.4, "len": 7.6, "style": "lower", "text": "In Port Veyra, Aurum Bank never loses."}]},
	{"id": "street", "dur": 4.0, "set": "city", "act": "_a_city",
		"cam": [Vector3(4.0, 0.5, 80), Vector3(-1.0, 4.4, 60), Vector3(2.4, 0.95, 74), Vector3(-1.2, 4.0, 60)], "fov": [54.0, 50.0],
		"fx": {"rain": 1.0, "fade_out": 0.4}, "mix": {"music": -11.0, "rain": -7.0}},
	# 0:10 Second Run Print Co.: the friends work late; a notice slides under the door
	{"id": "shop", "dur": 6.0, "set": "shop", "act": "_a_work",
		"cam": [Vector3(2.9, 1.75, 1.3), Vector3(-0.4, 0.55, -1.3), Vector3(2.75, 1.55, 0.9), Vector3(-0.2, 0.55, -1.2)], "fov": [56.0, 52.0],
		"fx": {"fade_in": 0.5}, "mix": {"music": -12.0, "rain": -19.0},
		"cap": [{"at": 0.5, "len": 4.6, "style": "tag", "text": "SECOND RUN PRINT CO.   ·   23:48"}]},
	{"id": "door", "dur": 4.5, "set": "shop", "act": "_a_door",
		"cam": [Vector3(0.9, 0.32, 0.9), Vector3(1.75, 0.08, 2.2), Vector3(1.15, 0.26, 1.2), Vector3(1.75, 0.04, 2.1)], "fov": [42.0, 38.0],
		"dof": [0.0, 2.2], "mix": {"music": -16.0, "rain": -17.0}, "sfx": [[1.3, "paper", -2.0]]},
	{"id": "notice", "dur": 4.5, "set": "shop", "act": "_a_door", "t0": 4.5, "freeze": [0.75, 4.5],
		"cam": [Vector3(1.78, 0.95, 1.45), Vector3(1.75, 0.0, 1.66), Vector3(1.77, 0.78, 1.52), Vector3(1.75, 0.0, 1.66)], "fov": [38.0, 34.0],
		"mix": {"music": -16.0, "rain": -17.0}, "sfx": [[0.75, "stinger", -4.0]],
		"cap": [{"at": 0.85, "len": 3.5, "style": "panel", "text": "Not a bet. Not an auction. Not once."}]},
	# 0:25 a courier crashes through the skylight, drops a device, escapes over the rooftops
	{"id": "crash", "dur": 4.5, "set": "shop", "act": "_a_crash",
		"cam": [Vector3(-1.5, 0.6, 2.0), Vector3(0.05, 1.75, 0.0), Vector3(-1.4, 0.65, 1.9), Vector3(0.05, 1.3, -0.1)], "fov": [64.0, 60.0],
		"flash": [0.9, 0.7], "shake": [0.9, 0.09], "mix": {"music": -80.0, "rain": -9.0, "amb": "sirens", "amb_db": -26.0},
		"sfx": [[0.0, "whoosh", -6.0], [0.85, "glass", 0.0], [1.15, "impact", -1.0]],
		"cap": [{"at": 0.9, "len": 1.5, "style": "sfx", "text": "KRSSH!", "pos": Vector2(820, 220)}]},
	{"id": "drop", "dur": 4.0, "set": "shop", "act": "_a_drop",
		"cam": [Vector3(-1.1, 1.15, -0.55), Vector3(0.8, 0.55, -0.9), Vector3(-0.9, 1.1, -0.35), Vector3(0.9, 0.6, -0.85)], "fov": [54.0, 50.0],
		"shake": [2.75, 0.03], "mix": {"music": -80.0, "rain": -10.0, "amb": "sirens", "amb_db": -18.0},
		"sfx": [[1.45, "clink", -6.0], [2.6, "whoosh", -8.0]]},
	{"id": "rooftops", "dur": 6.5, "set": "city", "act": "_a_roof",
		"cam": [Vector3(101, 22.6, 39), Vector3(94, 20.6, 27), Vector3(80, 23.4, 41), Vector3(68, 20.8, 27)], "fov": [46.0, 44.0],
		"fx": {"rain": 1.0}, "mix": {"music": -80.0, "rain": -6.0, "amb": "drone", "amb_db": -12.0},
		"sfx": [[0.0, "sirens", -10.0], [3.2, "sirens", -12.0], [2.9, "whoosh", -10.0]]},
	# 0:40 the device; a knocked cup; the rewind; the echo
	{"id": "wrist", "dur": 4.0, "set": "shop", "act": "_a_wrist",
		"cam": [Vector3(0.95, 0.95, 1.75), Vector3(1.3, 0.72, -0.3), Vector3(1.05, 0.9, 1.45), Vector3(1.3, 0.72, -0.3)], "fov": [36.0, 32.0],
		"dof": [0.0, 2.6], "flash": [1.3, 0.35], "mix": {"music": -14.0, "rain": -20.0, "amb": "", "amb_db": -80.0},
		"sfx": [[1.25, "clamp", -2.0]]},
	{"id": "knock", "dur": 4.0, "set": "shop", "act": "_a_knock", "freeze": [2.72, 3.32],
		"cam": [Vector3(2.95, 1.25, 1.35), Vector3(1.1, 0.45, -0.95), Vector3(2.9, 1.15, 1.15), Vector3(1.35, 0.4, -0.95)], "fov": [56.0, 52.0],
		"mix": {"music": -14.0, "rain": -20.0}, "sfx": [[2.45, "clink", -4.0], [2.72, "stinger", -8.0], [3.52, "shatter", -2.0]]},
	{"id": "rewind", "dur": 2.5, "set": "shop", "act": "_a_rewind",
		"cam": [Vector3(2.9, 1.15, 1.15), Vector3(1.1, 0.45, -0.95), Vector3(2.95, 1.25, 1.35), Vector3(0.9, 0.45, -0.95)], "fov": [52.0, 56.0],
		"fx": {"desat": 0.8, "scan": 1.0, "chroma": 1.0, "tint": 0.55}, "mix": {"music": -80.0, "rain": -30.0},
		"sfx": [[0.0, "rewind_long", -3.0]]},
	{"id": "echo", "dur": 4.5, "set": "shop", "act": "_a_echo",
		"cam": [Vector3(1.85, 1.15, 1.6), Vector3(1.65, 0.5, -0.8), Vector3(1.8, 1.05, 1.35), Vector3(1.7, 0.5, -0.8)], "fov": [56.0, 52.0],
		"flash": [0.0, 0.5], "mix": {"music": -14.0, "rain": -20.0},
		"sfx": [[0.05, "shimmer", -4.0], [1.85, "clink", -6.0]],
		"cap": [{"at": 1.3, "len": 3.6, "style": "echo", "text": "...wait. I've done this before."}]},
	# 0:55 the TV: Aurum's CEO, smiling, wearing the same device
	{"id": "tv", "dur": 6.0, "set": "shop", "act": "_a_tv",
		"cam": [Vector3(1.3, 1.95, 1.6), Vector3(1.3, 1.15, -2.2), Vector3(1.3, 1.85, 0.8), Vector3(1.3, 1.3, -2.2)], "fov": [50.0, 44.0],
		"mix": {"music": -16.0, "rain": -22.0}, "sfx": [[0.6, "tv_on", -4.0]]},
	{"id": "tv_wrist", "dur": 5.0, "set": "shop", "act": "_a_tv", "t0": 6.0, "freeze": [1.7, 5.0],
		"cam": [Vector3(1.22, 1.45, -1.05), Vector3(1.05, 1.47, -2.2), Vector3(1.11, 1.47, -1.55), Vector3(1.03, 1.47, -2.2)], "fov": [40.0, 34.0],
		"mix": {"music": -14.0, "rain": -22.0}, "sfx": [[1.7, "stinger", -3.0]],
		"cap": [{"at": 2.0, "len": 3.4, "style": "panel", "text": "They've been cheating time."}]},
	{"id": "react", "dur": 4.0, "set": "shop", "act": "_a_react",
		"cam": [Vector3(1.3, 1.1, -2.05), Vector3(1.28, 0.7, -0.2), Vector3(1.3, 1.05, -1.95), Vector3(1.28, 0.75, -0.2)], "fov": [56.0, 50.0],
		"mix": {"music": -12.0, "rain": -22.0}, "sfx": [[1.2, "shimmer", -12.0]]},
	# 1:10 montage: plans, masks, and the crew grows
	{"id": "plans", "dur": 4.0, "set": "shop", "act": "_a_plans",
		"cam": [Vector3(-1.9, 1.25, 0.75), Vector3(-3.0, 1.25, 0.35), Vector3(-1.95, 1.3, -0.45), Vector3(-3.0, 1.3, -0.8)], "fov": [44.0, 42.0],
		"dof": [0.0, 3.0], "mix": {"music": -9.0, "rain": -22.0}, "sfx": [[0.0, "whoosh", -12.0]]},
	{"id": "masks", "dur": 4.5, "set": "shop", "act": "_a_masks",
		"cam": [Vector3(0.0, 1.0, -1.75), Vector3(0.0, 0.85, 0.6), Vector3(0.0, 0.95, -1.45), Vector3(0.0, 0.85, 0.6)], "fov": [50.0, 46.0],
		"mix": {"music": -9.0, "rain": -22.0}, "sfx": [[1.5, "clamp", -10.0], [1.9, "clamp", -12.0]]},
	{"id": "crew", "dur": 6.5, "set": "shop", "act": "_a_crew",
		"cam": [Vector3(0.0, 0.35, -2.0), Vector3(0.0, 0.85, 0.6), Vector3(0.0, 0.6, -1.55), Vector3(0.0, 0.95, 0.6)], "fov": [52.0, 46.0],
		"fx": {"fade_out": 0.5}, "mix": {"music": -7.0, "rain": -22.0}, "sfx": [[1.3, "shimmer", -6.0], [2.1, "shimmer", -8.0], [5.9, "whoosh", -6.0]],
		"cap": [{"at": 0.8, "len": 5.2, "style": "lower", "text": "Then we cheat back.\nEvery loop, one more of us."}]},
	# 1:25 title card
	{"id": "title", "dur": 5.0, "set": "title", "act": "_a_title",
		"cam": [Vector3(0, 0, 0), Vector3(0, 0, -1), Vector3(0, 0, 0), Vector3(0, 0, -1)], "fov": [40.0, 40.0],
		"fx": {"fade_out": 0.6}, "mix": {"music": -80.0, "rain": -80.0}, "sfx": [[0.05, "boom", 0.0]]},
]

const POST := """
shader_type canvas_item;
uniform float ctime = 0.0;
uniform float desat = 0.0;
uniform float scan = 0.0;
uniform float chroma = 0.0;
uniform float rain = 0.0;
uniform float vignette = 0.45;
uniform float grain = 0.03;
uniform float fade = 0.0;
uniform float flash = 0.0;
uniform vec4 flash_col : source_color = vec4(1.0);
uniform float tint = 0.0;
uniform vec4 tint_col : source_color = vec4(0.5, 0.93, 1.0, 1.0);
uniform float halftone = 0.0;
uniform vec2 res = vec2(1152.0, 648.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float rain_layer(vec2 uv, float t, float cols, float len, float speed, float seed, float density) {
	vec2 q = vec2(uv.x * res.x / res.y, uv.y);
	q.x += q.y * 0.12;
	float cx = q.x * cols;
	float id = floor(cx);
	float r = hash(vec2(id, seed));
	float y = fract(q.y * (1.4 + r) - t * speed * (0.8 + 0.4 * r) + r * 7.31);
	float seg = step(y, len) * (y / len);
	float w = 1.0 - abs(fract(cx) - 0.5) * 2.0;
	return seg * pow(w, 5.0) * step(r, density) * (0.5 + r);
}

void fragment() {
	vec2 uv = UV;
	if (scan > 0.0) {
		float band = floor(uv.y * 48.0);
		uv.x += (hash(vec2(band, floor(ctime * 24.0))) - 0.5) * 0.012 * scan;
		float tear_y = fract(-ctime * 0.9);
		uv.x += smoothstep(0.05, 0.0, abs(uv.y - tear_y)) * 0.025 * scan;
	}
	float ca = chroma * 0.004;
	vec3 c = vec3(texture(TEXTURE, uv + vec2(ca, 0.0)).r, texture(TEXTURE, uv).g, texture(TEXTURE, uv - vec2(ca, 0.0)).b);
	if (rain > 0.0) {
		float r = rain_layer(UV, ctime, 55.0, 0.16, 1.7, 1.0, 0.3) * 0.5
			+ rain_layer(UV, ctime, 120.0, 0.08, 1.15, 2.0, 0.4) * 0.28;
		c += vec3(0.62, 0.72, 0.86) * r * rain;
	}
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(l), desat);
	c = mix(c, vec3(l) * tint_col.rgb * 1.5, tint);
	if (scan > 0.0) {
		c *= 1.0 - scan * 0.25 * (0.5 + 0.5 * sin(UV.y * res.y * 1.6));
		c += scan * 0.06 * hash(UV * res + ctime);
	}
	if (halftone > 0.0) {
		vec2 cell = fract(UV * res / 4.5) - 0.5;
		float dotr = (1.0 - clamp(l * 1.4, 0.0, 1.0)) * 0.6;
		float ink = smoothstep(dotr + 0.08, dotr - 0.08, length(cell));
		c = mix(c, c * (1.0 - 0.6 * ink), halftone);
	}
	vec2 v = (UV - 0.5) * vec2(1.0, 0.8);
	c *= 1.0 - vignette * smoothstep(0.2, 0.75, length(v) * 1.3);
	c += (hash(UV * res + fract(ctime) * 91.0) - 0.5) * grain;
	c = mix(c, flash_col.rgb, clamp(flash, 0.0, 1.0));
	c *= 1.0 - fade;
	COLOR = vec4(c, 1.0);
}
"""

## Lit windows on any box, in world space (no textures).
const WINDOWS := """
shader_type spatial;
uniform vec4 base : source_color = vec4(0.07, 0.075, 0.09, 1.0);
uniform vec4 warm : source_color = vec4(1.0, 0.76, 0.48, 1.0);
uniform vec4 cool : source_color = vec4(0.55, 0.88, 1.0, 1.0);
uniform float lit = 0.35;
uniform float energy = 2.0;
uniform vec2 cell = vec2(2.4, 3.3);
varying vec3 wp;
varying vec3 wn;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec2 g = (abs(wn.x) > 0.5 ? wp.zy : wp.xy) / cell;
	vec2 id = floor(g);
	vec2 f = fract(g);
	float side = step(abs(wn.y), 0.5);
	float h = hash(id + vec2(floor(wp.x * 0.05 + wp.z * 0.031) * 3.1, 0.0));
	float win = step(0.2, f.x) * step(f.x, 0.8) * step(0.28, f.y) * step(f.y, 0.78) * side;
	float on = step(1.0 - lit, h) * win * step(2.5, wp.y);
	vec3 wc = mix(warm.rgb, cool.rgb, step(0.82, fract(h * 13.7)));
	ALBEDO = mix(base.rgb, base.rgb * 0.5, win);
	ROUGHNESS = mix(0.85, 0.2, win);
	EMISSION = wc * on * energy * (0.35 + 0.65 * fract(h * 7.3));
}
"""

## Soft additive light beam (searchlights, drone, skylight shaft) on a cylinder.
const BEAM := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 col : source_color = vec4(1.0, 0.8, 0.45, 1.0);
uniform float strength = 0.2;
uniform float height = 10.0;
varying float vy;
void vertex() { vy = VERTEX.y / height + 0.5; }
void fragment() {
	float edge = pow(abs(dot(NORMAL, VIEW)), 2.0);
	ALBEDO = col.rgb * strength * edge * smoothstep(0.0, 0.3, vy) * (0.2 + 0.8 * vy * vy);
}
"""

var sfx: Sfx
var t := 0.0
var playing := true
var total := 0.0
var done := false

var _vp: SubViewport
var _cam: Camera3D
var _cam_attr: CameraAttributesPractical
var _env: Environment
var _world: Node3D
var _post: ShaderMaterial
var _screen: TextureRect
var _ui: Control
var _sets := {}
var _shot := -1
var _lt := 0.0
var _at := 0.0              # action time of the current shot (after freezes)
var _starts: Array = []
var _caps: Array = []
var _cues: Array = []
var _fx := {}
var _freeze_k := -1.0       # >= 0 while a freeze-frame holds (seconds since it began)
var _hold := 0.0
var _hint := 0.0
var _audio := {}
var _mix_target := {}
var _amb_name := ""

# actors and animated props
var crew_a: Dictionary
var crew_b: Dictionary
var courier: Dictionary
var ghost_a: Dictionary
var ghost_b: Dictionary
var ghost_a2: Dictionary
var _p := {}                # named props (Node3D)
var _shards: Array = []
var _cup_bits: Array = []
var _tv_art: Node2D
var _tv_vp: SubViewport
var _bp_vp: SubViewport
var _beams: Array = []
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	layer = 100
	var s := 0.0
	for sh in SHOTS:
		_starts.append(s)
		for c in sh.get("cap", []):
			_caps.append({"start": s + float(c["at"]), "end": s + float(c["at"]) + float(c["len"]), "text": c["text"],
				"style": c["style"], "pos": c.get("pos", Vector2.ZERO)})
		for q in sh.get("sfx", []):
			_cues.append([s + float(q[0]), q[1], float(q[2])])
		s += float(sh["dur"])
	total = s


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 11
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.world_3d = World3D.new()
	_vp.size = Vector2i(1152, 648)
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_world = Node3D.new()
	_vp.add_child(_world)
	_cam = Camera3D.new()
	_cam.near = 0.03
	_cam.far = 900.0
	_cam_attr = CameraAttributesPractical.new()
	_cam.attributes = _cam_attr
	_world.add_child(_cam)
	_cam.make_current()
	_build_env()
	_build_art()
	_build_city()
	_build_shop()
	_build_cast()
	_sets["title"] = Node3D.new()
	_world.add_child(_sets["title"])

	_screen = TextureRect.new()
	_screen.texture = _vp.get_texture()
	_screen.position = Vector2.ZERO
	_screen.size = Vector2(W, H)
	_screen.stretch_mode = TextureRect.STRETCH_SCALE
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = POST
	_post = ShaderMaterial.new()
	_post.shader = sh
	_screen.material = _post
	add_child(_screen)
	_ui = Control.new()
	_ui.position = Vector2.ZERO
	_ui.size = Vector2(W, H)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw_ui)
	add_child(_ui)

	for n in ["music", "rain", "amb"]:
		var p := AudioStreamPlayer.new()
		p.volume_db = -80.0
		add_child(p)
		_audio[n] = p
		_mix_target[n] = -80.0
	if sfx:
		# recording a movie: the music must be there from the first frame
		var movie := Engine.has_method("get_write_movie_path") and String(Engine.call("get_write_movie_path")) != ""
		sfx.build_intro(movie)
	_apply(0.0)


# ---------------------------------------------------------------- clock

func _process(delta: float) -> void:
	_fit_viewport()
	if playing and not done:
		advance(minf(delta, 0.1))
	_update_skip(delta)
	_update_audio(delta)
	_ui.queue_redraw()


## Advance the film (fires sound cues on the way). Tests call this directly to fast-forward.
func advance(dt: float) -> void:
	if done:
		return
	var prev := t
	t += dt
	if sfx and not sfx.muted:
		for q in _cues:
			if q[0] > prev and q[0] <= t:
				sfx.play(q[1], q[2])
	_apply(t)
	if t >= total:
		_finish(false)


## Jump to a time without firing cues (screenshots).
func seek(time: float) -> void:
	t = clampf(time, 0.0, total - 0.001)
	_apply(t)


func skip() -> void:
	_finish(true)


func _finish(skipped: bool) -> void:
	if done:
		return
	done = true
	playing = false
	for p in _audio.values():
		p.stop()
	finished.emit(skipped)


func shot_index_at(time: float) -> int:
	for i in range(SHOTS.size() - 1, -1, -1):
		if time >= _starts[i]:
			return i
	return 0


func shot_mid(i: int) -> float:
	return _starts[i] + float(SHOTS[i]["dur"]) * 0.5


func _fit_viewport() -> void:
	var want := Vector2i(get_viewport().get_visible_rect().size * get_viewport().get_final_transform().get_scale())
	if want.x < 64:
		want = Vector2i(1152, 648)
	if _vp.size != want:
		_vp.size = want


# ---------------------------------------------------------------- the per-frame update

func _apply(time: float) -> void:
	var i := shot_index_at(time)
	var sh: Dictionary = SHOTS[i]
	var dur := float(sh["dur"])
	_lt = clampf(time - _starts[i], 0.0, dur)
	if i != _shot:
		_enter(i)
	# freeze-frame: the action holds, the camera keeps drifting
	_at = _lt
	_freeze_k = -1.0
	if sh.has("freeze"):
		var fr: Array = sh["freeze"]
		if _lt >= fr[0]:
			_at = fr[0] + maxf(0.0, _lt - fr[1])
			if _lt < fr[1]:
				_freeze_k = _lt - fr[0]
	_at += float(sh.get("t0", 0.0))
	# camera
	var cam: Array = sh["cam"]
	var k := _lt / dur
	var e := k * k * (3.0 - 2.0 * k) * 0.55 + k * 0.45      # gentle ease, never fully stopped
	var pos: Vector3 = (cam[0] as Vector3).lerp(cam[2], e)
	var look: Vector3 = (cam[1] as Vector3).lerp(cam[3], e)
	var fovs: Array = sh["fov"]
	_cam.fov = lerpf(fovs[0], fovs[1], e)
	if sh.has("shake"):
		var s: Array = sh["shake"]
		if _lt >= s[0]:
			var a: float = s[1] * exp(-(_lt - s[0]) * 5.0)
			pos += Vector3(sin(time * 61.0), sin(time * 47.0 + 1.3), sin(time * 53.0 + 2.1)) * a
	if pos.distance_to(look) > 0.001:
		_cam.global_transform = Transform3D(Basis(), pos).looking_at(look, Vector3.UP)
	var dof: Array = sh.get("dof", [0.0, 0.0])
	_cam_attr.dof_blur_near_enabled = dof[0] > 0.0
	_cam_attr.dof_blur_near_distance = maxf(dof[0], 0.01)
	_cam_attr.dof_blur_near_transition = 0.3
	_cam_attr.dof_blur_far_enabled = dof[1] > 0.0
	_cam_attr.dof_blur_far_distance = maxf(dof[1], 0.01)
	_cam_attr.dof_blur_far_transition = 2.5
	_cam_attr.dof_blur_amount = 0.08
	# post effects
	_fx = (sh.get("fx", {}) as Dictionary).duplicate()
	var fade := 0.0
	if _fx.has("fade_in"):
		fade = maxf(fade, 1.0 - _lt / float(_fx["fade_in"]))
	if _fx.has("fade_out"):
		fade = maxf(fade, 1.0 - (dur - _lt) / float(_fx["fade_out"]))
	var flash := 0.0
	if sh.has("flash"):
		var f: Array = sh["flash"]
		if _lt >= f[0]:
			flash = f[1] * exp(-(_lt - f[0]) * 6.0)
	_fx["flash"] = flash
	_fx["fade"] = clampf(fade, 0.0, 1.0)
	if _freeze_k >= 0.0:
		_fx["halftone"] = 0.55
		_fx["desat"] = maxf(float(_fx.get("desat", 0.0)), 0.25)
		_fx["vignette"] = 0.6
	_cue_globals(time)
	if sh.has("act"):
		call(sh["act"], _at, _lt / dur)
	for key in ["desat", "scan", "chroma", "rain", "tint", "halftone", "flash", "fade"]:
		_post.set_shader_parameter(key, float(_fx.get(key, 0.0)))
	_post.set_shader_parameter("vignette", float(_fx.get("vignette", 0.45)))
	_post.set_shader_parameter("flash_col", _fx.get("flash_col", Color(0.85, 0.97, 1.0)))
	_post.set_shader_parameter("ctime", time)
	_post.set_shader_parameter("res", Vector2(W, H))


func _enter(i: int) -> void:
	_shot = i
	var sh: Dictionary = SHOTS[i]
	var set_name: String = sh["set"]
	for n in _sets:
		_sets[n].visible = n == set_name
	_env_for(set_name)
	var mix: Dictionary = sh.get("mix", {})
	for n in ["music", "rain"]:
		if mix.has(n):
			_mix_target[n] = float(mix[n])
	if mix.has("amb"):
		_amb_name = mix["amb"]
		_mix_target["amb"] = float(mix.get("amb_db", -14.0))
		if _amb_name == "":
			_mix_target["amb"] = -80.0
	# reset per-shot actor visibility; acts turn on what they need
	for c in [courier, ghost_a, ghost_b, ghost_a2]:
		c["root"].visible = false
	for n in ["mask_a", "mask_b"]:
		_p[n].visible = false
	_p["dev_table"].visible = false
	_p["dev_wrist"].visible = false
	_p["notice"].visible = false


func _cue_globals(time: float) -> void:
	# city: searchlights sweep, neon flicker
	for i in _beams.size():
		var b: Node3D = _beams[i]
		var a := time * 0.23 + i * 2.1
		b.basis = Basis(Quaternion(Vector3.UP, Vector3(sin(a) * 0.45, 1.0, cos(a * 0.8) * 0.3 - 0.15).normalized()))
	var tv_on := _shot >= 0 and String(SHOTS[_shot]["id"]) in ["tv", "tv_wrist", "react", "plans", "masks", "crew"]
	_tv_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if (_sets["shop"].visible and tv_on) or _shot < 0 \
		else SubViewport.UPDATE_DISABLED


# ---------------------------------------------------------------- environment

func _build_env() -> void:
	_env = Environment.new()
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.glow_enabled = true
	_env.glow_intensity = 0.8
	_env.glow_bloom = 0.04
	_env.glow_hdr_threshold = 1.0
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.08
	_env.adjustment_saturation = 1.05
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.015, 0.02, 0.04)
	sm.sky_horizon_color = Color(0.09, 0.08, 0.12)
	sm.ground_bottom_color = Color(0.01, 0.012, 0.02)
	sm.ground_horizon_color = Color(0.09, 0.08, 0.12)
	sm.sun_angle_max = 0.0
	sm.sky_energy_multiplier = 1.0
	sky.sky_material = sm
	_env.sky = sky
	var we := WorldEnvironment.new()
	we.environment = _env
	_world.add_child(we)


func _env_for(set_name: String) -> void:
	match set_name:
		"city":
			_env.background_mode = Environment.BG_SKY
			_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			_env.ambient_light_color = Color(0.3, 0.36, 0.55)
			_env.ambient_light_energy = 0.45
			_env.fog_enabled = true
			_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
			_env.fog_density = 0.0045
			_env.fog_light_color = Color(0.09, 0.1, 0.16)
			_env.fog_sky_affect = 0.4
			_env.volumetric_fog_enabled = false
			_env.ssr_enabled = true
			_env.ssr_max_steps = 48
			_env.ssao_enabled = false
			_env.tonemap_exposure = 1.15
			_env.glow_intensity = 0.95
		"shop":
			_env.background_mode = Environment.BG_COLOR
			_env.background_color = Color(0.01, 0.01, 0.015)
			_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			_env.ambient_light_color = Color(0.45, 0.5, 0.62)
			_env.ambient_light_energy = 0.32
			_env.fog_enabled = false
			_env.volumetric_fog_enabled = true
			_env.volumetric_fog_density = 0.035
			_env.volumetric_fog_albedo = Color(0.9, 0.92, 1.0)
			_env.volumetric_fog_length = 12.0
			_env.ssr_enabled = false
			_env.ssao_enabled = true
			_env.ssao_radius = 0.6
			_env.tonemap_exposure = 1.1
			_env.glow_intensity = 0.7
		_:
			_env.background_mode = Environment.BG_COLOR
			_env.background_color = Color(0, 0, 0)
			_env.ambient_light_energy = 0.0
			_env.fog_enabled = false
			_env.volumetric_fog_enabled = false
			_env.ssr_enabled = false
			_env.ssao_enabled = false


# ---------------------------------------------------------------- building helpers

func _mi(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, scl := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.scale = scl
	m.rotation = rot
	parent.add_child(m)
	return m


func _bx(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mi(parent, b, mat, pos, Vector3.ONE, rot)


func _cy(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, rb := -1.0, seg := 24) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r if rb < 0.0 else rb
	c.height = h
	c.radial_segments = seg
	return _mi(parent, c, mat, pos, Vector3.ONE, rot)


func _sp(parent: Node3D, r: float, pos: Vector3, mat: Material, scl := Vector3.ONE) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	return _mi(parent, s, mat, pos, scl)


func _tor(parent: Node3D, inner: float, outer: float, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = 32
	tm.ring_segments = 12
	return _mi(parent, tm, mat, pos, Vector3.ONE, rot)


func _mat(col: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


func _glow(col: Color, energy := 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col.darkened(0.4)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


func _shader(code: String) -> ShaderMaterial:
	var s := Shader.new()
	s.code = code
	var m := ShaderMaterial.new()
	m.shader = s
	return m


## Neon / sign lettering (Label3D: the system's variable fonts can't be extruded by TextMesh).
## The colour comes from the given glow material's emission, HDR so it blooms.
func _text(parent: Node3D, s: String, height: float, mat: StandardMaterial3D, pos: Vector3, rot := Vector3.ZERO) -> Label3D:
	var l := Label3D.new()
	l.text = s
	l.font = Gfx.heading()
	l.font_size = 96
	l.pixel_size = height / 70.0
	l.outline_size = 0
	var e := mat.emission
	var k := 1.5 / maxf(maxf(e.r, e.g), maxf(e.b, 0.01))
	l.modulate = Color(e.r * k, e.g * k, e.b * k, 1.0)
	l.shaded = false
	l.double_sided = true
	l.position = pos
	l.rotation = rot
	parent.add_child(l)
	return l


func _label(parent: Node3D, s: String, px: int, col: Color, pos: Vector3, rot: Vector3, size := 0.0005, font: Font = null) -> Label3D:
	var l := Label3D.new()
	l.text = s
	l.font = font if font else Gfx.heading()
	l.font_size = px
	l.pixel_size = size
	l.modulate = col
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.position = pos
	l.rotation = rot
	parent.add_child(l)
	return l


func _omni(parent: Node3D, pos: Vector3, col: Color, energy: float, rng: float, shadow := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = shadow
	parent.add_child(l)
	return l


func _spot(parent: Node3D, pos: Vector3, dir: Vector3, col: Color, energy: float, rng: float, angle: float, shadow := true) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.spot_range = rng
	l.spot_angle = angle
	l.shadow_enabled = shadow
	parent.add_child(l)
	l.position = pos
	l.basis = Basis(Quaternion(Vector3.FORWARD, dir.normalized()))
	return l


func _beam(parent: Node3D, origin: Vector3, dir: Vector3, length: float, r0: float, r1: float, col: Color, strength: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = origin
	parent.add_child(pivot)
	pivot.basis = Basis(Quaternion(Vector3.UP, dir.normalized()))
	var m := _shader(BEAM)
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("strength", strength)
	m.set_shader_parameter("height", length)
	# top (narrow, bright) at the light; the cylinder runs along +Y of the pivot
	var c := _cy(pivot, r1, length, Vector3(0, length / 2.0, 0), m, Vector3(PI, 0, 0), r0, 32)
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return pivot


# ---------------------------------------------------------------- 2D art (TV picture, blueprints)

func _build_art() -> void:
	_tv_vp = SubViewport.new()
	_tv_vp.size = Vector2i(768, 432)
	_tv_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_tv_vp.disable_3d = true
	add_child(_tv_vp)
	_tv_art = TvArt.new()
	_tv_vp.add_child(_tv_art)
	_bp_vp = SubViewport.new()
	_bp_vp.size = Vector2i(1024, 640)
	_bp_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_bp_vp.disable_3d = true
	add_child(_bp_vp)
	_bp_vp.add_child(BlueprintArt.new())
	# the blueprint never changes: stop re-rendering it after a few frames
	get_tree().create_timer(0.3).timeout.connect(func(): _bp_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED)


# ---------------------------------------------------------------- the city (harbour, street, rooftops)

func _build_city() -> void:
	var city := Node3D.new()
	_world.add_child(city)
	_sets["city"] = city
	var win := _shader(WINDOWS)
	var win_dense := _shader(WINDOWS)
	win_dense.set_shader_parameter("lit", 0.5)
	win_dense.set_shader_parameter("base", Color(0.06, 0.065, 0.085))
	# moonlight
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.5, 0.6, 0.9)
	moon.light_energy = 0.22
	moon.rotation_degrees = Vector3(-35, 30, 0)
	city.add_child(moon)
	# harbour water: dark, glossy, rippled
	var water := _mat(Color(0.02, 0.025, 0.035), 0.05, 0.0)
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 4.0
	var nz := FastNoiseLite.new()
	nz.frequency = 0.03
	nt.noise = nz
	water.normal_enabled = true
	water.normal_texture = nt
	water.normal_scale = 0.35
	water.uv1_scale = Vector3(60, 60, 60)
	var pm := PlaneMesh.new()
	pm.size = Vector2(900, 900)
	_mi(city, pm, water, Vector3(0, -0.6, -150))
	# skyline across the harbour (taller towards Aurum)
	for i in 70:
		var x := _rng.randf_range(-260.0, 260.0)
		var z := _rng.randf_range(-250.0, -120.0)
		var hgt := _rng.randf_range(14.0, 46.0) + 45.0 * exp(-pow((x - 20.0) / 90.0, 2.0)) * _rng.randf()
		var wdt := _rng.randf_range(10.0, 26.0)
		if absf(x - 20.0) < 22.0 and z > -200.0:
			continue
		_bx(city, Vector3(wdt, hgt, _rng.randf_range(10.0, 24.0)), Vector3(x, hgt / 2.0 - 0.6, z), win_dense if i % 2 == 0 else win)
	# harbour sides, framing the water
	for side in [-1.0, 1.0]:
		for i in 7:
			var hgt := _rng.randf_range(12.0, 34.0)
			var z := -100.0 + i * 22.0 + _rng.randf_range(-4.0, 4.0)
			var x: float = side * _rng.randf_range(62.0, 90.0)
			_bx(city, Vector3(18, hgt, 18), Vector3(x, hgt / 2.0 - 0.6, z), win)
	# quay lights along the water's edge
	var lamp_m := _glow(Color(1.0, 0.8, 0.55), 6.0)
	for i in 26:
		_sp(city, 0.5, Vector3(-150 + i * 12.0, 3.0, -112), lamp_m)
	# neon accents on a few mid buildings (cyan + amber only)
	var neon_c := _glow(CYAN, 6.0)
	var neon_a := _glow(AMBER, 6.0)
	_text(city, "HOTEL", 4.0, neon_c, Vector3(-95, 30, -118), Vector3.ZERO)
	_text(city, "NOODLES", 3.0, neon_a, Vector3(-40, 18, -120), Vector3.ZERO)
	_text(city, "VEYRA", 5.0, neon_c, Vector3(110, 36, -125), Vector3.ZERO)
	_bx(city, Vector3(0.6, 26, 0.6), Vector3(-70, 22, -117), neon_c)
	_bx(city, Vector3(0.6, 20, 0.6), Vector3(82, 18, -117), neon_a)
	_build_aurum(city)
	_build_street(city)
	_build_roofs(city, win)


func _build_aurum(city: Node3D) -> void:
	var gold := _mat(Color(0.85, 0.62, 0.25), 0.28, 0.9)
	gold.emission_enabled = true
	gold.emission = Color(0.9, 0.6, 0.2)
	gold.emission_energy_multiplier = 0.25
	var fin := _glow(Color(1.0, 0.78, 0.4), 5.0)
	var base := Vector3(20, -0.6, -175)
	var w := 30.0
	var y := 0.0
	# stepped, tapering tower
	for i in 5:
		var hgt: float = [50.0, 40.0, 32.0, 24.0, 16.0][i]
		_bx(city, Vector3(w, hgt, w * 0.8), base + Vector3(0, y + hgt / 2.0, 0), gold)
		for fx in [-0.5, -0.17, 0.17, 0.5]:
			_bx(city, Vector3(0.5, hgt - 2.0, 0.5), base + Vector3(fx * w, y + hgt / 2.0, w * 0.4 + 0.3), fin)
		_bx(city, Vector3(w + 0.8, 0.5, w * 0.8 + 0.8), base + Vector3(0, y + hgt, 0), fin)
		y += hgt
		w *= 0.8
	# crown + spire
	_cy(city, w * 0.45, 8.0, base + Vector3(0, y + 4.0, 0), gold, Vector3.ZERO, w * 0.6)
	_tor(city, w * 0.5, w * 0.62, base + Vector3(0, y + 2.0, 0), fin)
	_cy(city, 0.25, 22.0, base + Vector3(0, y + 19.0, 0), fin, Vector3.ZERO, 0.8)
	_sp(city, 1.0, base + Vector3(0, y + 30.5, 0), _glow(Color(1.0, 0.85, 0.5), 10.0))
	_text(city, "AURUM", 9.0, _glow(Color(1.0, 0.82, 0.45), 6.0), base + Vector3(0, 118, 13.0), Vector3.ZERO)
	# uplights + searchlights into the rain
	for sx in [-1.0, 1.0]:
		_spot(city, base + Vector3(sx * 22, 1, 30), Vector3(-sx * 0.25, 1.0, -0.45), Color(1.0, 0.75, 0.4), 60.0, 200.0, 18.0, false)
	for i in 3:
		_beams.append(_beam(city, base + Vector3(-8 + i * 8, y + 1.0, 0), Vector3.UP + Vector3(0.1, 0, 0), 260.0, 0.6, 14.0,
			Color(1.0, 0.82, 0.5), 0.12))
	_omni(city, base + Vector3(0, 60, 30), Color(1.0, 0.7, 0.35), 8.0, 140.0)


## Quay Lane: the print shop's facade at street level, wet asphalt, a street lamp.
func _build_street(city: Node3D) -> void:
	var asphalt := _mat(Color(0.035, 0.038, 0.045), 0.1, 0.0)
	_bx(city, Vector3(80, 1.0, 40), Vector3(0, -0.5, 78), asphalt)
	_bx(city, Vector3(80, 0.16, 3.4), Vector3(0, 0.08, 61.7), _mat(Color(0.1, 0.1, 0.11), 0.35))
	var puddle := _mat(Color(0.01, 0.012, 0.018), 0.02, 0.0)
	for p in [Vector3(-1.5, 0.005, 66), Vector3(2.5, 0.005, 69), Vector3(-4, 0.005, 71)]:
		_cy(city, 1.4, 0.01, p, puddle, Vector3.ZERO, -1.0, 32).scale = Vector3(1.6, 1, 0.8)
	var brick := _mat(Color(0.16, 0.12, 0.11), 0.85)
	var win := _shader(WINDOWS)
	win.set_shader_parameter("lit", 0.3)
	win.set_shader_parameter("energy", 0.9)
	win.set_shader_parameter("cell", Vector2(1.8, 2.6))
	win.set_shader_parameter("base", Color(0.1, 0.08, 0.075))
	# the shop's building + neighbours
	_bx(city, Vector3(12, 10, 8), Vector3(0, 5, 56), win)
	_bx(city, Vector3(12, 2.8, 0.3), Vector3(0, 1.4, 60.05), brick)
	_bx(city, Vector3(11, 14, 8), Vector3(-11.6, 7, 55.5), win)
	_bx(city, Vector3(11, 8, 8), Vector3(11.6, 4, 56), win)
	# shopfront: warm window with the press and two round silhouettes inside, door, sign, awning
	var warm := _glow(Color(1.0, 0.7, 0.42), 1.6)
	_bx(city, Vector3(5.2, 1.9, 0.05), Vector3(-1.6, 1.35, 60.22), warm)
	var sil := _mat(Color(0.05, 0.04, 0.04), 0.9)
	_bx(city, Vector3(1.4, 0.8, 0.04), Vector3(-3.1, 0.82, 60.25), sil)
	_sp(city, 0.42, Vector3(-0.9, 0.95, 60.27), sil, Vector3(1, 1.12, 0.1))
	_sp(city, 0.42, Vector3(0.4, 0.95, 60.27), sil, Vector3(1, 1.12, 0.1))
	_sp(city, 0.3, Vector3(-0.9, 1.43, 60.27), sil, Vector3(1, 0.62, 0.1))
	_sp(city, 0.3, Vector3(0.4, 1.43, 60.27), sil, Vector3(1, 0.62, 0.1))
	var frame := _mat(Color(0.05, 0.06, 0.06), 0.4, 0.3)
	for x in [-4.25, -1.6, 1.05]:
		_bx(city, Vector3(0.14, 2.0, 0.12), Vector3(x, 1.35, 60.3), frame)
	_bx(city, Vector3(5.5, 0.14, 0.14), Vector3(-1.6, 2.35, 60.3), frame)
	_bx(city, Vector3(5.5, 0.4, 0.2), Vector3(-1.6, 0.3, 60.3), frame)
	_bx(city, Vector3(1.4, 2.3, 0.12), Vector3(2.6, 1.15, 60.25), _mat(Color(0.08, 0.1, 0.1), 0.5))
	_bx(city, Vector3(0.7, 0.6, 0.05), Vector3(2.6, 1.6, 60.32), _glow(Color(1.0, 0.7, 0.42), 1.2))
	_bx(city, Vector3(7.6, 1.0, 0.2), Vector3(-0.6, 3.55, 60.3), _mat(Color(0.04, 0.045, 0.05), 0.5))
	_text(city, "SECOND RUN", 0.62, _glow(CYAN, 7.0), Vector3(-0.9, 3.6, 60.45))
	_text(city, "PRINT CO.", 0.22, _glow(Color(1, 0.93, 0.85), 3.0), Vector3(2.35, 3.38, 60.45))
	var awning := Cute.toon(Color(0.12, 0.2, 0.22), Color(0.82, 0.8, 0.72), 4.0, 0.2, false)
	_bx(city, Vector3(6.0, 0.08, 1.1), Vector3(-1.6, 2.6, 60.8), awning, Vector3(0.3, 0, 0))
	_omni(city, Vector3(-1.6, 1.4, 61.4), Color(1.0, 0.7, 0.45), 2.5, 7.0)
	_omni(city, Vector3(-0.6, 3.4, 61.0), CYAN, 3.0, 6.0)
	# street lamp
	var pole := _mat(Color(0.06, 0.065, 0.07), 0.4, 0.6)
	_cy(city, 0.07, 5.2, Vector3(-6.0, 2.6, 62.6), pole)
	_bx(city, Vector3(1.0, 0.1, 0.1), Vector3(-5.6, 5.15, 62.6), pole)
	_bx(city, Vector3(0.5, 0.1, 0.25), Vector3(-5.2, 5.05, 62.6), _glow(Color(1.0, 0.85, 0.65), 6.0))
	_spot(city, Vector3(-5.2, 5.0, 62.6), Vector3(0, -1, 0.05), Color(1.0, 0.8, 0.6), 12.0, 12.0, 40.0)
	_beam(city, Vector3(-5.2, 5.0, 62.6), Vector3(0, -1, 0.05), 5.2, 0.15, 2.4, Color(1.0, 0.85, 0.6), 0.06)


## Rooftops for the courier's escape (with a drone and police lights below).
func _build_roofs(city: Node3D, win: Material) -> void:
	var roof := _mat(Color(0.12, 0.125, 0.13), 0.35)
	var ledge := _mat(Color(0.18, 0.18, 0.19), 0.6)
	for r in [[Vector2(80, 100), 20.0], [Vector2(62, 77), 20.6], [Vector2(40, 59), 19.6]]:
		var xs: Vector2 = r[0]
		var top: float = r[1]
		var cx := (xs.x + xs.y) / 2.0
		var w := xs.y - xs.x
		_bx(city, Vector3(w, top + 0.6, 14), Vector3(cx, (top - 0.6) / 2.0, 27), win)
		_bx(city, Vector3(w, 0.05, 14), Vector3(cx, top + 0.02, 27), roof)
		for z in [20.1, 33.9]:
			_bx(city, Vector3(w, 0.5, 0.2), Vector3(cx, top + 0.25, z), ledge)
		for x in [xs.x + 0.1, xs.y - 0.1]:
			_bx(city, Vector3(0.2, 0.5, 14), Vector3(x, top + 0.25, 27), ledge)
		# rooftop clutter
		_bx(city, Vector3(2.0, 1.2, 1.4), Vector3(cx - 3.0, top + 0.6, 31), ledge)
		_bx(city, Vector3(1.2, 0.8, 1.2), Vector3(cx + 4.0, top + 0.4, 22.5), ledge)
		_cy(city, 1.0, 1.8, Vector3(cx + 2.0, top + 1.9, 31.5), _mat(Color(0.22, 0.17, 0.13), 0.8))
		for lx in [-0.7, 0.7]:
			_cy(city, 0.05, 1.0, Vector3(cx + 2.0 + lx, top + 0.5, 31.5), ledge)
	_cy(city, 0.04, 5.0, Vector3(85, 22.5, 22), ledge)
	_p["blink"] = _sp(city, 0.12, Vector3(85, 25.0, 22), _glow(Color(1.0, 0.2, 0.2), 8.0))
	# police lights from the street below
	_p["cop_r"] = _omni(city, Vector3(86, 3.0, 40), Color(1.0, 0.15, 0.2), 0.0, 30.0)
	_p["cop_b"] = _omni(city, Vector3(74, 3.0, 40), Color(0.25, 0.45, 1.0), 0.0, 30.0)
	# drone with a searchlight
	var drone := Node3D.new()
	city.add_child(drone)
	var dm := _mat(Color(0.1, 0.1, 0.11), 0.3, 0.5)
	_bx(drone, Vector3(0.7, 0.2, 0.5), Vector3.ZERO, dm)
	for p in [Vector3(-0.5, 0.05, -0.4), Vector3(0.5, 0.05, -0.4), Vector3(-0.5, 0.05, 0.4), Vector3(0.5, 0.05, 0.4)]:
		_cy(drone, 0.28, 0.02, p, _mat(Color(0.3, 0.3, 0.32, 1.0), 0.5))
		_bx(drone, Vector3(0.1, 0.06, 0.1), p * 0.6, dm)
	_sp(drone, 0.06, Vector3(0.3, -0.05, -0.26), _glow(Color(1, 0.2, 0.2), 6.0))
	_sp(drone, 0.06, Vector3(-0.3, -0.05, -0.26), _glow(Color(0.3, 0.5, 1.0), 6.0))
	var dl := _spot(drone, Vector3(0, -0.15, 0), Vector3(0, -1, 0), Color(0.85, 0.92, 1.0), 40.0, 16.0, 14.0)
	_p["drone_light"] = dl
	_p["drone_beam"] = _beam(drone, Vector3(0, -0.15, 0), Vector3(0, -1, 0), 8.0, 0.1, 1.9, Color(0.85, 0.93, 1.0), 0.35)
	_p["drone"] = drone


# ---------------------------------------------------------------- the print shop

func _build_shop() -> void:
	var shop := Node3D.new()
	_world.add_child(shop)
	_sets["shop"] = shop
	var wall := _mat(Color(0.25, 0.29, 0.3), 0.9)
	var wains := _mat(Color(0.12, 0.16, 0.17), 0.7)
	var wood := Cute.toon(Color(0.3, 0.2, 0.13), Color(0.26, 0.17, 0.11), 5.5, 0.35, false)
	var dark := _mat(Color(0.07, 0.075, 0.08), 0.5)
	var paper := _mat(PAPER, 0.85)
	# floor, walls, ceiling with the skylight opening
	_bx(shop, Vector3(6.4, 0.1, 4.8), Vector3(0, -0.05, 0), wood)
	_bx(shop, Vector3(6.4, 2.9, 0.1), Vector3(0, 1.45, -2.25), wall)
	_bx(shop, Vector3(6.4, 0.9, 0.06), Vector3(0, 0.45, -2.19), wains)
	for x in [-3.15, 3.15]:
		_bx(shop, Vector3(0.1, 2.9, 4.6), Vector3(x, 1.45, 0), wall)
		_bx(shop, Vector3(0.06, 0.9, 4.6), Vector3(x - signf(x) * 0.06, 0.45, 0), wains)
	# front wall with the window (left) and the door (right)
	_bx(shop, Vector3(0.6, 2.9, 0.1), Vector3(-2.85, 1.45, 2.25), wall)
	_bx(shop, Vector3(3.3, 0.6, 0.1), Vector3(-0.9, 0.3, 2.25), wall)
	_bx(shop, Vector3(3.3, 0.9, 0.1), Vector3(-0.9, 2.45, 2.25), wall)
	_bx(shop, Vector3(0.6, 2.9, 0.1), Vector3(1.0, 1.45, 2.25), wall)
	_bx(shop, Vector3(0.95, 0.9, 0.1), Vector3(2.68, 2.45, 2.25), wall)
	_bx(shop, Vector3(0.5, 2.9, 0.1), Vector3(2.9, 1.45, 2.25), wall)
	var glass := _mat(Color(0.5, 0.65, 0.8, 0.12), 0.05)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var g := _bx(shop, Vector3(3.3, 1.4, 0.02), Vector3(-0.9, 1.3, 2.25), glass)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the street outside: a cool glow and the sign seen backwards
	var street := _glow(Color(0.25, 0.4, 0.6), 0.7)
	_bx(shop, Vector3(8, 4, 0.1), Vector3(0, 1.5, 3.6), street)
	_text(shop, "SECOND RUN", 0.34, _glow(CYAN, 5.0), Vector3(-0.9, 1.85, 2.4), Vector3(0, PI, 0))
	_omni(shop, Vector3(-0.9, 1.4, 3.0), Color(0.45, 0.65, 1.0), 2.2, 5.0)
	# door (slightly short: light and the notice come under it)
	var door := Node3D.new()
	door.position = Vector3(1.72, 0, 2.22)
	shop.add_child(door)
	_bx(door, Vector3(0.88, 1.95, 0.06), Vector3(0, 1.0, 0), _mat(Color(0.16, 0.12, 0.09), 0.6))
	_bx(door, Vector3(0.5, 0.5, 0.03), Vector3(0, 1.5, -0.03), _glow(Color(0.3, 0.45, 0.65), 0.8))
	_sp(door, 0.035, Vector3(0.32, 0.95, -0.05), _mat(Color(0.8, 0.65, 0.35), 0.3, 0.9))
	_bx(shop, Vector3(0.88, 0.022, 0.03), Vector3(1.72, 0.012, 2.27), _glow(Color(0.7, 0.85, 1.0), 4.0))
	_p["feet"] = Node3D.new()
	shop.add_child(_p["feet"])
	for x in [-0.12, 0.12]:
		_bx(_p["feet"], Vector3(0.14, 0.03, 0.05), Vector3(1.72 + x, 0.015, 2.31), _mat(Color(0, 0, 0), 1.0))
	_omni(shop, Vector3(1.72, 0.08, 2.0), Color(0.6, 0.8, 1.0), 0.5, 1.0)
	# ceiling + skylight
	var ceil := _mat(Color(0.15, 0.16, 0.17), 0.9)
	_bx(shop, Vector3(6.4, 0.1, 1.85), Vector3(0, 2.85, -1.32), ceil)
	_bx(shop, Vector3(6.4, 0.1, 1.85), Vector3(0, 2.85, 1.42), ceil)
	_bx(shop, Vector3(2.55, 0.1, 1.0), Vector3(-1.92, 2.85, 0.15), ceil)
	_bx(shop, Vector3(2.55, 0.1, 1.0), Vector3(1.92, 2.85, 0.15), ceil)
	var sky := Node3D.new()
	shop.add_child(sky)
	_p["skylight"] = sky
	_bx(sky, Vector3(1.3, 0.02, 1.0), SKY_POS + Vector3(0, 0.02, 0), glass).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for x in [-0.65, 0.0, 0.65]:
		_bx(shop, Vector3(0.05, 0.08, 1.0), SKY_POS + Vector3(x, 0.03, 0), dark)
	_bx(shop, Vector3(2.0, 0.05, 2.0), SKY_POS + Vector3(0, 0.6, 0), _glow(Color(0.2, 0.3, 0.45), 0.6))
	var sl := _spot(shop, SKY_POS + Vector3(0, 0.5, 0), Vector3(0.1, -1, 0.15), Color(0.55, 0.7, 1.0), 6.0, 6.0, 26.0)
	sl.light_volumetric_fog_energy = 3.0
	_p["sky_light"] = sl
	# workbench with lamp, paper, cutting mat, coffee cup
	var bench := _mat(Color(0.36, 0.25, 0.16), 0.55)
	_bx(shop, Vector3(1.9, 0.06, 0.65), Vector3(1.3, BENCH_Y - 0.03, -1.47), bench)
	for p in [Vector3(0.42, 0, -1.2), Vector3(2.18, 0, -1.2), Vector3(0.42, 0, -1.74), Vector3(2.18, 0, -1.74)]:
		_bx(shop, Vector3(0.06, BENCH_Y - 0.06, 0.06), p + Vector3(0, (BENCH_Y - 0.06) / 2.0, 0), dark)
	_bx(shop, Vector3(1.8, 0.04, 0.5), Vector3(1.3, 0.18, -1.47), bench)
	_bx(shop, Vector3(0.6, 0.008, 0.42), Vector3(1.15, BENCH_Y + 0.004, -1.47), _mat(Color(0.12, 0.28, 0.24), 0.8))
	for i in 5:
		_bx(shop, Vector3(0.3, 0.012, 0.42), Vector3(0.7, BENCH_Y + 0.006 + i * 0.012, -1.55), paper, Vector3(0, 0.04 * i, 0))
	_bx(shop, Vector3(0.36, 0.25, 0.2), Vector3(1.95, BENCH_Y + 0.125, -1.68), _mat(Color(0.75, 0.55, 0.25), 0.8))
	# desk lamp
	_cy(shop, 0.08, 0.03, Vector3(0.6, BENCH_Y + 0.015, -1.7), dark)
	_cy(shop, 0.015, 0.6, Vector3(0.65, BENCH_Y + 0.3, -1.6), dark, Vector3(-0.35, 0, -0.15))
	_cy(shop, 0.04, 0.14, Vector3(0.75, BENCH_Y + 0.6, -1.45), _mat(AMBER.darkened(0.3), 0.4, 0.4), Vector3(0.6, 0, 0.4), 0.11)
	_sp(shop, 0.035, Vector3(0.77, BENCH_Y + 0.55, -1.43), _glow(Color(1.0, 0.8, 0.5), 8.0))
	var lamp := _spot(shop, Vector3(0.78, BENCH_Y + 0.56, -1.42), Vector3(0.5, -1, 0.2), Color(1.0, 0.72, 0.42), 5.0, 3.0, 50.0)
	lamp.light_volumetric_fog_energy = 0.5
	# coffee cup
	var cup := Node3D.new()
	shop.add_child(cup)
	_p["cup"] = cup
	var ceramic := Cute.toon(Color(0.95, 0.94, 0.9), Color.WHITE, 0.0, 0.7, false)
	_cy(cup, 0.05, 0.11, Vector3(0, 0.055, 0), ceramic, Vector3.ZERO, 0.042)
	_cy(cup, 0.044, 0.005, Vector3(0, 0.1, 0), _mat(Color(0.12, 0.06, 0.03), 0.15))
	_tor(cup, 0.022, 0.034, Vector3(0.055, 0.06, 0), ceramic, Vector3(PI / 2, 0, 0))
	_bx(cup, Vector3(0.06, 0.03, 0.002), Vector3(0, 0.06, -0.047), _mat(AMBER, 0.6))
	for i in 5:
		var bit := _bx(shop, Vector3(0.05, 0.04, 0.012), Vector3.ZERO, ceramic)
		_cup_bits.append(bit)
	_p["puddle"] = _cy(shop, 1.0, 0.004, Vector3.ZERO, _mat(Color(0.1, 0.05, 0.02), 0.08), Vector3.ZERO, -1.0, 32)
	# printing press
	var press := Node3D.new()
	press.position = Vector3(-1.45, 0, -1.5)
	shop.add_child(press)
	var iron := _mat(Color(0.14, 0.2, 0.19), 0.45, 0.55)
	_bx(press, Vector3(1.2, 0.55, 0.7), Vector3(0, 0.3, 0), iron)
	_bx(press, Vector3(1.0, 0.04, 0.62), Vector3(0, 0.6, 0), _mat(Color(0.3, 0.3, 0.3), 0.35, 0.7))
	_p["rollers"] = []
	for i in 3:
		_p["rollers"].append(_cy(press, 0.07, 0.95, Vector3(0, 0.72 + i * 0.0, -0.2 + i * 0.2), dark, Vector3(0, 0, PI / 2)))
	var wheel := _tor(press, 0.2, 0.26, Vector3(-0.66, 0.6, 0), _mat(Color(0.55, 0.42, 0.2), 0.35, 0.8), Vector3(0, 0, PI / 2))
	_p["wheel"] = wheel
	for i in 4:
		_bx(press, Vector3(0.45, 0.008, 0.6), Vector3(0.0, 0.85 + i * 0.01, 0.1), paper, Vector3(-0.2, 0, 0))
	_cy(shop, 0.006, 0.9, Vector3(-1.45, 2.4, -1.4), dark)
	_cy(shop, 0.06, 0.12, Vector3(-1.45, 1.93, -1.4), _mat(Color(0.12, 0.2, 0.2), 0.4, 0.4), Vector3.ZERO, 0.17)
	_sp(shop, 0.05, Vector3(-1.45, 1.86, -1.4), _glow(Color(1.0, 0.78, 0.5), 6.0))
	_omni(shop, Vector3(-1.45, 1.75, -1.3), Color(1.0, 0.72, 0.45), 1.8, 3.5, true)
	# shelves of paper reams (muted colours, one amber)
	for s in 3:
		var y := 1.0 + s * 0.42
		_bx(shop, Vector3(2.2, 0.04, 0.3), Vector3(-1.6, y, -2.05), bench)
		for r in 6:
			var c: Color = [Color(0.85, 0.83, 0.78), Color(0.45, 0.55, 0.6), Color(0.8, 0.8, 0.76), AMBER.darkened(0.15),
				Color(0.55, 0.5, 0.45), Color(0.85, 0.84, 0.8)][(r + s * 2) % 6]
			_bx(shop, Vector3(0.28, 0.12 + 0.06 * ((r + s) % 3), 0.24), Vector3(-2.5 + r * 0.34, y + 0.08 + 0.03 * ((r + s) % 3), -2.05), _mat(c, 0.85))
	# posters (the shop's own prints)
	_poster(shop, Vector3(-2.7, 1.9, -2.19), Vector2(0.5, 0.7), AMBER, 0)
	_poster(shop, Vector3(3.09, 1.55, 0.9), Vector2(0.55, 0.75), CYAN.darkened(0.3), 1)
	_poster(shop, Vector3(3.09, 1.6, -0.2), Vector2(0.4, 0.55), Color(0.85, 0.83, 0.78), 2)
	# clock: 11:48
	var clock := Node3D.new()
	clock.position = Vector3(0.0, 2.25, -2.18)
	shop.add_child(clock)
	_cy(clock, 0.17, 0.03, Vector3.ZERO, _mat(Color(0.92, 0.9, 0.85), 0.6), Vector3(PI / 2, 0, 0))
	_tor(clock, 0.165, 0.19, Vector3.ZERO, dark, Vector3(PI / 2, 0, 0))
	var hh := Node3D.new()
	hh.position = Vector3(0, 0, 0.02)
	clock.add_child(hh)
	hh.rotation.z = -TAU * (11.8 / 12.0)
	_bx(hh, Vector3(0.015, 0.09, 0.005), Vector3(0, 0.045, 0), dark)
	var mh := Node3D.new()
	mh.position = Vector3(0, 0, 0.025)
	clock.add_child(mh)
	mh.rotation.z = -TAU * (48.0 / 60.0)
	_bx(mh, Vector3(0.01, 0.14, 0.005), Vector3(0, 0.07, 0), dark)
	# the TV on the back wall above the bench
	var tv := Node3D.new()
	tv.position = TV_POS
	shop.add_child(tv)
	_bx(tv, Vector3(TV_SIZE.x + 0.06, TV_SIZE.y + 0.06, 0.05), Vector3(0, 0, -0.01), _mat(Color(0.03, 0.03, 0.035), 0.3, 0.3))
	var scr := StandardMaterial3D.new()
	scr.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	scr.albedo_texture = _tv_vp.get_texture()
	scr.albedo_color = Color.BLACK
	var q := QuadMesh.new()
	q.size = TV_SIZE
	_mi(tv, q, scr, Vector3(0, 0, 0.018))
	_p["tv_mat"] = scr
	_p["tv_light"] = _omni(shop, TV_POS + Vector3(0, -0.1, 0.6), Color(1.0, 0.75, 0.4), 0.0, 3.0)
	# corkboard with blueprints, photos and amber string
	var board := Node3D.new()
	board.position = Vector3(-3.08, 1.3, -0.2)
	board.rotation.y = PI / 2
	shop.add_child(board)
	_bx(board, Vector3(2.3, 1.15, 0.03), Vector3.ZERO, _mat(Color(0.45, 0.33, 0.22), 0.95))
	var cork := board
	board = Node3D.new()
	cork.add_child(board)
	_p["plans"] = board
	var bp := StandardMaterial3D.new()
	bp.albedo_texture = _bp_vp.get_texture()
	bp.roughness = 0.8
	bp.emission_enabled = true
	bp.emission_texture = _bp_vp.get_texture()
	bp.emission_energy_multiplier = 0.25
	var bq := QuadMesh.new()
	bq.size = Vector2(1.25, 0.78)
	_mi(board, bq, bp, Vector3(-0.35, 0.0, 0.025), Vector3.ONE, Vector3(0, 0, 0.02))
	var photo := StandardMaterial3D.new()
	photo.albedo_texture = _tv_vp.get_texture()
	photo.roughness = 0.5
	var pq := QuadMesh.new()
	pq.size = Vector2(0.48, 0.27)
	_bx(board, Vector3(0.52, 0.31, 0.004), Vector3(0.72, 0.28, 0.025), paper, Vector3(0, 0, -0.06))
	_mi(board, pq, photo, Vector3(0.72, 0.28, 0.03), Vector3.ONE, Vector3(0, 0, -0.06))
	_bx(board, Vector3(0.34, 0.44, 0.004), Vector3(0.75, -0.22, 0.025), paper, Vector3(0, 0, 0.05))
	_bx(board, Vector3(0.3, 0.36, 0.005), Vector3(0.75, -0.2, 0.028), _mat(Color(0.75, 0.55, 0.22), 0.4, 0.6), Vector3(0, 0, 0.05))
	_label(board, "AURUM", 64, Color(0.2, 0.12, 0.03), Vector3(0.75, -0.36, 0.032), Vector3(0, 0, 0.05), 0.0011)
	var pins := [Vector3(-0.35, 0.33, 0.04), Vector3(0.72, 0.42, 0.04), Vector3(0.75, -0.02, 0.04), Vector3(-0.1, -0.12, 0.04)]
	var pin_m := _glow(AMBER, 1.5)
	for p in pins:
		_sp(board, 0.018, p, pin_m)
	var string := _glow(AMBER, 2.0)
	for pr in [[0, 1], [1, 2], [2, 3]]:
		var a: Vector3 = pins[pr[0]]
		var b: Vector3 = pins[pr[1]]
		var s := _cy(board, 0.003, a.distance_to(b), (a + b) / 2.0, string, Vector3.ZERO, -1.0, 6)
		s.rotation.z = atan2(b.y - a.y, b.x - a.x) - PI / 2
	_spot(shop, Vector3(-2.2, 2.6, -0.2), Vector3(-1, -0.6, 0), Color(1.0, 0.85, 0.65), 2.5, 3.0, 40.0, false)
	# the notice (slides under the door)
	var notice := Node3D.new()
	shop.add_child(notice)
	_p["notice"] = notice
	_bx(notice, Vector3(0.21, 0.003, 0.297), Vector3.ZERO, paper)
	_bx(notice, Vector3(0.21, 0.004, 0.05), Vector3(0, 0.0005, -0.12), _mat(Color(0.72, 0.1, 0.1), 0.7))
	var flat := Vector3(-PI / 2, 0, 0)
	_label(notice, "AURUM BANK", 48, PAPER, Vector3(0, 0.004, -0.12), flat, 0.0006)
	_label(notice, "FORECLOSED", 64, Color(0.75, 0.08, 0.08), Vector3(0, 0.004, -0.02), Vector3(-PI / 2, 0.0, 0.16), 0.00052)
	_label(notice, "NOTICE OF SEIZURE  ·  14 QUAY LANE\nSECOND RUN PRINT CO.\nEFFECTIVE IMMEDIATELY", 28, Color(0.15, 0.15, 0.17),
		Vector3(0, 0.004, 0.07), flat, 0.00045, Gfx.bold())
	for i in 4:
		_bx(notice, Vector3(0.15 - (i % 2) * 0.04, 0.004, 0.006), Vector3(-0.01, 0.0005, 0.11 + i * 0.012), _mat(Color(0.6, 0.6, 0.62), 0.8))
	# skylight shards
	var shard_m := _mat(Color(0.7, 0.85, 1.0, 0.5), 0.05, 0.2)
	shard_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shard_m.emission_enabled = true
	shard_m.emission = Color(0.5, 0.7, 1.0)
	shard_m.emission_energy_multiplier = 0.6
	for i in 34:
		var sz := Vector3(_rng.randf_range(0.04, 0.16), 0.006, _rng.randf_range(0.04, 0.14))
		var s := _bx(shop, sz, Vector3.ZERO, shard_m)
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shards.append({"node": s, "p0": SKY_POS + Vector3(_rng.randf_range(-0.6, 0.6), 0, _rng.randf_range(-0.45, 0.45)),
			"v": Vector3(_rng.randf_range(-1.6, 1.6), _rng.randf_range(-1.0, 1.2), _rng.randf_range(-1.6, 1.6)),
			"spin": Vector3(_rng.randf_range(-12, 12), _rng.randf_range(-12, 12), _rng.randf_range(-12, 12))})
	# the device: on the table (also carried by the courier), and on A's mitten
	_p["dev_table"] = _device(shop)
	_p["dev_wrist"] = Node3D.new()


func _poster(parent: Node3D, pos: Vector3, size: Vector2, col: Color, kind: int) -> void:
	var n := Node3D.new()
	n.position = pos
	if absf(pos.x) > 3.0:
		n.rotation.y = -PI / 2 * signf(pos.x)
	parent.add_child(n)
	_bx(n, Vector3(size.x + 0.04, size.y + 0.04, 0.02), Vector3.ZERO, _mat(Color(0.05, 0.05, 0.06), 0.4))
	_bx(n, Vector3(size.x, size.y, 0.01), Vector3(0, 0, 0.012), _mat(PAPER.darkened(0.05), 0.9))
	match kind:
		0:
			_cy(n, size.x * 0.32, 0.01, Vector3(0, 0.07, 0.02), _mat(col, 0.7), Vector3(PI / 2, 0, 0))
			_label(n, "SECOND\nRUN", 64, INK, Vector3(0, -0.2, 0.021), Vector3.ZERO, 0.0012)
		1:
			for i in 4:
				_bx(n, Vector3(size.x * 0.8, 0.05, 0.005), Vector3(0, 0.22 - i * 0.1, 0.02), _mat(col.lightened(i * 0.12), 0.7))
			_label(n, "PRINT\nAGAIN", 56, INK, Vector3(0, -0.22, 0.021), Vector3.ZERO, 0.0011)
		_:
			_sp(n, size.x * 0.25, Vector3(0, 0.05, 0.02), _mat(AMBER, 0.7), Vector3(1, 1, 0.1))
			_label(n, "EST. 2019", 40, INK, Vector3(0, -0.17, 0.021), Vector3.ZERO, 0.0011, Gfx.bold())


## The wrist device: a chunky band with a glowing cyan ring and face.
func _device(parent: Node3D) -> Node3D:
	var d := Node3D.new()
	parent.add_child(d)
	_tor(d, 0.075, 0.105, Vector3.ZERO, _mat(Color(0.08, 0.085, 0.1), 0.25, 0.6))
	_tor(d, 0.1, 0.11, Vector3(0, 0.0, 0), _glow(CYAN, 6.0))
	_cy(d, 0.045, 0.03, Vector3(0, 0, -0.1), _mat(Color(0.06, 0.06, 0.07), 0.2, 0.5), Vector3(PI / 2, 0, 0))
	_cy(d, 0.034, 0.032, Vector3(0, 0, -0.1), _glow(CYAN, 4.0), Vector3(PI / 2, 0, 0))
	d.set_meta("light", _omni(d, Vector3(0, 0.05, -0.12), CYAN, 1.2, 1.2))
	return d


# ---------------------------------------------------------------- the cast

func _build_cast() -> void:
	var shop: Node3D = _sets["shop"]
	crew_a = _actor(shop, COL_A, false, 0.0)
	crew_b = _actor(shop, COL_B, false, 1.7)
	courier = _actor(shop, Color(0.2, 0.2, 0.24), false, 3.1)
	ghost_a = _actor(shop, COL_A, true, 0.6)
	ghost_a2 = _actor(shop, COL_A, true, 2.2)
	ghost_b = _actor(shop, COL_B, true, 4.0)
	# a second courier figure lives in the city for the rooftop chase
	var roof_runner := _actor(_sets["city"], Color(0.2, 0.2, 0.24), false, 3.1)
	_p["runner"] = roof_runner
	_courier_gear(courier)
	_courier_gear(roof_runner)
	_omni(roof_runner["root"], Vector3(1.2, 1.6, 2.0), Color(0.6, 0.75, 1.0), 2.5, 6.0)
	for c in [ghost_a, ghost_a2, ghost_b]:
		_omni(c["root"], Vector3(0, 0.8, -0.4), CYAN, 1.2, 2.5)
	# the device on A's left mitten
	var hands: Array = crew_a.get("hands", [])
	if hands.size() > 0:
		var dw := _device(hands[0])
		dw.scale = Vector3.ONE * 1.05
		dw.rotation = Vector3(0, 0, PI / 2)
		_p["dev_wrist"] = dw
	else:
		_p["dev_wrist"] = _device(crew_a["root"])
	_p["mask_a"] = _mask(crew_a, COL_A)
	_p["mask_b"] = _mask(crew_b, COL_B)


func _actor(parent: Node3D, col: Color, ghost: bool, seed: float) -> Dictionary:
	var c: Dictionary = Cute.thief(col, ghost)
	c["seed"] = seed
	parent.add_child(c["root"])
	if ghost:
		for m in c["root"].find_children("*", "GeometryInstance3D", true, false):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return c


## Courier: a dark hood with goggles and a red tail light on the satchel.
func _courier_gear(c: Dictionary) -> void:
	var piv: Node3D = c.get("pivot", c["root"])
	var red := _glow(Color(1.0, 0.18, 0.2), 6.0)
	var strap := _mat(Color(0.05, 0.05, 0.06), 0.5)
	_bx(piv, Vector3(0.12, 0.9, 0.06), Vector3(0, 0.6, 0), strap, Vector3(0, 0, 0.75))
	var bag := _bx(piv, Vector3(0.3, 0.26, 0.16), Vector3(0.3, 0.42, 0.3), _mat(Color(0.12, 0.12, 0.13), 0.6))
	_sp(bag, 0.03, Vector3(0, 0.05, 0.09), red)


## The heist mask: a sleek band pulled down over the beanie to the eyes, trimmed in the
## player's colour, cyan pinstripe. Starts parked above the head.
func _mask(c: Dictionary, col: Color) -> Node3D:
	var piv: Node3D = c.get("pivot", c["root"])
	var m := Node3D.new()
	piv.add_child(m)
	var band := CylinderMesh.new()
	band.top_radius = 0.43
	band.bottom_radius = 0.435
	band.height = 0.2
	band.radial_segments = 40
	_mi(m, band, _mat(Color(0.05, 0.05, 0.065), 0.18, 0.3))
	_tor(m, 0.425, 0.45, Vector3(0, 0.1, 0), _mat(col, 0.45))
	_tor(m, 0.425, 0.45, Vector3(0, -0.1, 0), _mat(col, 0.45))
	_tor(m, 0.433, 0.442, Vector3(0, -0.06, 0), _glow(CYAN, 4.0))
	m.visible = false
	return m


## Poses a crew member: idle/walk from the game's own animation, then optional overrides.
func _pose(c: Dictionary, pos: Vector3, yaw: float, tt: float, walking := false, phase := 0.0, alert := false) -> void:
	var root: Node3D = c["root"]
	root.visible = true
	root.position = pos
	root.rotation = Vector3(0, yaw, 0)
	c["phase"] = phase
	Cute.animate_thief(c, 0.0, tt, walking, alert, false)


func _hand(c: Dictionary, i: int, p: Vector3) -> void:
	var hands: Array = c.get("hands", [])
	if i < hands.size():
		hands[i].position = p


func _hand_pos(c: Dictionary, i: int) -> Vector3:
	var hands: Array = c.get("hands", [])
	return hands[i].global_position if i < hands.size() else c["root"].global_position + Vector3(0, 0.5, 0)


func _lean(c: Dictionary, fwd: float, side := 0.0) -> void:
	var piv: Node3D = c.get("pivot", null)
	if piv:
		piv.rotation.x = -fwd
		piv.rotation.z += side


static func _face(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


static func _sm(a: float, b: float, x: float) -> float:
	return smoothstep(a, b, x)


# ---------------------------------------------------------------- actions (one per shot type)

func _a_city(at: float, _k: float) -> void:
	var blink: Node3D = _p["blink"]
	blink.visible = fmod(t, 1.2) < 0.3
	_p["runner"]["root"].visible = false
	_p["drone"].visible = false
	_p["cop_r"].light_energy = 0.0
	_p["cop_b"].light_energy = 0.0
	_fx["rain"] = _fx.get("rain", 0.9)


func _a_roof(at: float, _k: float) -> void:
	_a_city(at, _k)
	# the courier sprints left along the roofs and leaps the gap
	var x := lerpf(99.0, 63.0, at / 6.5)
	var y := 20.0
	if x < 80.0:
		y = 20.6
	if x < 81.5 and x > 77.0:
		var u := (81.5 - x) / 4.5
		y = lerpf(20.0, 20.6, u) + sin(u * PI) * 1.3
	var r: Dictionary = _p["runner"]
	_pose(r, Vector3(x, y, 27.0), PI / 2, t, true, at * 15.0)
	_lean(r, 0.22)
	# the drone hunts just behind with its searchlight
	var drone: Node3D = _p["drone"]
	drone.visible = true
	drone.position = Vector3(x + 3.5 - sin(at * 0.9) * 0.8, y + 5.2 + sin(at * 2.3) * 0.2, 27.5 + sin(at * 0.7))
	var aim := Vector3(x, y, 27) - drone.position
	(_p["drone_light"] as SpotLight3D).basis = Basis(Quaternion(Vector3.FORWARD, aim.normalized()))
	(_p["drone_beam"] as Node3D).basis = Basis(Quaternion(Vector3.UP, aim.normalized()))
	drone.rotation.z = 0.15
	# chase camera: alongside and a little behind, Aurum's tower on the horizon
	var lag := Vector3(x + 2.8, y + 1.2, 31.2)
	_cam.global_transform = Transform3D(Basis(), lag).looking_at(Vector3(x - 1.8, y + 0.55, 27.0), Vector3.UP)
	var ph := fmod(t * 2.2, 1.0)
	_p["cop_r"].light_energy = 14.0 if ph < 0.25 else 0.0
	_p["cop_b"].light_energy = 14.0 if ph > 0.5 and ph < 0.75 else 0.0


func _a_street(at: float, k: float) -> void:
	_a_city(at, k)


## Late night at the shop: A at the bench, B feeding the press.
func _base_shop(at: float) -> void:
	for r in _p["rollers"]:
		r.rotation.x = at * 3.0
	_p["wheel"].rotation.x = at * 1.2
	_p["feet"].visible = false
	_p["skylight"].visible = true
	for s in _shards:
		s["node"].visible = false
	_p["sky_light"].light_energy = 3.0
	_tv(0.0, 0.0)
	_p["plans"].visible = _shot >= 0 and String(SHOTS[_shot]["id"]) in ["plans", "masks", "crew"]
	_cup(CUP_REST, Vector3.ZERO)
	for b in _cup_bits:
		b.visible = false
	_p["puddle"].visible = false


func _a_work(at: float, _k: float) -> void:
	_base_shop(at)
	_pose(crew_a, A_WORK, 0.0, t)
	_hand(crew_a, 0, Vector3(-0.36, 0.56 + sin(at * 3.0) * 0.02, -0.4))
	_hand(crew_a, 1, Vector3(0.36, 0.58, -0.42 + sin(at * 2.0) * 0.04))
	_lean(crew_a, 0.12)
	_pose(crew_b, B_PRESS, 0.0, t + 3.0)
	var feed := fmod(at, 2.4) / 2.4
	_hand(crew_b, 0, Vector3(-0.4, 0.62, -0.45 + sin(feed * TAU) * 0.08))
	_hand(crew_b, 1, Vector3(0.4, 0.62, -0.45 - sin(feed * TAU) * 0.08))
	_lean(crew_b, 0.1)


## The notice slides in under the door (also the close-up, via t0).
func _a_door(at: float, _k: float) -> void:
	_base_shop(at)
	_pose(crew_a, A_WORK, 0.0, t)
	_pose(crew_b, B_PRESS, 0.0, t)
	_p["feet"].visible = at > 0.4 and at < 2.6
	var n: Node3D = _p["notice"]
	n.visible = at > 1.2
	var u := _sm(1.2, 2.0, at)
	n.position = Vector3(1.75, 0.003, lerpf(2.5, 1.66, u))
	n.rotation = Vector3(0, PI + lerpf(0.4, 0.12, u), 0)
	# the friends turn to the sound
	if at > 1.6:
		var turn := _sm(1.6, 2.4, at)
		crew_a["root"].rotation.y = lerpf(0.0, _face(A_WORK, Vector3(1.75, 0, 2.0)), turn)
		crew_b["root"].rotation.y = lerpf(0.0, _face(B_PRESS, Vector3(1.75, 0, 2.0)), turn)


## The courier crashes through the skylight and lands in a crouch.
func _a_crash(at: float, _k: float) -> void:
	_base_shop(at)
	var hit := 0.9
	var broke := at >= hit
	_p["skylight"].visible = not broke
	for s in _shards:
		var n: MeshInstance3D = s["node"]
		n.visible = broke
		if broke:
			var tt := at - hit
			var p: Vector3 = s["p0"] + s["v"] * tt + Vector3(0, -4.9, 0) * tt * tt
			if p.y < 0.01:
				p.y = 0.01
				n.rotation = Vector3(0, s["spin"].y * 0.1, 0)
			else:
				n.rotation = s["spin"] * tt
			n.position = p
	var land := 1.25
	var cy := 0.0
	if at < land:
		cy = lerpf(4.2, 0.0, pow(clampf((at - 0.5) / (land - 0.5), 0.0, 1.0), 2.0))
	_pose(courier, Vector3(0.1, cy, 0.25), PI * 0.85, t, false, 0.0, true)
	var piv: Node3D = courier.get("pivot", courier["root"])
	var crouch := _sm(land, land + 0.15, at) * (1.0 - _sm(land + 0.8, land + 1.6, at))
	if at < land:
		piv.scale = Vector3(0.9, 1.15, 0.9)
	else:
		piv.scale = Vector3(1.0 + crouch * 0.18, 1.0 - crouch * 0.3, 1.0 + crouch * 0.18)
	_hand(courier, 0, Vector3(-0.5, 0.2 + 0.3 * (1.0 - crouch), -0.25))
	_hand(courier, 1, Vector3(0.5, 0.35 + 0.4 * (1.0 - crouch), -0.1))
	var d: Node3D = _p["dev_table"]
	d.visible = true
	d.global_position = _hand_pos(courier, 1) + Vector3(0, 0.02, 0)
	d.rotation = Vector3(0.6, 0, 0.3)
	# the friends jump back
	var scare := _sm(hit, hit + 0.2, at)
	_pose(crew_a, A_WORK + Vector3(0.2, 0, 0.1) * scare, lerpf(0.0, 2.6, scare), t, false, 0.0, at > hit)
	_pose(crew_b, B_PRESS + Vector3(-0.15, 0, 0.0) * scare, lerpf(0.0, -2.4, scare), t, false, 0.0, at > hit)
	crew_a["root"].position.y = sin(clampf((at - hit) / 0.35, 0.0, 1.0) * PI) * 0.18
	crew_b["root"].position.y = sin(clampf((at - hit - 0.05) / 0.35, 0.0, 1.0) * PI) * 0.15


## The courier sets the glowing device on the bench, glances at the friends, and leaps out.
func _a_drop(at: float, _k: float) -> void:
	_base_shop(at)
	_p["skylight"].visible = false
	for s in _shards:
		var n: MeshInstance3D = s["node"]
		n.visible = true
		var p: Vector3 = s["p0"] + s["v"] * 2.0
		n.position = Vector3(p.x * 0.6, 0.01, p.z * 0.6 + 0.1)
		n.rotation = Vector3(0, s["spin"].y * 0.1, 0)
	var walk := _sm(0.0, 1.0, at)
	var cpos := Vector3(0.1, 0, 0.25).lerp(Vector3(0.75, 0, -0.55), walk)
	var yaw := _face(Vector3(0.1, 0, 0.25), Vector3(0.75, 0, -0.55))
	if at > 1.7:
		yaw = lerp_angle(yaw, _face(cpos, Vector3(-1.0, 0, 0.6)), _sm(1.7, 2.1, at))
	var leap := _sm(2.55, 3.1, at)
	var lpos := cpos.lerp(Vector3(0.05, 0, 0.15), _sm(2.2, 2.6, at))
	lpos.y = leap * 3.6
	_pose(courier, lpos, yaw, t, at < 1.0, at * 13.0)
	var piv: Node3D = courier.get("pivot", courier["root"])
	if at > 2.25 and at < 2.6:
		piv.scale = Vector3(1.15, 0.75, 1.15)
	elif at >= 2.6:
		piv.scale = Vector3(0.85, 1.25, 0.85)
	var d: Node3D = _p["dev_table"]
	d.visible = true
	var put := _sm(1.0, 1.45, at)
	if put <= 0.0:
		_hand(courier, 1, Vector3(0.45, 0.55, -0.2))
		d.global_position = _hand_pos(courier, 1)
	else:
		_hand(courier, 1, Vector3(0.4, lerpf(0.55, 0.62, put), -0.45 + put * 0.1))
		var rest := Vector3(1.05, BENCH_Y + 0.02, -1.3)
		d.global_position = _hand_pos(courier, 1).lerp(rest, put)
	d.rotation = Vector3(lerpf(0.6, PI / 2, put), 0, 0)
	if at > 2.6:
		_hand(courier, 0, Vector3(-0.4, 1.1, 0))
		_hand(courier, 1, Vector3(0.4, 1.1, 0))
	(d.get_meta("light") as OmniLight3D).light_energy = 1.2 + 0.6 * sin(t * 6.0)
	# the friends watch, wide-eyed, from where they jumped back
	var ap := A_WORK + Vector3(0.2, 0, 0.1)
	var bp := B_PRESS + Vector3(-0.15, 0, 0.0)
	_pose(crew_a, ap, _face(ap, courier["root"].position), t, false, 0.0, true)
	_pose(crew_b, bp, _face(bp, courier["root"].position), t + 1.0, false, 0.0, true)


func _cup(pos: Vector3, rot: Vector3) -> void:
	var cup: Node3D = _p["cup"]
	cup.visible = true
	cup.position = pos
	cup.rotation = rot


## The knock-over, as a function of kt (0..KNOCK_END), for whoever swings (`who`).
## catcher: another crew member who lunges in and catches the cup.
func _knock(kt: float, who: Dictionary, catcher: Dictionary = {}) -> void:
	var walk := _sm(0.0, 1.2, kt)
	var pos := A_START.lerp(A_WORK, walk)
	var walking := kt > 0.05 and kt < 1.15
	_pose(who, pos, _face(pos, A_WORK + Vector3(0, 0, -1)) if walking else 0.0, t, walking, kt * 13.0)
	# the big gesture: turn toward the press, arm flung out to the right and back
	var sw := _sm(1.3, 1.75, kt) * (1.0 - _sm(2.4, 2.9, kt))
	who["root"].rotation.y = 0.55 * sw
	_hand(who, 1, Vector3(0.45 + 0.25 * sw, 0.47 + 0.35 * sw, -0.4 * sw + 0.15 * _sm(1.6, 1.9, kt)))
	_hand(who, 0, Vector3(-0.42, 0.55 + 0.25 * sw, -0.25 * sw))
	if kt > 2.0 and catcher.is_empty():
		who["root"].rotation.y = lerpf(0.55 * sw, 0.0, _sm(2.0, 2.4, kt))
		_hand(who, 0, Vector3(-0.35, 0.85, -0.3))
		_hand(who, 1, Vector3(0.35, 0.85, -0.3))
	# the cup: nudged at 1.85, tips over the front edge, falls, shatters at 2.33
	var tip := _sm(1.8, 1.98, kt)
	var fall := maxf(0.0, kt - 1.98)
	var land_t := sqrt(2.0 * BENCH_Y / 9.8)
	var bits_on := false
	if not catcher.is_empty() and kt > 1.98:
		# caught mid-air by the catcher's right mitten
		var g := _sm(1.98, 2.15, kt)
		var free := CUP_REST + Vector3(0.05, 0, 0.12) + Vector3(0.1 * fall, -4.9 * fall * fall, 0.3 * fall)
		var hand := _hand_pos(catcher, 0) + Vector3(0, 0.07, 0)
		_cup(free.lerp(hand, g), Vector3(lerpf(1.4, 0.2, g), 0, 0))
	elif fall <= 0.0:
		_cup(CUP_REST + Vector3(0.0, 0, 0.12 * tip), Vector3(tip * 0.9, 0, -tip * 0.3))
	elif fall < land_t:
		_cup(CUP_REST + Vector3(0.1 * fall, -4.9 * fall * fall, 0.12 + 0.3 * fall), Vector3(0.9 + fall * 9.0, 0, -0.3 - fall * 3.0))
	else:
		_p["cup"].visible = false
		bits_on = true
	var floor_p := CUP_REST + Vector3(0.1 * land_t, -BENCH_Y + 0.006, 0.12 + 0.3 * land_t)
	var since := maxf(0.0, fall - land_t)
	for i in _cup_bits.size():
		var b: MeshInstance3D = _cup_bits[i]
		b.visible = bits_on
		var a := TAU * i / _cup_bits.size() + 0.4
		var r := 0.32 * (1.0 - exp(-since * 7.0)) * (0.6 + 0.15 * (i % 3))
		b.position = floor_p + Vector3(cos(a) * r, 0.01 + maxf(0.0, sin(since * 9.0)) * 0.08 * exp(-since * 6.0), sin(a) * r)
		b.rotation = Vector3(0.3 * i, a + since * 4.0, 0.2)
	var pud: MeshInstance3D = _p["puddle"]
	pud.visible = bits_on
	var pr := 0.26 * (1.0 - exp(-since * 5.0)) + 0.01
	pud.position = floor_p + Vector3(0, -0.004, 0)
	pud.scale = Vector3(pr, 1, pr * 0.8)


## Close-up: the device clamps onto A's mitten.
func _a_wrist(at: float, _k: float) -> void:
	_base_shop(at)
	var pa := Vector3(1.3, 0, -0.35)
	_pose(crew_a, pa, PI + 0.25, t)
	_pose(crew_b, Vector3(0.3, 0, -0.6), _face(Vector3(0.3, 0, -0.6), pa), t)
	var lift := _sm(0.1, 0.9, at)
	_hand(crew_a, 0, Vector3(-0.42 + 0.14 * lift, lerpf(0.47, 0.58, lift), -0.48 * lift))
	_hand(crew_a, 1, Vector3(0.42 - 0.16 * lift, lerpf(0.47, 0.52, lift), -0.46 * lift))
	_lean(crew_a, -0.05 * lift)
	var dt: Node3D = _p["dev_table"]
	var dw: Node3D = _p["dev_wrist"]
	var on := at > 1.25
	dt.visible = not on
	dw.visible = on
	if not on:
		var slide := _sm(0.85, 1.25, at)
		dt.global_position = _hand_pos(crew_a, 1).lerp(_hand_pos(crew_a, 0), slide) + Vector3(0, 0.07, 0)
		dt.rotation = Vector3(0.3, 0, PI / 2)
	var pulse := exp(-maxf(0.0, at - 1.25) * 3.0)
	dw.scale = Vector3.ONE * (1.05 + 0.25 * pulse)
	(dw.get_meta("light") as OmniLight3D).light_energy = 1.2 + 5.0 * pulse if on else 0.0
	if on:
		_fx["flash_col"] = Color(0.6, 0.95, 1.0)


func _a_knock(at: float, _k: float) -> void:
	_base_shop(at)
	_pose(crew_b, B_PRESS + Vector3(0.3, 0, 0.3), 0.6, t)
	_p["dev_wrist"].visible = true
	_knock(at - 0.6, crew_a)


## The rewind: the knock plays backwards, fast and glitchy.
func _a_rewind(at: float, k: float) -> void:
	_base_shop(at)
	_pose(crew_b, B_PRESS + Vector3(0.3, 0, 0.3), 0.6, t)
	_p["dev_wrist"].visible = true
	var e := 1.0 - pow(1.0 - k, 1.6)
	_knock(lerpf(KNOCK_END, -0.2, e), crew_a)
	(_p["dev_wrist"].get_meta("light") as OmniLight3D).light_energy = 4.0 + 2.0 * sin(t * 30.0)
	_fx["chroma"] = 1.0 + 0.6 * sin(t * 17.0)


## After the rewind: A's echo repeats the knock; A (live) lunges and catches the cup.
func _a_echo(at: float, _k: float) -> void:
	_base_shop(at)
	_pose(crew_b, B_PRESS + Vector3(0.3, 0, 0.3), 0.6, t)
	var kt := at + 0.2
	ghost_a["root"].visible = at > 0.08 or fmod(at, 0.06) < 0.03
	_knock(kt, ghost_a, crew_a)
	ghost_a["root"].position.y = 0.0
	# A watches from the start mark, then lunges right to catch
	var lunge := _sm(1.7, 2.02, kt)
	var ap := Vector3(2.75, 0, -0.3)
	var catch_p := Vector3(2.3, 0, -0.55)
	var pos := ap.lerp(catch_p, lunge)
	var look := _face(pos, ghost_a["root"].position)
	_pose(crew_a, pos, look, t, lunge > 0.0 and lunge < 1.0, kt * 13.0, kt > 1.5 and kt < 2.6)
	var hold := _sm(2.3, 2.8, kt)
	_hand(crew_a, 0, Vector3(-0.45 + 0.05 * lunge + 0.1 * hold, 0.47 - 0.12 * lunge + 0.3 * hold, -0.3 * lunge))
	_lean(crew_a, 0.3 * lunge * (1.0 - _sm(2.4, 3.0, kt)))
	_p["dev_wrist"].visible = true
	(_p["dev_wrist"].get_meta("light") as OmniLight3D).light_energy = 1.5


## Aurum's CEO on TV (tv_t drives the picture; the shop is quiet).
func _tv(on: float, tv_t: float) -> void:
	var m: StandardMaterial3D = _p["tv_mat"]
	m.albedo_color = Color(1, 1, 1).lerp(Color.BLACK, 1.0 - on) * 1.0
	_p["tv_light"].light_energy = 1.2 * on
	_tv_art.on = on
	_tv_art.tt = tv_t
	_tv_art.queue_redraw()


func _a_tv(at: float, _k: float) -> void:
	_base_shop(at)
	_p["cup"].visible = false
	var on := _sm(0.6, 0.9, at)
	_tv(on, at)
	var pa := Vector3(0.85, 0, -0.35)
	var pb := Vector3(1.75, 0, -0.3)
	_pose(crew_a, pa, _face(pa, TV_POS), t)
	_pose(crew_b, pb, _face(pb, TV_POS), t + 2.0)
	_p["dev_wrist"].visible = true


## The friends look at the device on A's mitten, then at each other.
func _a_react(at: float, _k: float) -> void:
	_base_shop(at)
	_tv(1.0, at + 11.0)
	_p["cup"].visible = false
	var pa := Vector3(0.8, 0, -0.3)
	var pb := Vector3(1.8, 0, -0.3)
	var raise := _sm(0.4, 1.2, at)
	var turn := _sm(2.3, 2.8, at)
	_pose(crew_a, pa, lerpf(0.0, -0.45, raise) - 0.4 * turn, t)
	_pose(crew_b, pb, lerpf(0.0, 0.55, _sm(1.2, 1.8, at)) + 0.3 * turn, t + 2.0, false, 0.0, at > 1.3 and at < 2.4)
	_hand(crew_a, 0, Vector3(-0.42 + 0.06 * raise, 0.47 + 0.22 * raise, -0.38 * raise))
	_p["dev_wrist"].visible = true
	(_p["dev_wrist"].get_meta("light") as OmniLight3D).light_energy = 0.8 + 0.8 * raise


func _a_plans(at: float, _k: float) -> void:
	_base_shop(at)
	_p["cup"].visible = false
	_tv(1.0, at + 15.0)
	# B pins the last photo; A studies the board
	var pb := Vector3(-2.35, 0, -0.85)
	_pose(crew_b, pb, -PI / 2 + PI, t)
	crew_b["root"].rotation.y = PI / 2
	_hand(crew_b, 0, Vector3(-0.35, 0.95 - 0.1 * _sm(1.5, 2.2, at), -0.4))
	_pose(crew_a, Vector3(-1.8, 0, 0.55), PI / 2 + 0.25, t + 1.0)
	_p["dev_wrist"].visible = true


func _a_masks(at: float, _k: float) -> void:
	_base_shop(at)
	_p["cup"].visible = false
	_tv(1.0, at + 19.0)
	_masks(at)


func _masks(at: float) -> void:
	var pa := Vector3(-0.42, 0, 0.55)
	var pb := Vector3(0.42, 0, 0.55)
	_pose(crew_a, pa, 0.0, t)
	_pose(crew_b, pb, 0.0, t + 2.0)
	for i in 2:
		var c: Dictionary = crew_a if i == 0 else crew_b
		var m: Node3D = _p["mask_a" if i == 0 else "mask_b"]
		var u := _sm(0.5 + i * 0.4, 1.5 + i * 0.4, at)
		m.visible = true
		m.position = Vector3(0, lerpf(1.45, 0.745, u), 0)
		m.rotation.x = lerpf(-0.25, 0.0, u)
		var hy := lerpf(1.3, 0.85, u) if u < 1.0 else lerpf(0.85, 0.47, _sm(1.6 + i * 0.4, 2.2 + i * 0.4, at))
		_hand(c, 0, Vector3(-0.42, hy, -0.05))
		_hand(c, 1, Vector3(0.42, hy, -0.05))
	_p["dev_wrist"].visible = true


## The crew grows: two echoes flicker in beside the masked friends under the skylight.
func _a_crew(at: float, _k: float) -> void:
	_base_shop(at)
	_p["cup"].visible = false
	_tv(1.0, at + 24.0)
	_masks(9.0)
	_p["sky_light"].light_energy = 4.5
	var ghosts := [[ghost_a2, Vector3(-1.2, 0, 0.95), 1.2], [ghost_b, Vector3(1.2, 0, 0.95), 2.0]]
	for g in ghosts:
		var c: Dictionary = g[0]
		var st: float = g[2]
		var vis := at > st + 0.25 or (at > st and fmod(at, 0.08) < 0.04)
		_pose(c, g[1], _face(g[1], Vector3(0, 0, -2.0)), t + st)
		c["root"].visible = vis
		var grow := _sm(st, st + 0.4, at)
		c["root"].scale = Vector3(1.0, 0.3 + 0.7 * grow, 1.0)
	(_p["dev_wrist"].get_meta("light") as OmniLight3D).light_energy = 2.0


func _a_title(_at: float, _k: float) -> void:
	pass


# ---------------------------------------------------------------- skip + audio

func _input(event: InputEvent) -> void:
	if done:
		return
	if (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton) and event.is_pressed():
		_hint = 3.0
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()


func _skip_held() -> bool:
	if Input.is_physical_key_pressed(KEY_ESCAPE):
		return true
	for d in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(d, JOY_BUTTON_B) or Input.is_joy_button_pressed(d, JOY_BUTTON_START):
			return true
	return false


func _update_skip(delta: float) -> void:
	_hint = maxf(0.0, _hint - delta)
	if done:
		return
	if _skip_held():
		_hold += delta
		_hint = maxf(_hint, 1.0)
		if _hold >= SKIP_HOLD:
			skip()
	else:
		_hold = maxf(0.0, _hold - delta * 3.0)


func _update_audio(delta: float) -> void:
	if sfx == null or done:
		return
	if not sfx.intro_ready():
		return
	var want := {"music": "intro_music", "rain": "rain", "amb": _amb_name}
	for n in _audio:
		var p: AudioStreamPlayer = _audio[n]
		var target: float = _mix_target[n] if not sfx.muted else -80.0
		if want[n] == "" and n == "amb":
			target = -80.0
		var s := sfx.stream(want[n]) if want[n] != "" else null
		if s != null and p.stream != s:
			p.stream = s
			if n == "amb":
				p.volume_db = -40.0
		var lin := lerpf(db_to_linear(p.volume_db), db_to_linear(target), 1.0 - exp(-delta * 3.0))
		p.volume_db = maxf(linear_to_db(maxf(lin, 0.00001)), -80.0)
		if p.stream != null and target > -79.0 and not p.playing:
			p.play()
		elif p.playing and target <= -79.0 and p.volume_db < -60.0:
			p.stop()


# ---------------------------------------------------------------- 2D: letterbox, captions, freeze frame, skip

func _draw_ui() -> void:
	var ci := _ui
	var sh: Dictionary = SHOTS[_shot] if _shot >= 0 else SHOTS[0]
	if String(sh["id"]) == "title":
		_draw_title(ci, _lt)
	if _freeze_k >= 0.0:
		_draw_freeze(ci, _freeze_k)
	for c in _caps:
		if t >= c["start"] and t < c["end"]:
			_draw_caption(ci, c, t - c["start"], c["end"] - t)
	ci.draw_rect(Rect2(0, 0, W, BAR), Color.BLACK)
	ci.draw_rect(Rect2(0, H - BAR, W, BAR), Color.BLACK)
	_draw_skip(ci)


func _draw_caption(ci: CanvasItem, c: Dictionary, age: float, left: float) -> void:
	var text: String = c["text"]
	var alpha := clampf(minf(age / 0.25, left / 0.4), 0.0, 1.0)
	match String(c["style"]):
		"lower":
			# lower-third: dark slab, amber rule, typed on
			var lines := text.split("\n")
			var size := 26
			var f := Gfx.heading()
			var shown := int(age * 34.0)
			var y := H - BAR - 34.0 - (lines.size() - 1) * 34.0
			var x := 74.0
			var w := 0.0
			for ln in lines:
				w = maxf(w, Gfx.text_w(f, ln, size))
			var r := Rect2(x - 22, y - 30, w + 52, lines.size() * 34.0 + 18)
			Gfx.rrect(ci, r, Color(0.02, 0.022, 0.03, 0.78 * alpha), 3)
			ci.draw_rect(Rect2(r.position, Vector2(3, r.size.y)), Color(AMBER, alpha))
			var used := 0
			for i in lines.size():
				var ln: String = lines[i]
				var n := clampi(shown - used, 0, ln.length())
				used += ln.length() + 4
				ci.draw_string(f, Vector2(x, y + i * 34.0), ln.left(n), HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(Gfx.TEXT, alpha))
				if n > 0 and n < ln.length():
					var cx := x + Gfx.text_w(f, ln.left(n), size) + 3
					ci.draw_rect(Rect2(cx, y - 19, 10, 22), Color(AMBER, alpha))
		"panel":
			# comic caption boxes: amber, ink border, hard shadow; each sentence pops in on its beat
			var parts := text.replace(". ", ".|").split("|")
			var f := Gfx.heading()
			var size := 24
			var x := 70.0
			var y := BAR + 34.0
			for i in parts.size():
				var pa: float = age - i * 0.55
				if pa < 0.0:
					break
				var pop := 1.0 + 0.25 * exp(-pa * 14.0) * cos(pa * 30.0)
				var s: String = parts[i].to_upper()
				var w := Gfx.text_w(f, s, size) + 28
				var r := Rect2(Vector2(-w / 2.0, -20), Vector2(w, 40))
				var center := Vector2(x + w / 2.0, y + 20)
				ci.draw_set_transform(center, -0.035 + i * 0.02, Vector2.ONE * pop)
				ci.draw_rect(Rect2(r.position + Vector2(5, 5), r.size), Color(0, 0, 0, 0.85 * alpha))
				ci.draw_rect(r, Color(AMBER, alpha))
				ci.draw_rect(r, Color(INK, alpha), false, 2.5)
				ci.draw_string(f, Vector2(-w / 2.0 + 14, 9), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(INK, alpha))
				ci.draw_set_transform(Vector2.ZERO)
				x += w + 14
				y += 10
		"echo":
			# cyan line with trailing echoes that settle onto it
			var f := Gfx.heading()
			var size := 30
			var n := int(age * 26.0)
			var s := text.left(n)
			var w := Gfx.text_w(f, text, size)
			var p := Vector2(W / 2.0 - w / 2.0, H - BAR - 44)
			for k in range(3, 0, -1):
				var off := float(k) * 9.0 * (0.4 + 0.6 * exp(-age * 1.5))
				ci.draw_string(f, p - Vector2(off, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(CYAN, alpha * 0.18 / k))
			ci.draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(0, 0, 0, 0.6 * alpha))
			ci.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(CYAN.lerp(Color.WHITE, 0.35), alpha))
		"tag":
			var f := Gfx.bold()
			var p := Vector2(56, BAR + 38)
			ci.draw_circle(p + Vector2(0, -4), 3.5, Color(AMBER, alpha))
			ci.draw_string(f, p + Vector2(12, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT, alpha * 0.9))
			ci.draw_rect(Rect2(p + Vector2(12, 8), Vector2(Gfx.text_w(f, text, 12) * clampf(age / 0.6, 0, 1), 1)), Color(AMBER, alpha * 0.6))
		"sfx":
			var f := Gfx.heading()
			var pos: Vector2 = c["pos"]
			var punch := 1.0 + 0.6 * exp(-age * 10.0)
			ci.draw_set_transform(pos, -0.18, Vector2.ONE * punch)
			var w := Gfx.text_w(f, text, 84)
			ci.draw_string_outline(f, Vector2(-w / 2.0 + 6, 34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 84, 16, Color(0, 0, 0, 0.8 * alpha))
			ci.draw_string_outline(f, Vector2(-w / 2.0, 28), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 84, 10, Color(AMBER, alpha))
			ci.draw_string(f, Vector2(-w / 2.0, 28), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 84, Color(PAPER, alpha))
			ci.draw_set_transform(Vector2.ZERO)


## Freeze-frame: the shot becomes a comic panel (paper border, ink line, a small tag).
func _draw_freeze(ci: CanvasItem, age: float) -> void:
	var slam := exp(-age * 18.0)
	var m := 16.0 + 10.0 * slam
	var r := Rect2(m, BAR + m, W - m * 2.0, H - BAR * 2.0 - m * 2.0)
	var col := Color(PAPER, 0.96)
	ci.draw_rect(Rect2(0, BAR, W, r.position.y - BAR), col)
	ci.draw_rect(Rect2(0, r.end.y, W, H - BAR - r.end.y), col)
	ci.draw_rect(Rect2(0, r.position.y, r.position.x, r.size.y), col)
	ci.draw_rect(Rect2(r.end.x, r.position.y, W - r.end.x, r.size.y), col)
	ci.draw_rect(r, INK, false, 3.0)
	if String(SHOTS[_shot]["id"]) == "tv_wrist":
		# ring the CEO's wrist on the TV
		var wp := _tv_point(_tv_art.dev_px / Vector2(768, 432))
		if not _cam.is_position_behind(wp):
			var sp := _cam.unproject_position(wp) * Vector2(W, H) / Vector2(_vp.size)
			var grow := 1.0 - exp(-age * 8.0)
			ci.draw_arc(sp, 34.0 + 10.0 * (1.0 - grow), 0, TAU * grow, 48, Color(CYAN, 0.95), 4.0, true)
			ci.draw_arc(sp, 44.0, -0.4, 0.9, 16, Color(CYAN, 0.5 * grow), 2.0, true)
			if age > 0.5:
				var tag := "SAME DEVICE"
				var p := sp + Vector2(56, -42)
				ci.draw_line(sp + Vector2(30, -24), p + Vector2(-4, 6), Color(CYAN, 0.9), 2.0, true)
				Gfx.rrect(ci, Rect2(p + Vector2(0, -12), Vector2(Gfx.text_w(Gfx.bold(), tag, 12) + 16, 22)), Color(INK, 0.9), 2)
				ci.draw_string(Gfx.bold(), p + Vector2(8, 4), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, CYAN)


func _tv_point(uv: Vector2) -> Vector3:
	return TV_POS + Vector3((uv.x - 0.5) * TV_SIZE.x, (0.5 - uv.y) * TV_SIZE.y, 0.02)


func _draw_title(ci: CanvasItem, lt: float) -> void:
	ci.draw_rect(Rect2(0, 0, W, H), Color(0.012, 0.014, 0.02))
	var c := Vector2(W / 2.0, H / 2.0 - 12)
	var f := Gfx.heading()
	var size := 104
	var settle := 1.0 - exp(-lt * 2.2)
	var a := clampf(lt / 0.35, 0.0, 1.0)
	for k in range(4, 0, -1):
		var off := Vector2(-k * 26.0 * (1.0 - settle) - k * 4.0, 0)
		Gfx.text_c(ci, f, c + off, "ECHO LOOP", size, Color(CYAN, a * 0.16 / k))
	Gfx.text_c(ci, f, c, "ECHO LOOP", size, Color(Gfx.TEXT, a))
	var lw := 300.0 * clampf((lt - 0.5) / 0.8, 0.0, 1.0)
	ci.draw_rect(Rect2(c.x - lw / 2.0, c.y + 52, lw, 2), AMBER)
	var a2 := clampf((lt - 1.0) / 0.6, 0.0, 1.0)
	Gfx.text_c(ci, Gfx.bold(), c + Vector2(0, 82), "S E C O N D    R U N", 14, Color(Gfx.TEXT_DIM, a2))


func _draw_skip(ci: CanvasItem) -> void:
	var a := clampf(maxf(_hint, _hold * 3.0), 0.0, 1.0)
	if a <= 0.0 or done:
		return
	var p := Vector2(W - 46, H - BAR / 2.0)
	ci.draw_arc(p, 13, 0, TAU, 40, Color(1, 1, 1, 0.18 * a), 3.0, true)
	var k := clampf(_hold / SKIP_HOLD, 0.0, 1.0)
	if k > 0.0:
		ci.draw_arc(p, 13, -PI / 2, -PI / 2 + TAU * k, 40, Color(AMBER, a), 3.0, true)
	var pads := Input.get_connected_joypads().size() > 0
	var s := "HOLD  ESC  /  B  TO SKIP" if pads else "HOLD  ESC  TO SKIP"
	var w := Gfx.text_w(Gfx.bold(), s, 11)
	ci.draw_string(Gfx.bold(), p + Vector2(-26 - w, 4), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Gfx.TEXT_DIM, a))


# ---------------------------------------------------------------- 2D art

## Aurum Bank's evening broadcast: the CEO, a round gold-suited banker, all smiles,
## waving with the same device on the mitten.
class TvArt extends Node2D:
	var tt := 0.0
	var on := 1.0
	var dev_px := Vector2(250, 170)

	func _draw() -> void:
		var w := 768.0
		var h := 432.0
		if on <= 0.0:
			draw_rect(Rect2(0, 0, w, h), Color(0.02, 0.02, 0.025))
			return
		for i in 24:
			var k := i / 23.0
			draw_rect(Rect2(0, h * k, w, h / 23.0 + 1), Color(0.06, 0.07, 0.12).lerp(Color(0.5, 0.34, 0.12), pow(k, 1.7)))
		var lc := Vector2(w * 0.58, h * 0.42)
		for k in 5:
			draw_arc(lc, 110.0 + k * 34.0, 0, TAU, 96, Color(0.96, 0.74, 0.32, 0.2 - k * 0.035), 5.0, true)
		Gfx.text_c(self, Gfx.heading(), Vector2(w * 0.86, 70), "A", 64, Color(0.96, 0.74, 0.32, 0.5))
		# body: a round banker in a gold-trimmed navy suit
		var bc := Vector2(w * 0.54, h * 0.86)
		Gfx.ellipse(self, bc, Vector2(150, 175), Color(0.1, 0.12, 0.22), 48)
		draw_colored_polygon(PackedVector2Array([bc + Vector2(-40, -170), bc + Vector2(40, -170), bc + Vector2(0, -60)]), Color(0.95, 0.94, 0.9))
		draw_colored_polygon(PackedVector2Array([bc + Vector2(-14, -150), bc + Vector2(14, -150), bc + Vector2(8, -80), bc + Vector2(0, -66),
			bc + Vector2(-8, -80)]), Color(0.96, 0.72, 0.28))
		for s in [-1.0, 1.0]:
			draw_line(bc + Vector2(s * 40, -170), bc + Vector2(s * 8, -40), Color(0.96, 0.74, 0.32), 4.0, true)
		# head: big and round, slick silver hair, smug closed-eye smile
		var hc := Vector2(w * 0.54, h * 0.36)
		var bob := sin(tt * 2.0) * 3.0
		hc.y += bob
		Gfx.ellipse(self, hc, Vector2(92, 86), Color(0.98, 0.82, 0.68), 48)
		draw_colored_polygon(PackedVector2Array([hc + Vector2(-92, -6), hc + Vector2(-80, -52), hc + Vector2(-40, -84), hc + Vector2(20, -90),
			hc + Vector2(70, -70), hc + Vector2(94, -20), hc + Vector2(60, -48), hc + Vector2(0, -56), hc + Vector2(-50, -40)]), Color(0.82, 0.84, 0.88))
		for s in [-1.0, 1.0]:
			draw_arc(hc + Vector2(s * 32, 4), 13, PI + 0.3, TAU - 0.3, 16, Color(0.1, 0.08, 0.1), 5.0, true)
			Gfx.ellipse(self, hc + Vector2(s * 52, 28), Vector2(14, 8), Color(1.0, 0.6, 0.55, 0.45), 16)
		draw_arc(hc + Vector2(0, 26), 28, 0.25, PI - 0.25, 24, Color(0.25, 0.1, 0.1), 5.0, true)
		draw_circle(hc + Vector2(20, 60), 6, Color(0.96, 0.74, 0.32))
		# waving arm with the device on the mitten
		var wave := sin(tt * 5.0) * 0.18
		var sh := bc + Vector2(-120, -120)
		var hand := sh + Vector2(-60, -110).rotated(wave)
		draw_line(sh, hand + Vector2(10, 20), Color(0.1, 0.12, 0.22), 46.0, true)
		draw_circle(sh, 23, Color(0.1, 0.12, 0.22))
		draw_circle(hand, 30, Color(0.98, 0.97, 0.95))
		var dev := hand + Vector2(12, 28)
		dev_px = dev
		draw_circle(dev, 22, Color(0.06, 0.06, 0.08))
		for g in 5:
			draw_arc(dev, 18.0 + g * 4.0, 0, TAU, 32, Color(0.5, 0.93, 1.0, 0.6 - g * 0.11), 3.0, true)
		draw_circle(dev, 9, Color(0.75, 0.98, 1.0))
		# lower third, LIVE chip, ticker
		draw_rect(Rect2(0, 318, w * 0.74, 42), Color(0.96, 0.74, 0.32))
		draw_string(Gfx.heading(), Vector2(22, 349), "AURUM BANK  ·  CEO AUGUSTIN VALE", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.05, 0.04, 0.03))
		draw_rect(Rect2(0, 360, w * 0.74, 30), Color(0.04, 0.05, 0.08, 0.92))
		draw_string(Gfx.bold(), Vector2(22, 381), "\"Luck? We've never needed luck.\"", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.95, 0.95, 0.95))
		Gfx.rrect(self, Rect2(22, 22, 64, 28), Color(0.85, 0.15, 0.15), 3)
		draw_string(Gfx.heading(), Vector2(34, 44), "LIVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
		draw_rect(Rect2(0, 400, w, 32), Color(0.02, 0.02, 0.03))
		var tick := "AURUM +12.4%   ·   40 QUARTERS WITHOUT A LOSS   ·   EVERY BID WON   ·   RECORD PROFITS AGAIN   ·   "
		var x := -fmod(tt * 70.0, Gfx.text_w(Gfx.bold(), tick, 15))
		draw_string(Gfx.bold(), Vector2(x, 422), tick + tick + tick, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.96, 0.74, 0.32))
		if on < 1.0:
			draw_rect(Rect2(0, 0, w, h), Color(0, 0, 0, 1.0 - on))
			draw_rect(Rect2(0, h / 2.0 - 2, w * on, 4), Color(1, 1, 1, 1.0 - on))


## The heist plan: Aurum's vault level drawn as a blueprint with amber marks.
class BlueprintArt extends Node2D:
	func _draw() -> void:
		var w := 1024.0
		var h := 640.0
		var bg := Color(0.11, 0.24, 0.42)
		var ln := Color(0.85, 0.92, 1.0, 0.9)
		draw_rect(Rect2(0, 0, w, h), bg)
		for i in range(0, int(w), 32):
			draw_line(Vector2(i, 0), Vector2(i, h), Color(1, 1, 1, 0.07), 1.0)
		for i in range(0, int(h), 32):
			draw_line(Vector2(0, i), Vector2(w, i), Color(1, 1, 1, 0.07), 1.0)
		draw_string(Gfx.heading(), Vector2(40, 64), "AURUM BANK  ·  VAULT LEVEL B3", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, ln)
		draw_string(Gfx.bold(), Vector2(40, 92), "SHEET 4 / 7      SCALE 1:100", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(ln, 0.6))
		var rooms := [Rect2(60, 130, 300, 200), Rect2(360, 130, 260, 120), Rect2(360, 250, 260, 220), Rect2(620, 130, 340, 340),
			Rect2(60, 330, 300, 140), Rect2(60, 470, 900, 110)]
		for r in rooms:
			draw_rect(r, ln, false, 4.0)
		for d in [Vector2(360, 180), Vector2(620, 300), Vector2(200, 330), Vector2(500, 470)]:
			draw_rect(Rect2(d - Vector2(14, 14), Vector2(28, 28)), bg)
			draw_arc(d + Vector2(-14, 14), 28, -PI / 2, 0, 12, ln, 2.0)
		var vault := Vector2(790, 300)
		draw_arc(vault, 110, 0, TAU, 64, ln, 4.0)
		draw_arc(vault, 70, 0, TAU, 64, Color(ln, 0.6), 2.0)
		for k in 8:
			var a := TAU * k / 8.0
			draw_line(vault + Vector2.from_angle(a) * 70, vault + Vector2.from_angle(a) * 110, Color(ln, 0.5), 2.0)
		draw_string(Gfx.heading(), vault + Vector2(-48, 8), "VAULT", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, ln)
		var amber := Color(0.96, 0.74, 0.32)
		draw_arc(vault, 130, 0, TAU * 0.92, 64, amber, 5.0, true)
		for p in [Vector2(210, 230), Vector2(490, 360)]:
			draw_circle(p, 16, Color(amber, 0.25))
			draw_arc(p, 16, 0, TAU, 24, amber, 3.0)
		draw_string(Gfx.bold(), Vector2(150, 280), "PLATE  (LOOP 1)", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, amber)
		draw_string(Gfx.bold(), Vector2(430, 410), "LEVER  (LOOP 2)", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, amber)
		draw_string(Gfx.bold(), Vector2(690, 460), "CRACK  (LOOP 3)", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, amber)
		for i in 6:
			draw_line(Vector2(240 + i * 50, 525), Vector2(262 + i * 50, 525), amber, 3.0)
		draw_line(Vector2(560, 525), Vector2(700, 380), amber, 3.0)
		draw_string(Gfx.heading(), Vector2(40, 620), "x3 CREW  ·  2 OF US", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(ln, 0.8))
