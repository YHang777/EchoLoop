extends Node3D
## Visual only: every gadget's look in the 3D world and on the minimap (smoke and wedges
## stay in gear_fx.gd). Reads level.gear every frame; never changes the simulation.
## Models: GadgetModels (one shared design language). Effects: GadgetModels' shared FX
## materials (burst / ring / holo / arc / cable), per-instance looks via instance uniforms.
##
## Per gadget (deployed, in use, expiring):
##   decoy  the egg flies the throw arc, hops, sends a sound ring out to its hearing radius
##          on every chirp; yolk sparkles
##   emp    the puck slides in; a shockwave ripple to its reach, a scanline dome, electric
##          arcs, blue sparks; flickers and fizzles out
##   dart   the dart flies a mint streak; a sparkle puff on the guard it hits
##   line   the grapple hook flies out on a sagging rope that snaps taut and hums; sparks
##          where it bites
##   cam    the camera on the wall with a red eye, a holo beam and a scanline floor fan
##   anchor the anchor planted in a violet ring, a light pillar, rising motes
##   veil   the projector under a shimmering dome, motes drifting up, its edge ring
##   magnet wavy field lines to the item, sparks spiralling into the glove
##   jam    the jammer, static rings out to its radius, arcs between its antennas
##   goo    a glossy green puddle with popping bubbles
##   dot    the laser pointer: a thin red beam from the holder's mitten to a glowing red dot
##          (a bright core, a soft halo ring, a sparkle) that follows their aim
## On use (Progression.use_gadgets -> on_use): the gadget pops into the user's mitten with a
## squash and a sparkle, and an activation burst (wedge sparkle, bump-key sparks and debris,
## skate sparks, a box puff). Expiry: a fizzle. On actors: the cardboard box (pops on),
## skate sparks at the feet. On guards: an X-ray marker over guards a sticky cam watches.
## Aiming (hold a thrown / aimed gadget's key, Progression._unhandled_input): the throw arc
## and the effect's exact radius (Gadgets' constants, Gadgets._land / _dart_target /
## _grapple_to / _magnet_target: the very functions the use calls).

var prog                       # Progression
var _nodes := {}               # fx key -> {root, parts...}
var _boxes := {}               # actor tag -> Node3D
var _marks: Array = []         # Label3D pool: sticky-cam X-ray markers over guards
var _mini: Node2D
var _t := 0.0
var _pops: Array = []          # uses waiting for their effects: {id, tag, at, p, f}
var _held := {}                # actor tag -> {node, id, at}: a gadget popped into a mitten
var _fp := {}                  # actor tag -> {id, at}: the same, for that player's first-person view
var _bursts: Array = []        # one-shot particle bursts: {mi, at, life}
var _pool: Array = []          # idle burst MeshInstance3Ds
var _skate_fx := {}            # actor tag -> looping spark trail
var _aim: Node3D               # aim preview (arc dots, landing ring, target ring)
var _aim_dots: MultiMeshInstance3D
var _aim_ring: MeshInstance3D
var _aim_ring2: MeshInstance3D
var _aim_beep := false

const EMP_COL := Color(0.35, 0.72, 1.0)
const GOO_COL := Color(0.5, 1.0, 0.35)
const JAM_COL := Color(1.0, 0.55, 0.25)
const CAM_COL := Color(1.0, 0.3, 0.32)
const DOT_COL := Color(1.0, 0.25, 0.3)
const DEPLOY_K := 2.2          # placed gadgets are drawn this much bigger than in the mitten (toy-chunky, readable)
const HAND_K := 1.25        # in a third-person mitten (~0.25 m: reads at a glance)
const POP_T := 0.6             # s a used gadget stays in the mitten
const AIM_DOTS := 18
const MAX_BURSTS := 48


func _game():
	return prog.game if prog else null


func _key(e: Dictionary) -> String:
	return "%s:%d:%s" % [e["k"], int(e["t0"]), e.get("by", "")]


## Progression.use_gadgets: a gadget really did something (live or echo). Presentation
## queue only (read in _process; capped so headless sim runs never grow it).
func on_use(a: Actor, id: String, _did: String) -> void:
	if _pops.size() < 64:
		_pops.append({"id": id, "tag": a.tag, "at": Gfx.now(), "p": a.position, "f": a.facing})


var hold_pops := false        # review shots: keep used gadgets in the mittens (tests/shots_gadget_look.gd)
var last_dud := {}             # {id, at}: an empty slot was pressed (the HUD chip shakes)


## Progression: the local player pressed an empty gadget slot. A dim gadget and a fizzle.
func dud(a: Actor, id: String) -> void:
	last_dud = {"id": id, "at": Gfx.now()}
	_fp[a.tag] = {"id": id, "at": Gfx.now(), "dim": true}
	var g = _game()
	if g != null:
		burst(_hand_of(g, a.tag, a.position, a.facing), Color(0.6, 0.6, 0.65), 2.0, 8, 0.6, 0.35, 0.04, 0.5, 0.0, 1.0)


