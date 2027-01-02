class_name Heist3D
extends Node3D
## The 3D presentation of a Level, built from the same map data. Visual only:
## the simulation still runs in Level (2D) so ghosts stay deterministic.

const S := 2.0 / 32.0      # metres per simulation pixel (1 tile = 2 m)
const WALL_H := 2.3          # walls / ceiling sized for the small chibi crew (render only)
const PROP_K := 0.72         # furniture, signs and gadgets are scaled to the crew (render only)
const EYE := 1.0           # first-person eye at the crew figure's own eye level (~1.29 m tall)
const KEY_SHADOWS := 5     # only this many ceiling lights cast shadows (plus the guards' flashlights)

const THEMES := {
	"bank": {
		"floor": [Color(0.84, 0.81, 0.74), Color(0.07, 0.1, 0.09)], "floor_mode": 0,
		"carpet": [Color(0.15, 0.36, 0.28), Color(0.86, 0.68, 0.32)], "carpet_mode": 3,
		"tex": {"floor": ["marble", 0.45, 1.0, 0.9, 0.0], "carpet": ["carpet", 1.4, 0.55, 0.0, 0.92],
			"lo": ["wood", Vector2(0.6, 0.6)], "up": ["damask", Vector2(1.6, 1.05)], "ceil": ["plaster", 0.35]},
		"wain": Color(0.3, 0.17, 0.09), "paper": [Color(0.34, 0.45, 0.39), Color(0.29, 0.39, 0.33)],
		"trim": Color(0.95, 0.74, 0.36), "top": Color(0.45, 0.42, 0.4), "ceiling": Color(0.82, 0.8, 0.74),
		"light": Color(1.0, 0.84, 0.64), "ambient": Color(0.52, 0.55, 0.62), "wall_mode": 0, "ceil_mode": 0,
		"props": ["plant", "painting", "sign", "bench", "filing", "atm", "water", "clock", "plant", "painting", "extinguisher", "radiator"],
	},
	"docks": {
		"floor": [Color(0.44, 0.31, 0.19), Color(0.34, 0.24, 0.15)], "floor_mode": 1,
		"carpet": [Color(0.46, 0.45, 0.43), Color(0.38, 0.38, 0.39)], "carpet_mode": 4,
		"tex": {"floor": ["planks", 0.55, 1.0, 1.0, 0.0], "carpet": ["concrete", 0.3, 1.0, 0.85, 0.05],
			"lo": ["block", Vector2(0.55, 0.55)], "up": ["corrugated", Vector2(0.5, 0.5)], "ceil": ["corrugated", 0.5]},
		# oxide-red painted corrugated steel over an ochre-painted block dado, lit by sodium lamps
		"wain": Color(0.5, 0.38, 0.22), "paper": [Color(0.55, 0.27, 0.17), Color(0.47, 0.24, 0.16)],
		"trim": Color(0.9, 0.68, 0.12), "top": Color(0.42, 0.37, 0.32), "ceiling": Color(0.42, 0.39, 0.36),
		"light": Color(1.0, 0.7, 0.4), "ambient": Color(0.58, 0.52, 0.46), "wall_mode": 1, "ceil_mode": 1, "bounce": 0.1,
		"props": ["crate", "barrel", "pallet", "sign", "lockers", "cylinders", "toolboard", "crate", "vending", "extinguisher", "barrel", "pallet"],
	},
	"museum": {
		"floor": [Color(0.6, 0.4, 0.23), Color(0.5, 0.32, 0.18)], "floor_mode": 2,
		"carpet": [Color(0.3, 0.05, 0.07), Color(0.85, 0.65, 0.3)], "carpet_mode": 3,
		"tex": {"floor": ["parquet", 0.42, 1.0, 0.55, 0.0], "carpet": ["carpet", 1.4, 0.55, 0.0, 0.92],
			"lo": ["wood", Vector2(0.6, 0.6)], "up": ["damask", Vector2(1.6, 1.05)], "ceil": ["plaster", 0.35]},
		"wain": Color(0.28, 0.07, 0.08), "paper": [Color(0.76, 0.7, 0.58), Color(0.68, 0.62, 0.5)],
		"trim": Color(0.95, 0.74, 0.36), "top": Color(0.45, 0.42, 0.4), "ceiling": Color(0.88, 0.85, 0.8),
		"light": Color(1.0, 0.86, 0.68), "ambient": Color(0.6, 0.54, 0.52), "wall_mode": 0, "ceil_mode": 0,
		"props": ["painting", "exhibit", "pedestal", "painting", "plant", "sign", "cabinet", "bench", "painting", "pedestal", "extinguisher"],
	},
	"casino": {     # dealt jobs (scripts/levelgen.gd): a casino's counting rooms and vault
		"floor": [Color(0.66, 0.55, 0.42), Color(0.05, 0.04, 0.045)], "floor_mode": 0,
		"carpet": [Color(0.5, 0.07, 0.11), Color(0.92, 0.68, 0.25)], "carpet_mode": 3,
		"tex": {"floor": ["marble", 0.45, 1.0, 0.8, 0.0], "carpet": ["carpet", 1.4, 0.55, 0.0, 0.92],
			"lo": ["wood", Vector2(0.6, 0.6)], "up": ["damask", Vector2(1.6, 1.05)], "ceil": ["plaster", 0.35]},
		"wain": Color(0.24, 0.12, 0.11), "paper": [Color(0.56, 0.14, 0.17), Color(0.47, 0.11, 0.14)],
		"trim": Color(1.0, 0.78, 0.32), "top": Color(0.36, 0.32, 0.32), "ceiling": Color(0.5, 0.42, 0.44),
		"light": Color(1.0, 0.8, 0.58), "ambient": Color(0.6, 0.45, 0.62), "wall_mode": 0, "ceil_mode": 0,
		"props": ["plant", "sign", "slot", "painting", "bench", "slot", "plant", "vending", "painting", "slot", "clock"],
	},
}

const TALK_LINES := ["Weather, huh?", "Did you see the match?", "My cat does that too!", "Ha! No way.",
	"...and then he said...", "Tell me about it."]
## Sharper guards (guards/guard_smarts.gd): what they say, by the sim's g["say"].
const SHARP_LINES := {
	"door": ["Who left this open?", "This was shut a minute ago..."],
	"vault": ["The vault's open!", "Who opened the vault?!"],
	"safe": ["The safe's empty!", "Where's the loot?!"],
	"case": ["The case is empty!", "Hey, where did that go?"],
	"colleague": ["Hey! Wake up!", "Man down?!"],
	"hold_door": ["I'll cover the door!", "Nobody gets past me."],
	"hold_exit": ["I've got the exit!", "Exit's covered!"],
	"sweep": ["I'll check the rooms!", "Sweeping this wing."],
	"ward": ["Don't move!", "Nobody's getting you out.", "Stay right there!"],
}
const GUARD_LINES := ["Quiet night.", "Control, all clear.", "...", "Copy that.", "Did something move?",
	"Two more hours.", "Checking the east wing.", "Radio check."]

## Floors (render only), scanned CC0 texture sets (Look.TEX_SETS) sampled in world space and
## tinted with the theme so every building keeps its own palette: polished marble checker (0,
## light and dark slabs from one veined marble, each tile a different cut of it), worn planks
## (1), herringbone parquet (2), wool carpet with a woven diamond (3), sealed concrete (4).
## Grout is bump-mapped, a large grime pattern breaks the repetition. "#NOISE": Look.GLSL_NOISE.
const FLOOR_SHADER := """
shader_type spatial;
uniform vec3 col_a : source_color = vec3(0.9);
uniform vec3 col_b : source_color = vec3(0.7);
uniform int mode = 0;
uniform float grime = 1.0;
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D arm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 rough_ch = vec4(0.0, 1.0, 0.0, 0.0);
uniform float ao_k = 1.0;
uniform float tex_scale = 0.5;     // texture repeats per metre
uniform float tex_k = 1.0;         // how much of the scan's own variation shows through the tint
uniform float n_k = 1.0;
uniform float rough_mul = 1.0;
uniform float rough_add = 0.0;
uniform float metal = 0.0;
// contact shadow at the foot of walls and furniture: one texel per map cell (1 = wall),
// bilinear-filtered, so it ramps from the wall face out to the middle of the next cell
uniform sampler2D occ_map : filter_linear, repeat_disable, hint_default_black;
uniform vec2 occ_size = vec2(1.0);
uniform float occ_k = 0.0;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
#NOISE
float groove(float d, float w, float aa) { return 1.0 - smoothstep(w, w + aa, d); }
void fragment() {
	vec2 p = wpos.xz;
	float aa = max(fwidth(p.x), fwidth(p.y)) * 1.5;
	vec2 tp = p * tex_scale;
	vec2 tdx = dFdx(tp); vec2 tdy = dFdy(tp);
	vec2 uv = tp;
	float k = 0.0;
	vec2 g = floor(p);
	if (mode == 0) {
		// every tile shows a different cut of the slab, turned a quarter now and then
		k = mod(g.x + g.y, 2.0);
		uv = tp + vec2(hash(g), hash(g + 3.1)) * 7.0;
	}
	vec3 t = textureGrad(alb, uv, tdx, tdy).rgb;
	vec3 avg = textureLod(alb, vec2(0.5), 12.0).rgb;
	vec4 am = textureGrad(arm, uv, tdx, tdy);
	vec3 n = unpack_n(textureGrad(nrm, uv, tdx, tdy), n_k);
	float rough = dot(am, rough_ch) * rough_mul + rough_add;
	float ao = mix(1.0, am.r, ao_k);
	float d = dot(t, vec3(0.2126, 0.7152, 0.0722)) / max(dot(avg, vec3(0.2126, 0.7152, 0.0722)), 0.02);
	vec3 c; float h = 0.0; float spec = 0.5;
	if (mode == 0) {
		vec2 f = fract(p);
		float vein = clamp(1.0 - d, -0.3, 1.0) * tex_k;
		vec3 light = col_a * (1.0 - vein * 1.6) * (0.95 + 0.1 * hash(g + 7.0));
		vec3 dark = mix(col_b * (0.85 + 0.3 * hash(g + 9.0)), col_a * 0.55, smoothstep(0.02, 0.2, vein));
		c = mix(light, dark, k);
		vec2 e = abs(f - 0.5);
		float sd = 0.5 - max(e.x, e.y);
		float seam = groove(sd, 0.004, aa);
		h = -seam * 0.002 - (1.0 - smoothstep(0.0, 0.02, sd)) * 0.0008;
		c *= 1.0 - seam * 0.55;
		rough = mix(rough, 0.6, seam);
	} else if (mode == 3) {
		// wool carpet: the scan gives the pile, the theme the colour and a woven diamond
		c = col_a * mix(1.0, d, tex_k);
		vec2 dd = abs(fract(p * 0.5 + 0.25) - 0.5);
		float line = abs(dd.x + dd.y - 0.5);
		float lw = 0.006 + aa;
		float lk = 0.006 / lw;
		float diamond = (1.0 - smoothstep(lw * 0.5, lw, line)) * lk;
		float inner = (1.0 - smoothstep(lw * 0.4, lw * 0.8, abs(line - 0.04))) * lk;
		c = mix(c, col_b * mix(0.75, 1.0, d), diamond * 0.45 + inner * 0.18);
		spec = 0.2;
	} else {
		// planks / parquet / concrete: the scan's own layout, tinted to the theme
		c = mix(col_b, col_a, clamp(d, 0.0, 1.0)) * detail(t, avg, tex_k);
		spec = mode == 4 ? 0.35 : 0.45;
	}
	c *= ao;
	float gr = noise(p * 0.27 + 3.7);
	c *= mix(1.0, 0.8 + 0.2 * smoothstep(0.25, 0.75, gr), grime);
	rough = clamp(rough + (1.0 - gr) * 0.1 * grime, 0.04, 1.0);
	float occ = texture(occ_map, p / (2.0 * occ_size)).r;
	c *= 1.0 - occ_k * smoothstep(0.0, 0.6, occ);
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	// the scan's normal on the top face (world: x right, image up = -z), grout bump on top
	vec3 wn_geo = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	if (wn_geo.y > 0.5) {
		NORMAL = normalize((VIEW_MATRIX * vec4(n.x, n.z, -n.y, 0.0)).xyz);
	}
	NORMAL = bump(NORMAL, VERTEX, h);
}
"""

## Walls (render only). Mode 0: raised wood panelling (scanned walnut) below a brass chair
## rail, damask (a scanned jacquard) above, crown moulding. Mode 1 (industrial): painted
## concrete block below, corrugated sheet above. Both tinted with the theme, both darken
## towards the floor and the ceiling (cheap contact shadow).
const WALL_SHADER := """
shader_type spatial;
uniform vec3 wain : source_color;
uniform vec3 paper : source_color;
uniform vec3 paper2 : source_color;
uniform vec3 trim : source_color;
uniform vec3 top_col : source_color;
uniform float wall_h = 2.8;
uniform int mode = 0;
uniform sampler2D lo_alb : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D lo_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D lo_arm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 lo_rough_ch = vec4(0.0, 1.0, 0.0, 0.0);
uniform float lo_ao_k = 1.0;
uniform vec2 lo_scale = vec2(0.5);
uniform sampler2D up_alb : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D up_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D up_arm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 up_rough_ch = vec4(0.0, 1.0, 0.0, 0.0);
uniform float up_ao_k = 1.0;
uniform vec2 up_scale = vec2(0.5);
uniform vec3 bounce_col : source_color = vec3(1.0);
uniform float bounce = 0.0;
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
#NOISE
float groove(float d, float w, float aa) { return 1.0 - smoothstep(w, w + aa, d); }
void fragment() {
	float side = 1.0 - step(0.5, abs(wnorm.y));
	float u = abs(wnorm.x) > 0.5 ? wpos.z : wpos.x;
	float y = wpos.y;
	float aa = max(fwidth(u), fwidth(y)) * 1.5;
	vec3 c; float rough = 0.85; float metal = 0.0; float h = 0.0;
	vec3 n = vec3(0.0, 0.0, 1.0);
	vec2 q = vec2(u, -y);
	if (y < 0.95) {
		vec2 uv = q * lo_scale;
		vec3 t = texture(lo_alb, uv).rgb;
		vec3 avg = textureLod(lo_alb, vec2(0.5), 12.0).rgb;
		vec4 am = texture(lo_arm, uv);
		n = unpack_n(texture(lo_nrm, uv), 1.0);
		rough = dot(am, lo_rough_ch);
		c = wain * detail(t, avg, 1.0) * mix(1.0, am.r, lo_ao_k);
		if (mode == 0) {
			float pu = fract(u) - 0.5;
			float d = min(0.5 - abs(pu), 0.36 - abs(y - 0.53));
			float field = smoothstep(0.075, 0.095, d);
			c *= mix(0.72, 1.0, field) * (1.0 - groove(abs(d - 0.07), 0.004, aa) * 0.4);
			h = field * 0.004 + smoothstep(0.0, 0.07, d) * 0.002;
			rough = rough * 0.55 + 0.08;
		} else {
			rough = 0.55 + rough * 0.4;
		}
	} else {
		vec2 uv = q * up_scale;
		vec3 t = texture(up_alb, uv).rgb;
		vec3 avg = textureLod(up_alb, vec2(0.5), 12.0).rgb;
		vec4 am = texture(up_arm, uv);
		n = unpack_n(texture(up_nrm, uv), mode == 0 ? 0.6 : 1.0);
		float l = dot(t, vec3(0.2126, 0.7152, 0.0722)) / max(dot(avg, vec3(0.2126, 0.7152, 0.0722)), 0.02);
		if (mode == 0) {
			// damask: the woven motif catches the light (lighter, glossier) on a matte ground
			float motif = smoothstep(0.95, 1.12, l);
			c = mix(paper2 * 0.92, paper * 1.12, motif) * (0.92 + 0.08 * l);
			rough = mix(0.86, 0.5, motif);
		} else {
			float stain = noise(vec2(u * 0.7, y * 0.3) + 3.0);
			float streak = noise(vec2(u * 7.0, 0.5)) * smoothstep(0.95, wall_h, y);
			c = mix(paper, paper2, stain) * detail(t, avg, 1.0) * mix(1.0, am.r, up_ao_k) * (1.0 - streak * 0.25);
			rough = dot(am, up_rough_ch) * 0.8 + 0.1;
			metal = 0.12;      // painted steel: the paint is what you see
		}
	}
	float rail = 1.0 - smoothstep(0.0, 0.045, abs(y - 0.97));
	float crown = 1.0 - smoothstep(0.0, 0.1, abs(y - (wall_h - 0.07)));
	float shine = max(rail, crown);
	c = mix(c, trim * 0.7, step(0.02, shine));
	h += shine * 0.012;
	c = mix(c, wain * 0.35, step(y, 0.12));
	h += step(y, 0.12) * 0.004;
	c *= mix(0.6, 1.0, smoothstep(0.0, 0.4, y)) * mix(0.65, 1.0, smoothstep(wall_h, wall_h - 0.55, y));
	c = mix(c, top_col, 1.0 - side);
	ALBEDO = c;
	// fake bounce: the lamp pools light the floor, the floor lights the walls (strongest low
	// down). Rooms read as enclosed spaces instead of black voids past the pools.
	EMISSION = c * bounce_col * bounce * side * mix(1.0, 0.45, smoothstep(0.3, wall_h, y));
	ROUGHNESS = mix(rough, 0.3, step(0.02, shine));
	METALLIC = max(metal, step(0.02, shine) * 0.75);
	if (side > 0.5 && shine < 0.02) {
		vec3 T = abs(wnorm.x) > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		vec3 wn = T * n.x + vec3(0.0, 1.0, 0.0) * n.y + wnorm * n.z;
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	}
	NORMAL = bump(NORMAL, VERTEX, h * side);
}
"""

## Ceiling (render only): recessed plaster coffers (0) or a corrugated deck between dark
## beams (1), darker than the walls so the lamps make pools of light.
const POOL_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(1.0, 0.9, 0.7);
uniform float strength = 0.5;
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float f = clamp(1.0 - r, 0.0, 1.0);
	f = f * f * (3.0 - 2.0 * f);          // soft edge, flat-ish centre (spot_attenuation 0.5)
	ALBEDO = tint * f * strength;
}
"""

const CEIL_SHADER := """
shader_type spatial;
uniform vec3 col : source_color = vec3(0.8);
uniform int mode = 0;
uniform sampler2D alb : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D arm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 rough_ch = vec4(0.0, 1.0, 0.0, 0.0);
uniform float ao_k = 1.0;
uniform float tex_scale = 0.4;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
#NOISE
void fragment() {
	vec2 p = wpos.xz;
	vec2 uv = (mode == 0 ? p : p.yx) * tex_scale;
	vec3 t = texture(alb, uv).rgb;
	vec3 avg = textureLod(alb, vec2(0.5), 12.0).rgb;
	vec4 am = texture(arm, uv);
	vec3 n = unpack_n(texture(nrm, uv), 1.0);
	vec3 c = col * 0.42 * detail(t, avg, 0.8) * mix(1.0, am.r, ao_k);
	float h = 0.0; float rough = 0.9; float metal = 0.0;
	if (mode == 0) {
		vec2 e = abs(fract(p * 0.5) - 0.5);
		float d = 0.5 - max(e.x, e.y);
		float recess = smoothstep(0.08, 0.12, d);
		h = recess * 0.03;
		c *= mix(1.0, 0.82, recess);
	} else {
		float beam = step(0.44, abs(fract(p.x * 0.5) - 0.5));
		h = beam * 0.05;
		c = mix(c, vec3(0.06, 0.06, 0.07), beam);
		rough = mix(dot(am, rough_ch), 0.5, beam);
		metal = 0.4 * (1.0 - beam);
		n = mix(n, vec3(0.0, 0.0, 1.0), beam);
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	METALLIC = metal;
	if ((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y < -0.5) {
		vec3 wn = mode == 0 ? vec3(n.x, -n.z, -n.y) : vec3(-n.y, -n.z, n.x);
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	}
	NORMAL = bump(NORMAL, VERTEX, h);
}
"""

var level: Level
var game
var theme: Dictionary
var _env_node: WorldEnvironment
# --- cinematic look (render only; scripts/look.gd)
var _lamps: Array = []        # ceiling SpotLight3Ds (dimmed / flickered by the alarm)
var _panel_mat: StandardMaterial3D
## Web lite lighting (the browser build, docs/WEB_DEMO.md): no ceiling SpotLight3Ds. Each lamp
## paints a soft additive pool on the floor instead (one MultiMesh, unshaded), so the big
## floor / wall MultiMeshes only pay for the moon per pixel. Integrated GPUs went from ~13 fps
## to 60 with it. The alarm dims and tints the pools through _pool_mat like it does the lamps.
var web_lite := OS.has_feature("web") and not ("--web-full-lights" in OS.get_cmdline_user_args())
var _pool_mat: ShaderMaterial
## Web lite: the static set merged per material and map chunk (scripts/static_merge.gd)
var _static_merge: StaticMerge = null
var _beacons: Array = []      # alarm beacons: {"root", "spin", "dome", "lights"}
var _windows: Array = []      # moonlight windows: {"light", "pane"}
var _window_faces := {}       # Vector3i(wall x, wall y, dir index): no props on these faces
var _probes: Node3D
var _look_state := -1
var _alarm_t := -1.0          # seconds since the alarm went off (-1: calm)
var _doors: Array = []
var _plates: Array = []
var _buttons: Array = []
var _levers: Array = []
var _lasers: Array = []
var _items: Array = []
var _guards: Array = []
var _cams: Array = []
var _safes: Array = []
var _chars := {}
var _wire_mats := {}
var _conduits := {}       # channel -> Array of conduit ShaderMaterials (pulse while the channel is on)
var _icon_mats := {}      # channel -> engraved-icon material (brighter while on)
var _door_lamps: Array = []   # [material, channel] lamps over door frames
var _coop: Array = []     # per-frame updaters for the co-op props: Callable(delta)

# ---- world puffs (render only, docs/ART_BIBLE.md "Small life"): dust on sprint footfalls and
# landings, the vault-door sparkle burst. One pooled MultiMesh for the whole heist (one draw,
# additive, unshaded); never built in the browser (web_lite): there `puff` does nothing.
const PUFF_N := 40
var _puffs: MultiMeshInstance3D
var _puff: Array = []       # [pos, vel, age, life, col, size]
const DUST := Color(0.22, 0.21, 0.23)
var _tells: Array = []    # [cell, kind, next_time]: secret tells that click / hum when you're close
var _wall_mat: ShaderMaterial
var _holds := {}          # Actor instance id -> ring under someone holding E
var _fan: MeshInstance3D
var _fan_mesh: ArrayMesh
var _sight := PackedByteArray()   # per-tick cache of level.blocks_sight: 0 unknown, 1 clear, 2 blocks
var _fan_v := PackedVector3Array()
var _fan_c := PackedColorArray()
var _fan_mat: StandardMaterial3D
var _paths_root: Node3D
var _pings_root: Node3D
var pings_fx: CrewPings        # aimed pings + crewmates' name tags (scripts/ping.gd)
var echo_fx: EchoMarks         # echo badges, action warnings, paradox wobble, echo notes (scripts/echo_marks.gd)
var stealth_fx: StealthFx      # noise rings, cone fill, footsteps by floor (scripts/stealth_fx.gd)
var coop_fx: CoopFx3D          # ledges, rescue rings, throw arcs, echo combos (scripts/coop_fx3d.gd)
var _ceiling_root: Node3D
var _t := 0.0
var self_layers := {}     # live Actor -> render layer (hidden from their own first-person camera)
var _van_loot: Array = []      # what is in the getaway vans: [node, share of the goal at which it shows]
var _van_k := -1.0
var _hints: Array = []    # [Label3D, Callable returning the text]
var view_pos := Vector3(0, 100, 0)   # local camera, so labels hide when you're right next to them
## Every active player camera: {"cam": Vector3, "focus": Vector3 (third person: the orbit point,
## else the camera itself), "me": Actor}. Crew (not yourself) close to a camera, or between a
## third-person camera and its player, dither out so they never fill the screen.
var eyes: Array = []
var ceiling_visible := true
var hide_all_actors := false
var focus_actor: Actor = null   # visual only: this crew member is lock-picking (squints at the lock)
var guided := false             # assist setting: show the explicit floating labels
var viewer: Actor = null        # the local player's actor (per-viewer info: codes on monitors / notes)
var _special := {}
var _fan_tick := -1
var _fan_cache := {}        # cone key -> [tick, epoch, [verts, colours]] (see _update_fans)
var _fan_shown: Array = []  # cone keys in the mesh right now
var _fan_epoch := 0         # bumped on every build / loop reset: never reuse a cone across them
var _sight_dirty := true
var _sight_tick := -1
# --- briefing fog (render only, per viewer: the sim never sees it)
var fog_overview := false       # set by the game in the briefing: unscouted cells are a dark plateau
var _fog_mi: MultiMeshInstance3D
var _fog_v := -1
var _fog_was_on := true
var _fogables: Array = []       # [Node3D, Callable -> Vector2i cell]: hidden in the overview while unscouted

const FOG_SHADER := """
shader_type spatial;
render_mode unshaded;
varying vec3 wpos;
varying float top;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; top = step(0.5, NORMAL.y); }
void fragment() {
	vec3 c = vec3(0.018, 0.021, 0.032);
	float hatch = step(0.86, fract((wpos.x + wpos.z) * 0.9));
	c += vec3(0.02, 0.024, 0.036) * hatch * top;
	ALBEDO = c;
}
"""
## Toy look (ART_BIBLE.md): the unscouted map under a dark felt dust sheet with a fine weave;
## a soft ice-blue frontier line where it meets what the crew has seen (INSTANCE_CUSTOM:
## -x, +x, -z, +z neighbour seen). Gives nothing away about what is under it.
const FOG_TOY_SHADER := """
shader_type spatial;
render_mode unshaded;
uniform vec3 base_col : source_color;
uniform vec3 edge_col : source_color;
varying vec3 wpos;
varying float top;
varying vec4 nb;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; top = step(0.5, NORMAL.y); nb = INSTANCE_CUSTOM; }
void fragment() {
	vec2 u = fract(wpos.xz * 0.5);
	// a soft quilted dip per cell (reads from high up without aliasing like a fine weave)
	vec2 qc = u - 0.5;
	float quilt = 1.0 - dot(qc, qc) * 0.5;
	vec3 c = base_col * quilt * mix(0.55, 1.0, top);
	float d = 9.0;
	d = min(d, mix(9.0, u.x, nb.x));
	d = min(d, mix(9.0, 1.0 - u.x, nb.y));
	d = min(d, mix(9.0, u.y, nb.z));
	d = min(d, mix(9.0, 1.0 - u.y, nb.w));
	float line = (1.0 - smoothstep(0.03, 0.06, d)) * top;
	float glow = (1.0 - smoothstep(0.0, 0.4, d)) * top;
	ALBEDO = c + edge_col * (line * 0.6 + glow * 0.1);
}
"""
const WALL_BOUNCE := 0.07     # walls' fake bounce light (WALL_SHADER), theme "bounce" overrides
const PLAY_AMBIENT := 0.66    # lifts the shadows: rooms read clearly, the lamps still pool
const FOG_PLAY := 0.014       # volumetric fog density while playing
const DEPTH_FOG := 0.008      # cheap depth fog (every preset)
const WEB_FAR := 46.0         # browser: the first-person view distance (m)


## The in-play fog: exponential haze, or in the browser a linear fade to the view distance
## (in depth mode the density is how far the fog goes at fog_depth_end: 1 = fully).
func _play_fog() -> float:
	return 1.0 if web_lite else DEPTH_FOG
const MAX_WINDOWS := 6
const LAMP_ENERGY := 7.2     # with spot_attenuation 0.5: the floor pool as bright as before (11.5 at 1.0), a body right under it ~40 % less blown out
const EXPOSURE := 1.3
## Compatibility renderer (web demo, safe mode): no SSIL / SDFGI / volumetric bounce, so the
## rooms read darker; the ambient and exposure are lifted to match Forward+ (docs/WEB_DEMO.md)
const COMPAT_AMBIENT := 1.9
const COMPAT_EXPOSURE := 1.35


static func _play_ambient() -> float:
	return PLAY_AMBIENT * (COMPAT_AMBIENT if Gfx.is_compatibility() else 1.0)
const OCC_K := 0.42           # floor contact shadow at wall / furniture feet (stands in for SSAO below Ultra)


static func p3(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x * S, y, p.y * S)


static func c3(c: Vector2i, y := 0.0) -> Vector3:
	return p3(Level.center(c), y)


static func yaw_of(dir: Vector2) -> float:
	return -dir.angle() - PI / 2.0


func center3() -> Vector3:
	return Vector3(level.w * 1.0, 0, level.h * 1.0)


static func set_layers(n: Node, bits: int) -> void:
	if n is VisualInstance3D:
		n.layers = bits
	for c in n.get_children():
		set_layers(c, bits)


static func _hash(x: int, y: int, k := 0) -> int:
	return absi((x * 73856093) ^ (y * 19349663) ^ (k * 83492791)) % 1000


# ---------------------------------------------------------------- helpers

func _mat(col: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


## A soft idle "breath" (0.65 .. 1) for things you can use, so they read at a glance; steady
## with Reduce flashing (Gfx.calm_fx). Render only.
func _idle_pulse(phase := 0.0) -> float:
	if Gfx.calm_fx:
		return 0.9
	return 0.825 + 0.175 * sin(_t * 3.2 + phase)


func _glow(col: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col.darkened(0.3)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


## One Shader per distinct source, shared by every material and every level load: a new
## Shader object each time meant new pipelines to compile on every heist load.
static var _shaders := {}


## The browser's start-up (scripts/web_loader.gd): the title map's floor shader, drawn once
## before the map is built. Its base programs are the heaviest compile of the title (~1.6 s
## through Direct3D on a laptop's Intel GPU) and the floor is drawn in the map's very first
## frame, together with the map's build and its sky. Render only.
static func web_warm_steps() -> Array:
	return [_shader_mat.bind(ArtKit.FLOOR)]


const POOL_RADIUS := 4.4      # the spot's reach on the floor (range 5.2 from 2.2 m up)
const POOL_STRENGTH := 0.42


## Web lite: one additive light pool per ceiling lamp, on the floor (see web_lite).
func _build_pools(lamp_cells: Array) -> void:
	var q := PlaneMesh.new()
	q.size = Vector2(POOL_RADIUS * 2.0, POOL_RADIUS * 2.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = lamp_cells.size()
	for i in lamp_cells.size():
		mm.set_instance_transform(i, Transform3D(Basis(), c3(lamp_cells[i], FloorArt.TOP + 0.003)))
	_pool_mat = _shader_mat(POOL_SHADER)
	_pool_mat.set_shader_parameter("tint", theme["light"])
	_pool_mat.set_shader_parameter("strength", POOL_STRENGTH)
	var mi := MultiMeshInstance3D.new()
	mi.name = "LampPools"
	mi.multimesh = mm
	mi.material_override = _pool_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


static func _shader_mat(code: String) -> ShaderMaterial:
	var sh: Shader = _shaders.get(code)
	if sh == null:
		sh = Shader.new()
		sh.code = code.replace("#NOISE", Look.GLSL_NOISE)
		_shaders[code] = sh
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


func _add(mesh: Mesh, mat: Material, parent: Node3D, pos := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _box(size: Vector3) -> BoxMesh:
	return Cute.box(size)


static var _glow_cache := {}


## Shared (never mutated) emissive material.
static func glow_mat(col: Color, energy := 2.0) -> StandardMaterial3D:
	var key := [col, energy]
	if not _glow_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col.darkened(0.3)
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = energy
		_glow_cache[key] = m
	return _glow_cache[key]


const NOTE_TEXT := Vector2(0.46, 0.26)   # m: the writable area of the 0.56 x 0.34 m sticky on the cork board


## Shrinks a (non-billboard) label's pixel size so its text fits inside `box` metres.
func _fit_label(l: Label3D, box: Vector2) -> void:
	var lines := l.text.split("\n")
	var w := 1.0
	for line in lines:
		w = maxf(w, l.font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size).x)
	var h := l.font.get_height(l.font_size) * lines.size()
	l.pixel_size = minf(l.pixel_size, minf(box.x / w, box.y / h))


func _label(text: String, size: int, col: Color, parent: Node3D, pos: Vector3, billboard := true) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = Gfx.bold()
	l.font_size = size
	l.outline_size = 10
	l.outline_modulate = Color(0, 0, 0, 0.8)
	l.modulate = col
	if billboard:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = true
		l.pixel_size = 0.0011
	else:
		l.pixel_size = 0.0035
		l.outline_size = 0
	l.position = pos
	parent.add_child(l)
	return l


## A floating label that tells you what a thing does. Hidden behind walls.
func _hint(parent: Node3D, pos: Vector3, col: Color, text_fn: Callable) -> Label3D:
	var l := Label3D.new()
	l.font = Gfx.bold()
	l.font_size = 44
	l.pixel_size = 0.0045
	l.outline_size = 12
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.modulate = col
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = pos
	parent.add_child(l)
	_hints.append([l, text_fn])
	return l


const MAX_LAMPS := 72


func _light(parent: Node3D, pos: Vector3, col: Color, energy: float, rng: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	parent.add_child(l)
	if web_lite:
		l.visible = false     # decorative: every big MultiMesh in range paid for it per pixel
	return l


func _ch_color(ch: int) -> Color:
	return Level.CH_COLORS[ch % Level.CH_COLORS.size()]


# ---------------------------------------------------------------- build

func build(lv: Level) -> void:
	WebBoot.scene(_web_group())     # (the browser: the page's shader prelink, this scene's programs first)
	level = lv
	theme = THEMES.get(level.def.get("theme", "bank"), THEMES["bank"])
	if Art.district(level.def.get("theme", "bank")):     # the toy-diorama look (scripts/art_kit.gd, docs/ART_BIBLE.md)
		theme = ArtKit.theme(level.def.get("theme", "bank"))
	if _static_merge != null and is_instance_valid(_static_merge):
		_static_merge.close()
	_static_merge = null
	for c in get_children():
		c.free()
	_doors.clear(); _plates.clear(); _buttons.clear(); _levers.clear(); _lasers.clear()
	_van_loot.clear(); _van_k = -1.0
	_items.clear(); _guards.clear(); _cams.clear(); _chars.clear(); _wire_mats.clear(); _hints.clear(); _safes.clear()
	_special.clear()
	_conduits.clear(); _icon_mats.clear(); _door_lamps.clear(); _coop.clear(); _tells.clear(); _holds.clear()
	_fan_tick = -1
	_fan_cache.clear()
	_fan_shown = []
	_fan_epoch += 1
	_sight_dirty = true
	_fog_mi = null
	_plinth = null
	_puffs = null
	_puff.clear()
	_fog_v = -1
	_fog_was_on = true
	_warm = null
	_lamps.clear(); _beacons.clear(); _windows.clear(); _window_faces.clear(); _pool_mat = null
	_twist_sign = null
	_power_t = -1.0
	_power_k = 0.0
	_shadowed.clear()
	_overhead = false
	_probes = null
	_look_state = -1
	_alarm_t = -1.0
	_fogables.clear()
	for c in level.exit_cells: _special[c] = true
	for p in level.plates: _special[p["cell"]] = true
	for b in level.buttons: _special[b["cell"]] = true
	for l in level.levers: _special[l["cell"]] = true
	for d in level.doors: _special[d["cell"]] = true
	if RushStatue.on(level):      # (room for the crank beside the gate, and for the plinth)
		var gate := Vector2i(level.def["drill"][0], level.def["drill"][1])
		for c in [gate + Vector2i(1, 1), gate + Vector2i(0, 1), Vector2i(level.def["statue"][0], level.def["statue"][1])]:
			_special[c] = true
	for l in level.locks: _special[l["cell"]] = true
	for z in level.lasers: _special[z["cell"]] = true
	for k in level.dualkeys: _special[k["cell"]] = true
	for k in level.keypads: _special[k["cell"]] = true
	for k in level.infos: _special[k["cell"]] = true
	for k in level.deadmen: _special[k["cell"]] = true
	for c in level.crawl: _special[c] = true
	for c in level.mounted: _special[c] = true
	for v in level.vents: _special[v["front"]] = true
	for wh in level.wheels:
		_special[wh["cell"]] = true
		for sc in wh["spokes"]: _special[sc] = true
	for c in level.terminals: _special[c] = true
	_load_props()
	_build_environment()
	_tag_builder("env")
	_build_geometry()
	_tag_builder("geom")
	_build_decor()
	_tag_builder("decor")
	_build_props()
	_tag_builder("props")
	_build_flow()
	_tag_builder("flow")
	_build_objects()
	_tag_builder("objects")
	_paths_root = Node3D.new()
	add_child(_paths_root)
	_pings_root = Node3D.new()
	add_child(_pings_root)
	_pings_root.visible = false     # (the aimed pins of scripts/ping.gd draw the pings now)
	pings_fx = CrewPings.new()
	pings_fx.setup(self)
	add_child(pings_fx)
	echo_fx = EchoMarks.new()
	echo_fx.setup(self)
	add_child(echo_fx)
	stealth_fx = StealthFx.new()
	stealth_fx.setup(self)
	add_child(stealth_fx)
	coop_fx = CoopFx3D.new()
	add_child(coop_fx)
	coop_fx.setup(self)
	_fan_mesh = ArrayMesh.new()
	_fan = MeshInstance3D.new()
	_fan.mesh = _fan_mesh
	_fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fan_mat = StandardMaterial3D.new()
	_fan_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fan_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fan_mat.vertex_color_use_as_albedo = true
	_fan_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	add_child(_fan)
	if not (OS.has_feature("web") and _web_group() == "title"):
		_build_warmup()     # (not for the browser's title map: the gadgets' ~20 materials compile when a heist loads)
	_build_ambience()
	if OS.has_feature("web"):
		_tour_begin_build()
		# (the group now: game.title_map_build is only set during the build itself, and the
		# title's warm-up once waited for the hideout's and the heists' programs too)
		var grp := _web_group()
		(func() -> void:
			_stagger = ShaderWarm.stagger(self, null, _drawn, grp)     # first-draw shader compiles spread over frames (scripts/shader_warm.gd)
			_staggered = true).call_deferred()
		_log_lights.call_deferred()
		_debug_hide.call_deferred()
		_web_decor_range.call_deferred(not _overhead)
	if web_lite and not _web_hidden("merge"):     # (?stats&hide=merge: without, to compare)
		_static_merge = StaticMerge.new()
		_static_merge.setup(self)
		add_child(_static_merge)


## Browser perf probe (?stats, game.gd's [geo] lines): which build step made each top-level node.
func _tag_builder(step: String) -> void:
	if not OS.has_feature("web"):
		return
	for c in get_children():
		if not c.has_meta("b"):
			c.set_meta("b", step)


## Each district's signature ambient detail (render only, desktop only: the browser and phones
## and Particle density Low get nothing). One MultiMesh of soft additive specks, placed once
## over the floor and animated wholly in the vertex shader, so it costs one draw and no CPU:
##   museum  warm dust motes drifting slowly through the lamp light
##   bank    cool, fine dust under the strip lights, barely moving
##   casino  chip-colour sparkles that wink on and off low in the room
##   docks   pale teal sea spray carried sideways on the night wind
const AMBIENCE := {
	"museum": {"col": Color(1.0, 0.82, 0.55), "k": 1.6, "size": 0.05, "y": [0.4, 2.6], "drift": Vector3(0.18, 0.12, 0.18), "speed": 0.25, "wink": 0.0, "wind": 0.0},
	"bank": {"col": Color(0.75, 0.88, 1.0), "k": 1.0, "size": 0.035, "y": [0.5, 2.5], "drift": Vector3(0.08, 0.06, 0.08), "speed": 0.18, "wink": 0.0, "wind": 0.0},
	"casino": {"col": Color(1.0, 0.75, 0.35), "k": 3.0, "size": 0.045, "y": [0.6, 1.7], "drift": Vector3(0.04, 0.03, 0.04), "speed": 0.3, "wink": 1.0, "wind": 0.0},
	"docks": {"col": Color(0.6, 0.95, 0.95), "k": 1.3, "size": 0.045, "y": [0.2, 1.8], "drift": Vector3(0.1, 0.08, 0.1), "speed": 0.4, "wink": 0.0, "wind": 0.6},
}
const _AMB_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 drift = vec3(0.1);
uniform float speed = 0.3;
uniform float size = 0.03;
uniform float wink = 0.0;
uniform float wind = 0.0;
uniform float span = 6.0;
varying float glow;
void vertex() {
	vec4 cd = INSTANCE_CUSTOM;              // x phase, y speed scale, z brightness
	float t = TIME * speed * (0.6 + 0.8 * cd.y) + cd.x * 6.2831;
	vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 off = vec3(sin(t), sin(t * 0.73 + 1.7), cos(t * 0.91)) * drift;
	off.x += wind * (mod(TIME * 0.35 * (0.7 + 0.6 * cd.y) + cd.x * span, span) - span * 0.5);
	vec3 p = base + off;
	glow = cd.z * mix(1.0, pow(max(0.0, sin(TIME * (2.0 + 3.0 * cd.y) + cd.x * 40.0)), 6.0), wink);
	if (wind > 0.0) {                      // fade at the ends of the gust so nothing pops
		float u = mod(TIME * 0.35 * (0.7 + 0.6 * cd.y) + cd.x * span, span) / span;
		glow *= smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.85, 1.0, u));
	}
	float cam_d = distance(p, INV_VIEW_MATRIX[3].xyz);
	glow *= smoothstep(0.8, 2.5, cam_d) * (1.0 - smoothstep(18.0, 26.0, cam_d));   // no bokeh blobs up close
	vec3 r = INV_VIEW_MATRIX[0].xyz;
	vec3 u2 = INV_VIEW_MATRIX[1].xyz;
	vec3 w = p + (r * VERTEX.x + u2 * VERTEX.y) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float a = (1.0 - smoothstep(0.0, 1.0, d));
	ALBEDO = COLOR.rgb * a * a * glow;
}
"""


