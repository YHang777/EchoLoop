extends Node3D
## Visual only: smoke clouds (GadgetModels' smoke shader) and door wedges (the Door Wedge
## model) in the 3D world and on the minimap.
## Reads level.gear every frame; never changes the simulation.

var prog                       # Progression
var _puffs: Array = []         # MeshInstance3D pool (one per cloud)
var _wedges: Array = []
var _mini: Node2D
const PUFFS := 12             # puffs per cloud at High particle density (fewer on Low)


func _game():
	return prog.game if prog else null


func _process(_delta: float) -> void:
	var g = _game()
	if g == null or g.level == null:
		return
	if _mini == null and g.minimap_vp != null:
		_mini = Node2D.new()
		_mini.z_index = 2
		_mini.draw.connect(_draw_minimap)
		g.minimap_vp.add_child(_mini)
	var gear: Gear = g.level.gear
	var clouds: Array = gear.clouds if gear else []
	var show: bool = g.state_name() in ["PLAYING", "FAILED", "WON", "REWIND"]
	# smoke: one billowing cloud mesh per charge (GadgetModels "smoke" shader: puffs placed and
	# grown on the GPU, lit top edge, soft where they meet the floor); one shared material
	var need := clouds.size() if show else 0
	while _puffs.size() < need:
		var m := MeshInstance3D.new()
		m.mesh = GadgetModels.burst_mesh(GadgetModels.density(PUFFS))
		m.material_override = GadgetModels.fx_mat("smoke")
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_puffs.append(m)
	var frac: float = Engine.get_physics_interpolation_fraction()
	for i in _puffs.size():
		var m: MeshInstance3D = _puffs[i]
		if i >= need:
			m.visible = false
			continue
		var cl: Dictionary = clouds[i]
		var t0 := int(cl.get("t0", int(cl["until"]) - Gear.SMOKE_TICKS))
		var age := (float(g.level.tick) + frac - t0) / 60.0
		var life := float(int(cl["until"]) - t0) / 60.0
		m.visible = true
		m.position = Heist3D.p3(cl["pos"], 0.0)
		m.set_instance_shader_parameter("age", age)
		m.set_instance_shader_parameter("life", life)
		m.set_instance_shader_parameter("radius", float(cl.get("r", Gear.SMOKE_RADIUS)) * Heist3D.S)
	# door wedges: a small amber wedge on the floor of the door cell
	var wedged: Array = []
	if gear and show:
		for dr in g.level.doors:
			if dr.get("wedged", false):
				wedged.append(dr["cell"])
	while _wedges.size() < wedged.size():
		var m := GadgetModels.node("door_wedge")
		m.scale = Vector3.ONE * 2.6
		add_child(m)
		_wedges.append(m)
	for i in _wedges.size():
		var m: MeshInstance3D = _wedges[i]
		m.visible = i < wedged.size()
		if m.visible:
			m.position = Heist3D.c3(wedged[i], 0.0) + Vector3(0.55, 0, 0.55)
	if _mini:
		_mini.queue_redraw()


func _draw_minimap() -> void:
	var g = _game()
	if g == null or g.level == null or g.level.gear == null:
		return
	if g.state_name() in ["TITLE", "LOBBY", "BRIEFING"]:
		return
	var gear: Gear = g.level.gear
	for cl in gear.clouds:
		var left := clampf((int(cl["until"]) - g.level.tick) / 60.0, 0.0, 1.0)
		_mini.draw_circle(cl["pos"], float(cl.get("r", Gear.SMOKE_RADIUS)), Color(0.8, 0.82, 0.88, 0.42 * left))
		_mini.draw_arc(cl["pos"], float(cl.get("r", Gear.SMOKE_RADIUS)), 0, TAU, 28, Color(1, 1, 1, 0.5 * left), 2.0)
	for dr in g.level.doors:
		if dr.get("wedged", false):
			var c := Level.center(dr["cell"])
			_mini.draw_colored_polygon(PackedVector2Array([c + Vector2(-9, 7), c + Vector2(9, 7), c + Vector2(9, -3)]), Gfx.GOLD)
