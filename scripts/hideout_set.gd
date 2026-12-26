class_name HideoutSet
extends Node3D
## The Print Shop: the crew's walkable hideout, built in code (render only, never the sim).
## A converted print shop loft: scanned brick / plaster / plank surfaces (Poly Haven), an
## old printing press, a skylight over the planning table, tall steel windows onto the
## night city, a lounge corner with a record player, and one station per hideout tab
## (HideoutStations.LIST). Static dressing is merged into two PropMesh meshes (a handful of
## surfaces, so a few draw calls); what the crew owns (gadgets, looks, the Crew Fund,
## trophies, perks, contracts) is rebuilt by refresh() into one more.

const ST := preload("res://scripts/hideout_stations.gd")
const R := ST.ROOM
const SIGN_AT := Vector3(8.0, R.y - 0.42, 4.93)     # the "THE PRINT SHOP" neon (the overlay keeps its pills off it)
const SIGN_SIZE := Vector2(1.45, 0.22)              # (about: the quad's width follows the text)
const WARM := Color(1.0, 0.76, 0.48)
const WALNUT := Color(0.34, 0.21, 0.12)
const OAK := Color(0.6, 0.43, 0.27)
const IRON := Color(0.11, 0.14, 0.13)
const STEEL := Color(0.24, 0.25, 0.28)
const BRASS := Color(0.86, 0.66, 0.32)
const PAPER := Color(0.95, 0.93, 0.87)
const CORK := Color(0.66, 0.5, 0.33)
const OXIDE := Color(0.45, 0.17, 0.12)

var stations := {}          # id -> {"light", "base", "label", "sub", "lock", "ring", "ring_mat", "lit", "focus"}
var env_node: WorldEnvironment
var moon: DirectionalLight3D
var shadowed: Array = []    # lights that may cast shadows (by quality tier)
var _dyn: MeshInstance3D
var _dyn_nodes: Array = []  # gadget models, labels... rebuilt by refresh()
var _holo := {}             # the echo in the lab's tank (Cute.thief ghost)
var _record: Node3D         # the spinning record
var _t := 0.0
var _font: Font
var _font_b: Font
var hint_on := false
var hint_target := Vector3(6.2, 2.26, 0.12)   # the first-visit arrow points here (the contracts tag)
var _hint: Node3D
var _life := {}             # cosy details (desktop only): mug steam, fish
const TANK := Vector3(4.45, 0, 10.62)    # the fish tank stand, east of the sofa
const SHELF_Y := [1.22, 1.68]            # the trophy case's shelf tops (the cabinet top is 0.75)


## `paint`: the new look's colour for it (docs/ART_BIBLE.md "Materials": no photo albedo; the
## scan keeps only its relief, softened, under one painted colour).
static func scan_mat(id: String, tint: Color, per_m := 0.5, rough := -1.0, paint := Color(-1, 0, 0)) -> BaseMaterial3D:
	var t := Look.tex_set(id)
	var m := ORMMaterial3D.new()
	var toy := paint.r >= 0.0 and Art.new_look()
	m.albedo_color = paint if toy else tint
	if not t.is_empty() and t["alb"] != null:
		if not toy:
			m.albedo_texture = t["alb"]
		m.normal_enabled = true
		m.normal_texture = t["nrm"]
		m.normal_scale = 0.4 if toy else 0.8
		if float(t["ao"]) > 0.5:
			m.orm_texture = t["arm"]
			m.ao_enabled = true
			m.ao_light_affect = 0.25
	if rough >= 0.0:
		m.roughness = rough
	if toy:
		m.roughness = 0.62
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * per_m
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func build() -> void:
	_font = Gfx.heading()
	_font_b = Gfx.bold()
	_environment()
	_shell()
	_sky_and_windows()
	_lights()
	var m := PropMesh.new()
	var d := PropMesh.new()
	_dressing(m, d)
	_station_meshes(m, d)
	_commit(m, true, "Dressing")
	_commit(d, false, "Detail")
	_station_nodes()
	_hint = _make_hint()
	_cosy()
	if Ui.lite:
		_lite_lights()


## Built-in GPUs in the browser and phones (Ui.lite): the moon, the two table pendants and the
## four high fills only (a little stronger, a little wider); the wall washes, lamp glows, neon
## and station lights are hidden. ~20 lights lit every pixel of the room on an Intel UHD (22 fps).
func _lite_lights() -> void:
	for c in get_children():
		if c is OmniLight3D:
			if c.has_meta("fill"):
				c.light_energy *= 1.45
				c.omni_range = 9.5
			else:
				c.visible = false


func _commit(pm: PropMesh, shadows: bool, nm: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = pm.commit()
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _box(size: Vector3, pos: Vector3, mat: Material, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _label(text: String, pos: Vector3, yaw: float, size := 48, col := Color.WHITE, font: Font = null, px := 0.004) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font if font != null else _font
	l.font_size = size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.position = pos
	l.rotation.y = yaw
	l.double_sided = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(l)
	return l


# ---------------------------------------------------------------- environment + light

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.025, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.66, 0.56, 0.48) if not Art.new_look() else Color(0.58, 0.56, 0.6)
	env.ambient_light_energy = 1.05
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.18
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_strength = 1.0
	env.glow_bloom = 0.03
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 1.4
	env.glow_hdr_scale = 2.0
	env.set("glow_levels/3", 1.0)
	env.set("glow_levels/4", 0.4)
	env.set("glow_levels/5", 0.0)
	env.ssao_enabled = true
	env.ssao_intensity = 1.8
	env.ssao_radius = 0.8
	env.ssao_power = 1.5
	env.ssao_light_affect = 0.15
	env.ssil_radius = 2.5
	env.ssil_intensity = 0.8
	env.ssr_max_steps = 48
	env.ssr_fade_out = 2.0
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 2
	env.sdfgi_min_cell_size = 0.1
	env.sdfgi_energy = 0.7
	env.set_meta("look", true)
	env.volumetric_fog_enabled = not Gfx.is_compatibility()
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_albedo = Color(0.9, 0.86, 0.8)
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 22.0
	env.volumetric_fog_ambient_inject = 0.0
	env.adjustment_enabled = true
	env.adjustment_color_correction = Look.lut("docks", Look.CALM)
	env_node = WorldEnvironment.new()
	env_node.environment = env
	add_child(env_node)


func _lights() -> void:
	# moonlight through the skylight and the windows: cool, the only directional (shadows: High+)
	moon = DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-58, -28, 0)
	moon.light_color = Color(0.58, 0.68, 1.0)
	moon.light_energy = 0.55
	moon.light_volumetric_fog_energy = 2.2
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	moon.directional_shadow_max_distance = 22.0
	moon.shadow_blur = 1.5
	add_child(moon)
	shadowed.append(moon)
	# two pendants over the planning table: warm pools, the key shadows of the room
	for x in [7.2, 8.8]:
		var sp := SpotLight3D.new()
		sp.position = Vector3(x, 2.55, 4.8)
		sp.rotation_degrees = Vector3(-90, 0, 0)
		sp.light_color = WARM
		sp.light_energy = 3.2
		sp.spot_range = 5.5
		sp.spot_angle = 58.0
		sp.spot_angle_attenuation = 0.8
		sp.shadow_enabled = true
		sp.shadow_blur = 1.2
		sp.light_volumetric_fog_energy = 0.6
		add_child(sp)
		shadowed.append(sp)
	# a soft warm fill high in the room (no shadows) so corners are never black
	for p in [Vector3(4.0, 3.0, 3.0), Vector3(12.0, 3.0, 3.0), Vector3(4.0, 3.0, 8.5), Vector3(11.5, 3.0, 8.0)]:
		var o := OmniLight3D.new()
		o.position = p
		o.light_color = Color(1.0, 0.8, 0.6)
		o.light_energy = 1.5
		o.omni_range = 8.0
		o.omni_attenuation = 1.2
		o.light_volumetric_fog_energy = 0.0
		o.set_meta("fill", true)     # (kept in the lite set: _lite_lights)
		add_child(o)
	_omni(Vector3(1.2, 2.5, 4.6), Color(1.0, 0.78, 0.55), 1.0, 5.0)
	# wall washes high up: the upper walls, trusses and corners never fall to black
	for p in [Vector3(0.7, 3.1, 5.5), Vector3(8.0, 3.1, 0.7), Vector3(15.3, 3.1, 5.5), Vector3(8.0, 3.1, 10.3)]:
		_omni(p, Color(1.0, 0.8, 0.6), 1.6, 7.5)
	_omni(Vector3(13.5, 2.6, 6.8), Color(1.0, 0.78, 0.55), 0.9, 5.0)
	# lounge: floor lamp + the string lights' glow
	_omni(Vector3(0.75, 1.55, 10.55), WARM, 1.6, 4.5, true)
	_omni(Vector3(2.6, 2.4, 9.0), Color(1.0, 0.7, 0.45), 0.8, 4.0)
	# the neon on the steel beam
	_omni(Vector3(8.0, 2.9, 5.35), Color(1.0, 0.45, 0.55), 0.9, 4.0)
	# the fence's back room: a dim red bulb
	_omni(Vector3(14.0, 2.2, 10.2), Color(1.0, 0.3, 0.35), 1.2, 4.0)


func _omni(p: Vector3, c: Color, e: float, r: float, shadow := false) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.position = p
	o.light_color = c
	o.light_energy = e
	o.omni_range = r
	o.omni_attenuation = 1.4
	o.light_volumetric_fog_energy = 0.3
	o.shadow_enabled = shadow
	if shadow:
		shadowed.append(o)
	add_child(o)
	return o


## Shadows by Settings > Shadow quality (0 Off .. 4 Ultra; the High preset is 2):
## Off none, Low the moon, Medium / High the moon + both pendants, Ultra the floor lamp too.
func apply_quality(shadows: int) -> void:
	for i in shadowed.size():
		var need: int = 99 if i >= 4 else ([1, 2, 2, 4][i])
		(shadowed[i] as Light3D).shadow_enabled = shadows >= need
	if not Gfx.is_compatibility():
		var gs := GameSettings.inst()
		env_node.environment.volumetric_fog_density = 0.012 if gs.get_i("vol_fog") > 0 else 0.0


# ---------------------------------------------------------------- the room

