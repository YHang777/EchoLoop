class_name StealthFx
extends Node3D
## Stealth readability (presentation only: reads the sim, never writes it).
##   Noise rings: a faint ring sweeps out over the floor while someone sprints (and when
##     something clatters down), out to exactly the radius the guards hear it from: the
##     sprint's Level.SPRINT_NOISE (shortened by Soft Step / Soft Soles through
##     Gear.noise_range, as Level._sprint_heard does), the clatter's smart-guard "hear". The
##     inner, faintly filled part is SPRINT_WALL: heard there even through a wall.
##   Cone fill: a suspicious guard's (or camera's) vision cone fills from the eye outwards as
##     its suspicion grows, in the colour of its "?" -> "?!" -> "!" sign (sign_color), full
##     and red once it raises the alarm.
##   Floors: footstep dust and footstep sounds by what is underfoot: carpet, metal (vents,
##     the vault's tread plate), tile (marble), wood, concrete. Dust is desktop only.

const RING_LIFE := 0.95        # s
const RING_GROW := 0.6         # s for the wave to reach the hearing edge
const SPRINT_EVERY := 0.55     # s between two sprint rings of one body
const RING_N := 10             # rings at once (the browser / phones: RING_N_LITE)
const RING_N_LITE := 4
const RING_VIEW := 30.0        # m: rings further than this from the camera are skipped
const FILL_N := 20             # segments of a cone fill
const DUST_VIEW := 16.0        # m: footstep dust only this close to the camera