func _build_ambience() -> void:
	var th: String = level.def.get("theme", "bank")
	if web_lite or OS.has_feature("web") or float(load("res://scripts/hud_fx.gd").density()) <= 0.0 or not AMBIENCE.has(th):
		return
	var spec: Dictionary = AMBIENCE[th]
	var cells: Array = []
	for y in level.h:
		for x in level.w:
			var c := Vector2i(x, y)
			if level.tile_at(c) == Level.FLOOR and (x * 7 + y * 13) % 2 == 0:
				cells.append(c)
	if cells.is_empty():
		return
	var n := clampi(cells.size() * 2, 32, 320)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	mm.mesh = q
	mm.instance_count = n
	var h := func(i: int, k: int) -> float:      # (no global RNG: never touch the sim's)
		return fposmod(sin(float(i) * 12.9898 + float(k) * 78.233) * 43758.5453, 1.0)
	var y0: float = spec["y"][0]
	var y1: float = spec["y"][1]
	for i in n:
		var c: Vector2i = cells[int(h.call(i, 1) * cells.size()) % cells.size()]
		var p := c3(c, lerpf(y0, y1, h.call(i, 2))) + Vector3(h.call(i, 3) - 0.5, 0, h.call(i, 4) - 0.5) * S * Level.TILE
		mm.set_instance_transform(i, Transform3D(Basis(), p))
		var col: Color = spec["col"]
		if th == "casino":                      # chip colours: gold, red, magenta, cream
			col = [Color(1.0, 0.78, 0.3), Color(1.0, 0.3, 0.3), Color(1.0, 0.4, 0.85), Color(1.0, 0.95, 0.85)][i % 4]
		mm.set_instance_color(i, col * float(spec["k"]))
		mm.set_instance_custom_data(i, Color(h.call(i, 5), h.call(i, 6), 0.6 + 0.4 * h.call(i, 7), 0))
	var sh := Shader.new()
	sh.code = _AMB_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("drift", spec["drift"])
	mat.set_shader_parameter("speed", spec["speed"])
	mat.set_shader_parameter("size", spec["size"])
	mat.set_shader_parameter("wink", spec["wink"])
	mat.set_shader_parameter("wind", spec["wind"])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Ambience"
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-5, -1, -5), Vector3(level.w * S * Level.TILE + 10, 6, level.h * S * Level.TILE + 10))
	add_child(mi)