func _shell() -> void:
	# new look: ink-blue painted brick, paper-white plaster, honey planks, a deep ink ceiling
	var planks := scan_mat("planks", Color(0.86, 0.7, 0.56), 0.42, -1.0, Color(0.42, 0.31, 0.23))
	var brick := scan_mat("block", Color(0.86, 0.56, 0.44), 0.55, -1.0, Color(0.16, 0.22, 0.36))
	var plaster := scan_mat("plaster", Color(0.62, 0.68, 0.62), 0.4, -1.0, Color(0.8, 0.79, 0.74))
	var ceil := scan_mat("wood", Color(0.55, 0.42, 0.32), 0.5, -1.0, Color(0.1, 0.12, 0.18))
	var concrete := scan_mat("concrete", Color(0.7, 0.66, 0.62), 0.35, -1.0, Color(0.34, 0.36, 0.4))
	var t := 0.25
	# floor: planks, a concrete strip by the press and the workshop (worn print floor)
	_box(Vector3(R.x + 0.5, 0.1, R.z + 0.5), Vector3(R.x / 2.0, -0.05, R.z / 2.0), planks)
	_box(Vector3(3.4, 0.012, 7.6), Vector3(1.7, 0.006, 3.8), concrete, false)
	# walls (inner faces on x = 0 / 16, z = 0 / 11); openings: north window, east window, street door
	var H := R.y
	# north (brick): window x 11.3 .. 13.1, y 0.9 .. 3.0
	_box(Vector3(11.3 + t, H, t), Vector3((11.3 - t) / 2.0, H / 2.0, -t / 2.0), brick)
	_box(Vector3(R.x - 13.1 + t, H, t), Vector3((13.1 + R.x + t) / 2.0, H / 2.0, -t / 2.0), brick)
	_box(Vector3(1.8, 0.9, t), Vector3(12.2, 0.45, -t / 2.0), brick)
	_box(Vector3(1.8, H - 3.0, t), Vector3(12.2, (H + 3.0) / 2.0, -t / 2.0), brick)
	# west (brick)
	_box(Vector3(t, H, R.z + 2 * t), Vector3(-t / 2.0, H / 2.0, R.z / 2.0), brick)
	# east (plaster): window z 6.9 .. 8.4, y 0.9 .. 3.0
	_box(Vector3(t, H, 6.9 + t), Vector3(R.x + t / 2.0, H / 2.0, (6.9 - t) / 2.0), plaster)
	_box(Vector3(t, H, R.z - 8.4 + t), Vector3(R.x + t / 2.0, H / 2.0, (8.4 + R.z + t) / 2.0), plaster)
	_box(Vector3(t, 0.9, 1.5), Vector3(R.x + t / 2.0, 0.45, 7.65), plaster)
	_box(Vector3(t, H - 3.0, 1.5), Vector3(R.x + t / 2.0, (H + 3.0) / 2.0, 7.65), plaster)
	# south (plaster): door x 7.3 .. 8.7, y 0 .. 2.35
	_box(Vector3(7.3 + t, H, t), Vector3((7.3 - t) / 2.0, H / 2.0, R.z + t / 2.0), plaster)
	_box(Vector3(R.x - 8.7 + t, H, t), Vector3((8.7 + R.x + t) / 2.0, H / 2.0, R.z + t / 2.0), plaster)
	_box(Vector3(1.4, H - 2.35, t), Vector3(8.0, (H + 2.35) / 2.0, R.z + t / 2.0), plaster)
	# ceiling (timber boards) around the skylight x 6.4 .. 9.6, z 3.7 .. 5.9
	var cy := H + 0.06
	_box(Vector3(R.x, 0.12, 3.7), Vector3(R.x / 2.0, cy, 1.85), ceil)
	_box(Vector3(R.x, 0.12, R.z - 5.9), Vector3(R.x / 2.0, cy, (5.9 + R.z) / 2.0), ceil)
	_box(Vector3(6.4, 0.12, 2.2), Vector3(3.2, cy, 4.8), ceil)
	_box(Vector3(R.x - 9.6, 0.12, 2.2), Vector3((9.6 + R.x) / 2.0, cy, 4.8), ceil)


func _sky_and_windows() -> void:
	var sky := ShaderMaterial.new()
	sky.shader = Shader.new()
	sky.shader.code = SKY_SHADER
	# above the skylight
	var q := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(5.0, 4.0)
	q.mesh = pm
	q.material_override = sky
	q.position = Vector3(8.0, R.y + 1.2, 4.8)
	q.rotation_degrees = Vector3(180, 0, 0)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(q)
	# behind the windows: the night city
	var city := ShaderMaterial.new()
	city.shader = Shader.new()
	city.shader.code = CITY_SHADER
	for w in [[Vector3(12.2, 1.95, -1.2), 0.0, 0.3], [Vector3(R.x + 1.2, 1.95, 7.65), -PI / 2.0, 0.7]]:
		var c := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(5.0, 3.6)
		c.mesh = qm
		var mat: ShaderMaterial = city.duplicate()
		mat.set_shader_parameter("seed", w[2])
		c.material_override = mat
		c.position = w[0]
		c.rotation.y = w[1]
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(c)