func _process(delta: float) -> void:
	if not WebProf.on:
		_process_body(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_body(delta)
	WebProf.add("gadgets", Time.get_ticks_usec() - t0)


func _process_body(delta: float) -> void:
	_t += delta
	var g = _game()
	if g == null or g.level == null:
		return
	if _mini == null and g.minimap_vp != null:
		_mini = Node2D.new()
		_mini.z_index = 2
		_mini.draw.connect(_draw_minimap)
		g.minimap_vp.add_child(_mini)
	var gear: Gear = g.level.gear
	var show: bool = gear != null and g.state_name() in ["PLAYING", "FAILED", "WON", "REWIND"]
	var live := {}
	if show:
		for e in gear.fx:
			var k := _key(e)
			live[k] = true
			if not _nodes.has(k):
				_nodes[k] = _make(e, g)
			_update(_nodes[k], e, g.level)
	for k in _nodes.keys():
		if not live.has(k):
			var n: Dictionary = _nodes[k]
			if show and float(n.get("left", 1.0)) < 0.25:
				_fizzle(n)
			(n["root"] as Node3D).queue_free()
			_nodes.erase(k)
	if not show:
		_pops.clear()
	_take_pops(g)
	_update_held(g, show)
	_update_bursts()
	_update_actors(g, gear, show)
	_update_marks(g, gear, show)
	_update_aim(g, show)
	if _mini:
		_mini.queue_redraw()


# ---------------------------------------------------------------- building

func _mi(mesh: Mesh, mat: Material, parent: Node3D, pos := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.scale = scl
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m


func _model(id: String, parent: Node3D, k := DEPLOY_K) -> MeshInstance3D:
	var m := GadgetModels.node(id)
	m.scale = Vector3.ONE * k
	parent.add_child(m)
	return m


static var _cyls := {}


## An open (capless) cylinder / cone, cached: holo beams and pillars.
static func _cyl_mesh(top: float, bottom: float, h: float) -> CylinderMesh:
	var key := Vector3(top, bottom, h)
	if not _cyls.has(key):
		var c := CylinderMesh.new()
		c.top_radius = top
		c.bottom_radius = bottom
		c.height = h
		c.radial_segments = 16
		c.rings = 1
		c.cap_top = false
		c.cap_bottom = false
		_cyls[key] = c
	return _cyls[key]


## A floor ring (ring shader) of radius r metres.
## Thin rings (no fill, no ripples) draw on an annulus band, not the whole disc (overdraw);
## max_w: the widest `width` it will be animated to.
func _ring(parent: Node3D, col: Color, r: float, width := 0.05, fill := 0.0, dashes := 0.0, waves := 0.0, max_w := -1.0) -> MeshInstance3D:
	var mesh: Mesh = GadgetModels.plane() if fill > 0.0 or waves > 0.0 else GadgetModels.annulus(1.0 - maxf(width, max_w) * 2.6)
	var m := _mi(mesh, GadgetModels.fx_mat("ring"), parent, Vector3(0, 0.03, 0), Vector3.ONE * maxf(r, 0.01))
	m.set_instance_shader_parameter("tint", col)
	m.set_instance_shader_parameter("width", width)
	m.set_instance_shader_parameter("fill", fill)
	m.set_instance_shader_parameter("dashes", dashes)
	m.set_instance_shader_parameter("waves", waves)
	return m


func _holo(parent: Node3D, mesh: Mesh, col: Color, base := 0.08, rim := 2.2, lines := 26.0) -> MeshInstance3D:
	var m := _mi(mesh, GadgetModels.fx_mat("holo"), parent)
	m.set_instance_shader_parameter("tint", col)
	m.set_instance_shader_parameter("base", base)
	m.set_instance_shader_parameter("rim", rim)
	m.set_instance_shader_parameter("lines", lines)
	return m


func _arc(parent: Node3D, col: Color, seed: float, amp := 0.08, wave := 0.0, width := 1.0) -> MeshInstance3D:
	var m := _mi(GadgetModels.strip_mesh(), GadgetModels.fx_mat("arc"), parent)
	m.set_instance_shader_parameter("tint", col)
	m.set_instance_shader_parameter("seed", seed)
	m.set_instance_shader_parameter("amp", amp)
	m.set_instance_shader_parameter("wave", wave)
	m.set_instance_shader_parameter("width", width)
	return m


## A looping particle emitter (burst shader, looped) parented to `parent`.
func _loop_fx(parent: Node3D, col: Color, n: int, mode: float, speed: float, size: float, spread := 1.0,
		gravity := 0.0, energy := 2.5) -> MeshInstance3D:
	var m := _mi(GadgetModels.burst_mesh(GadgetModels.density(n)), GadgetModels.fx_mat("burst"), parent)
	_burst_params(m, col, mode, speed, size, spread, gravity, energy)
	m.set_instance_shader_parameter("looped", 1.0)
	return m


func _burst_params(m: MeshInstance3D, col: Color, mode: float, speed: float, size: float, spread: float, gravity: float, energy: float) -> void:
	m.set_instance_shader_parameter("tint", col)
	m.set_instance_shader_parameter("core", col.lerp(Color.WHITE, 0.7))
	m.set_instance_shader_parameter("mode", mode)
	m.set_instance_shader_parameter("speed", speed)
	m.set_instance_shader_parameter("size", size)
	m.set_instance_shader_parameter("spread", spread)
	m.set_instance_shader_parameter("gravity", gravity)
	m.set_instance_shader_parameter("energy", energy)


## A one-shot burst at a world point: mode 0 sparks, 1 sparkles, 2 rising motes, 3 pull-in.
func burst(pos: Vector3, col: Color, mode := 0.0, n := 24, life := 0.5, speed := 1.0, size := 0.035,
		spread := 1.0, gravity := 0.0, energy := 2.5) -> void:
	if _bursts.size() >= MAX_BURSTS:
		return
	var m: MeshInstance3D
	if _pool.is_empty():
		m = MeshInstance3D.new()
		m.material_override = GadgetModels.fx_mat("burst")
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
	else:
		m = _pool.pop_back()
	m.mesh = GadgetModels.burst_mesh(GadgetModels.density(n))
	m.visible = true
	m.position = pos
	_burst_params(m, col, mode, speed, size, spread, gravity, energy)
	m.set_instance_shader_parameter("looped", 0.0)
	m.set_instance_shader_parameter("age", 0.0)
	_bursts.append({"mi": m, "at": Gfx.now(), "life": life})


func _update_bursts() -> void:
	var now := Gfx.now()
	for i in range(_bursts.size() - 1, -1, -1):
		var b: Dictionary = _bursts[i]
		var k: float = (now - float(b["at"])) / float(b["life"])
		var m: MeshInstance3D = b["mi"]
		if k >= 1.0:
			m.visible = false
			_pool.append(m)
			_bursts.remove_at(i)
		else:
			m.set_instance_shader_parameter("age", maxf(k, 0.001))


func _fizzle(n: Dictionary) -> void:
	var root: Node3D = n["root"]
	var col: Color = n.get("col", Color(0.8, 0.8, 0.85))
	var p := root.global_position if root.is_inside_tree() else root.position
	burst(p + Vector3(0, 0.15, 0), col.lerp(Color(0.6, 0.6, 0.65), 0.4), 2.0, 14, 0.9, 0.6, 0.05, 0.6, 0.0, 1.4)
	burst(p + Vector3(0, 0.1, 0), col, 0.0, 10, 0.4, 0.5, 0.02, 0.4, 0.25, 2.5)


## The parabola a thrown gadget flies (aim preview and the deployed model's flight share it).
static func arc_point(a: Vector3, b: Vector3, t: float) -> Vector3:
	var h := 0.25 + a.distance_to(b) * 0.08
	var p := a.lerp(b, t)
	p.y += 4.0 * h * t * (1.0 - t)
	return p


## Where a crew member's throwing mitten is (world), for arcs and beams.
func _hand_of(g, tag: String, p2: Vector2, f: Vector2) -> Vector3:
	var fw := Vector3(f.x, 0, f.y).normalized() if f.length() > 0.0 else Vector3.RIGHT
	var right := fw.cross(Vector3.UP)
	return Heist3D.p3(p2, 0.0) + Vector3(0, 0.62, 0) + fw * 0.3 - right * 0.22


func _make(e: Dictionary, g) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var n := {"root": root}
	var k := String(e["k"])
	var id: String = GadgetModels.FX_ID.get(k, "")
	var col := GadgetModels.accent(id)
	n["col"] = col
	var by := _actor(g, String(e.get("by", "")))
	n["from"] = _hand_of(g, by.tag, by.position, by.facing) if by != null else Heist3D.p3(e["pos"], 0.8)
	var fresh: bool = g.level.tick - int(e["t0"]) < 6
	n["fresh"] = fresh
	match k:
		"decoy":
			var egg := Node3D.new()
			root.add_child(egg)
			_model("decoy_egg", egg)
			n["egg"] = egg
			var rings: Array = []
			for i in 3:
				rings.append(_ring(root, col, 1.0, 0.035))
			n["rings"] = rings
			n["edge"] = _ring(root, col, float(e["r"]) * Heist3D.S, 0.012, 0.0, 48.0)
			n["shimmer"] = _loop_fx(root, col, 10, 1.0, 0.35, 0.035)
			(n["shimmer"] as Node3D).position.y = 0.25
		"emp":
			var puck := Node3D.new()
			root.add_child(puck)
			_model("emp_puck", puck)
			n["puck"] = puck
			n["dome"] = _holo(root, Cute.sphere(1.0), col, 0.04, 2.6, 18.0)
			n["shock"] = _ring(root, col, 1.0, 0.08, 0.0, 0.0, 0.0, 0.23)
			n["ring"] = _ring(root, col, 1.0, 0.025, 0.06, 36.0, 3.0)
			var arcs: Array = []
			for i in 4:
				arcs.append(_arc(root, col.lerp(Color.WHITE, 0.35), float(i) * 3.7 + float(e["t0"]) * 0.01, 0.12))
			n["arcs"] = arcs
			n["sparks"] = _loop_fx(root, col, 16, 0.0, 0.45, 0.03, 0.0, 0.25, 3.0)
			(n["sparks"] as Node3D).position.y = 0.08
		"dart", "magnet":
			if k == "dart":
				n["shot"] = _model("dart_shot", root, 2.0)
				n["beam"] = _arc(root, col, 1.0, 0.0, 0.0, 0.8)
			else:
				var lines: Array = []
				for i in 3:
					lines.append(_arc(root, col, float(i) * 2.1, 0.05 + i * 0.02, 2.0 + i * 0.7, 1.2))
				n["lines"] = lines
				n["pull"] = _loop_fx(root, col, 16, 3.0, 0.6, 0.03)
		"line":
			n["cable"] = _mi(GadgetModels.tube_mesh(), GadgetModels.fx_mat("cable"), root)
			n["hook"] = _model("hook", root, 2.0)
			n["sparks"] = _loop_fx(root, Color(1.0, 0.75, 0.4), 12, 0.0, 0.5, 0.03, 0.6, 0.35, 3.0)
			(n["sparks"] as Node3D).visible = false
		"cam":
			var head := Node3D.new()
			root.add_child(head)
			head.position = Vector3(0, 1.35, 0)
			var cm := _model("sticky_cam", head, DEPLOY_K)
			cm.position = Vector3(0, -0.09, 0)
			var cone := _cyl_mesh(0.0, 0.35, 1.1)
			var beam := _holo(head, cone, CAM_COL, 0.06, 1.2, 30.0)
			beam.rotation = Vector3(-PI / 2, 0, 0)
			beam.position = Vector3(0, 0.0, -0.6)
			n["beam"] = beam
			var fan := ImmediateMesh.new()
			var fm := _mi(fan, GadgetModels.fan_mat(), root)
			n["fan"] = fm
			n["head"] = head
			_fan(fan, e)
		"anchor":
			var an := Node3D.new()
			root.add_child(an)
			_model("echo_anchor", an)
			n["anchor"] = an
			n["ring"] = _ring(root, col, 0.55, 0.06, 0.12, 0.0, 3.0)
			n["ring2"] = _ring(root, col, 0.38, 0.05, 0.0, 12.0)
			var pil := _cyl_mesh(0.16, 0.22, 1.8)
			var p := _holo(root, pil, col, 0.03, 1.6, 10.0)
			p.position.y = 0.9
			n["pillar"] = p
			n["motes"] = _loop_fx(root, col, 12, 2.0, 1.4, 0.03, 1.0, 0.0, 2.0)
		"veil":
			_model("ghost_veil", root)
			n["dome"] = _holo(root, Cute.sphere(1.0), col, 0.03, 2.4, 0.0)
			n["ring"] = _ring(root, col, 1.0, 0.02, 0.0, 40.0)
			n["motes"] = _loop_fx(root, col, 22, 2.0, 1.6, 0.04, 1.0, 0.0, 1.8)
		"jam":
			_model("signal_jammer", root)
			n["led"] = _mi(Cute.sphere(0.018), Heist3D.glow_mat(col, 6.0), root, Vector3(-0.065, 0.275, 0.01))
			var rings: Array = []
			for i in 3:
				rings.append(_ring(root, col, 1.0, 0.012, 0.0, 0.0, 0.0, 0.032))
			n["rings"] = rings
			n["edge"] = _ring(root, col, float(e["r"]) * Heist3D.S, 0.008, 0.0, 64.0)
			var zap := _arc(root, col.lerp(Color.WHITE, 0.4), 2.0, 0.025, 0.0, 0.6)
			zap.position = Vector3(-0.065, 0.27, 0.01)
			n["zap"] = zap
		"dot":
			n["core"] = _ring(root, DOT_COL.lerp(Color.WHITE, 0.35), 0.13, 0.5, 1.0)
			n["halo"] = _ring(root, DOT_COL, 0.42, 0.08, 0.35)
			n["glint"] = _mi(Cute.sphere(0.05), Heist3D.glow_mat(DOT_COL, 6.0), root, Vector3(0, 0.06, 0))
			n["beam"] = _arc(root, Color(DOT_COL, 0.6), 0.5, 0.0, 0.0, 0.35)
			n["spark"] = _loop_fx(root, DOT_COL, 6, 1.0, 0.25, 0.025, 0.4)
			(n["spark"] as Node3D).position.y = 0.08
		"goo":
			var gm := Cute.satin(GOO_COL, 0.08)
			n["blob"] = _mi(Cute.sphere(0.5), gm, root, Vector3(0, 0.0, 0), Vector3(1.0, 0.09, 0.85))
			for i in 4:
				var ang := TAU * i / 4.0 + 0.4
				_mi(Cute.sphere(0.12), gm, root, Vector3(cos(ang) * 0.45, 0.0, sin(ang) * 0.4), Vector3(1, 0.3, 1))
			var bub: Array = []
			for i in 4:
				bub.append(_mi(Cute.sphere(0.05), gm, root))
			n["bubbles"] = bub
	if fresh:
		_activate(k, Heist3D.p3(e["pos"], 0.0), col, e)
	return n


## The activation burst when a placed effect starts.
func _activate(k: String, p: Vector3, col: Color, e: Dictionary) -> void:
	match k:
		"emp":
			burst(p + Vector3(0, 0.1, 0), col, 0.0, 40, 0.55, 1.6, 0.045, 0.7, 0.3, 3.5)
		"decoy":
			pass                                   # its landing burst fires when the flight ends
		"jam":
			burst(p + Vector3(0, 0.25, 0), col, 1.0, 20, 0.6, 0.6, 0.05)
		"veil", "anchor":
			burst(p + Vector3(0, 0.2, 0), col, 1.0, 28, 0.8, 0.9, 0.06)
		"goo":
			burst(p + Vector3(0, 0.1, 0), col, 0.0, 26, 0.5, 0.9, 0.04, 0.6, 0.5, 1.8)
		"dot":
			burst(p + Vector3(0, 0.08, 0), DOT_COL, 1.0, 10, 0.4, 0.4, 0.03)
		"cam":
			burst(Heist3D.p3(e["pos"], 1.35), CAM_COL, 1.0, 14, 0.5, 0.4, 0.04)


func _fan(im: ImmediateMesh, e: Dictionary) -> void:
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var r: float = float(e["r"]) * Heist3D.S
	var fov: float = e["fov"]
	var steps := 24
	var a0: float = float(e["dir"]) - fov * 0.5
	var inner := Color(CAM_COL, 0.0)
	# scanline bands: concentric strips, bright at the rim, fading in towards the camera
	var bands := 8
	for j in bands:
		var r0 := r * float(j) / bands
		var r1 := r * float(j + 1) / bands
		var c0 := Color(CAM_COL, 0.02 + 0.05 * float(j) / bands)
		var c1 := Color(CAM_COL, 0.02 + 0.05 * float(j + 1) / bands + (0.12 if j == bands - 1 else 0.0))
		for i in steps:
			var a1 := a0 + fov * i / steps
			var a2 := a0 + fov * (i + 1) / steps
			var p1 := Vector3(cos(a1), 0, sin(a1))
			var p2 := Vector3(cos(a2), 0, sin(a2))
			var y := Vector3(0, 0.03, 0)
			for q in [[p1 * r0, c0], [p2 * r0, c0], [p2 * r1, c1], [p1 * r0, c0], [p2 * r1, c1], [p1 * r1, c1]]:
				im.surface_set_color(q[1] if j > 0 else (inner if (q[0] as Vector3).length() < 0.01 else q[1]))
				im.surface_add_vertex(q[0] + y)
	im.surface_end()


# ---------------------------------------------------------------- per frame

func flat(k: float) -> Vector3:
	return Vector3(k, 1.0, k)


## Points a strip / cable mesh (built along -Z, 0..1) from a to b.
func _span(m: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	if d.length() < 0.01:
		m.visible = false
		return
	m.visible = true
	var up := Vector3.UP if absf(d.normalized().y) < 0.99 else Vector3.RIGHT
	m.global_transform = Transform3D(Basis.looking_at(d, up) * Basis.from_scale(Vector3(1, 1, d.length())), a)


func _update(n: Dictionary, e: Dictionary, level: Level) -> void:
	var root: Node3D = n["root"]
	var frac: float = Engine.get_physics_interpolation_fraction()
	var age := (float(level.tick) + frac - float(e["t0"])) / 60.0
	var left := (float(e["until"]) - float(level.tick) - frac) / 60.0
	n["left"] = left
	var fade := clampf(left / 0.6, 0.0, 1.0)
	var col: Color = n["col"]
	root.position = Heist3D.p3(e["pos"], 0.0)
	var fresh: bool = n.get("fresh", false)
	match String(e["k"]):
		"decoy":
			var egg: Node3D = n["egg"]
			var r: float = float(e["r"]) * Heist3D.S
			var fly := clampf(age / 0.35, 0.0, 1.0) if fresh else 1.0
			if fly < 1.0:
				egg.global_position = arc_point(n["from"], root.global_position, fly)
				egg.rotation.x = -fly * TAU
			else:
				if not n.get("landed", false):
					n["landed"] = true
					if fresh:
						burst(root.global_position + Vector3(0, 0.1, 0), col, 1.0, 22, 0.6, 0.7, 0.05)
				var hop := absf(sin(age * TAU * 2.0)) * 0.1
				egg.position = Vector3(0, hop, 0)
				egg.rotation = Vector3(0, age * 1.5, sin(age * 23.0) * 0.22)
				egg.scale = Vector3(1.0 + 0.12 * (1.0 - hop * 10.0), 1.0 - 0.1 * (1.0 - hop * 10.0), 1.0 + 0.12 * (1.0 - hop * 10.0)).clamp(Vector3.ONE * 0.8, Vector3.ONE * 1.2)
			# one sound ring per chirp (every Gadgets.DECOY_EVERY ticks), out to the hearing radius
			var rings: Array = n["rings"]
			var ph := (float(level.tick) + frac - float(e["t0"])) / float(Gadgets.DECOY_EVERY)
			for i in rings.size():
				var kk := fposmod(ph + float(i) / rings.size(), 1.0)
				var c := int(floor(ph + float(i) / rings.size()))
				var rm: MeshInstance3D = rings[i]
				rm.visible = fly >= 1.0 and c >= 1
				rm.scale = Vector3.ONE * maxf(0.2 + kk * (r - 0.2), 0.05)
				rm.position.y = 0.05 + kk * 0.1
				rm.set_instance_shader_parameter("tint", Color(col, (1.0 - kk) * (1.0 - kk) * 0.9 * fade))
			(n["edge"] as MeshInstance3D).set_instance_shader_parameter("tint", Color(col, 0.35 * fade))
			(n["edge"] as MeshInstance3D).set_instance_shader_parameter("phase", age * 0.05)
			(n["shimmer"] as MeshInstance3D).set_instance_shader_parameter("age", age * 1.2)
			(n["shimmer"] as Node3D).position = egg.position + Vector3(0, 0.25, 0)
		"emp":
			var r: float = float(e["r"]) * Heist3D.S
			var slide := clampf(age / 0.25, 0.0, 1.0) if fresh else 1.0
			var puck: Node3D = n["puck"]
			if slide < 1.0:
				var a3: Vector3 = n["from"]
				var b3 := root.global_position
				puck.global_position = arc_point(a3, b3, slide)
				puck.rotation.y = slide * 9.0
			else:
				puck.position = Vector3.ZERO
			var on := clampf((age - 0.25) / 0.3, 0.0, 1.0) if fresh else 1.0
			var flick := 1.0 if left > 1.2 else (0.3 + 0.7 * (1.0 if fmod(_t * 13.0, 1.0) > 0.5 else 0.0))
			var dome: MeshInstance3D = n["dome"]
			dome.scale = Vector3(r, r * 0.55, r) * maxf(on, 0.01)
			_dome_side(dome, r * maxf(on, 0.01), r * 0.55 * maxf(on, 0.01))
			dome.set_instance_shader_parameter("tint", Color(col, 0.42 * fade * flick))
			var shock: MeshInstance3D = n["shock"]
			var sk := clampf((age - 0.22) / 0.45, 0.0, 1.0) if fresh else 1.0
			shock.visible = sk < 1.0
			shock.scale = Vector3.ONE * maxf(r * (0.1 + 0.9 * sk), 0.05)
			shock.set_instance_shader_parameter("tint", Color(col.lerp(Color.WHITE, 0.3), (1.0 - sk) * 1.2))
			shock.set_instance_shader_parameter("width", 0.08 + 0.15 * (1.0 - sk))
			var ring: MeshInstance3D = n["ring"]
			ring.scale = Vector3.ONE * maxf(r * on, 0.01)
			ring.set_instance_shader_parameter("tint", Color(col, 0.75 * fade * flick))
			ring.set_instance_shader_parameter("phase", age * 0.6)
			var arcs: Array = n["arcs"]
			for i in arcs.size():
				var s := int(_t * 9.0) + i * 7
				var a := float((s * 37) % 360) * PI / 180.0
				var b := a + 0.5 + float((s * 13) % 50) / 60.0
				var h1 := 0.12 + float((s * 11) % 10) / 10.0 * r * 0.35
				var am: MeshInstance3D = arcs[i]
				_span(am, root.global_position + Vector3(cos(a) * r * 0.75, h1, sin(a) * r * 0.75),
					root.global_position + Vector3(cos(b) * r * 0.5, h1 * 0.5 + 0.08, sin(b) * r * 0.5) if i % 2 == 0 else root.global_position + Vector3(0, 0.08, 0))
				am.visible = am.visible and on >= 1.0 and fade > 0.1
				am.set_instance_shader_parameter("tint", Color(col.lerp(Color.WHITE, 0.4), fade * flick))
			(n["sparks"] as MeshInstance3D).set_instance_shader_parameter("age", age * 2.2)
			(n["sparks"] as Node3D).visible = on >= 1.0 and fade > 0.05
		"dart":
			root.position = Vector3.ZERO
			var k := clampf(age / 0.18, 0.0, 1.0)
			var a := Heist3D.p3(e["pos"], 0.95)
			var b := Heist3D.p3(e["to"], 0.95)
			var shot: Node3D = n["shot"]
			shot.visible = k < 1.0
			if k < 1.0:
				shot.global_transform = Transform3D(Basis.looking_at(b - a, Vector3.UP).scaled(Vector3.ONE * 2.0), a.lerp(b, k)) if (b - a).length() > 0.01 else shot.global_transform
			_span(n["beam"], a.lerp(b, maxf(0.0, k - 0.4)), a.lerp(b, k))
			(n["beam"] as MeshInstance3D).set_instance_shader_parameter("tint", Color(col, clampf(1.0 - (age - 0.18) / 0.15, 0.0, 1.0)))
			if k >= 1.0 and not n.get("hit", false):
				n["hit"] = true
				burst(b, col, 1.0, 16, 0.5, 0.5, 0.05)
				burst(b, col, 0.0, 12, 0.35, 0.7, 0.025, 1.0, 0.2, 3.0)
		"magnet":
			root.position = Vector3.ZERO
			var a := Heist3D.p3(e["pos"], 0.7)
			var b := Heist3D.p3(e["to"], 0.35)
			var lines: Array = n["lines"]
			for i in lines.size():
				var lm: MeshInstance3D = lines[i]
				_span(lm, b, a)
				lm.set_instance_shader_parameter("tint", Color(col, 0.8 * fade))
			var pm: MeshInstance3D = n["pull"]
			pm.global_position = a
			pm.set_instance_shader_parameter("age", age * 2.5)
		"line":
			root.position = Vector3.ZERO
			var a := Heist3D.p3(e["pos"], 0.9)
			var b := Heist3D.p3(e["to"], 0.9)
			var k := clampf(age / 0.14, 0.0, 1.0)
			var tip := a.lerp(b, k)
			tip.y += 0.35 * sin(k * PI) * (1.0 - k * 0.5)
			var hook: Node3D = n["hook"]
			if (b - a).length() > 0.01:
				hook.global_transform = Transform3D(Basis.looking_at(b - a, Vector3.UP).scaled(Vector3.ONE * 2.0), tip)
			var cable: MeshInstance3D = n["cable"]
			_span(cable, a, tip)
			var taut := clampf((age - 0.14) / 0.12, 0.0, 1.0)
			cable.set_instance_shader_parameter("sag", (0.22 * (1.0 - taut) + 0.03) * (a.distance_to(tip) / 4.0))
			cable.set_instance_shader_parameter("hum", 0.025 * taut * clampf(1.0 - (age - 0.3) / 1.0, 0.15, 1.0) * fade)
			cable.set_instance_shader_parameter("len", a.distance_to(tip))
			cable.set_instance_shader_parameter("tint", Color(0.88, 0.8, 0.62, 1.0))
			var sp: MeshInstance3D = n["sparks"]
			sp.visible = k >= 1.0 and fade > 0.1
			sp.global_position = b
			sp.set_instance_shader_parameter("age", age * 2.0)
			if k >= 1.0 and not n.get("bit", false):
				n["bit"] = true
				burst(b, Color(1.0, 0.7, 0.35), 0.0, 30, 0.45, 1.0, 0.035, 0.8, 0.5, 3.5)
		"cam":
			var head: Node3D = n["head"]
			head.rotation.y = Heist3D.yaw_of(Vector2.from_angle(float(e["dir"])))
			var blink := 0.75 + 0.25 * sin(_t * 3.0)
			(n["beam"] as MeshInstance3D).set_instance_shader_parameter("tint", Color(CAM_COL, 0.4 * blink))
		"anchor":
			var an: Node3D = n["anchor"]
			var drop := clampf(age / 0.25, 0.0, 1.0) if fresh else 1.0
			an.position.y = 0.6 * (1.0 - drop * drop) + 0.03 * sin(age * 3.0) * drop
			an.rotation.y = age * 0.8
			var pulse := 1.0 + 0.1 * sin(age * 6.0)
			(n["ring"] as Node3D).scale = Vector3.ONE * 0.55 * pulse
			(n["ring"] as MeshInstance3D).set_instance_shader_parameter("tint", Color(col, 0.9 * fade))
			(n["ring"] as MeshInstance3D).set_instance_shader_parameter("phase", age * 1.5)
			(n["ring2"] as MeshInstance3D).set_instance_shader_parameter("tint", Color(col, 0.7 * fade))
			(n["ring2"] as MeshInstance3D).set_instance_shader_parameter("phase", -age * 0.3)
			(n["pillar"] as MeshInstance3D).set_instance_shader_parameter("tint", Color(col, 0.45 * fade * drop))
			(n["motes"] as MeshInstance3D).set_instance_shader_parameter("age", age * 0.7)
		"veil":
			var r: float = float(e["r"]) * Heist3D.S
			var grow := clampf(age / 0.45, 0.0, 1.0)
			grow = 1.0 - pow(1.0 - grow, 3.0)
			(n["dome"] as Node3D).scale = Vector3(r, r * 0.7, r) * maxf(grow, 0.01)
			_dome_side(n["dome"], r * maxf(grow, 0.01), r * 0.7 * maxf(grow, 0.01))
			(n["dome"] as MeshInstance3D).set_instance_shader_parameter("tint", Color(col, (0.5 + 0.15 * sin(age * 4.0)) * fade))
			(n["dome"] as MeshInstance3D).set_instance_shader_parameter("flicker", 0.0 if left > 1.0 else 0.6)
			(n["ring"] as Node3D).scale = Vector3.ONE * maxf(r * grow, 0.01)
			(n["ring"] as MeshInstance3D).set_instance_shader_parameter("tint", Color(col, 0.8 * fade))
			(n["ring"] as MeshInstance3D).set_instance_shader_parameter("phase", age * 0.08)
			var mo: MeshInstance3D = n["motes"]
			mo.scale = Vector3.ONE * maxf(r * 0.7 * grow, 0.01)
			mo.set_instance_shader_parameter("age", age * 0.45)
		"jam":
			(n["led"] as Node3D).visible = fmod(age, 0.5) < 0.25
			var rings: Array = n["rings"]
			var r: float = float(e["r"]) * Heist3D.S
			for i in rings.size():
				var kk := fposmod(age * 0.7 + float(i) / rings.size(), 1.0)
				var rm: MeshInstance3D = rings[i]
				rm.scale = Vector3.ONE * maxf(0.15, kk * r)
				rm.position.y = 0.04 + kk * 0.05
				rm.set_instance_shader_parameter("tint", Color(col, (1.0 - kk) * 0.55 * fade))
				rm.set_instance_shader_parameter("width", 0.012 + 0.02 * (1.0 - kk))
			(n["edge"] as MeshInstance3D).set_instance_shader_parameter("tint", Color(col, 0.4 * fade))
			(n["edge"] as MeshInstance3D).set_instance_shader_parameter("phase", -age * 0.05)
			var zap: MeshInstance3D = n["zap"]
			_span(zap, root.global_position + Vector3(-0.065, 0.27, 0.01), root.global_position + Vector3(0.072, 0.228, 0.01))
			zap.visible = zap.visible and fmod(age * 3.0, 1.0) < 0.5 and fade > 0.1
		"dot":
			# the dot glides between sim ticks toward where the aim put it; the beam runs from the mitten
			var want := Heist3D.p3(e["pos"], 0.0)
			var cur: Vector3 = n.get("at", want)
			cur = cur.lerp(want, minf(1.0, get_process_delta_time() * 30.0)) if cur.distance_to(want) < 2.0 else want
			n["at"] = cur
			root.position = cur
			var on := clampf(age / 0.12, 0.0, 1.0)
			var flick := 0.85 + 0.15 * sin(_t * 31.0)
			(n["core"] as MeshInstance3D).set_instance_shader_parameter("tint", Color(DOT_COL.lerp(Color.WHITE, 0.35), fade * on))
			(n["halo"] as Node3D).scale = Vector3.ONE * (0.42 + 0.05 * sin(_t * 9.0))
			(n["halo"] as MeshInstance3D).set_instance_shader_parameter("tint", Color(DOT_COL, 0.55 * fade * on * flick))
			(n["glint"] as Node3D).visible = fade > 0.05
			(n["spark"] as MeshInstance3D).set_instance_shader_parameter("age", age * 1.5)
			var by := _actor(_game(), String(e.get("by", "")))
			var bm: MeshInstance3D = n["beam"]
			if by != null:
				# the pointer stays in the holder's mitten while the dot is on
				var now := Gfx.now()
				for hd in [_held.get(by.tag, {}), _fp.get(by.tag, {})]:
					if not (hd as Dictionary).is_empty() and String(hd["id"]) == "laser_pointer" and now - float(hd["at"]) > 0.3 and fade > 0.3:
						hd["at"] = now - 0.3
				var fr: float = Engine.get_physics_interpolation_fraction()
				var bp: Vector2 = by.prev_position.lerp(by.position, fr)
				_span(bm, _hand_of(_game(), by.tag, bp, by.facing) + Vector3(0, 0.08, 0), cur + Vector3(0, 0.03, 0))
				bm.set_instance_shader_parameter("tint", Color(DOT_COL, 0.5 * fade * on))
			else:
				bm.visible = false
		"goo":
			var used := int(e.get("used", 0)) > 0
			var splat := clampf(age / 0.2, 0.0, 1.0) if fresh else 1.0
			var sc := (1.0 - pow(1.0 - splat, 3.0)) * (1.0 + 0.15 * sin(splat * PI))
			(n["blob"] as Node3D).scale = Vector3(1.0 + 0.04 * sin(_t * 2.0), 0.09, 0.85) * (0.5 + 0.5 * fade if used else 1.0) * maxf(sc, 0.01)
			root.position.y = 0.01
			var bub: Array = n["bubbles"]
			for i in bub.size():
				var ph := fposmod(_t * 0.6 + i * 0.37, 1.0)
				var bm: MeshInstance3D = bub[i]
				var ang := i * 2.4
				bm.position = Vector3(cos(ang) * 0.25 * (1 + i % 2), 0.02, sin(ang) * 0.2)
				bm.scale = Vector3.ONE * (ph * 1.2 if ph < 0.85 else (1.0 - ph) * 6.0) * sc * fade


## Domes draw one side only (half the overdraw): the outside, or the inside when the
## camera is within it.
func _dome_side(m: MeshInstance3D, r: float, h: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var g = _game()
	if g != null and g.local_view() != null and g.local_view().cam != null:
		cam = g.local_view().cam
	var inside := false
	if cam != null:
		var d := cam.global_position - m.global_position
		inside = (d.x * d.x + d.z * d.z) / (r * r) + (d.y * d.y) / maxf(h * h, 0.01) < 1.0
	var want := GadgetModels.fx_mat("holo_in" if inside else "holo")
	if m.material_override != want:
		m.material_override = want


func _actor(g, tag: String) -> Actor:
	if tag == "":
		return null
	for a in g.lives + g.ghosts:
		if a != null and is_instance_valid(a) and a.tag == tag:
			return a
	return null


# ---------------------------------------------------------------- uses: mitten pop, bursts

func _take_pops(g) -> void:
	if _pops.is_empty():
		return
	var lv: Level = g.level
	for u in _pops:
		var id: String = u["id"]
		var tag: String = u["tag"]
		var col := GadgetModels.accent(id)
		_fp[tag] = {"id": id, "at": u["at"]}
		_start_held(g, tag, id)
		var p := Heist3D.p3(u["p"], 0.0)
		match id:
			"door_wedge":
				var best = null
				var bd := INF
				for dr in lv.doors:
					var d := (u["p"] as Vector2).distance_to(Level.center(dr["cell"]))
					if dr.get("wedged", false) and d < bd:
						bd = d
						best = dr
				var q := Heist3D.c3(best["cell"], 0.15) if best != null else p
				burst(q, Gfx.GOLD, 1.0, 18, 0.6, 0.6, 0.05)
			"bump_key":
				var best = null
				var bd := INF
				for lk in lv.locks:
					var d := (u["p"] as Vector2).distance_to(Level.center(lk["cell"]))
					if d < bd:
						bd = d
						best = lk
				var q := Heist3D.c3(best["cell"], 0.9) if best != null else p + Vector3(0, 0.9, 0)
				burst(q, Color(1.0, 0.75, 0.35), 0.0, 36, 0.5, 1.1, 0.035, 0.7, 0.45, 3.5)
				burst(q, Color(0.45, 0.4, 0.35), 0.0, 14, 0.7, 0.7, 0.03, 0.5, 0.9, 0.6)
			"speed_skates":
				burst(p + Vector3(0, 0.08, 0), col, 1.0, 22, 0.55, 0.7, 0.05, 0.3)
			"cardboard_box":
				burst(p + Vector3(0, 0.3, 0), Color(0.85, 0.7, 0.5), 2.0, 16, 0.7, 0.9, 0.06, 1.0, 0.0, 1.2)
			"smoke_charge":
				var cl: Dictionary = lv.gear.clouds.back() if lv.gear and not lv.gear.clouds.is_empty() else {}
				var q := Heist3D.p3(cl["pos"], 0.2) if not cl.is_empty() else p
				burst(q, Color(0.85, 0.88, 0.95), 0.0, 24, 0.45, 1.2, 0.04, 0.6, 0.2, 1.6)
	_pops.clear()


## Pops the used gadget into a crew member's (third-person) mitten.
func _start_held(g, tag: String, id: String) -> void:
	var a := _actor(g, tag)
	if a == null or g.heist == null:
		return
	var c: Dictionary = g.heist._chars.get(a.get_instance_id(), {})
	if c.is_empty() or (c["hands"] as Array).size() < 2:
		return
	var h: Node3D = c["hands"][1]
	var old: Dictionary = _held.get(tag, {})
	if not old.is_empty() and is_instance_valid(old["node"]):
		(old["node"] as Node).queue_free()
	var m := GadgetModels.node(id)
	m.position = Vector3(0.0, -0.02, -0.07)
	m.scale = Vector3.ONE * 0.01
	h.add_child(m)
	Heist3D.set_layers(m, g.heist.self_layers.get(a, 1))
	_held[tag] = {"node": m, "id": id, "at": Gfx.now(), "c": c}
	burst(h.global_position + Vector3(0, 0.05, 0), GadgetModels.accent(id), 1.0, 12, 0.45, 0.35, 0.04)


func _update_held(g, show: bool) -> void:
	var now := Gfx.now()
	for tag in _held.keys():
		var hd: Dictionary = _held[tag]
		var m = hd["node"]
		var k: float = now - float(hd["at"])
		if hold_pops:
			k = minf(k, 0.4)
		if not show or m == null or not is_instance_valid(m) or k > POP_T + 0.15:
			if m != null and is_instance_valid(m):
				(m as Node).queue_free()
			_held.erase(tag)
			continue
		(m as Node3D).scale = Vector3.ONE * HAND_K * pop_scale(k)
		(m as Node3D).visible = float((hd["c"] as Dictionary).get("fade", 1.0)) > 0.5   # not in your own first-person face
	for tag in _fp.keys():
		if now - float(_fp[tag]["at"]) > POP_T + 0.2 and not hold_pops:
			_fp.erase(tag)


## Squash-and-stretch pop-in (0..0.2 s), hold, then a quick holster shrink.
static func pop_scale(k: float) -> Vector3:
	if k < 0.0:
		return Vector3.ONE * 0.01
	var s := 1.0
	var sq := 0.0
	if k < 0.22:
		var t := k / 0.22
		s = 1.0 + 2.70158 * pow(t - 1.0, 3.0) + 1.70158 * pow(t - 1.0, 2.0)   # ease-out-back
		sq = sin(t * PI) * 0.25
	elif k > POP_T:
		s = clampf(1.0 - (k - POP_T) / 0.15, 0.01, 1.0)
	return Vector3(s * (1.0 + sq), s * (1.0 - sq), s * (1.0 + sq)).max(Vector3.ONE * 0.01)


## First-person: which gadget this view's mittens hold right now. {} = none.
## {"id", "pop": Vector3 scale, "aim": 0..1 charge, "dim": empty}
func fp_item(v) -> Dictionary:
	var g = _game()
	if g == null or v == null or v.actor == null:
		return {}
	var gear: Gear = g.level.gear if g.level else null
	if gear == null:
		return {}
	var aim: Dictionary = g.get("gadget_aim") if g.get("gadget_aim") is Dictionary else {}
	if not aim.is_empty() and v == g.local_view():
		var id := gear.slot_id(Gear.seat_of(v.actor.player), int(aim["slot"]))
		if id != "":
			var k := Gfx.now() - float(aim["t0"])
			return {"id": id, "pop": pop_scale(minf(k, 0.3)), "aim": clampf(k / 0.35, 0.0, 1.0),
				"dim": gear.left(v.actor, int(aim["slot"])) <= 0}
	var f: Dictionary = _fp.get(v.actor.tag, {})
	if not f.is_empty():
		var k := Gfx.now() - float(f["at"])
		if hold_pops:
			k = minf(k, 0.4)
		if k <= POP_T + 0.15:
			return {"id": f["id"], "pop": pop_scale(k), "aim": 0.0, "dim": f.get("dim", false)}
	return {}


# ---------------------------------------------------------------- aiming

func _build_aim() -> void:
	_aim = Node3D.new()
	add_child(_aim)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Cute.sphere(0.022)
	mm.instance_count = AIM_DOTS
	_aim_dots = MultiMeshInstance3D.new()
	_aim_dots.multimesh = mm
	_aim_dots.material_override = GadgetModels.dot_mat()
	_aim_dots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aim.add_child(_aim_dots)
	_aim_ring = _ring(_aim, Color.WHITE, 1.0, 0.025, 0.04, 32.0)
	_aim_ring2 = _ring(_aim, Color.WHITE, 0.3, 0.12, 0.0)


## The local player's aim preview: the gadget's real landing point and radius.
func _update_aim(g, show: bool) -> void:
	var aim: Dictionary = g.get("gadget_aim") if g.get("gadget_aim") is Dictionary else {}
	var v = g.local_view()
	var a: Actor = v.actor if v else null
	var gear: Gear = g.level.gear
	if not show or aim.is_empty() or a == null or gear == null or g.state_name() != "PLAYING":
		if not aim.is_empty() and g.state_name() != "PLAYING":
			g.gadget_aim = {}
		if _aim:
			_aim.visible = false
		_aim_beep = false
		return
	var id := gear.slot_id(Gear.seat_of(a.player), int(aim["slot"]))
	if id == "":
		if _aim:
			_aim.visible = false
		return
	if _aim == null:
		_build_aim()
	_aim.visible = true
	var lv: Level = g.level
	var up := gear.has_mk2(id)
	var col := GadgetModels.accent(id)
	var empty := gear.left(a, int(aim["slot"])) <= 0
	if empty:
		col = Color(0.5, 0.5, 0.55)
	var charge := clampf((Gfx.now() - float(aim["t0"])) / 0.35, 0.0, 1.0)
	if charge >= 1.0 and not _aim_beep:
		_aim_beep = true
		g._play("ui_tick", -8.0, 1.4)
	var from := _hand_of(g, a.tag, a.position, a.facing)
	var to := Vector3.ZERO
	var r := 0.0
	var arc := true
	var ok := true
	var target = null
	match id:
		"smoke_charge":
			to = Heist3D.p3(Gadgets._land(lv, a, Gadgets.SMOKE_REACH), 0.03)
			r = float(Gadgets.v(Gadgets.SMOKE_R, up))
		"decoy_egg":
			to = Heist3D.p3(Gadgets._land(lv, a, Gadgets.DECOY_REACH), 0.03)
			r = float(Gadgets.v(Gadgets.DECOY_R, up))
		"emp_puck":
			to = Heist3D.p3(Gadgets._land(lv, a, Gadgets.EMP_REACH), 0.03)
			r = float(Gadgets.v(Gadgets.EMP_R, up))
		"tranq_dart":
			arc = false
			target = Gadgets._dart_target(lv, a)
			var f := a.facing.normalized() if a.facing.length() > 0.0 else Vector2.RIGHT
			var end: Vector2 = target["pos"] if target != null else a.position + f * Gadgets.DART_REACH
			to = Heist3D.p3(end, 0.95 if target != null else 0.95)
			from.y = 0.95
		"grapple_line":
			var dst = Gadgets._grapple_to(lv, a, float(Gadgets.v(Gadgets.GRAPPLE_REACH, up)))
			ok = dst != null
			var f := a.facing.normalized() if a.facing.length() > 0.0 else Vector2.RIGHT
			to = Heist3D.p3(dst if ok else a.position + f * 40.0, 0.03)
			r = 16.0 if ok else 0.0
		"sticky_cam":
			arc = false
			to = Heist3D.p3(Gadgets._land(lv, a, 10.0), 1.35)
			r = float(Gadgets.v(Gadgets.CAM_R, up))
		"magnet_glove":
			arc = false
			target = Gadgets._magnet_target(lv, a, float(Gadgets.v(Gadgets.MAGNET_REACH, up)), up)
			var f := a.facing.normalized() if a.facing.length() > 0.0 else Vector2.RIGHT
			ok = target != null
			to = Heist3D.p3(target["pos"] if ok else a.position + f * float(Gadgets.v(Gadgets.MAGNET_REACH, up)), 0.4)
			from.y = 0.6
	if not ok:
		col = Color(1.0, 0.35, 0.3)
	# dots marching along the arc (or straight line)
	var mm := _aim_dots.multimesh
	var march := fmod(_t * 1.6, 1.0)
	for i in AIM_DOTS:
		var t := 0.22 + 0.78 * (float(i) + march) / float(AIM_DOTS)
		var p := arc_point(from, to, t) if arc else from.lerp(to, t)
		var s := (0.6 + 0.4 * charge) * (0.6 + 0.4 * t)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * s), p))
		mm.set_instance_color(i, Color(col, (0.45 + 0.55 * charge) * clampf(sin(t * PI) * 2.0, 0.0, 1.0)))
	_aim_ring.visible = r > 0.0 and id != "sticky_cam"
	if _aim_ring.visible:
		_aim_ring.global_position = Vector3(to.x, 0.04, to.z)
		_aim_ring.scale = Vector3.ONE * r * Heist3D.S * (0.92 + 0.08 * charge)
		_aim_ring.set_instance_shader_parameter("tint", Color(col, 0.55 + 0.4 * charge))
		_aim_ring.set_instance_shader_parameter("phase", _t * 0.15)
	_aim_ring2.visible = true
	var tp := to
	if target != null:
		tp = Heist3D.p3(target["pos"], 0.04)
	_aim_ring2.global_position = Vector3(tp.x, 0.05, tp.z)
	_aim_ring2.scale = Vector3.ONE * (0.32 + 0.06 * sin(_t * 8.0)) * (1.0 if target != null or id != "tranq_dart" else 0.6)
	_aim_ring2.set_instance_shader_parameter("tint", Color(col, 0.9 * charge + 0.1))


# ---------------------------------------------------------------- actors

## The cardboard box over boxed crew; a spark trail at skating feet.
func _update_actors(g, gear: Gear, show: bool) -> void:
	var seen := {}
	var skating := {}
	if show:
		for a in g.ghosts + g.lives:
			var b: Dictionary = gear.buffs.get(a.tag, {})
			var frac: float = Engine.get_physics_interpolation_fraction()
			var at := Heist3D.p3(a.prev_position.lerp(a.position, frac), 0.0)
			if int(b.get("skate", 0)) > g.level.tick:
				skating[a.tag] = true
				if not _skate_fx.has(a.tag):
					var sf := _loop_fx(self, GadgetModels.accent("speed_skates"), 14, 0.0, 0.35, 0.025, 0.3, 0.12, 3.0)
					sf.set_meta("ring", _ring(sf, GadgetModels.accent("speed_skates"), 0.35, 0.08, 0.15))
					_skate_fx[a.tag] = sf
				var s: MeshInstance3D = _skate_fx[a.tag]
				s.position = at + Vector3(0, 0.05, 0)
				s.set_instance_shader_parameter("age", _t * (2.6 if a.walking else 0.8))
				s.visible = true
				var lay: int = g.heist.self_layers.get(a, 1) if g.heist else 1
				if int(s.get_meta("layer", 1)) != lay:
					Heist3D.set_layers(s, lay)
					s.set_meta("layer", lay)
			if int(b.get("box", 0)) > g.level.tick:
				seen[a.tag] = true
				if not _boxes.has(a.tag):
					_boxes[a.tag] = _make_box()
				var bx: Node3D = _boxes[a.tag]
				# not over your own first-person camera (same layer trick as the crew's bodies)
				var lay: int = g.heist.self_layers.get(a, 1) if g.heist else 1
				if int(bx.get_meta("layer", 1)) != lay:
					Heist3D.set_layers(bx, lay)
					bx.set_meta("layer", lay)
				bx.position = at
				bx.rotation.y = lerp_angle(bx.rotation.y, Heist3D.yaw_of(a.facing), 0.2)
				var still: bool = not a.walking
				var k := Gfx.now() - float(bx.get_meta("at", 0.0))
				var pop := pop_scale(minf(k, 0.3)) if k < 0.3 else Vector3.ONE
				bx.scale = pop * Vector3(1.0, 1.0 + (0.0 if still else 0.06 * sin(_t * 18.0)), 1.0)
				(bx.get_meta("eyes") as Node3D).visible = not still
	for k in _boxes.keys():
		if not seen.has(k):
			(_boxes[k] as Node3D).queue_free()
			_boxes.erase(k)
	for k in _skate_fx.keys():
		if not skating.has(k):
			(_skate_fx[k] as Node3D).queue_free()
			_skate_fx.erase(k)


func _make_box() -> Node3D:
	var root := Node3D.new()
	add_child(root)
	root.set_meta("at", Gfx.now())
	var m := PropMesh.new()
	m.col = GadgetModels.KRAFT
	m.box("matte", Vector3(0.95, 0.85, 0.95), Vector3(0, 0.43, 0), 0.03)
	m.col = GadgetModels.KRAFT.darkened(0.08)
	m.box("matte", Vector3(0.96, 0.03, 0.3), Vector3(0, 0.86, 0.33), 0.01)
	m.box("matte", Vector3(0.96, 0.03, 0.3), Vector3(0, 0.86, -0.33), 0.01)
	m.col = Color(0.86, 0.8, 0.64)
	m.box("matte", Vector3(0.6, 0.014, 0.12), Vector3(0, 0.875, 0), 0.004)
	m.col = Gfx.GOLD
	m.box("gold", Vector3(0.012, 0.1, 0.96), Vector3(0.476, 0.43, 0), 0.0)
	m.col = Color(0.3, 0.2, 0.12)
	m.box("matte", Vector3(0.012, 0.22, 0.05), Vector3(-0.48, 0.45, 0), 0.0)
	m.box("matte", Vector3(0.012, 0.05, 0.16), Vector3(-0.48, 0.55, 0), 0.0, Vector3(PI / 4, 0, 0))
	var mi := MeshInstance3D.new()
	mi.mesh = m.commit()
	root.add_child(mi)
	var eyes := Node3D.new()
	root.add_child(eyes)
	eyes.position = Vector3(0, 0.62, -0.48)
	_mi(Cute.box(Vector3(0.4, 0.1, 0.02)), Cute.pbr(Color(0.05, 0.05, 0.05)), eyes)
	for x in [-0.08, 0.08]:
		_mi(Cute.sphere(0.03), Heist3D.glow_mat(Color(1, 1, 1), 1.5), eyes, Vector3(x, 0, -0.01))
	root.set_meta("eyes", eyes)
	return root


## Guards a sticky cam sees: an X-ray marker over them, visible through walls.
func _update_marks(g, gear: Gear, show: bool) -> void:
	var idx: Array = Gadgets.watched_guards(gear, g.level) if show else []
	while _marks.size() < idx.size():
		var l := Label3D.new()
		l.text = "●" if OS.has_feature("web") else "◉"     # (the browser has no system font with ◉: the UI font's dot)
		l.font = Gfx.bold()
		l.font_size = 64
		l.pixel_size = 0.006
		l.modulate = CAM_COL
		l.outline_size = 12
		l.outline_modulate = Color(0, 0, 0, 0.8)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.render_priority = 10
		add_child(l)
		_marks.append(l)
	for i in _marks.size():
		var l: Label3D = _marks[i]
		l.visible = i < idx.size()
		if l.visible:
			var gd: Dictionary = g.level.guards[idx[i]]
			l.position = Heist3D.p3(gd["pos"], 2.6 + 0.06 * sin(_t * 4.0))


# ---------------------------------------------------------------- minimap

func _draw_minimap() -> void:
	var g = _game()
	if g == null or g.level == null or g.level.gear == null:
		return
	if g.state_name() in ["TITLE", "LOBBY", "BRIEFING"]:
		return
	var gear: Gear = g.level.gear
	for e in gear.fx:
		var p: Vector2 = e["pos"]
		match String(e["k"]):
			"emp":
				_mini.draw_circle(p, e["r"], Color(EMP_COL, 0.16))
				_mini.draw_arc(p, e["r"], 0, TAU, 28, Color(EMP_COL, 0.8), 2.0)
			"veil":
				_mini.draw_circle(p, e["r"], Color(Gfx.GHOST_TINT, 0.16))
				_mini.draw_arc(p, e["r"], 0, TAU, 28, Color(Gfx.GHOST_TINT, 0.8), 2.0)
			"jam":
				_mini.draw_arc(p, e["r"], 0, TAU, 32, Color(JAM_COL, 0.7), 2.0)
			"goo":
				_mini.draw_circle(p, Gadgets.GOO_R, Color(GOO_COL, 0.7))
			"dot":
				_mini.draw_circle(p, 4.0, DOT_COL)
				_mini.draw_arc(p, 7.0 + 2.0 * sin(_t * 9.0), 0, TAU, 12, Color(DOT_COL, 0.6), 1.5)
			"decoy":
				_mini.draw_circle(p, 5.0, GadgetModels.EGG)
				_mini.draw_arc(p, 8.0 + fmod(_t * 20.0, 14.0), 0, TAU, 16, Color(1, 0.85, 0.4, 0.7), 1.5)
			"cam":
				var pts := PackedVector2Array([p])
				var fov: float = e["fov"]
				for i in 13:
					pts.append(p + Vector2.from_angle(float(e["dir"]) - fov * 0.5 + fov * i / 12.0) * float(e["r"]))
				_mini.draw_colored_polygon(pts, Color(CAM_COL, 0.1))
				_mini.draw_circle(p, 3.5, CAM_COL)
			"anchor":
				_mini.draw_arc(p, 7.0, 0, TAU, 16, Gfx.GHOST_TINT, 2.0)
