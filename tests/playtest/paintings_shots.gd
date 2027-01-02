extends SceneTree
## The heists' eight paintings side by side (scripts/props/wall_art.gd). GPU. Writes shots/paintings.png.


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.3, 0.28, 0.3)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 1.0
	w.add_child(env)
	for v in 8:
		for kind in ["main", "detail"]:
			var mesh = PropLib.get_prop("museum_painting", v).get(kind)
			if mesh == null:
				continue
			var m := MeshInstance3D.new()
			m.mesh = mesh
			m.position = Vector3((v % 4) * 2.1 - 3.15, 1.0 - (v / 4) * 1.7 - 1.4, 0)
			w.add_child(m)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.1, 5.4)
	cam.fov = 40
	w.add_child(cam)
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/paintings.png")
	quit()
