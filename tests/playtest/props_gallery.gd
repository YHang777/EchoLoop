extends SceneTree
## Prop library turntable: every wall prop / furniture piece in a lit test room, rendered
## to shots/gallery_<name>.png for close review (needs a GPU):
##   godot --path . --script res://tests/playtest/props_gallery.gd -- --no-save [wall] [furn] [parts]

var vp: SubViewport
var cam: Camera3D
var stage: Node3D


func _initialize() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.1, 0.1, 0.12)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.55, 0.6)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	vp.add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, 2.2, 3.0)
	fill.omni_range = 10
	fill.light_energy = 1.5
	fill.light_color = Color(1, 0.9, 0.8)
	vp.add_child(fill)
	cam = Camera3D.new()
	cam.fov = 45
	vp.add_child(cam)
	_run.call_deferred()


func _clear() -> void:
	if stage:
		stage.free()
	stage = Node3D.new()
	vp.add_child(stage)
	var fl := MeshInstance3D.new()
	fl.mesh = Cute.box(Vector3(30, 0.1, 30))
	fl.material_override = Cute.pbr(Color(0.5, 0.48, 0.45), 0.7)
	fl.position.y = -0.05
	stage.add_child(fl)
	var wall := MeshInstance3D.new()
	wall.mesh = Cute.box(Vector3(30, 4, 0.2))
	wall.material_override = Cute.pbr(Color(0.55, 0.62, 0.58), 0.85)
	wall.position = Vector3(0, 2, -0.1)
	stage.add_child(wall)


func _put(p: Dictionary, t: Transform3D) -> void:
	for k in ["main", "detail"]:
		if p.get(k) != null:
			var mi := MeshInstance3D.new()
			mi.mesh = p[k]
			mi.transform = t
			stage.add_child(mi)


func _shot(name: String, pos: Vector3, look: Vector3) -> void:
	cam.transform = Transform3D(Basis(), pos).looking_at(look, Vector3.UP)
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	vp.get_texture().get_image().save_png("res://shots/gallery_%s.png" % name)
	print("shot gallery_", name)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var all := not ("wall" in args or "furn" in args or "parts" in args)
	if all or "wall" in args:
		var kinds: Array = load("res://tests/props_test.gd").WALL
		for page in range(0, kinds.size(), 6):
			_clear()
			for i in mini(6, kinds.size() - page):
				_put(PropLib.get_prop(kinds[page + i], 0), Transform3D(Basis(), Vector3(-5.0 + i * 2.0, 0, 0)))
			await _shot("wall%d" % (page / 6), Vector3(0, 1.6, 9.0), Vector3(0, 1.0, 0))
	if all or "furn" in args:
		for th in ["bank", "museum", "casino", "docks"]:
			_clear()
			var x := -7.0
			for kind in ["column", "plinth", "cubicle", "slots", "counter", "rack", "containers"]:
				var n := 1 if kind in ["column", "plinth"] else 2
				_put(PropLib.furniture(kind, th, n), Transform3D(Basis(), Vector3(x + n, 0, 2.5)))
				x += n * 2.0 + 0.3
			await _shot("furn_" + th, Vector3(2.5, 6.0, 19.0), Vector3(2.5, 0.8, 2.5))
			await _shot("furn_%s_right" % th, Vector3(7.0, 2.4, 8.5), Vector3(7.5, 0.9, 2.5))
			await _shot("furn_%s_close" % th, Vector3(-2.0, 1.6, 5.2), Vector3(-2.5, 0.9, 2.5))
	if all or "parts" in args:
		_clear()
		var x := -8.0
		for k in PropParts.KINDS:
			if PropParts.has(k):
				_put(PropParts.get_part(k), Transform3D(Basis(), Vector3(x, 0, 2.0)))
				x += 1.15
		await _shot("parts", Vector3(0, 2.6, 12.0), Vector3(0, 0.8, 2.0))
	quit()
