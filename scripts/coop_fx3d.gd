class_name CoopFx3D
extends Node3D
## Two-person actions and co-op moments in the 3D view (presentation only: it reads the sim
## and never writes it; tests/sim_hash_test.gd checks the simulation didn't move).
##   Ledges (Boost): the waist-high wall a crewmate (or an echo) crouches by so another can
##     vault over, with painted hand-up footprints on the low side and a soft glow on the
##     cap while someone crouches there.
##   Rescue rings: on the floor round a crewmate held in cuffs (co-op), a red ring that runs
##     down with the time they have left and a green one that fills while someone frees them.
##   Echo combos: where a combo lands, a burst of little gold stars and hearts pops out and a
##     bouncy "ECHO COMBO!" floats up (desktop and phones alike: a handful of meshes, 1.2 s).
##   Evidence marks (guards/guard_smarts.gd): where a guard found an open door, an empty case or
##     a colleague out cold, an amber "?" bobs over it and an amber ring lies on the floor for
##     8 s, then they fade.
##   Throw arc: while you carry something, a faint dotted arc (Level.throw_path, the sim's
##     own flight) to where it would come down, and a ring there; mint and a name when a
##     crewmate or an echo stands in its way to catch it.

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
const ARC_DOTS := 14
var _arc: Node3D                # the throw arc: dots + a landing ring + "B catches"
var _arc_dots: Array = []
var _arc_ring: MeshInstance3D
var _arc_mat: StandardMaterial3D
var _arc_label: Label3D
var _arc_k := 0.0               # fades in after you've held something a moment
var _combo_n := 0               # level.combos already shown this loop
var _bursts: Array = []         # {root, parts: [[node, velocity]], label, born}
const BURST_S := 1.25
var _marks: Array = []          # pool: {root, ring, label}
const MARK_S := 8.0


func setup(h) -> void:
	heist = h
	game = h.game
	level = h.level
	_build_ledges()


func update(delta: float, _playing: bool) -> void:
	_t += delta
	_update_rings()
	_update_arc(delta)
	_update_bursts(delta)
	_update_marks()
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


# ---------------------------------------------------------------- evidence marks

func _mark(i: int) -> Dictionary:
	while _marks.size() <= i:
		var root := Node3D.new()
		add_child(root)
		var ring := MeshInstance3D.new()
		ring.mesh = Cute.torus(0.36, 0.46)
		ring.material_override = Heist3D.glow_mat(Gfx.GOLD, 1.6)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position = Vector3(0, 0.04, 0)
		root.add_child(ring)
		var l := Label3D.new()
		l.text = "?"
		l.font = Gfx.bold()
		l.font_size = 56
		l.outline_size = 14
		l.modulate = Gfx.GOLD.lightened(0.15)
		l.outline_modulate = Color(0.25, 0.12, 0.02, 0.85)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true        # (over a door frame's lintel too)
		l.fixed_size = true           # (readable across the room, like the guards' signs)
		l.pixel_size = 0.0011
		l.position = Vector3(0, 1.55, 0)
		root.add_child(l)
		root.visible = false
		_marks.append({"root": root, "ring": ring, "label": l})
	return _marks[i]


func _update_marks() -> void:
	var n := 0
	for m in level.marks:
		var age := float(level.tick - int(m["tick"])) / 60.0
		if age > MARK_S or age < 0.0:
			continue
		var mk := _mark(n)
		n += 1
		var root: Node3D = mk["root"]
		root.visible = true
		root.position = Heist3D.p3(m["pos"], 0.0)
		var fade := 1.0 - clampf((age - (MARK_S - 1.0)) / 1.0, 0.0, 1.0)
		var l: Label3D = mk["label"]
		var pop := 1.0 if Ui.calm_motion else Ui.ease_out_back(clampf(age / 0.3, 0.0, 1.0), 2.4)
		l.pixel_size = 0.0011 * maxf(pop, 0.01)
		l.position.y = 1.55 + (0.0 if Ui.calm_motion else 0.08 * sin(_t * 3.0 + n))
		l.modulate.a = fade
		l.outline_modulate.a = fade * 0.85
		(mk["ring"] as MeshInstance3D).rotation.y = _t * 0.8
		(mk["ring"] as MeshInstance3D).scale = Vector3.ONE * (1.0 + 0.08 * sin(_t * 4.0)) * maxf(fade, 0.05)
	for i in range(n, _marks.size()):
		(_marks[i]["root"] as Node3D).visible = false


