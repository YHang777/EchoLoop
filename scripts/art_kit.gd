class_name ArtKit
## The "toy-heist diorama" district kit (docs/ART_BIBLE.md), render side only: the new
## surface shaders, the chunky bevelled kit pieces (corner bumpers, kick rails, wall caps),
## the lighting recipe and the loot glow. Built from the same Level grid as heist3d.gd and
## never read by the simulation; colliders and the grid are untouched.
## Behind Art.new_look() / Art.district() until the direction is approved.

## Per district: palette, lighting recipe and kit. Same keys as Heist3D.THEMES (the parts
## of heist3d.gd that are not converted yet still read them), plus the toy-look keys:
##   "toy": the kit's surface recipe, "amb_k": ambient multiplier, "moon": [colour, energy,
##   pitch], "fog": depth-fog colour, "haze": volumetric fog albedo, "grade": Look.GRADES id.
const THEMES := {
	# Moonlit harbour warehouse: cool painted steel and putty blocks in the shade, warm
	# sodium pools on sealed concrete, safety-yellow bumpers as the one saturated accent.
	"docks": {
		"floor": [Color(0.50, 0.475, 0.44), Color(0.455, 0.44, 0.415)], "floor_mode": 4,
		"carpet": [Color(0.43, 0.43, 0.425), Color(0.40, 0.405, 0.40)], "carpet_mode": 4,
		"tex": {"floor": ["concrete", 0.3, 1.0, 0.85, 0.05], "carpet": ["concrete", 0.3, 1.0, 0.85, 0.05],
			"lo": ["block", Vector2(0.55, 0.55)], "up": ["corrugated", Vector2(0.5, 0.5)], "ceil": ["corrugated", 0.5]},
		"wain": Color(0.4, 0.42, 0.43), "paper": [Color(0.11, 0.26, 0.33), Color(0.09, 0.22, 0.29)],
		"trim": Color(0.98, 0.7, 0.1), "top": Color(0.3, 0.34, 0.38), "ceiling": Color(0.3, 0.36, 0.44),
		"light": Color(1.0, 0.7, 0.42), "ambient": Color(0.4, 0.53, 0.72), "wall_mode": 1, "ceil_mode": 1, "bounce": 0.08,
		"props": ["crate", "barrel", "pallet", "sign", "lockers", "cylinders", "toolboard", "crate", "vending", "extinguisher", "barrel", "pallet"],
		"toy": {
			"line": Color(0.98, 0.72, 0.12),        # painted keep-clear line round every room
			"skirt": Color(0.1, 0.12, 0.15),
			"bumper": Color(1.0, 0.76, 0.16),         # kick rail + corner bumpers (safety yellow)
			"bumper_dark": Color(0.1, 0.11, 0.13),   # the hazard stripes on the corner bumpers
			"cap": Color(0.19, 0.22, 0.25),
			"lamp": "highbay",
		},
		"amb_k": 0.8, "moon": [Color(0.5, 0.68, 1.0), 0.42, -32.0], "fog": Color(0.05, 0.085, 0.12),
		"haze": Color(0.74, 0.84, 1.0), "grade": "docks_toy",
	},
	# After-hours marble hall: bottle-green plaster bays and walnut panelling in the cool
	# moonlit shade, warm brass globes pooling on cream marble, polished brass as the accent.
	"bank": {
		"floor": [Color(0.8, 0.75, 0.65), Color(0.72, 0.69, 0.61)], "floor_mode": 0,
		"carpet": [Color(0.12, 0.32, 0.2), Color(0.1, 0.28, 0.17)], "carpet_mode": 3,
		"tex": {"floor": ["marble", 0.45, 1.0, 0.9, 0.0], "carpet": ["carpet", 1.4, 0.55, 0.0, 0.92],
			"lo": ["wood", Vector2(0.6, 0.6)], "up": ["damask", Vector2(1.6, 1.05)], "ceil": ["plaster", 0.35]},
		"wain": Color(0.36, 0.22, 0.14), "paper": [Color(0.17, 0.33, 0.23), Color(0.14, 0.29, 0.2)],
		"trim": Color(0.76, 0.72, 0.62), "top": Color(0.5, 0.48, 0.44), "ceiling": Color(0.3, 0.35, 0.34),
		"light": Color(1.0, 0.76, 0.5), "ambient": Color(0.48, 0.55, 0.6), "wall_mode": 0, "ceil_mode": 0, "bounce": 0.08,
		"props": ["plant", "painting", "sign", "bench", "filing", "atm", "water", "clock", "plant", "painting", "extinguisher", "radiator"],
		"toy": {
			"line": Color(0.86, 0.66, 0.3),          # brass inlay round every room
			"skirt": Color(0.13, 0.08, 0.06),
			"bumper": Color(0.92, 0.7, 0.36),        # brass: chair rail, pilaster feet, lamp fittings
			"bumper_dark": Color(0.3, 0.18, 0.11),   # walnut pilasters
			"cap": Color(0.24, 0.25, 0.23),
			"inset": Color(0.08, 0.22, 0.17),        # bottle-green keystones in the marble
			"beam": Color(0.42, 0.4, 0.35), "thread": Color(0.5, 0.42, 0.24),
			"lamp": "globe", "lamp_y": 0.5, "rail": "brass", "post": "pilaster", "coffer": true,
			"lo": 1, "up": 1, "floor": 1, "carpet": 2,
		},
		"amb_k": 0.72, "moon": [Color(0.6, 0.74, 1.0), 0.34, -32.0], "fog": Color(0.06, 0.08, 0.08),
		"haze": Color(0.78, 0.86, 0.95), "grade": "bank_toy",
	},
	# Closed gallery: oxblood bays over a warm sandstone dado, honey oak parquet, gilt rails
	# and crown; warm gallery spots in pools, moonlit skylights as the cool counterpoint.
	"museum": {
		"floor": [Color(0.62, 0.44, 0.24), Color(0.53, 0.37, 0.19)], "floor_mode": 2,
		"carpet": [Color(0.25, 0.07, 0.075), Color(0.21, 0.06, 0.065)], "carpet_mode": 3,
		"tex": {"floor": ["parquet", 0.42, 1.0, 0.55, 0.0], "carpet": ["carpet", 1.4, 0.55, 0.0, 0.92],
			"lo": ["wood", Vector2(0.6, 0.6)], "up": ["damask", Vector2(1.6, 1.05)], "ceil": ["plaster", 0.35]},
		"wain": Color(0.62, 0.55, 0.45), "paper": [Color(0.38, 0.1, 0.1), Color(0.33, 0.09, 0.09)],
		"trim": Color(0.85, 0.66, 0.32), "top": Color(0.5, 0.46, 0.4), "ceiling": Color(0.3, 0.29, 0.31),
		"light": Color(1.0, 0.84, 0.64), "ambient": Color(0.5, 0.52, 0.62), "wall_mode": 0, "ceil_mode": 0, "bounce": 0.07,
		"props": ["painting", "exhibit", "pedestal", "painting", "plant", "sign", "cabinet", "bench", "painting", "pedestal", "extinguisher"],
		"toy": {
			"line": Color(0.27, 0.16, 0.09),          # a walnut border band in the parquet
			"skirt": Color(0.2, 0.06, 0.06),
			"bumper": Color(0.85, 0.66, 0.32),        # gilt: rail, pilaster feet
			"bumper_dark": Color(0.6, 0.54, 0.44),    # sandstone pilasters
			"cap": Color(0.26, 0.24, 0.21),
			"beam": Color(0.42, 0.39, 0.36), "thread": Color(0.4, 0.28, 0.13),
			"sky": Color(0.11, 0.17, 0.27),           # moonlit skylight bays
			"lamp": "track", "lamp_y": 0.33, "rail": "brass", "post": "pilaster", "coffer": true,
			"lo": 2, "up": 1, "floor": 3, "carpet": 2,
		},
		"amb_k": 0.75, "moon": [Color(0.55, 0.7, 1.0), 0.42, -40.0], "fog": Color(0.06, 0.06, 0.08),
		"haze": Color(0.8, 0.85, 0.95), "grade": "museum_toy",
	},
	# Back of house after the floor closes: aubergine bays over black lacquer, taupe marble,
	# a plum ring carpet; warm tungsten drums in pools, cool violet shade, and one
	# magenta-violet neon strip as the accent (never red: red is threat).
	"casino": {
		"floor": [Color(0.58, 0.5, 0.44), Color(0.5, 0.44, 0.39)], "floor_mode": 0,
		"carpet": [Color(0.25, 0.11, 0.23), Color(0.2, 0.085, 0.19)], "carpet_mode": 3,
		"tex": {"floor": ["marble", 0.45, 1.0, 0.8, 0.0], "carpet": ["carpet", 1.4, 0.55, 0.0, 0.92],
			"lo": ["wood", Vector2(0.6, 0.6)], "up": ["damask", Vector2(1.6, 1.05)], "ceil": ["plaster", 0.35]},
		"wain": Color(0.17, 0.1, 0.15), "paper": [Color(0.36, 0.17, 0.35), Color(0.32, 0.15, 0.31)],
		"trim": Color(0.8, 0.68, 0.46), "top": Color(0.36, 0.32, 0.34), "ceiling": Color(0.2, 0.16, 0.22),
		"light": Color(1.0, 0.74, 0.48), "ambient": Color(0.52, 0.47, 0.62), "wall_mode": 0, "ceil_mode": 0, "bounce": 0.07,
		"props": ["plant", "sign", "slot", "painting", "bench", "slot", "plant", "vending", "painting", "slot", "clock"],
		"toy": {
			"line": Color(0.8, 0.68, 0.46),           # a champagne inlay round every room
			"skirt": Color(0.05, 0.04, 0.05),
			"bumper": Color(0.86, 0.32, 1.0),         # the neon strip (magenta-violet)
			"bumper_dark": Color(0.08, 0.07, 0.09),   # black lacquer pilasters
			"foot": Color(0.8, 0.68, 0.46),           # champagne metal: pilaster feet, lamp fittings
			"cap": Color(0.19, 0.16, 0.19),
			"inset": Color(0.2, 0.08, 0.19), "thread": Color(0.42, 0.3, 0.24),
			"lamp": "drum", "lamp_y": 0.5, "rail": "neon", "post": "pilaster",
			"lo": 1, "up": 1, "floor": 1, "carpet": 4,
		},
		"amb_k": 0.75, "moon": [Color(0.62, 0.66, 1.0), 0.3, -32.0], "fog": Color(0.07, 0.06, 0.09),
		"haze": Color(0.86, 0.82, 0.95), "grade": "casino_toy",
	},
}