const RING_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
instance uniform vec4 ring_col : source_color = vec4(1.0);
instance uniform float prog = 0.0;     // the wave's radius / the hearing radius
instance uniform float alpha = 1.0;
instance uniform float inner = 0.5;    // heard even through walls inside this fraction
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float aa = fwidth(d) * 1.5;
	float wave = 1.0 - smoothstep(0.0, aa + 0.022, abs(d - prog));
	wave *= step(d, prog + 0.05);
	float ang = atan(p.y, p.x);
	float dash = step(0.0, sin(ang * 40.0));
	float edge = (1.0 - smoothstep(0.0, aa + 0.008, abs(d - 0.985))) * dash * smoothstep(0.6, 1.0, prog);
	float fill = step(d, min(prog, inner)) * 0.13;
	float a = max(max(wave * 0.85, edge * 0.7), fill) * alpha * step(d, 1.0);
	ALBEDO = ring_col.rgb;
	ALPHA = a * ring_col.a;
}
"""

const STEP_SOUND := {"carpet": "step_carpet", "metal": "step_metal", "tile": "step_marble", "wood": "step_wood",
	"concrete": "step_concrete"}
const FLOOR_OF := {"bank": "tile", "casino": "tile", "museum": "wood", "docks": "wood"}
const CARPET_OF := {"bank": "carpet", "casino": "carpet", "museum": "carpet", "docks": "concrete"}
const DUST_COL := {"carpet": Color(0.46, 0.32, 0.3), "wood": Color(0.44, 0.32, 0.18), "tile": Color(0.38, 0.4, 0.46),
	"metal": Color(0.6, 0.42, 0.2), "concrete": Color(0.36, 0.36, 0.37)}     # (additive puffs)

var heist
var game
var level: Level
var rings: Array = []          # {mi, born, r (px), col}
var _ring_mat: ShaderMaterial
var _plane: PlaneMesh
var _sprint_t := {}            # actor instance id -> s since its last sprint ring
var _noise_tick := -1
var _fill: MeshInstance3D
var _fill_mesh: ArrayMesh
var _fill_tick := -1
var _fill_sig := ""
var _vault := {}
var _steps := {}               # char id -> last step phase
var _t := 0.0
var lite := false


func setup(h) -> void:
	heist = h
	game = h.game
	level = h.level
	name = "StealthFx"
	lite = h.web_lite
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = _make_shader()
	_plane = PlaneMesh.new()
	_plane.size = Vector2(2, 2)
	_fill_mesh = ArrayMesh.new()
	_fill = MeshInstance3D.new()
	_fill.mesh = _fill_mesh
	_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.vertex_color_use_as_albedo = true
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_fill.material_override = fm
	add_child(_fill)
	for c in h._vault_cells():
		_vault[c] = true


static var _shader: Shader


static func _make_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = RING_SHADER
	return _shader


func update(delta: float, playing: bool) -> void:
	_t += delta
	if level == null:
		return
	if playing and game != null and game.state == game.State.PLAYING:
		_sprint_rings(delta)
		_noise_rings()
	_update_rings()
	_update_fill()
	if not lite:
		_footsteps()


# ---------------------------------------------------------------- noise rings

## How far a guard hears this body sprint right now (px), 0 if it makes no sprint noise.
## The same rules as Level._sprint_heard (a guard's own longer "hear" aside).
static func sprint_radius(lv: Level, a: Actor) -> float:
	if a == null or not a.sprinting or a.cuffed or a.climb != 0 or lv.crawl.has(a.cell()):
		return 0.0
	if a.is_ghost and lv.gear and lv.gear.has_x(a.player, Gear.X_WHISPER):
		return 0.0
	var base := Level.SPRINT_NOISE
	return lv.gear.noise_range(a, base) if lv.gear else base


## How far a smart guard hears a clatter (an item landing, a crate dropped), px.
static func clatter_radius(lv: Level) -> float:
	var r := 0.0
	for g in lv.guards:
		if bool(g.get("smart", false)):
			r = maxf(r, float(g.get("hear", 0.0)))
	return r if r > 0.0 else Level.HEAR_TILES * Level.TILE


func _sprint_rings(delta: float) -> void:
	for a in game.ghosts + game.lives:
		if a == null or not is_instance_valid(a) or a.cop or RushPvp.hidden(game.local_view().actor, a):
			continue      # (the Rush: a ring through the wall would tell the other side where they are)
		var id: int = a.get_instance_id()
		var r := sprint_radius(level, a) if a.walking else 0.0
		if r <= 0.0:
			_sprint_t.erase(id)
			continue
		var t: float = float(_sprint_t.get(id, SPRINT_EVERY)) + delta
		if t >= SPRINT_EVERY:
			t = 0.0
			var col: Color = a.color.lerp(Color.WHITE, 0.45)
			spawn_ring(heist.render_pos(a), r, Color(col, 0.38 if a.is_ghost else 0.6), Level.SPRINT_WALL / Level.SPRINT_NOISE)
		_sprint_t[id] = t


func _noise_rings() -> void:
	if level.tick == _noise_tick:
		return
	_noise_tick = level.tick
	for p in level.noises:
		spawn_ring(p, clatter_radius(level), Color(Gfx.NOISE, 0.6), 0.0)     # (Palette: colour-blind modes)


## A ring at sim position `pos` sweeping out to `r_px`. Returns the ring (or {} if skipped).
func spawn_ring(pos: Vector2, r_px: float, col: Color, inner: float) -> Dictionary:
	if r_px <= 0.0:
		return {}
	var wp := Heist3D.p3(pos, 0.035)
	if heist.view_pos.y < 50.0 and wp.distance_to(heist.view_pos) > RING_VIEW + r_px * Heist3D.S:
		return {}
	var cap := RING_N_LITE if lite else RING_N
	while rings.size() >= cap:
		var old: Dictionary = rings.pop_front()
		if is_instance_valid(old["mi"]):
			old["mi"].queue_free()
	var mi := MeshInstance3D.new()
	mi.mesh = _plane
	mi.material_override = _ring_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = wp
	var m := r_px * Heist3D.S
	mi.scale = Vector3(m, 1.0, m)
	mi.set_instance_shader_parameter("ring_col", col)
	mi.set_instance_shader_parameter("inner", inner)
	mi.set_instance_shader_parameter("prog", 0.0)
	add_child(mi)
	var ring := {"mi": mi, "born": _t, "r": r_px, "col": col}
	rings.append(ring)
	return ring


## The ring's world radius in metres (its mesh is a 2 x 2 m plane scaled by this).
static func ring_metres(ring: Dictionary) -> float:
	return (ring["mi"] as Node3D).scale.x


func _update_rings() -> void:
	for ring in rings.duplicate():
		var age := _t - float(ring["born"])
		var mi: MeshInstance3D = ring["mi"]
		if age >= RING_LIFE or not is_instance_valid(mi):
			if is_instance_valid(mi):
				mi.queue_free()
			rings.erase(ring)
			continue
		var u := clampf(age / RING_GROW, 0.0, 1.0)
		mi.set_instance_shader_parameter("prog", 1.0 - (1.0 - u) * (1.0 - u))
		mi.set_instance_shader_parameter("alpha", 1.0 - smoothstep(RING_GROW * 0.9, RING_LIFE, age))


# ---------------------------------------------------------------- cone fill

## The colour of a guard's sign at this suspicion: a gold "?" warming to orange, then red
## towards "?!" and the alarm's "!" (Heist3D._set_alert_sign uses this too).
static func sign_color(sus: float, alarm: bool) -> Color:
	if alarm:
		return Gfx.DANGER
	return Gfx.GOLD.lerp(Gfx.WARN, smoothstep(0.0, 0.5, sus)).lerp(Gfx.DANGER, smoothstep(0.5, 1.0, sus))


## How full a cone is: its suspicion, or full once the alarm is up.
static func fill_k(sus: float, alarm: bool) -> float:
	return 1.0 if alarm else clampf(sus, 0.0, 1.0)


func _fill_keys() -> Array:
	var out: Array = []
	for gi in level.guards.size():
		var g: Dictionary = level.guards[gi]
		if not GuardTypes.can_see(level, g):
			continue
		var k := fill_k(float(g.get("sus", 0.0)), level.alarm)
		if k > 0.02:
			out.append([gi, k, float(g.get("sus", 0.0))])
	for ci in level.cams.size():
		var c: Dictionary = level.cams[ci]
		if not c["on"]:
			continue
		var k := fill_k(float(c.get("sus", 0.0)), level.alarm)
		if k > 0.02:
			out.append([-1 - ci, k, float(c.get("sus", 0.0))])
	return out


func _update_fill() -> void:
	if level.tick == _fill_tick:
		return
	_fill_tick = level.tick
	var keys := _fill_keys()
	var sig := str(keys)
	if keys.is_empty():
		if _fill_sig != "":
			_fill_mesh.clear_surfaces()
			_fill_sig = ""
		return
	_fill_sig = sig
	var vs := PackedVector3Array()
	var cs := PackedColorArray()
	for e in keys:
		var cone: Array = heist._cone_params(int(e[0]))
		var eye: Vector2 = cone[0]
		if not heist._on_screen(Heist3D.p3(eye), float(cone[3]) * Heist3D.S + 0.5):
			continue
		_fill_verts(vs, cs, cone, float(e[1]), sign_color(float(e[2]), level.alarm))
	_fill_mesh.clear_surfaces()
	if vs.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vs
	arrays[Mesh.ARRAY_COLOR] = cs
	_fill_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## The filled part of one cone: out to `k` of its range (never through a wall), a soft body
## and a brighter leading edge.
func _fill_verts(vs: PackedVector3Array, cs: PackedColorArray, cone: Array, k: float, col: Color) -> void:
	var eye: Vector2 = cone[0]
	var ang: float = cone[1]
	var fov: float = cone[2]
	var rng: float = cone[3]
	var reach := rng * k
	var y := 0.045
	var e3 := Heist3D.p3(eye, y)
	var body := Color(col, 0.26 + 0.16 * k)
	var rim := Color(col.lerp(Color.WHITE, 0.2), 0.7 + 0.25 * k)
	var a0 := ang - fov / 2.0
	var pts: Array = []
	for i in FILL_N + 1:
		var a := a0 + fov * i / FILL_N
		var l := minf(heist.sight_ray(eye, a, rng), reach)
		pts.append([Vector2.from_angle(a), l])
	const EDGE := 5.0      # px: the leading edge's width
	for i in FILL_N:
		var d0: Vector2 = pts[i][0]
		var d1: Vector2 = pts[i + 1][0]
		var l0: float = pts[i][1]
		var l1: float = pts[i + 1][1]
		var o0 := Heist3D.p3(eye + d0 * maxf(l0 - EDGE, 0.0), y)
		var o1 := Heist3D.p3(eye + d1 * maxf(l1 - EDGE, 0.0), y)
		vs.append_array([e3, o0, o1])
		cs.append_array([body, body, body])
		# the edge only where the fill stops short of a wall (that's where it is still growing)
		var r0 := rim if l0 >= reach - 0.5 else Color(rim, 0.0)
		var r1 := rim if l1 >= reach - 0.5 else Color(rim, 0.0)
		var p0 := Heist3D.p3(eye + d0 * l0, y)
		var p1 := Heist3D.p3(eye + d1 * l1, y)
		vs.append_array([o0, p0, p1, o0, p1, o1])
		cs.append_array([body, r0, r1, body, r1, body])


# ---------------------------------------------------------------- floors

## What is underfoot in a cell: "carpet", "metal", "tile", "wood" or "concrete".
func floor_kind(c: Vector2i) -> String:
	if level.crawl.has(c) or _vault.has(c):
		return "metal"
	var tn := String(level.def.get("theme", "bank"))
	if _carpet(c):
		return CARPET_OF.get(tn, "carpet")
	return FLOOR_OF.get(tn, "tile")


## Heist3D._build_geometry's carpet rule: a floor cell with floor all round it.
func _carpet(c: Vector2i) -> bool:
	if level.tile_at(c) != Level.FLOOR:
		return false
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if level.tile_at(c + Vector2i(dx, dy)) != Level.FLOOR:
				return false
	return true


## The footstep sound for a sim position (Sfx resolves the local player's "step" with it).
func step_sound(pos: Vector2) -> String:
	return STEP_SOUND[floor_kind(Level.cell_of(pos))]


## A small puff at each walking footstep, tinted by the floor (sprints keep their own dust
## ring, Heist3D._crew_edges). Desktop only; heist.puff is a no-op on Particle density Low.
func _footsteps() -> void:
	if float(load("res://scripts/hud_fx.gd").density()) <= 0.0:     # (by path: scripts/web_loader.gd)
		return
	for id in heist._chars:
		var c: Dictionary = heist._chars[id]
		var a = c.get("actor")
		if a == null or not is_instance_valid(a) or RushPvp.hidden(game.local_view().actor, a) or not a.walking or a.sprinting or a.climb != 0:
			_steps.erase(id)
			continue
		var root: Node3D = c["root"]
		if not root.visible or root.position.distance_to(heist.view_pos) > DUST_VIEW:
			continue
		var ph := int(floor(float(c.get("phase", 0.0)) / PI))
		if ph != int(_steps.get(id, ph)):
			var kind := floor_kind(Level.cell_of(a.position))
			var col: Color = DUST_COL[kind] if not a.is_ghost else Color(Gfx.GHOST_TINT * 0.22, 1.0)
			var side := root.basis.x * (0.13 if ph % 2 == 0 else -0.13)
			var at := root.position + root.basis.z * 0.12 + side + Vector3(0, 0.04, 0)
			var h := fposmod(sin(float(ph) * 12.9898 + float(id % 97)) * 43758.5453, 1.0)    # (no global RNG: never touch the sim's)
			var up := 0.22 if kind != "metal" else 0.5
			var sz := 0.09 if kind != "carpet" else 0.11
			heist.puff(at, Vector3((h - 0.5) * 0.5, up, (0.5 - h) * 0.4), col, sz, 0.55)
			heist.puff(at + side * 0.4, Vector3((0.5 - h) * 0.4, up * 0.7, (h - 0.5) * 0.5), col * 0.8, sz * 0.75, 0.45)
			if kind == "metal" and h > 0.6:      # a glint off the tread plate
				heist.puff(at + Vector3(0, 0.05, 0), Vector3(0, 0.7, 0), Color(0.5, 0.4, 0.25), 0.03, 0.25)
		_steps[id] = ph
