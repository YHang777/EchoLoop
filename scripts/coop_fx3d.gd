class_name CoopFx3D
extends Node3D
## Two-person actions and co-op moments in the 3D view (presentation only: it reads the sim
## and never writes it; tests/sim_hash_test.gd checks the simulation didn't move).
##   Ledges (Boost): the waist-high wall a crewmate (or an echo) crouches by so another can
##     vault over, with painted hand-up footprints on the low side and a soft glow on the
##     cap while someone crouches there.

var heist                       # Heist3D
var game
var level: Level
var _ledges: Array = []         # {v (the sim's vent dict), cap (MeshInstance3D), glow (StandardMaterial3D)}
var _t := 0.0


func setup(h) -> void:
	heist = h
	game = h.game
	level = h.level
	_build_ledges()


func update(delta: float, _playing: bool) -> void:
	_t += delta
	for l in _ledges:
		var v: Dictionary = l["v"]
		var on: bool = int(v["brace"]) >= level.tick - 2
		var m: StandardMaterial3D = l["glow"]
		var want := 2.6 + 0.8 * sin(_t * 6.0) if on else 0.35 + 0.25 * sin(_t * 2.0)
		m.emission_energy_multiplier = lerpf(m.emission_energy_multiplier, want, minf(1.0, delta * 10.0))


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