static func theme(id: String) -> Dictionary:
	return THEMES.get(id, {})


# ---------------------------------------------------------------- surfaces

## Industrial toy wall: chunky pillowed blocks below (big soft bevels, one flat paint colour
## per block, no photo texture), broad smooth corrugation above in two panel tones, a dark
## skirting, soft AO toward floor and ceiling and the fake floor bounce of WALL_SHADER.
## Low-frequency detail only: it reads at a glance and stays quiet behind the crew.
const WALL := """
shader_type spatial;
uniform vec3 lo_col : source_color;
uniform vec3 up_col : source_color;
uniform vec3 up_col2 : source_color;
uniform vec3 skirt_col : source_color;
uniform vec3 top_col : source_color;
uniform float wall_h = 2.3;
uniform float dado_h = 0.9;
uniform int lo_mode = 0;      // 0 pillowed blocks (docks), 1 raised wood panels (bank), 2 dressed stone ashlar (museum)
uniform int up_mode = 0;      // 0 corrugated steel (docks), 1 panelled plaster with mouldings (bank)
uniform vec3 trim_col : source_color = vec3(0.9, 0.85, 0.75);
uniform vec3 bounce_col : source_color = vec3(1.0);
uniform float bounce = 0.0;
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
#NOISE
void fragment() {
	float side = 1.0 - step(0.5, abs(wnorm.y));
	float u = abs(wnorm.x) > 0.5 ? wpos.z : wpos.x;
	float y = wpos.y;
	float aa = max(fwidth(u), fwidth(y));
	vec3 c; float rough; float metal = 0.0; float h = 0.0;
	if (y < dado_h && lo_mode == 1) {
		// raised wood panels 0.6 m wide between stiles: a broad 3 cm bevel up to a flat
		// field, one tone per panel, a lighter top rail just under the chair rail
		float pu = u / 0.6;
		float fx = fract(pu);
		float ex = min(fx, 1.0 - fx) * 0.6;
		float fy0 = 0.22, fy1 = dado_h - 0.12;
		float ey = min(y - fy0, fy1 - y);
		float inset = min(ex - 0.07, ey);
		float field = smoothstep(0.0, 0.03, inset);
		float groove = 1.0 - smoothstep(0.0, 0.006 + aa, abs(inset));
		float id = hash(vec2(floor(pu), 3.0));
		c = lo_col * (0.95 + 0.08 * id);
		c *= mix(1.0, 1.06, field) * (1.0 - 0.35 * groove);
		c *= 0.96 + 0.06 * noise(vec2(u * 0.7, y * 9.0));      // a whisper of grain, very low contrast
		h = field * 0.008 + smoothstep(-0.003 - aa, 0.003 + aa, inset) * 0.004;      // (a hard step here drew the groove as a dotted line)
		rough = 0.42;
	} else if (y < dado_h && lo_mode == 2) {
		// dressed stone: 1.2 x 0.45 m ashlar courses with a fine recessed joint and a soft
		// arris, one warm tone per stone, a moulded plinth course at the top
		float row = floor(y / 0.45);
		float bu = u / 1.2 + 0.5 * mod(row, 2.0);
		vec2 f = vec2(fract(bu), fract(y / 0.45));
		vec2 e = min(f, 1.0 - f) * vec2(1.2, 0.45);
		float d = min(e.x, e.y);
		float arris = smoothstep(0.0, 0.015, d);
		float id = hash(vec2(floor(bu), row + 11.0));
		c = lo_col * (0.93 + 0.1 * id) * mix(0.62, 1.0, arris);
		c *= 0.97 + 0.05 * noise(vec2(u, y) * 1.3 + id * 7.0);
		h = arris * 0.006;
		rough = 0.72;
	} else if (y < dado_h) {
		// running-bond blocks 0.6 x 0.3 m, pillowed: a 4 cm rounded bevel into a dark joint
		float row = floor(y / 0.3);
		float bu = u / 0.6 + 0.5 * mod(row, 2.0);
		vec2 f = vec2(fract(bu), fract(y / 0.3));
		vec2 e = min(f, 1.0 - f) * vec2(0.6, 0.3);
		float d = min(e.x, e.y);
		float pillow = smoothstep(0.0, 0.04, d);
		h = sqrt(pillow) * 0.014;
		float id = hash(vec2(floor(bu), row));
		c = lo_col * (0.95 + 0.07 * id) * mix(0.68, 1.0, pillow);
		rough = 0.66;
	} else if (up_mode == 1) {
		// painted plaster in 1.2 m bays, each framed by a raised moulding 12 cm in, a crown
		// band in the trim colour at the top; broad soft mottling, never a pattern
		float pu = u / 1.2;
		float fx = fract(pu);
		float ex = min(fx, 1.0 - fx) * 1.2;
		float y0 = dado_h + 0.16, y1 = wall_h - 0.34;
		float ey = min(y - y0, y1 - y);
		float d = min(ex - 0.12, ey);
		float mould = 1.0 - smoothstep(0.012, 0.022 + aa, abs(d));
		c = mix(up_col, up_col2, 0.5 + 0.5 * noise(vec2(u, y) * 0.45));
		c *= mix(0.94, 1.0, smoothstep(-0.05, 0.05, d));
		c = mix(c, c * 1.22, mould);
		h = mould * 0.006;
		float crown = smoothstep(wall_h - 0.2, wall_h - 0.19 + aa, y);
		c = mix(c, trim_col, crown);
		h += crown * 0.01;
		rough = mix(0.62, 0.4, mould);
	} else {
		// corrugated sheet: a crisp trapezoid rib every 0.15 m (flat crests catch a long
		// metallic highlight), 1.2 m panels in two paint tones, a seam between them
		float fr = fract(u / 0.15);
		float faa = fwidth(u / 0.15) * 1.5;
		float rib = smoothstep(0.18 - faa, 0.32 + faa, fr) * (1.0 - smoothstep(0.68 - faa, 0.82 + faa, fr));
		float pu = u / 1.2;
		float pid = hash(vec2(floor(pu), 7.0));
		c = mix(up_col, up_col2, step(0.5, pid)) * (0.9 + 0.1 * rib);
		h = rib * 0.009;
		float sd = abs(fract(pu) - 0.5) * 1.2;
		float seam = smoothstep(0.585 - aa, 0.595, sd);
		c *= 1.0 - seam * 0.4;
		// a lighter band of paint toward the top (reads as height, not as dirt)
		c *= mix(0.88, 1.1, smoothstep(dado_h, wall_h, y));
		rough = 0.36;
		metal = 0.45;
	}
	// dark skirting: a 14 cm plinth with a rounded top edge
	float sk = 1.0 - smoothstep(0.135 - aa, 0.14 + aa, y);
	c = mix(c, skirt_col, sk);
	h += sk * 0.01;
	rough = mix(rough, 0.4, sk);
	// soft contact shadow toward the floor and the ceiling
	c *= mix(0.6, 1.0, smoothstep(0.0, 0.5, y)) * mix(0.6, 1.0, smoothstep(wall_h, wall_h - 0.55, y));
	c = mix(c, top_col, 1.0 - side);
	ALBEDO = c;
	EMISSION = c * bounce_col * bounce * side * mix(1.0, 0.45, smoothstep(0.3, wall_h, y));
	ROUGHNESS = rough;
	METALLIC = metal * side;
	NORMAL = bump(NORMAL, VERTEX, h * side);
}
"""