const SKY_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
float h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
void fragment() {
	vec2 uv = UV;
	vec3 top = vec3(0.03, 0.05, 0.13);
	vec3 low = vec3(0.12, 0.1, 0.22);
	vec3 c = mix(low, top, smoothstep(0.0, 1.0, uv.y));
	vec2 g = floor(uv * vec2(90.0, 70.0));
	float s = step(0.985, h(g)) * (0.5 + 0.5 * sin(TIME * 1.3 + h(g + 7.0) * 30.0));
	c += vec3(0.9, 0.92, 1.0) * s * 1.4;
	ALBEDO = c;
	EMISSION = c * 1.3;
}
"""

const CITY_SHADER := """
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform float seed = 0.0;
float h(vec2 p) { return fract(sin(dot(p + seed * 13.1, vec2(41.3, 289.1))) * 43758.5); }
void fragment() {
	vec2 uv = UV;
	vec3 sky = mix(vec3(0.16, 0.1, 0.2), vec3(0.03, 0.04, 0.1), smoothstep(0.1, 0.9, 1.0 - uv.y));
	vec3 c = sky;
	// two rows of building silhouettes with lit windows
	for (int layer = 0; layer < 2; layer++) {
		float fl = float(layer);
		float bw = 0.09 + fl * 0.05;
		float bx = floor(uv.x / bw);
		float top = 0.25 + h(vec2(bx, fl)) * 0.35 + fl * 0.12;
		if (1.0 - uv.y < top) {
			vec3 b = mix(vec3(0.035, 0.035, 0.06), vec3(0.02, 0.02, 0.035), fl);
			vec2 cell = floor(vec2(uv.x / (bw / 5.0), uv.y / 0.035));
			float lit = step(0.72, h(cell + fl * 3.0));
			vec2 f = fract(vec2(uv.x / (bw / 5.0), uv.y / 0.035));
			float win = step(0.25, f.x) * step(f.x, 0.75) * step(0.3, f.y) * step(f.y, 0.75);
			vec3 wc = mix(vec3(1.0, 0.72, 0.4), vec3(0.7, 0.85, 1.0), step(0.8, h(cell + 9.0)));
			c = b + wc * lit * win * (0.9 - fl * 0.4);
		}
	}
	ALBEDO = c;
	EMISSION = c * 1.1;
}
"""


# ---------------------------------------------------------------- set dressing (static)

func _dressing(m: PropMesh, d: PropMesh) -> void:
	var H := R.y
	# --- structure: timber trusses, a red-oxide steel beam on two columns
	m.col = Color(0.42, 0.28, 0.18) if not Art.new_look() else Color(0.17, 0.19, 0.26)
	for z in [1.4, 3.6, 6.0, 8.2, 10.2]:
		m.box("rough_wood", Vector3(R.x, 0.26, 0.2), Vector3(R.x / 2.0, H - 0.13, z), 0.02)
	var beam := OXIDE if not Art.new_look() else Color(0.25, 0.37, 0.56)   # painted steel: no threat red
	m.col = beam
	m.box("paint", Vector3(R.x, 0.32, 0.22), Vector3(R.x / 2.0, H - 0.42, 4.8), 0.01)
	for x in [4.3, 11.7]:
		m.box("paint", Vector3(0.24, H, 0.1), Vector3(x, H / 2.0, 4.8), 0.01)
		m.box("paint", Vector3(0.05, H, 0.26), Vector3(x, H / 2.0, 4.8))
		m.col = Color(0.3, 0.3, 0.32)
		m.box("metal", Vector3(0.36, 0.06, 0.36), Vector3(x, 0.03, 4.8), 0.01)
		m.col = beam
	# --- skylight frame + glass
	m.col = STEEL
	for x in [6.4, 7.47, 8.53, 9.6]:
		m.box("metal", Vector3(0.06, 0.1, 2.2), Vector3(x, H + 0.06, 4.8))
	for z in [3.7, 4.8, 5.9]:
		m.box("metal", Vector3(3.2, 0.1, 0.06), Vector3(8.0, H + 0.06, z))
	d.col = Color(0.75, 0.85, 1.0, 0.12)
	d.box("glass", Vector3(3.2, 0.01, 2.2), Vector3(8.0, H + 0.1, 4.8))
	# --- windows: steel muntins, sills, radiators under them
	_window(m, d, Vector3(12.2, 1.95, 0.0), 1.8, 2.1, 0.0)
	_window(m, d, Vector3(R.x, 1.95, 7.65), 1.5, 2.1, -PI / 2.0)
	# --- wainscot: dark timber panels along the brick walls
	m.col = WALNUT
	m.box("wood", Vector3(0.04, 0.9, 1.0), Vector3(0.02, 0.45, 4.8))
	m.box("wood", Vector3(0.05, 0.05, R.z), Vector3(0.025, 0.92, R.z / 2.0))
	m.box("wood", Vector3(11.3, 0.05, 0.05), Vector3(5.65, 0.92, 0.025))
	m.box("wood", Vector3(2.9, 0.05, 0.05), Vector3(14.55, 0.92, 0.025))
	# skirting on the plaster walls
	m.col = Color(0.22, 0.2, 0.18)
	m.box("paint", Vector3(7.3, 0.12, 0.03), Vector3(3.65, 0.06, R.z - 0.015))
	m.box("paint", Vector3(7.3, 0.12, 0.03), Vector3(12.35, 0.06, R.z - 0.015))
	m.box("paint", Vector3(0.03, 0.12, R.z), Vector3(R.x - 0.015, 0.06, R.z / 2.0))
	# --- the old printing press (NW corner): cast iron, rollers, flywheel, a paper stack
	m.push_at(Vector3(1.4, 0, 0.9))
	m.col = IRON
	m.box("paint", Vector3(2.3, 0.35, 1.2), Vector3(0, 0.175, 0), 0.03)
	for sx in [-0.95, 0.95]:
		var arch := PackedVector2Array([Vector2(-0.55, 0), Vector2(0.55, 0), Vector2(0.4, 1.15), Vector2(0.15, 1.35), Vector2(-0.15, 1.35),
			Vector2(-0.4, 1.15)])
		m.extrude("paint", arch, 0.1, Vector3(sx, 0.35, 0), Vector3(0, PI / 2.0, 0))
	m.col = Color(0.62, 0.62, 0.6)
	for k in 3:
		m.cyl("metal", 0.12 - k * 0.02, 1.85, Vector3(0, 0.75 + k * 0.28, -0.1 + k * 0.08), 18, Vector3(0, 0, PI / 2.0))
	m.col = Color(0.08, 0.08, 0.09)
	m.cyl("gloss", 0.09, 1.85, Vector3(0, 0.6, 0.32), 16, Vector3(0, 0, PI / 2.0))
	m.col = IRON
	m.torus("paint", 0.5, 0.05, Vector3(1.12, 0.85, 0), 32, 8, Vector3(0, 0, PI / 2.0))
	for k in 6:
		var a := TAU * k / 6.0
		m.tube("paint", Vector3(1.12, 0.85, 0), Vector3(1.12, 0.85 + sin(a) * 0.48, cos(a) * 0.48), 0.025, 6)
	m.col = BRASS
	m.cyl("gold", 0.07, 0.1, Vector3(1.12, 0.85, 0), 14, Vector3(0, 0, PI / 2.0))
	m.box("gold", Vector3(0.5, 0.14, 0.01), Vector3(0, 0.25, 0.605))
	m.col = OAK
	m.box("wood", Vector3(1.4, 0.04, 0.6), Vector3(-0.1, 1.0, 0.75), 0.01, Vector3(-0.35, 0, 0))
	d.col = PAPER
	for k in 9:
		d.box("matte", Vector3(0.6, 0.006, 0.42), Vector3(-0.1 + sin(k * 1.7) * 0.02, 1.03 + k * 0.007, 0.75), 0.0, Vector3(-0.35, k * 0.03, 0))
	m.pop()
	# --- type cases (shallow drawers) beside the press, jars + a lamp on top
	m.push_at(Vector3(4.05, 0, 0.3))
	m.col = WALNUT
	m.box("wood", Vector3(1.4, 1.1, 0.58), Vector3(0, 0.55, 0), 0.015)
	m.col = OAK
	for r in 6:
		for c in 2:
			m.box("wood", Vector3(0.64, 0.14, 0.02), Vector3(-0.34 + c * 0.68, 0.14 + r * 0.16, 0.295), 0.01)
			m.col = BRASS
			m.box("gold", Vector3(0.1, 0.02, 0.02), Vector3(-0.34 + c * 0.68, 0.16 + r * 0.16, 0.31))
			m.col = OAK
	m.pop()
	d.col = Color(0.5, 0.65, 0.55, 0.6)
	for k in 3:
		d.cyl("glass", 0.06, 0.16, Vector3(3.6 + k * 0.16, 1.18, 0.3), 12)
	_desk_lamp(m, Vector3(4.5, 1.1, 0.3), -0.6)
	# --- a pallet of paper reams (north wall, by the window), kraft-wrapped, one opened
	m.col = Color(0.6, 0.46, 0.3)
	for k in 3:
		m.box("rough_wood", Vector3(0.62, 0.03, 0.08), Vector3(11.25, 0.015, 0.06 + k * 0.2))
	m.box("rough_wood", Vector3(0.62, 0.03, 0.46), Vector3(11.25, 0.1, 0.26))
	for k in 3:
		m.box("rough_wood", Vector3(0.08, 0.06, 0.46), Vector3(11.0 + k * 0.25, 0.055, 0.26))
	for layer in 4:
		for c in 2:
			var p := Vector3(11.1 + c * 0.3, 0.155 + layer * 0.075, 0.26)
			var r := sin(layer * 2.3 + c) * 0.04
			m.col = Color(0.72, 0.56, 0.36) if (layer + c) % 3 != 0 else PAPER
			m.box("matte", Vector3(0.29, 0.07, 0.42), p, 0.004, Vector3(0, r, 0))
			m.col = Color(0.85, 0.2, 0.15)
			m.box("matte", Vector3(0.295, 0.072, 0.03), p, 0.0, Vector3(0, r, 0))
	d.col = PAPER
	for k in 6:
		d.box("matte", Vector3(0.28, 0.004, 0.4), Vector3(11.25 + sin(k * 1.1) * 0.02, 0.457 + k * 0.005, 0.26), 0.0, Vector3(0, k * 0.05, 0))
	# --- the neon "THE PRINT SHOP" rides the steel beam's entrance face (on the back wall the
	# beam hid it from the door): thin glow tubes along the girder's flanges frame the letters
	m.col = Color.WHITE
	for yy in [H - 0.42 - 0.13, H - 0.42 + 0.13]:
		m.pipe("glow:ff6a8a:4.0", [Vector3(6.6, yy, 4.925), Vector3(9.4, yy, 4.925)], 0.01, 6)
	# --- lounge (SW): rug, sofa, coffee table, record sideboard, floor lamp, plants, string lights
	var nl := Art.new_look()       # rug: ink and paper in the new look, not red
	d.col = Color(0.42, 0.13, 0.12) if not nl else Color(0.13, 0.2, 0.36)
	d.box("fabric", Vector3(3.2, 0.02, 2.3), Vector3(2.6, 0.01, 9.0))
	d.col = Color(0.82, 0.62, 0.36) if not nl else Color(0.88, 0.84, 0.74)
	d.box("fabric", Vector3(3.0, 0.022, 2.1), Vector3(2.6, 0.011, 9.0))
	d.col = Color(0.36, 0.11, 0.1) if not nl else Color(0.18, 0.27, 0.45)
	d.box("fabric", Vector3(2.8, 0.024, 1.9), Vector3(2.6, 0.012, 9.0))
	m.model("Sofa_01", Vector3(2.65, 0, 10.4), Vector3(0, PI, 0), 2.5, "w", Color(0.85, 0.75, 0.68))
	# coffee table + records + mugs
	m.col = WALNUT
	m.box("wood", Vector3(1.1, 0.05, 0.62), Vector3(2.65, 0.4, 8.72), 0.012)
	for p in [Vector2(2.15, 8.47), Vector2(3.15, 8.47), Vector2(2.15, 8.97), Vector2(3.15, 8.97)]:
		m.cyl("wood", 0.025, 0.38, Vector3(p.x, 0.19, p.y), 8)
	m.col = Color(0.08, 0.08, 0.08)
	m.cyl("gloss", 0.15, 0.006, Vector3(2.45, 0.43, 8.7), 24)
	m.col = Color(0.85, 0.3, 0.2)
	m.box("matte", Vector3(0.31, 0.008, 0.31), Vector3(2.9, 0.43, 8.78), 0.0, Vector3(0, 0.3, 0))
	_mug(m, Vector3(3.05, 0.425, 8.55), Color(0.9, 0.85, 0.75))
	_mug(m, Vector3(2.25, 0.425, 8.9), Color(0.25, 0.45, 0.6))
	# record sideboard on the west wall: turntable + speakers + a record crate
	m.push_at(Vector3(0.3, 0, 8.6), Vector3(0, PI / 2.0, 0))
	m.col = WALNUT
	m.box("wood", Vector3(1.4, 0.62, 0.5), Vector3(0, 0.36, 0), 0.015)
	m.col = Color(0.15, 0.1, 0.07)
	for k in 4:
		m.cyl("wood", 0.02, 0.06, Vector3(-0.6 + k * 0.4, 0.03, 0.0), 6)
	m.col = OAK
	m.box("wood", Vector3(0.62, 0.48, 0.02), Vector3(-0.33, 0.36, 0.255), 0.005)
	m.box("wood", Vector3(0.62, 0.48, 0.02), Vector3(0.33, 0.36, 0.255), 0.005)
	m.col = BRASS
	m.box("gold", Vector3(0.02, 0.1, 0.02), Vector3(-0.05, 0.4, 0.27))
	m.box("gold", Vector3(0.02, 0.1, 0.02), Vector3(0.05, 0.4, 0.27))
	# turntable plinth
	m.col = Color(0.55, 0.38, 0.22)
	m.box("wood", Vector3(0.5, 0.08, 0.4), Vector3(0.0, 0.71, 0.0), 0.012)
	m.col = Color(0.7, 0.7, 0.72)
	m.cyl("brushed", 0.165, 0.02, Vector3(-0.05, 0.76, 0), 28)
	m.col = Color(0.8, 0.8, 0.82)
	m.tube("metal", Vector3(0.18, 0.79, -0.13), Vector3(0.05, 0.79, 0.1), 0.006, 6)
	m.cyl("metal", 0.025, 0.04, Vector3(0.18, 0.77, -0.13), 10)
	# speakers
	for sx in [-0.58, 0.58]:
		m.col = Color(0.12, 0.09, 0.07)
		m.box("wood", Vector3(0.24, 0.36, 0.22), Vector3(sx, 0.85, 0), 0.01)
		m.col = Color(0.05, 0.05, 0.05)
		m.cyl("fabric", 0.075, 0.01, Vector3(sx, 0.8, 0.111), 18, Vector3(PI / 2.0, 0, 0))
		m.cyl("fabric", 0.035, 0.01, Vector3(sx, 0.95, 0.111), 14, Vector3(PI / 2.0, 0, 0))
	m.pop()
	# the record crate on the floor
	m.col = Color(0.7, 0.52, 0.32)
	m.box("rough_wood", Vector3(0.42, 0.32, 0.4), Vector3(0.45, 0.16, 9.65), 0.01)
	for k in 9:
		m.col = Color.from_hsv(fmod(k * 0.13, 1.0), 0.5, 0.5)
		m.box("matte", Vector3(0.32, 0.31, 0.006), Vector3(0.45, 0.31, 9.5 + k * 0.035), 0.0, Vector3(0.12 - k * 0.02, 0, 0))
	# floor lamp
	m.col = Color(0.15, 0.15, 0.16)
	m.cyl("metal", 0.16, 0.03, Vector3(0.75, 0.015, 10.55), 20)
	m.tube("metal", Vector3(0.75, 0.0, 10.55), Vector3(0.75, 1.45, 10.55), 0.015, 8)
	m.col = Color(0.95, 0.85, 0.65)
	m.lathe("frost", [Vector2(0.2, 1.35), Vector2(0.13, 1.62)], Vector3(0.75, 0, 10.55), 20, 30.0, Vector3.ZERO, false)
	m.col = Color.WHITE
	m.sphere("glow:ffd08a:5.0", 0.05, Vector3(0.75, 1.5, 10.55), 10, 6)
	# string lights across the lounge (warm bulbs on a sagging wire)
	_string_lights(d, Vector3(0.1, 2.9, 7.6), Vector3(4.2, 2.9, 10.9), 16)
	_string_lights(d, Vector3(0.1, 2.85, 10.9), Vector3(4.3, 3.0, 7.6), 16)
	# posters + frames on the lounge walls
	_poster(m, d, Vector3(0.03, 1.75, 9.7), PI / 2.0, Vector2(0.8, 1.05), Color(0.85, 0.35, 0.25) if not nl else Gfx.PLAYER["D"].darkened(0.1), 0)
	_poster(m, d, Vector3(2.7, 1.9, R.z - 0.03), PI, Vector2(1.3, 0.8), Color(0.2, 0.42, 0.55) if not nl else Gfx.PLAYER["B"].darkened(0.1), 1)
	# --- plants (scanned)
	for p in [Vector3(0.55, 0, 10.0), Vector3(15.55, 0, 3.7), Vector3(4.8, 0, 0.35), Vector3(15.5, 0, 9.9), Vector3(10.6, 0, 0.35)]:
		m.model("potted_plant_04", p, Vector3(0, p.x, 0), 1.0 if p.x < 15.0 else 1.2)
	# --- crates, barrels, a propane tank around the workshop and the fence's back room
	m.model("wooden_crate_01", Vector3(0.5, 0, 4.7), Vector3(0, 0.2, 0), 0.55)
	m.model("plastic_crate_02", Vector3(0.45, 0.55, 4.7), Vector3(0, -0.15, 0), 0.3)
	m.model("propane_tank", Vector3(1.1, 0, 7.45), Vector3(0, 0.5, 0), 0.55)
	m.model("wooden_crate_02", Vector3(15.4, 0, 10.4), Vector3(0, 0.4, 0), 0.6)
	m.model("Barrel_01", Vector3(14.8, 0, 10.6), Vector3.ZERO, 0.75)
	m.model("cement_bag", Vector3(15.5, 0.6, 10.35), Vector3(0, 1.0, 0), 0.25)
	# wall clock beside the street door, over the fire alarm (over the door its lamp hid the
	# lower half and the door's name tag the upper)
	m.model("wall_clock", Vector3(CLOCK_X, CLOCK_Y, R.z - 0.05), Vector3(0, PI, 0), 0.42, "w")
	# a fire alarm by the door (the joke is not lost on the crew)
	m.model("fire_alarm", Vector3(9.05, 1.45, R.z - 0.02), Vector3(0, PI, 0), 0.16)
	# radiator under the east window
	m.push_at(Vector3(R.x - 0.12, 0, 7.65), Vector3(0, -PI / 2.0, 0))
	m.col = Color(0.75, 0.72, 0.66)
	for k in 10:
		m.box("paint", Vector3(0.08, 0.6, 0.12), Vector3(-0.45 + k * 0.1, 0.45, 0), 0.02)
	m.pop()
	# a big map of the city over the crew board's side
	_poster(m, d, Vector3(R.x - 0.03, 1.8, 2.7), -PI / 2.0, Vector2(1.3, 0.9), Color(0.75, 0.7, 0.55), 2)


func _window(m: PropMesh, d: PropMesh, c: Vector3, w: float, h: float, yaw: float) -> void:
	m.push_at(c, Vector3(0, yaw, 0))
	m.col = Color(0.13, 0.14, 0.15)
	for k in 4:
		var x := -w / 2.0 + w * k / 3.0
		m.box("metal", Vector3(0.05, h, 0.08), Vector3(x, 0, -0.06))
	for k in 5:
		var y := -h / 2.0 + h * k / 4.0
		m.box("metal", Vector3(w, 0.04, 0.08), Vector3(0, y, -0.06))
	m.col = Color(0.4, 0.38, 0.35)
	m.box("concrete", Vector3(w + 0.2, 0.06, 0.26), Vector3(0, -h / 2.0 - 0.03, 0.05), 0.01)
	m.pop()
	d.push_at(c, Vector3(0, yaw, 0))
	d.col = Color(0.6, 0.7, 0.85, 0.1)
	d.box("glass", Vector3(w, h, 0.01), Vector3(0, 0, -0.07))
	d.pop()


func _desk_lamp(m: PropMesh, p: Vector3, yaw: float) -> void:
	m.push_at(p, Vector3(0, yaw, 0))
	m.col = Color(0.12, 0.3, 0.22)
	m.cyl("gloss", 0.08, 0.025, Vector3(0, 0.0125, 0), 16)
	m.tube("gloss", Vector3(0, 0, 0), Vector3(0.05, 0.32, 0), 0.01, 6)
	m.tube("gloss", Vector3(0.05, 0.32, 0), Vector3(0.0, 0.42, 0.18), 0.01, 6)
	m.lathe("gloss", [Vector2(0.02, 0.0), Vector2(0.09, -0.08)], Vector3(0.0, 0.44, 0.2), 16, 30.0, Vector3(0.5, 0, 0), false)
	m.col = Color.WHITE
	m.sphere("glow:ffe0a0:4.0", 0.025, Vector3(0.0, 0.39, 0.22), 8, 5)
	m.pop()


func _mug(m: PropMesh, p: Vector3, c: Color) -> void:
	m.col = c
	m.cyl("gloss", 0.035, 0.08, p + Vector3(0, 0.04, 0), 12)
	m.torus("gloss", 0.022, 0.007, p + Vector3(0.038, 0.045, 0), 10, 5, Vector3(PI / 2.0, 0, 0))


func _string_lights(d: PropMesh, a: Vector3, b: Vector3, n: int) -> void:
	var pts: Array = []
	for k in n + 1:
		var f := float(k) / n
		pts.append(a.lerp(b, f) - Vector3(0, sin(f * PI) * 0.35, 0))
	d.col = Color(0.1, 0.1, 0.1)
	for k in n:
		d.tube("matte", pts[k], pts[k + 1], 0.004, 4)
	d.col = Color.WHITE
	for k in range(1, n):
		d.sphere("glow:ffc27a:3.5", 0.026, pts[k] - Vector3(0, 0.04, 0), 8, 5)


func _poster(m: PropMesh, d: PropMesh, p: Vector3, yaw: float, sz: Vector2, c: Color, v: int) -> void:
	m.push_at(p, Vector3(0, yaw, 0))
	m.col = Color(0.1, 0.09, 0.08)
	m.box("wood", Vector3(sz.x + 0.06, sz.y + 0.06, 0.03), Vector3(0, 0, 0.015))
	m.col = c
	m.panel("matte", sz.x, sz.y, Vector3(0, 0, 0.032))
	m.pop()
	d.push_at(p, Vector3(0, yaw, 0))
	match v:
		0:      # a gig poster: a big circle + bars
			d.col = Color(0.98, 0.86, 0.6)
			d.cyl("matte", sz.x * 0.3, 0.004, Vector3(0, sz.y * 0.12, 0.036), 28, Vector3(PI / 2.0, 0, 0))
			d.col = Color(0.12, 0.1, 0.1)
			for k in 3:
				d.panel("matte", sz.x * (0.7 - k * 0.15), 0.04, Vector3(0, -sz.y * 0.28 - k * 0.07, 0.037))
		1:      # a print-shop advert: stripes
			for k in 5:
				d.col = Color(0.95, 0.9, 0.78) if k % 2 == 0 else Color(0.85, 0.55, 0.25)
				d.panel("matte", sz.x * 0.86, sz.y * 0.1, Vector3(0, sz.y * (0.3 - k * 0.15), 0.036))
		2:      # a city map: streets + red pins
			d.col = Color(0.95, 0.93, 0.85)
			for k in 7:
				d.panel("matte", sz.x * 0.92, 0.012, Vector3(0, -sz.y * 0.4 + k * sz.y * 0.13, 0.036), Vector3(0, 0, 0.05 * (k % 3 - 1)))
				d.panel("matte", 0.012, sz.y * 0.9, Vector3(-sz.x * 0.42 + k * sz.x * 0.14, 0, 0.0365))
			d.col = Color(0.9, 0.15, 0.12)
			for k in 4:
				d.sphere("gloss", 0.018, Vector3(sin(k * 2.1) * sz.x * 0.3, cos(k * 1.3) * sz.y * 0.3, 0.05), 8, 5)
	d.pop()


# ---------------------------------------------------------------- the stations (static parts)

func _station_meshes(m: PropMesh, d: PropMesh) -> void:
	# CONTRACTS: a framed corkboard on the north wall (cards are dynamic)
	_corkboard(m, Vector3(6.2, 1.55, 0.0), 0.0, Vector2(2.1, 1.25))
	# JOB BOARD: a chalkboard with three columns
	m.push_at(Vector3(9.8, 1.55, 0.0))
	m.col = WALNUT
	m.box("wood", Vector3(1.86, 1.3, 0.05), Vector3(0, 0, 0.025), 0.01)
	m.col = Color(0.1, 0.16, 0.13)
	m.panel("matte", 1.74, 1.18, Vector3(0, 0, 0.052))
	m.col = Color(0.85, 0.85, 0.8)
	for x in [-0.29, 0.29]:
		m.panel("matte", 0.008, 1.0, Vector3(x, -0.05, 0.054))
	m.col = WALNUT
	m.box("wood", Vector3(1.8, 0.04, 0.08), Vector3(0, -0.67, 0.06))
	m.col = Color(0.95, 0.95, 0.9)
	m.box("matte", Vector3(0.07, 0.015, 0.015), Vector3(0.5, -0.64, 0.07), 0.0, Vector3(0, 0.3, 0))
	m.pop()
	# INTEL: the planning table under the skylight (blueprint + tablet; the cash is dynamic)
	m.push_at(Vector3(8.0, 0, 4.8))
	m.col = WALNUT
	m.box("wood", Vector3(2.7, 0.07, 1.45), Vector3(0, 0.72, 0), 0.02)
	m.col = Color(0.12, 0.12, 0.13)
	for p in [Vector2(-1.2, -0.6), Vector2(1.2, -0.6), Vector2(-1.2, 0.6), Vector2(1.2, 0.6)]:
		m.box("metal", Vector3(0.07, 0.69, 0.07), Vector3(p.x, 0.345, p.y), 0.01)
	m.box("metal", Vector3(2.4, 0.05, 0.04), Vector3(0, 0.2, -0.6))
	m.box("metal", Vector3(2.4, 0.05, 0.04), Vector3(0, 0.2, 0.6))
	m.col = Color(0.16, 0.32, 0.55)
	m.box("matte", Vector3(1.3, 0.004, 0.86), Vector3(-0.15, 0.757, 0.0), 0.0, Vector3(0, 0.05, 0))
	m.col = Color(0.85, 0.92, 1.0)
	for k in 6:
		m.box("matte", Vector3(1.1, 0.002, 0.008), Vector3(-0.15, 0.76, -0.33 + k * 0.13), 0.0, Vector3(0, 0.05, 0))
	for k in 5:
		m.box("matte", Vector3(0.008, 0.002, 0.7), Vector3(-0.65 + k * 0.25, 0.76, 0.0), 0.0, Vector3(0, 0.05, 0))
	m.col = Color(0.08, 0.08, 0.09)
	m.box("gloss", Vector3(0.38, 0.018, 0.27), Vector3(0.75, 0.765, 0.25), 0.008, Vector3(0, -0.25, 0))
	m.col = Color.WHITE
	m.box("glow:5ab0ff:1.6", Vector3(0.34, 0.002, 0.23), Vector3(0.75, 0.775, 0.25), 0.0, Vector3(0, -0.25, 0))
	_mug(m, Vector3(1.05, 0.755, -0.3), Color(0.8, 0.25, 0.2))
	m.col = Color(0.9, 0.15, 0.12)
	for k in 4:
		m.sphere("gloss", 0.016, Vector3(-0.6 + k * 0.33, 0.77, -0.2 + sin(k * 2.0) * 0.2), 8, 5)
	m.pop()
	# pendants over the table
	for x in [7.2, 8.8]:
		m.col = Color(0.1, 0.1, 0.11)
		m.tube("metal", Vector3(x, R.y - 0.4, 4.8), Vector3(x, 2.75, 4.8), 0.008, 6)
		m.col = Color(0.12, 0.28, 0.2)
		m.lathe("gloss", [Vector2(0.03, 2.75), Vector2(0.08, 2.72), Vector2(0.24, 2.58), Vector2(0.26, 2.55)], Vector3(x, 0, 0), 22, 40.0,
			Vector3.ZERO, false)
		m.col = Color.WHITE
		m.sphere("glow:ffd9a0:6.0", 0.05, Vector3(x, 2.6, 4.8), 10, 6)
	# ARMORY: a pegboard on the west wall over a steel cabinet (gadgets are dynamic)
	m.push_at(Vector3(0.0, 0, 3.0), Vector3(0, PI / 2.0, 0))
	m.col = Color(0.2, 0.22, 0.24)
	m.box("paint", Vector3(2.2, 0.95, 0.55), Vector3(0, 0.475, 0.275), 0.02)
	m.col = Color(0.28, 0.3, 0.33)
	for k in 4:
		m.box("paint", Vector3(0.52, 0.85, 0.01), Vector3(-0.81 + k * 0.54, 0.47, 0.555), 0.01)
		m.col = Color(0.75, 0.75, 0.75)
		m.box("metal", Vector3(0.02, 0.14, 0.02), Vector3(-0.6 + k * 0.54, 0.6, 0.57))
		m.col = Color(0.28, 0.3, 0.33)
	m.col = Color(0.58, 0.48, 0.34)
	m.box("paint", Vector3(2.2, 1.2, 0.03), Vector3(0, 1.65, 0.015))
	m.pop()
	d.push_at(Vector3(0.0, 0, 3.0), Vector3(0, PI / 2.0, 0))
	d.col = Color(0.18, 0.14, 0.1)
	for r in 11:
		for c in 21:
			d.panel("matte", 0.014, 0.014, Vector3(-1.0 + c * 0.1, 1.15 + r * 0.1, 0.032))
	d.col = Color(0.95, 0.75, 0.3)
	d.box("glow:ffcf80:3.0", Vector3(2.1, 0.03, 0.03), Vector3(0, 2.3, 0.08))
	d.pop()
	# WORKSHOP: a heavy bench, a vise, a toolboard, a lamp
	m.push_at(Vector3(0.0, 0, 6.3), Vector3(0, PI / 2.0, 0))
	m.col = OAK
	m.box("wood", Vector3(1.85, 0.08, 0.9), Vector3(0, 0.78, 0.45), 0.015)
	m.col = Color(0.15, 0.16, 0.18)
	for p in [Vector2(-0.85, 0.1), Vector2(0.85, 0.1), Vector2(-0.85, 0.82), Vector2(0.85, 0.82)]:
		m.box("metal", Vector3(0.06, 0.74, 0.06), Vector3(p.x, 0.37, p.y))
	m.col = WALNUT
	m.box("wood", Vector3(1.75, 0.03, 0.8), Vector3(0, 0.22, 0.45))
	m.col = Color(0.25, 0.35, 0.55)
	m.box("paint", Vector3(0.16, 0.1, 0.2), Vector3(0.7, 0.87, 0.75), 0.01)
	m.box("paint", Vector3(0.04, 0.12, 0.04), Vector3(0.7, 0.9, 0.88), 0.005)
	m.col = Color(0.8, 0.8, 0.82)
	m.tube("metal", Vector3(0.62, 0.92, 0.9), Vector3(0.78, 0.92, 0.9), 0.008, 6)
	m.col = Color(0.55, 0.45, 0.32)
	m.box("paint", Vector3(1.7, 0.95, 0.03), Vector3(0, 1.55, 0.015))
	m.col = Color(0.7, 0.72, 0.75)
	for k in 7:
		var x := -0.7 + k * 0.23
		m.tube("metal", Vector3(x, 1.3 + (k % 3) * 0.1, 0.05), Vector3(x, 1.75 - (k % 2) * 0.1, 0.05), 0.012 + (k % 3) * 0.005, 6)
	m.col = Color(0.8, 0.25, 0.15)
	m.box("paint", Vector3(0.22, 0.05, 0.05), Vector3(-0.45, 1.85, 0.05), 0.01)
	m.box("paint", Vector3(0.3, 0.06, 0.06), Vector3(0.3, 1.85, 0.05), 0.01)
	m.col = Color(0.85, 0.65, 0.2)
	m.box("paint", Vector3(0.36, 0.14, 0.2), Vector3(-0.5, 0.89, 0.4), 0.02)
	m.pop()
	_desk_lamp(m, Vector3(0.35, 0.82, 5.6), 1.2)
	# ECHO LAB: a glass tank on a steel plinth, pipes to the ceiling, a console
	m.push_at(Vector3(14.5, 0, 1.7))
	m.col = Color(0.2, 0.21, 0.24)
	m.cyl("brushed", 0.72, 0.3, Vector3(0, 0.15, 0), 32, Vector3.ZERO, 0.66, Color(-1, 0, 0), 0.03)
	m.cyl("brushed", 0.66, 0.16, Vector3(0, 2.15, 0), 32, Vector3.ZERO, 0.58, Color(-1, 0, 0), 0.02)
	m.col = Color(0.55, 0.58, 0.62)
	for k in 4:
		var a := TAU * k / 4.0 + 0.4
		m.box("metal", Vector3(0.05, 1.8, 0.05), Vector3(cos(a) * 0.63, 1.2, sin(a) * 0.63))
		m.pipe("metal", [Vector3(cos(a) * 0.4, 2.2, sin(a) * 0.4), Vector3(cos(a) * 0.5, 2.8, sin(a) * 0.5),
			Vector3(cos(a) * 0.5, R.y, sin(a) * 0.5)], 0.035, 8)
	m.col = Color.WHITE
	m.torus("glow:5ff2ff:3.0", 0.62, 0.012, Vector3(0, 0.31, 0), 40, 5)
	m.torus("glow:5ff2ff:3.0", 0.6, 0.012, Vector3(0, 2.07, 0), 40, 5)
	m.pop()
	d.col = Color(0.6, 0.95, 1.0, 0.16)
	d.cyl("glass", 0.62, 1.76, Vector3(14.5, 1.18, 1.7), 36)
	# lab console
	m.push_at(Vector3(13.35, 0, 1.05), Vector3(0, 0.6, 0))
	m.col = Color(0.18, 0.19, 0.22)
	m.box("paint", Vector3(0.8, 0.85, 0.45), Vector3(0, 0.425, 0), 0.02)
	m.box("paint", Vector3(0.8, 0.06, 0.5), Vector3(0, 0.9, 0.05), 0.01, Vector3(0.35, 0, 0))
	m.col = Color.WHITE
	m.box("glow:3fe0ff:1.6", Vector3(0.5, 0.005, 0.25), Vector3(0, 0.935, 0.05), 0.0, Vector3(0.35, 0, 0))
	for k in 5:
		m.box("glow:%s:2.5" % ["ff5a5a", "5aff8a", "ffd35a", "5ab0ff", "ff5aff"][k], Vector3(0.03, 0.01, 0.03), Vector3(-0.3 + k * 0.15, 0.85, 0.23))
	m.pop()
	# CREW BOARD: corkboard on the east wall (photos + perk badges are dynamic)
	_corkboard(m, Vector3(R.x, 1.55, 5.6), -PI / 2.0, Vector2(1.9, 1.2))
	# WARDROBE: a tall mirror and a brass clothes rail (hangers are dynamic)
	m.push_at(Vector3(5.0, 0, R.z), Vector3(0, PI, 0))
	m.col = BRASS
	m.box("gold", Vector3(0.78, 1.9, 0.06), Vector3(0, 1.05, 0.04), 0.02)
	m.pop()
	m.col = BRASS
	m.tube("gold", Vector3(5.55, 1.55, 10.62), Vector3(6.95, 1.55, 10.62), 0.016, 8)
	for x in [5.55, 6.95]:
		m.tube("gold", Vector3(x, 0.0, 10.62), Vector3(x, 1.58, 10.62), 0.018, 8)
		m.cyl("gold", 0.12, 0.03, Vector3(x, 0.015, 10.62), 14)
	m.col = WALNUT
	m.box("wood", Vector3(1.5, 0.04, 0.32), Vector3(6.25, 1.92, 10.84), 0.01)
	# THE FENCE: a dark counter in the SE corner, a bead curtain, a bell, a register
	m.push_at(Vector3(13.4, 0, 9.25))
	m.col = Color(0.16, 0.1, 0.08)
	m.box("wood", Vector3(2.5, 0.98, 0.65), Vector3(0, 0.49, 0), 0.02)
	m.col = Color(0.3, 0.18, 0.12)
	m.box("wood", Vector3(2.6, 0.05, 0.75), Vector3(0, 1.005, -0.02), 0.012)
	m.col = Color(0.12, 0.08, 0.06)
	for k in 6:
		m.box("wood", Vector3(0.36, 0.8, 0.02), Vector3(-1.0 + k * 0.4, 0.48, -0.33), 0.01)
	m.col = BRASS
	m.cyl("gold", 0.06, 0.008, Vector3(-0.8, 1.035, -0.1), 16)
	m.lathe("gold", [Vector2(0.05, 1.04), Vector2(0.045, 1.08), Vector2(0.02, 1.11), Vector2(0.0, 1.12)], Vector3(-0.8, 0, -0.1), 14)
	m.col = Color(0.22, 0.22, 0.24)
	m.box("paint", Vector3(0.42, 0.22, 0.34), Vector3(0.7, 1.14, 0.0), 0.02)
	m.box("paint", Vector3(0.36, 0.12, 0.05), Vector3(0.7, 1.3, 0.1), 0.01, Vector3(-0.4, 0, 0))
	m.col = Color.WHITE
	m.box("glow:7aff9a:1.4", Vector3(0.28, 0.06, 0.005), Vector3(0.7, 1.31, 0.13), 0.0, Vector3(-0.4, 0, 0))
	m.pop()
	# the back room's shelves
	m.col = Color(0.2, 0.16, 0.13)
	for y in [0.6, 1.2, 1.8]:
		m.box("wood", Vector3(2.6, 0.04, 0.4), Vector3(13.6, y, R.z - 0.2))
	m.col = Color(0.62, 0.45, 0.28)
	for k in 9:
		var y := 0.6 + (k % 3) * 0.6
		m.box("rough_wood", Vector3(0.3, 0.25, 0.3), Vector3(12.6 + (k / 3) * 0.85 + sin(k) * 0.1, y + 0.145, R.z - 0.22), 0.01,
			Vector3(0, sin(k * 1.3) * 0.2, 0))
	# bead curtain across the back room's doorway
	for k in 26:
		var x := 12.15 + k * 0.1
		d.col = Color(0.75, 0.2, 0.3) if k % 3 == 0 else Color(0.85, 0.65, 0.3)
		d.tube("gloss", Vector3(x, 2.3, 10.0), Vector3(x + sin(k * 1.7) * 0.02, 1.15 + sin(k * 0.9) * 0.15, 10.0), 0.008, 4)
	m.col = Color(0.12, 0.08, 0.06)
	m.box("wood", Vector3(2.7, 0.08, 0.08), Vector3(13.45, 2.32, 10.0))
	# EXIT: the street door (heavy timber, a small window, an amber lamp over it)
	m.push_at(Vector3(8.0, 0, R.z), Vector3(0, PI, 0))
	m.col = Color(0.12, 0.13, 0.14)
	m.box("metal", Vector3(1.56, 2.45, 0.12), Vector3(0, 1.225, -0.02))
	m.col = Color(0.32, 0.17, 0.1)
	m.box("wood", Vector3(1.3, 2.3, 0.08), Vector3(0, 1.15, 0.03), 0.01)
	m.col = Color(0.26, 0.13, 0.08)
	for y in [0.45, 1.05]:
		m.box("wood", Vector3(1.0, 0.45, 0.02), Vector3(0, y, 0.075), 0.01)
	m.col = Color(0.75, 0.75, 0.78)
	m.box("brushed", Vector3(1.0, 0.06, 0.06), Vector3(0, 1.05, 0.12), 0.02)
	m.col = Color(0.4, 0.6, 0.85, 0.5)
	m.box("glow:ffb050:0.6", Vector3(0.5, 0.4, 0.01), Vector3(0, 1.75, 0.075))
	m.col = Color(0.15, 0.15, 0.16)
	m.box("metal", Vector3(0.36, 0.14, 0.12), Vector3(0, 2.7, 0.06), 0.02)
	m.col = Color.WHITE
	m.box("glow:ffb040:4.5", Vector3(0.28, 0.06, 0.02), Vector3(0, 2.66, 0.13))
	m.pop()
	# TROPHY SHELF (right of the door): a walnut cabinet and an open case of two shelves with a
	# dark back and warm strip lights (the trophies themselves are dynamic: _trophies)
	m.col = WALNUT
	m.box("wood", Vector3(1.9, 0.75, 0.4), Vector3(10.3, 0.375, R.z - 0.2), 0.015)
	for y in SHELF_Y:
		m.box("wood", Vector3(1.86, 0.04, 0.34), Vector3(10.3, y - 0.02, R.z - 0.18), 0.008)
	for x in [9.37, 11.23]:
		m.box("wood", Vector3(0.05, 1.27, 0.36), Vector3(x, 1.385, R.z - 0.18), 0.01)
	m.box("wood", Vector3(1.91, 0.05, 0.38), Vector3(10.3, 2.02, R.z - 0.19), 0.01)
	m.col = Color(0.15, 0.1, 0.08)
	m.box("wood", Vector3(1.82, 1.25, 0.02), Vector3(10.3, 1.375, R.z - 0.012))
	m.col = Color.WHITE
	for y in [1.18, 1.64, 1.975]:
		m.box("glow:ffcf8a:1.6", Vector3(1.7, 0.012, 0.02), Vector3(10.3, y, R.z - 0.3))
	m.col = Color(0.08, 0.06, 0.05)
	m.box("wood", Vector3(1.6, 0.18, 0.01), Vector3(10.3, 2.2, R.z - 0.01))


func _corkboard(m: PropMesh, p: Vector3, yaw: float, sz: Vector2) -> void:
	m.push_at(p, Vector3(0, yaw, 0))
	m.col = WALNUT
	m.box("wood", Vector3(sz.x + 0.12, sz.y + 0.12, 0.05), Vector3(0, 0, 0.025), 0.012)
	m.col = CORK
	m.panel("fabric", sz.x, sz.y, Vector3(0, 0, 0.052))
	m.pop()


# ---------------------------------------------------------------- station nodes (labels, lights, rings)

func _station_nodes() -> void:
	# neon signs: emissive text (rendered once into a texture), so the letters themselves glow
	_neon_text("THE PRINT SHOP", SIGN_AT, 0.0, SIGN_SIZE.y, Color(1.0, 0.42, 0.55), 2.4)
	_neon_text("WE BUY", Vector3(13.4, 2.47, 10.04), PI, 0.34, Color(1.0, 0.3, 0.6), 3.2)
	for st in ST.LIST:
		var id: String = st["id"]
		var look: Vector3 = st["look"]
		var use: Vector2 = st["use"]
		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.position = _light_pos(id, look)
		light.light_color = _station_col(id)
		light.omni_range = 2.8
		light.omni_attenuation = 1.5
		light.light_volumetric_fog_energy = 0.2
		add_child(light)
		# a floor ring at the use point: only the nearest station's shows (set_ring)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.42
		tm.outer_radius = 0.48
		tm.rings = 48
		tm.ring_segments = 4
		ring.mesh = tm
		ring.scale = Vector3(1, 0.05, 1)
		ring.position = Vector3(use.x, 0.012, use.y)
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.albedo_color = Color(Gfx.GOLD, 0.0)
		ring.material_override = rm
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.visible = false
		add_child(ring)
		stations[id] = {"light": light, "base": _station_energy(id), "ring": ring, "ring_mat": rm, "ring_a": 0.0,
			"tag": tag_pos(id, look), "lit": true, "focus": -1.0}
	# the lab's echo, floating in its tank
	_holo = Cute.thief(Gfx.GHOST_TINT, true)
	_holo["seed"] = 0.7
	_holo["root"].position = Vector3(14.5, 0.55, 1.7)
	_holo["root"].scale = Vector3.ONE * 0.95
	add_child(_holo["root"])
	# the spinning record
	_record = Node3D.new()
	_record.position = Vector3(0.3, 0.775, 8.55)
	var rec := MeshInstance3D.new()
	var rpm := PropMesh.new()
	rpm.col = Color(0.04, 0.04, 0.045)
	rpm.cyl("gloss", 0.15, 0.004, Vector3.ZERO, 32)
	rpm.col = Color(0.85, 0.3, 0.2)
	rpm.cyl("matte", 0.05, 0.006, Vector3.ZERO, 20)
	rpm.col = Color(0.95, 0.85, 0.6)
	rpm.box("matte", Vector3(0.03, 0.007, 0.01), Vector3(0.025, 0, 0))
	rec.mesh = rpm.commit()
	rec.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_record.add_child(rec)
	add_child(_record)
	_make_mirror()


## The wardrobe mirror: a real planar reflection. A small second camera, mirrored through
## the glass, renders the room into a texture (with your egg in it) - only while you are
## near the wardrobe and in front of the glass; otherwise it keeps its last frame.
const MIRROR_C := Vector3(5.0, 1.05, 10.924)      # glass centre (south wall, facing -Z)
const MIRROR_SIZE := Vector2(0.68, 1.8)
var _mirror_vp: SubViewport
var _mirror_cam: Camera3D
var mirror_live := false


func _make_mirror() -> void:
	_mirror_vp = SubViewport.new()
	_mirror_vp.name = "MirrorView"
	_mirror_vp.size = Vector2i(216, 572)
	_mirror_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_mirror_vp.positional_shadow_atlas_size = 0
	_mirror_cam = Camera3D.new()
	_mirror_cam.projection = Camera3D.PROJECTION_FRUSTUM
	_mirror_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_mirror_cam.size = MIRROR_SIZE.y
	_mirror_cam.far = 14.0
	_mirror_vp.add_child(_mirror_cam)
	add_child(_mirror_vp)
	_mirror_cam.current = true
	# warm-up frame: a view that catches your egg at the spawn point, so the mirror's own
	# pipelines (no MSAA, stripped env) compile now behind the entry curtain rather than on
	# your first walk past; the next frame replaces it with the resting (empty) view
	_place_mirror_cam(Vector3(2.3, 1.0, 9.0))
	_mirror_env()
	if is_inside_tree():
		_mirror_vp.msaa_3d = get_viewport().msaa_3d
	_mirror_warm = 3
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = MIRROR_SIZE
	q.mesh = qm
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_texture = _mirror_vp.get_texture()
	mm.albedo_color = Color(0.9, 0.93, 0.97)
	mm.uv1_scale = Vector3(-1, 1, 1)      # a mirror image: flip left-right
	mm.uv1_offset = Vector3(1, 0, 0)
	q.material_override = mm
	q.position = MIRROR_C
	q.rotation.y = PI
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(q)
	# a faint glossy sheen over the glass, so it reads as glass even at a glance
	var sheen := MeshInstance3D.new()
	sheen.mesh = qm
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(1, 1, 1, 0.05)
	sm.roughness = 0.05
	sm.metallic_specular = 1.0
	sheen.material_override = sm
	sheen.position = MIRROR_C - Vector3(0, 0, 0.002)
	sheen.rotation.y = PI
	sheen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sheen)


func _place_mirror_cam(eye: Vector3) -> void:
	var r := Vector3(eye.x, eye.y, 2.0 * MIRROR_C.z - eye.z)     # the eye reflected through the glass
	var d := maxf(r.z - MIRROR_C.z, 0.05)
	_mirror_cam.global_transform = Transform3D(Basis(), r)       # looks down -Z, into the room
	_mirror_cam.near = d
	_mirror_cam.frustum_offset = Vector2(MIRROR_C.x - r.x, MIRROR_C.y - r.y)


## Per frame from HideoutWorld: renders the mirror only when it can be seen up close.
func update_mirror(eye: Vector3, fwd: Vector3, delta: float) -> void:
	if _mirror_vp == null:
		return
	if _mirror_warm > 0:
		_mirror_warm -= 1
		if _mirror_warm == 0:
			_rest_frame()
		return
	var to := MIRROR_C - eye
	var live := eye.z < MIRROR_C.z - 0.05 and to.length() < 3.4 and fwd.dot(to.normalized()) > 0.2
	if not live and mirror_live:
		# stepping away: one last frame of the empty room from a resting viewpoint, so no
		# frozen egg is left behind in the glass (from afar a still reflection reads fine)
		_rest_frame()
	if live:
		_mirror_cam.cull_mask = 0xFFFFF
		_mirror_t -= delta
		if _mirror_t <= 0.0:
			_mirror_t = 1.0 / 24.0
			_place_mirror_cam(eye)
			_mirror_env()
			# keep it cheap whatever the global settings applied (no TAA ghosting, no shadow atlas)
			if _mirror_vp.use_taa:
				_mirror_vp.use_taa = false
			if _mirror_vp.positional_shadow_atlas_size != 0:
				_mirror_vp.positional_shadow_atlas_size = 0
			# same MSAA as the room view: same framebuffer format, so the room's compiled
			# pipelines are reused (a different format meant a compile hitch per material)
			if _mirror_vp.msaa_3d != get_viewport().msaa_3d:
				_mirror_vp.msaa_3d = get_viewport().msaa_3d
			if _mirror_vp.scaling_3d_scale != 1.0:
				_mirror_vp.scaling_3d_scale = 1.0
			if _mirror_vp.scaling_3d_mode != Viewport.SCALING_3D_MODE_BILINEAR:
				_mirror_vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			if _mirror_vp.screen_space_aa != Viewport.SCREEN_SPACE_AA_DISABLED:
				_mirror_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			_mirror_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	mirror_live = live


var _mirror_t := 0.0
var _mirror_warm := 0


func _rest_frame() -> void:
	_place_mirror_cam(Vector3(5.0, 1.2, 7.0))
	_mirror_cam.cull_mask = 0xFFFFF & ~2
	_mirror_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
var _mirror_env_src: Environment


## The mirror's own copy of the room's environment, without the costly screen-space passes
## (SSAO / SSIL / SSR / volumetric fog / glow): a small reflection doesn't need them.
func _mirror_env() -> void:
	var src: Environment = env_node.environment if env_node != null else null
	if src == null or src == _mirror_env_src:
		return
	_mirror_env_src = src
	var e: Environment = src.duplicate()
	e.ssao_enabled = false
	e.ssil_enabled = false
	e.ssr_enabled = false
	e.sdfgi_enabled = false
	e.volumetric_fog_enabled = false
	e.glow_enabled = false
	_mirror_cam.environment = e


## Neon text: the string drawn once into a transparent texture (UI display font), shown on
## a quad whose emission is that texture, so the letters bloom like a real tube sign.
func _neon_text(text: String, c: Vector3, yaw: float, h: float, col: Color, energy: float) -> void:
	var f: Font = Gfx.display()
	var fs := 140
	var w := int(f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x) + 40
	var sv := SubViewport.new()
	sv.transparent_bg = true
	sv.disable_3d = true
	sv.size = Vector2i(w, 150)
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_override("font", f)
	lb.add_theme_font_size_override("font_size", fs)
	lb.add_theme_color_override("font_color", Color.WHITE)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lb.size = Vector2(sv.size)
	sv.add_child(lb)
	add_child(sv)
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(h * float(w) / 150.0, h)
	q.mesh = qm
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = sv.get_texture()
	m.albedo_color = col.darkened(0.6)
	m.roughness = 0.4
	m.emission_enabled = true
	m.emission_texture = sv.get_texture()
	m.emission = col
	m.emission_energy_multiplier = energy
	q.material_override = m
	q.position = c
	q.rotation.y = yaw
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(q)


## Where a station's name tag floats: above the object, a little out into the room.
func tag_pos(id: String, look: Vector3) -> Vector3:
	match id:
		"contracts", "jobs": return Vector3(look.x, 2.26, 0.12)
		"intel": return Vector3(8.0, 1.18, 4.8)
		"armory": return Vector3(0.35, 2.55, 3.0)
		"workshop": return Vector3(0.4, 2.25, 6.3)
		"lab": return Vector3(14.5, 2.75, 1.7)
		"crew": return Vector3(R.x - 0.35, 2.4, 5.6)
		"wardrobe": return Vector3(6.0, 2.3, R.z - 0.35)
		"fence": return Vector3(13.4, 1.85, 9.25)
		"exit": return Vector3(8.0, 3.0, R.z - 0.3)
	return look + Vector3(0, 1.0, 0)


func _light_pos(id: String, look: Vector3) -> Vector3:
	match id:
		"contracts", "jobs": return Vector3(look.x, 2.1, 0.8)
		"intel": return Vector3(8.0, 1.6, 4.8)
		"armory": return Vector3(0.8, 2.0, 3.0)
		"workshop": return Vector3(0.9, 1.9, 6.3)
		"lab": return Vector3(14.5, 1.2, 1.7)
		"crew": return Vector3(R.x - 0.8, 2.1, 5.6)
		"wardrobe": return Vector3(5.9, 2.0, 10.2)
		"fence": return Vector3(13.4, 1.9, 8.6)
		"exit": return Vector3(8.0, 2.4, R.z - 0.5)
	return look + Vector3(0, 0.6, 0.6)


func _station_col(id: String) -> Color:
	match id:
		"lab": return Color(0.35, 0.9, 1.0)
		"fence": return Color(1.0, 0.35, 0.45)
		"exit": return Color(1.0, 0.65, 0.3)
		"intel": return Color(0.7, 0.85, 1.0)
	return Color(1.0, 0.82, 0.58)


func _station_energy(id: String) -> float:
	match id:
		"lab": return 1.8
		"intel": return 0.5
		"exit": return 0.9
	return 1.2


func _make_hint() -> Node3D:
	var pm := PropMesh.new()
	pm.col = Color.WHITE
	pm.extrude("glow:f5bd52:3.0", PackedVector2Array([Vector2(-0.12, 0.1), Vector2(0.12, 0.1), Vector2(0.12, 0.0), Vector2(0.22, 0.0),
		Vector2(0.0, -0.22), Vector2(-0.22, 0.0), Vector2(-0.12, 0.0)]), 0.04)
	var mi := MeshInstance3D.new()
	mi.mesh = pm.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = hint_target
	mi.visible = false
	add_child(mi)
	return mi


# ---------------------------------------------------------------- live state

## Lit / locked per station: locked exactly when the tab menu locks that tab (HideoutStations).
func set_locks(prog) -> void:
	for st in ST.LIST:
		stations[st["id"]]["lit"] = not ST.locked(st, prog)
	_holo["root"].visible = not ST.locked(ST.by_id("lab"), prog)


## k: 0 .. 1 how focused each station is (you are standing at it): its practical light.
func set_focus(id: String, k: float) -> void:
	var s: Dictionary = stations.get(id, {})
	if s.is_empty() or (absf(float(s["focus"]) - k) < 0.0005 and s.get("lit_seen", null) == s["lit"]):
		return     # unchanged: no light updates
	s["lit_seen"] = s["lit"]
	s["focus"] = k
	(s["light"] as OmniLight3D).light_energy = float(s["base"]) * ((1.0 if s["lit"] else 0.12) + k * 0.9)


## The floor ring under a station (only the nearest one is ever shown).
func set_ring(id: String, a: float) -> void:
	var s: Dictionary = stations.get(id, {})
	if s.is_empty() or absf(float(s["ring_a"]) - a) < 0.002:
		return
	s["ring_a"] = a
	(s["ring"] as MeshInstance3D).visible = a > 0.005
	(s["ring_mat"] as StandardMaterial3D).albedo_color = Color(Gfx.GOLD if s["lit"] else Color(0.6, 0.6, 0.65), a)


func show_hint(on: bool) -> void:
	hint_on = on     # drawn by HideoutWorld on the contracts tag (a 3D arrow fought with the tag)


func animate(delta: float) -> void:
	_t += delta
	if not _holo.is_empty() and _holo["root"].visible:
		_holo["root"].rotation.y = _t * 0.6
		Cute.animate_thief(_holo, delta, _t, false, false, false)
	if _record != null:
		_record.rotation.y -= delta * 3.5
	if _hint != null and _hint.visible:
		_hint.position = hint_target + Vector3(0, 0.08 * sin(_t * 4.0), 0)
		_hint.rotation.y = _t * 1.5
	if not _life.is_empty():
		_animate_cosy()


# ---------------------------------------------------------------- cosy details (render only)

## Small life in the crew's home: a mug on the coffee table steams, three fish potter about
## a lit tank. A handful of draws, all on desktop; the
## browser build gets none (no draws, no per-frame work).
func _cosy() -> void:
	if OS.has_feature("web") or not Art.new_look():
		return
	# mug steam: six soft wisps rising and fading (additive)
	_life["steam"] = _wisps(6, Vector3(3.05, 0.53, 8.55))
	# the fish tank: a walnut stand, a frame, a lit back panel, gravel and weed (one merged mesh)
	var m := PropMesh.new()
	m.push_at(TANK, Vector3(0, PI, 0))
	m.col = WALNUT
	m.box("wood", Vector3(0.62, 0.56, 0.34), Vector3(0, 0.28, 0), 0.015)
	m.col = Color(0.1, 0.11, 0.12)
	m.box("metal", Vector3(0.6, 0.03, 0.3), Vector3(0, 0.575, 0), 0.006)
	m.box("metal", Vector3(0.6, 0.03, 0.3), Vector3(0, 0.95, 0), 0.006)
	for x in [-0.29, 0.29]:
		m.box("metal", Vector3(0.025, 0.36, 0.025), Vector3(x, 0.765, 0.135))
		m.box("metal", Vector3(0.025, 0.36, 0.025), Vector3(x, 0.765, -0.135))
	m.col = Color.WHITE
	m.box("glow:2f9fb0:1.1", Vector3(0.56, 0.34, 0.01), Vector3(0, 0.765, -0.14))
	m.col = Color(0.82, 0.74, 0.55)
	m.box("matte", Vector3(0.56, 0.04, 0.27), Vector3(0, 0.61, 0), 0.01)
	m.col = Color(0.25, 0.6, 0.35)
	for k in 4:
		m.cyl("matte", 0.012, 0.16 + 0.05 * (k % 2), Vector3(-0.2 + k * 0.12, 0.7, -0.08 + 0.03 * (k % 2)), 6)
	m.pop()
	_commit(m, false, "Tank")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Cute.csphere(0.5)
	mm.instance_count = 3
	var fm := StandardMaterial3D.new()
	fm.vertex_color_use_as_albedo = true
	fm.roughness = 0.35
	fm.emission_enabled = true
	fm.emission = Color(0.12, 0.08, 0.04)
	var fish := MultiMeshInstance3D.new()
	fish.multimesh = mm
	fish.material_override = fm
	fish.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fish)
	for i in 3:
		mm.set_instance_color(i, [Color(1.0, 0.5, 0.15), Color(1.0, 0.85, 0.25), Color(0.35, 0.6, 1.0)][i])
	_life["fish"] = fish
	_clock_hand()


const CLOCK_X := 9.25
const CLOCK_Y := 2.4      # the wall clock's bottom edge (PropModels.fit: bottom at the position)


## The wall clock's ticking second hand. PropModels.fit puts the model's *bottom* at its
## position and centres its depth there, so the face centre is half the fitted height up and
## the front is half the depth out (an earlier try sat at the bottom edge, inside the case).
## A thin red hand and a hub just proud of the front, one small mesh, no shadow.
func _clock_hand() -> void:
	var sz := PropModels.fitted("wall_clock", 0.42, "w")
	if sz == Vector3.ZERO:
		return
	var face := Vector3(CLOCK_X, CLOCK_Y + sz.y * 0.5, R.z - 0.05 - sz.z * 0.5)
	var r := minf(sz.x, sz.y) * 0.5
	# a face of our own just proud of the model's (its printed face washes out under the
	# door lamp): a cream dial, twelve ticks, the hour and minute hands at ten past ten
	var f := PropMesh.new()
	f.push_at(face, Vector3(0, PI, 0))
	f.col = Color(0.93, 0.9, 0.82)
	f.cyl("matte", r * 0.84, 0.004, Vector3(0, 0, 0.002), 32, Vector3(PI / 2, 0, 0))
	f.col = Color(0.12, 0.11, 0.1)
	for k in 12:
		var a := k * TAU / 12.0
		var big := k % 3 == 0
		f.box("matte", Vector3(0.006 if big else 0.004, r * (0.14 if big else 0.08), 0.003),
			Vector3(sin(a), cos(a), 0) * r * (0.72 if big else 0.75) + Vector3(0, 0, 0.0055), 0.0, Vector3(0, 0, -a))
	for h in [[r * 0.42, 0.012, 10.17 / 12.0], [r * 0.62, 0.008, 10.0 / 60.0]]:
		var a: float = float(h[2]) * TAU
		f.box("matte", Vector3(float(h[1]), float(h[0]), 0.003), Vector3(sin(a), cos(a), 0) * float(h[0]) * 0.42
			+ Vector3(0, 0, 0.007), 0.0, Vector3(0, 0, -a))
	f.pop()
	_commit(f, false, "ClockFace")
	var piv := Node3D.new()
	piv.position = face + Vector3(0, 0, -0.011)
	add_child(piv)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.7, 0.08, 0.06)
	m.roughness = 0.45
	var pm := PropMesh.new()
	pm.col = Color.WHITE
	pm.box("matte", Vector3(0.009, r * 0.8, 0.004), Vector3(0, r * 0.28, 0))    # the hand (tail and all)
	pm.box("matte", Vector3(0.022, r * 0.16, 0.004), Vector3(0, -r * 0.1, 0))   # its counterweight
	pm.cyl("matte", 0.012, 0.006, Vector3(0, 0, 0), 10, Vector3(PI / 2, 0, 0))
	var mi := MeshInstance3D.new()
	mi.mesh = pm.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piv.add_child(mi)
	_life["clock"] = piv


func _wisps(n: int, at: Vector3) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Cute.csphere(0.5)
	mm.instance_count = n
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	add_child(mi)
	return mi


func _animate_cosy() -> void:
	var steam: MultiMeshInstance3D = _life["steam"]
	var mm := steam.multimesh
	for i in mm.instance_count:
		var u := fmod(_t * 0.32 + float(i) / mm.instance_count, 1.0)
		var p := Vector3(sin(u * 6.0 + i * 1.7) * 0.025, u * 0.3, cos(u * 5.0 + i) * 0.015)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1.0, 1.6, 1.0) * (0.018 + 0.03 * u)), p))
		mm.set_instance_color(i, Color(0.9, 0.9, 0.95) * 0.09 * (1.0 - u) * smoothstep(0.0, 0.2, u))
	var fmm := (_life["fish"] as MultiMeshInstance3D).multimesh
	for i in 3:
		var sp := 0.5 + 0.17 * i
		var a := _t * sp + i * 2.1
		var x := sin(a) * 0.2
		var p := TANK + Vector3(-x, 0.7 + 0.05 * i + 0.02 * sin(_t * 2.3 + i), 0.02 - 0.05 * i)
		var b := Basis.from_scale(Vector3(0.065, 0.032, 0.03))     # a plump little fish swimming along x
		fmm.set_instance_transform(i, Transform3D(b, p))
	if _life.has("clock"):     # one tick a second, with a tiny overshoot as the hand lands
		var sec := floorf(_t)
		var f := _t - sec
		var kick := 0.0 if f > 0.25 else sin(f / 0.25 * PI) * 0.06 * (1.0 - f / 0.25)
		(_life["clock"] as Node3D).rotation.z = (sec + minf(f / 0.08, 1.0) - 1.0 + kick) * TAU / 60.0


# ---------------------------------------------------------------- what the crew owns, in the world

func refresh(prog, game) -> void:
	for n in _dyn_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_dyn_nodes.clear()
	if _dyn != null:
		_dyn.queue_free()
	var m := PropMesh.new()
	_contract_cards(m, game, prog)
	_job_cards(m, game)
	_rack(m, prog)
	_hangers(m, prog)
	_cash(m, prog)
	_trophies(m, game, prog)
	_crew_photos(m, prog, game)
	_dyn = _commit(m, true, "Owned")
	set_locks(prog)


func _dyn_label(text: String, pos: Vector3, yaw: float, size: int, col: Color, font: Font = null, px := 0.0025) -> Label3D:
	var l := _label(text, pos, yaw, size, col, font, px)
	_dyn_nodes.append(l)
	return l


## Pinned cards, one per contract you can take (the selected one has a red pin and string).
func _contract_cards(m: PropMesh, game, prog) -> void:
	var jobs: Array = game.job_choices()
	var sel := clampi(int(prog.hideout.sel[0]), 0, maxi(jobs.size() - 1, 0)) if prog.hideout != null else 0
	var n := mini(jobs.size(), 6)
	for i in n:
		var c := Vector3(5.45 + (i % 3) * 0.75, 1.82 - (i / 3) * 0.56, 0.06)
		var rot := sin(i * 2.3) * 0.05
		m.col = PAPER if i != sel else Color(1.0, 0.95, 0.75)
		m.box("matte", Vector3(0.62, 0.44, 0.004), c, 0.0, Vector3(0, 0, rot))
		var job: int = jobs[i]
		var tier := LevelGen.tier_of(job) if LevelGen.is_dealt(job) else -1
		m.col = [Color(0.45, 0.7, 0.45), Color(0.4, 0.6, 0.85), Color(0.85, 0.6, 0.3), Color(0.85, 0.3, 0.3), Color(0.6, 0.4, 0.8)][clampi(tier + 1, 0, 4)]
		m.box("matte", Vector3(0.62, 0.07, 0.005), c + Vector3(0, 0.185, 0.001), 0.0, Vector3(0, 0, rot))
		m.col = Color(0.85, 0.15, 0.12) if i == sel else Color(0.2, 0.45, 0.85)
		m.sphere("gloss", 0.018, c + Vector3(0, 0.2, 0.02), 8, 5)
		var name: String = game.job_label(job) if tier >= 0 else "TRAINING"
		_dyn_label(name, c + Vector3(0, 0.07, 0.006), 0.0, 36, Color(0.12, 0.1, 0.08), _font, 0.0022)
		var sub := "HEIST %d" % (job + 1) if tier < 0 else String(LevelGen.tier_info(tier)["name"]).capitalize()
		_dyn_label(sub, c + Vector3(0, -0.07, 0.006), 0.0, 24, Color(0.25, 0.22, 0.2), _font_b, 0.0022)
	if n > 0:
		# red string from the selected card to the map pin
		var a := Vector3(5.45 + (sel % 3) * 0.75, 2.02 - (sel / 3) * 0.56, 0.08)
		m.col = Color(0.8, 0.1, 0.1)
		m.tube("matte", a, Vector3(6.95, 1.1, 0.08), 0.004, 4)


func _job_cards(m: PropMesh, game) -> void:
	var cols := ["DAILY", "WEEKLY", "SPREE"]
	for k in 3:
		var x := 9.8 + (k - 1) * 0.58
		_dyn_label(cols[k], Vector3(x, 2.0, 0.06), 0.0, 34, Color(0.92, 0.92, 0.86), _font, 0.0022)
		m.col = [Color(0.98, 0.9, 0.55), Color(0.65, 0.85, 0.98), Color(0.98, 0.6, 0.55)][k]
		m.box("matte", Vector3(0.38, 0.28, 0.004), Vector3(x, 1.65, 0.058), 0.0, Vector3(0, 0, sin(k * 1.9) * 0.06))
		m.col = Color(0.85, 0.85, 0.8)
		for r in 3:
			m.box("matte", Vector3(0.3 - r * 0.06, 0.012, 0.002), Vector3(x - r * 0.03, 1.3 - r * 0.08, 0.055))


## The armory pegboard: every gadget you own hangs on it (stock shows up to three),
## the rest are chalk outlines.
func _rack(m: PropMesh, prog) -> void:
	var ids: Array = []
	for id in Gadgets.IDS:
		if id != "" and not Progression.item(id).is_empty() and bool(Progression.item(id).get("mvp", false)):
			ids.append(id)
	for i in ids.size():
		var id: String = ids[i]
		var row := i / 5
		var col := i % 5
		var z := 3.0 - 0.8 + col * 0.4
		var y := 2.05 - row * 0.32
		var n := mini(int(prog.stock.get(id, 0)), 3)
		if prog.owned.has(id):
			n = maxi(n, 1)
		m.col = Color(0.7, 0.7, 0.72)
		m.tube("metal", Vector3(0.03, y + 0.1, z), Vector3(0.1, y + 0.12, z), 0.006, 5)
		if n == 0:
			m.col = Color(0.92, 0.9, 0.82)
			m.panel("matte", 0.16, 0.16, Vector3(0.033, y, z), Vector3(0, PI / 2.0, 0))
			m.col = Color(0.58, 0.48, 0.34)
			m.panel("matte", 0.14, 0.14, Vector3(0.034, y, z), Vector3(0, PI / 2.0, 0))
			continue
		for k in n:
			var mi := GadgetModels.node(id)
			if mi == null or mi.mesh == null:
				continue
			mi.scale = Vector3.ONE * 1.7
			mi.position = Vector3(0.11 + k * 0.03, y - 0.04 + k * 0.012, z + (k - (n - 1) / 2.0) * 0.06)
			mi.rotation = Vector3(0, PI / 2.0 + 0.3, 0)
			add_child(mi)
			_dyn_nodes.append(mi)
	# owned workshop tools sit on the bench
	var tools: Array = []
	for it in Progression.items_in("tool"):
		if prog.owned.has(it["id"]):
			tools.append(it["id"])
	for i in mini(tools.size(), 5):
		m.col = [Color(0.8, 0.3, 0.2), Color(0.25, 0.5, 0.8), Color(0.85, 0.7, 0.25), Color(0.3, 0.7, 0.45), Color(0.6, 0.4, 0.8)][i]
		m.box("paint", Vector3(0.16, 0.06, 0.1), Vector3(0.35 + (i % 2) * 0.25, 0.85, 5.75 + i * 0.22), 0.01, Vector3(0, i * 0.4, 0))
		m.col = Color(0.75, 0.75, 0.78)
		m.tube("metal", Vector3(0.35 + (i % 2) * 0.25, 0.86, 5.75 + i * 0.22), Vector3(0.5 + (i % 2) * 0.25, 0.86, 5.8 + i * 0.22), 0.008, 5)


## The wardrobe rail: every look you've bought (or earned) hangs on it.
func _hangers(m: PropMesh, prog) -> void:
	var owned: Array = []
	for it in Cosmetics.for_sale():
		if prog.wardrobe.has(it["id"]):
			owned.append(it)
	for k in prog.wardrobe.keys():
		var it := Cosmetics.item(k)
		if not it.is_empty() and not owned.has(it):
			owned.append(it)
	var n := mini(owned.size(), 12)
	for i in n:
		var it: Dictionary = owned[i]
		var x := 5.7 + i * (1.1 / maxf(n - 1, 1)) if n > 1 else 6.25
		var c: Color = it.get("col", Color(0, 0, 0, 0))
		if c.a <= 0.0:
			c = Gfx.PLAYER[prog.my_seat()]
		m.col = Color(0.75, 0.75, 0.78)
		m.torus("metal", 0.02, 0.004, Vector3(x, 1.57, 10.62), 10, 4, Vector3(PI / 2.0, PI / 2.0, 0))
		m.tube("metal", Vector3(x - 0.13, 1.47, 10.62), Vector3(x + 0.13, 1.47, 10.62), 0.005, 4)
		m.col = c
		match it["slot"]:
			"hat":
				m.sphere("fabric", 0.09, Vector3(x, 1.38, 10.62), 12, 6, Color(-1, 0, 0), Vector3(1, 0.8, 1))
			"back":
				m.box("leather", Vector3(0.2, 0.26, 0.08), Vector3(x, 1.32, 10.62), 0.03)
			_:
				m.lathe("fabric", [Vector2(0.07, 1.46), Vector2(0.13, 1.4), Vector2(0.14, 1.12), Vector2(0.12, 1.08)], Vector3(x, 0, 10.62), 14, 50.0,
					Vector3.ZERO, true)
	if n == 0:
		_dyn_label("BUY LOOKS TO FILL THE RAIL", Vector3(6.25, 1.25, 10.56), PI, 26, Color(1, 1, 1, 0.45), _font_b)


## The Crew Fund as a cash stack on the planning table (more bundles as it grows).
func _cash(m: PropMesh, prog) -> void:
	var n := clampi(int(prog.crew_fund / 250), 1, 36)
	for i in n:
		var layer := i / 6
		var k := i % 6
		var p := Vector3(8.95 + (k % 2) * 0.17, 0.77 + layer * 0.045, 4.4 + (k / 2) * 0.1)
		m.col = Color(0.5, 0.66, 0.42)
		m.box("matte", Vector3(0.16, 0.04, 0.075), p, 0.004, Vector3(0, sin(i * 1.3) * 0.08, 0))
		m.col = Color(0.95, 0.9, 0.75)
		m.box("matte", Vector3(0.03, 0.042, 0.077), p, 0.0, Vector3(0, sin(i * 1.3) * 0.08, 0))
	_dyn_label(Progression.money(prog.crew_fund), Vector3(9.05, 0.78, 5.0), 0.0, 30, Color(0.95, 0.85, 0.55), _font, 0.0022) \
		.rotation = Vector3(-PI / 2.0 + 0.0, 0, 0)


## The trophy shelf (trophies.gd): a slot per trophy, five on each shelf and four on the
## cabinet; an earned one stands on a little brass plaque, a locked one is a faint frosted
## outline of the same shape.
func _trophies(m: PropMesh, _game, prog) -> void:
	var n := 0
	for i in Trophies.LIST.size():
		var id: String = Trophies.LIST[i]["id"]
		var got: bool = prog.trophies.has(id)
		n += 1 if got else 0
		var p := trophy_slot(i)
		m.col = Color(0.86, 0.66, 0.32) if got else Color(0.5, 0.45, 0.4, 1.0)
		m.box("gilt" if got else "matte", Vector3(0.13, 0.022, 0.004), p + Vector3(0, 0.03, -0.14), 0.0, Vector3(-0.2, 0, 0))
		Trophies.build(m, id, p, not got, 1.35)
	var tag := "TROPHIES  %d / %d" % [n, Trophies.LIST.size()]
	_dyn_label(tag, Vector3(10.3, 2.2, R.z - 0.02), PI, 28, Color(0.95, 0.85, 0.55), _font_b, 0.0022)


## Where trophy slot i stands (its base), world space.
static func trophy_slot(i: int) -> Vector3:
	var row := i / 5
	var k := i % 5
	var y: float = SHELF_Y[1] if row == 0 else (SHELF_Y[0] if row == 1 else 0.75)
	var per := 5 if row < 2 else clampi(Trophies.LIST.size() - 10, 1, 5)
	return Vector3(10.3 - (k - (per - 1) / 2.0) * 0.36, y, R.z - 0.2)     # (seen from the room, +X is on the left)


## The crew board: a photo per crew member (online: everyone in the crew), perk badges.
func _crew_photos(m: PropMesh, prog, game) -> void:
	var seats: Array = game.net.occupied() if game.net.active else ["A"]
	var x0 := R.x - 0.06
	for i in seats.size():
		var s: String = seats[i]
		var z := 5.6 - 0.6 + i * 0.4
		m.col = PAPER
		m.box("matte", Vector3(0.004, 0.36, 0.3), Vector3(x0, 1.75, z), 0.0, Vector3(sin(i * 1.7) * 0.06, 0, 0))
		m.col = Gfx.PLAYER[s]
		m.box("matte", Vector3(0.005, 0.26, 0.26), Vector3(x0 - 0.001, 1.79, z))
		m.col = Color(0.98, 0.96, 0.9)
		m.sphere("matte", 0.07, Vector3(x0 - 0.004, 1.76, z), 10, 6, Color(-1, 0, 0), Vector3(0.1, 1.2, 1.0))
		var nm: String = game.net.seat_name[Gfx.SEATS.find(s)] if game.net.active else "YOU"
		_dyn_label(nm.to_upper().left(10), Vector3(x0 - 0.006, 1.6, z), -PI / 2.0, 22, Color(0.15, 0.12, 0.1), _font_b, 0.002)
	var nperk: int = prog.perks.size()
	for k in mini(nperk, 8):
		m.col = [Color(0.85, 0.3, 0.25), Color(0.3, 0.6, 0.85), Color(0.95, 0.75, 0.3), Color(0.35, 0.75, 0.45)][k % 4]
		m.cyl("gloss", 0.045, 0.01, Vector3(x0, 1.18, 5.6 - 0.6 + k * 0.17), 16, Vector3(0, 0, PI / 2.0))
	if nperk == 0:
		_dyn_label("PERK POINTS WAITING", Vector3(x0 - 0.006, 1.18, 5.6), -PI / 2.0, 24, Color(0.15, 0.12, 0.1, 0.7), _font_b, 0.0022)
