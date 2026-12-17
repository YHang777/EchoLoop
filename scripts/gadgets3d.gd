extends Node3D
## Visual only: every gadget effect in the 3D world and on the minimap (smoke and wedges
## stay in gear_fx.gd). Reads level.gear every frame; never changes the simulation.
##   decoy  a speckled egg that hops and sends out chirp rings
##   emp    a puck with a blue crackle dome over its reach
##   dart   a streak to the target          line   the grapple rope
##   cam    a little stuck-on camera with a red eye and a faint view fan
##   anchor a violet ring on the floor      veil   a shimmering ghost-tint dome
##   magnet a pull beam                     jam    a blinking box with static rings
##   goo    a glossy green puddle
## On actors: the cardboard box (over a boxed crew member), skate sparks.
## On guards: Zzz for darted / napping guards (heist3d bubbles), goo at stuck feet, an
## X-ray marker over guards a sticky cam is watching.

var prog                       # Progression
var _nodes := {}               # fx key -> {root, parts...}
var _boxes := {}               # actor tag -> Node3D
var _marks: Array = []         # Label3D pool: sticky-cam X-ray markers over guards
var _mini: Node2D
var _t := 0.0

const EGG := Color(0.98, 0.93, 0.8)
const EMP_COL := Color(0.35, 0.7, 1.0)
const GOO_COL := Color(0.45, 0.95, 0.35)
const JAM_COL := Color(1.0, 0.55, 0.25)
const CAM_COL := Color(1.0, 0.3, 0.3)


func _game():
	return prog.game if prog else null


func _key(e: Dictionary) -> String:
	return "%s:%d:%s" % [e["k"], int(e["t0"]), e.get("by", "")]


func _process(delta: float) -> void:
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
				_nodes[k] = _make(e)
			_update(_nodes[k], e, g.level)
	for k in _nodes.keys():
		if not live.has(k):
			(_nodes[k]["root"] as Node3D).queue_free()
			_nodes.erase(k)
	_update_actors(g, gear, show)
	_update_marks(g, gear, show)
	if _mini:
		_mini.queue_redraw()


# ---------------------------------------------------------------- building