## Sealed-concrete slabs: one 2 m slab per cell with a bevelled joint, a faint two-tone
## slab-to-slab variation, broad soft mottling (no scan), a painted keep-clear line that
## follows every wall at 0.4 m (traced from the contact-shadow map, so it rounds the
## corners by itself) and the floor contact shadow of FLOOR_SHADER.
const FLOOR := """
shader_type spatial;
uniform vec3 col_a : source_color = vec3(0.5);
uniform vec3 col_b : source_color = vec3(0.45);
uniform vec3 line_col : source_color = vec3(1.0, 0.7, 0.1);
uniform float line_k = 1.0;
uniform int pattern = 0;      // 0 concrete slabs (docks), 1 marble tiles + inset keystones (bank), 2 plush carpet, 3 basket-weave oak parquet (museum), 4 ring-and-dot carpet (casino)
uniform vec3 inset_col : source_color = vec3(0.1, 0.25, 0.2);
uniform sampler2D occ_map : filter_linear, repeat_disable, hint_default_black;
uniform vec2 occ_size = vec2(1.0);
uniform float occ_k = 0.0;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
#NOISE
void fragment() {
	vec2 p = wpos.xz;
	float aa = max(fwidth(p.x), fwidth(p.y));
	vec2 g = floor(p * 0.5);
	vec2 f = fract(p * 0.5);
	vec2 e = min(f, 1.0 - f) * 2.0;
	float d = min(e.x, e.y);
	float joint = 1.0 - smoothstep(0.008, 0.008 + aa * 1.5, d);
	float bevel = smoothstep(0.0, 0.035, d);
	vec3 c = mix(col_a, col_b, hash(g));
	c *= 0.95 + 0.07 * noise(p * 0.21 + 5.3) + 0.03 * noise(p * 0.9 + 1.7);
	c *= 1.0 - joint * 0.45;
	float rough = 0.58 + 0.12 * noise(p * 0.35);
	float h = bevel * 0.004;
	if (pattern == 1) {
		// polished marble: 1 m tiles, two tones in a checker, one soft vein drift per tile
		// (very low contrast), a small inset keystone where four tiles meet
		vec2 t = floor(p);
		vec2 tf = fract(p);
		vec2 te = min(tf, 1.0 - tf);
		float td = min(te.x, te.y);
		float tj = 1.0 - smoothstep(0.004, 0.004 + aa * 1.5, td);
		float chk = mod(t.x + t.y, 2.0);
		c = mix(col_a, col_b, chk);
		float vein = noise(p * vec2(0.8, 2.3) + noise(p * 0.6) * 2.0 + hash(t) * 9.0);
		c *= 1.0 - 0.06 * smoothstep(0.55, 0.75, vein) + 0.03 * noise(p * 0.3);
		vec2 kc = abs(tf - round(tf));
		float key = 1.0 - smoothstep(0.075, 0.075 + aa * 1.5, max(kc.x, kc.y));
		c = mix(c * (1.0 - tj * 0.3), inset_col, key);
		rough = mix(0.2, 0.32, key) + 0.04 * noise(p * 0.5);
		h = smoothstep(0.0, 0.02, td) * 0.003;
	} else if (pattern == 3) {
		// basket-weave oak parquet: 0.6 m squares of three 0.2 m slats, alternate squares
		// turned 90 deg, honey tones per slat, a fine dark joint that fades with distance (no
		// shimmer), satin lacquer
		vec2 sq = floor(p / 0.6);
		vec2 sf = fract(p / 0.6);
		float turn = mod(sq.x + sq.y, 2.0);
		vec2 l = turn > 0.5 ? sf.yx : sf;             // slats run along l.x
		float slat = floor(l.y * 3.0);
		float sy = fract(l.y * 3.0);
		vec2 se = vec2(min(l.x, 1.0 - l.x) * 0.6, min(sy, 1.0 - sy) * 0.2);
		float bd = min(se.x, se.y);
		float fade = 1.0 - smoothstep(0.004, 0.02, aa);
		float jn = (1.0 - smoothstep(0.003, 0.003 + aa * 1.5, bd)) * fade;
		float id = hash(sq * 3.0 + vec2(slat, turn * 7.0));
		c = mix(col_a, col_b, id) * (0.96 + 0.06 * noise((turn > 0.5 ? p.yx : p) * vec2(0.8, 7.0) + id * 5.0));
		c *= 1.0 - jn * 0.4;
		rough = 0.36 + 0.06 * id;
		h = smoothstep(0.0, 0.008, bd) * 0.002;
	} else if (pattern == 4) {
		// casino carpet: a ring every 0.8 m with a dot between, two close tones and a dull
		// thread (busy in spirit, quiet in value), matte
		vec2 g8 = fract(p / 0.8) - 0.5;
		vec2 g4 = fract(p / 0.8 + 0.5) - 0.5;
		float raa = fwidth(p.x / 0.8) * 1.2;
		float ring = 1.0 - smoothstep(0.03 - raa, 0.03 + raa, abs(length(g8) - 0.3));
		float dt = 1.0 - smoothstep(0.08 - raa, 0.08 + raa, length(g4));
		c = mix(col_a, col_b, dt) * (0.96 + 0.05 * noise(p * 6.0)) * (0.97 + 0.05 * noise(p * 0.4));
		c = mix(c, inset_col, ring * 0.24);
		rough = 0.95;
		h = 0.0;
	} else if (pattern == 2) {
		// plush carpet: a 1 m diamond lattice, two close tones and a thin faded gold thread
		// (low contrast: it reads as rich, not busy), soft pile mottling, matte
		vec2 dq = vec2(p.x + p.y, p.x - p.y) * 0.505;
		vec2 df = abs(fract(dq) - 0.5);
		float dd = max(df.x, df.y);
		float daa = fwidth(dq.x) * 1.2;
		float thread = smoothstep(0.482 - daa, 0.49 + daa, dd);
		float inner = 1.0 - smoothstep(0.16 - daa, 0.16 + daa, dd);
		c = mix(col_a, col_b, inner) * (0.96 + 0.05 * noise(p * 6.0)) * (0.97 + 0.05 * noise(p * 0.4));
		c = mix(c, inset_col, thread * 0.35);
		rough = 0.95;
		h = 0.0;
	}
	float occ = texture(occ_map, p / (2.0 * occ_size)).r;
	float lw = fwidth(occ) * 0.75;
	float line = (1.0 - smoothstep(0.022 - lw, 0.022 + lw, abs(occ - 0.3))) * line_k;
	// worn a little where feet go (very low frequency, never speckle)
	line *= 0.75 + 0.25 * smoothstep(0.25, 0.6, noise(p * 1.3 + 9.0));
	c = mix(c, line_col, line * 0.92);
	rough = mix(rough, 0.42, line);
	c *= 1.0 - occ_k * smoothstep(0.0, 0.6, occ);
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
	NORMAL = bump(NORMAL, VERTEX, h);
}
"""