## A browser perf probe's ?stats&hide=... names `what`.
static func _web_hidden(what: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--web-hide=") and what in a.get_slice("=", 1).split(","):
			return true
	return false


## Browser perf probing (?stats&hide=props,pools,...): hides whole groups of the level.
func _debug_hide() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--web-hide="):
			continue
		var want := a.get_slice("=", 1).split(",")
		for c in get_children():
			var kind := "props" if c.name == "Props" else ("pools" if c.name == "LampPools" else "")
			if c is MultiMeshInstance3D and kind == "":
				kind = "mm"
			elif c is MeshInstance3D and kind == "":
				kind = "mesh"
			elif kind == "" and c is Node3D:
				kind = "node"
			if kind in want:
				c.visible = false
		print("[stats] hidden: ", want)


## Browser console: how many lights the level built (per-pixel cost on integrated GPUs).
## Web lite: props and trim pieces stop drawing beyond WEB_DECOR_RANGE in first person (the
## browser build has no occlusion culling, so rooms behind walls drew every prop; each draw is
## slow through Chrome's Direct3D translation on built-in GPUs). Overhead views see everything.
const WEB_DECOR_RANGE := 22.0
## Web lite: wall signs stop drawing beyond this (loot's "$" marks at 0.6x).
const WEB_LABEL_RANGE := 16.0


func _web_decor_range(near_only: bool) -> void:
	if not web_lite:
		return
	# smooth mode (scripts/settings.gd, a slower device): props stop a quarter nearer (fewer draws)
	var gs := GameSettings.inst()
	var rng := WEB_DECOR_RANGE * (0.75 if gs != null and gs.smooth else 1.0)
	for g: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		var decor: bool = g.has_meta("web_decor") or (g.get_parent() != null and g.get_parent().name == "Props")
		if not decor or g.has_meta("detail_range") or g.has_meta("web_merged"):
			continue
		g.visibility_range_end = rng if near_only else 0.0
		g.visibility_range_end_margin = 2.0


func _log_lights() -> void:
	var n := {}
	for l in find_children("*", "Light3D", true, false):
		var k: String = l.get_class() + (" shadow" if l.shadow_enabled else "") + ("" if l.visible else " hidden")
		var o: Node = l.get_parent()
		while o != null and o != self and String(o.name).begins_with("@"):
			o = o.get_parent()
		var who := "heist" if o == null or o == self else String(o.name).left(18)
		n[k + " <" + who + ">"] = int(n.get(k + " <" + who + ">", 0)) + 1
	print("[lights] ", n)


# ---------------------------------------------------------------- shader warm-up
# Materials that first appear mid-heist (first-person mittens, smoke puffs, cuffs, hold
# rings, pings) are drawn once, a few pixels big, in front of the camera right after the
# level loads (behind the briefing card). Their shaders / pipelines compile then instead
# of on the frame the effect first shows. Forward+ mostly hides this with ubershaders;
# Compatibility (OpenGL) has none and hitched 50 ms on the first first-person frame.

var _warm: Node3D
var _warm_frames := 0


func _build_warmup() -> void:
	_warm = Node3D.new()
	_warm.name = "ShaderWarmup"
	add_child(_warm)
	var col := Color(0.6, 0.7, 0.8)
	var mitt := Cute.fp_mitt(col, 1.0)
	_warm.add_child(mitt)
	_add(Cute.torus(0.045, 0.075), Cute.pbr(Color(0.75, 0.77, 0.8), 0.25, 1.0), _warm, Vector3(0.3, 0, 0))
	_add(Cute.torus(0.36, 0.42), _glow(col, 2.5), _warm, Vector3(-0.3, 0, 0))
	_add(Cute.cyl(0.0, 0.4, 0.22), _glow(col, 3.0), _warm, Vector3(0, 0.3, 0))
	GadgetModels.warm(_warm)          # every gadget model and effect material (burst, ring, holo, arc, cable, smoke)
	for m in _warm.find_children("*", "GeometryInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the first-person view's own figure (scripts/game.gd _update_fp_arms): the mittens and the
	# belly, with your outfit, and the echoes' hologram shells (built on the first rewind)
	var look := Cosmetics.look_of("A")
	var fp := Node3D.new()
	fp.add_child(Cute.fp_mitt(col, -1.0, look))
	var belly := Cute.fp_belly(col, look)
	belly.position = Vector3(0, -0.3, 0)
	fp.add_child(belly)
	_warm.add_child(fp)
	_add(Cute.sphere(0.2), Cute.holo(col), _warm, Vector3(0.6, 0, 0))
	_add(Cute.sphere(0.2), Cute.holo_raw(col), _warm, Vector3(0.9, 0, 0))
	for m in _warm.find_children("*", "GeometryInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# (the browser's tour lights: the fill reaches only the mittens, the map's probe spot
		# everything but the gadgets; see _tour_step)
		m.layers = TOUR_BIT | (FILL_BIT if fp.is_ancestor_of(m) else 0)
	_warm.scale = Vector3.ONE * 0.02
	_warm_frames = 4


# ---------------------------------------------------------------- the browser's heist tour
# A shader variant is compiled the first time a material is drawn with a light setup (which
# omni / spot lights reach the mesh), and the browser's warm-up (scripts/shader_warm.gd) only
# draws what the briefing overview shows: the guards, cameras and loot under the unscouted
# fog are hidden, the wall signs are out of range, the guards' flashlights and the cameras'
# cones are off, your first-person mittens (lit by their own fill light) aren't built yet.
# Each of those then compiled on the frame it first showed in play: 100-700 ms frames on a
# phone without KHR_parallel_shader_compile (the page's prelink can't help there). So once
# the warm-up has every mesh back, still behind the curtain: the hidden and range-limited
# meshes as stand-ins at their place, the warm cluster in front of the camera (mittens,
# gadgets, holograms) under a fill light like the mittens' own, then a faint spot light over the
# whole map, as a flashlight or a camera cone reaches anything; a few new materials a frame
# (_tour_step). Render only, never the sim; the curtain stays up until it's done (ShaderWarm.hold).
const TOUR_HOLD := "heist_tour"
const TOUR_BIT := 1 << 17        # the warm cluster's render layer (no light of the map's reaches it)
const FILL_BIT := 1 << 18        # ...its mittens: the tour's fill light reaches only those
const TOUR_PROBE_BIT := 1 << 19  # (the tour only) the meshes the probe light reaches this frame
const TOUR_CAP := 6              # new material ids a tour frame starts with (then by frame time)
var _tour_k := -1                # tour frames drawn (-1: none)
var _tour_phase := ""            # "stand" (stand-ins appear), "probe", "shadow" (lit by the probe), "tail"
var _tour_todo: Array = []       # this phase's meshes still to do
var _tour_seen := {}             # this phase's material ids done
var _tour_lit: Array = []        # the meshes carrying TOUR_PROBE_BIT now
var _tour_cap := TOUR_CAP
var _tour_us := 0                # when the last tour frame ran
var _tour_base_ms := 1e9         # the shortest frame between two tour frames (the scene's own cost)
var _tour_copies: Array = []
var _tour_lights: Array = []     # [fill OmniLight3D, probe SpotLight3D]
var _tour_t0 := 0
var _stagger: ShaderWarm
var _staggered := false


func _tour_begin_build() -> void:
	_tour_end()
	_stagger = null
	_staggered = false
	if _web_group() != "heist":
		return
	_tour_k = 0
	ShaderWarm.hold(TOUR_HOLD, true)


## One tour frame. A material's first draw under a new light setup compiles (or, prelinked,
## links from the cache) its program on that frame: drawing every stand-in at once, or lighting
## the whole map with the probe in one frame, made 0.35-1 s frames behind the curtain (at 2x CPU)
## that stalled the page long enough to break up the briefing's music. So a few new materials a
## frame (TOUR_CAP, halved after a long frame, one more after a short one): the stand-ins appear
## in groups, then the probe reaches one group at a time (TOUR_PROBE_BIT on those meshes only;
## its shadow, when shadows are on, from that group only), then the same with its shadow.
func _tour_step() -> void:
	if _tour_k < 0 or not _staggered or not ShaderWarm.done(_stagger) or not _drawn():
		return
	var now := Time.get_ticks_usec()
	if _tour_k == 0:
		_tour_t0 = Time.get_ticks_msec()
		ShaderWarm.hold(TOUR_HOLD, true)     # (from now: a long warm-up before it doesn't use up the hold's time)
		_tour_stand_ins()
		_tour_phase = "stand"
		_tour_todo = _tour_copies.duplicate()
		_tour_seen = {}
		_tour_cap = TOUR_CAP
		_tour_base_ms = 1e9
	else:
		var ms := (now - _tour_us) / 1000.0
		_tour_base_ms = minf(_tour_base_ms, ms)
		if ms > _tour_base_ms + 120.0:
			_tour_cap = maxi(1, _tour_cap / 2)
		elif ms < _tour_base_ms + 45.0:
			_tour_cap = mini(_tour_cap + 1, 24)
	_tour_us = now
	for m in _tour_lit:
		if is_instance_valid(m):
			(m as GeometryInstance3D).layers &= ~TOUR_PROBE_BIT
	_tour_lit.clear()
	match _tour_phase:
		"stand":
			for m in _tour_take():
				(m as GeometryInstance3D).layers = int(m.get_meta("tour_layers", 1))
			if _tour_todo.is_empty():
				_tour_fill()
				_tour_probe()
				_tour_next("probe")
		"probe", "shadow":
			for m in _tour_take():
				(m as GeometryInstance3D).layers |= TOUR_PROBE_BIT
				_tour_lit.append(m)
			if _tour_todo.is_empty():
				if _tour_phase == "probe" and _tour_shadow_probe():
					_tour_next("shadow")
				else:
					_tour_phase = "tail"      # (one more frame: the last group's draw)
		_:
			_tour_phase = ""
	if not _tour_lights.is_empty() and _warm != null and is_instance_valid(_tour_lights[0]):
		(_tour_lights[0] as Node3D).global_position = _warm.global_position
	_tour_k += 1
	if _tour_phase == "":
		if "--web-stats" in OS.get_cmdline_user_args():
			print("[stats] heist tour done in %d ms, %d frames" % [Time.get_ticks_msec() - _tour_t0, _tour_k])
		_tour_end()


## The next phase: every mesh the probe should reach (the map, the stand-ins and your mittens;
## a held gadget is lit by the fill only), a group a frame.
func _tour_next(phase: String) -> void:
	_tour_phase = phase
	_tour_seen = {}
	_tour_todo.clear()
	for g in find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if gi.layers == 0 or gi is GPUParticles3D or gi is CPUParticles3D or not gi.is_visible_in_tree():
			continue
		if _warm != null and _warm.is_ancestor_of(gi) and (gi.layers & FILL_BIT) == 0:
			continue
		_tour_todo.append(gi)


## This frame's group from _tour_todo: meshes until _tour_cap new material ids (at least one).
func _tour_take() -> Array:
	var out: Array = []
	var fresh := 0
	while not _tour_todo.is_empty():
		var g = _tour_todo.back()
		if not is_instance_valid(g):
			_tour_todo.pop_back()
			continue
		var keys := ShaderWarm._keys(g as GeometryInstance3D)
		var n := 0
		for k in keys:
			if not _tour_seen.has(k):
				n += 1
		if not out.is_empty() and n > 0 and fresh + n > _tour_cap:
			break
		_tour_todo.pop_back()
		fresh += n
		for k in keys:
			_tour_seen[k] = true
		out.append(g)
	return out


func _tour_fill() -> void:
	var fill := OmniLight3D.new()      # (like the mittens' fill: game.gd _update_fp_arms)
	fill.name = "TourFill"
	fill.omni_range = 2.0
	fill.light_energy = 0.001
	fill.light_specular = 0.0
	fill.shadow_enabled = false
	fill.light_cull_mask = FILL_BIT
	add_child(fill)
	_tour_lights.append(fill)


## A faint spot from above the map reaching every mesh it is let reach (TOUR_PROBE_BIT), as a
## flashlight or a camera cone reaches anything.
func _tour_probe() -> void:
	var lo := c3(Vector2i(0, 0))
	var hi := c3(Vector2i(level.w - 1, level.h - 1))
	var cam_y := 0.0
	if game != null:
		for v in game.views:
			if v.active and v.cam != null and v.cam.is_inside_tree():
				cam_y = maxf(cam_y, v.cam.global_position.y)
	var top := maxf(cam_y + 4.0, 20.0)
	var probe := SpotLight3D.new()
	probe.name = "TourProbe"
	probe.position = Vector3((lo.x + hi.x) / 2.0, top, (lo.z + hi.z) / 2.0)
	probe.rotation.x = -PI / 2.0       # straight down
	probe.spot_angle = 89.0
	probe.spot_range = top + lo.distance_to(hi) + 4.0
	probe.light_energy = 0.001         # (never seen: only its variant counts)
	probe.light_specular = 0.0
	probe.shadow_enabled = false
	probe.light_cull_mask = TOUR_PROBE_BIT
	if "shadow_caster_mask" in probe:
		probe.set("shadow_caster_mask", TOUR_PROBE_BIT)     # (its shadow map: this frame's group only)
	add_child(probe)
	_tour_lights.append(probe)


## With shadows on (a computer's default, not an integrated GPU's or a phone's) the key lamps and
## the flashlights cast shadows in play, but the overview switches them off (set_overhead): every
## material's shadow-map pass and its shadowed-spot variant first compiled as play began, 0.4-6 s
## frames in Firefox (no KHR_parallel_shader_compile, so no prelink). So the probe sweeps the map
## a second time casting a shadow. False when shadows are off.
func _tour_shadow_probe() -> bool:
	if _tour_lights.size() < 2 or not is_instance_valid(_tour_lights[1]) or GameSettings.inst().get_i("shadows") <= 0:
		return false
	var probe := _tour_lights[1] as SpotLight3D
	probe.shadow_enabled = true
	probe.shadow_blur = 1.2      # (as the key lamps)
	return true


## The meshes the overview doesn't draw (hidden, or beyond their visibility range from up
## there): a copy each at its place, sharing its mesh and materials, drawn by no camera until
## its group's turn (its layers kept in the meta "tour_layers").
func _tour_stand_ins() -> void:
	for g in find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if gi.layers == 0 or gi is GPUParticles3D or gi is CPUParticles3D or (_warm != null and _warm.is_ancestor_of(gi)):
			continue
		if gi.is_visible_in_tree() and gi.visibility_range_end <= 0.0:
			continue
		var c := gi.duplicate(0) as GeometryInstance3D
		if c == null:
			continue
		for ch in c.get_children():
			c.remove_child(ch)
			ch.free()
		c.visible = true
		c.visibility_range_begin = 0.0
		c.visibility_range_end = 0.0
		c.set_meta("tour_layers", gi.layers)
		c.layers = 0
		add_child(c)
		c.global_transform = gi.global_transform
		_tour_copies.append(c)
	if "--web-stats" in OS.get_cmdline_user_args():
		print("[stats] heist tour: %d stand-ins" % _tour_copies.size())


func _tour_end() -> void:
	for m in _tour_lit:
		if is_instance_valid(m):
			(m as GeometryInstance3D).layers &= ~TOUR_PROBE_BIT
	_tour_lit.clear()
	_tour_todo.clear()
	_tour_phase = ""
	for c in _tour_copies + _tour_lights:
		if is_instance_valid(c):
			(c as Node).queue_free()
	_tour_copies.clear()
	_tour_lights.clear()
	if _tour_k >= 0:
		_tour_k = -1
		ShaderWarm.hold(TOUR_HOLD, false)


func _exit_tree() -> void:
	_tour_end()


## The browser's shader prelink group (packaging/web/shell.html): the title's map or a heist.
func _web_group() -> String:
	return "title" if game != null and game.get("title_map_build") == true else "heist"


## The browser's shader warm-up (scripts/shader_warm.gd) waits while no view draws the level.
func _drawn() -> bool:
	if game == null:
		return true
	for v in game.views:
		if v.active and v.vp.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			return true
	return false


func _update_warmup() -> void:
	if _warm == null:
		return
	var cam: Camera3D = null
	if game != null:
		for v in game.views:
			if v.active and v.cam != null and v.cam.is_inside_tree():
				cam = v.cam
	if cam == null:
		return
	if _warm_frames <= 0 and not ShaderWarm.busy():
		_warm.queue_free()
		_warm = null
		return
	_warm_frames -= 1
	var t := cam.global_transform
	_warm.global_position = t.origin - t.basis.z * 1.0 - t.basis.y * 0.3


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.008, 0.009, 0.014)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = theme.get("ambient", Color(0.55, 0.6, 0.72))
	env.ambient_light_energy = _play_ambient() * float(theme.get("amb_k", 1.0))
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = EXPOSURE * (COMPAT_EXPOSURE if Gfx.is_compatibility() else 1.0)
	# bloom: soft and wide on emissives (lamps, screens, lasers), nothing below ~1.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 1.0
	env.glow_bloom = 0.02
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 1.7      # a white hat right under a lamp must not bloom (emissives are 2+)
	env.glow_hdr_scale = 2.0
	env.set("glow_levels/3", 1.0)
	env.set("glow_levels/4", 0.3)
	env.set("glow_levels/5", 0.0)   # level 5 cost ~0.08 ms for a haze the volumetric fog already gives
	env.ssao_enabled = true
	env.ssao_intensity = 1.6
	env.ssao_radius = 0.9
	env.ssao_power = 1.6
	env.ssao_light_affect = 0.12
	# GI / reflections: only switched on by settings.gd (reflections, gi) at High / Ultra
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.12
	env.ssr_fade_out = 2.5
	env.ssr_depth_tolerance = 0.25
	env.ssil_radius = 3.0
	env.ssil_intensity = 0.9
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 3
	env.sdfgi_min_cell_size = 0.12
	env.sdfgi_energy = 0.8
	env.sdfgi_bounce_feedback = 0.4
	env.set_meta("look", true)
	# haze: volumetric fog (Forward+, High+) catches lamp cones, flashlights and moonlight
	# through the blinds; a cheap depth fog everywhere gives long halls their depth
	env.volumetric_fog_enabled = not Gfx.is_compatibility()   # Forward+ only
	env.volumetric_fog_density = FOG_PLAY
	env.volumetric_fog_albedo = Color(0.82, 0.84, 0.9)
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_length = 40.0
	env.volumetric_fog_ambient_inject = 0.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = DEPTH_FOG
	if web_lite:
		# browser: far halls fade fully into the haze by WEB_FAR - 2 m, and the first-person
		# camera stops at WEB_FAR (game.gd): long sightlines in dealt maps drew everything to
		# the far wall, past what reads at night anyway
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_depth_begin = WEB_FAR - 22.0
		env.fog_depth_end = WEB_FAR - 2.0
		env.fog_depth_curve = 1.0
		env.fog_density = _play_fog()
	env.fog_light_color = Color(0.06, 0.068, 0.088)   # far halls fade into blue-grey haze, not black
	env.fog_light_energy = 1.0
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.0
	env.adjustment_contrast = 1.0
	env.adjustment_color_correction = Look.lut(_grade_id(), Look.CALM)
	_look_state = Look.CALM
	_env_node = WorldEnvironment.new()
	_env_node.environment = env
	add_child(_env_node)

	# faint cool "moonlight" fill from above (no shadows: the lamps do the shadowing)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-62, 30, 0)
	sun.light_color = Color(0.62, 0.72, 1.0)
	sun.light_energy = 0.1
	sun.shadow_enabled = false
	add_child(sun)
	if theme.has("toy"):
		ArtKit.apply_env(env, sun, theme)


## The colour grade of this building (the toy-look districts have their own).
func _grade_id() -> String:
	return String(theme.get("grade", level.def.get("theme", "bank")))



var _overhead := false
var _overhead_on := false     # the last set_overhead (also in headless runs)
var _plinth: Node3D           # toy look: the diorama plinth (overview / title only)
var _shadowed: Array = []     # lights that cast shadows in play (switched off in the overview)


func set_overhead(on: bool) -> void:
	_overhead_on = on
	if _plinth != null:
		_plinth.visible = on
	if _env_node == null:
		return
	var env := _env_node.environment
	env.volumetric_fog_density = lerpf(env.volumetric_fog_density, 0.0008 if on else FOG_PLAY, 0.1)
	env.fog_density = lerpf(env.fog_density, 0.0 if on else _play_fog(), 0.1)
	env.ambient_light_energy = lerpf(env.ambient_light_energy, 1.0 if on else _play_ambient() * float(theme.get("amb_k", 1.0)), 0.1)
	# the briefing overview sees the whole map from high up: shadow maps (5 lamps + every
	# flashlight re-rendering every prop in range) cost the most there and read the least
	if on != _overhead and DisplayServer.get_name() != "headless":
		_overhead = on
		_web_decor_range(not on)
		if _shadowed.is_empty():
			for l in find_children("*", "Light3D", true, false):
				if l.shadow_enabled and not l is DirectionalLight3D:
					_shadowed.append(l)
		for l in _shadowed:
			if is_instance_valid(l):
				l.shadow_enabled = not on


func _build_geometry() -> void:
	var floor_cells: Array = []
	var carpet_cells: Array = []
	var wall_cells: Array = []
	var chasm_cells: Array = []
	for y in level.h:
		for x in level.w:
			var c := Vector2i(x, y)
			match level.grid[y][x]:
				Level.FLOOR:
					var open := true
					for dy in [-1, 0, 1]:
						for dx in [-1, 0, 1]:
							if level.tile_at(c + Vector2i(dx, dy)) != Level.FLOOR:
								open = false
					if open:
						carpet_cells.append(c)
					else:
						floor_cells.append(c)
				Level.WALL:
					if not _prop_block(c):
						wall_cells.append(c)
				Level.CHASM: chasm_cells.append(c)
	_batch = PropBatch.new()
	var furniture := _find_furniture()
	wall_cells = wall_cells.filter(func(c): return not _furn.has(c))

	# contact-shadow map for the floors (FLOOR_SHADER occ_map): one texel per cell, 1 = wall
	# the strongroom (dealt jobs): steel tread plate behind the vault door
	var vault := _vault_cells()
	if not vault.is_empty():
		var vs := {}
		for c in vault:
			vs[c] = true
		floor_cells = floor_cells.filter(func(c): return not vs.has(c))
		carpet_cells = carpet_cells.filter(func(c): return not vs.has(c))
	var occ := Image.create(level.w, level.h, false, Image.FORMAT_L8)
	for y in level.h:
		for x in level.w:
			if level.grid[y][x] == Level.WALL:
				occ.set_pixel(x, y, Color.WHITE)
	var occ_tex := ImageTexture.create_from_image(occ)
	var toy: Dictionary = theme.get("toy", {})
	var fm := _shader_mat(ArtKit.FLOOR if not toy.is_empty() else FLOOR_SHADER)
	for m in [fm]:
		m.set_shader_parameter("occ_map", occ_tex)
		m.set_shader_parameter("occ_size", Vector2(level.w, level.h))
		m.set_shader_parameter("occ_k", OCC_K)
	fm.set_shader_parameter("col_a", theme["floor"][0])
	fm.set_shader_parameter("col_b", theme["floor"][1])
	fm.set_shader_parameter("mode", theme["floor_mode"])
	fm.set_shader_parameter("grime", 1.0)
	if toy.is_empty():
		_bind_floor(fm, theme["tex"]["floor"])
	else:
		fm.set_shader_parameter("line_col", toy["line"])
		fm.set_shader_parameter("pattern", int(toy.get("floor", 0)))
		fm.set_shader_parameter("inset_col", toy.get("inset", Color(0.1, 0.25, 0.2)))
	_multimesh(_box(Vector3(2, 0.1, 2)), fm, floor_cells, -0.05)
	var cm := _shader_mat(ArtKit.FLOOR if not toy.is_empty() else FLOOR_SHADER)
	cm.set_shader_parameter("occ_map", occ_tex)
	cm.set_shader_parameter("occ_size", Vector2(level.w, level.h))
	cm.set_shader_parameter("occ_k", OCC_K)
	cm.set_shader_parameter("col_a", theme["carpet"][0])
	cm.set_shader_parameter("col_b", theme["carpet"][1])
	cm.set_shader_parameter("mode", theme["carpet_mode"])
	cm.set_shader_parameter("grime", 0.6)
	if toy.is_empty():
		_bind_floor(cm, theme["tex"]["carpet"])
	else:
		cm.set_shader_parameter("line_k", 0.0)
		cm.set_shader_parameter("pattern", int(toy.get("carpet", 0)))
		cm.set_shader_parameter("inset_col", toy.get("thread", toy["line"]))
	_multimesh(_box(Vector3(2, 0.1, 2)), cm, carpet_cells, -0.045)
	if not vault.is_empty():
		var vm := _shader_mat(FLOOR_SHADER)
		vm.set_shader_parameter("occ_map", occ_tex)
		vm.set_shader_parameter("occ_size", Vector2(level.w, level.h))
		vm.set_shader_parameter("occ_k", OCC_K)
		vm.set_shader_parameter("col_a", Color(0.42, 0.44, 0.47))
		vm.set_shader_parameter("col_b", Color(0.34, 0.35, 0.37))
		vm.set_shader_parameter("mode", 1)
		vm.set_shader_parameter("grime", 0.5)
		vm.set_shader_parameter("metal", 0.75)
		_bind_floor(vm, ["plate", 0.9, 0.9, 0.7, 0.0])
		_multimesh(_box(Vector3(2, 0.1, 2)), vm, vault, -0.05)

	var wm := _shader_mat(WALL_SHADER)
	_wall_mat = wm
	wm.set_shader_parameter("wain", theme["wain"])
	wm.set_shader_parameter("paper", theme["paper"][0])
	wm.set_shader_parameter("paper2", theme["paper"][1])
	wm.set_shader_parameter("trim", theme["trim"])
	wm.set_shader_parameter("top_col", theme["top"])
	wm.set_shader_parameter("wall_h", WALL_H)
	wm.set_shader_parameter("mode", theme.get("wall_mode", 0))
	wm.set_shader_parameter("bounce", float(theme.get("bounce", WALL_BOUNCE)))
	wm.set_shader_parameter("bounce_col", theme["light"])
	Look.bind(wm, theme["tex"]["lo"][0], "lo_")
	wm.set_shader_parameter("lo_scale", theme["tex"]["lo"][1])
	Look.bind(wm, theme["tex"]["up"][0], "up_")
	wm.set_shader_parameter("up_scale", theme["tex"]["up"][1])
	if not toy.is_empty():
		wm = _shader_mat(ArtKit.WALL)
		_wall_mat = wm
		wm.set_shader_parameter("lo_col", theme["wain"])
		wm.set_shader_parameter("up_col", theme["paper"][0])
		wm.set_shader_parameter("up_col2", theme["paper"][1])
		wm.set_shader_parameter("skirt_col", toy["skirt"])
		wm.set_shader_parameter("lo_mode", int(toy.get("lo", 0)))
		wm.set_shader_parameter("up_mode", int(toy.get("up", 0)))
		wm.set_shader_parameter("trim_col", theme["trim"])
		wm.set_shader_parameter("top_col", theme["top"])
		wm.set_shader_parameter("wall_h", WALL_H)
		wm.set_shader_parameter("bounce", float(theme.get("bounce", WALL_BOUNCE)))
		wm.set_shader_parameter("bounce_col", theme["light"])
	_multimesh(_box(Vector3(2, WALL_H, 2)), wm, wall_cells, WALL_H / 2.0)
	if not toy.is_empty():
		ArtKit.build_kit(self, wall_cells, theme)
		_plinth = ArtKit.build_plinth(self, theme)
		_plinth.visible = _overhead_on
	_build_occluder(wall_cells)

	_ceiling_root = Node3D.new()
	add_child(_ceiling_root)
	var ceil_m := _shader_mat(CEIL_SHADER)
	ceil_m.set_shader_parameter("col", theme["ceiling"])
	ceil_m.set_shader_parameter("mode", theme.get("ceil_mode", 0))
	Look.bind(ceil_m, theme["tex"]["ceil"][0])
	ceil_m.set_shader_parameter("tex_scale", theme["tex"]["ceil"][1])
	if web_lite:
		# tiles of WEB_CHUNK cells (see _multimesh): the one map-wide slab took every light in range
		var n := WEB_CHUNK
		for ty in ceili(level.h / float(n)):
			for tx in ceili(level.w / float(n)):
				var w := mini(n, level.w - tx * n)
				var hh := mini(n, level.h - ty * n)
				var piece := _add(_box(Vector3(w * 2.0, 0.1, hh * 2.0)), ceil_m, _ceiling_root,
					Vector3((tx * n + w * 0.5) * 2.0, WALL_H + 0.05, (ty * n + hh * 0.5) * 2.0))
				piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		var ceil := _add(_box(Vector3(level.w * 2.0, 0.1, level.h * 2.0)), ceil_m,
			_ceiling_root, center3() + Vector3(0, WALL_H + 0.05, 0))
		ceil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# recessed ceiling panels (one MultiMesh) over fewer, stronger lights: pools of
	# light with real darkness between them. Only a few key lights cast shadows.
	var lamp_cells: Array = []
	# the big dealt maps (scripts/levelgen.gd) space them out: about as many lamps as the
	# biggest hand-made heist, so light culling stays within the frame budget
	for grid in [Vector3i(6, 4, 3), Vector3i(7, 5, 3), Vector3i(8, 5, 4), Vector3i(9, 6, 4)]:
		lamp_cells = []
		for c in floor_cells + carpet_cells:
			if c.x % grid.x == grid.z and c.y % grid.y == 1:
				lamp_cells.append(c)
		if lamp_cells.size() <= MAX_LAMPS:
			break
	# a lamp in front of a wing's or the vault's sign hid it: one tile to the side instead
	var gen0: Dictionary = level.def.get("gen", {})
	if gen0.has("spine"):
		var sy: int = gen0["spine"][2]
		for i in lamp_cells.size():
			var lc: Vector2i = lamp_cells[i]
			for dy in ([] if lc.y != sy else [2, -2, 1, -1]):
				var to: Vector2i = lc + Vector2i(0, dy)
				if level.tile_at(to) == Level.FLOOR and not lamp_cells.has(to) and not level._door_at.has(to):
					lamp_cells[i] = to
					break
	lamp_cells.sort_custom(func(a, b): return a.y * 1000 + a.x < b.y * 1000 + b.x)
	var key := {}
	if not lamp_cells.is_empty():
		var n := mini(KEY_SHADOWS, lamp_cells.size())
		for i in n:
			key[lamp_cells[int((i + 0.5) * lamp_cells.size() / n)]] = true
	var panel := MultiMesh.new()
	panel.transform_format = MultiMesh.TRANSFORM_3D
	panel.mesh = _box(Vector3(0.9, 0.04, 0.42))
	if toy.has("lamp") and ArtKit.lamp_mesh(toy["lamp"]) != null:
		panel.mesh = ArtKit.lamp_mesh(toy["lamp"])
	panel.instance_count = lamp_cells.size()
	for i in lamp_cells.size():
		var c: Vector2i = lamp_cells[i]
		panel.set_instance_transform(i, Transform3D(Basis(), c3(c, WALL_H - (float(toy.get("lamp_y", 0.3)) if toy.has("lamp") else 0.02))))
		if web_lite:
			continue
		var l := SpotLight3D.new()
		l.position = c3(c, WALL_H - 0.12)
		l.rotation.x = -PI / 2
		l.light_color = theme["light"]
		l.light_energy = LAMP_ENERGY
		l.spot_range = 5.2      # lamp 2.2 m up, 40 deg half-cone: 5.2 m reaches the pool edge (7 m cost ~0.2 ms more)
		l.spot_angle = 86.0
		l.spot_attenuation = 0.5     # flatter falloff: a hat 0.9 m under the lamp stays readable
		l.spot_angle_attenuation = 1.1
		l.light_specular = 0.5
		l.light_volumetric_fog_energy = 0.7
		add_child(l)
		_lamps.append(l)
		if key.has(c):
			l.shadow_enabled = true
			l.shadow_blur = 1.2
			l.light_size = 0.12
			l.shadow_normal_bias = 1.2
	_panel_mat = StandardMaterial3D.new()
	_panel_mat.albedo_color = theme["light"].darkened(0.3)
	_panel_mat.emission_enabled = true
	_panel_mat.emission = theme["light"]
	_panel_mat.emission_energy_multiplier = 2.4
	var pmi := MultiMeshInstance3D.new()
	pmi.multimesh = panel
	pmi.material_override = _panel_mat
	pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ceiling_root.add_child(pmi)
	if web_lite and not lamp_cells.is_empty():
		_build_pools(lamp_cells)
	if not toy.is_empty():
		ArtKit.build_ceiling(self, lamp_cells, theme, _ceiling_root)
	_build_beacons(lamp_cells, key)
	_build_windows()
	_build_ceiling_details(lamp_cells, floor_cells + carpet_cells)
	_build_furniture(furniture)

	if not chasm_cells.is_empty():
		# the walls step down from lit concrete to black, with light bands on the way: flat dark
		# walls read as more floor. A low chain of posts marks the drop.
		var bands: Array = [[0.45, _mat(Color(0.34, 0.33, 0.34), 0.9)], [1.2, _mat(Color(0.2, 0.2, 0.24), 0.9)], [7.4, _mat(Color(0.07, 0.08, 0.13), 0.9)]]
		var post := _mat(Color(0.95, 0.72, 0.12), 0.6)
		var rope := _mat(Color(0.14, 0.14, 0.16), 0.8)
		var ledge_mat := _glow(Color(1.0, 0.6, 0.2), 1.2)
		var abyss := _glow(Color(0.25, 0.45, 1.0), 1.4)
		for c in chasm_cells:
			_add(_box(Vector3(2, 0.1, 2)), abyss, self, c3(c, -9.0))
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if level.tile_at(c + d) != Level.CHASM:
					var wpos := c3(c, -4.5) + Vector3(d.x, 0, d.y) * 0.98
					var top := 0.0
					for bn in bands:
						var bs := Vector3(0.1, bn[0], 2) if d.x != 0 else Vector3(2, bn[0], 0.1)
						_add(_box(bs), bn[1], self, Vector3(wpos.x, top - bn[0] / 2.0, wpos.z))
						top -= bn[0]
					if level.tile_at(c + d) == Level.FLOOR:
						var out := Vector3(d.x, 0, d.y)
						var side := Vector3(-d.y, 0, d.x)
						for e in [-0.5, 0.5]:
							_add(Cute.cyl(0.035, 0.42), post, self, c3(c + d, 0.21) - out * 0.9 + side * e)
						var rs := Vector3(0.03, 0.03, 2) if d.x != 0 else Vector3(2, 0.03, 0.03)
						_add(_box(rs), rope, self, c3(c + d, 0.38) - out * 0.9)
					for k in 2:
						var ls := Vector3(0.04, 0.05, 1.8) if d.x != 0 else Vector3(1.8, 0.05, 0.04)
						_add(_box(ls), ledge_mat, self, Vector3(wpos.x, -0.8 - k * 2.0, wpos.z) - Vector3(d.x, 0, d.y) * 0.07)
			if c.x % 3 == 0 and level.tile_at(c + Vector2i(0, -1)) != Level.CHASM:
				var gl := _light(self, c3(c, -5.0) + Vector3(0, 0, 2), Color(0.35, 0.55, 1.0), 0.8, 7.0)
				gl.light_volumetric_fog_energy = 0.05
		var stripe := _glow(Color(1.0, 0.75, 0.1), 0.8)
		var dark := _mat(Color(0.08, 0.08, 0.08))
		for c in chasm_cells:
			for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
				var n: Vector2i = c + d
				if level.tile_at(n) == Level.FLOOR:
					for k in 4:
						var size := Vector3(0.14, 0.02, 0.4) if d.x != 0 else Vector3(0.4, 0.02, 0.14)
						var along := Vector3(0, 0, -0.75 + k * 0.5) if d.x != 0 else Vector3(-0.75 + k * 0.5, 0, 0)
						_add(_box(size), stripe if k % 2 == 0 else dark, self, c3(n, 0.012) - Vector3(d.x, 0, d.y) * 0.9 + along)

	_build_exits()


## The way out: a dark mat with a lit green edge round the whole exit strip, a soft green
## wash, and one EXIT sign over the middle of each strip (not one per cell).
func _build_exits() -> void:
	var exits := {}
	for c in level.exit_cells:
		exits[c] = true
	var mat := Cute.pbr(Gfx.GOOD.darkened(0.82), 0.7)
	var edge := _glow(Gfx.GOOD, 2.2)
	var seen := {}
	for c0 in level.exit_cells:
		if seen.has(c0):
			continue
		var group: Array = [c0]
		seen[c0] = true
		var i := 0
		while i < group.size():
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = group[i] + d
				if exits.has(n) and not seen.has(n):
					seen[n] = true
					group.append(n)
			i += 1
		var mid := Vector3.ZERO
		for c in group:
			mid += c3(c)
			_add(_box(Vector3(2.0, 0.03, 2.0)), mat, self, c3(c, 0.015))
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if exits.has(c + d):
					continue
				var size := Vector3(0.06, 0.035, 1.9) if d.x != 0 else Vector3(1.9, 0.035, 0.06)
				_add(_box(size), edge, self, c3(c, 0.02) + Vector3(d.x, 0, d.y) * 0.9)
		mid /= group.size()
		_light(self, mid + Vector3(0, 1.4, 0), Gfx.GOOD, 2.2, 5.5)
		if level.rush and group.size() > 2:
			_build_van(mid, 1.0 if mid.x < level.w * S * Level.TILE * 0.5 else -1.0)
		# a lit EXIT box hung from the ceiling on two rods over the middle of the strip, lettered
		# on both faces, depth-tested like any fixture (no billboard text through the walls)
		var lo := Vector2i(1 << 20, 1 << 20)
		var hi := -lo
		for c in group:
			lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
			hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
		var sign := Node3D.new()
		sign.position = mid + Vector3(0, WALL_H - 0.42, 0)
		if hi.y - lo.y > hi.x - lo.x:
			sign.rotation.y = PI * 0.5         # a strip along z: the faces look along x
		add_child(sign)
		_add(_box(Vector3(0.78, 0.26, 0.07)), Cute.pbr(Color(0.06, 0.08, 0.07), 0.5, 0.3), sign, Vector3.ZERO)
		var face := _glow(Color(0.08, 0.7, 0.28), 1.8)
		for side in [-1.0, 1.0]:
			_add(_box(Vector3(0.7, 0.19, 0.005)), face, sign, Vector3(0, 0, 0.036 * side))
			var t := _label("EXIT", 96, Color(0.92, 1.0, 0.94), sign, Vector3(0, -0.005, 0.04 * side), false)
			t.pixel_size = 0.0016
			t.outline_size = 0
			t.rotation.y = 0.0 if side > 0.0 else PI
			t.shaded = false
			t.double_sided = false
		for rx in [-0.3, 0.3]:
			_add(_box(Vector3(0.015, 0.3, 0.015)), Cute.pbr(Color(0.2, 0.2, 0.22), 0.4, 0.8), sign, Vector3(rx, 0.28, 0))
		var ec: Vector2i = group[group.size() / 2]
		_fogables.append([sign, func(): return ec])


## The Rush: the getaway van, backed up to the way out with its doors open, so "into the van" is a
## thing you can see from across the hall. Render only; side: +1 = it looks east, into the building.
func _build_van(mid: Vector3, side: float) -> void:
	var van := Node3D.new()
	van.position = mid - Vector3(side * S * Level.TILE * 0.5, 0, 0)
	van.rotation.y = 0.0 if side > 0.0 else PI
	add_child(van)
	var paint := Cute.pbr(Color(0.9, 0.86, 0.74), 0.35, 0.1)
	var stripe := Cute.pbr(Gfx.GOLD.darkened(0.08), 0.4, 0.1)
	var dark := Cute.pbr(Color(0.07, 0.07, 0.09), 0.6, 0.2)
	var steel := Cute.pbr(Color(0.62, 0.64, 0.68), 0.35, 0.7)
	var warm := _glow(Color(1.0, 0.72, 0.38), 0.55)
	# the body round the opening
	_add(_box(Vector3(0.5, 0.26, 2.9)), paint, van, Vector3(0.25, 1.92, 0))
	for z in [-1.34, 1.34]:
		_add(_box(Vector3(0.5, 1.6, 0.24)), paint, van, Vector3(0.25, 1.2, z))
		_add(_box(Vector3(0.02, 0.22, 0.13)), _glow(Color(1.0, 0.16, 0.12), 1.6), van, Vector3(0.505, 0.72, z))
		_add(_box(Vector3(0.02, 0.1, 0.13)), _glow(Color(1.0, 0.6, 0.15), 1.2), van, Vector3(0.505, 0.9, z))
		var wheel := _add(Cute.cyl(0.27, 0.26), dark, van, Vector3(0.36, 0.27, z * 0.78))
		wheel.rotation.x = PI / 2
	_add(_box(Vector3(0.56, 0.22, 2.92)), paint, van, Vector3(0.28, 0.5, 0))
	_add(_box(Vector3(0.16, 0.13, 3.0)), steel, van, Vector3(0.56, 0.36, 0))
	# inside: a warm lit back wall, a shelf and what you came for
	_add(_box(Vector3(0.04, 1.2, 2.45)), Cute.pbr(Color(0.36, 0.22, 0.13), 0.7), van, Vector3(0.05, 1.2, 0))      # planks (a glowing sheet filled the whole view up close)
	for i in 7:
		_add(_box(Vector3(0.02, 1.2, 0.3)), Cute.pbr(Color(0.47, 0.3, 0.18) if i % 2 == 0 else Color(0.42, 0.26, 0.155), 0.65), van, Vector3(0.075, 1.2, (i - 3) * 0.345))
	_add(_box(Vector3(0.05, 0.05, 1.5)), warm, van, Vector3(0.14, 1.75, 0))      # the strip light
	_add(_box(Vector3(0.42, 0.04, 2.44)), steel, van, Vector3(0.25, 0.63, 0))
	_add(_box(Vector3(0.24, 0.04, 2.44)), steel, van, Vector3(0.17, 1.28, 0))
	for b in [[-0.85, 0.2, 0.25], [-0.42, 0.24, 0.5], [0.95, 0.2, 0.75]]:
		var sack := _add(Cute.sphere(b[1]), Cute.pbr(Color(0.62, 0.46, 0.3), 0.9), van, Vector3(0.26, 0.64 + b[1] * 0.9, b[0]))
		sack.scale = Vector3(0.85, 1.0, 1.0)
		var knot := _add(Cute.cyl(b[1] * 0.28, 0.1), Cute.pbr(Color(0.5, 0.36, 0.22), 0.9), van, Vector3(0.26, 0.66 + b[1] * 1.9, b[0]))
		_van_loot.append([sack, b[2]])
		_van_loot.append([knot, b[2]])
	# gold bars stacked up in the middle as the crew brings them in
	var bar := _glow(Color(1.0, 0.76, 0.22), 0.35)
	for i in 12:
		var row: int = [0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2][i]
		var col: int = i - [0, 5, 9][row]
		var g := _add(_box(Vector3(0.3, 0.085, 0.17)), bar, van, Vector3(0.27, 0.695 + row * 0.09, -0.16 + col * 0.19 + row * 0.095))
		_van_loot.append([g, (i + 0.5) / 12.0])
	for i in 3:
		_add(_box(Vector3(0.2, 0.17, 0.3)), Cute.pbr(Color(0.35, 0.42, 0.55), 0.6), van, Vector3(0.18, 1.39, -0.8 + i * 0.52))
	# the two doors, folded right back against the wall
	for z in [-1.0, 1.0]:
		_add(_box(Vector3(0.09, 1.55, 1.28)), paint, van, Vector3(0.5, 1.2, z * 2.14))
		_add(_box(Vector3(0.012, 0.12, 1.2)), stripe, van, Vector3(0.55, 0.86, z * 2.14))
		_add(_box(Vector3(0.02, 0.46, 0.86)), Cute.pbr(Color(0.2, 0.28, 0.36), 0.1, 0.3), van, Vector3(0.55, 1.5, z * 2.14))
		_add(_box(Vector3(0.05, 0.05, 0.2)), steel, van, Vector3(0.57, 1.06, z * 2.62))
	var plate := _label("GETAWAY", 64, Color(0.1, 0.12, 0.2), van, Vector3(0.575, 0.5, 0), false)
	_add(_box(Vector3(0.01, 0.15, 0.62)), Cute.pbr(Color(0.95, 0.93, 0.85), 0.5), van, Vector3(0.564, 0.5, 0))
	plate.pixel_size = 0.0019
	plate.outline_size = 0
	plate.rotation.y = PI / 2
	plate.double_sided = false
	_light(van, Vector3(0.9, 1.3, 0), Color(1.0, 0.72, 0.4), 1.3, 3.2)


## Dealt jobs: a runner carpet down the spine from the lobby to the vault hall, chevrons
## pointing at the vault, and a wing letter over every gate, so the way in reads at a glance
## (entry, wing B, C..., vault; the green EXIT is behind you). Static: two MultiMeshes.
func _build_flow() -> void:
	var gen: Dictionary = level.def.get("gen", {})
	if not gen.has("spine"):
		return
	var sp: Array = gen["spine"]
	var y: int = sp[2]
	var cells: Array = []
	var chev: Array = []
	for x in range(int(sp[0]), int(sp[1]) + 1):
		var c := Vector2i(x, y)
		if level.tile_at(c) != Level.FLOOR or _special.has(c) or level._door_at.has(c):
			continue
		cells.append(c)
		if x % 6 == 0:
			chev.append(c)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _box(Vector3(2.0, 0.012, 1.1))
	mm.instance_count = cells.size()
	for i in cells.size():
		mm.set_instance_transform(i, Transform3D(Basis(), c3(cells[i], 0.01)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat((theme["carpet"][0] as Color).lerp(theme["trim"], 0.15), 0.95)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var cm := MultiMesh.new()
	cm.transform_format = MultiMesh.TRANSFORM_3D
	cm.mesh = _box(Vector3(0.6, 0.014, 0.12))
	cm.instance_count = chev.size() * 2
	for i in chev.size():
		for k in 2:
			var b := Basis(Vector3.UP, 0.75 if k == 0 else -0.75)
			cm.set_instance_transform(i * 2 + k, Transform3D(b, c3(chev[i], 0.018) + Vector3(0, 0, -0.2 if k == 0 else 0.2)))
	var ci := MultiMeshInstance3D.new()
	ci.multimesh = cm
	ci.material_override = _mat(theme["trim"], 0.4, 0.5)
	ci.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ci)
	var gx: Array = gen.get("gate_x", [])
	for i in gx.size():
		var gate := Vector2i(int(gx[i]), y)
		var l := _label("WING %s" % char(66 + i), 40, (theme["trim"] as Color).lightened(0.2), self,
			c3(gate, WALL_H - 0.25) - Vector3(1.05, 0, 0), false)
		l.rotation.y = -PI * 0.5
		l.pixel_size = 0.006
		l.double_sided = false      # (from behind it read mirrored: the wing you go back to instead)
		var bk := _label("WING %s" % char(65 + i), 40, (theme["trim"] as Color).lightened(0.2), self,
			c3(gate, WALL_H - 0.25) + Vector3(1.05, 0, 0), false)
		bk.rotation.y = PI * 0.5
		bk.pixel_size = 0.006
		bk.double_sided = false
		var gc: Vector2i = gate
		_fogables.append([l, func(): return gc])
		_fogables.append([bk, func(): return gc])


## Floor cells behind a dealt job's vault door (the strongroom), or [] (hand-made heists,
## or when the flood fill escapes into the rest of the building).
func _vault_cells() -> Array:
	var gen: Dictionary = level.def.get("gen", {})
	if not gen.has("vault_door"):
		return []
	var vd: Vector2i = gen["vault_door"]
	for start in [vd + Vector2i(1, 0), vd + Vector2i(-1, 0), vd + Vector2i(0, 1), vd + Vector2i(0, -1)]:
		if level.tile_at(start) != Level.FLOOR:
			continue
		var seen := {start: true, vd: true}
		var out: Array = [start]
		var i := 0
		while i < out.size() and out.size() <= 120:
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = out[i] + d
				if not seen.has(n) and level.tile_at(n) == Level.FLOOR and not level._door_at.has(n):
					seen[n] = true
					out.append(n)
			i += 1
		if out.size() <= 120 and (gen.get("safe", Vector2i(-1, -1)) in out or out.size() <= 60):
			return out
	return []


## Floor texture spec: [Look.TEX_SETS id, repeats per metre, scan detail, roughness x, roughness +].
func _bind_floor(m: ShaderMaterial, spec: Array) -> void:
	Look.bind(m, spec[0])
	m.set_shader_parameter("tex_scale", spec[1])
	m.set_shader_parameter("tex_k", spec[2])
	m.set_shader_parameter("rough_mul", spec[3])
	m.set_shader_parameter("rough_add", spec[4])


## Occlusion culling (render only; rendering/occlusion_culling/use_occlusion_culling): the
## wall blocks as one ArrayOccluder3D, merged into rectangles, a hair inside the drawn walls.
## Bodies, guards, props and lamps behind a wall skip their draws (and their depth / shadow
## passes): a long corridor view of a Legend map held ~1900 instances, most of them far
## behind walls.
func _build_occluder(cells: Array) -> void:
	if cells.is_empty():
		return
	var solid := {}
	for c in cells:
		solid[c] = true
	var used := {}
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	const E := 0.04
	for y in level.h:
		for x in level.w:
			var c := Vector2i(x, y)
			if not solid.has(c) or used.has(c):
				continue
			var w := 1
			while solid.has(Vector2i(x + w, y)) and not used.has(Vector2i(x + w, y)):
				w += 1
			var h := 1
			var grow := true
			while grow:
				for k in w:
					var cc := Vector2i(x + k, y + h)
					if not solid.has(cc) or used.has(cc):
						grow = false
						break
				if grow:
					h += 1
			for dy in h:
				for dx in w:
					used[Vector2i(x + dx, y + dy)] = true
			var a := Vector3(x * 2.0 + E, 0.0, y * 2.0 + E)
			var b := Vector3((x + w) * 2.0 - E, WALL_H - 0.05, (y + h) * 2.0 - E)
			var o := verts.size()
			for k in 8:
				verts.append(Vector3(b.x if k & 1 else a.x, b.y if k & 2 else a.y, b.z if k & 4 else a.z))
			for q in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
				idx.append_array([o + q[0], o + q[1], o + q[2], o + q[0], o + q[2], o + q[3]])
	var occ := ArrayOccluder3D.new()
	occ.set_arrays(verts, idx)
	var oi := OccluderInstance3D.new()
	oi.name = "WallOccluder"
	oi.occluder = occ
	add_child(oi)


## Web lite: floors and walls are built as WEB_CHUNK x WEB_CHUNK cell pieces. The
## Compatibility renderer lights each object with its nearest few lights, so one map-wide
## MultiMesh took up to 8 lights in every pixel, and lights far away were dropped.
const WEB_CHUNK := 12


func _multimesh(mesh: Mesh, mat: Material, cells: Array, y: float) -> void:
	if cells.is_empty():
		return
	if web_lite and cells.size() > WEB_CHUNK * 2:
		var parts := {}
		for c: Vector2i in cells:
			var k := Vector2i(floori(c.x / float(WEB_CHUNK)), floori(c.y / float(WEB_CHUNK)))
			if not parts.has(k):
				parts[k] = []
			parts[k].append(c)
		for k in parts:
			_multimesh_one(mesh, mat, parts[k], y)
		return
	_multimesh_one(mesh, mat, cells, y)


func _multimesh_one(mesh: Mesh, mat: Material, cells: Array, y: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = cells.size()
	for i in cells.size():
		mm.set_instance_transform(i, Transform3D(Basis(), c3(cells[i], y)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)


# ---------------------------------------------------------------- cinematic look (render only)
# Moonlight through blinds on the outer walls, alarm beacons, reflection probes, the colour
# grade per alarm state and the camera post layer. Nothing here is read by the simulation.

## Laser beam: a white-hot core in a soft red halo (additive, so it blooms), flickering,
## with haze motes drifting along it.
const LASER_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform vec3 col : source_color = vec3(1.0, 0.08, 0.08);
uniform float seed = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float edge = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float core = pow(edge, 14.0);
	float halo = pow(edge, 2.0);
	float flick = 0.88 + 0.12 * sin(TIME * 61.0 + seed * 13.0) * sin(TIME * 23.0 + lp.y * 3.0);
	float motes = 0.65 + 0.35 * sin(lp.y * 37.0 - TIME * 2.5 + seed) * sin(lp.y * 11.0 + TIME * 1.3);
	ALBEDO = (col * halo * 0.9 * motes + mix(col, vec3(1.0, 0.85, 0.8), 0.55) * core * 3.0) * flick;
}
"""

const WINDOW_SHADER := """
shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec3 sky_top : source_color = vec3(0.012, 0.018, 0.04);
uniform vec3 sky_bot : source_color = vec3(0.05, 0.07, 0.13);
uniform vec3 flash : source_color = vec3(0.0);
uniform float seed = 0.0;
#NOISE
void fragment() {
	vec2 uv = UV;
	vec3 c = mix(sky_top, sky_bot, uv.y);
	vec2 g = vec2(uv.x * 22.0, uv.y * 12.0);
	vec2 id = floor(g); vec2 f = fract(g) - 0.5;
	float r = hash(id + seed);
	float lit = step(0.7, r) * step(0.5, uv.y);
	vec3 lc = mix(vec3(1.0, 0.72, 0.38), vec3(0.6, 0.78, 1.0), hash(id + 7.0 + seed));
	c += lc * lit * (1.0 - smoothstep(0.0, 0.32, length(f))) * 2.2 * (0.7 + 0.3 * sin(TIME * (0.4 + r) + r * 40.0));
	c += flash * (0.5 + 0.5 * uv.y);
	float sl = fract(uv.y * 15.0);
	float slat = smoothstep(0.0, 0.05, sl) * (1.0 - smoothstep(0.6, 0.66, sl));
	vec3 slat_c = vec3(0.1, 0.11, 0.13) * (0.5 + 0.8 * sl) + sky_bot * 0.4 + flash * 0.25;
	c = mix(c, slat_c, slat * 0.9);
	ALBEDO = c;
}
"""

static var _blinds_tex: ImageTexture


## The light-through-blinds projector: slats with soft edges inside a window frame.
static func _blinds() -> ImageTexture:
	if _blinds_tex == null:
		var n := 64
		var img := Image.create(n, n, false, Image.FORMAT_L8)
		for y in n:
			for x in n:
				var u := (x + 0.5) / n
				var v := (y + 0.5) / n
				var frame := 1.0 if u > 0.08 and u < 0.92 and v > 0.06 and v < 0.94 else 0.0
				var mullion := 0.0 if absf(u - 0.5) < 0.025 else 1.0
				var sl := fmod(v * 15.0, 1.0)
				var gap := smoothstep(0.58, 0.7, sl) * (1.0 - smoothstep(0.92, 1.0, sl))
				img.set_pixel(x, y, Color.from_hsv(0, 0, frame * mullion * (0.12 + 0.88 * gap)))
		_blinds_tex = ImageTexture.create_from_image(img)
	return _blinds_tex


func _build_windows() -> void:
	var dirs := [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]
	var cand: Array = []
	for y in level.h:
		for x in level.w:
			var c := Vector2i(x, y)
			if level.grid[y][x] != Level.WALL or level.mounted.has(c):
				continue
			if not (x == 0 or y == 0 or x == level.w - 1 or y == level.h - 1):
				continue
			for di in 4:
				var n: Vector2i = c + dirs[di]
				if level.tile_at(n) == Level.FLOOR and not _special.has(n):
					cand.append(Vector3i(x, y, di))
	cand.sort_custom(func(a, b): return _hash(a.x, a.y, a.z + 7) < _hash(b.x, b.y, b.z + 7))
	var picked: Array = []
	for w in cand:
		if picked.size() >= MAX_WINDOWS:
			break
		var ok := true
		for q in picked:
			if Vector2(w.x - q.x, w.y - q.y).length() < 7.0:
				ok = false
				break
		if ok:
			picked.append(w)
	var frame := Cute.pbr(Color(0.05, 0.05, 0.06), 0.35, 0.7)
	var sill := Cute.pbr(theme["trim"].darkened(0.55), 0.45, 0.5)
	for w in picked:
		_window_faces[w] = true
		var d: Vector2i = dirs[w.z]
		var node := Node3D.new()
		node.position = c3(Vector2i(w.x, w.y)) + Vector3(d.x, 0, d.y) * 1.0
		node.rotation.y = atan2(float(d.x), float(d.y))
		add_child(node)
		var pm := _shader_mat(WINDOW_SHADER)
		pm.set_shader_parameter("seed", float(_hash(w.x, w.y)))
		var q := QuadMesh.new()
		q.size = Vector2(1.3, 1.0)
		var pane := _add(q, pm, node, Vector3(0, 1.6, 0.012))
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for side in [-1.0, 1.0]:
			_add(_box(Vector3(0.06, 1.12, 0.06)), frame, node, Vector3(0.68 * side, 1.6, 0.03))
			_add(_box(Vector3(1.42, 0.06, 0.06)), frame, node, Vector3(0, 1.6 + 0.53 * side, 0.03))
		_add(_box(Vector3(0.03, 1.0, 0.03)), frame, node, Vector3(0, 1.6, 0.025))
		_add(_box(Vector3(1.5, 0.05, 0.14)), sill, node, Vector3(0, 1.05, 0.06))
		var l := SpotLight3D.new()
		l.position = Vector3(0, 1.95, -0.1)
		l.rotation = Vector3(-0.62, PI, 0)
		l.light_color = Color(0.55, 0.68, 1.0)
		l.light_energy = 3.2
		l.spot_range = 6.5
		l.spot_angle = 30.0
		l.spot_angle_attenuation = 0.8
		l.light_specular = 0.3
		l.light_projector = _blinds()
		l.light_volumetric_fog_energy = 3.0
		node.add_child(l)
		_windows.append({"light": l, "pane": pm, "phase": float(_hash(w.x, w.y) % 7) * 0.13})


func _build_beacons(lamp_cells: Array, key: Dictionary) -> void:
	if lamp_cells.is_empty():
		return
	var n := clampi(lamp_cells.size() / 6, 2, 6)
	var housing := Cute.pbr(Color(0.08, 0.08, 0.09), 0.4, 0.6)
	for i in n:
		var c: Vector2i = lamp_cells[int((i + 0.6) * lamp_cells.size() / n) % lamp_cells.size()]
		var root := Node3D.new()
		root.position = c3(c, WALL_H) + Vector3(0.75, 0, 0.0)
		add_child(root)
		_add(Cute.cyl(0.09, 0.06), housing, root, Vector3(0, -0.03, 0))
		var dm := StandardMaterial3D.new()
		dm.albedo_color = Color(0.35, 0.02, 0.02)
		dm.emission_enabled = true
		dm.emission = Color(1.0, 0.08, 0.05)
		dm.emission_energy_multiplier = 0.2
		dm.roughness = 0.2
		_add(Cute.sphere(0.075), dm, root, Vector3(0, -0.1, 0), Vector3(1, 1.2, 1))
		var spin := Node3D.new()
		spin.position = Vector3(0, -0.1, 0)
		root.add_child(spin)
		var lights: Array = []
		for k in 2:
			var l := SpotLight3D.new()
			l.rotation = Vector3(-0.42, k * PI, 0)
			l.light_color = Color(1.0, 0.07, 0.04)
			l.light_energy = 10.0
			l.spot_range = 12.0
			l.spot_angle = 22.0
			l.spot_angle_attenuation = 0.7
			l.light_volumetric_fog_energy = 4.0
			spin.add_child(l)
			lights.append(l)
		spin.visible = false
		_beacons.append({"root": root, "spin": spin, "dome": dm, "lights": lights})


func _build_probes() -> void:
	_probes = Node3D.new()
	_probes.name = "Probes"
	add_child(_probes)
	var step := 8
	while (ceili(level.w / float(step)) * ceili(level.h / float(step))) > 24:
		step += 2
	for by in range(0, level.h, step):
		for bx in range(0, level.w, step):
			var floors := 0
			for y in range(by, mini(by + step, level.h)):
				for x in range(bx, mini(bx + step, level.w)):
					if level.grid[y][x] == Level.FLOOR:
						floors += 1
			if floors < 4:
				continue
			var cx := mini(bx + step, level.w) - bx
			var cy := mini(by + step, level.h) - by
			var rp := ReflectionProbe.new()
			rp.position = Vector3((bx + cx * 0.5) * 2.0, WALL_H * 0.5, (by + cy * 0.5) * 2.0)
			rp.size = Vector3(cx * 2.0 + 1.0, WALL_H + 0.3, cy * 2.0 + 1.0)
			rp.box_projection = true
			rp.interior = true
			rp.update_mode = ReflectionProbe.UPDATE_ONCE
			rp.intensity = 0.75
			rp.blend_distance = 2.0
			rp.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
			rp.enable_shadows = false
			_probes.add_child(rp)


var _lamp_k := 1.0
var _post_grain := -1.0
var _power_t := -1.0          # seconds since a power cut (heist twist, twists.gd) began (-1: lights on)
var _power_k := 0.0           # 0 = lit, 1 = dark (eases back when the power returns)
var _twist_sign: Label3D = null   # over the bonus room's door / the safe's new spot (heist twists)


## Heist twists in the world (twists.gd): a gold sign over the bonus room's door while it is
## open ("Bonus room 0:14"), and where the moving safe will roll to before it goes.
func _update_twist_sign() -> void:
	var id := int(level.twist.get("id", 0))
	if id != Twists.BONUS and id != Twists.MOVE:
		return
	if _twist_sign == null:
		var cell := Vector2i(int(level.twist.get("door", level.twist.get("to", [0, 0]))[0]), int(level.twist.get("door", level.twist.get("to", [0, 0]))[1]))
		_twist_sign = _label("", 28, Twists.info(id)["col"], self, c3(cell, 1.9 if id == Twists.BONUS else 1.5))
	var s := ""
	if id == Twists.BONUS:
		var left := int(level.twist["to"]) - level.tick
		if Twists.bonus_open(level):
			s = "BONUS ROOM  %d:%02d" % [left / 3600, (left / 60) % 60]
		elif level.tick < int(level.twist["from"]):
			s = "BONUS ROOM (LOCKED)"
	elif not bool(level.twist_state.get("moved", false)) and level.tick < int(level.twist["at"]) and int(level.twist["at"]) - level.tick < 600:
		s = "THE SAFE ROLLS HERE"
	_twist_sign.text = s
	_twist_sign.visible = s != ""


func _update_look(delta: float) -> void:
	var st := Look.ALARM if level.alarm else (Look.POLICE if level.police_ticks > 0 else Look.CALM)
	if st != _look_state and _env_node != null:
		_look_state = st
		_env_node.environment.adjustment_color_correction = Look.lut(_grade_id(), st)
	_alarm_t = (0.0 if _alarm_t < 0.0 else _alarm_t + delta) if level.alarm else -1.0
	# the alarm: the lamps stutter, drop to an emergency glow and the beacons spin up
	var k := 1.0
	if _alarm_t >= 0.0:
		if Gfx.calm_fx:
			k = lerpf(1.0, 0.42, clampf(_alarm_t, 0.0, 1.0))
		elif _alarm_t < 0.9:
			k = [1.0, 0.08, 0.7, 0.04, 0.55, 0.06, 0.3][int(_alarm_t * 8.0) % 7]
		else:
			k = 0.42
	# the power-cut twist: a stutter, then the ceiling lamps go dark (the guards' torches stay)
	var cut: bool = Twists.power_on(level) if not level.twist.is_empty() else level.rush_dark > 0
	_power_t = (0.0 if _power_t < 0.0 else _power_t + delta) if cut else -1.0
	if cut:
		_power_k = 1.0
		if _power_t < 0.7 and not Gfx.calm_fx:
			_power_k = [0.2, 1.0, 0.5, 1.0, 0.0, 1.0, 0.85][int(_power_t * 10.0) % 7]
	else:
		_power_k = move_toward(_power_k, 0.0, delta * 1.5)
	k *= 1.0 - 0.94 * _power_k
	_update_twist_sign()
	if not is_equal_approx(k, _lamp_k):
		_lamp_k = k
		var col: Color = theme["light"].lerp(Color(1.0, 0.5, 0.4), clampf((1.0 - k) * 1.6, 0.0, 1.0) if _alarm_t >= 0.0 else 0.0)
		for l in _lamps:
			l.light_energy = LAMP_ENERGY * k
			l.light_color = col
		if _pool_mat != null:
			_pool_mat.set_shader_parameter("tint", col)
			_pool_mat.set_shader_parameter("strength", POOL_STRENGTH * k)
		if _panel_mat != null:
			_panel_mat.emission_energy_multiplier = 2.4 * k
			_panel_mat.emission = col
	var on := _alarm_t >= 0.0
	for b in _beacons:
		b["spin"].visible = on
		if on:
			b["spin"].rotation.y += delta * (1.4 if Gfx.calm_fx else 5.0)
			var pulse := 0.5 + 0.5 * sin(b["spin"].rotation.y * 2.0)
			b["dome"].emission_energy_multiplier = 3.0 + 3.0 * pulse
		elif b["dome"].emission_energy_multiplier != 0.2:
			b["dome"].emission_energy_multiplier = 0.2
	# police on the way: red / blue light flashing in through the blinds
	var police := level.police_ticks > 0 or level.alarm
	for w in _windows:
		var l: SpotLight3D = w["light"]
		if police:
			var red := fmod(_t + w["phase"], 0.7) < 0.35
			var col := Color(1.0, 0.12, 0.1) if red else Color(0.15, 0.3, 1.0)
			if Gfx.calm_fx:
				col = Color(0.7, 0.2, 0.55)
			l.light_color = col
			l.light_energy = 4.5
			w["pane"].set_shader_parameter("flash", col * 0.35)
		elif w.get("police", false):
			l.light_color = Color(0.55, 0.68, 1.0)
			l.light_energy = 3.2
			w["pane"].set_shader_parameter("flash", Color.BLACK)
		w["police"] = police
	# reflection probes follow the setting (built the first time they are wanted)
	var gs := GameSettings.inst()
	var refl := not Gfx.is_compatibility() and gs.get_i("reflections") >= 1
	if refl and _probes == null:
		_build_probes()
	if _probes != null and _probes.visible != refl:
		_probes.visible = refl
	_update_post(gs)


## The camera post layer (vignette + optional film grain) on every player camera.
func _update_post(gs: GameSettings) -> void:
	if game == null:
		return
	var grain := 0.06 if gs.get_b("film_grain") else 0.0
	for v in game.views:
		if v.cam == null or not v.active:
			continue
		var q: MeshInstance3D = v.cam.get_node_or_null("LookPost")
		if q == null:
			q = Look.post_quad()
			v.cam.add_child(q)
			q.set_meta("grain", -1.0)
		if q.get_meta("grain") != grain:
			q.set_meta("grain", grain)
			q.material_override.set_shader_parameter("grain", grain)


func _horizontal(c: Vector2i) -> bool:
	return level.tile_at(c + Vector2i(-1, 0)) == Level.WALL or level.tile_at(c + Vector2i(1, 0)) == Level.WALL


# ---------------------------------------------------------------- decorations
# Props hug the walls and stick out at most 0.4 m. A player's body never gets
# that close to a wall, so decorations never block movement.

const DECOR_RATE := 760       # of 1000: wall faces (every other cell) a level dresses without generator decor
const FILL_RATE := 520        # of 1000: the faces in between that get a small clutter prop (render only)
const FILL_PROPS := {
	"bank": ["extinguisher", "radiator", "plant", "water", "radiator", "filing"],
	"museum": ["radiator", "plant", "extinguisher", "bench", "radiator"],
	"casino": ["plant", "slot", "extinguisher", "slot", "radiator"],
	"docks": ["barrel", "crate", "cylinders", "pallet", "extinguisher", "barrel", "toolboard"],
}
const FILL_SCONCES := 28      # extra lit-looking sconces (emissive only: no light, no cost per pixel)
## Tall wall props the over-the-shoulder camera must not sit inside (a newcomer saw the inside of
## a vending machine). Render only: people still walk past them as before.
const CAM_SOLID := ["vending", "slot", "water", "filing", "lockers", "cabinet", "crate", "barrel", "cylinders", "plant", "pedestal"]
const CAM_TALL := 0.75        # m: lower ones the camera looks over
var cam_boxes := {}           # cell -> [AABB]
var _keep_clear := {}         # floor cells clutter stays off: exits, devices, items, spawns
const DECOR_LIGHTS := 10      # small prop lights (vending glow, vitrine spots) per level


func _build_decor() -> void:
	var props: Array = theme["props"]
	var signs: Array = level.def.get("signs", [])
	var theme_id: String = level.def.get("theme", "bank")
	var museum := theme_id == "museum"
	var sign_i := 0
	var sconces := 0
	var lights := 0
	var wall := PropBatch.new()
	var loot_cell := Vector2i(-99, -99)
	for it in level.items:
		if it["kind"] == "loot":
			loot_cell = Level.cell_of(it["start"])
	_keep_clear = _special.duplicate()
	for it in level.items:
		_keep_clear[Level.cell_of(it["start"])] = true
	for sp in level.spawns.values():
		_keep_clear[Level.cell_of(sp)] = true
	var glow_sconces := 0
	var dirs := [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]
	for y in level.h:
		for x in level.w:
			if level.grid[y][x] != Level.WALL or level.mounted.has(Vector2i(x, y)) or _furn.has(Vector2i(x, y)) or _props.has(Vector2i(x, y)):
				continue
			for di in 4:
				var d: Vector2i = dirs[di]
				var n := Vector2i(x, y) + d
				if level.tile_at(n) != Level.FLOOR or _special.has(n) or level.dev.belts.has(n) or _window_faces.has(Vector3i(x, y, di)):
					continue
				var h := _hash(x, y, di)
				var kind: String = _wall_dec.get(Vector3i(x, y, di), "")
				if kind == "":
					if (x + y) % 2 != 0:
						# the in-between faces: small wall-hugging clutter (extinguishers, bins,
						# barrels, radiators...) so the long walls of the big rooms don't read bare
						var h2 := _hash(x, y, di + 11)
						if h2 > FILL_RATE or _keep_clear.has(n) or not FILL_PROPS.has(theme_id):
							continue
						var fill: Array = FILL_PROPS[theme_id]
						kind = fill[h2 % fill.size()]
					elif h > DECOR_RATE:
						continue
					else:
						kind = props[h % props.size()]
				if Vector2(n).distance_to(Vector2(loot_cell)) < 2.6 and not level.rush:      # (the Rush: gold you can't take would fool a thief)
					kind = "gold"
				elif kind == "sign" and signs.is_empty():
					kind = "painting"
				if kind == "painting" and museum:
					kind = "museum_painting"
				var t := Transform3D(Basis(Vector3.UP, atan2(float(d.x), float(d.y))).scaled(Vector3.ONE * PROP_K),
					c3(Vector2i(x, y)) + Vector3(d.x, 0, d.y) * 1.0)
				var v := h / 7
				match kind:
					"bench": v = {"bank": 0, "museum": 1, "casino": 2}.get(theme_id, 0)
					"plant": v = 2 if theme_id == "casino" else v % 2
					"exhibit": wall.add_prop(PropLib.get_prop("museum_painting", v), t)
				wall.add_prop(PropLib.get_prop("sign_plate" if kind == "sign" else kind, v), t)
				if kind in CAM_SOLID:
					_cam_solid(PropLib.get_prop(kind, v), t)
				match kind:
					"sign":
						var node := Node3D.new()
						node.transform = t
						add_child(node)
						var light := (h / 7) % 2 == 1
						var l := _label(signs[sign_i % signs.size()], 40, Color(0.15, 0.12, 0.1) if light else Color(1, 0.88, 0.55),
							node, Vector3(0, 1.9, 0.05), false)
						l.width = 380
						l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
						if web_lite:
							l.visibility_range_end = WEB_LABEL_RANGE     # (a draw each; unreadable from further anyway)
						sign_i += 1
					"vending":
						if lights < DECOR_LIGHTS:
							lights += 1
							_light(self, t * Vector3(0, 1.2, 0.8), Color(0.7, 0.9, 1.0), 0.8, 3.0)
					"gold":
						_light(self, t * Vector3(0, 0.6, 0.5), Color(1.0, 0.8, 0.3), 0.8, 2.5)
					"pedestal":
						if (h / 7) % 3 == 2 and lights < DECOR_LIGHTS:
							lights += 1
							_light(self, t * Vector3(0, 1.4, 0.35), Color(0.6, 0.9, 1.0), 0.7, 2.0)
				if sconces < 10 and h % 5 == 0 and kind != "gold":
					wall.add_prop(PropLib.get_prop("sconce"), t)
					var l := _light(self, t * Vector3(0.95, 2.0, 0.4), theme["light"], 1.2, 3.5)
					l.light_specular = 0.4
					sconces += 1
				elif glow_sconces < FILL_SCONCES and h % 4 == 1 and kind != "gold":
					wall.add_prop(PropLib.get_prop("sconce"), t)
					glow_sconces += 1
	_batch.build(self)
	_build_floor_art()
	# wall props hug the walls: their shadows add little, but every shadowed lamp and
	# moving flashlight would re-draw them (draw calls, render-thread CPU)
	wall.build(self, false)


func _cam_solid(prop: Dictionary, t: Transform3D) -> void:
	var box := AABB()
	for m in prop.values():
		if m is Mesh:
			var b: AABB = t * (m as Mesh).get_aabb()
			box = b if box.size == Vector3.ZERO else box.merge(b)
	if box.end.y < CAM_TALL:
		return
	box = box.grow(0.1)
	var a := Level.cell_of(Vector2(box.position.x, box.position.z) / S)
	var z := Level.cell_of(Vector2(box.end.x, box.end.z) / S)
	for x in range(a.x, z.x + 1):
		for y in range(a.y, z.y + 1):
			if not cam_boxes.has(Vector2i(x, y)):
				cam_boxes[Vector2i(x, y)] = []
			cam_boxes[Vector2i(x, y)].append(box)


## Is this point inside a tall wall prop?
func in_prop(q: Vector3) -> bool:
	for b in cam_boxes.get(Level.cell_of(Vector2(q.x, q.z) / S), []):
		if (b as AABB).has_point(q):
			return true
	return false


var floor_art: Array = []      # this map's pieces: [position, radius, variant]


## Flat centrepieces in the open floors (scripts/props/floor_art.gd): never under a gameplay object.
func _build_floor_art() -> void:
	floor_art = []
	if theme.get("toy", {}).is_empty():
		return
	var keep := _keep_clear.duplicate()
	keep.merge(FloorArt.device_cells(level))
	for c in _vault_cells():
		keep[c] = true
	var th: String = level.def.get("theme", "bank")
	var batch := PropBatch.new()
	floor_art = FloorArt.places(level, keep)
	for p in floor_art:
		var turn := PI / 2 * (_hash(int(p[0].x), int(p[0].z), 5) % 4) if th == "docks" else 0.0
		batch.add_prop(FloorArt.piece(th, int(p[2])), Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(Vector3(p[1], 1.0, p[1])), p[0]))
	batch.build(self, false)


# ---------------------------------------------------------------- generated furniture (decor)
# Dealt jobs (scripts/levelgen.gd) mark some wall cells as furniture: shelves, counters,
# slot machines, plinths... The sim still treats them as walls (they block people and
# sight), so every prop is drawn close to full height: cover you can read. Pure data, so
# the look can be restyled here without touching the generator. Each part:
#   [shape ("box" | "cyl"), size (m), centre (m, cell-local, y up, the run is along x),
#    colour (a Color, a theme key "trim" / "wain" / "paper" / "top" / "light", or "tint"
#    = a per-instance colour from PROP_TINTS), roughness, metallic, glow energy (0 = none)]
# All instances of one part share one MultiMesh (one draw call per part per level).
# "face" kinds sit on a wall's face (the wall stays); block kinds replace the wall box.
const PROP_FACE := ["screens"]
const PROP_TINTS := [Color(0.75, 0.25, 0.2), Color(0.2, 0.45, 0.7), Color(0.85, 0.6, 0.15), Color(0.25, 0.55, 0.35),
	Color(0.55, 0.55, 0.6), Color(0.6, 0.3, 0.55)]
const PROP_PARTS := {
	"pillar": [["cyl", Vector3(1.1, 2.3, 1.1), Vector3(0, 1.15, 0), "paper", 0.35, 0.0, 0.0],
		["box", Vector3(1.5, 0.3, 1.5), Vector3(0, 0.15, 0), "wain", 0.5, 0.0, 0.0],
		["box", Vector3(1.5, 0.22, 1.5), Vector3(0, 2.19, 0), "trim", 0.3, 0.6, 0.0]],
	"counter": [["box", Vector3(2.0, 1.05, 1.4), Vector3(0, 0.525, 0), "wain", 0.5, 0.0, 0.0],
		["box", Vector3(2.04, 0.07, 1.5), Vector3(0, 1.08, 0), "trim", 0.3, 0.5, 0.0],
		["box", Vector3(1.96, 1.15, 0.05), Vector3(0, 1.7, 0), Color(0.75, 0.88, 0.95), 0.05, 0.3, 0.0],
		["box", Vector3(2.0, 0.08, 0.1), Vector3(0, 2.28, 0), "trim", 0.3, 0.5, 0.0]],
	"files": [["box", Vector3(1.95, 2.1, 1.7), Vector3(0, 1.05, 0), Color(0.62, 0.64, 0.6), 0.55, 0.05, 0.0],
		["box", Vector3(1.97, 0.03, 1.72), Vector3(0, 0.7, 0), Color(0.32, 0.33, 0.35), 0.6, 0.0, 0.0],
		["box", Vector3(1.97, 0.03, 1.72), Vector3(0, 1.4, 0), Color(0.32, 0.33, 0.35), 0.6, 0.0, 0.0],
		["box", Vector3(0.5, 0.35, 0.6), Vector3(-0.5, 2.27, 0.2), Color(0.8, 0.68, 0.45), 0.9, 0.0, 0.0]],
	"desk": [["box", Vector3(1.8, 0.75, 1.0), Vector3(0, 0.375, 0.35), "wain", 0.6, 0.0, 0.0],
		["box", Vector3(2.0, 2.0, 0.12), Vector3(0, 1.0, -0.45), Color(0.38, 0.42, 0.5), 0.9, 0.0, 0.0],
		["box", Vector3(0.6, 0.4, 0.06), Vector3(0.2, 1.05, -0.3), Color(0.3, 0.6, 0.9), 0.2, 0.0, 1.2]],
	"planter": [["box", Vector3(1.3, 0.8, 1.3), Vector3(0, 0.4, 0), "wain", 0.6, 0.0, 0.0],
		["cyl", Vector3(1.6, 1.4, 1.6), Vector3(0, 1.5, 0), Color(0.22, 0.48, 0.25), 0.9, 0.0, 0.0],
		["cyl", Vector3(1.0, 0.5, 1.0), Vector3(0, 2.3, 0), Color(0.3, 0.58, 0.3), 0.9, 0.0, 0.0]],
	"plinth": [["box", Vector3(1.2, 1.1, 1.2), Vector3(0, 0.55, 0), "paper", 0.4, 0.0, 0.0],
		["cyl", Vector3(0.5, 0.8, 0.5), Vector3(0, 1.5, 0), "trim", 0.25, 0.7, 0.0],
		["box", Vector3(1.25, 1.15, 1.25), Vector3(0, 1.68, 0), Color(0.8, 0.9, 1.0), 0.05, 0.2, 0.0]],
	"statue": [["box", Vector3(1.9, 0.9, 1.9), Vector3(0, 0.45, 0), "paper", 0.45, 0.0, 0.0],
		["cyl", Vector3(0.9, 1.4, 0.9), Vector3(0, 1.6, 0), Color(0.72, 0.7, 0.66), 0.6, 0.0, 0.0],
		["cyl", Vector3(0.55, 0.5, 0.55), Vector3(0, 2.25, 0), Color(0.72, 0.7, 0.66), 0.6, 0.0, 0.0]],
	"slots": [["box", Vector3(0.9, 1.9, 1.5), Vector3(-0.48, 0.95, 0), Color(0.62, 0.12, 0.17), 0.4, 0.05, 0.0],
		["box", Vector3(0.9, 1.9, 1.5), Vector3(0.48, 0.95, 0), Color(0.62, 0.12, 0.17), 0.4, 0.05, 0.0],
		["box", Vector3(1.8, 0.5, 1.52), Vector3(0, 1.3, 0), Color(1.0, 0.75, 0.3), 0.2, 0.0, 1.6],
		["box", Vector3(1.9, 0.2, 1.6), Vector3(0, 2.05, 0), "trim", 0.3, 0.6, 1.0]],
	"bar": [["box", Vector3(1.9, 1.1, 1.9), Vector3(0, 0.55, 0), Color(0.3, 0.16, 0.1), 0.5, 0.0, 0.0],
		["box", Vector3(2.0, 0.06, 2.0), Vector3(0, 1.13, 0), "trim", 0.3, 0.6, 0.0],
		["box", Vector3(0.8, 1.15, 0.8), Vector3(0, 1.72, 0), Color(0.18, 0.1, 0.07), 0.5, 0.0, 0.0],
		["box", Vector3(0.84, 0.1, 0.84), Vector3(0, 1.5, 0), Color(1.0, 0.7, 0.35), 0.2, 0.0, 1.2],
		["box", Vector3(0.84, 0.1, 0.84), Vector3(0, 1.95, 0), Color(0.5, 0.85, 1.0), 0.2, 0.0, 1.2]],
	"container": [["box", Vector3(1.98, 2.25, 1.98), Vector3(0, 1.125, 0), "tint", 0.7, 0.05, 0.0],
		["box", Vector3(2.0, 0.08, 2.0), Vector3(0, 2.2, 0), Color(0.25, 0.25, 0.27), 0.7, 0.05, 0.0]],
	"shelf": [["box", Vector3(1.95, 2.2, 0.1), Vector3(0, 1.1, 0), Color(0.42, 0.45, 0.5), 0.6, 0.1, 0.0],
		["box", Vector3(1.95, 0.06, 1.7), Vector3(0, 0.25, 0), Color(0.9, 0.45, 0.1), 0.6, 0.0, 0.0],
		["box", Vector3(1.95, 0.06, 1.7), Vector3(0, 1.05, 0), Color(0.9, 0.45, 0.1), 0.6, 0.0, 0.0],
		["box", Vector3(1.95, 0.06, 1.7), Vector3(0, 1.85, 0), Color(0.9, 0.45, 0.1), 0.6, 0.0, 0.0],
		["box", Vector3(1.6, 0.7, 1.5), Vector3(0, 0.62, 0), "tint", 0.9, 0.0, 0.0],
		["box", Vector3(1.4, 0.7, 1.5), Vector3(0.1, 1.42, 0), Color(0.75, 0.6, 0.4), 0.9, 0.0, 0.0]],
	"crates": [["box", Vector3(1.9, 1.1, 1.9), Vector3(0, 0.55, 0), Color(0.62, 0.45, 0.25), 0.9, 0.0, 0.0],
		["box", Vector3(1.4, 1.0, 1.4), Vector3(0.15, 1.6, -0.1), Color(0.7, 0.52, 0.3), 0.9, 0.0, 0.0],
		["box", Vector3(1.96, 0.1, 1.96), Vector3(0, 1.1, 0), "tint", 0.8, 0.0, 0.0]],
	"screens": [["box", Vector3(1.8, 0.08, 0.5), Vector3(0, 0.9, 0.25), Color(0.35, 0.37, 0.4), 0.6, 0.1, 0.0],
		["box", Vector3(0.55, 0.38, 0.05), Vector3(-0.6, 1.35, 0.04), Color(0.35, 0.75, 1.0), 0.2, 0.0, 1.8],
		["box", Vector3(0.55, 0.38, 0.05), Vector3(0.0, 1.35, 0.04), Color(0.35, 0.75, 1.0), 0.2, 0.0, 1.8],
		["box", Vector3(0.55, 0.38, 0.05), Vector3(0.6, 1.35, 0.04), Color(0.35, 0.75, 1.0), 0.2, 0.0, 1.8],
		["box", Vector3(0.55, 0.38, 0.05), Vector3(-0.3, 1.78, 0.04), Color(0.4, 1.0, 0.6), 0.2, 0.0, 1.5],
		["box", Vector3(0.55, 0.38, 0.05), Vector3(0.3, 1.78, 0.04), Color(0.35, 0.75, 1.0), 0.2, 0.0, 1.8]],
}

var _props := {}           # cell -> [kind, face] (level.def["decor"])
var _wall_dec := {}        # Vector3i(wall x, y, face index) -> wall prop kind ("w:" decor: dealt-job set dressing)


func _load_props() -> void:
	_props.clear()
	_wall_dec.clear()
	var dirs := [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]
	for e in level.def.get("decor", []):
		if String(e[2]).begins_with("w:"):
			var di := dirs.find(Vector2i(int(e[3]), int(e[4])))
			if di >= 0:
				_wall_dec[Vector3i(int(e[0]), int(e[1]), di)] = String(e[2]).substr(2)
			continue
		if PROP_PARTS.has(String(e[2])):
			_props[Vector2i(int(e[0]), int(e[1]))] = [String(e[2]), Vector2i(int(e[3]), int(e[4]))]


## A furniture cell the wall box isn't drawn for.
func _prop_block(c: Vector2i) -> bool:
	return _props.has(c) and not (String(_props[c][0]) in PROP_FACE)


func _prop_color(spec) -> Color:
	if spec is Color:
		return spec
	match String(spec):
		"paper": return (theme["paper"][0] as Color).lerp(Color.WHITE, 0.35)
		"light": return theme["light"]
	return theme.get(String(spec), Color(0.6, 0.6, 0.6))


## Generated decor kind -> PropLib furniture kind (scripts/props/prop_lib.gd). Face kinds
## (and anything unmapped) keep the part renderer below.
const DECOR_FURNITURE := {"pillar": "column", "counter": "counter", "files": "rack", "desk": "cubicle",
	"planter": "column", "plinth": "plinth", "statue": "plinth", "slots": "slots", "bar": "counter",
	"container": "containers", "shelf": "rack", "crates": "column"}


func _build_props() -> void:
	if _props.is_empty():
		return
	_build_decor_furniture()
	var by_kind := {}
	for c in _props:
		var kind: String = _props[c][0]
		if DECOR_FURNITURE.has(kind):
			continue
		var basis := Basis()
		var origin := c3(c)
		if kind in PROP_FACE:
			var f: Vector2i = _props[c][1]
			origin += Vector3(f.x, 0, f.y) * 1.0
			basis = Basis(Vector3.UP, atan2(float(f.x), float(f.y)))
		else:
			# runs follow their neighbours (a rack of shelves, a counter, a row of slots)
			var along_y: bool = _props.get(c + Vector2i(0, 1), [""])[0] == kind or _props.get(c - Vector2i(0, 1), [""])[0] == kind
			var along_x: bool = _props.get(c + Vector2i(1, 0), [""])[0] == kind or _props.get(c - Vector2i(1, 0), [""])[0] == kind
			if along_y and not along_x:
				basis = Basis(Vector3.UP, PI * 0.5)
			elif not along_x and not along_y and _hash(c.x, c.y, 7) % 2 == 0:
				basis = Basis(Vector3.UP, PI * 0.5)
		if not by_kind.has(kind):
			by_kind[kind] = []
		by_kind[kind].append([Transform3D(basis, origin), c])
	for kind in by_kind:
		var parts: Array = PROP_PARTS[kind]
		var list: Array = by_kind[kind]
		for part in parts:
			var mesh: Mesh
			if String(part[0]) == "cyl":
				var cy := CylinderMesh.new()
				cy.top_radius = part[1].x * 0.5
				cy.bottom_radius = part[1].x * 0.5
				cy.height = part[1].y
				cy.radial_segments = 16
				mesh = cy
			else:
				mesh = _box(part[1])
			var tint: bool = String(part[3]) == "tint" if not (part[3] is Color) else false
			var mat: StandardMaterial3D
			if float(part[6]) > 0.0:
				mat = _glow(_prop_color(part[3]), float(part[6]))
			else:
				mat = _mat(Color.WHITE if tint else _prop_color(part[3]), float(part[4]), float(part[5]))
			if tint:
				mat.vertex_color_use_as_albedo = true
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = tint
			mm.mesh = mesh
			mm.instance_count = list.size()
			for i in list.size():
				var tr: Transform3D = list[i][0]
				mm.set_instance_transform(i, tr * Transform3D(Basis(), part[2]))
				if tint:
					var cc: Vector2i = list[i][1]
					mm.set_instance_color(i, PROP_TINTS[_hash(cc.x, cc.y, 3) % PROP_TINTS.size()])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = mat
			if float(part[6]) > 0.0 or (part[1] as Vector3).length() < 1.0:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)



# ---------------------------------------------------------------- furniture
# The generator's free-standing wall cells (counters, desks, racks, plinths, pillars:
# scripts/levelgen.gd _dress) are dressed as furniture instead of wall blocks. Visual only:
# they stay WALL in the simulation, and every piece fills its cells' whole footprint and is
# at least head-high, so it reads as exactly the obstacle (and sight blocker) it is.

var _furn := {}          # wall cell -> true: drawn as furniture, not as a wall block
var _batch: PropBatch    # static set dressing of this level (one MultiMesh per mesh per chunk)


func _find_furniture() -> Array:
	_furn.clear()
	var seen := {}
	var out: Array = []
	for y in range(1, level.h - 1):
		for x in range(1, level.w - 1):
			var c0 := Vector2i(x, y)
			if level.grid[y][x] != Level.WALL or seen.has(c0):
				continue
			var comp: Array = [c0]
			seen[c0] = true
			var qi := 0
			var ok := true
			while qi < comp.size():
				var c: Vector2i = comp[qi]
				qi += 1
				if c.x <= 0 or c.y <= 0 or c.x >= level.w - 1 or c.y >= level.h - 1 or level.mounted.has(c) or comp.size() > 14 \
						or _props.has(c):
					ok = false
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n: Vector2i = c + d
					var t := level.tile_at(n)
					if n.x < 0 or n.y < 0 or n.x >= level.w or n.y >= level.h:
						ok = false
					elif t == Level.WALL:
						if not seen.has(n):
							seen[n] = true
							comp.append(n)
					elif t != Level.FLOOR or _special.has(n):
						ok = false
			if not ok:
				continue
			var r := Rect2i(comp[0], Vector2i.ONE)
			for c in comp:
				r = r.expand(c).expand(c + Vector2i.ONE)
			if r.size.x > 1 and r.size.y > 1:
				continue
			for c in comp:
				_furn[c] = true
			out.append({"cells": comp, "n": comp.size(), "horiz": r.size.x > 1, "rect": r})
	return out


func _build_furniture(pieces: Array) -> void:
	var th: String = level.def.get("theme", "bank")
	for p in pieces:
		var n: int = p["n"]
		var kind := "column"
		if n == 1:
			kind = "plinth" if th == "museum" else "column"
		elif th == "casino" and n == 2:
			kind = "slots"
		elif p["horiz"] and n == 2:
			kind = "cubicle"
		elif p["horiz"]:
			kind = "counter"
		elif th == "docks":
			kind = "containers" if n >= 2 else "rack"
		else:
			kind = "rack"
		var r: Rect2i = p["rect"]
		var mid := Vector3((r.position.x + r.size.x / 2.0) * 2.0, 0.0, (r.position.y + r.size.y / 2.0) * 2.0)
		var yaw := 0.0 if (p["horiz"] or n == 1) else PI / 2.0
		if n == 1 and _hash(r.position.x, r.position.y, 3) % 2 == 0:
			yaw = PI / 2.0
		_batch.add_prop(PropLib.furniture(kind, th, n, _hash(r.position.x, r.position.y, 11) / 3), Transform3D(Basis(Vector3.UP, yaw), mid))


## The generator's decor runs (same kind, in a straight line) as detailed PropLib pieces.
func _build_decor_furniture() -> void:
	var th: String = level.def.get("theme", "bank")
	var batch := PropBatch.new()
	var done := {}
	for c0 in _props:
		var kind: String = _props[c0][0]
		if done.has(c0) or not DECOR_FURNITURE.has(kind):
			continue
		# the run along x or y through c0 (a lone cell is a run of one)
		var run: Array = [c0]
		var horiz := true
		for d in [Vector2i(1, 0), Vector2i(0, 1)]:
			var cells: Array = [c0]
			for sgn in [1, -1]:
				var c: Vector2i = c0 + d * sgn
				while _props.has(c) and _props[c][0] == kind and not done.has(c):
					cells.append(c)
					c += d * sgn
			if cells.size() > run.size():
				run = cells
				horiz = d.x == 1
		for c in run:
			done[c] = true
		var mn: Vector2i = run[0]
		var mx: Vector2i = run[0]
		for c in run:
			mn = Vector2i(mini(mn.x, c.x), mini(mn.y, c.y))
			mx = Vector2i(maxi(mx.x, c.x), maxi(mx.y, c.y))
		var fk: String = DECOR_FURNITURE[kind]
		var theme_for := "docks" if kind == "crates" else ("casino" if kind == "bar" else th)
		var n := run.size()
		if fk in ["column", "plinth"] and n > 1:
			# one per cell
			for c in run:
				batch.add_prop(PropLib.furniture(fk, theme_for, 1, _hash(c.x, c.y, 11) / 3), Transform3D(Basis(Vector3.UP, PI / 2.0 * (_hash(c.x, c.y, 7) % 2)), c3(c)))
			continue
		var mid := (c3(mn) + c3(mx)) / 2.0
		var yaw := 0.0 if horiz else PI / 2.0
		if n == 1:
			yaw = PI / 2.0 * (_hash(c0.x, c0.y, 7) % 2)
		batch.add_prop(PropLib.furniture(fk, theme_for, n, _hash(c0.x, c0.y, 11) / 3), Transform3D(Basis(Vector3.UP, yaw), mid))
	batch.build(self)


## Air vents between the ceiling lamps.
func _build_ceiling_details(lamp_cells: Array, cells: Array) -> void:
	var lamps := {}
	for c in lamp_cells:
		lamps[c] = true
	var vent: Dictionary = PropLib.ceiling_vent()
	var batch := PropBatch.new()
	for c in cells:
		if not lamps.has(c) and (c.x * 3 + c.y * 5) % 11 == 0:
			batch.add_prop(vent, Transform3D(Basis(), c3(c, WALL_H)))
	batch.build(_ceiling_root, false)


# ---------------------------------------------------------------- gameplay objects

func _build_objects() -> void:
	for ln in Fog.links_of(level):
		_conduit(ln[0], ln[1], ln[2], level.secrets.has(ln[0]) or level.secrets.has(ln[1]))

	for p in level.plates:
		var root := Node3D.new()
		root.position = c3(p["cell"])
		add_child(root)
		var col := _ch_color(p["ch"])
		var ring := _add(Cute.torus(0.68, 0.72), _glow(col, 1.0), root, Vector3(0, 0.03, 0))
		PropParts.attach(root, PropParts.get_part("plate_base"))
		var top := Node3D.new()
		top.position = Vector3(0, 0.08, 0)
		root.add_child(top)
		PropParts.attach(top, PropParts.get_part("plate_top", col))
		_plates.append({"p": p, "top": top, "ring": ring})
		_icon(p["ch"], root, Vector3(0, 0.16, 0), Vector3.ZERO, 0.22)
		var pd: Dictionary = p
		_hint(root, Vector3(0, 1.2, 0), col.lerp(Color.WHITE, 0.3), func():
			return "HELD" if level.channels.get(pd["ch"], false) else "STAND HERE")

	for b in level.buttons:
		if level.mounted.has(b["cell"]):
			_make_wall_button(b)
			continue
		var root := Node3D.new()
		root.position = c3(b["cell"])
		root.scale = Vector3.ONE * PROP_K
		add_child(root)
		var col := _ch_color(b["ch"])
		_add(Cute.cyl(0.26, 0.9, 0.34), Cute.toon(Color(0.9, 0.9, 0.93), Color.WHITE, 0.0, 0.5), root, Vector3(0, 0.45, 0))
		_add(Cute.cyl(0.24, 0.06), Cute.toon(Color(0.2, 0.2, 0.25)), root, Vector3(0, 0.92, 0))
		var btn := _add(Cute.sphere(0.18), _glow(col, 0.8), root, Vector3(0, 0.97, 0), Vector3(1, 0.55, 1))
		var light := _light(root, Vector3(0, 1.3, 0), col, 0.3, 3.0)
		_buttons.append({"b": b, "btn": btn, "light": light})
		_icon(b["ch"], root, Vector3(0, 0.6, 0.345), Vector3(PI / 2, 0, 0), 0.16)
		var bd: Dictionary = b
		_hint(root, Vector3(0, 1.55, 0), col.lerp(Color.WHITE, 0.3), func():
			return "OPEN %.1fs" % (bd["timer"] / 60.0) if bd["timer"] > 0 else "PRESS [E]")

	for l in level.levers:
		var root := Node3D.new()
		root.position = c3(l["cell"])
		root.scale = Vector3.ONE * PROP_K
		add_child(root)
		_add(PropLib.bevel_box(Vector3(0.7, 0.85, 0.4)) if Art.new_look() else _box(Vector3(0.7, 0.85, 0.4)),
			Cute.toon(Color(0.95, 0.75, 0.2), Color(0.12, 0.12, 0.12), 6.0, 0.4), root, Vector3(0, 0.43, 0))
		var pivot := Node3D.new()
		pivot.position = Vector3(0, 0.88, 0)
		root.add_child(pivot)
		if l["spring"]:
			# spring lever: hazard-striped handle, a coil at the pivot; it springs back up
			_add(Cute.cyl(0.04, 0.6), Cute.toon(Color(0.95, 0.8, 0.1), Color(0.08, 0.08, 0.08), 9.0, 0.5), pivot, Vector3(0, 0.3, 0))
			for k in 4:
				var coil := _add(Cute.torus(0.06, 0.09), Cute.toon(Color(0.7, 0.72, 0.78), Color.WHITE, 0.0, 0.9), root, Vector3(0, 0.88 + k * 0.035, 0.12))
				coil.rotation.x = PI / 2
		else:
			_add(Cute.cyl(0.035, 0.6), Cute.toon(Color(0.85, 0.85, 0.9), Color.WHITE, 0.0, 0.9), pivot, Vector3(0, 0.3, 0))
		var knob := _add(Cute.sphere(0.1), _glow(_ch_color(l["ch"]), 1.5), pivot, Vector3(0, 0.62, 0))
		var lamp := _add(Cute.sphere(0.06), _glow(Gfx.DANGER, 3.0), root, Vector3(0.24, 0.72, -0.21))
		_levers.append({"l": l, "pivot": pivot, "knob": knob, "lamp": lamp})
		_icon(l["ch"], root, Vector3(0, 0.45, 0.205), Vector3(PI / 2, 0, 0), 0.18)
		var ld: Dictionary = l
		_hint(root, Vector3(0, 1.75, 0), _ch_color(l["ch"]).lerp(Color.WHITE, 0.3), func():
			if ld["spring"]:
				return "HELD" if ld["on"] else "HOLD [E]"
			return "ON  [E]" if ld["on"] else "OFF  [E]")

	for d in level.doors:
		_doors.append(_make_door(d["cell"], _ch_color(d["ch"]), false, d))
	for lk in level.locks:
		_doors.append(_make_door(lk["cell"], Gfx.GOLD, true))
		var lkd: Dictionary = lk
		for side in [-1.0, 1.0]:
			var off := Vector3(0, 0, 0.45 * side) if _horizontal(lk["cell"]) else Vector3(0.45 * side, 0, 0)
			_hint(self, c3(lk["cell"], 1.8) + off, Gfx.GOLD, func():
				return "" if lkd["open"] else "NEEDS KEY")

	for z in level.lasers:
		var root := Node3D.new()
		root.position = c3(z["cell"])
		if not _horizontal(z["cell"]):
			root.rotation.y = PI / 2
		add_child(root)
		for x in [-0.92, 0.92]:
			PropParts.attach(root, PropParts.get_part("laser_post"), Vector3(x, 0, 0))
			_add(Cute.sphere(0.05), _glow(Gfx.DANGER, 3.0), root, Vector3(x, 1.95, 0))
			for i in 4:
				_add(Cute.cyl(0.03, 0.03), _glow(Gfx.DANGER, 4.0), root, Vector3(x - signf(x) * 0.07, 0.3 + i * 0.42, 0)).rotation.z = PI / 2
		var beams := Node3D.new()
		root.add_child(beams)
		var bm := _shader_mat(LASER_SHADER)
		bm.set_shader_parameter("seed", float(_hash(z["cell"].x, z["cell"].y)))
		bm.set_shader_parameter("col", Gfx.LASER)     # (Palette: colour-blind modes recolour the beams)
		for i in 4:
			var beam := _add(Cute.cyl(0.045, 1.84), bm, beams, Vector3(0, 0.3 + i * 0.42, 0))
			beam.rotation.z = PI / 2
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var light := _light(root, Vector3(0, 1.0, 0), Gfx.LASER.lerp(Color.WHITE, 0.08), 1.5, 4.0)
		_lasers.append({"z": z, "beams": beams, "light": light, "mat": bm, "pal": Palette.mode})

	for it in level.items:
		var node := _make_item(it["kind"])
		add_child(node)
		_items.append({"it": it, "node": node})
		if it["kind"] != "coin":
			var itd: Dictionary = it
			var label: String = {"key": "KEY  [E]", "loot": "LOOT  [E]", "gold": "GOLD BAR (heavy)  [E]", "gem": "DIAMOND  [E]",
				"card": "KEYCARD  [E]"}.get(it["kind"], "[E]")
			_hint(node, Vector3(0, 0.62, 0), Gfx.GOLD, func():
				return label if itd["carrier"] == null and itd["fly"] <= 0.0 and not itd["locked"] and int(itd.get("guard", -1)) < 0 else "")
		if it["safe"]:
			_safes.append(_make_safe(it))
	_build_coop()
	Devices3D.build(self, level)

	for tc in level.terminals:
		_make_terminal(tc)
	for g in level.guards:
		_guards.append(_make_guard(GuardTypes.type_of(g)))
		var gd: Dictionary = g
		_fogables.append([_guards[-1]["root"], func(): return Level.cell_of(gd["pos"])])
	for c in level.cams:
		_cams.append(_make_camera(c))
		var cc := Level.cell_of(c["pos"])
		_fogables.append([_cams[-1]["sign"].get_parent(), func(): return cc])
	for e in _items:
		var itd: Dictionary = e["it"]
		_fogables.append([e["node"], func(): return Level.cell_of(itd["pos"]), false])   # update() sets it every frame


func _wire(a: Vector3, b: Vector3, mat: Material) -> void:
	var len := a.distance_to(b)
	if len < 0.05:
		return
	var mi := _add(_box(Vector3(0.06, 0.01, len)), mat, self, (a + b) / 2.0)
	mi.look_at(b, Vector3.UP)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _make_door(c: Vector2i, col: Color, is_lock: bool, dd := {}) -> Dictionary:
	var root := Node3D.new()
	root.position = c3(c)
	if not _horizontal(c):
		root.rotation.y = PI / 2
	add_child(root)
	var slab := Node3D.new()
	slab.set_meta("no_merge", true)     # (it opens: scripts/static_merge.gd leaves it alone)
	root.add_child(slab)
	var vault := c == VaultEntry.cell(level)
	if vault:      # (the one round door in the building: a key door that wasn't the vault looked like it)
		PropParts.attach(slab, PropParts.get_part("vault_slab"))
		PropParts.attach(root, PropParts.get_part("door_frame"))
		var wheel := Node3D.new()
		wheel.position = Vector3(0, 1.2, -0.3)
		slab.add_child(wheel)
		PropParts.attach(wheel, PropParts.get_part("vault_wheel"))
		if is_lock:       # (a lit keyhole only where a key fits)
			var hole := _add(Cute.cyl(0.03, 0.02), _glow(Gfx.GOLD, 3.0), slab, Vector3(-0.55, 1.2, -0.265))
			hole.rotation.x = PI / 2
		var vd := {"cell": c, "slab": slab, "lock": is_lock, "heavy": true, "open": 0.0, "wheel": wheel}
		if vault:
			_vault_sign(root, slab, vd, [] if is_lock else dd.get("chs", []))
		return vd
	if level.secrets.has(c):
		return _make_secret_door(c, root, slab)
	var chs: Array = dd.get("chs", [])
	if level.rush and not chs.is_empty() and chs[0] in level.def["weak"]:
		return _make_cracked_door(c, root, slab)
	for side in [-1.0, 1.0]:
		# frame lamps (one per channel the door needs) and the channel's engraved icon
		for k in chs.size():
			var x := (k - (chs.size() - 1) / 2.0) * 0.32
			var lm := StandardMaterial3D.new()
			lm.albedo_color = Color(0.12, 0.12, 0.13)
			lm.emission_enabled = true
			lm.emission = _ch_color(chs[k])
			lm.emission_energy_multiplier = 0.15
			_add(Cute.sphere(0.07), lm, root, Vector3(x, WALL_H - 0.12, 0.2 * side))
			_add(_box(Vector3(0.22, 0.08, 0.05)), Cute.pbr(Color(0.1, 0.1, 0.11), 0.4, 0.6), root, Vector3(x, WALL_H - 0.12, 0.17 * side))
			_door_lamps.append([lm, chs[k]])
		if not chs.is_empty():
			_icon(chs[0], slab, Vector3(0, 1.98, 0.17 * side), Vector3(PI / 2 * side, 0, 0), 0.2)
	PropParts.attach(slab, PropParts.get_part("door", col))
	PropParts.attach(root, PropParts.get_part("door_frame"))
	for z in [-0.172, 0.172]:
		_add(_box(Vector3(1.7, 0.05, 0.01)), _glow(col, 2.0), slab, Vector3(0, 0.38, z))
	if is_lock:       # a big brass padlock over the push bar, its keyhole lit
		for side in [-1.0, 1.0]:
			var pl := Node3D.new()
			pl.position = Vector3(0, 1.06, 0.24 * side)
			pl.rotation.y = 0.0 if side > 0.0 else PI
			slab.add_child(pl)
			var brass := Cute.pbr(Gfx.GOLD, 0.35, 0.7)
			_add(_box(Vector3(0.34, 0.28, 0.1)), brass, pl)
			_add(Cute.torus(0.08, 0.125), Cute.pbr(Color(0.75, 0.77, 0.8), 0.3, 0.8), pl, Vector3(0, 0.15, 0)).rotation.x = PI / 2
			_add(Cute.cyl(0.035, 0.02), _glow(Gfx.GOLD, 3.0), pl, Vector3(0, 0.03, 0.055)).rotation.x = PI / 2
			_add(_box(Vector3(0.025, 0.09, 0.02)), _glow(Gfx.GOLD, 3.0), pl, Vector3(0, -0.03, 0.055))
	return {"cell": c, "slab": slab, "lock": is_lock, "open": 0.0}


## The vault's own face: a lit "VAULT" board over the door on both sides, a lamp per thing that
## must be done (dim red, then green), the mark of the channel its switches carry, and a gold ring
## that reads in the dark. No light nodes: glowing materials only (the web build draws it too).
func _vault_sign(root: Node3D, slab: Node3D, vd: Dictionary, chs: Array) -> void:
	var need := int(VaultEntry.status(level).get("need", 1))
	var lamps: Array = []
	for k in need:
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color(0.12, 0.12, 0.13)
		lm.emission_enabled = true
		lm.emission = Gfx.DANGER
		lm.emission_energy_multiplier = 0.9
		lamps.append(lm)
	for side in [-1.0, 1.0]:
		var n := Node3D.new()
		n.rotation.y = 0.0 if side > 0.0 else PI
		root.add_child(n)
		_add(_box(Vector3(1.86, 0.36, 0.1)), Cute.pbr(Color(0.07, 0.07, 0.085), 0.4, 0.5), n, Vector3(0, 2.08, 0.34))
		for y in [1.915, 2.245]:
			_add(_box(Vector3(1.86, 0.022, 0.02)), _glow(Gfx.GOLD, 1.6), n, Vector3(0, y, 0.395))
		var l := _label("VAULT", 64, Gfx.GOLD.lightened(0.25), n, Vector3(0, 2.08, 0.396), false)
		l.font = Gfx.display()
		l.pixel_size = 0.0042
		for k in lamps.size():
			_add(Cute.sphere(0.045), lamps[k], n, Vector3(0.5 + (k % 3) * 0.14, 2.08 if need <= 3 else 2.14 - 0.12 * (k / 3), 0.4))
		for k in mini(chs.size(), 3):
			_icon(chs[k], n, Vector3(-0.56 - k * 0.24, 2.08, 0.398), Vector3(PI / 2, 0, 0), 0.2)
		var tm := TorusMesh.new()
		tm.inner_radius = 0.87
		tm.outer_radius = 0.9
		tm.rings = 48
		tm.ring_segments = 6
		var ring := _add(tm, _glow(Gfx.GOLD, 1.1), slab, Vector3(0, 1.2, 0.235 * side))
		ring.rotation.x = PI / 2
	vd["lamps"] = lamps
	vd["lit"] = -1


func _make_item(kind: String) -> Node3D:
	var root := Node3D.new()
	root.set_meta("no_merge", true)
	var spin := Node3D.new()
	spin.name = "spin"
	root.add_child(spin)
	match kind:
		"key":
			var gold := Cute.toon(Gfx.GOLD, Color.WHITE, 0.0, 0.95)
			var ring := _add(Cute.torus(0.08, 0.17), gold, spin, Vector3(-0.2, 0, 0))
			ring.rotation.x = PI / 2
			var shaft := _add(Cute.cyl(0.035, 0.42), gold, spin, Vector3(0.1, 0, 0))
			shaft.rotation.z = PI / 2
			_add(_box(Vector3(0.05, 0.12, 0.05)), gold, spin, Vector3(0.22, -0.07, 0))
			_add(_box(Vector3(0.05, 0.09, 0.05)), gold, spin, Vector3(0.3, -0.06, 0))
			_light(root, Vector3.ZERO, Gfx.GOLD, 0.6, 1.5)
		"gold":
			PropParts.attach(spin, PropParts.get_part("gold_bar"))
			_light(root, Vector3.ZERO, Gfx.GOLD, 0.9, 2.0)
		"gem":
			PropParts.attach(spin, {"main": PropParts.jewel()})
			_light(root, Vector3.ZERO, Color(0.5, 0.9, 1.0), 1.0, 2.5)
		"card":
			Devices3D.make_card(self, spin, root)
		"coin":
			var coin := _add(Cute.cyl(0.18, 0.05), Cute.toon(Color(1.0, 0.8, 0.2), Color.WHITE, 0.0, 0.95), spin, Vector3.ZERO)
			coin.rotation.x = PI / 2
			for side in [1.0, -1.0]:
				var l := _label("$", 64, Color(0.75, 0.5, 0.05), spin, Vector3(0, 0, 0.03 * side), false)      # (facing out: inside out it read mirrored)
				l.pixel_size = 0.003
				if web_lite:
					l.visibility_range_end = WEB_LABEL_RANGE * 0.6
				if side < 0:
					l.rotation.y = PI
		_:
			PropParts.attach(spin, PropParts.get_part("loot_bag"))
			for side in [1.0, -1.0]:
				var l := _label("$", 90, Color(0.4, 0.25, 0.05), spin, Vector3(0, 0.0, 0.325 * side), false)
				l.pixel_size = 0.005
				if web_lite:
					l.visibility_range_end = WEB_LABEL_RANGE * 0.6
				if side < 0:
					l.rotation.y = PI
			_light(root, Vector3(0, 0.3, 0), Gfx.GOLD, 1.2, 2.5)
	if Art.new_look() and kind not in ["key", "card"]:
		ArtKit.loot_glow(root, 1.25 if kind in ["gold", "gem", "coin"] else 1.7, 0.15)   # loot: the warm halo (ART_BIBLE.md)
	return root


## A chunky safe around the loot. Its lid swings open once someone cracks it.
func _make_safe(it: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.position = p3(it["start"])
	root.scale = Vector3.ONE * 0.8
	root.set_meta("no_merge", true)     # (it rolls to a new spot in the moving-safe twist)
	add_child(root)
	PropParts.attach(root, PropParts.get_part("safe"))
	var hinge := Node3D.new()
	hinge.position = Vector3(0, 0.85, -0.48)
	root.add_child(hinge)
	PropParts.attach(hinge, PropParts.get_part("safe_lid"))
	var led := _add(Cute.sphere(0.03), _glow(Gfx.DANGER, 4.0), root, Vector3(0.3, 0.72, 0.5))
	var itd: Dictionary = it
	_hint(root, Vector3(0, 1.45, 0), Gfx.GOLD, func():
		return "SAFE: CRACK IT  [E]" if itd["locked"] else "")
	var out := {"it": it, "hinge": hinge, "led": led, "open": 0.0, "root": root}
	if int(level.twist.get("id", 0)) == Twists.MOVE:
		# the moving-safe twist (twists.gd): the strongroom is dark, so once the safe rolls it
		# gets a soft warm glow and a gold ring on the floor round it, to read from across
		# the room (presentation only)
		var col: Color = Twists.info(Twists.MOVE)["col"]
		var lt := OmniLight3D.new()
		lt.light_color = col
		lt.light_energy = 0.0
		lt.omni_range = 3.2
		lt.omni_attenuation = 1.6
		lt.shadow_enabled = false
		lt.position = Vector3(0, 1.3, 0.35)
		lt.visible = false
		root.add_child(lt)
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.albedo_color = Color(col, 0.0)
		rm.emission_enabled = true
		rm.emission = col
		rm.emission_energy_multiplier = 1.6
		var ring := MeshInstance3D.new()
		ring.mesh = _ping_ring()
		ring.material_override = rm
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.scale = Vector3(0.82, 0.6, 0.82)
		ring.position = Vector3(0, 0.04, 0)
		ring.visible = false
		root.add_child(ring)
		out["glow"] = lt
		out["ring"] = ring
		out["glow_k"] = 0.0
	return out


## The moving safe's glow (see _make_safe): bright while it rolls, then a soft breathing glow
## where it stopped, until it's cracked. Off before it moves and every new loop.
func _safe_glow(s: Dictionary, rolling: bool, delta: float) -> void:
	var it: Dictionary = s["it"]
	var moved: bool = bool(level.twist_state.get("moved", false)) and it["locked"] and it["carrier"] == null and not it["gone"]
	var want := 1.0 if rolling else (0.6 + 0.15 * sin(_t * 2.4) if moved and not Gfx.calm_fx else (0.6 if moved else 0.0))
	s["glow_k"] = move_toward(float(s["glow_k"]), want, delta * (3.0 if want > float(s["glow_k"]) else 1.5))
	var k: float = s["glow_k"]
	var lt: OmniLight3D = s["glow"]
	var ring: MeshInstance3D = s["ring"]
	lt.visible = k > 0.01 and not web_lite
	lt.light_energy = 1.8 * k
	ring.visible = k > 0.01
	var rm := ring.material_override as StandardMaterial3D
	var col := rm.albedo_color
	col.a = 0.85 * k
	rm.albedo_color = col


## Security terminal: a desk with a glowing monitor. Whoever stands here sees the
## safe's sweet spots and can talk the cracker through it.
func _make_terminal(cell: Vector2i) -> void:
	var root := Node3D.new()
	root.position = p3(Level.center(cell))
	root.scale = Vector3.ONE * 0.8
	add_child(root)
	PropParts.attach(root, PropParts.get_part("terminal"))
	_add(_box(Vector3(0.58, 0.38, 0.01)), _glow(Color(0.3, 1.0, 0.6), 2.5), root, Vector3(0, 1.0, -0.095))
	var lt := OmniLight3D.new()
	lt.light_color = Color(0.4, 1.0, 0.6)
	lt.light_energy = 1.2
	lt.omni_range = 2.2
	lt.position = Vector3(0, 1.1, 0.2)
	root.add_child(lt)
	lt.visible = not web_lite
	var lv := level
	var c := cell
	_hint(root, Vector3(0, 1.6, 0), Color(0.45, 1.0, 0.65), func():
		for a in lv._actors:
			if not a.cuffed and a.position.distance_to(Level.center(c)) <= 1.25 * Level.TILE:
				return "TERMINAL: %s IS GUIDING THE SAFE" % a.tag
		return "TERMINAL: STAND HERE TO GUIDE THE SAFE CRACKER")


func _make_guard(kind := "guard") -> Dictionary:
	var c := GuardModels.make(kind) if GuardModels.has_model(kind) else (Cute.watchman() if Art.new_look() else Cute.guard())   # archetypes: guards/guard_models.gd
	GuardModels.bake(c, kind)
	c["root"].set_meta("no_merge", true)
	add_child(c["root"])
	c["seed"] = float(get_child_count() % 17) * 0.37
	var spot := SpotLight3D.new()
	spot.position = Vector3(0, 0, -0.31)
	spot.rotation.x = deg_to_rad(-14)
	if kind == "drone":
		spot.position = Vector3(0, -0.08, 0)
		spot.rotation.x = deg_to_rad(-62)     # a pool of light just ahead of it
	elif kind == "hound" or kind == "pup" or kind == "cat":
		spot.position = Vector3(0, 0, -0.05)
		spot.rotation.x = deg_to_rad(-20)
	spot.shadow_blur = 1.5
	spot.light_color = Color(1.0, 0.93, 0.75)
	spot.light_energy = 3.4
	spot.shadow_enabled = true
	spot.light_volumetric_fog_energy = 1.5
	c["rhand"].add_child(spot)
	c["spot"] = spot
	c["sign"] = _label("", 80, Gfx.GOLD, c["root"], Vector3(0, 2.0, 0))
	c["bubble"] = _label("", SpeechBubble.FONT, Color(0.95, 0.96, 0.98), c["root"], Vector3(0, 1.75, 0))
	SpeechBubble.attach(c["bubble"])     # his lines on a rounded bubble (readable over bright lamps)
	if Art.new_look():
		Cute.guard_rim(c["root"])
	if kind == "drone":
		c["sign"].position.y = 2.55
		c["bubble"].position.y = 2.25
	return c


## Guard body language on top of Cute.animate_guard (visual only): the walkie-talkie goes up
## to the mouth on the radio, the head swings side to side while looking around, he leans in
## while investigating, and bobs and gestures with the flashlight while chatting.
func _guard_pose(n: Dictionary, g: Dictionary, st: int, delta: float) -> void:
	var k := minf(1.0, delta * 10.0)
	var head: Node3D = n["head"]
	var pivot: Node3D = n["pivot"]
	var lh: Node3D = n["lhand"]
	var rh: Node3D = n["rhand"]
	if g.get("radio_t", 0) > 0:
		lh.position = lh.position.lerp(Vector3(-0.3, 1.32, -0.35), k)
		head.rotation.z = 0.12
	match st:
		Level.G_LOOK:
			head.rotation.y = sin(_t * 5.0) * 0.6
			head.rotation.x = 0.08
			rh.rotation.y = sin(_t * 2.5) * 0.5                 # flashlight sweep
		Level.G_SUSPICIOUS:
			head.rotation.z = 0.22                     # head tilt: "?"
			pivot.rotation.x = lerpf(pivot.rotation.x, -0.08, k)
		Level.G_INVESTIGATE:
			pivot.rotation.x = lerpf(pivot.rotation.x, -0.14, k)   # leaning in, flashlight first
			rh.position = rh.position.lerp(Vector3(0.45, 1.05, -0.4), k)
		Level.G_TALK:
			pivot.position.y = 0.03 * absf(sin(_t * 4.0))         # a chuckle bounce
			head.rotation.z = sin(_t * 2.2) * 0.12
			rh.position = rh.position.lerp(Vector3(0.5, 0.95 + 0.12 * sin(_t * 3.0), -0.3), k)
		_:
			# patrol strut: chest out, a touch leaned back (the crew hunch forward and hop)
			pivot.rotation.x = lerpf(pivot.rotation.x, 0.05 if Art.new_look() else 0.0, k)
			rh.rotation.y = lerpf(rh.rotation.y, 0.0, k)
			rh.position = rh.position.lerp(Vector3(0.58, 0.85, -0.2), k)


const SENSE_R := 2.6                         # tiles: an echo this close makes a calm guard glance round


## A calm guard "feels" an echo he can't see: the head turns slowly towards it, holds, and
## when it has gone he gives a puzzled head-scratch. Render only: it reads the actors and
## the guard and writes nothing but the figure (applied right after the animators set the head).
func _echo_sense(n: Dictionary, g: Dictionary, dt: float, calm: bool) -> void:
	var best := SENSE_R * Level.TILE
	var target := Vector2.INF
	if calm:
		for a: Actor in level._actors:
			if a.is_ghost and not a.cuffed:
				var d := a.position.distance_to(g["pos"])
				if d < best:
					best = d
					target = a.position
	var k: float = n.get("es_k", 0.0)
	k = move_toward(k, 1.0 if target != Vector2.INF else 0.0, dt * (1.2 if target != Vector2.INF else 0.8))
	if k < float(n.get("es_k", 0.0)) and float(n.get("es_k", 0.0)) > 0.85 and float(n.get("es_cd", 0.0)) <= 0.0:
		Cute.trigger(n, "scratch")       # "...must be the draught"
		n["es_cd"] = 12.0
	n["es_cd"] = float(n.get("es_cd", 0.0)) - dt
	n["es_k"] = k
	if target != Vector2.INF:
		n["es_to"] = target
	if k <= 0.001 or not n.has("es_to"):
		return
	var root: Node3D = n["root"]
	var d3: Vector3 = root.basis.inverse() * (p3(n["es_to"]) - root.position)
	var yaw := clampf(atan2(-d3.x, -d3.z), -0.9, 0.9)
	var e := k * k * (3.0 - 2.0 * k)
	var head: Node3D = n["head"]
	head.rotation.y = lerpf(head.rotation.y, yaw, e * 0.8)
	head.rotation.x += 0.06 * e                          # a slight chin-down "hm?"


## Spawn one world puff (render only). No-op in the browser.
func puff(pos: Vector3, vel: Vector3, col: Color, size: float, life: float) -> void:
	if web_lite or float(load("res://scripts/hud_fx.gd").density()) <= 0.0:     # (HudFx by path: scripts/web_loader.gd) none in the browser or on Particle density Low
		return
	if _puffs == null or not is_instance_valid(_puffs):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = Cute.csphere(0.5)
		mm.instance_count = PUFF_N
		mm.visible_instance_count = 0
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.vertex_color_use_as_albedo = true
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_puffs = MultiMeshInstance3D.new()
		_puffs.multimesh = mm
		_puffs.material_override = mat
		_puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_puffs.custom_aabb = AABB(Vector3(-500, -10, -500), Vector3(1000, 30, 1000))
		add_child(_puffs)
	if _puff.size() >= PUFF_N:
		_puff.pop_front()
	_puff.append([pos, vel, 0.0, life, col, size])


## A soft ring of `n` dust puffs at a crew member's feet (landing / sprint step).
func _dust_ring(at: Vector3, n: int, k: float) -> void:
	for i in n:
		var a := TAU * (float(i) + 0.5 * fposmod(sin(float(i) * 12.9898 + _t * 78.233) * 43758.5453, 1.0)) / float(n)   # (no global RNG: never touch the sim's)
		puff(at + Vector3(cos(a), 0.0, sin(a)) * 0.12 + Vector3(0, 0.06, 0), Vector3(cos(a) * 0.9, 0.35, sin(a) * 0.9) * k,
			DUST, 0.16 * k + 0.05, 0.45)


func _update_puffs(delta: float) -> void:
	if _puffs == null or not is_instance_valid(_puffs):
		return
	var mm := _puffs.multimesh
	var i := 0
	while i < _puff.size():
		var p: Array = _puff[i]
		p[2] = float(p[2]) + delta
		if float(p[2]) >= float(p[3]):
			_puff.remove_at(i)
			continue
		var v: Vector3 = p[1]
		p[0] = (p[0] as Vector3) + v * delta
		p[1] = v * maxf(0.0, 1.0 - delta * 3.5) + Vector3(0, -0.4 * delta, 0)
		i += 1
	mm.visible_instance_count = _puff.size()
	_puffs.visible = not _puff.is_empty()
	for j in _puff.size():
		var p: Array = _puff[j]
		var u := float(p[2]) / float(p[3])
		var s := float(p[5]) * (0.6 + 0.8 * sqrt(u))           # it billows out ...
		mm.set_instance_transform(j, Transform3D(Basis.from_scale(Vector3.ONE * s), p[0]))
		mm.set_instance_color(j, (p[4] as Color) * (1.0 - u) * (1.0 - u))   # ... and fades


## Doors with life (render only): an ordinary door stretches as it whooshes up and lands
## with a squash; the vault door rumbles for a heavy start, then bursts a ring of gold
## sparkles as it clears the frame.
func _door_life(d: Dictionary, was: float, delta: float) -> void:
	var slab: Node3D = d["slab"]
	var now: float = d["open"]
	var moving := absf(now - was) > 0.0001
	if not moving and d.get("sq_rest", true):
		return                                   # idle door: nothing to write
	if not d.get("heavy", false):
		var t: float = d.get("sq_t", 9.0)
		t = 0.0 if moving else t + delta
		d["sq_t"] = t
		d["sq_rest"] = not moving and t >= 0.28
		if d["sq_rest"]:
			slab.scale = Vector3.ONE
			return
		var str_k := 1.0 if moving else 0.0
		var land := sin(minf(t / 0.28, 1.0) * PI) * exp(-t * 6.0) if t < 0.28 and was > 0.0 else 0.0
		var sy := 1.0 + 0.05 * str_k - 0.1 * land
		slab.scale = Vector3(1.0 / sqrt(sy), sy, 1.0)
		return
	d["sq_rest"] = not moving
	if moving and now > was:
		var rumble := (1.0 - now) * clampf(now * 8.0, 0.0, 1.0)
		slab.position.x = sin(_t * 47.0) * 0.012 * rumble
		if was < 0.15 and now >= 0.15 and not d.get("burst", false):
			d["burst"] = true
			var root := slab.get_parent() as Node3D
			for i in 10:             # dust kicked off the sill as the slab grinds free
				var a2 := float(i) / 9.0 * 2.0 - 1.0
				puff(root.position + root.basis * Vector3(a2 * 0.9, 0.08, 0.35 * (1.0 if i % 2 == 0 else -1.0)),
					root.basis * Vector3(a2 * 0.5, 0.35, 0.6 * (1.0 if i % 2 == 0 else -1.0)), Color(0.55, 0.5, 0.45) * 0.7, 0.13, 1.3)
			for i in 14:
				var a := TAU * float(i) / 14.0
				var dir := root.basis * Vector3(cos(a) * 1.0, sin(a) * 0.8 + 0.4, 0.0)
				puff(root.position + Vector3(0, 1.2, 0) + root.basis.z * 0.3 * (1.0 if i % 2 == 0 else -1.0), dir * 1.8,
					Gfx.GOLD * 1.7, 0.11, 0.9)
	else:
		slab.position.x = 0.0
	if now < 0.01:
		d["burst"] = false


func _make_camera(c: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.position = p3(c["pos"], WALL_H - 0.4)
	add_child(root)
	PropParts.attach(root, PropParts.get_part("camera_mount"))
	var head := Node3D.new()
	head.set_meta("no_merge", true)
	root.add_child(head)
	PropParts.attach(head, PropParts.get_part("camera_head"))
	var led := _add(Cute.sphere(0.022), _glow(Gfx.DANGER, 5.0), head, Vector3(0.08, 0.06, -0.43))
	var spot := SpotLight3D.new()
	spot.position = Vector3(0, 0, -0.55)
	spot.light_color = Color(1.0, 0.95, 0.6)
	spot.light_energy = 4.0
	spot.light_volumetric_fog_energy = 2.0
	spot.spot_range = float(c["range"]) * S * 1.4
	spot.spot_angle = rad_to_deg(float(c["fov"]) / 2.0)
	head.add_child(spot)
	var tilt := atan2(2.4, float(c["range"]) * S * 0.65)
	var sign := _label("", 80, Gfx.GOLD, root, Vector3(0, 0.8, 0))
	return {"c": c, "head": head, "spot": spot, "led": led, "tilt": tilt, "sign": sign}


func _make_character(a: Actor) -> Dictionary:
	var c := Cute.thief(a.color if not a.cop else Color(0.16, 0.24, 0.46).lerp(a.color, 0.12), a.is_ghost, \
		Cosmetics.look_of(a.player) if not a.cop else {"body": "officer", "hat": "officer", "hat_col2": a.color, "mask": Cosmetics.look_of(a.player).get("mask", "band")})   # progression hook: wardrobe (visual only)
	c["root"].set_meta("no_merge", true)
	add_child(c["root"])
	c["actor"] = a
	c["seed"] = float(hash(a.tag) % 100) * 0.13
	if a.is_ghost:
		Cute.trigger(c, "pop")     # an echo arrives with a soft pop-in
		c["model"].scale = Vector3.ONE * 0.01
	if a.is_ghost:
		for m in c["root"].find_children("*", "MeshInstance3D", true, false):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c["tag"] = _label(a.tag if a.is_ghost else "PLAYER " + a.player, 26,
		a.color.lerp(Color.WHITE, 0.3) if a.is_ghost else a.color, c["root"], Vector3(0, 1.6, 0))
	c["alert"] = _label("!", 80, Gfx.DANGER, c["root"], Vector3(0, 1.8, 0))
	c["alert"].visible = false
	var shaded: Array = []
	var lit: Array = []     # self-lit eye glints / earpiece LED (plain materials: hidden instead)
	for m: MeshInstance3D in c["root"].find_children("*", "MeshInstance3D", true, false):
		(shaded if m.material_override is ShaderMaterial else lit).append(m)
	c["shaded"] = shaded
	c["lit"] = lit
	c["fade"] = 1.0
	if a.is_ghost:
		# the tint ladder: which loop this echo is from ("A3" -> 2), on its hologram shell
		var k := clampi(int(a.tag.substr(1)) - 1, 0, 3) if a.tag.length() > 1 else 0
		for m: MeshInstance3D in shaded:
			if m.material_override is ShaderMaterial and (m.material_override as ShaderMaterial).shader == Cute._holo_shader:
				m.set_instance_shader_parameter("echo_k", float(k))
		c["echo_k"] = k
		_echo_trail(c)
	return c


const TRAIL_N := 10          # wisps in an echo's trail
const TRAIL_EVERY := 0.07    # s between wisps


## An echo's faint trail: a few fading wisps where it has just been, one MultiMesh (one draw)
## per echo, additive and unshaded (no transparency sorting). Render only.
func _echo_trail(c: Dictionary) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Cute.csphere(0.07)
	mm.instance_count = TRAIL_N
	mm.visible_instance_count = 0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.top_level = true
	c["root"].add_child(mmi)
	c["trail"] = mmi
	c["trail_pts"] = []
	c["trail_t"] = 0.0
	var base: Color = c.get("tint", Gfx.GHOST_TINT)
	c["trail_col"] = [base, base.lerp(Color(0.45, 0.5, 1.0), 0.85), base.lerp(Color(0.75, 0.38, 1.0), 0.9),
		base.lerp(Color(1.0, 0.45, 0.85), 0.9)][int(c.get("echo_k", 0))]   # the same ladder as Cute HOLO


func _update_trail(c: Dictionary, delta: float, moving: bool) -> void:
	var mmi: MultiMeshInstance3D = c.get("trail")
	if mmi == null:
		return
	var pts: Array = c["trail_pts"]
	c["trail_t"] = float(c["trail_t"]) + delta
	var root: Node3D = c["root"]
	var changed := false
	if float(c["trail_t"]) >= TRAIL_EVERY:
		c["trail_t"] = 0.0
		if moving and root.visible:
			pts.push_front(root.position + Vector3(0, 0.42, 0))
			changed = true
		elif not pts.is_empty():
			pts.pop_back()               # standing still: the trail drains away
			changed = true
		while pts.size() > TRAIL_N:
			pts.pop_back()
	var mm := mmi.multimesh
	mmi.visible = root.visible and not pts.is_empty()
	if not mmi.visible or not changed:
		return                           # (rewritten only when a wisp is added or drained)
	var col: Color = c["trail_col"]
	mm.visible_instance_count = pts.size()
	for i in pts.size():
		var u := float(i + 1) / float(TRAIL_N + 1)
		var s := (1.0 - u) * 1.1
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * s), pts[i] + Vector3(0, 0.04 * sin(float(i) * 1.7), 0)))
		mm.set_instance_color(i, col * (0.55 * (1.0 - u)))


const NEAR_FADE := Vector2(0.7, 1.15)   # m from a camera to a crew member's body: gone .. solid
const BODY_R := 0.55                     # m: a crew member's round body, for the sight-line test
const OCCLUDE_GAP := 0.22                # rad of clear view past the body before it is solid again
const OCCLUDE_MIN := 0.22                # an occluding crew mate stays a faint dither
const SELF_FADE := Vector2(1.0, 1.75)    # m from your own third-person camera to your body: faint .. solid
const SELF_MIN := 0.3                    # squeezed in (a duct, a wall at your back): a see-through dither


## How visible crew member `a` should be: the lowest over all player cameras.
func _crew_fade(a: Actor, pos: Vector3) -> float:
	var f := 1.0
	var body := pos + Vector3(0, 0.6, 0)
	for e in eyes:
		if e["me"] == a:
			# your own body in third person (focus != cam): dithers out as the camera is
			# squeezed in against it, so it never fills the screen
			if e["focus"] != e["cam"]:
				var ds: float = (e["cam"] as Vector3).distance_to(body)
				# (a wall right behind you: the camera is over your head, and all that is left in
				# the picture is half a hat in the corner: that goes altogether)
				var gone := smoothstep(0.2, 0.6, float(e.get("tight", 0.0)))
				f = minf(f, lerpf(SELF_MIN, 1.0, smoothstep(SELF_FADE.x, SELF_FADE.y, ds)) * (1.0 - gone))
			continue
		var cam: Vector3 = e["cam"]
		var dc := cam.distance_to(body)
		var far := 1.6 if a.is_ghost else 1.0     # (starting next to your own echo, it filled half the view)
		f = minf(f, smoothstep(NEAR_FADE.x * far, NEAR_FADE.y * far, dc))
		var focus: Vector3 = e["focus"]
		var seg := focus - cam
		var to := body - cam
		var along := to.dot(seg.normalized()) if seg.length_squared() > 0.01 else -1.0
		if along > 0.0 and along < seg.length() + 0.6:
			# in front of the player on the third-person sight line (or standing in them):
			# compare the angle off the sight line with the body's angular size from the lens
			var gap := to.angle_to(seg) - atan(BODY_R / maxf(dc, 0.1))
			var faint := OCCLUDE_MIN * smoothstep(1.2, 1.9, dc)    # right at the lens: gone
			f = minf(f, lerpf(faint, 1.0, smoothstep(0.0, OCCLUDE_GAP, gap)))
	return f


func _apply_fade(c: Dictionary, f: float) -> void:
	f = snappedf(f, 0.05)
	if is_equal_approx(f, c["fade"]):
		return
	c["fade"] = f
	for m: MeshInstance3D in c["shaded"]:
		m.set_instance_shader_parameter("fade", f)
	for m: MeshInstance3D in c["lit"]:
		m.visible = f > 0.5


# ---------------------------------------------------------------- per-frame update

func render_pos(a: Actor) -> Vector2:
	var p := a.prev_position.lerp(a.position, Engine.get_physics_interpolation_fraction())
	return p if huddle.is_empty() or not huddle.has(a) else p.lerp(huddle[a], _huddle_k)


# ---- the win's huddle: the crew nearby scamper together for the group shot (render only: their
# places in the sim never change; render_pos moves the figure, the bag and the camera alike)
var huddle := {}                   # Actor -> its place in the row (sim px)
var huddle_dir := Vector2.ZERO     # where the row faces, and the camera stands
var _huddle_k := 0.0
const HUDDLE_GAP := 1.2            # m between two raccoons
const HUDDLE_FROM := 0.1           # s into the scene...
const HUDDLE_TO := 0.85            # ...and when the last egg arrives


## Sight and a floor all the way from `a` to `b` (sim px)?
func _open_line(a: Vector2, b: Vector2) -> bool:
	var n := maxi(1, int(a.distance_to(b) / (Level.TILE * 0.25)))
	for i in n + 1:
		var q := a.lerp(b, float(i) / n)
		var c := Vector2i(floori(q.x / Level.TILE), floori(q.y / Level.TILE))
		if level.tile_at(c) != Level.FLOOR or level.blocks_sight(c):
			return false
	return true


## Places for the crew within 5 cells of whoever has the loot (or `me`): a row beside them, facing
## a side with room for the camera. Anyone round a corner, cuffed or climbing stays where they are.
func plan_huddle(me: Actor, crew: Array) -> void:
	huddle = {}
	huddle_dir = Vector2.ZERO
	_huddle_k = 0.0
	if me == null:
		return
	var mid := me
	for a in crew:
		if a.held != null and a.held["kind"] == "loot" and a.position.distance_to(me.position) < 5.0 * Level.TILE:
			mid = a
	var others: Array = []
	for a in crew:
		if a != mid and not a.cuffed and a.climb == 0 and a.position.distance_to(mid.position) < 5.0 * Level.TILE:
			others.append(a)
	if others.is_empty() or mid.climb > 0:
		return
	var f := Vector2(mid.facing).normalized() if Vector2(mid.facing).length() > 0.1 else Vector2(0, 1)
	var best := {}
	for turn in [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9, PI]:
		var dir := f.rotated(turn)
		if not _open_line(mid.position, mid.position + dir * 3.2 / S):
			continue
		var side := Vector2(-dir.y, dir.x)
		var row := {}
		var used := {}
		for slot in [1, -1, 2, -2, 3, -3]:
			var at: Vector2 = mid.position + side * slot * HUDDLE_GAP / S + dir * absf(slot) * 0.16 / S
			if not _open_line(mid.position, at):
				continue
			var who: Actor = null      # the nearest egg that can walk straight there takes it
			for a in others:
				if not used.has(a) and _open_line(a.position, at) and (who == null or a.position.distance_to(at) < who.position.distance_to(at)):
					who = a
			if who != null:
				used[who] = true
				row[who] = at
		if row.size() > best.size():
			best = row
			huddle_dir = dir
		if best.size() == others.size():
			break
	if not best.is_empty():
		best[mid] = mid.position
	huddle = best


func _huddle_step(bt: float) -> void:
	_huddle_k = smoothstep(HUDDLE_FROM, HUDDLE_TO, bt) if bt >= 0.0 and not Ui.calm_motion else 1.0      # (Reduce motion: the camera cuts, so do they)


## Is this figure on its way to its place in the row?
func _scampers(a: Actor) -> bool:
	return huddle.has(a) and _huddle_k > 0.0 and _huddle_k < 0.98 and a.position.distance_to(huddle[a]) > 0.3 / S


func update(delta: float, actors: Array, pings: Array, playing: bool) -> void:
	if level == null:
		return
	_t += delta
	_pmark = Time.get_ticks_usec() if WebProf.on else 0
	_ceiling_root.visible = ceiling_visible
	var frac := Engine.get_physics_interpolation_fraction()
	_busy = Gfx.busy_frame() and not _was_busy     # (never two frames in a row)
	_was_busy = _busy
	if not _busy:
		_calm_n += 1

	for d in _doors:
		var open := false
		if d["lock"]:
			open = level._lock_at[d["cell"]]["open"]
		else:
			open = level._door_at[d["cell"]]["open"]
		var was: float = d["open"]
		d["open"] = move_toward(d["open"], 1.0 if open else 0.0, delta * (5.0 if not d.get("heavy", false) else 1.8))
		if d.has("lamps"):       # the vault's sign: one lamp per thing done
			var vs := VaultEntry.status(level)
			var lit: int = int(vs["on"]) if not vs.is_empty() else (d["lamps"] as Array).size()
			if lit != int(d["lit"]):
				d["lit"] = lit
				for k in (d["lamps"] as Array).size():
					var lm: StandardMaterial3D = d["lamps"][k]
					lm.emission = Gfx.GOOD if k < lit else Gfx.DANGER
					lm.emission_energy_multiplier = 2.6 if k < lit else 0.9
		var e: float = d["open"] * d["open"] * (3.0 - 2.0 * d["open"])
		d["slab"].position.y = e * (WALL_H - 0.15)
		if d.has("wheel"):
			d["wheel"].rotation.z = e * TAU
		if Art.new_look() and not web_lite:
			_door_life(d, was, delta)
	_update_puffs(delta)

	for p in _plates:
		var on: bool = level.channels.get(p["p"]["ch"], false)
		p["top"].position.y = lerpf(p["top"].position.y, 0.03 if on else 0.08, delta * 20.0)
		p["ring"].material_override.emission_energy_multiplier = 5.0 if on else 0.8

	for b in _buttons:
		var lit: bool = b["b"]["timer"] > 0
		b["btn"].material_override.emission_energy_multiplier = 6.0 if lit else (
			0.8 * (0.6 + 0.8 * _idle_pulse(b["btn"].position.x)) if Art.new_look() and not b.has("wall") else 0.8)
		b["light"].light_energy = 3.0 if lit else 0.3
		b["btn"].position.y = 0.93 if lit else 0.97

	for l in _levers:
		var on: bool = l["l"]["on"]
		l["pivot"].rotation.z = lerp_angle(l["pivot"].rotation.z, deg_to_rad(-40.0 if on else 40.0), delta * 14.0)
		if Art.new_look():     # usable: the interact mint, breathing; thrown: good green
			l["lamp"].material_override.emission = Gfx.GOOD if on else Art.INTERACT
			l["lamp"].material_override.emission_energy_multiplier = 3.0 if on else 3.0 * _idle_pulse(1.3)
		else:
			l["lamp"].material_override.emission = Gfx.GOOD if on else Gfx.DANGER

	for z in _lasers:
		var active: bool = z["z"]["active"]
		if int(z.get("pal", 0)) != Palette.mode:     # Settings > Comfort > Colour-blind mode, mid-heist
			z["pal"] = Palette.mode
			(z["mat"] as ShaderMaterial).set_shader_parameter("col", Gfx.LASER)
			(z["light"] as Light3D).light_color = Gfx.LASER.lerp(Color.WHITE, 0.08)
		# switching: a 0.4 s stutter (off: the beams sputter and thin out; on: they blink in)
		if active != z.get("was", active):
			z["sw_t"] = _t
		z["was"] = active
		var su := (_t - float(z.get("sw_t", -9.0))) / 0.4
		var vis := active
		var thin := 1.0
		if su < 1.0:
			var blink := fposmod(sin(floorf(_t * 30.0) * 12.9898) * 43758.5453, 1.0) < (1.0 - su if not active else su)
			vis = blink
			thin = (1.0 - 0.7 * su) if not active else 1.0
		z["beams"].visible = vis
		if su < 1.2 and not active:
			(z["beams"] as Node3D).scale = Vector3(1.0, thin, thin)
		elif (z["beams"] as Node3D).scale != Vector3.ONE:
			(z["beams"] as Node3D).scale = Vector3.ONE
		z["light"].light_energy = (1.5 + 0.4 * sin(_t * 40.0)) if vis else 0.0

	for ch in _conduits:
		var on: bool = level.channels.get(ch, false)
		for m in _conduits[ch]:
			m.set_shader_parameter("on", 1.0 if on else 0.0)
			m.set_shader_parameter("show", 1.0 if (guided or not m.get_meta("secret", false) or _link_known(m)) else 0.0)
	for ch in _icon_mats:
		_icon_mats[ch].emission_energy_multiplier = 2.6 if level.channels.get(ch, false) else 0.35
	for lp in _door_lamps:
		lp[0].emission_energy_multiplier = 3.5 if level.channels.get(lp[1], false) else 0.12
	for f in _coop:
		f.call(delta)
	_update_tells()
	_prof("h3d_devices")

	_update_characters(delta, actors, playing)
	_crew_moments(pings)
	_prof("h3d_chars")
	for h in _hints:
		var l: Label3D = h[0]
		l.visible = guided and l.global_position.distance_to(view_pos) > 2.3
		if l.visible:
			l.text = h[1].call()

	for e in _items:
		var it: Dictionary = e["it"]
		var node: Node3D = e["node"]
		node.visible = not it["gone"]
		if it["gone"]:
			continue
		var carrier = it["carrier"]
		var spin: Node3D = e.get("spin")
		if spin == null:
			spin = node.get_node("spin")
			e["spin"] = spin
		var lay: int = self_layers.get(carrier, 1) if carrier != null else 1
		if e.get("layer", 1) != lay:
			set_layers(node, lay)
			e["layer"] = lay
		if carrier != null:
			if it["kind"] == "loot":
				# grabbed: it hops up over the head and drops into the bag on the back (0.3 s),
				# where the bag pops on (Cute: the "loot" bulge); from then on it's worn as the bag
				if not e.get("had", false):
					e["had"] = true
					e["arc_t"] = 0.0
					e["arc_from"] = node.position
				var at: float = e.get("arc_t", 9.0)
				if at < 0.3:
					at += get_process_delta_time()
					e["arc_t"] = at
					var k := clampf(at / 0.3, 0.0, 1.0)
					var cp := render_pos(carrier)
					var to := p3(cp, 0.75) - Vector3(carrier.facing.x, 0, carrier.facing.y) * 0.42
					node.position = (e["arc_from"] as Vector3).lerp(to, k) + Vector3(0, 0.7 * sin(k * PI), 0)
					node.scale = Vector3.ONE * (1.0 - 0.65 * k * k)
					spin.rotation.y += get_process_delta_time() * 14.0
					continue
				node.visible = false     # worn as a bag on the back
				continue
			var cp := render_pos(carrier)
			node.position = p3(cp, 0.62) + Vector3(carrier.facing.x, 0, carrier.facing.y) * 0.48
			spin.rotation.y = yaw_of(carrier.facing)
		elif int(it.get("guard", -1)) >= 0 and int(it["guard"]) < level.guards.size():
			# a keycard clipped to the back of a guard's belt (Devices): it rides along with him
			var gi := int(it["guard"])
			var g: Dictionary = level.guards[gi]
			var groot: Node3D = _guards[gi]["root"] if gi < _guards.size() else null
			var gp: Vector3 = groot.position if groot != null else p3(g["pos"])
			var gy: float = groot.rotation.y if groot != null else yaw_of(g["dir"])
			var back := Vector3(sin(gy), 0, cos(gy))        # the model's +z is behind him
			node.position = gp + back * (0.56 * Cute.GUARD_SCALE * 0.93 + 0.03) + Vector3(0, 0.6 * Cute.GUARD_SCALE, 0)
			spin.rotation = Vector3(0, gy, 0)
		else:
			if e.get("had", false):
				e["had"] = false
				node.scale = Vector3.ONE
			var flying: bool = it["fly"] > 0.0
			var y := 0.5 + sin(_t * 2.5 + it["start"].x) * 0.08
			var riding: bool = not flying and level.dev != null and level.dev.belts.has(Level.cell_of(it["pos"]))
			if riding:
				y = 0.36      # on a mail belt: it sits on the slats and glides with them
			if it["safe"] and it["pos"] == Twists.safe_home(level, it):     # (the moving-safe twist wheels it away)
				node.visible = not it["locked"]     # inside the safe until it's cracked
				y = 1.15 + sin(_t * 2.5) * 0.06
			if flying:
				var k: float = 1.0 - float(it["fly"]) / maxf(float(it["fly_total"]), 1.0)
				y = 0.8 + sin(clampf(k, 0.0, 1.0) * PI) * 1.4
			elif it["kind"] == "coin":
				y = 0.45 + sin(_t * 3.0 + it["start"].x) * 0.06
			# sim positions step at 60 Hz: interpolate between the last two ticks so a
			# thrown item glides at any frame rate (144 / 165 / 240 Hz), like the actors
			if e.get("tick", -1) != level.tick:
				e["prev"] = e.get("cur", it["pos"])
				e["cur"] = it["pos"]
				e["tick"] = level.tick
			var ip: Vector2 = (e["prev"] as Vector2).lerp(e["cur"], frac) if flying or riding else it["pos"]
			node.position = p3(ip, y)
			# right at the camera it shrinks out of the way: a money bag filled the whole view
			var near := clampf((node.position.distance_to(view_pos) - 0.35) / 0.95, 0.12, 1.0)
			if not is_equal_approx(node.scale.x, near):
				node.scale = Vector3.ONE * near
			spin.rotation.y += delta * (14.0 if flying else 2.0)

	_prof("h3d_items")
	for i in _guards.size():
		var g: Dictionary = level.guards[i]
		var n: Dictionary = _guards[i]
		var prev: Vector2 = g.get("prev", g["pos"])
		n["root"].position = p3(prev.lerp(g["pos"], frac))
		# the camera is inside him (he walked through you): not his inside, please
		var inside: bool = Vector2(n["root"].position.x - view_pos.x, n["root"].position.z - view_pos.z).length() < 0.42 and view_pos.y < 1.7
		if inside != n.get("inside", false):
			n["inside"] = inside
			n["root"].visible = not inside
		n["root"].rotation.y = lerp_angle(n["root"].rotation.y, yaw_of(g["dir"]), delta * 10.0)
		var sus: float = g.get("sus", 0.0)
		var st: int = g.get("state", Level.G_PATROL)
		var curious: bool = st in [Level.G_SUSPICIOUS, Level.G_INVESTIGATE, Level.G_LOOK, GuardTypes.G_TRACK,
			GuardSmarts.G_HOLD, GuardSmarts.G_SWEEP, GuardSmarts.G_WARD]
		var say := String(g.get("say", ""))
		var out: bool = not GuardTypes.can_see(level, g) and st != GuardTypes.G_POUNCE   # darted, napping, EMP'd: eyes shut, lamp off (a cat chasing a dot is wide awake)
		var is_drone: bool = GuardTypes.type_of(g) == "drone"
		var reach := 3.2 if is_drone else float(g["range"]) * S * 1.3
		# animated only while the guard or his flashlight's reach may be on screen (it
		# catches up on the skipped time when he comes back into view)
		var gdt: float = n.get("anim_dt", 0.0) + delta
		if _on_screen(n["root"].position + Vector3(0, 1.0, 0), reach + 1.0) and _anim_due(n["root"].position, i):
			var adt := minf(gdt, 0.25)
			if n.has("kind"):     # archetypes (guards/guard_models.gd)
				var moving: bool = (g["pos"] as Vector2).distance_to(prev) > 0.05
				GuardModels.animate(n, g, adt, _t, 1.0 if level.alarm else maxf(sus, 0.6 if curious else 0.0), out, moving)
			else:
				Cute.animate_guard(n, adt, _t, level.alarm, maxf(sus, 0.6 if curious else 0.0))
				_guard_pose(n, g, st, adt)
				if out:
					n["pivot"].rotation.x = 0.18
					n["head"].rotation = Vector3(0.4, 0, 0.25)
					for l in n["lids"]:
						l.position.y = 0.035
			if level.rush and not n.has("kind"):      # knocked out: flat on his back (the night's sleeper dozes on his feet)
				var flat: bool = int(g["sleep_t"]) > 0 and int(g["sleep_t"]) < 1 << 16
				n["lie"] = move_toward(float(n.get("lie", 0.0)), 1.0 if flat else 0.0, adt * (5.0 if flat else 3.0))
				var lk := smoothstep(0.0, 1.0, float(n["lie"]))
				if lk > 0.0 or n.get("was_flat", false):
					n["was_flat"] = lk > 0.0
					var body: Node3D = n["model"]
					if not n.has("model_y"):
						n["model_y"] = body.position.y
						n["model_rx"] = body.rotation.x
					body.rotation.x = float(n["model_rx"]) + 1.45 * lk
					body.position.y = float(n["model_y"]) + 0.27 * lk
			# "huh?" double take, startled jump on alert, an alert forward lean (render-only)
			Cute.guard_react(n, adt, 1.0 if level.alarm else maxf(sus, 0.6 if curious else 0.0), level.alarm, out)
			if not web_lite:
				_echo_sense(n, g, adt, not curious and not out and not level.alarm and sus < 0.05)
			gdt = 0.0
		n["anim_dt"] = gdt
		n["spot"].visible = not out
		n["spot"].spot_range = reach
		if is_drone:
			n["spot"].spot_angle = rad_to_deg(atan2(float(g["range"]) * S, 2.0)) + 6.0
		else:
			n["spot"].spot_angle = rad_to_deg(float(g["fov"]) / 2.0)
		n["spot"].light_color = Color(1, 0.3, 0.25) if level.alarm else Color(1.0, 0.93, 0.75).lerp(Color(1, 0.6, 0.3), maxf(sus, 0.35 if curious else 0.0))
		_set_alert_sign(n["sign"], maxf(sus, 0.25 if curious else 0.0) if not level.rush else 0.0, level.alarm)      # (the Rush: the HUD's "!" says it)
		if st == Level.G_TALK and not level.alarm:
			n["sign"].text = ""
		var line := ""
		var bark := GuardModels.bark(g, level, _t + i * 3.0)   # archetype barks (Zzz, sniff, radio...)
		if out:
			n["sign"].text = ""
		if out and level.rush and int(g["sleep_t"]) < 1 << 16:
			bark = "Ouch..."
		if level.rush and actors.any(func(q): return q.grab_t > 0 and q.grab_by == i and q.grab_cop < 0):
			line = "Gotcha!"
		elif level.alarm and not out:
			line = "HEY!!"
		elif bark != "":
			line = bark
		elif g.get("radio_t", 0) > 0:
			line = "Control, I've got one in cuffs!"
		elif say != "" and SHARP_LINES.has(say) and st != Level.G_RETURN:
			var ls: Array = SHARP_LINES[say]
			line = ls[int((_t + i * 2.0) / 3.0) % ls.size()]
		elif st == Level.G_TALK:
			line = TALK_LINES[int((_t + i * 2.0) / 2.6) % TALK_LINES.size()]
		elif st == Level.G_SUSPICIOUS:
			line = "Hm? What was that?"
		elif st == Level.G_INVESTIGATE:
			line = "Hello...?" if not level.rush else ""      # (three at once, all shouting: the "!" says it)
		elif st == Level.G_LOOK:
			line = "Anybody there?"
		elif st == Level.G_RETURN:
			line = "Must be the pipes."
		elif sus > 0.0:
			line = "Huh?"
		elif fmod(_t + i * 3.0, 7.0) < 2.2:
			line = GUARD_LINES[int((_t + i * 3.0) / 7.0) % GUARD_LINES.size()]
		# no world speech over menus, nor from a guard right at the camera (it would draw through the top bar)
		var close: bool = Vector2(n["root"].global_position.x - view_pos.x, n["root"].global_position.z - view_pos.z).length() < (2.2 if not (out and level.rush) else 4.0) \
			if n.has("root") else false
		# ...nor through a wall: only a guard someone on the crew can see is read
		var unseen: bool = level.fog != null and not level.fog.is_visible(Level.cell_of(g["pos"]))
		SpeechBubble.show(n["bubble"], line if playing and not hide_all_actors and not close and not unseen else "", level.alarm and not out)
		SpeechBubble.clear_of_sign(n["bubble"], n["sign"], view_pos)

	if not _van_loot.is_empty():      # the vans fill up
		var vk := float(level.haul) / maxf(1.0, float(level.def.get("target", 5000)))
		if vk != _van_k:
			_van_k = vk
			for q in _van_loot:
				(q[0] as Node3D).visible = vk >= q[1]
	_prof("h3d_guards")
	for i in _cams.size():
		var c: Dictionary = level.cams[i]
		var n: Dictionary = _cams[i]
		if n.get("tick", -1) != level.tick:      # (interpolated between sim ticks, see items)
			n["prev_a"] = n.get("cur_a", c["angle"])
			n["cur_a"] = c["angle"]
			n["tick"] = level.tick
		var ang := lerp_angle(float(n["prev_a"]), float(n["cur_a"]), frac)
		n["head"].rotation = Vector3(-n["tilt"], yaw_of(Vector2.from_angle(ang)), 0)
		n["spot"].visible = c["on"]
		n["led"].visible = c["on"] and fmod(_t, 1.0) < 0.5
		_set_alert_sign(n["sign"], c.get("sus", 0.0), level.alarm and c["on"])

	for s in _safes:
		var it: Dictionary = s["it"]
		var home := p3(Twists.safe_home(level, it))     # the moving-safe twist (twists.gd): it rolls over
		var sr: Node3D = s["root"]
		if not sr.position.is_equal_approx(home):
			sr.position = home if sr.position.distance_to(home) > 12.0 else sr.position.move_toward(home, delta * 5.0)
			sr.rotation.z = sin(_t * 18.0) * 0.03 if not sr.position.is_equal_approx(home) else 0.0
		s["open"] = move_toward(s["open"], 0.0 if it["locked"] else 1.0, delta * 2.5)
		if s.has("glow"):
			_safe_glow(s, not sr.position.is_equal_approx(home), delta)
		var e: float = s["open"]
		s["hinge"].rotation.x = -e * e * (3.0 - 2.0 * e) * 1.9
		if Art.new_look():     # crackable: the interact mint, breathing (red is for threat)
			s["led"].material_override.emission = Art.INTERACT if it["locked"] else Gfx.GOOD
			s["led"].material_override.emission_energy_multiplier = 4.0 * (_idle_pulse(0.7) if it["locked"] else 1.0)
		else:
			s["led"].material_override.emission = Gfx.DANGER if it["locked"] else Gfx.GOOD
	# alarm / police wash: tints the ambient light (free) instead of a 60 m omni light that
	# every pixel of the map had to shade; the beacons and the stuttering lamps do the drama
	if _env_node != null:
		var amb: Color = theme.get("ambient", Color(0.55, 0.6, 0.72))
		if level.alarm:
			var k := (0.26 + 0.04 * sin(_t * 1.6)) if Gfx.calm_fx else 0.22 + 0.12 * sin(_t * 12.0)
			amb = amb.lerp(Gfx.DANGER, k)
		elif level.police_ticks > 0:
			var red := fmod(_t, 0.6) < 0.3 or Gfx.calm_fx    # reduce flashing: a steady red
			amb = amb.lerp(Color(1, 0.15, 0.15) if red else Color(0.2, 0.35, 1.0), 0.22)
		if _power_k > 0.0:
			amb = amb.lerp(Color(0.05, 0.07, 0.16), 0.78 * _power_k)     # power cut: a cold, dark blue
		_env_node.environment.ambient_light_color = amb
	_prof("h3d_cams_env")
	_update_look(delta)
	_prof("h3d_look")
	_update_fans()
	_prof("h3d_fans")
	if pings_fx != null:
		pings_fx.update(delta, pings)
		_prof("h3d_pings")
		echo_fx.update(delta, playing)
		_prof("h3d_echo")
		stealth_fx.update(delta, playing)
		_prof("h3d_stealth")
		coop_fx.update(delta, playing)
		_prof("h3d_coop")
	else:
		_update_pings(pings)
	_update_fog()
	_update_warmup()
	_tour_step()
	_prof("h3d_fog")


var _pmark := 0


## Browser perf probe (?stats): the time since the last mark, filed under `key` (WebProf).
func _prof(key: String) -> void:
	if _pmark == 0:
		return
	var now := Time.get_ticks_usec()
	WebProf.add(key, now - _pmark)
	_pmark = now


## Briefing overview: everything the crew hasn't scouted (this attempt) is a dark, hatched
## plateau over the map, and the guards, cameras and valuables under it are hidden.
## Only the entry, the exit you came in through and what was seen in earlier loops show.
func _update_fog() -> void:
	var fog = game.fog if game != null else null
	var on: bool = fog_overview and fog != null
	if on and (_fog_mi == null or fog.version != _fog_v):
		_fog_v = fog.version
		var cells: Array = []
		for y in level.h:
			for x in level.w:
				if not fog.is_seen(Vector2i(x, y)):
					cells.append(Vector2i(x, y))
		var toy_fog: bool = theme.has("toy")
		if _fog_mi == null:
			_fog_mi = MultiMeshInstance3D.new()
			_fog_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if toy_fog:
				var fm := _shader_mat(FOG_TOY_SHADER)
				fm.set_shader_parameter("base_col", (theme.get("fog", Color(0.05, 0.06, 0.08)) as Color).lerp(Color(0.13, 0.15, 0.18), 0.6))
				fm.set_shader_parameter("edge_col", Art.THREAT_CALM)
				_fog_mi.material_override = fm
			else:
				_fog_mi.material_override = _shader_mat(FOG_SHADER)
			add_child(_fog_mi)
		var hgt := WALL_H + (0.25 if toy_fog else 0.4)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = toy_fog
		mm.mesh = _box(Vector3(2.01 if toy_fog else 2.02, hgt, 2.01 if toy_fog else 2.02))   # a hair over the wall faces (no z-fight)
		mm.instance_count = cells.size()
		var seen := func(c: Vector2i) -> float:
			return 1.0 if c.x >= 0 and c.y >= 0 and c.x < level.w and c.y < level.h and fog.is_seen(c) else 0.0
		for i in cells.size():
			var cc: Vector2i = cells[i]
			mm.set_instance_transform(i, Transform3D(Basis(), c3(cc, hgt / 2.0)))
			if toy_fog:
				mm.set_instance_custom_data(i, Color(seen.call(cc + Vector2i(-1, 0)), seen.call(cc + Vector2i(1, 0)),
					seen.call(cc + Vector2i(0, -1)), seen.call(cc + Vector2i(0, 1))))
		_fog_mi.multimesh = mm
	if _fog_mi != null:
		_fog_mi.visible = on
	if not on and not _fog_was_on:
		return      # already all restored after the overview
	_fog_was_on = on
	for f in _fogables:
		var n: Node3D = f[0]
		if not is_instance_valid(n):
			continue
		var hide: bool = on and not fog.is_seen(f[1].call())
		if hide:
			n.visible = false
		elif n.get_meta("fogged", false) and f.size() < 3:
			n.visible = true
		n.set_meta("fogged", hide)


## The guard's sign builds up: a small gold "?" that grows, warms and trembles faster as
## suspicion rises, "?!" when it is nearly sure, then a red "!" that pops in with an
## overshoot before it settles into its pulse.
func _set_alert_sign(l: Label3D, sus: float, alarm: bool) -> void:
	if alarm:
		var t0: float = l.get_meta("al_t", -1.0)
		if t0 < 0.0:
			t0 = _t
			l.set_meta("al_t", t0)
		var u := _t - t0
		l.text = "!"
		l.modulate = Gfx.DANGER
		l.scale = Vector3.ONE * (1.3 + 0.9 * Cute._bump(u, 0.22) + 0.2 * sin(_t * 20.0) * minf(u / 0.3, 1.0))
		return
	if l.has_meta("al_t"):
		l.remove_meta("al_t")
	if sus > 0.0:
		l.text = "?!" if sus > 0.72 else "?"
		l.modulate = StealthFx.sign_color(sus, false)     # (the cone fill uses the same ramp)
		var tremble := 0.07 * sus * sin(_t * (5.0 + 20.0 * sus))
		l.scale = Vector3.ONE * (0.7 + sus * 0.8 + tremble)
	else:
		l.text = ""


## Frustum planes of the cameras showing the world this frame (refreshed in update()).
var _frustums: Array = []


var _cam_pos: Array = []    # positions of those cameras (animation level of detail)


func _gather_frustums() -> void:
	_frustums.clear()
	_cam_pos.clear()
	if game == null:
		return
	for v in game.views:
		if v.active and v.cam != null and v.cam.is_inside_tree():
			_frustums.append(v.cam.get_frustum())
			_cam_pos.append(v.cam.global_position)


## Animation level of detail: a body this far from every camera is a few pixels tall, so it
## is animated every 2nd / 3rd frame (still >= 60 Hz at 180 fps; it catches up on the time
## it skipped, so the motion is the same). Staggered by `salt` so they don't all land on one frame.
func _anim_due(pos: Vector3, salt: int) -> bool:
	if _busy:
		return false     # a sim tick's frame (Gfx.busy_frame): everyone catches up on the next one
	if _cam_pos.is_empty():
		return true
	var d := 1e9
	for cp: Vector3 in _cam_pos:
		d = minf(d, cp.distance_squared_to(pos))
	var every := 1 if d < 14.0 * 14.0 else (2 if d < 26.0 * 26.0 else 3)
	return every == 1 or (_calm_n + salt) % every == 0


## True when a sphere (world position, radius in m) may be seen by any active camera.
func _on_screen(pos: Vector3, radius: float) -> bool:
	if _frustums.is_empty():
		return true
	for planes: Array in _frustums:
		var inside := true
		for pl: Plane in planes:
			if pl.distance_to(pos) > radius:
				inside = false
				break
		if inside:
			return true
	return false


## Reaction edges the crew's animation can't see from its own inputs (render-only: reads
## the actor's sim state, never writes it): the hop up into a vent / grapple line and the
## landing after it, a shove, a toss or drop, being shoved.
## Emotes and the echo pop from moments the game already shows (render only; reads game
## state and the HUD's moment clock, scripts/hud_fx.gd, never the sim): a victory hop on
## the win card, the "busted" slump on a fail card, a wave from whoever pings, and the
## echoes popping in again when a loop starts.
var _seen_pings := {}
var _loop_mark := -1.0
var _won_t := 0.0


func _crew_moments(pings: Array) -> void:
	if game == null or _chars.is_empty():
		return
	var st: int = game.state
	var won: bool = st == game.State.WON
	var failed: bool = st == game.State.FAILED or st == game.State.OUT_OF_TURNS
	_won_t = _won_t + get_process_delta_time() if won else 0.0
	# idle path: in play nobody slumps or hops, so skip the per-figure loop once it is undone
	var busy := won or failed or _slumped
	_slumped = failed
	var bt: float = game.beat_time() if game.has_method("beat_time") else -1.0
	if not won:
		if not huddle.is_empty():
			huddle = {}
			huddle_dir = Vector2.ZERO
	elif not huddle.is_empty():
		_huddle_step(bt)
	if bt >= 0.0 and (won or st == game.State.FAILED):
		_end_scene(won, bt)
	elif not _beat_seen.is_empty():
		_beat_seen.clear()
		_beat_last = -1.0
		for id in _chars:
			_chars[id].erase("yaw_over")
	for id in (_chars if busy else {}):
		var c: Dictionary = _chars[id]
		var a = c.get("actor")
		# in the fail scene the slump waits for its beat (1.6 s in), then stays; when one egg
		# was caught only that one slumps (the rest say "oh no"), a police bust slumps everyone
		var sa = game.spotted_actor if failed else null
		var victim: bool = sa == null or not is_instance_valid(sa) or sa == a
		Cute.set_slump(c, failed and a != null and not a.is_ghost and victim and (bt < 0.0 or bt > 1.6))
		if a != null and not a.is_ghost and (won or c.has("joy")):
			c["joy"] = 1.0 if won else 0.0
		if won and bt >= 0.0:
			continue          # the win scene poses everyone itself
		if won and not Cute.emoting(c):
			# everyone hops, staggered, about every 2.6 s
			var due := fposmod(_won_t + float(c.get("seed", 0.0)) * 1.3, 2.6)
			if due < 0.1 and _won_t > 0.3:
				Cute.emote(c, "victory" if fposmod(float(c.get("seed", 0.0)) * 5.0, 2.0) < 1.4 else "thumbs")
	# a ping: whoever sent it waves
	if not (pings.is_empty() and _seen_pings.is_empty()):
		_ping_waves(pings)
	_loop_pops()
	_crew_social(st)


## The end-of-heist scene (render only, local timing from game.beat_time(); the sim already
## decided the result). Beats fire once each as the clock passes them, so a skipped or
## dropped frame never doubles one. Desktop throws world sparkles; the browser and phones
## keep the same poses and timing without them (puff() is a no-op there).
##   WON   0.1-0.85 the crew nearby scamper together into a row (plan_huddle)
##         0.2-1.4  each egg's own celebration, staggered
##         1.5-3.0  the carrier hoists the bag and shakes the loot out, piece by piece
##                  (the HUD's tally counts each one in: Hud._draw_tally)
##         3.3      a group cheer; the card at 4.0
##   FAIL  0.0      "!" and an eep (the spotted freeze is Cute's "spot")
##         0.6      a panic hop          1.0  the loot slips off and spills; the guard's gotcha
##         1.6      a soft slump: the egg rocks, stars, a tear; the camera pushes in
var _beat_seen := {}
var _beat_last := -1.0
var tally_src := Vector3.ZERO      # the win scene: where the loot pops out (Hud._draw_tally flies from here)
const WIN_LOOT_AT := 1.5
const WIN_LOOT_STEP := 0.16
const WIN_LOOT_N := 9


func _end_scene(won: bool, bt: float) -> void:
	if bt < _beat_last - 0.05:
		_beat_seen.clear()          # a new scene
	_beat_last = bt
	if won and _beat(bt, 0.0, "huddle"):
		plan_huddle(game.local_view().actor if game.local_view() != null else null, game.lives)
	var crew: Array = []
	for id in _chars:
		var a = _chars[id].get("actor")
		if a != null and not a.is_ghost:
			crew.append(_chars[id])
	if crew.is_empty():
		return
	var carrier: Dictionary = {}
	for e in _items:
		var it: Dictionary = e["it"]
		if it["kind"] == "loot" and it["carrier"] != null:
			carrier = _chars.get((it["carrier"] as Actor).get_instance_id(), {})
	if won:
		var moves := ["victory", "twirl", "flex", "thumbs", "party"]
		for i in crew.size():
			var c: Dictionary = crew[i]
			var at := 0.2 + 0.3 * i
			if huddle.has(c.get("actor")):
				at = 0.2 if c == carrier else HUDDLE_TO + 0.1 + 0.2 * i      # (whoever scampers over first arrives)
			if _beat(bt, at, ["own", i]) and (c != carrier or bt < WIN_LOOT_AT - 0.9):
				var m: String = moves[(i + int(float(c.get("seed", 0.0)) * 3.0)) % moves.size()]
				Cute.emote(c, m)
				if m == "party":
					var root: Node3D = c["root"]
					for k in 10:
						var ang := TAU * float(k) / 10.0
						puff(root.position + Vector3(0, 1.2, 0), Vector3(cos(ang) * 0.6, 1.4, sin(ang) * 0.6),
							[Gfx.GOLD, Color(1, 0.4, 0.7), Color(0.4, 0.9, 1.0)][k % 3] * 1.8, 0.04, 0.9)
		var tipper: Dictionary = carrier if not carrier.is_empty() else crew[0]
		tally_src = (tipper["root"] as Node3D).position + Vector3(0, 1.9, 0)
		if _beat(bt, WIN_LOOT_AT - 0.25, "tip"):
			Cute.trigger(tipper, "tipout")
		for k in WIN_LOOT_N:
			if _beat(bt, WIN_LOOT_AT + WIN_LOOT_STEP * k, ["loot", k]):
				var root: Node3D = tipper["root"]
				var over := root.position + Vector3(0, 1.9, 0) - root.basis.z * 0.1
				var ang := float(k) * 2.4
				var gem := k % 3 == 2
				for j in (3 if gem else 2):
					puff(over, Vector3(cos(ang) * 0.9, 2.2 + 0.3 * j, sin(ang) * 0.9),
						(Color(0.45, 0.95, 1.0) if gem else Gfx.GOLD) * 2.0, 0.05 - 0.01 * j, 0.7)
				if game.sfx and k % 2 == 0:
					game.sfx.play("coin", -10.0 + float(k) * 0.3, 1.0 + 0.04 * k)
		if _beat(bt, 3.3, "cheer"):
			for c in crew:
				Cute.trigger(c, "cheer")
				var root: Node3D = c["root"]
				for k in 8:
					var ang := TAU * float(k) / 8.0
					puff(root.position + Vector3(0, 0.1, 0), Vector3(cos(ang) * 1.4, 0.3, sin(ang) * 1.4), Gfx.GOLD * 1.2, 0.05, 0.6)
		return
	var who: Dictionary = {}
	var sa = game.spotted_actor
	if sa != null and is_instance_valid(sa):
		who = _chars.get(sa.get_instance_id(), {})
	var victims: Array = [who] if not who.is_empty() else crew
	var eye: Vector3 = game.get("caught_eye") if game.get("caught_eye") != null else Vector3.INF
	if not who.is_empty() and eye != Vector3.INF:      # the caught egg turns to face the camera
		var wp: Vector3 = (who["root"] as Node3D).position
		who["yaw_over"] = yaw_of(Vector2(eye.x - wp.x, eye.z - wp.z))
	if _beat(bt, 0.8, "ohno") and not who.is_empty():
		for c in crew:
			if c != who:
				Cute.trigger(c, "ohno")        # the others: mitts to cheeks
	if _beat(bt, 0.6, "panic"):
		for c in victims:
			Cute.trigger(c, "meet")          # "eep!": the startled hop
	if _beat(bt, 1.0, "spill"):
		for c in victims:
			if c == carrier or (who.is_empty() and c == carrier):
				Cute.trigger(c, "spill")
				var root: Node3D = c["root"]
				for k in 7:
					var ang := float(k) * 0.9 + 2.0
					puff(root.position + root.basis.z * 0.5 + Vector3(0, 0.15, 0),
						Vector3(cos(ang) * 1.2, 0.5, sin(ang) * 1.2), Gfx.GOLD * 1.6, 0.04, 0.8)
		if not who.is_empty():
			var p: Vector3 = (who["root"] as Node3D).position
			var gi := -1
			var bd := 14.0
			for i in _guards.size():
				var gr: Node3D = _guards[i]["root"]
				var d := gr.position.distance_to(p)
				if d < bd:
					bd = d
					gi = i
			if gi >= 0:
				Cute.trigger(_guards[gi], "gotcha")
	if _beat(bt, 1.6, "slump"):
		for c in victims:
			Cute.trigger(c, "busted")


## An echo arriving or leaving: a ring of hologram-teal motes that rise and fade (desktop).
func _echo_poof(c: Dictionary) -> void:
	var root: Node3D = c["root"]
	var col: Color = c.get("tint", Color(0.4, 0.95, 0.9))
	for k in 10:
		var ang := TAU * float(k) / 10.0
		puff(root.position + Vector3(cos(ang) * 0.3, 0.2 + 0.1 * float(k % 3), sin(ang) * 0.3),
			Vector3(cos(ang) * 0.3, 1.1 + 0.2 * float(k % 2), sin(ang) * 0.3), col * 1.5, 0.05, 0.8)


## Has the scene clock just passed `at` (once per scene per key)?
func _beat(bt: float, at: float, key) -> bool:
	if bt < at or _beat_seen.has(key):
		return false
	_beat_seen[key] = true
	return bt < at + 0.6          # a long hitch skips a beat rather than firing it late


## Little moments between the crew and their echoes (render only, read off the sim):
## neighbours glance at each other, an echo that bumps into its own player startles, the
## whole crew jumps at the alarm, and the rewind leaves everyone dizzy. Every 6th frame;
## the pair loop is at most 8 figures.
var _social_n := 0
var _alarm_was := false
var _rewind_was := false
func _crew_social(st: int) -> void:
	var alarm: bool = level != null and level.alarm
	var rewind: bool = st == game.State.REWIND
	if alarm and not _alarm_was and st == game.State.PLAYING:
		for id in _chars:
			var c: Dictionary = _chars[id]
			var a = c.get("actor")
			if a != null and not a.is_ghost and not a.cuffed and Cute._rx(c, "spot") > 1.0:
				Cute.trigger(c, "spot")          # a startled hop and the sweat drop
	if rewind and not _rewind_was:
		for id in _chars:
			Cute.trigger(_chars[id], "dizzy")
	_alarm_was = alarm
	_rewind_was = rewind
	_social_n += 1
	if _social_n % 6 != 0 or st != game.State.PLAYING:
		return
	var ids := _chars.keys()
	for i in ids.size():
		var c: Dictionary = _chars[ids[i]]
		var a = c.get("actor")
		if a == null or a.cuffed:
			continue
		var root: Node3D = c["root"]
		var best := -1
		var bd := 2.6
		var bl := 0.0
		for j in ids.size():
			if j == i:
				continue
			var o: Dictionary = _chars[ids[j]]
			var b = o.get("actor")
			if b == null:
				continue
			var d: Vector3 = (o["root"] as Node3D).position - root.position
			d.y = 0.0
			var dl := d.length()
			# an echo walking into its own live player: "eep!" (once per meeting)
			if a.is_ghost and not b.is_ghost and b.player == a.player:
				var near := dl < 0.75
				if near and not c.get("e_meet", false) and game.tick > 90:   # (not at the spawn)
					Cute.trigger(c, "meet")
				c["e_meet"] = near
			if dl < bd and dl > 0.05:
				bd = dl
				best = j
				bl = (root.basis.inverse() * d).normalized().x
		# a new neighbour gets a glance for a moment, then eyes front again
		if best != int(c.get("gl_id", -1)):
			c["gl_id"] = best
			c["gl_until"] = _t + 1.6
		c["glance_t"] = clampf(bl * 1.4, -1.0, 1.0) if best >= 0 and _t < float(c.get("gl_until", 0.0)) else 0.0
		if c["glance_t"] != 0.0 or absf(float(c.get("glance", 0.0))) > 0.01:
			c["rx_live"] = true


var _slumped := false


func _ping_waves(pings: Array) -> void:
	var live := {}
	for p in pings:
		var key := "%s|%d" % [p.get("tag", ""), int(p.get("until", 0))]
		live[key] = true
		if _seen_pings.has(key):
			continue
		_seen_pings[key] = true
		for id in _chars:
			var c: Dictionary = _chars[id]
			var a = c.get("actor")
			if a != null and not a.is_ghost and a.tag == p.get("tag", "") and not a.cuffed:
				Cute.emote(c, "wave")
				break
	for k in _seen_pings.keys():
		if not live.has(k):
			_seen_pings.erase(k)


## A loop starting (hud_fx "loop_start"): echoes that are already standing pop in again.
func _loop_pops() -> void:
	var hud = game.get("hud")
	if hud != null and hud.get("fx") != null:
		var mark: float = Gfx.now() - hud.fx.since("loop_start")
		if absf(mark - _loop_mark) > 0.01:
			var first := _loop_mark < 0.0
			_loop_mark = mark
			if not first and hud.fx.since("loop_start") < 0.5:
				for id in _chars:
					var c: Dictionary = _chars[id]
					if c["ghost"] and Cute._rx(c, "pop") > 1.0:
						Cute.trigger(c, "pop")
						_echo_poof(c)
						c["popped"] = false
						c["model"].scale = Vector3.ONE * 0.01


## An emote-wheel pick (game._on_emote; render only). Bonk squashes the nearest crewmate
## in front (live or echo, within 1.6 m); Party throws confetti (desktop: world puffs).
func emote(a: Actor, kind: String) -> void:
	var c: Dictionary = _chars.get(a.get_instance_id(), {})
	if c.is_empty():
		return
	Cute.emote(c, kind)
	var root: Node3D = c["root"]
	if kind == "bonk":
		var fwd := -root.global_transform.basis.z
		var best := {}
		var bd := 1.6
		for id in _chars:
			if id == a.get_instance_id():
				continue
			var o: Dictionary = _chars[id]
			var d: Vector3 = (o["root"] as Node3D).position - root.position
			d.y = 0.0
			if d.length() < bd and d.normalized().dot(fwd) > 0.2:
				bd = d.length()
				best = o
		if not best.is_empty():
			Cute.trigger(best, "bonked")      # (its own curve waits for the mitt to land)
	elif kind == "party":
		_high_five(a, c)
		var cols := [Gfx.GOLD, Color(1.0, 0.45, 0.6), Color(0.4, 0.8, 1.0), Color(0.55, 0.95, 0.55), Color(1.0, 0.7, 0.3)]
		for i in 16:
			var h := fposmod(sin(float(i) * 12.9898 + _t * 78.233) * 43758.5453, 1.0)   # (no global RNG)
			var ang := TAU * (float(i) + h) / 16.0
			var up := 0.9 + 0.7 * h
			puff(root.position + Vector3(0, 1.1, 0), Vector3(cos(ang) * (0.8 + 0.6 * h), up, sin(ang) * (0.8 + 0.6 * h)),
				(cols[i % cols.size()] as Color) * 1.6, 0.032 + 0.018 * h, 0.8 + 0.3 * h)


## Two crew partying side by side (one starts Party while the other's is still going, within
## 1.8 m) slap a high five: each leans in and swings the near mitt, with a clap and a
## spark of gold at the middle (the spark is desktop only).
func _high_five(a: Actor, c: Dictionary) -> void:
	var root: Node3D = c["root"]
	for id in _chars:
		if id == a.get_instance_id():
			continue
		var o: Dictionary = _chars[id]
		if String(o.get("em", "")) != "party" or Cute._rx(o, "em") > 1.0 or Cute._rx(o, "high5") < 1.0:
			continue
		var orr: Node3D = o["root"]
		var d: Vector3 = orr.position - root.position
		d.y = 0.0
		if d.length() > 1.8:
			continue
		c["h5_side"] = 1.0 if (root.basis.inverse() * d).x >= 0.0 else -1.0
		o["h5_side"] = 1.0 if (orr.basis.inverse() * -d).x >= 0.0 else -1.0
		Cute.trigger(c, "high5")
		Cute.trigger(o, "high5")
		var mid := (root.position + orr.position) * 0.5 + Vector3(0, 1.25, 0)
		if game != null and game.sfx:
			game.sfx.play("crew_high5", -4.0)
		for i in 8:
			var ang := TAU * float(i) / 8.0
			puff(mid, Vector3(cos(ang), sin(ang) * 0.6 + 0.3, sin(ang * 1.7)) * 1.2, Gfx.GOLD * 1.8, 0.03, 0.45)
		return


func _crew_edges(a: Actor, c: Dictionary) -> void:
	var climbing := a.climb > 0
	if climbing != c.get("e_climb", climbing):
		Cute.trigger(c, "jump" if climbing else "land")
		if not climbing:
			_dust_ring(c["root"].position, 5, 1.0)      # a landing: a soft ring of dust
	c["e_climb"] = climbing
	# sprint footfalls: a small puff behind each step (the walk cycle's phase crossing)
	if a.sprinting and a.walking and not a.is_ghost and not web_lite:
		var ph := int(floor(float(c.get("phase", 0.0)) / PI))
		if ph != int(c.get("e_step", ph)):
			var root: Node3D = c["root"]
			var back := root.basis.z * 0.25
			_dust_ring(root.position + back + root.basis.x * (0.15 if ph % 2 == 0 else -0.15), 2, 0.6)
		c["e_step"] = ph
	if a.shove_cd > int(c.get("e_shove", a.shove_cd)):
		Cute.trigger(c, "shove")
	c["e_shove"] = a.shove_cd
	var held := a.held != null
	if not held and c.get("e_held", false) and not a.cuffed:
		Cute.trigger(c, "toss")
	c["e_held"] = held
	var pushed := a.push.length() > 1.0
	if pushed and not c.get("e_push", false):
		Cute.trigger(c, "bump")
	c["e_push"] = pushed
	# caught: the crew member squashes (and sweats); the guard who got them does a "gotcha!"
	if a.cuffed and not c.get("e_cuff", true):
		Cute.trigger(c, "caught")
		var best := 4.0 * Level.TILE
		var gi := -1
		for i in mini(level.guards.size(), _guards.size()):
			var d: float = (level.guards[i]["pos"] as Vector2).distance_to(a.position)
			if d < best:
				best = d
				gi = i
		if gi >= 0:
			Cute.trigger(_guards[gi], "gotcha")
	c["e_cuff"] = a.cuffed


func _update_characters(delta: float, actors: Array, playing: bool) -> void:
	_gather_frustums()
	var alive := {}
	var tagged: Array = []     # ghosts whose name tag may show
	for a in actors:
		if a == null or not is_instance_valid(a):
			continue
		var id: int = a.get_instance_id()
		alive[id] = true
		if not _chars.has(id):
			_chars[id] = _make_character(a)
		var c: Dictionary = _chars[id]
		var node: Node3D = c["root"]
		var lay: int = self_layers.get(a, 1)
		if c.get("layer", 1) != lay:
			set_layers(node, lay)
			c["layer"] = lay
		node.position = p3(render_pos(a))
		if a.climb > 0 and a.climb_len > 0:
			# zipping along a grapple line: a quick hop up, a straight glide, a drop at the end
			var k: float = 1.0 - float(a.climb) / float(a.climb_len)
			node.position = p3(a.climb_from.lerp(a.climb_to, smoothstep(0.0, 1.0, k)), 0.9 * sin(k * PI))
		elif a.climb > 0:
			# hauled up into the vent: an arc from the floor to the crawl space
			var k := 1.0 - float(a.climb) / Level.CLIMB_TICKS
			node.position = p3(a.climb_from.lerp(a.climb_to, smoothstep(0.35, 1.0, k)), sin(clampf(k * 1.4, 0.0, 1.0) * PI * 0.5) * 0.55)
		var face := yaw_of(a.facing)
		if c.has("yaw_over"):
			face = c["yaw_over"]
		var scamper := _scampers(a)
		if huddle.has(a):      # to its place, then round to the camera
			face = yaw_of((huddle[a] as Vector2) - a.position) if scamper else yaw_of(huddle_dir)
		node.rotation.y = lerp_angle(node.rotation.y, face, delta * (6.0 if c.has("yaw_over") else 16.0))
		var fade := _crew_fade(a, node.position) if playing else 1.0
		_apply_fade(c, fade)
		var vis: bool = not hide_all_actors and fade > 0.01 and a.bin < 0      # (in a bin: only the tail shows, RushHeist)
		if node.visible != vis:        # (a visibility change walks ~30 child meshes: only on change)
			node.visible = vis
		_hold_ring(a, node)
		var loot: bool = a.held != null and a.held["kind"] == "loot"
		# the bounce / blink animation only for bodies a camera can see (it is ~30 node
		# writes each); off-screen ones catch up on the time they missed when they return
		_crew_edges(a, c)
		var adt: float = c.get("anim_dt", 0.0) + delta
		if node.visible and _on_screen(node.position + Vector3(0, 0.6, 0), 1.2) and _anim_due(node.position, id % 7):
			Cute.animate_thief(c, minf(adt, 0.25), _t, (a.walking and playing) or scamper, a.alert or a.cuffed, loot,
				(a.held != null and not loot) or level.crate_of(a) != null or RushStatue.holds(level, a), a.cuffed, a == focus_actor or (level.rush and (a.drill_t > 0 or (a.jailed and a.jail_t > 0 and a.use_held))))
			adt = 0.0
		c["anim_dt"] = adt
		if level.rush:      # shoved over: flat on the back until they get up again
			var lie := move_toward(float(c.get("lie", 0.0)), 1.0 if a.down > 0 else 0.0, delta * (6.0 if a.down > 0 else 3.5))
			if lie > 0.0 or c.get("lie", 0.0) > 0.0:
				c["lie"] = lie
				node.rotation.x = 1.4 * lie * lie
				node.position.y += 0.3 * lie
		if a.is_ghost:
			_update_trail(c, delta, a.walking and playing)
		elif not web_lite and game != null and game.state == game.State.REWIND:
			# the rewind: the live crew run back along their path as echoes do, leaving the
			# same ghost-teal trail (made on the first rewind frame; the next loop's figures are new)
			if not c.has("trail"):
				_echo_trail(c)
			_update_trail(c, delta, true)
		# held in cuffs on the co-op clock: the HUD's "Free B" marker says it (one label, not two)
		var marked: bool = a.cuffed and not a.is_ghost and level.coop_rescue() and level.cuff_ticks(a) >= 0
		var alert_s := (2 if a.cuffed else 0) + (1 if a.alert else 0) + (4 if marked else 0)
		if c.get("alert_sig", -1) != alert_s:
			c["alert_sig"] = alert_s
			var al: Label3D = c["alert"]
			al.visible = (a.alert or a.cuffed) and not marked
			al.text = "HELP" if a.cuffed else "!"
			al.font_size = 40 if a.cuffed else 80
			al.outline_size = 14 if a.cuffed else 10
			al.outline_modulate = Color(0.35, 0.02, 0.04, 0.95) if a.cuffed else Color(0, 0, 0, 0.8)
			al.position.y = 1.6 if a.cuffed else 1.8
		if a.cuffed and not c.has("cuffs"):
			var cuffs := _add(Cute.torus(0.045, 0.075), Cute.pbr(Color(0.75, 0.77, 0.8), 0.25, 1.0), c["pivot"], Vector3(0, 0.5, 0.4))
			cuffs.rotation.x = PI / 2
			c["cuffs"] = cuffs
		if c.has("cuffs"):
			c["cuffs"].visible = a.cuffed
		c["tag_on"] = false
		# The numbered loop badges of scripts/echo_marks.gd name echoes now; the old floating
		# letter tags ("B ×2") only show when that layer is missing.
		if a.is_ghost and node.visible and c["fade"] > 0.5 and echo_fx == null:
			tagged.append(c)
	_update_tags(tagged, playing and not eyes.is_empty())
	for id in _chars:
		var c: Dictionary = _chars[id]
		var tl: Label3D = c["tag"]
		var on: bool = c.get("tag_on", false)
		if tl.visible != on:
			tl.visible = on
	for id in _chars.keys():
		if not alive.has(id):
			var gc: Dictionary = _chars[id]
			if gc.get("ghost", false) and playing and float(gc.get("fade", 1.0)) > 0.5:
				_echo_poof(gc)     # an echo leaving mid-loop: a soft teal poof, not a blink
			_chars[id]["root"].queue_free()
			_chars.erase(id)


const TAG_MERGE := 1.1            # m: echoes closer than this share one tag ("A ×3")
const TAG_FADE := Vector2(9.0, 16.0)   # m from the camera: tags fade out over this range
const TAG_OWN_NEAR := 2.5         # m: your own echoes' tags hide when they're this close to you


## Ghost name tags: your own echoes next to you are untagged, crowded echoes share one
## tag, and far tags fade out, so tags never stack into unreadable text.
func _update_tags(tagged: Array, in_view: bool) -> void:
	var me_pos = null
	if in_view and viewer != null and is_instance_valid(viewer):
		me_pos = p3(render_pos(viewer))
	var pending: Array = []
	for c in tagged:
		var a: Actor = c["actor"]
		var pos: Vector3 = c["root"].position
		if me_pos != null and a.player == viewer.player and pos.distance_to(me_pos) < TAG_OWN_NEAR:
			continue
		pending.append(c)
	while not pending.is_empty():
		var lead: Dictionary = pending.pop_front()
		var lp: Vector3 = lead["root"].position
		var group: Array = [lead]
		for c in pending.duplicate():
			if (c["root"].position as Vector3).distance_to(lp) < TAG_MERGE:
				group.append(c)
				pending.erase(c)
		var counts := {}
		var tags: Array = []
		for c in group:
			var a: Actor = c["actor"]
			counts[a.player] = int(counts.get(a.player, 0)) + 1
			tags.append(a.tag)
		var text := ""
		if group.size() == 1:
			text = lead["actor"].tag
		else:
			var parts: Array = []
			for p in counts:
				parts.append("%s ×%d" % [p, counts[p]] if counts[p] > 1 else tags.filter(func(t): return t.begins_with(p))[0])
			text = "  ".join(parts)
		var l: Label3D = lead["tag"]
		if l.text != text:
			l.text = text
		var k := 1.0 - smoothstep(TAG_FADE.x, TAG_FADE.y, lp.distance_to(view_pos)) if in_view else 1.0
		k = snappedf(k, 0.02)
		if l.modulate.a != k:
			l.modulate.a = k
			l.outline_modulate.a = 0.9 * minf(k * 2.0, 1.0)     # the outline stays solid while the fill fades (reads on beige)
		lead["tag_on"] = k > 0.02


const FAN_PER_FRAME := 3
var _busy := false            # this frame ran a sim tick (Gfx.busy_frame): optional work waits a frame
var _was_busy := false
var _calm_n := 0              # frames that weren't busy: the animation stagger counts these


func _update_fans() -> void:
	if _busy and _fan_tick >= 0:
		return       # the cones rebuild for the new tick on the next frame (5 ms later at 180 Hz)
	# Each cone is rebuilt at most once per sim tick, and only while a camera can see it
	# (the big dealt maps have up to ~10 cones, mostly off-screen in first person: they
	# used to cost 1.5-2.5 ms on every sim tick). Off-screen cones are left out of the
	# mesh and rebuilt from the current tick the moment they come into view.
	_fan_tick = level.tick
	var keys: Array = []
	var changed := false
	var gi := 0
	for g in level.guards:
		if GuardTypes.can_see(level, g):     # darted / napping / EMP'd guards show no cone
			keys.append(gi)
		gi += 1
	for ci in level.cams.size():
		if level.cams[ci]["on"]:
			keys.append(-1 - ci)
	var shown: Array = []
	var built := 0
	for k: int in keys:
		var cone := _cone_params(k)
		var eye: Vector2 = cone[0]
		if not _on_screen(p3(eye), float(cone[3]) * S + 0.5):
			continue
		shown.append(k)
		var e: Array = _fan_cache.get(k, [])
		if e.is_empty() or e[0] != _fan_tick or e[1] != _fan_epoch:
			# frame pacing: at most FAN_PER_FRAME cones that are already on screen are
			# rebuilt per frame (the rest show the previous tick's shape for a frame or two);
			# one that just came into view is always built
			if not e.is_empty() and built >= FAN_PER_FRAME and Engine.get_frames_per_second() >= 100.0:
				continue
			_fan_cache[k] = [_fan_tick, _fan_epoch, _cone_verts(cone)]
			built += 1
			changed = true
	if not changed and shown == _fan_shown:
		return
	_fan_shown = shown
	_fan_mesh.clear_surfaces()
	if shown.is_empty():
		return
	_fan_v.clear()     # (whole arrays appended natively: no per-vertex script loop)
	_fan_c.clear()
	for k in shown:
		_fan_v.append_array(_fan_cache[k][2][0])
		_fan_c.append_array(_fan_cache[k][2][1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _fan_v
	arrays[Mesh.ARRAY_COLOR] = _fan_c
	_fan_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_fan_mesh.surface_set_material(0, _fan_mat)


## [eye, angle, fov, range, colour, alpha] of a cone: k >= 0 guard k, k < 0 camera -1 - k.
func _cone_params(k: int) -> Array:
	if k >= 0:
		var g: Dictionary = level.guards[k]
		var sus: float = g.get("sus", 0.0)
		if Art.new_look():     # the threat ramp of the guards' visor lights (ART_BIBLE.md)
			var tc := Art.threat(sus, level.alarm)
			if GuardTypes.type_of(g) == "drone":
				return [g["pos"] + (g["dir"] as Vector2) * float(g["ahead"]), 0.0, TAU, g["range"], tc, 0.22 + sus * 0.15]
			return [g["pos"], (g["dir"] as Vector2).angle(), g["fov"], g["range"], tc, 0.22 + sus * 0.15]
		if GuardTypes.type_of(g) == "drone":     # a lamp drone: its pool of light just ahead
			return [g["pos"] + (g["dir"] as Vector2) * float(g["ahead"]), 0.0, TAU, g["range"],
				Gfx.CONE_CALM.lerp(Gfx.CONE_ALERT, maxf(sus, 1.0 if level.alarm else 0.0)), 0.22 + sus * 0.15]
		return [g["pos"], (g["dir"] as Vector2).angle(), g["fov"], g["range"],
			Gfx.CONE_CALM.lerp(Gfx.CONE_ALERT, maxf(sus, 1.0 if level.alarm else 0.0)), 0.22 + sus * 0.15]
	var c: Dictionary = level.cams[-1 - k]
	if Art.new_look():
		return [c["pos"], c["angle"], c["fov"], c["range"], Art.threat(c.get("sus", 0.0), false), 0.18]
	return [c["pos"], c["angle"], c["fov"], c["range"], Gfx.CONE_CALM.lerp(Gfx.CONE_ALERT, c.get("sus", 0.0)), 0.18]


## One cone's triangles. Same rays as Level._ray_len (6 px steps until a sight-blocking
## cell), against a per-tick cache of blocks_sight.
func _cone_verts(cone: Array) -> Array:
	_sight_fresh()
	const N := 24
	var vs := PackedVector3Array()
	var cs := PackedColorArray()
	vs.resize(N * 3)
	cs.resize(N * 3)
	var eye: Vector2 = cone[0]
	var ang: float = cone[1]
	var fov: float = cone[2]
	var rng: float = cone[3]
	var col := Color(cone[4], cone[5])
	var col_far := Color(col, col.a * 0.3)
	var e3 := p3(eye, 0.03)
	var a0 := ang - fov / 2.0
	var prev := p3(eye + Vector2.from_angle(a0) * _ray_len(eye, a0, rng), 0.03)
	var vi := 0
	for i in range(1, N + 1):
		var a := a0 + fov * i / N
		var p := p3(eye + Vector2.from_angle(a) * _ray_len(eye, a, rng), 0.03)
		vs[vi] = e3
		cs[vi] = col
		vs[vi + 1] = prev
		cs[vi + 1] = col_far
		vs[vi + 2] = p
		cs[vi + 2] = col_far
		vi += 3
		prev = p
	return [vs, cs]


## Level._ray_len with blocks_sight cached per tick (visual only: the 3D vision cones).
## Same answer (the first 6 px sample inside a sight-blocking cell, or the range), but it
## walks the ray cell by cell (a grid DDA) instead of sample by sample: ~5x fewer steps.
func _ray_len(eye: Vector2, ang: float, rng: float) -> float:
	const T := float(Level.TILE)
	const STEP := 6.0
	var dir := Vector2.from_angle(ang)
	var w := level.w
	var h := level.h
	var last := ceilf(rng / STEP) * STEP        # the last sample Level._ray_len takes
	var cx := floori(eye.x / T)
	var cy := floori(eye.y / T)
	var sx := 1 if dir.x > 0.0 else -1
	var sy := 1 if dir.y > 0.0 else -1
	var tmx := INF
	var tdx := INF
	if absf(dir.x) > 1e-9:
		tmx = ((cx + (1 if sx > 0 else 0)) * T - eye.x) / dir.x
		tdx = T / absf(dir.x)
	var tmy := INF
	var tdy := INF
	if absf(dir.y) > 1e-9:
		tmy = ((cy + (1 if sy > 0 else 0)) * T - eye.y) / dir.y
		tdy = T / absf(dir.y)
	var t_in := 0.0
	while t_in <= last:
		var t_out := minf(tmx, tmy)
		var smp := maxf(STEP, ceilf(t_in / STEP) * STEP)     # first sample in this cell
		if smp < t_out and smp <= last:
			if cx < 0 or cy < 0 or cx >= w or cy >= h:
				return smp
			var i := cy * w + cx
			var b := _sight[i]
			if b == 0:
				b = 2 if level.blocks_sight(Vector2i(cx, cy)) else 1
				_sight[i] = b
			if b == 2:
				return smp
		elif cx < 0 or cy < 0 or cx >= w or cy >= h:
			if smp <= last:
				return smp       # off the map: every later sample is too
			break
		t_in = t_out
		if tmx < tmy:
			tmx += tdx
			cx += sx
		else:
			tmy += tdy
			cy += sy
	return rng


## The per-tick blocks_sight cache, emptied when the sim stepped (or the level / loop changed).
func _sight_fresh() -> void:
	if level.tick != _sight_tick:
		_sight_tick = level.tick
		_sight_dirty = true
	if _sight_dirty:
		_sight_dirty = false
		var n_cells := level.w * level.h
		if _sight.size() != n_cells:
			_sight.resize(n_cells)
		_sight.fill(0)


## Level._ray_len for the tablet's 2D cones (Level.ray_override): same answer, cached.
func sight_ray(eye: Vector2, ang: float, rng: float) -> float:
	_sight_fresh()
	return _ray_len(eye, ang, rng)


## The original sample-by-sample march (kept for the equivalence test).
func _ray_len_ref(eye: Vector2, ang: float, rng: float) -> float:
	var dir := Vector2.from_angle(ang)
	var d := 0.0
	while d < rng:
		d += 6.0
		if level.blocks_sight(Level.cell_of(eye + dir * d)):
			return d
	return rng


func _update_pings(pings: Array) -> void:
	if _pings_root.get_child_count() != pings.size():
		for c in _pings_root.get_children():
			c.free()
		for p in pings:
			var root := Node3D.new()
			root.position = p3(p["pos"], 0)
			_pings_root.add_child(root)
			var col: Color = p["color"]
			var kind: int = p.get("kind", Actor.PING_GO)
			var kcol: Color = [col, Gfx.DANGER, Gfx.GOLD][kind]
			_add(Cute.cyl(0.03, 2.2), _glow(col, 4.0), root, Vector3(0, 1.1, 0))
			var r := _add(_ping_ring(), _glow(kcol, 3.0), root, Vector3(0, 0.05, 0))
			r.name = "ring"
			# go here: a floating arrow down; danger: a red warning diamond; wait: an amber pause
			var icon := Node3D.new()
			icon.name = "icon"
			icon.position = Vector3(0, 2.6, 0)
			icon.scale = Vector3.ONE * 2.2
			root.add_child(icon)
			match kind:
				Actor.PING_GO:
					var cone := _add(Cute.cyl(0.0, 0.4, 0.22), _glow(kcol, 3.0), icon, Vector3(0, 0, 0))
					cone.rotation.x = PI
				Actor.PING_DANGER:
					var dia := _add(_box(Vector3(0.36, 0.36, 0.06)), _glow(kcol, 3.5), icon, Vector3.ZERO)
					dia.rotation.z = PI / 4
				Actor.PING_WAIT:
					for x in [-0.09, 0.09]:
						_add(_box(Vector3(0.1, 0.36, 0.06)), _glow(kcol, 3.5), icon, Vector3(x, 0, 0))
			var words: String = ["Go here", "Danger", "Wait"][kind]
			var who := String(p["tag"])
			who = ("Echo " + who) if who.length() > 1 else Net.label(game, who)     # online: their name
			var lb := _label("%s  ·  %s" % [words, who], 40, kcol.lerp(Color.WHITE, 0.15), root, Vector3(0, 3.1, 0))
			lb.name = "label"
	for c in _pings_root.get_children():
		var r: Node3D = c.get_node("ring")
		r.scale = Vector3.ONE * (0.3 + fmod(_t * 1.5, 1.0) * 1.2)
		# right under the camera: the ring and column fade, and the (overhead) label hides, so no
		# glowing band sweeps the screen and no label clips off the top edge into the HUD
		var d: float = Vector2(c.global_position.x - view_pos.x, c.global_position.z - view_pos.z).length()
		var near := smoothstep(1.5, 3.5, d)
		for m in c.get_children():
			if m is GeometryInstance3D:
				(m as GeometryInstance3D).transparency = 1.0 - near
		var lb: Node = c.get_node_or_null("label")
		if lb != null:
			lb.visible = d > 4.0
		var ic: Node3D = c.get_node("icon")
		ic.rotation.y = _t * 2.0
		ic.position.y = 2.6 + sin(_t * 4.0) * 0.12


var _ring_mesh: TorusMesh


## The ping ring: a smooth torus (48 segments; the shared low-poly one looked faceted this big).
func _ping_ring() -> TorusMesh:
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.9
		_ring_mesh.outer_radius = 1.0
		_ring_mesh.rings = 48
		_ring_mesh.ring_segments = 8
	return _ring_mesh


func rebuild_paths(recordings: Array) -> void:
	_fan_epoch += 1      # (called on every loop reset: the cones start over)
	_sight_dirty = true
	for c in _paths_root.get_children():
		c.free()
	var counts := {"A": 0, "B": 0, "C": 0, "D": 0, "E": 0, "F": 0}
	var dot := Cute.cyl(0.045, 0.01)
	for rec in recordings:
		counts[rec["player"]] += 1
		var name := "%s%d" % [rec["player"], counts[rec["player"]]]
		var col: Color = Cosmetics.trail_of(rec["player"], Gfx.PLAYER[rec["player"]].lerp(Gfx.GHOST_TINT, 0.25))   # progression hook: echo trail
		var pts: PackedVector2Array = rec["path"]
		var picks: Array = []
		var last := Vector2(-999, -999)
		for p in pts:
			if p.distance_to(last) > 9.0:
				picks.append(p)
				last = p
		if picks.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = dot
		mm.instance_count = picks.size()
		for i in picks.size():
			mm.set_instance_transform(i, Transform3D(Basis(), p3(picks[i], 0.015)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _glow(col, 0.9)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_paths_root.add_child(mmi)
		for m in rec["marks"] if not level.rush else []:      # (the Rush: too many, they bury the view)
			var root := Node3D.new()
			root.position = p3(m["pos"])
			_paths_root.add_child(root)
			_add(Cute.cyl(0.02, 1.4), _glow(col, 3.0), root, Vector3(0, 0.7, 0))
			if m["text"] == "give":
				# echo relay: a glowing hand-off ring where (and when) this echo passes something on
				_add(Cute.torus(0.42, 0.5), _glow(col, 3.5), root, Vector3(0, 0.02, 0))
				_add(Cute.torus(0.2, 0.25), _glow(col, 2.0), root, Vector3(0, 0.02, 0))
			var secs := int(m["tick"]) / 60
			_label("%s  %s  %d:%02d" % [name, Ui.cap(m["text"]), secs / 60, secs % 60], 26, col, root, Vector3(0, 1.6, 0))


# ---------------------------------------------------------------- co-op props (design doc B) and tells (F)

const CONDUIT_SHADER := """
shader_type spatial;
uniform vec3 col : source_color = vec3(1.0);
uniform float on = 0.0;
uniform float show = 1.0;
uniform vec2 start = vec2(0.0);
uniform float offset = 0.0;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	if (show < 0.5) { discard; }
	float d = distance(wpos.xz, start) + offset;
	float pulse = smoothstep(0.72, 1.0, fract(d * 0.45 - TIME * 1.4));
	ALBEDO = mix(vec3(0.06, 0.065, 0.075), col * 0.35, 0.45);
	EMISSION = col * (0.12 + on * (0.8 + 5.0 * pulse));
	ROUGHNESS = 0.45;
	METALLIC = 0.3;
}
"""

static var _ngons := {}
var _conduit_shader: Shader


static func _ngon(r: float, h: float, n: int) -> CylinderMesh:
	var key := [r, h, n]
	if not _ngons.has(key):
		var m := CylinderMesh.new()
		m.top_radius = r
		m.bottom_radius = r
		m.height = h
		m.radial_segments = n
		m.rings = 1
		_ngons[key] = m
	return _ngons[key]


## A floor conduit from a switch to what it drives, run along the grid (L-shaped). Dim when
## off; while the channel is on a light pulse runs from the switch to its target. Conduits
## that would give a secret away stay invisible until the crew has seen the link work.
func _conduit(src: Vector2i, dst: Vector2i, ch: int, secret: bool) -> void:
	if _conduit_shader == null:
		_conduit_shader = Shader.new()
		_conduit_shader.code = CONDUIT_SHADER
	if not _conduits.has(ch):
		_conduits[ch] = []
	var a := c3(src, 0.012)
	var b := c3(dst, 0.012)
	var mid := Vector3(b.x, 0.012, a.z)
	var off := 0.0
	for seg in [[a, mid], [mid, b]]:
		var p: Vector3 = seg[0]
		var q: Vector3 = seg[1]
		var len := p.distance_to(q)
		if len < 0.05:
			continue
		var m := ShaderMaterial.new()
		m.shader = _conduit_shader
		m.set_shader_parameter("col", _ch_color(ch))
		m.set_shader_parameter("start", Vector2(p.x, p.z))
		m.set_shader_parameter("offset", off)
		m.set_meta("secret", secret)
		m.set_meta("link", [src, dst])
		var mi := _add(_box(Vector3(0.1, 0.022, len)), m, self, (p + q) / 2.0)
		mi.look_at(q, Vector3.UP)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_conduits[ch].append(m)
		off += len


func _link_known(m: ShaderMaterial) -> bool:
	var ln: Array = m.get_meta("link")
	return game != null and game.fog.link_known(ln[0], ln[1])


## Engraved channel icon (shape per channel, so colour-blind players can match a switch to
## its door): circle, triangle, square, diamond, hexagon, star, cross. Lies in the local
## xz plane; rotate x by PI/2 to put it on a +z facing surface.
func _icon(ch: int, parent: Node3D, pos: Vector3, rot: Vector3, size: float) -> Node3D:
	if ch <= 0:
		return null
	if not _icon_mats.has(ch):
		var m := StandardMaterial3D.new()
		m.albedo_color = _ch_color(ch).darkened(0.45)
		m.emission_enabled = true
		m.emission = _ch_color(ch)
		m.emission_energy_multiplier = 0.35
		_icon_mats[ch] = m
	var mat: Material = _icon_mats[ch]
	var root := Node3D.new()
	root.position = pos
	root.rotation = rot
	parent.add_child(root)
	_add(_ngon(size * 0.62, 0.012, 24), Cute.pbr(Color(0.07, 0.07, 0.08), 0.35, 0.6), root, Vector3(0, -0.004, 0))
	match (ch - 1) % 7:
		0: _add(_ngon(size * 0.4, 0.02, 24), mat, root)
		1: _add(_ngon(size * 0.5, 0.02, 3), mat, root)
		2: _add(_box(Vector3(size * 0.62, 0.02, size * 0.62)), mat, root)
		3: _add(_box(Vector3(size * 0.55, 0.02, size * 0.55)), mat, root).rotation.y = PI / 4
		4: _add(_ngon(size * 0.46, 0.02, 6), mat, root)
		5:
			_add(_ngon(size * 0.5, 0.02, 3), mat, root)
			_add(_ngon(size * 0.5, 0.02, 3), mat, root).rotation.y = PI
		_:
			_add(_box(Vector3(size * 0.75, 0.02, size * 0.2)), mat, root)
			_add(_box(Vector3(size * 0.2, 0.02, size * 0.75)), mat, root)
	return root


## Where a prop for this cell is drawn: one node per open face of a wall-mounted cell
## (local +z points into the room), or a free-standing post.
func _face_nodes(cell: Vector2i) -> Array:
	var out: Array = []
	var sides: Array = level.mounted.get(cell, [])
	if sides.is_empty():
		var n := Node3D.new()
		n.position = c3(cell)
		add_child(n)
		_add(_box(Vector3(0.46, 1.5, 0.2)), Cute.toon(Color(0.3, 0.31, 0.35), Color.WHITE, 0.0, 0.6), n, Vector3(0, 0.75, -0.1))
		out.append(n)
		return out
	for d in sides:
		var n := Node3D.new()
		n.position = c3(cell) + Vector3(d.x, 0, d.y) * 1.0
		n.rotation.y = atan2(float(d.x), float(d.y))
		add_child(n)
		out.append(n)
	return out


## The direction a desk at this cell should face (away from the wall behind it).
func _desk_dir(cell: Vector2i) -> Vector2i:
	for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
		if level.tile_at(cell - d) == Level.WALL:
			return d
	return Vector2i(0, 1)


func _build_coop() -> void:
	var steel := Cute.toon(Color(0.22, 0.23, 0.27), Color.WHITE, 0.0, 0.75)
	var brass := Cute.toon(Color(0.95, 0.75, 0.32), Color.WHITE, 0.0, 0.95)
	var lv := level

	# ---- dual key console: a key per slot; it stays turned for the window, then springs back
	for dk in level.dualkeys:
		var keys: Array = []
		var lamps: Array = []
		for n in _face_nodes(dk["cell"]):
			_add(PropLib.bevel_box(Vector3(0.5, 0.62, 0.06)), steel, n, Vector3(0, 1.05, 0.03))
			_add(PropLib.bevel_box(Vector3(0.42, 0.06, 0.02)), Cute.toon(Color(0.95, 0.8, 0.1), Color(0.06, 0.06, 0.06), 10.0, 0.5), n, Vector3(0, 1.3, 0.065))
			var bezel := _add(Cute.torus(0.06, 0.1), brass, n, Vector3(0, 1.08, 0.065))
			bezel.rotation.x = PI / 2
			var pivot := Node3D.new()
			pivot.position = Vector3(0, 1.08, 0.07)
			n.add_child(pivot)
			_add(Cute.cyl(0.022, 0.12), brass, pivot, Vector3(0, 0, 0.06)).rotation.x = PI / 2
			_add(PropLib.bevel_box(Vector3(0.15, 0.1, 0.025)), brass, pivot, Vector3(0, 0, 0.13))
			_add(Cute.torus(0.02, 0.035), steel, pivot, Vector3(0.05, 0, 0.13)).rotation.x = PI / 2
			keys.append(pivot)
			var lm := StandardMaterial3D.new()
			lm.albedo_color = Color(0.1, 0.1, 0.1)
			lm.emission_enabled = true
			lm.emission = Gfx.GOLD
			_add(Cute.sphere(0.045), lm, n, Vector3(0.17, 1.22, 0.07))
			lamps.append(lm)
			_icon(dk["ch"], n, Vector3(0, 0.85, 0.064), Vector3(PI / 2, 0, 0), 0.16)
		var d: Dictionary = dk
		_coop.append(func(delta):
			var since: int = lv.tick - int(d["last"])
			var done: bool = lv.latched.has(d["ch"])
			var turned := done or (since >= 0 and since <= int(d["window"]))
			for k in keys:
				k.rotation.z = lerp_angle(k.rotation.z, -PI / 2 if turned else 0.0, delta * 18.0)
			for lm in lamps:
				lm.emission = Gfx.GOOD if done else Gfx.GOLD
				lm.emission_energy_multiplier = 3.0 if done else (4.0 * (1.0 - float(since) / maxf(d["window"], 1.0)) if turned else 0.1))
		_hint(self, c3(dk["cell"], 1.75), _ch_color(dk["ch"]), func(): return "" if lv.latched.has(d["ch"]) else "TURN TOGETHER [E]")

	# ---- keypad: the screen shows how many digits are in, and flashes on a strike
	for kp in level.keypads:
		var labels: Array = []
		var leds: Array = []
		for n in _face_nodes(kp["cell"]):
			_add(PropLib.bevel_box(Vector3(0.36, 0.52, 0.05)), Cute.toon(Color(0.14, 0.15, 0.18), Color.WHITE, 0.0, 0.6), n, Vector3(0, 1.05, 0.025))
			_add(PropLib.bevel_box(Vector3(0.28, 0.09, 0.01)), glow_mat(Color(0.25, 0.6, 0.45), 0.8), n, Vector3(0, 1.23, 0.052))
			for row in 4:
				for col in 3:
					_add(PropLib.bevel_box(Vector3(0.065, 0.05, 0.025)), Cute.toon(Color(0.85, 0.86, 0.9), Color.WHITE, 0.0, 0.4), n,
						Vector3(-0.08 + col * 0.08, 1.12 - row * 0.065, 0.06))
			var led_m := StandardMaterial3D.new()
			led_m.albedo_color = Color(0.1, 0.1, 0.1)
			led_m.emission_enabled = true
			led_m.emission = Gfx.DANGER
			led_m.emission_energy_multiplier = 2.5
			_add(Cute.sphere(0.022), led_m, n, Vector3(0.14, 1.29, 0.055))
			leds.append(led_m)
			var l := _label("", 40, Color(0.6, 1.0, 0.8), n, Vector3(0, 1.225, 0.06), false)
			l.pixel_size = 0.0022
			labels.append(l)
			_icon(kp["ch"], n, Vector3(0, 0.72, 0.05), Vector3(PI / 2, 0, 0), 0.14)
		var k: Dictionary = kp
		_coop.append(func(_delta):
			var txt := ""
			for i in int(k["len"]):
				txt += ("*" if i < k["entered"].size() else "_") + " "
			for l in labels:
				l.text = "OPEN" if k["solved"] else txt.strip_edges()
				l.modulate = Gfx.GOOD if k["solved"] else (Gfx.DANGER if k["strikes"] > 0 and fmod(_t, 1.0) < 0.5 else Color(0.6, 1.0, 0.8))
			for m in leds:
				if Art.new_look() and not k["solved"]:
					# usable: a breathing interact mint; a strike flashes it red
					var strike: bool = k["strikes"] > 0 and fmod(_t, 1.0) < 0.5
					m.emission = Gfx.DANGER if strike else Art.INTERACT
					m.emission_energy_multiplier = 2.5 * (1.0 if strike else _idle_pulse(2.1))
				else:
					m.emission = Gfx.GOOD if k["solved"] else Gfx.DANGER)
		_hint(self, c3(kp["cell"], 1.75), _ch_color(kp["ch"]), func(): return "" if k["solved"] else "CODE  [E]")

	# ---- monitor / sticky note: part of the code, readable only up close (per viewer)
	for inf in level.infos:
		var root := Node3D.new()
		var dir := _desk_dir(inf["cell"])
		root.position = c3(inf["cell"]) - Vector3(dir.x, 0, dir.y) * 0.45
		root.rotation.y = atan2(float(dir.x), float(dir.y))
		root.scale = Vector3.ONE * 0.8
		add_child(root)
		var screen_col := Color(0.35, 0.6, 1.0) if inf["kind"] == "monitor" else Color(1.0, 0.85, 0.45)
		# the monitor is a glowing screen on a steel security desk; the note is a yellow
		# sticky pinned to a cork notice board (no desk, no screen): two different props
		var label_pos := _make_security_desk(root, screen_col) if inf["kind"] == "monitor" else _make_cork_board(root)
		var l := _label("", 56, Color(0.1, 0.1, 0.12) if inf["kind"] == "note" else Color(0.75, 0.9, 1.0), root, label_pos, false)
		if inf["kind"] == "monitor":
			l.outline_size = 8
			l.outline_modulate = Color(0.05, 0.15, 0.4)
		l.pixel_size = 0.0024 if inf["kind"] == "note" else 0.003
		if inf["kind"] == "note":
			l.rotation.z = 0.12
		var scrib := _label("~~ ~~~\n~~~ ~", 40, Color(0.2, 0.2, 0.25, 0.7) if inf["kind"] == "note" else Color(0.6, 0.8, 1.0, 0.5),
			root, label_pos, false)
		scrib.pixel_size = 0.0022
		var is_note: bool = inf["kind"] == "note"
		if is_note:
			_fit_label(scrib, NOTE_TEXT)
		var lt := _light(root, Vector3(0, 1.1, 0.25), screen_col, 0.4 if is_note else 1.2, 2.0)
		lt.shadow_enabled = false
		var info: Dictionary = inf
		var cell: Vector2i = inf["cell"]
		_coop.append(func(_delta):
			var close := _viewer_reads(cell)
			var digits: Array = lv.codes.get(info["code"], [])
			var txt := ""
			for i in digits.size():
				txt += (str(digits[i]) if i in info["digits"] else "-") + " "
			txt = txt.strip_edges()
			if is_note and txt != l.text:
				l.text = txt
				_fit_label(l, NOTE_TEXT)     # the digits stay on the paper
			l.text = txt
			l.visible = close
			scrib.visible = not close
			if close and lv.fog != null:
				lv.fog.read[cell] = true)
		_hint(self, c3(cell, 1.7), Color(0.6, 0.85, 1.0), func():
			return "CODE DIGITS %s (read up close)" % ", ".join(info["digits"].map(func(x): return str(int(x) + 1))))

	# ---- vault wheel: a capstan; the ring of lamps is the needle (fills, falls back)
	for wh in level.wheels:
		var root := Node3D.new()
		root.position = c3(wh["cell"])
		add_child(root)
		var wood := Cute.toon(Color(0.45, 0.3, 0.18), Color.WHITE, 0.0, 0.4)
		_add(Cute.cyl(0.55, 0.12), steel, root, Vector3(0, 0.06, 0))
		_add(Cute.cyl(0.4, 0.78, 0.44), wood, root, Vector3(0, 0.5, 0))
		for y in [0.22, 0.78]:
			_add(Cute.cyl(0.43, 0.06), brass, root, Vector3(0, y, 0))
		var spin := Node3D.new()
		spin.position = Vector3(0, 0.72, 0)
		root.add_child(spin)
		for i in 4:
			var bar := Node3D.new()
			bar.rotation.y = i * PI / 2
			spin.add_child(bar)
			_add(PropLib.bevel_box(Vector3(0.09, 0.09, 1.25)), wood, bar, Vector3(0, 0, 0.95))
			_add(Cute.sphere(0.08), brass, bar, Vector3(0, 0, 1.58))
		var cap := _add(Cute.cyl(0.36, 0.05), brass, root, Vector3(0, 0.92, 0))
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lamps: Array = []
		for i in 12:
			var a := TAU * i / 12.0
			var lm := StandardMaterial3D.new()
			lm.albedo_color = Color(0.1, 0.1, 0.1)
			lm.emission_enabled = true
			lm.emission = Gfx.GOLD
			lm.emission_energy_multiplier = 0.1
			_add(Cute.sphere(0.035), lm, root, Vector3(cos(a) * 0.29, 0.955, sin(a) * 0.29))
			lamps.append(lm)
		var plaque := _label("%s-PERSON RULE" % ["ONE", "TWO", "THREE", "FOUR"][clampi(int(wh["need"]) - 1, 0, 3)], 36,
			Color(0.25, 0.15, 0.05), root, Vector3(0, 0.5, 0.445), false)
		plaque.pixel_size = 0.0022
		_add(PropLib.bevel_box(Vector3(0.36, 0.1, 0.01)), brass, root, Vector3(0, 0.5, 0.435))
		_icon(wh["ch"], root, Vector3(0, 0.96, 0), Vector3.ZERO, 0.2)
		var rings: Array = []
		for sc in wh["spokes"]:
			var rm := StandardMaterial3D.new()
			rm.albedo_color = Color(0.2, 0.18, 0.12)
			rm.emission_enabled = true
			rm.emission = Gfx.GOLD
			rm.emission_energy_multiplier = 0.2
			_add(Cute.torus(0.38, 0.46), rm, self, c3(sc, 0.015))
			rings.append([sc, rm])
		var w: Dictionary = wh
		_coop.append(func(delta):
			var k: float = float(w["progress"]) / maxf(float(w["total"]), 1.0)
			spin.rotation.y = lerp_angle(spin.rotation.y, k * TAU * 1.5, delta * 8.0)
			for i in 12:
				var lit := k * 12.0 > i + 0.01
				lamps[i].emission = Gfx.GOOD if w["done"] else Gfx.GOLD
				lamps[i].emission_energy_multiplier = 3.0 if lit or w["done"] else 0.1
			for r in rings:
				var held := false
				for a in lv._actors:
					if a.use_held and a.cell() == r[0]:
						held = true
				r[1].emission_energy_multiplier = 2.5 if held else 0.2)
		_hint(self, c3(wh["cell"], 1.8), _ch_color(wh["ch"]), func():
			return "" if w["done"] else "HOLD [E] ON A HANDLE  x%d" % w["need"])

	# ---- leg-up vent: a grille high in the wall; the crawl space behind it is a low duct
	for v in level.vents:
		if v.get("ledge", false):
			continue          # a ledge (Boost) is a low wall: scripts/coop_fx3d.gd builds it
		var sides: Array = level.mounted.get(v["cell"], [Vector2i(-1, 0)])
		var n := Node3D.new()
		var d: Vector2i = sides[0]
		n.position = c3(v["cell"]) + Vector3(d.x, 0, d.y) * 1.0
		n.rotation.y = atan2(float(d.x), float(d.y))
		add_child(n)
		var hidden: bool = level.secrets.has(v["cell"])
		var vent_y := 1.32
		if hidden:
			# a secret vent: a small grille low in the wainscot, flush and painted to match it
			vent_y = 0.5
			var wain: Color = theme["wain"]
			var frame := _add(PropLib.bevel_box(Vector3(0.54, 0.32, 0.016)), Cute.toon(wain.darkened(0.12), Color.WHITE, 0.0, 0.3), n, Vector3(0, vent_y, 0.006))
			frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add(PropLib.bevel_box(Vector3(0.48, 0.26, 0.004)), Cute.pbr(wain.darkened(0.7), 0.95), n, Vector3(0, vent_y, 0.015))
			for i in 4:
				_add(PropLib.bevel_box(Vector3(0.46, 0.022, 0.012)), Cute.toon(wain.darkened(0.05), Color.WHITE, 0.0, 0.3), n,
					Vector3(0, vent_y - 0.1 + i * 0.066, 0.018))
		else:
			var frame := _add(PropLib.bevel_box(Vector3(0.78, 0.5, 0.05)), Cute.toon(Color(0.42, 0.44, 0.48), Color.WHITE, 0.0, 0.7), n, Vector3(0, 1.32, 0.02))
			frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add(PropLib.bevel_box(Vector3(0.7, 0.42, 0.02)), Cute.pbr(Color(0.03, 0.03, 0.035), 0.9), n, Vector3(0, 1.32, 0.04))
			var gr := Node3D.new()       # the slats on their own pivot: they squash when someone climbs through
			gr.name = "grille"
			gr.position = Vector3(0, 1.32, 0.055)
			n.add_child(gr)
			for i in 5:
				_add(PropLib.bevel_box(Vector3(0.68, 0.025, 0.03)), Cute.toon(Color(0.55, 0.57, 0.6), Color.WHITE, 0.0, 0.8), gr, Vector3(0, -0.17 + i * 0.085, 0.0))
		# the tell: a poster whose corner flaps in the draft
		var poster := _add(PropLib.bevel_box(Vector3(0.5, 0.66, 0.008)), Cute.toon(Color(0.9, 0.55, 0.35), Color.WHITE, 0.0, 0.1), n, Vector3(0.75, 1.25, 0.02))
		var txt := _label("HARBOUR\nREGATTA", 30, Color(0.2, 0.1, 0.05), n, Vector3(0.75, 1.32, 0.026), false)
		txt.pixel_size = 0.0028
		poster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var flap := Node3D.new()
		flap.position = Vector3(0.5, 0.92, 0.026)
		n.add_child(flap)
		_add(PropLib.bevel_box(Vector3(0.14, 0.14, 0.006)), Cute.toon(Color(0.96, 0.92, 0.86), Color.WHITE, 0.0, 0.1), flap, Vector3(-0.07, 0.07, 0))
		var vd: Dictionary = v
		var grille: Node3D = n.get_node_or_null("grille")
		var vent_px := Level.center(v["cell"])
		var vs := [9.0]        # seconds since someone last went through (render only)
		_coop.append(func(delta):
			flap.rotation.y = -0.35 - 0.3 * sin(_t * 7.0) * (0.6 + 0.4 * sin(_t * 1.3))
			if grille == null or web_lite or not Art.new_look():
				return
			for a: Actor in level._actors:
				if a.climb > 0 and (a.climb_from.distance_to(vent_px) < Level.TILE * 1.5 or a.climb_to.distance_to(vent_px) < Level.TILE * 1.5):
					vs[0] = 0.0 if vs[0] > 0.6 else vs[0]
			vs[0] += delta
			var w: float = sin(minf(vs[0] / 0.5, 1.0) * PI * 2.0) * exp(-vs[0] * 5.0) if vs[0] < 0.5 else 0.0
			grille.scale = Vector3(1.0 + 0.08 * w, 1.0 - 0.14 * w, 1.0 + 0.6 * absf(w)))
		_draft(n.position + Vector3(d.x, 0, d.y) * 0.9 + Vector3(0, vent_y, 0), -Vector3(d.x, 0, d.y))
		if level.secrets.has(v["cell"]):
			_tells.append([v["front"], "hum", 0.0, v["cell"]])
		_hint(self, n.position + Vector3(d.x, 0, d.y) * 0.4 + Vector3(0, 1.9, 0), Color(0.8, 0.9, 1.0), func():
			if level.secrets.has(vd["cell"]) and not game.fog.found.has(vd["cell"]):
				return ""
			var use := GameSettings.inst().hint("p1_use")
			return "LEG-UP: one braces (hold %s), one climbs (%s)" % [use, use])
	var duct_mat := Cute.pbr(Color(0.42, 0.44, 0.47), 0.5, 0.6)
	for c in level.crawl:
		_add(PropLib.bevel_box(Vector3(2.0, WALL_H - 1.3, 2.0)), _wall_mat, self, c3(c, (WALL_H + 1.3) / 2.0))
		_add(PropLib.bevel_box(Vector3(2.0, 0.04, 2.0)), duct_mat, self, c3(c, 1.29))
		_add(PropLib.bevel_box(Vector3(2.0, 0.02, 2.0)), duct_mat, self, c3(c, 0.012))

	# ---- dead-man's plate: reads "always occupied", not "danger". Two painted footprints,
	# a ring of hand-over arrows (step on as your crewmate steps off) and a DEAD-MAN
	# pressure gauge on a post whose needle drains the moment the plate is empty.
	for dm in level.deadmen:
		var root := Node3D.new()
		root.position = c3(dm["cell"])
		add_child(root)
		var ch_col := _ch_color(dm["ch"])
		_add(Cute.cyl(0.84, 0.04), steel, root, Vector3(0, 0.02, 0))
		var top := _add(Cute.cyl(0.66, 0.1), Cute.toon(Color(0.2, 0.42, 0.46), Color.WHITE, 0.0, 0.5), root, Vector3(0, 0.07, 0))
		var paint := Cute.toon(Color(0.95, 0.96, 0.9), Color.WHITE, 0.0, 0.2)
		for side in [-1.0, 1.0]:      # two footprints: someone always stands here
			var foot := _add(Cute.cyl(0.1, 0.012), paint, top, Vector3(0.17 * side, 0.055, -0.02), Vector3(1.0, 1.0, 1.9))
			foot.rotation.y = -0.08 * side
			_add(Cute.cyl(0.085, 0.012), paint, top, Vector3(0.17 * side, 0.055, 0.25), Vector3(1.0, 1.0, 1.0))
		var arrows := Node3D.new()      # the hand-over ring: two arrows chasing each other round the rim
		arrows.position = Vector3(0, 0.13, 0)
		root.add_child(arrows)
		var amat := glow_mat(ch_col.lerp(Color.WHITE, 0.3), 1.2)
		for half in 2:
			for k in 7:
				var a := half * PI + k * 0.36
				var seg := _add(PropLib.bevel_box(Vector3(0.05, 0.02, 0.2)), amat, arrows, Vector3(cos(a), 0, sin(a)) * 0.56)
				seg.rotation.y = -a
			var ha := half * PI + 7 * 0.36
			var head := MeshInstance3D.new()
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 0.11
			cone.height = 0.2
			cone.radial_segments = 3
			head.mesh = cone
			head.material_override = amat
			head.position = Vector3(cos(ha), 0, sin(ha)) * 0.56
			head.rotation = Vector3(PI / 2, -ha + PI, 0)
			arrows.add_child(head)
		_icon(dm["ch"], top, Vector3(0, 0.056, -0.42), Vector3.ZERO, 0.16)
		# the gauge
		var post := Node3D.new()
		post.position = Vector3(0.78, 0, 0.78)
		post.rotation.y = -3.0 * PI / 4.0      # dial faces back across the plate
		root.add_child(post)
		_add(Cute.cyl(0.035, 0.8), steel, post, Vector3(0, 0.4, 0))
		var face := Node3D.new()
		face.position = Vector3(0, 0.9, 0.0)
		post.add_child(face)
		var rim := _add(Cute.cyl(0.2, 0.06), brass, face, Vector3.ZERO)
		rim.rotation.x = PI / 2
		var dial := _add(Cute.cyl(0.17, 0.01), Cute.toon(Color(0.96, 0.95, 0.9), Color.WHITE, 0.0, 0.3), face, Vector3(0, 0, 0.032))
		dial.rotation.x = PI / 2
		for k in 5:                       # scale: red (empty) -> green (held)
			var t := float(k) / 4.0
			var tick := _add(PropLib.bevel_box(Vector3(0.025, 0.06, 0.01)), glow_mat(Gfx.DANGER.lerp(Gfx.GOOD, t), 1.0), face,
				Vector3(cos(PI * (1.0 - t)) * 0.13, sin(PI * (1.0 - t)) * 0.13 - 0.02, 0.04))
			tick.rotation.z = PI * (1.0 - t) - PI / 2
		var needle := Node3D.new()
		needle.position = Vector3(0, -0.02, 0.045)
		face.add_child(needle)
		_add(PropLib.bevel_box(Vector3(0.12, 0.016, 0.01)), Cute.toon(Color(0.1, 0.1, 0.12)), needle, Vector3(0.06, 0, 0))
		_add(Cute.sphere(0.022), brass, face, Vector3(0, -0.02, 0.05))
		var cap := _label("DEAD-MAN", 40, Color(0.15, 0.15, 0.18), face, Vector3(0, -0.09, 0.042), false)
		cap.pixel_size = 0.0016
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color(0.1, 0.1, 0.1)
		lm.emission_enabled = true
		lm.emission = Gfx.GOLD
		_add(Cute.sphere(0.05), lm, face, Vector3(0, 0.25, 0))
		var lt := _light(post, Vector3(0, 1.15, 0), Gfx.DANGER, 0.0, 3.0)
		var dd: Dictionary = dm
		var shown := [0.0]
		_coop.append(func(delta):
			var on: bool = lv.channels.get(dd["ch"], false)
			top.position.y = lerpf(top.position.y, 0.03 if on else 0.07, delta * 20.0)
			arrows.rotation.y += delta * (1.6 if dd["armed"] and not dd["tripped"] else 0.35)
			# pressure: full while someone stands on it, drains over the grace time when empty
			var k := 0.0
			if dd["tripped"]:
				k = 0.0
			elif on:
				k = 1.0
			elif dd["armed"]:
				k = clampf(1.0 - float(lv.tick - int(dd["last_on"])) / maxf(float(dd["grace"]), 1.0), 0.0, 1.0)
			shown[0] = move_toward(shown[0], k, delta * 6.0)
			needle.rotation.z = PI * (1.0 - shown[0])
			if dd["tripped"]:
				var blink := fmod(_t, 0.5) < 0.25
				lm.emission = Gfx.DANGER
				lm.emission_energy_multiplier = 5.0 if blink else 0.3
				lt.light_energy = 1.5 if blink else 0.0
			elif dd["armed"]:
				lm.emission = Gfx.GOOD if on else Gfx.GOLD
				lm.emission_energy_multiplier = 2.5 if on else 4.0 + 2.0 * sin(_t * 18.0)
				lt.light_energy = 0.0
			else:
				lm.emission = Color(0.5, 0.5, 0.5)
				lm.emission_energy_multiplier = 0.2
				lt.light_energy = 0.0)
		_hint(self, c3(dm["cell"], 1.6), ch_col.lerp(Color.WHITE, 0.3), func():
			return "TRIPPED" if dd["tripped"] else ("KEEP IT HELD: SWAP ON" if dd["armed"] else "STAND HERE (DEAD-MAN)"))
	_build_phase2()


## Small Talk hatches (a service window with a counter and a bell) and heavy crates.
func _build_phase2() -> void:
	var lv := level
	var wood := Cute.toon(Color(0.62, 0.42, 0.24), Color(0.5, 0.33, 0.18), 6.0, 0.35)
	var trim := Cute.toon(Color(0.93, 0.9, 0.84), Color.WHITE, 0.0, 0.5)
	var brass := Cute.toon(Color(0.95, 0.75, 0.32), Color.WHITE, 0.0, 0.95)
	for tk in level.talks:
		var bubbles: Array = []
		for n in _face_nodes(tk["cell"]):
			# the window: a cream frame round a dark pane, a counter ledge, a desk bell, a plaque
			_add(PropLib.bevel_box(Vector3(1.3, 0.08, 0.12)), trim, n, Vector3(0, 1.62, 0.04))
			_add(PropLib.bevel_box(Vector3(1.3, 0.08, 0.12)), trim, n, Vector3(0, 0.98, 0.04))
			for x in [-0.61, 0.61]:
				_add(PropLib.bevel_box(Vector3(0.08, 0.7, 0.12)), trim, n, Vector3(x, 1.3, 0.04))
			_add(PropLib.bevel_box(Vector3(1.16, 0.56, 0.02)), Cute.toon(Color(0.16, 0.22, 0.3), Color.WHITE, 0.0, 0.95), n, Vector3(0, 1.3, -0.02))
			_add(PropLib.bevel_box(Vector3(1.4, 0.06, 0.42)), wood, n, Vector3(0, 0.95, 0.2))
			_add(Cute.sphere(0.07), brass, n, Vector3(0.38, 1.02, 0.25)).scale = Vector3(1, 0.6, 1)
			var pl := _label("INFO", 30, Color(0.95, 0.85, 0.5), n, Vector3(0, 1.75, 0.08), false)
			pl.pixel_size = 0.004
			var b := _label("", 30, Color(0.98, 0.98, 1.0), n, Vector3(0, 1.95, 0.3))
			bubbles.append(b)
		var t: Dictionary = tk
		_coop.append(func(_delta):
			var g: Dictionary = lv.guards[t["guard"]] if t["guard"] < lv.guards.size() else {}
			var talking: bool = not g.is_empty() and g["state"] == Level.G_TALK
			for b in bubbles:   # the guard does the talking; the hatch only says when he's had enough
				b.visible = not talking and not g.is_empty() and g["bored"]
				b.text = "BACK TO WORK"
				b.modulate = Color(0.75, 0.78, 0.85))
		# the bound key, or the pad button after a gamepad input (Ui.prompt); refreshed twice a
		# second, not every frame (a regex: no per-frame cost in the browser)
		var chat := ["", -9.0]
		_hint(self, c3(tk["cell"], 2.3), Color(0.95, 0.85, 0.5), func():
			if _t - float(chat[1]) > 0.5:
				chat[0] = Ui.prompt("CHAT UP THE GUARD [hold E]")
				chat[1] = _t
			return chat[0])
	for cr in level.crates:
		var root := Node3D.new()
		add_child(root)
		var body := Node3D.new()
		root.add_child(body)
		_add(PropLib.bevel_box(Vector3(1.15, 0.85, 0.95)), wood, body, Vector3(0, 0.425, 0))
		for y in [0.12, 0.73]:
			_add(PropLib.bevel_box(Vector3(1.19, 0.08, 0.99)), Cute.toon(Color(0.45, 0.3, 0.17), Color.WHITE, 0.0, 0.3), body, Vector3(0, y, 0))
		for x in [-0.56, 0.56]:
			_add(PropLib.bevel_box(Vector3(0.06, 0.12, 0.3)), Cute.toon(Color(0.2, 0.2, 0.22), Color.WHITE, 0.0, 0.7), body, Vector3(x, 0.55, 0))
		var tag := _label("FRAGILE", 34, Color(0.85, 0.2, 0.15), body, Vector3(0, 0.45, 0.48), false)
		tag.pixel_size = 0.004
		if int(cr["value"]) > 0:
			var v := _label("$%d" % cr["value"], 34, Gfx.GOLD, body, Vector3(0, 0.45, -0.48), false)
			v.pixel_size = 0.004
			v.rotation.y = PI
		var c: Dictionary = cr
		_fogables.append([root, func(): return Level.cell_of(c["pos"])])
		_coop.append(func(delta):
			root.visible = not c["gone"]
			var up: bool = c["ca"] != null
			root.position = root.position.lerp(p3(c["pos"], 0.32 if up else 0.0), minf(1.0, delta * 20.0))
			if up:
				var d: Vector2 = c["cb"].position - c["ca"].position
				root.rotation.y = lerp_angle(root.rotation.y, yaw_of(d.orthogonal()), delta * 10.0)
			body.rotation.z = sin(_t * 9.0) * 0.03 if up else 0.0)


## The monitor's prop: a grey steel security desk, a bright screen with a scan-line
## glow, keyboard and a SECURITY plate. Returns where the digits go (on the screen).
func _make_security_desk(root: Node3D, screen_col: Color) -> Vector3:
	var metal := Cute.toon(Color(0.42, 0.45, 0.5), Color.WHITE, 0.0, 0.7)
	var dark := Cute.toon(Color(0.1, 0.11, 0.14), Color.WHITE, 0.0, 0.5)
	_add(PropLib.bevel_box(Vector3(1.2, 0.07, 0.62)), metal, root, Vector3(0, 0.72, 0))
	_add(PropLib.bevel_box(Vector3(0.36, 0.68, 0.56)), metal, root, Vector3(-0.4, 0.36, 0))      # drawer pedestal
	_add(PropLib.bevel_box(Vector3(0.05, 0.68, 0.56)), metal, root, Vector3(0.56, 0.36, 0))
	for k in 3:
		_add(PropLib.bevel_box(Vector3(0.2, 0.025, 0.01)), dark, root, Vector3(-0.4, 0.58 - k * 0.2, 0.285))
	_add(PropLib.bevel_box(Vector3(0.66, 0.48, 0.07)), dark, root, Vector3(0, 1.04, -0.12))     # monitor housing
	_add(PropLib.bevel_box(Vector3(0.08, 0.2, 0.08)), dark, root, Vector3(0, 0.82, -0.14))
	_add(PropLib.bevel_box(Vector3(0.58, 0.4, 0.02)), glow_mat(screen_col.darkened(0.35), 1.6), root, Vector3(0, 1.04, -0.08))
	for k in 4:   # scan lines
		_add(PropLib.bevel_box(Vector3(0.56, 0.008, 0.004)), glow_mat(screen_col.lightened(0.3), 0.8), root, Vector3(0, 0.9 + k * 0.09, -0.068))
	_add(PropLib.bevel_box(Vector3(0.44, 0.03, 0.16)), dark, root, Vector3(0, 0.77, 0.1))       # keyboard
	var plate := _label("SECURITY", 40, Color(0.85, 0.9, 1.0), root, Vector3(0, 0.6, 0.315), false)
	plate.pixel_size = 0.0022
	_add(PropLib.bevel_box(Vector3(0.36, 0.08, 0.01)), Cute.toon(Color(0.15, 0.25, 0.55)), root, Vector3(0, 0.6, 0.31))
	return Vector3(0, 1.05, -0.065)


## The sticky note's prop: a cork notice board on two legs with a few pinned scraps and a
## big yellow sticky note. Returns where the digits go (on the sticky).
func _make_cork_board(root: Node3D) -> Vector3:
	var wood := Cute.toon(Color(0.45, 0.3, 0.18), Color.WHITE, 0.0, 0.5)
	var cork := Cute.toon(Color(0.72, 0.52, 0.32), Color.WHITE, 0.0, 0.1)
	for x in [-0.5, 0.5]:
		_add(PropLib.bevel_box(Vector3(0.06, 1.5, 0.06)), wood, root, Vector3(x, 0.75, -0.1))
	_add(PropLib.bevel_box(Vector3(1.08, 0.78, 0.06)), wood, root, Vector3(0, 1.08, -0.1))
	_add(PropLib.bevel_box(Vector3(0.98, 0.68, 0.02)), cork, root, Vector3(0, 1.08, -0.065))
	var scraps := [[Vector3(-0.3, 1.24, -0.05), Color(0.95, 0.95, 0.97), 0.1], [Vector3(-0.28, 0.92, -0.05), Color(1.0, 0.7, 0.75), -0.15],
		[Vector3(0.3, 1.31, -0.05), Color(0.7, 0.85, 1.0), 0.06]]
	for sc in scraps:
		var pc := _add(PropLib.bevel_box(Vector3(0.22, 0.17, 0.004)), Cute.toon(sc[1], Color.WHITE, 0.0, 0.1), root, sc[0])
		pc.rotation.z = sc[2]
		_add(Cute.sphere(0.018), glow_mat(Gfx.DANGER, 0.4), root, sc[0] + Vector3(0, 0.06, 0.008))
	var nt := _add(PropLib.bevel_box(Vector3(0.56, 0.34, 0.006)), Cute.toon(Color(1.0, 0.9, 0.25), Color.WHITE, 0.0, 0.1), root, Vector3(0.12, 0.99, -0.048))
	nt.rotation.z = 0.12      # same tilt as the digits written on it
	_add(Cute.sphere(0.02), glow_mat(Color(0.2, 0.5, 1.0), 0.4), root, Vector3(0.1, 1.15, -0.04))
	return Vector3(0.12, 0.98, -0.042)


## A switch set into a wall. As a secret ("hidden latch") it looks like a small brass wall
## lamp with scratch marks around it; it clicks softly when you're right next to it.
func _make_wall_button(b: Dictionary) -> void:
	var col := _ch_color(b["ch"])
	var secret: bool = level.secrets.has(b["cell"])
	for n in _face_nodes(b["cell"]):
		var brass := Cute.toon(Color(1.0, 0.82, 0.42), Color.WHITE, 0.0, 1.0)
		_add(Cute.cyl(0.09, 0.04), brass, n, Vector3(0, 0.95, 0.02)).rotation.x = PI / 2
		var btn := _add(Cute.sphere(0.06), _glow(Color(1.0, 0.85, 0.55) if secret else col, 0.6), n, Vector3(0, 0.95, 0.05))
		var light := _light(n, Vector3(0, 0.95, 0.2), Color(1.0, 0.8, 0.5), 0.15, 1.5)
		_buttons.append({"b": b, "btn": btn, "light": light, "wall": true})
		if secret:
			var scratch := Cute.pbr(Color(0.12, 0.1, 0.09), 0.9)
			for i in 6:
				var s := _add(PropLib.bevel_box(Vector3(0.22, 0.008, 0.004)), scratch, n, Vector3(-0.12 + (i % 3) * 0.12, 0.83 + (i / 3) * 0.24, 0.003))
				s.rotation.z = 0.5 + (i % 2) * 0.35
		else:
			_icon(b["ch"], n, Vector3(0, 1.15, 0.01), Vector3(PI / 2, 0, 0), 0.14)
	if secret:
		_tells.append([b["cell"] + Vector2i(level.mounted[b["cell"]][0]), "click", 0.0, b["cell"]])


## A door that looks like a stretch of wall: the same wall material, plus subtle tells
## (a seam that doesn't line up, light leaking under it, scuffs and a draft).
## A door that gives way (the Rush): an old orange one, split down the middle, with boards nailed
## over it. No lamp, no sign: nothing in the building opens it.
func _make_cracked_door(c: Vector2i, root: Node3D, slab: Node3D) -> Dictionary:
	PropParts.attach(slab, PropParts.get_part("door", Color(0.95, 0.5, 0.25)))
	PropParts.attach(root, PropParts.get_part("door_frame"))
	var dark := Cute.pbr(Color(0.05, 0.035, 0.03), 0.9, 0.0)
	var wood := Cute.pbr(Color(0.62, 0.4, 0.2), 0.8, 0.0)
	var nail := Cute.pbr(Color(0.75, 0.76, 0.8), 0.35, 0.8)
	for side in [-1.0, 1.0]:
		var face := Node3D.new()
		face.position = Vector3(0, 0, 0.19 * side)
		face.rotation.y = 0.0 if side > 0.0 else PI
		slab.add_child(face)
		# the crack: a dark zigzag with branches
		var pts := [Vector2(0.06, 2.2), Vector2(-0.16, 1.9), Vector2(0.1, 1.62), Vector2(-0.1, 1.3), Vector2(0.16, 1.0), Vector2(-0.06, 0.7), Vector2(0.12, 0.3)]
		var lines: Array = []
		for i in pts.size() - 1:
			lines.append([pts[i], pts[i + 1], 0.05 - 0.004 * i])
		lines.append_array([[pts[1], Vector2(-0.52, 1.98), 0.03], [pts[2], Vector2(0.5, 1.78), 0.03], [pts[3], Vector2(-0.5, 1.12), 0.03], [pts[4], Vector2(0.56, 0.84), 0.03], [pts[5], Vector2(-0.42, 0.46), 0.025]])
		for l in lines:
			var d: Vector2 = l[1] - l[0]
			_add(_box(Vector3(l[2], d.length() + 0.03, 0.012)), dark, face, Vector3((l[0].x + l[1].x) / 2.0, (l[0].y + l[1].y) / 2.0, 0.0)).rotation.z = d.angle() - PI / 2.0
		for b in [[1.62, 0.2], [0.82, -0.13]]:      # two boards, askew
			var board := Node3D.new()
			board.position = Vector3(0, b[0], 0.03)
			board.rotation.z = b[1]
			face.add_child(board)
			_add(_box(Vector3(1.62, 0.2, 0.045)), wood, board)
			for x in [-0.7, 0.7]:
				_add(Cute.sphere(0.022), nail, board, Vector3(x, 0.03, 0.025))
	return {"cell": c, "slab": slab, "lock": false, "open": 0.0}


func _make_secret_door(c: Vector2i, root: Node3D, slab: Node3D) -> Dictionary:
	_add(PropLib.bevel_box(Vector3(2.0, WALL_H, 2.0)), _wall_mat, slab, Vector3(0, WALL_H / 2.0, 0))
	var seam := Cute.pbr(Color(0.03, 0.03, 0.03), 0.9)
	var leak := glow_mat(Color(1.0, 0.85, 0.55), 1.6)
	var scuff := StandardMaterial3D.new()
	scuff.albedo_color = Color(0.1, 0.09, 0.08, 0.45)
	scuff.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for side in [-1.0, 1.0]:
		_add(PropLib.bevel_box(Vector3(0.012, WALL_H - 0.2, 0.01)), seam, slab, Vector3(0.55, WALL_H / 2.0, 1.003 * side))
		_add(PropLib.bevel_box(Vector3(0.012, WALL_H - 0.2, 0.01)), seam, slab, Vector3(-0.62, WALL_H / 2.0 + 0.02, 1.003 * side))
		_add(PropLib.bevel_box(Vector3(1.15, 0.012, 0.01)), leak, root, Vector3(-0.03, 0.008, 1.006 * side))
		for i in 7:
			var a := -0.9 + i * 0.3
			var s := _add(PropLib.bevel_box(Vector3(0.28, 0.004, 0.035)), scuff, root, Vector3(-0.03 + sin(a) * 0.8, 0.006, (1.0 + cos(a) * 0.55) * side))
			s.rotation.y = a
	var horizontal := _horizontal(c)
	for side in [-1.0, 1.0]:
		var out := Vector3(0, 0, side) if horizontal else Vector3(side, 0, 0)
		if level.tile_at(c + Vector2i(int(out.x), int(out.z))) == Level.FLOOR:
			_draft(c3(c, 0.9) + out * 2.2, -out)
	_tells.append([c, "hum", 0.0, c])
	return {"cell": c, "slab": slab, "lock": false, "open": 0.0}


static var _mote_mat: StandardMaterial3D


## Dust motes drifting towards something: a draft nobody can explain. A few soft, round,
## additive specks that fade in and out (subtle: you notice them when you look).
func _draft(pos: Vector3, toward: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.amount = 6
	p.lifetime = 3.0
	p.preprocess = 3.0
	p.position = pos
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.45, 0.35, 0.45)
	p.direction = toward.normalized()
	p.spread = 12.0
	p.initial_velocity_min = 0.18
	p.initial_velocity_max = 0.32
	p.gravity = Vector3(0, 0.015, 0)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var ramp := Gradient.new()      # fade in, drift, fade out
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.7, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _mote_mat == null:
		var dot := Gradient.new()
		dot.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		dot.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		var tex := GradientTexture2D.new()
		tex.gradient = dot
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 32
		tex.height = 32
		_mote_mat = StandardMaterial3D.new()
		_mote_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mote_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mote_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_mote_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_mote_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_mote_mat.vertex_color_use_as_albedo = true
		_mote_mat.albedo_texture = tex
		_mote_mat.albedo_color = Color(1.0, 0.95, 0.82, 0.35)
	var q := QuadMesh.new()
	q.size = Vector2(0.035, 0.035)
	q.material = _mote_mat
	p.mesh = q
	add_child(p)


## Can the local player read this prop right now? (Up close and looking at it.) Visual only.
func _viewer_reads(cell: Vector2i) -> bool:
	if viewer == null or not is_instance_valid(viewer):
		return false
	var to: Vector2 = Level.center(cell) - viewer.position
	return to.length() <= 1.6 * Level.TILE and (to.length() < 12.0 or to.normalized().dot(viewer.facing) > 0.35)


## Soft positional cues near undiscovered secrets: a click by a hidden latch, a hum by a
## hidden passage. Played only for the local player, and only while it is still a secret.
func _update_tells() -> void:
	if game == null or viewer == null or not is_instance_valid(viewer) or not game.is_playing():
		return
	for t in _tells:
		if game.fog.found.has(t[3]) or _t < t[2]:
			continue
		var d: float = viewer.position.distance_to(Level.center(t[0])) / Level.TILE
		if d < 1.6:
			game._play("click" if t[1] == "click" else "hum", -10.0 - d * 4.0)
			t[2] = _t + (1.4 if t[1] == "click" else 2.2)


## A thin glowing ring under anyone holding E (bracing, on a wheel handle, on a spring lever),
## so you can see your partner's (or your ghost's) hands are busy.
func _hold_ring(a: Actor, node: Node3D) -> void:
	var id := a.get_instance_id()
	if not _holds.has(id):
		if not a.use_held:
			return
		var r := _add(Cute.torus(0.36, 0.42), _glow(a.color.lerp(Gfx.GHOST_TINT, 0.3 if a.is_ghost else 0.0), 2.5), node, Vector3(0, 0.03, 0))
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_holds[id] = r
	_holds[id].visible = a.use_held
