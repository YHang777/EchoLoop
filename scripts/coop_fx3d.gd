class_name CoopFx3D
extends Node3D
## Two-person actions and co-op moments in the 3D view (presentation only: it reads the sim
## and never writes it; tests/sim_hash_test.gd checks the simulation didn't move).
##   Ledges (Boost): the waist-high wall a crewmate (or an echo) crouches by so another can
##     vault over, with painted hand-up footprints on the low side and a soft glow on the
##     cap while someone crouches there.
##   Rescue rings: on the floor round a crewmate held in cuffs (co-op), a red ring that runs
##     down with the time they have left and a green one that fills while someone frees them.

const RING_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
instance uniform float left = 1.0;      // the held-in-cuffs clock, 1 -> 0
instance uniform float rescue = 0.0;    // the rescue, 0 -> 1
instance uniform float pulse = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float ang = fract(atan(p.x, -p.y) / 6.2831853 + 1.0);     // 0 at the top, clockwise
	float aa = fwidth(d) * 1.5;
	float outer = smoothstep(0.80 - aa, 0.80, d) * (1.0 - smoothstep(0.96, 0.96 + aa, d));
	float inner = smoothstep(0.60 - aa, 0.60, d) * (1.0 - smoothstep(0.72, 0.72 + aa, d));
	float dash = step(0.18, fract(ang * 24.0));
	vec3 red = mix(vec3(1.0, 0.32, 0.36), vec3(1.0, 0.75, 0.7), pulse);
	float on_t = step(ang, left);
	float a_out = outer * (on_t * (0.85 + 0.15 * pulse) + (1.0 - on_t) * 0.12) * dash;
	float a_in = inner * step(ang, rescue) * 0.95;
	ALBEDO = mix(red, vec3(0.45, 1.0, 0.6), step(0.001, a_in) * step(a_out, a_in));
	ALPHA = max(a_out, a_in);
}
"""

var heist                       # Heist3D
var game
var level: Level
var _ledges: Array = []         # {v (the sim's vent dict), cap (MeshInstance3D), glow (StandardMaterial3D)}
var _t := 0.0
var _rings: Array = []          # pool of floor rings round caught crewmates (MeshInstance3D)
var _ring_mat: ShaderMaterial


func setup(h) -> void:
	heist = h
	game = h.game
	level = h.level
	_build_ledges()


func update(delta: float, _playing: bool) -> void:
	_t += delta
	_update_rings()
	for l in _ledges:
		var v: Dictionary = l["v"]
		var on: bool = int(v["brace"]) >= level.tick - 2
		var m: StandardMaterial3D = l["glow"]
		var want := 2.6 + 0.8 * sin(_t * 6.0) if on else 0.35 + 0.25 * sin(_t * 2.0)
		m.emission_energy_multiplier = lerpf(m.emission_energy_multiplier, want, minf(1.0, delta * 10.0))


# ---------------------------------------------------------------- rescue rings

func _ring(i: int) -> MeshInstance3D:
	while _rings.size() <= i:
		if _ring_mat == null:
			var sh := Shader.new()
			sh.code = RING_SHADER
			_ring_mat = ShaderMaterial.new()
			_ring_mat.shader = sh
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(1.9, 1.9)
		mi.mesh = pm
		mi.material_override = _ring_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_rings.append(mi)
	return _rings[i]


func _update_rings() -> void:
	var n := 0
	if level.coop_rescue():
		for a: Actor in level._actors:
			if not a.cuffed:
				continue
			var left := level.cuff_ticks(a)
			var rk := level.rescue_progress(a)
			if left < 0 and rk <= 0.0:
				continue
			var mi := _ring(n)
			n += 1
			mi.visible = true
			mi.position = Heist3D.p3(a.position, 0.03)
			var k := clampf(left / (Level.CUFF_HOLD_S * 60.0), 0.0, 1.0) if left >= 0 else 1.0
			mi.set_instance_shader_parameter("left", k)
			mi.set_instance_shader_parameter("rescue", rk)
			mi.set_instance_shader_parameter("pulse", 0.5 + 0.5 * sin(_t * (10.0 if left >= 0 and left < 240 else 4.0)))
	for i in range(n, _rings.size()):
		(_rings[i] as MeshInstance3D).visible = false


# ---------------------------------------------------------------- ledges

## A low brick wall the height of a crewmate's shoulders (0.95 m), a rounded cap, and two
## painted footprints with a little chevron on the floor of the low side ("boost here").
func _build_ledges() -> void:
	for v in level.vents:
		if not v.get("ledge", false):
			continue
		var root := Node3D.new()
		root.position = Heist3D.c3(v["cell"])
		var d: Vector2i = v["dir"]
		root.rotation.y = atan2(float(-d.x), float(-d.y))     # local +Z faces the low side
		add_child(root)
		var wall: Material = heist._wall_mat if heist._wall_mat != null else Cute.toon(Color(0.6, 0.45, 0.36))
		heist._add(PropLib.bevel_box(Vector3(2.0, 0.92, 1.9)), wall, root, Vector3(0, 0.46, 0))
		var cap_col := Color(0.86, 0.78, 0.66)
		var cap: MeshInstance3D = heist._add(PropLib.bevel_box(Vector3(2.04, 0.1, 2.0)), Cute.toon(cap_col, Color.WHITE, 0.0, 0.45), root, Vector3(0, 0.97, 0))
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# a glowing strip along the cap's low-side edge: lit while someone crouches for a boost
		var glow := StandardMaterial3D.new()
		glow.albedo_color = Gfx.GOLD.darkened(0.3)
		glow.emission_enabled = true
		glow.emission = Gfx.GOLD
		glow.emission_energy_multiplier = 0.4
		heist._add(PropLib.bevel_box(Vector3(1.7, 0.035, 0.06)), glow, root, Vector3(0, 1.03, 0.97))
		# painted footprints + chevron on the floor in front (the low side)
		var paint := Cute.toon(Color(1.0, 0.86, 0.42), Color.WHITE, 0.0, 0.2)
		for side in [-1.0, 1.0]:
			var foot: MeshInstance3D = heist._add(Cute.cyl(0.09, 0.01), paint, root, Vector3(0.2 * side, 0.006, 1.55), Vector3(1.0, 1.0, 1.8))
			foot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for k in 2:
			var ch: MeshInstance3D = heist._add(PropLib.bevel_box(Vector3(0.36, 0.008, 0.06)), paint, root, Vector3(-0.12, 0.006, 1.2 - k * 0.0), Vector3.ONE)
			ch.rotation.y = 0.6 if k == 0 else -0.6
			ch.position.x = -0.12 if k == 0 else 0.12
			ch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ledges.append({"v": v, "cap": cap, "glow": glow})
		var vd: Dictionary = v
		heist._hint(heist, root.position + Vector3(0, 1.9, 0), Color(1.0, 0.9, 0.6), func():
			if game != null and game.fog != null and game.fog.hidden(vd["cell"]):
				return ""
			var use := GameSettings.inst().hint("p1_use")
			return "BOOST: one crouches (hold %s), one vaults (%s)" % [use, use])