# ---------------------------------------------------------------- echo combo bursts

func _update_bursts(delta: float) -> void:
	if level.combos.size() < _combo_n:
		_combo_n = 0                  # a new loop
	while _combo_n < level.combos.size():
		_burst(level.combos[_combo_n])
		_combo_n += 1
	for b in _bursts.duplicate():
		var age: float = _t - float(b["born"])
		var root: Node3D = b["root"]
		if age > BURST_S:
			root.queue_free()
			_bursts.erase(b)
			continue
		var k := age / BURST_S
		for pv in b["parts"]:
			var n: Node3D = pv[0]
			var v: Vector3 = pv[1]
			n.position += v * delta
			pv[1] = v + Vector3(0, -5.5, 0) * delta         # a soft fall
			n.scale = Vector3.ONE * maxf(0.01, 1.0 - k * k)
			n.rotation.y += delta * 6.0
		var l: Label3D = b["label"]
		var pop := 1.0 if Ui.calm_motion else Ui.ease_out_back(clampf(age / 0.25, 0.0, 1.0), 2.8)
		l.position.y = 2.1 + 0.6 * Ui.ease_out(k)
		l.modulate.a = 1.0 - clampf((age - 0.8) / 0.45, 0.0, 1.0)
		l.outline_modulate.a = l.modulate.a * 0.85
		l.pixel_size = 0.0016 * maxf(pop, 0.01)


func _burst(c: Dictionary) -> void:
	var root := Node3D.new()
	root.position = Heist3D.p3(c["pos"], 0.0)
	add_child(root)
	var gold := Heist3D.glow_mat(Gfx.GOLD, 2.2)
	var mint := Heist3D.glow_mat(Art.INTERACT if Art.new_look() else Gfx.GOOD, 2.0)
	var parts: Array = []
	var n := 5 if heist.web_lite else 9
	for i in n:
		var mi := MeshInstance3D.new()
		mi.mesh = Cute.sphere(0.07 if i % 3 else 0.1)
		mi.material_override = gold if i % 2 == 0 else mint
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0, 1.4, 0)
		root.add_child(mi)
		var ang := TAU * i / float(n) + 0.3
		parts.append([mi, Vector3(cos(ang) * 2.2, 3.2 + 0.6 * (i % 3), sin(ang) * 2.2)])
	var l := Label3D.new()
	l.text = "ECHO COMBO!"
	l.font = Gfx.bold()
	l.font_size = 64
	l.outline_size = 14
	l.modulate = Gfx.GOLD.lightened(0.2)
	l.outline_modulate = Color(0.25, 0.12, 0.02, 0.85)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.pixel_size = 0.0001
	l.position = Vector3(0, 2.1, 0)
	l.visible = heist.viewer == null or String(c["tag"]) != (heist.viewer as Actor).tag   # yours: the HUD toast says it
	root.add_child(l)
	_bursts.append({"root": root, "parts": parts, "label": l, "born": _t})


# ---------------------------------------------------------------- throw arc

func _build_arc() -> void:
	_arc = Node3D.new()
	add_child(_arc)
	_arc_mat = StandardMaterial3D.new()
	_arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_arc_mat.no_depth_test = false
	_arc_mat.albedo_color = Color(1, 1, 1, 0.5)
	for i in ARC_DOTS:
		var d := MeshInstance3D.new()
		d.mesh = heist._box(Vector3(0.022, 0.022, 0.17))      # (round dots hung there like ceiling lamps)
		d.material_override = _arc_mat
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_arc.add_child(d)
		_arc_dots.append(d)
	_arc_ring = MeshInstance3D.new()
	_arc_ring.mesh = Cute.torus(0.34, 0.42)
	_arc_ring.material_override = _arc_mat
	_arc_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arc.add_child(_arc_ring)
	_arc_label = heist._label("", 30, Art.INTERACT if Art.new_look() else Gfx.GOOD, _arc, Vector3.ZERO)
	_arc.visible = false


