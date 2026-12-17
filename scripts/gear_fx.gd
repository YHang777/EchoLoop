extends Node3D
## Visual only: smoke clouds and door wedges in the 3D world and on the minimap.
## Reads level.gear every frame; never changes the simulation.

var prog                       # Progression
var _puffs: Array = []         # MeshInstance3D pool (one cloud = PUFFS of them)
var _wedges: Array = []
var _mat: StandardMaterial3D
var _wedge_mat: StandardMaterial3D
var _mini: Node2D
const PUFFS := 12


func _ready() -> void:
	# soft round puff: a radial gradient on a camera-facing quad
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	grad.add_point(0.45, Color(1, 1, 1, 0.75))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	_mat = StandardMaterial3D.new()
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_mat.albedo_texture = tex
	_mat.albedo_color = Color(0.74, 0.77, 0.82, 0.5)
	_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_mat.proximity_fade_enabled = true
	_mat.proximity_fade_distance = 0.6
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
		var qm := QuadMesh.new()
		qm.size = Vector2(1, 1)
		m.mesh = qm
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
		var age := (float(g.level.tick) + frac - int(cl.get("t0", int(cl["until"]) - Gear.SMOKE_TICKS))) / 60.0
		var life := float(int(cl["until"]) - int(cl.get("t0", int(cl["until"]) - Gear.SMOKE_TICKS))) / 60.0
		var grow := clampf(age / 0.35, 0.0, 1.0)
		var fade := clampf((life - age) / 1.0, 0.0, 1.0)
		var a := TAU * k / 5.0 + float(k / 5) * 0.6 + float(cl["pos"].x) * 0.01 + age * 0.15
		var ring := float(k / 5)                       # 0, 1, 2: low, middle, top layer
		var rr := (0.95 - ring * 0.3) * grow * float(cl.get("r", Gear.SMOKE_RADIUS)) / Gear.SMOKE_RADIUS
		var pos: Vector2 = cl["pos"]
		var base := Heist3D.p3(pos, 0.0)
		m.visible = true
		m.position = base + Vector3(cos(a) * rr, 0.4 + ring * 0.7 + 0.12 * sin(a * 2.0 + age * 1.3) + age * 0.06, sin(a) * rr)
		m.scale = Vector3.ONE * (2.8 - ring * 0.4) * (0.3 + 0.7 * grow) * (1.0 + age * 0.06)
		(m.material_override as StandardMaterial3D).albedo_color.a = (0.55 - ring * 0.08) * fade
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
		_mini.draw_circle(cl["pos"], float(cl.get("r", Gear.SMOKE_RADIUS)), Color(0.8, 0.82, 0.88, 0.42 * left))
		_mini.draw_arc(cl["pos"], float(cl.get("r", Gear.SMOKE_RADIUS)), 0, TAU, 28, Color(1, 1, 1, 0.5 * left), 2.0)
	for dr in g.level.doors:
		if dr.get("wedged", false):
			var c := Level.center(dr["cell"])
			_mini.draw_colored_polygon(PackedVector2Array([c + Vector2(-9, 7), c + Vector2(9, 7), c + Vector2(9, -3)]), Gfx.GOLD)
