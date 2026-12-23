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
			"cap": Color(0.26, 0.3, 0.35),
			"lamp": "highbay",
		},
		"amb_k": 0.8, "moon": [Color(0.5, 0.68, 1.0), 0.42, -32.0], "fog": Color(0.05, 0.085, 0.12),
		"haze": Color(0.74, 0.84, 1.0), "grade": "docks_toy",
	},
}


## Direction B for the user to choose between (art=new artvar=warm): the same kit, a warm
## "sodium night" palette: oxide-red steel over cream blocks, warm concrete, a dusky violet
## fill instead of moonlight. Only the keys that differ from the district's direction A.
const VARIANTS := {
	"docks": {
		"floor": [Color(0.54, 0.49, 0.42), Color(0.5, 0.455, 0.395)],
		"carpet": [Color(0.47, 0.44, 0.4), Color(0.44, 0.415, 0.38)],
		"wain": Color(0.6, 0.55, 0.46), "paper": [Color(0.4, 0.14, 0.09), Color(0.34, 0.12, 0.08)],
		"top": Color(0.36, 0.3, 0.27), "ceiling": Color(0.32, 0.27, 0.26),
		"light": Color(1.0, 0.66, 0.36), "ambient": Color(0.52, 0.45, 0.58), "amb_k": 0.85,
		"moon": [Color(0.62, 0.66, 1.0), 0.25, -32.0], "fog": Color(0.09, 0.07, 0.08),
		"haze": Color(0.95, 0.86, 0.8), "grade": "docks_warm",
	},
}


static func theme(id: String) -> Dictionary:
	var t: Dictionary = THEMES.get(id, {}).duplicate(true)
	if Art.variant() == "warm" and VARIANTS.has(id):
		t.merge(VARIANTS[id], true)
	return t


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
	if (y < dado_h) {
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
	float sk = 1.0 - smoothstep(0.135, 0.14 + aa, y);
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
		v[i] = Vector3(v[i].y * h, v[i].x * h, v[i].z * depth)
		nn[i] = Vector3(nn[i].y / h, nn[i].x / h, nn[i].z / depth).normalized()
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TANGENT] = null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_meshes[key] = m
	return m


# ---------------------------------------------------------------- the kit

## Hazard-striped corner bumper (vertical): yellow / black bands, glossy rubber.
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
static func build_kit(h: Heist3D, wall_cells: Array, t: Dictionary) -> void:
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
	for c: Vector2i in wall_cells:
		var ctr := Heist3D.c3(c)
		caps.append(Transform3D(Basis(), ctr + Vector3(0, Heist3D.WALL_H + 0.0, 0)))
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
				posts.append(Transform3D(Basis(), ctr + Vector3(q.x, 0, q.y) * 1.0 + Vector3(0, Heist3D.WALL_H * 0.5, 0)))
	# safety paint: a faint self-light keeps it yellow (not olive) in the cool moonlit shade
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = toy["bumper"]
	rail_mat.roughness = 0.3
	rail_mat.emission_enabled = true
	rail_mat.emission = (toy["bumper"] as Color) * 0.16
	_mm(h, rail_mesh(2.06, 0.075, 0.06), rail_mat, rails, false)
	var post_mat := h._shader_mat(BUMPER)
	post_mat.set_shader_parameter("col_a", toy["bumper"])
	post_mat.set_shader_parameter("col_b", toy["bumper_dark"])
	var post := CylinderMesh.new()
	post.top_radius = 0.1
	post.bottom_radius = 0.1
	post.height = Heist3D.WALL_H
	post.radial_segments = 16
	post.rings = 1
	_mm(h, post, post_mat, posts, true)
	# wall caps: a slab a hair proud of the wall with a soft rounded edge (the overview reads
	# chunky, bevelled walls instead of knife-edged boxes)
	_mm(h, squircle(1.0, 8.0, 16), Cute.pbr(toy["cap"], 0.55), caps, false, Vector3(1.04, 0.05, 1.04))


static func _mm(h: Node3D, mesh: Mesh, mat: Material, xfs: Array, shadows: bool, scl := Vector3.ONE) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		var x: Transform3D = xfs[i]
		mm.set_instance_transform(i, Transform3D(x.basis.scaled(scl), x.origin))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	return null


## Dark enamel shades over the lamps and exposed steel beams across the ceiling every 4 m:
## the top of a first-person frame gets a rhythm instead of an empty dark plane. Two
## MultiMeshes, no shadows; the beams run wall to wall (hidden inside the wall blocks).
static func build_ceiling(h: Heist3D, lamp_cells: Array, t: Dictionary, parent: Node3D) -> void:
	var lv: Level = h.level
	var shade := CylinderMesh.new()
	shade.top_radius = 0.1
	shade.bottom_radius = 0.4
	shade.height = 0.2
	shade.radial_segments = 20
	shade.rings = 1
	var xs: Array = []
	for c in lamp_cells:
		xs.append(Transform3D(Basis(), Heist3D.c3(c, Heist3D.WALL_H - 0.2)))
	_mm(parent, shade, Cute.pbr(Color(0.14, 0.17, 0.2), 0.35, 0.6), xs, false)
	var beams: Array = []
	var top := Heist3D.WALL_H - 0.1
	for z in range(4, lv.h * 2, 4):
		beams.append(Transform3D(Basis().scaled(Vector3(lv.w * 2.0, 1, 1)), Vector3(lv.w, top, z)))
	_mm(parent, Cute.box(Vector3(1.0, 0.22, 0.16)), Cute.pbr((t["top"] as Color).darkened(0.2), 0.5, 0.5), beams, false)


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