## Rounded-cube mesh (a superellipsoid): the guards' and kit pieces' "squircle" shape.
## `p` 2 = sphere, 4 = soft cube, 8 = nearly a box. Cached.
static var _meshes := {}


static func squircle(r: float, p := 4.0, seg := 24) -> ArrayMesh:
	var key := [snappedf(r, 0.001), p, seg]
	if _meshes.has(key):
		return _meshes[key]
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = seg
	sm.rings = seg / 2
	var arr := sm.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n := PackedVector3Array()
	n.resize(v.size())
	for i in v.size():
		var d := v[i].normalized() if v[i].length() > 0.0001 else Vector3.UP
		var s := pow(pow(absf(d.x), p) + pow(absf(d.y), p) + pow(absf(d.z), p), 1.0 / p)
		var q := d / s
		v[i] = q * r
		var g := Vector3(signf(q.x) * pow(absf(q.x), p - 1.0), signf(q.y) * pow(absf(q.y), p - 1.0),
			signf(q.z) * pow(absf(q.z), p - 1.0))
		n[i] = g.normalized() if g.length() > 0.00001 else d
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TANGENT] = null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_meshes[key] = m
	return m


## A box with rounded long edges (a bar along X), as a capsule squashed in Y / Z: kick rails.
static func rail_mesh(length: float, h: float, depth: float) -> Mesh:
	var key := ["rail", snappedf(length, 0.001), snappedf(h, 0.001), snappedf(depth, 0.001)]
	if _meshes.has(key):
		return _meshes[key]
	var c := CapsuleMesh.new()
	c.radius = 0.5
	c.height = length / h      # in units of h (scaled back below)
	c.radial_segments = 12
	c.rings = 2
	var arr := c.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in v.size():
		# capsule along Y -> bar along X, h tall, depth deep
		# (turned, not mirrored: swapping the two alone drew it inside out)
		v[i] = Vector3(v[i].y * h, -v[i].x * h, v[i].z * depth)
		nn[i] = Vector3(nn[i].y / h, -nn[i].x / h, nn[i].z / depth).normalized()
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TANGENT] = null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_meshes[key] = m
	return m


