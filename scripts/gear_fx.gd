extends Node3D
## Visual only: smoke clouds and door wedges in the 3D world and on the minimap.
## Reads level.gear every frame; never changes the simulation.

var prog                       # Progression
var _puffs: Array = []         # MeshInstance3D pool (one cloud = PUFFS of them)
var _wedges: Array = []
var _mat: StandardMaterial3D
var _wedge_mat: StandardMaterial3D
var _mini: Node2D
const PUFFS := 7


func _ready() -> void:
	_mat = StandardMaterial3D.new()
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_mat.albedo_color = Color(0.78, 0.8, 0.84, 0.55)
	_mat.roughness = 1.0
	_mat.cull_mode = BaseMaterial3D.CULL_BACK
	_wedge_mat = StandardMaterial3D.new()
	_wedge_mat.albedo_color = Gfx.GOLD
	_wedge_mat.emission_enabled = true
	_wedge_mat.emission = Gfx.GOLD * 0.35
	_wedge_mat.roughness = 0.45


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
	# smoke puffs: grow quickly, drift up a little, fade out over the last second
	var need := clouds.size() * PUFFS if show else 0
	while _puffs.size() < need:
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 1.0
		sm.radial_segments = 16
		sm.rings = 8
		m.mesh = sm
		m.material_override = _mat.duplicate()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_puffs.append(m)
	var frac: float = Engine.get_physics_interpolation_fraction()
	for i in _puffs.size():
		var m: MeshInstance3D = _puffs[i]
		if i >= need:
			m.visible = false
			continue
		var cl: Dictionary = clouds[i / PUFFS]
		var k := i % PUFFS
		var age := (float(g.level.tick) + frac - (int(cl["until"]) - Gear.SMOKE_TICKS)) / 60.0
		var life := float(Gear.SMOKE_TICKS) / 60.0
		var grow := clampf(age / 0.35, 0.0, 1.0)
		var fade := clampf((life - age) / 1.0, 0.0, 1.0)
		var a := TAU * k / PUFFS + float(cl["pos"].x) * 0.01
		var rr := (0.0 if k == 0 else 1.05) * grow
		var pos: Vector2 = cl["pos"]
		var base := Heist3D.p3(pos, 0.0)
		m.visible = true
		m.position = base + Vector3(cos(a) * rr, 0.75 + 0.35 * sin(a * 2.0 + age) + age * 0.08, sin(a) * rr)
		m.scale = Vector3.ONE * (2.1 if k == 0 else 1.55) * (0.35 + 0.65 * grow) * (1.0 + age * 0.05)
		(m.material_override as StandardMaterial3D).albedo_color.a = 0.62 * fade
	# door wedges: a small amber wedge on the floor of the door cell
	var wedged: Array = []
	if gear and show:
		for dr in g.level.doors:
			if dr.get("wedged", false):
				wedged.append(dr["cell"])
	while _wedges.size() < wedged.size():
		var m := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.left_to_right = 1.0
		pm.size = Vector3(0.55, 0.22, 0.32)
		m.mesh = pm
		m.material_override = _wedge_mat
		add_child(m)
		_wedges.append(m)
	for i in _wedges.size():
		var m: MeshInstance3D = _wedges[i]
		m.visible = i < wedged.size()
		if m.visible:
			m.position = Heist3D.c3(wedged[i], 0.11) + Vector3(0.55, 0, 0.55)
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
		_mini.draw_circle(cl["pos"], Gear.SMOKE_RADIUS, Color(0.8, 0.82, 0.88, 0.42 * left))
		_mini.draw_arc(cl["pos"], Gear.SMOKE_RADIUS, 0, TAU, 28, Color(1, 1, 1, 0.5 * left), 2.0)
	for dr in g.level.doors:
		if dr.get("wedged", false):
			var c := Level.center(dr["cell"])
			_mini.draw_colored_polygon(PackedVector2Array([c + Vector2(-9, 7), c + Vector2(9, 7), c + Vector2(9, -3)]), Gfx.GOLD)