func _mat(col: Color, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	return Cute.pbr(col, rough, metal)


func _clear(col: Color, a: float, unshaded := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col, a)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _mi(mesh: Mesh, mat: Material, parent: Node3D, pos := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.scale = scl
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m


func _ring(r: float, col: Color, a: float, parent: Node3D) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = r * 0.975        # thin: rings scale in x/z only (flat())
	tm.outer_radius = r
	tm.rings = 32
	tm.ring_segments = 6
	var m := _mi(tm, _clear(col, a), parent)
	return m


func _line(parent: Node3D, col: Color, a: float, w := 0.03) -> MeshInstance3D:
	return _mi(Cute.box(Vector3(w, w, 1.0)), _clear(col, a), parent)


func _make(e: Dictionary) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var n := {"root": root}
	match String(e["k"]):
		"decoy":
			var egg := Node3D.new()
			root.add_child(egg)
			_mi(Cute.sphere(0.16), Cute.satin(EGG, 0.4), egg, Vector3(0, 0.2, 0), Vector3(0.85, 1.1, 0.85))
			for i in 5:
				var a := TAU * i / 5.0
				_mi(Cute.sphere(0.03), _mat(Color(0.55, 0.42, 0.3)), egg, Vector3(cos(a) * 0.12, 0.22 + 0.06 * sin(i * 2.1), sin(a) * 0.12))
			_mi(Cute.sphere(0.035), Heist3D.glow_mat(Color(1.0, 0.85, 0.3), 4.0), egg, Vector3(0, 0.38, 0))
			n["egg"] = egg
			n["rings"] = [_ring(0.5, Color(1.0, 0.85, 0.4), 0.8, root), _ring(0.5, Color(1.0, 0.85, 0.4), 0.8, root)]
		"emp":
			_mi(Cute.cyl(0.18, 0.06), _mat(Color(0.12, 0.13, 0.16), 0.3, 0.6), root, Vector3(0, 0.03, 0))
			_mi(Cute.cyl(0.12, 0.02), Heist3D.glow_mat(EMP_COL, 5.0), root, Vector3(0, 0.07, 0))
			var dome := _mi(Cute.sphere(1.0), _clear(EMP_COL, 0.08), root)
			n["dome"] = dome
			n["ring"] = _ring(1.0, EMP_COL, 0.6, root)
			var arcs: Array = []
			for i in 4:
				arcs.append(_line(root, Color(0.7, 0.9, 1.0), 0.9, 0.025))
			n["arcs"] = arcs
		"dart", "magnet":
			var col := Color(0.95, 0.95, 0.6) if e["k"] == "dart" else Color(0.9, 0.35, 0.35)
			n["beam"] = _line(root, col, 0.9, 0.035 if e["k"] == "dart" else 0.06)
		"line":
			n["beam"] = _line(root, Color(0.85, 0.75, 0.55), 1.0, 0.03)
			n["hook"] = _mi(Cute.sphere(0.07), _mat(Color(0.6, 0.62, 0.66), 0.25, 0.8), root)
		"cam":
			var head := Node3D.new()
			root.add_child(head)
			head.position = Vector3(0, 1.4, 0)
			_mi(Cute.box(Vector3(0.16, 0.12, 0.2)), Cute.satin(Color(0.92, 0.92, 0.95), 0.4), head)
			_mi(Cute.cyl(0.05, 0.05), _mat(Color(0.05, 0.05, 0.08), 0.2), head, Vector3(0, 0, -0.11))
			_mi(Cute.sphere(0.03), Heist3D.glow_mat(CAM_COL, 5.0), head, Vector3(0.05, 0.05, -0.1))
			_mi(Cute.sphere(0.06), _mat(GOO_COL.darkened(0.3), 0.2), head, Vector3(0, 0, 0.12))
			var fan := ImmediateMesh.new()
			var fm := _mi(fan, _clear(CAM_COL, 0.07), root)
			n["fan"] = fm
			n["head"] = head
			_fan(fan, e)
		"anchor":
			n["ring"] = _ring(0.45, Gfx.GHOST_TINT, 0.85, root)
			n["ring2"] = _ring(0.3, Gfx.GHOST_TINT, 0.5, root)
			_mi(Cute.cyl(0.03, 0.5), Heist3D.glow_mat(Gfx.GHOST_TINT, 3.0), root, Vector3(0, 0.25, 0))
		"veil":
			n["dome"] = _mi(Cute.sphere(1.0), _clear(Gfx.GHOST_TINT, 0.12), root)
			n["ring"] = _ring(1.0, Gfx.GHOST_TINT, 0.55, root)
		"jam":
			_mi(Cute.box(Vector3(0.28, 0.2, 0.2)), _mat(Color(0.2, 0.2, 0.24), 0.4, 0.4), root, Vector3(0, 0.1, 0))
			_mi(Cute.cyl(0.012, 0.45), _mat(Color(0.7, 0.7, 0.75), 0.3, 0.8), root, Vector3(0.08, 0.42, 0))
			n["led"] = _mi(Cute.sphere(0.035), Heist3D.glow_mat(JAM_COL, 5.0), root, Vector3(0.08, 0.66, 0))
			n["rings"] = [_ring(1.0, JAM_COL, 0.5, root), _ring(1.0, JAM_COL, 0.5, root)]
		"goo":
			var gm := Cute.satin(GOO_COL, 0.08)
			n["blob"] = _mi(Cute.sphere(0.5), gm, root, Vector3(0, 0.0, 0), Vector3(1.0, 0.09, 0.85))
			for i in 4:
				var a := TAU * i / 4.0 + 0.4
				_mi(Cute.sphere(0.12), gm, root, Vector3(cos(a) * 0.45, 0.0, sin(a) * 0.4), Vector3(1, 0.3, 1))
	return n


func _fan(im: ImmediateMesh, e: Dictionary) -> void:
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var r: float = float(e["r"]) * Heist3D.S
	var fov: float = e["fov"]
	var steps := 16
	var a0: float = float(e["dir"]) - fov * 0.5
	for i in steps:
		var a1 := a0 + fov * i / steps
		var a2 := a0 + fov * (i + 1) / steps
		im.surface_add_vertex(Vector3(0, 0.03, 0))      # a faint wedge on the floor, not a tent
		im.surface_add_vertex(Vector3(cos(a1) * r, 0.03, sin(a1) * r))
		im.surface_add_vertex(Vector3(cos(a2) * r, 0.03, sin(a2) * r))
	im.surface_end()


# ---------------------------------------------------------------- per frame

func flat(k: float) -> Vector3:
	return Vector3(k, 1.0, k)


func _beam(m: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	if d.length() < 0.01:
		m.visible = false
		return
	m.visible = true
	m.position = (a + b) * 0.5
	m.look_at_from_position(m.position, b, Vector3.UP if absf(d.normalized().y) < 0.99 else Vector3.RIGHT)
	m.scale = Vector3(1, 1, d.length())


func _update(n: Dictionary, e: Dictionary, level: Level) -> void:
	var root: Node3D = n["root"]
	var frac: float = Engine.get_physics_interpolation_fraction()
	var age := (float(level.tick) + frac - float(e["t0"])) / 60.0
	var left := (float(e["until"]) - float(level.tick) - frac) / 60.0
	var fade := clampf(left / 0.6, 0.0, 1.0)
	root.position = Heist3D.p3(e["pos"], 0.0)
	match String(e["k"]):
		"decoy":
			var egg: Node3D = n["egg"]
			var hop := absf(sin(age * TAU * 2.0)) * 0.12
			egg.position.y = hop
			egg.rotation.z = sin(age * 23.0) * 0.25
			var rings: Array = n["rings"]
			for i in 2:
				var k := fposmod(age * 2.0 + i * 0.5, 1.0)
				var rm: MeshInstance3D = rings[i]
				rm.scale = flat(0.4 + k * float(e["r"]) * Heist3D.S * 0.5)
				rm.position.y = 0.1
				(rm.material_override as StandardMaterial3D).albedo_color.a = (1.0 - k) * 0.7 * fade
		"emp":
			var r: float = float(e["r"]) * Heist3D.S
			var grow := clampf(age / 0.25, 0.0, 1.0)
			var dome: MeshInstance3D = n["dome"]
			dome.scale = Vector3(r, r * 0.55, r) * grow
			(dome.material_override as StandardMaterial3D).albedo_color.a = (0.05 + 0.05 * sin(age * 30.0)) * fade
			var ring: MeshInstance3D = n["ring"]
			ring.scale = flat(maxf(r * grow, 0.01))
			ring.position.y = 0.05
			(ring.material_override as StandardMaterial3D).albedo_color.a = 0.6 * fade
			var arcs: Array = n["arcs"]
			for i in arcs.size():
				var s := int(age * 14.0) + i * 7
				var a := float((s * 37) % 360) * PI / 180.0
				var b := a + 0.6 + float((s * 13) % 50) / 50.0
				var h1 := 0.1 + float((s * 11) % 10) / 10.0 * r * 0.4
				_beam(arcs[i], Vector3(cos(a) * r * 0.8, h1, sin(a) * r * 0.8), Vector3(cos(b) * r * 0.6, h1 * 0.6 + 0.1, sin(b) * r * 0.6))
				(arcs[i] as MeshInstance3D).visible = (arcs[i] as MeshInstance3D).visible and fmod(age * 9.0 + i, 1.0) < 0.45 and fade > 0.1
		"dart", "magnet":
			root.position = Vector3.ZERO
			var k := clampf(age / 0.18, 0.0, 1.0)
			var a := Heist3D.p3(e["pos"], 1.0)
			var b := Heist3D.p3(e["to"], 1.0 if e["k"] == "dart" else 0.4)
			if e["k"] == "dart":
				_beam(n["beam"], a.lerp(b, maxf(0.0, k - 0.35)), a.lerp(b, k))
			else:
				_beam(n["beam"], a, b)
				(n["beam"].material_override as StandardMaterial3D).albedo_color.a = 0.6 * fade
		"line":
			root.position = Vector3.ZERO
			var a := Heist3D.p3(e["pos"], 0.9)
			var b := Heist3D.p3(e["to"], 0.9)
			var k := clampf(age / 0.12, 0.0, 1.0)
			_beam(n["beam"], a, a.lerp(b, k))
			(n["hook"] as Node3D).position = a.lerp(b, k)
			(n["beam"].material_override as StandardMaterial3D).albedo_color.a = fade
		"cam":
			(n["head"] as Node3D).rotation.y = Heist3D.yaw_of(Vector2.from_angle(float(e["dir"])))
			(n["fan"].material_override as StandardMaterial3D).albedo_color.a = 0.035 + 0.015 * sin(_t * 3.0)
		"anchor":
			var pulse := 1.0 + 0.12 * sin(age * 6.0)
			(n["ring"] as Node3D).scale = flat(pulse)
			(n["ring"] as Node3D).position.y = 0.04
			(n["ring2"] as Node3D).position.y = 0.04 + 0.1 * absf(sin(age * 3.0))
			(n["ring"].material_override as StandardMaterial3D).albedo_color.a = 0.85 * fade
		"veil":
			var r: float = float(e["r"]) * Heist3D.S
			var grow := clampf(age / 0.4, 0.0, 1.0)
			(n["dome"] as Node3D).scale = Vector3(r, r * 0.7, r) * grow
			(n["dome"].material_override as StandardMaterial3D).albedo_color.a = (0.08 + 0.05 * sin(age * 5.0)) * fade
			(n["ring"] as Node3D).scale = flat(maxf(r * grow, 0.01))
			(n["ring"] as Node3D).position.y = 0.04
		"jam":
			(n["led"] as Node3D).visible = fmod(age, 0.5) < 0.25
			var rings: Array = n["rings"]
			var r: float = float(e["r"]) * Heist3D.S
			for i in 2:
				var k := fposmod(age * 0.8 + i * 0.5, 1.0)
				(rings[i] as Node3D).scale = flat(maxf(0.2, k * r))
				(rings[i] as Node3D).position.y = 0.6 + k * 0.4
				(rings[i].material_override as StandardMaterial3D).albedo_color.a = (1.0 - k) * 0.5 * fade
		"goo":
			var used := int(e.get("used", 0)) > 0
			(n["blob"] as Node3D).scale = Vector3(1.0 + 0.04 * sin(_t * 2.0), 0.09, 0.85) * (0.5 + 0.5 * fade if used else 1.0)
			root.position.y = 0.01


## The cardboard box over boxed crew; a little sparkle at skating feet.
func _update_actors(g, gear: Gear, show: bool) -> void:
	var seen := {}
	if show:
		for a in g.ghosts + g.lives:
			var b: Dictionary = gear.buffs.get(a.tag, {})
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
				var frac: float = Engine.get_physics_interpolation_fraction()
				bx.position = Heist3D.p3(a.prev_position.lerp(a.position, frac), 0.0)
				bx.rotation.y = lerp_angle(bx.rotation.y, Heist3D.yaw_of(a.facing), 0.2)
				var still: bool = not a.walking
				bx.scale = Vector3(1.0, 1.0 + (0.0 if still else 0.06 * sin(_t * 18.0)), 1.0)
				(bx.get_meta("eyes") as Node3D).visible = not still
	for k in _boxes.keys():
		if not seen.has(k):
			(_boxes[k] as Node3D).queue_free()
			_boxes.erase(k)


func _make_box() -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var card := Cute.satin(Color(0.72, 0.55, 0.34), 0.75)
	_mi(Cute.box(Vector3(0.95, 0.85, 0.95)), card, root, Vector3(0, 0.43, 0))
	var flap := Cute.satin(Color(0.66, 0.5, 0.3), 0.75)
	_mi(Cute.box(Vector3(0.96, 0.03, 0.3)), flap, root, Vector3(0, 0.86, 0.33))
	_mi(Cute.box(Vector3(0.96, 0.03, 0.3)), flap, root, Vector3(0, 0.86, -0.33))
	_mi(Cute.box(Vector3(0.6, 0.012, 0.12)), Cute.satin(Color(0.85, 0.8, 0.65), 0.6), root, Vector3(0, 0.875, 0))
	# a "FRAGILE" arrow on the side
	_mi(Cute.box(Vector3(0.012, 0.22, 0.05)), _mat(Color(0.3, 0.2, 0.12)), root, Vector3(0.48, 0.45, 0))
	var eyes := Node3D.new()
	root.add_child(eyes)
	eyes.position = Vector3(0, 0.62, -0.48)
	_mi(Cute.box(Vector3(0.4, 0.1, 0.02)), _mat(Color(0.05, 0.05, 0.05)), eyes)
	for x in [-0.08, 0.08]:
		_mi(Cute.sphere(0.03), Heist3D.glow_mat(Color(1, 1, 1), 1.5), eyes, Vector3(x, 0, -0.01))
	root.set_meta("eyes", eyes)
	return root


## Guards a sticky cam sees: an X-ray marker over them, visible through walls.
func _update_marks(g, gear: Gear, show: bool) -> void:
	var idx: Array = Gadgets.watched_guards(gear, g.level) if show else []
	while _marks.size() < idx.size():
		var l := Label3D.new()
		l.text = "◉"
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
			"decoy":
				_mini.draw_circle(p, 5.0, EGG)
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