# ---------------------------------------------------------------- the kit

## Heist3D by path, not class name: the 3D kit, the props and the figures then compile apart
## from the 3D view in the browser's start-up (scripts/web_loader.gd). `h` below is the Heist3D.
static func _h() -> Script:
	return load("res://scripts/heist3d.gd")

## Hazard-striped corner bumper (vertical): yellow / black bands, glossy rubber.
## The diorama plinth and the soft pool on the table round it, under the whole map (shown in
## the briefing overview and on the title only: Heist3D.set_overhead).
static func build_plinth(h, t: Dictionary) -> Node3D:
	var lv: Level = h.level
	var toy: Dictionary = t["toy"]
	var root := Node3D.new()
	var half := Vector2(lv.w + 1.2, lv.h + 1.2)
	var holes := Image.create(lv.w, lv.h, false, Image.FORMAT_L8)
	for y in lv.h:
		for x in lv.w:
			if lv.grid[y][x] == Level.CHASM:
				holes.set_pixel(x, y, Color.WHITE)
	var pm: ShaderMaterial = h._shader_mat(PLINTH_SHADER)
	pm.set_shader_parameter("col", toy.get("plinth", Color(0.075, 0.08, 0.095)))
	pm.set_shader_parameter("edge", toy.get("plinth_edge", Color(0.78, 0.64, 0.42)))
	pm.set_shader_parameter("half_size", half)
	pm.set_shader_parameter("holes", ImageTexture.create_from_image(holes))
	pm.set_shader_parameter("cells", Vector2(lv.w, lv.h))
	var slab := MeshInstance3D.new()
	slab.mesh = h._box(Vector3(half.x * 2.0, 0.6, half.y * 2.0))
	slab.material_override = pm
	slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	slab.position = h.center3() + Vector3(0, -0.42, 0)       # top 0.12 m under the floor tiles
	root.add_child(slab)
	var table := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(half.x, half.y) * 6.0
	table.mesh = pl
	var tm: ShaderMaterial = h._shader_mat(TABLE_SHADER)
	tm.set_shader_parameter("col", (t.get("fog", Color(0.05, 0.06, 0.08)) as Color).lightened(0.06))
	tm.set_shader_parameter("half_size", Vector2(half.x, half.y) * 3.0)
	table.material_override = tm
	table.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	table.position = h.center3() + Vector3(0, -0.75, 0)
	root.add_child(table)
	h.add_child(root)
	return root