func _update_arc(delta: float) -> void:
	var me: Actor = heist.viewer
	var show: bool = me != null and me.held != null and not me.cuffed and me.climb == 0 and not me.tablet \
		and game != null and game.state_name() == "PLAYING" and not game.get("tablet_up") == true
	_arc_k = move_toward(_arc_k, 1.0 if show else 0.0, delta * (2.5 if show else 8.0))
	if _arc_k <= 0.0:
		if _arc != null:
			_arc.visible = false
		return
	if _arc == null:
		_build_arc()
	_arc.visible = true
	var tp: Dictionary = level.throw_path(me) if me != null and me.held != null else {}
	if tp.is_empty():
		return
	var pts: Array = tp["pts"]
	var total: float = tp["total"]
	var catcher = tp["catch"]
	var col: Color = (Art.INTERACT if Art.new_look() else Gfx.GOOD) if catcher != null else Color(0.55, 0.85, 1.0)
	_arc_mat.albedo_color = Color(col, (0.75 if catcher != null else 0.62) * _arc_k)
	var start: Vector2 = pts[0]
	# it leaves from the right hand: seen from straight behind, the whole arc was one column
	# of dots in the middle of the view (a newcomer took it for a floating "!")
	var hand := Vector2.ZERO
	if not game.third_person and pts.size() > 1:
		var dir := ((pts[pts.size() - 1] as Vector2) - start).normalized()
		hand = Vector2(-dir.y, dir.x) * 20.0
	var at: Array = []
	for i in ARC_DOTS:
		var f := (i + 1.5) / float(ARC_DOTS + 1)      # (the first dots sit out of your face)
		var idx := clampi(roundi(f * (pts.size() - 1)), 0, pts.size() - 1)
		var p: Vector2 = pts[idx]
		var k := start.distance_to(p) / maxf(total, 1.0)
		# the flying item's own height curve (heist3d: 0.8 + 1.4 sin(k pi)), a gentle bob
		at.append(Heist3D.p3(p + hand * (1.0 - k), 0.8 + sin(clampf(k, 0.0, 1.0) * PI) * 1.4))
	for i in ARC_DOTS:      # dashes along the way it flies
		var d: MeshInstance3D = _arc_dots[i]
		d.position = at[i]
		var way: Vector3 = at[mini(i + 1, ARC_DOTS - 1)] - at[maxi(i - 1, 0)]
		if way.length() > 0.01:
			d.basis = Basis.looking_at(way, Vector3.RIGHT if absf(way.normalized().y) > 0.95 else Vector3.UP)
		# (small specks that start past arm's length: up close they were big white discs in the view)
		var far: float = heist.view_pos.distance_to(d.position)
		d.visible = far > 1.1 and way.length() > 0.01
		d.scale = Vector3.ONE * clampf(far / 4.0, 0.3, 1.0)
	var land: Vector2 = tp["land"]
	_arc_ring.position = Heist3D.p3(land, 0.03 if catcher == null else 1.0)
	_arc_ring.visible = heist.view_pos.distance_to(_arc_ring.position) > 1.8      # (a mate right in front: your eyes were inside the ring, green bands across the view)
	_arc_ring.rotation.y = _t * 1.5
	_arc_label.text = ("%s catches" % (catcher as Actor).tag) if catcher != null and not level.rush else ""
	# under the catcher's feet: their name tag owns the space over their head
	_arc_label.position = Heist3D.p3(land, 0.02)
	_arc_label.offset = Vector2(0, -30)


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