## Wall caps (build_kit): matte top, a light cut line on the sides that face a room
## (INSTANCE_CUSTOM: -x, +x, -z, +z open), the slab's own sides a shade darker.
const CAP_SHADER := """
shader_type spatial;
uniform vec3 col : source_color;
uniform vec3 cut : source_color;
varying vec3 lp;
varying vec4 open;
varying float top;
void vertex() { lp = VERTEX; open = INSTANCE_CUSTOM; top = step(0.5, NORMAL.y); }
void fragment() {
	vec2 u = lp.xz + 1.0;      // 0..2 across the cell
	float d = 9.0;
	d = min(d, mix(9.0, u.x, open.x));
	d = min(d, mix(9.0, 2.0 - u.x, open.y));
	d = min(d, mix(9.0, u.y, open.z));
	d = min(d, mix(9.0, 2.0 - u.y, open.w));
	float line = (1.0 - smoothstep(0.045, 0.075, d)) * top;
	ALBEDO = mix(col * mix(0.7, 1.0, top), cut, line);
	ROUGHNESS = mix(0.85, 0.4, line);
	EMISSION = cut * line * 0.18;      // the cut line holds up in the dark shade from far away
}
"""

## The diorama plinth under the map (Heist3D overview and title only): a lacquered slab, its
## top edge a fine champagne line, and a soft pool on the dark table round it.
const PLINTH_SHADER := """
shader_type spatial;
render_mode unshaded;      // baked shading: no moon-shadow breakup along the edge, and cheap
uniform vec3 col : source_color;
uniform vec3 edge : source_color;
uniform vec2 half_size = vec2(10.0, 10.0);
uniform sampler2D holes : filter_nearest;    // 1 = a chasm cell: the pit shows through the top
uniform vec2 cells = vec2(1.0, 1.0);
varying vec3 lp;
varying vec3 wp;
varying vec3 nrm;
void vertex() { lp = VERTEX; nrm = NORMAL; wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float side = 1.0 - step(0.5, nrm.y);
	vec2 cuv = wp.xz / (cells * 2.0);
	if (side < 0.5 && cuv.x > 0.0 && cuv.y > 0.0 && cuv.x < 1.0 && cuv.y < 1.0 && texture(holes, cuv).r > 0.5) {
		discard;
	}
	float lip = side * (1.0 - smoothstep(0.08, 0.12, abs(lp.y - 0.15)));     // a brass band under the top (wide enough not to break up without MSAA)
	vec2 q = abs(lp.xz) / half_size;
	float glow = 1.0 - smoothstep(0.3, 1.05, max(q.x, q.y));
	// top: lacquer catching the room light near the map; sides: darker, lit from the front
	float face = mix(1.0 + 0.5 * glow, 0.55 + 0.25 * max(nrm.z, 0.0), side);
	float sheen = side * smoothstep(-0.3, 0.3, lp.y) * 0.25;
	ALBEDO = mix(col * face + col * sheen, edge, lip);
}
"""
const TABLE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec3 col : source_color;
uniform vec2 half_size = vec2(10.0, 10.0);
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	vec2 q = lp.xz / half_size;
	float r = length(q);
	ALBEDO = col;
	ALPHA = (1.0 - smoothstep(0.25, 1.0, r)) * 0.85;
}
"""

const BUMPER := """
shader_type spatial;
uniform vec3 col_a : source_color;
uniform vec3 col_b : source_color;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float s = (wpos.y + (wpos.x + wpos.z) * 0.0) / 0.22;
	float w = fwidth(s);
	float k = smoothstep(0.5 - w, 0.5 + w, fract(s)) * (1.0 - smoothstep(1.0 - w, 1.0, fract(s)));
	k *= step(0.15, wpos.y) * step(wpos.y, 1.25);
	ALBEDO = mix(col_a, col_b, k);
	ROUGHNESS = 0.38;
	SPECULAR = 0.55;
}
"""


## Bumpers on every convex wall corner, a rounded kick rail along every exposed wall face
## and a bevelled cap on every wall top. Three MultiMeshes (one draw each), no shadows from
## the rails. Visual geometry only: it sits within 0.09 m of the wall faces, inside the gap
## the crew's round bodies always keep (heist3d.gd BODY_R), and never on a walkable cell.
static func build_kit(h, wall_cells: Array, t: Dictionary) -> void:
	var lv: Level = h.level
	var toy: Dictionary = t["toy"]
	var solid := func(c: Vector2i) -> bool: return lv.tile_at(c) == Level.WALL
	var rails: Array = []      # Transform3D
	var posts: Array = []
	var caps: Array = []
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var walls := {}
	for c in wall_cells:
		walls[c] = true
	var cap_open: Array = []    # per cap: which sides face open floor (the cut line)
	for c: Vector2i in wall_cells:
		var ctr: Vector3 = _h().c3(c)
		caps.append(Transform3D(Basis(), ctr + Vector3(0, _h().WALL_H + 0.025, 0)))
		cap_open.append(Color(0.0 if solid.call(c + Vector2i(-1, 0)) else 1.0, 0.0 if solid.call(c + Vector2i(1, 0)) else 1.0,
			0.0 if solid.call(c + Vector2i(0, -1)) else 1.0, 0.0 if solid.call(c + Vector2i(0, 1)) else 1.0))
		for d: Vector2i in dirs:
			var n: Vector2i = c + d
			if solid.call(n):
				continue
			var face := ctr + Vector3(d.x, 0, d.y) * 1.0
			var b := Basis(Vector3.UP, 0.0 if d.y != 0 else PI / 2)
			rails.append(Transform3D(b, face + Vector3(0, 0.9, 0) + Vector3(d.x, 0, d.y) * 0.035))
		# convex corners: the two faces meeting there are both open
		for q in [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var a := Vector2i(q.x, 0)
			var bb := Vector2i(0, q.y)
			if not solid.call(c + a) and not solid.call(c + bb):
				posts.append(Transform3D(Basis(), ctr + Vector3(q.x, 0, q.y) * 1.0 + Vector3(0, _h().WALL_H * 0.5, 0)))
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = toy["bumper"]
	var rail_mesh_k := rail_mesh(2.06, 0.075, 0.06)
	if toy.get("rail", "safety") == "neon":
		# one neon accent: a slim glowing tube along every wall (blooms; no light of its own)
		rail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rail_mat.albedo_color = (toy["bumper"] as Color) * 1.6
		rail_mesh_k = rail_mesh(2.0, 0.035, 0.03)
	elif toy.get("rail", "safety") == "brass":
		# polished brass chair rail: metal, a broad soft highlight
		rail_mat.metallic = 0.9
		rail_mat.roughness = 0.28
	else:
		# safety paint: a faint self-light keeps it yellow (not olive) in the cool moonlit shade
		rail_mat.roughness = 0.3
		rail_mat.emission_enabled = true
		rail_mat.emission = (toy["bumper"] as Color) * 0.16
	_mm(h, rail_mesh_k, rail_mat, rails, false)
	if toy.get("post", "bumper") == "pilaster":
		# a rounded wood pilaster on every convex corner with a brass foot
		_mm(h, squircle(1.0, 6.0, 16), Cute.pbr(toy["bumper_dark"], 0.42), posts, false, Vector3(0.15, _h().WALL_H * 0.5, 0.15))
		var feet: Array = []
		for x: Transform3D in posts:
			feet.append(Transform3D(Basis(), Vector3(x.origin.x, 0.1, x.origin.z)))
		_mm(h, squircle(1.0, 6.0, 16), Cute.pbr(toy.get("foot", toy["bumper"]), 0.3, 0.9), feet, false, Vector3(0.18, 0.1, 0.18))
	else:
		var post_mat: ShaderMaterial = h._shader_mat(BUMPER)
		post_mat.set_shader_parameter("col_a", toy["bumper"])
		post_mat.set_shader_parameter("col_b", toy["bumper_dark"])
		var post := CylinderMesh.new()
		post.top_radius = 0.1
		post.bottom_radius = 0.1
		post.height = _h().WALL_H
		post.radial_segments = 16
		post.rings = 1
		_mm(h, post, post_mat, posts, true)
	# wall caps: one seamless slab per wall cell (an architect's model cut through the walls),
	# a matte dark top with a crisp light cut line along every edge that faces a room, so the
	# overview and the title read room outlines rather than a quilt of separate cushions
	var cap_mat: ShaderMaterial = h._shader_mat(CAP_SHADER)
	cap_mat.set_shader_parameter("col", toy["cap"])
	cap_mat.set_shader_parameter("cut", toy.get("cut", (toy["cap"] as Color).lightened(0.45)))
	_mm(h, h._box(Vector3(2.0, 0.05, 2.0)), cap_mat, caps, false, Vector3.ONE, cap_open)


static func _mm(h: Node3D, mesh: Mesh, mat: Material, xfs: Array, shadows: bool, scl := Vector3.ONE, custom: Array = []) -> void:
	if xfs.is_empty():
		return
	# the browser build: chunked like Heist3D._multimesh, so each piece's light list stays local
	if OS.has_feature("web") and xfs.size() > 24:
		var parts := {}
		var cparts := {}     # the per-instance custom data, split the same way
		var size: float = _h().WEB_CHUNK * 2.0     # cells are 2 m
		for i in xfs.size():
			var x: Transform3D = xfs[i]
			var k := Vector2i(floori(x.origin.x / size), floori(x.origin.z / size))
			if not parts.has(k):
				parts[k] = []
				cparts[k] = []
			parts[k].append(x)
			if not custom.is_empty():
				cparts[k].append(custom[i])
		for k in parts:
			_mm_one(h, mesh, mat, parts[k], shadows, scl, cparts[k])
		return
	_mm_one(h, mesh, mat, xfs, shadows, scl, custom)


static func _mm_one(h: Node3D, mesh: Mesh, mat: Material, xfs: Array, shadows: bool, scl: Vector3, custom: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = not custom.is_empty()
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		var x: Transform3D = xfs[i]
		mm.set_instance_transform(i, Transform3D(x.basis.scaled(scl), x.origin))
		if not custom.is_empty():
			mm.set_instance_custom_data(i, custom[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("web_decor", true)     # web lite: drawn only near the camera (Heist3D.WEB_DECOR_RANGE)
	h.add_child(mi)


## The ceiling lamp fixture: the glowing diffuser of a chunky high-bay lamp (docks) instead
## of a flat panel; lamp_shades() adds the dark enamel shade over it.
static func lamp_mesh(kind: String) -> Mesh:
	if kind == "highbay":
		var c := CylinderMesh.new()
		c.top_radius = 0.33
		c.bottom_radius = 0.33
		c.height = 0.04
		c.radial_segments = 20
		c.rings = 1
		return c
	if kind == "track":
		var t := CylinderMesh.new()      # a gallery spot's glowing lens (the can is in build_ceiling)
		t.top_radius = 0.07
		t.bottom_radius = 0.07
		t.height = 0.02
		t.radial_segments = 16
		t.rings = 1
		return t
	if kind == "drum":
		var d := CylinderMesh.new()       # a glowing fabric drum shade
		d.top_radius = 0.26
		d.bottom_radius = 0.26
		d.height = 0.16
		d.radial_segments = 24
		d.rings = 1
		return d
	if kind == "globe":
		var sp := SphereMesh.new()
		sp.radius = 0.2
		sp.height = 0.36
		sp.radial_segments = 20
		sp.rings = 10
		return sp
	return null


## Dark enamel shades over the lamps and exposed steel beams across the ceiling every 4 m:
## the top of a first-person frame gets a rhythm instead of an empty dark plane. Two
## MultiMeshes, no shadows; the beams run wall to wall (hidden inside the wall blocks).
static func build_ceiling(h, lamp_cells: Array, t: Dictionary, parent: Node3D) -> void:
	var lv: Level = h.level
	var toy: Dictionary = t["toy"]
	var xs: Array = []
	if toy.get("lamp", "") in ["globe", "drum"]:
		# brass pendant: a ceiling rose and a short rod over each glowing globe
		var rose := CylinderMesh.new()
		rose.top_radius = 0.09
		rose.bottom_radius = 0.13
		rose.height = 0.05
		rose.radial_segments = 16
		rose.rings = 1
		var rod := CylinderMesh.new()
		rod.top_radius = 0.018
		rod.bottom_radius = 0.018
		rod.height = 0.3
		rod.radial_segments = 8
		rod.rings = 1
		var rods: Array = []
		for c in lamp_cells:
			xs.append(Transform3D(Basis(), _h().c3(c, _h().WALL_H - 0.03)))
			rods.append(Transform3D(Basis(), _h().c3(c, _h().WALL_H - 0.2)))
		var brass := Cute.pbr(toy.get("foot", toy["bumper"]), 0.3, 0.9)
		_mm(parent, rose, brass, xs, false)
		_mm(parent, rod, brass, rods, false)
	elif toy.get("lamp", "") == "track":
		# gallery track: a slim bar across the bay with a black spot can on it
		var can := CylinderMesh.new()
		can.top_radius = 0.06
		can.bottom_radius = 0.085
		can.height = 0.2
		can.radial_segments = 16
		can.rings = 1
		var bars: Array = []
		for c in lamp_cells:
			xs.append(Transform3D(Basis(), _h().c3(c, _h().WALL_H - 0.22)))
			bars.append(Transform3D(Basis(), _h().c3(c, _h().WALL_H - 0.1)))
		_mm(parent, can, Cute.pbr(Color(0.08, 0.08, 0.09), 0.35, 0.3), xs, false)
		_mm(parent, Cute.box(Vector3(1.6, 0.04, 0.05)), Cute.pbr(Color(0.08, 0.08, 0.09), 0.4, 0.3), bars, false)
	else:
		var shade := CylinderMesh.new()
		shade.top_radius = 0.1
		shade.bottom_radius = 0.4
		shade.height = 0.2
		shade.radial_segments = 20
		shade.rings = 1
		for c in lamp_cells:
			xs.append(Transform3D(Basis(), _h().c3(c, _h().WALL_H - 0.2)))
		_mm(parent, shade, Cute.pbr(Color(0.14, 0.17, 0.2), 0.35, 0.6), xs, false)
	var beams: Array = []
	var top: float = _h().WALL_H - 0.1
	var bh := 0.22 if not toy.get("coffer", false) else 0.16
	for z in range(4, lv.h * 2, 4):
		beams.append(Transform3D(Basis().scaled(Vector3(lv.w * 2.0, 1, 1)), Vector3(lv.w, top + 0.1 - bh * 0.5, z)))
	if toy.get("coffer", false):
		# coffered ceiling: beams both ways make 4 m bays
		for x in range(4, lv.w * 2, 4):
			beams.append(Transform3D(Basis(Vector3.UP, PI / 2) * Basis.from_scale(Vector3(lv.h * 2.0, 1, 1)), Vector3(x, top + 0.1 - bh * 0.5, lv.h)))
	var beam_col: Color = toy.get("beam", (t["top"] as Color).darkened(0.2))
	if toy.has("sky"):
		# moonlit skylights: every other coffer bay glows a soft cool blue (unshaded, no light:
		# the moonlight itself is the directional light)
		var lights: Array = []
		for z in range(2, lv.h * 2, 8):
			for x in range(2, lv.w * 2, 8):
				var cell := Vector2i(int(x / 2), int(z / 2))
				if lv.tile_at(cell) != Level.WALL:
					lights.append(Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, _h().WALL_H - 0.005, z)))
		var sky := StandardMaterial3D.new()
		sky.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sky.albedo_color = toy["sky"]
		sky.disable_fog = true
		var q := QuadMesh.new()
		q.size = Vector2(3.6, 3.6)
		_mm(parent, q, sky, lights, false)
	_mm(parent, Cute.box(Vector3(1.0, bh, 0.16)), Cute.pbr(beam_col, 0.5, 0.0 if toy.get("coffer", false) else 0.5), beams, false)


# ---------------------------------------------------------------- lighting recipe

static func apply_env(env: Environment, sun: DirectionalLight3D, t: Dictionary) -> void:
	var moon: Array = t.get("moon", [])
	if not moon.is_empty():
		sun.light_color = moon[0]
		sun.light_energy = moon[1]
		sun.rotation_degrees = Vector3(moon[2], 35.0, 0.0)
	env.fog_light_color = t.get("fog", env.fog_light_color)
	env.volumetric_fog_albedo = t.get("haze", env.volumetric_fog_albedo)
	env.glow_hdr_threshold = 1.35     # loot and signage bloom a touch more; lit bodies still don't
	env.glow_intensity = 0.6


# ---------------------------------------------------------------- loot glow

## Additive soft halo + a slow twinkle: loot is the brightest warm thing in a room.
## Unshaded, no depth write, no fog: identical under Forward+ and Compatibility.
const HALO := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 col : source_color = vec3(1.0, 0.78, 0.3);
uniform float energy = 1.0;
void vertex() {
	// billboard
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float pulse = 0.8 + 0.2 * sin(TIME * 2.2);
	float halo = exp(-r * r * 5.0) * 0.55 * pulse;
	// a four-point twinkle that turns slowly
	float a = TIME * 0.4;
	vec2 s = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * q;
	float star = (exp(-abs(s.x) * 40.0) + exp(-abs(s.y) * 40.0)) * exp(-r * 3.2) * (0.5 + 0.5 * sin(TIME * 3.1));
	ALBEDO = col * (halo + star * 0.6) * energy * (1.0 - smoothstep(0.85, 1.0, r));
}
"""
static var _halo_mat: ShaderMaterial


## The colour-blind palette changed (Palette.apply): the shared loot halo follows.
static func recolour() -> void:
	if _halo_mat != null:
		_halo_mat.set_shader_parameter("col", Art.LOOT)


static func loot_glow(parent: Node3D, size := 1.1, y := 0.0) -> MeshInstance3D:
	if _halo_mat == null:
		var sh := Shader.new()
		sh.code = HALO
		_halo_mat = ShaderMaterial.new()
		_halo_mat.shader = sh
		_halo_mat.set_shader_parameter("col", Art.LOOT)
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = _halo_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0, y, 0)
	mi.name = "halo"
	parent.add_child(mi)
	return mi
