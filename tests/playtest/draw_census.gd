extends "res://tests/playtest/bench.gd"
## Which visible geometry instances a dealt job's heist holds (where the overview's draws come from).
## Run: godot --path . --resolution 1920x1080 --script res://tests/playtest/draw_census.gd -- --no-save [gen=3]

func _main() -> void:
	var tier := 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("gen="):
			tier = int(a.substr(4))
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	setup_heist(LevelGen.JOB0 + tier, rng)
	await _wait(30)
	var by := {}
	var total := 0
	var surf := 0
	var cam: Camera3D = game.local_view().cam
	var inf := {}
	for id in RenderingServer.instances_cull_convex(cam.get_frustum(), cam.get_world_3d().scenario):
		inf[id] = true
	for n in game.heist.find_children("*", "GeometryInstance3D", true, false):
		if not n.is_visible_in_tree() or not inf.has(n.get_instance_id()):
			continue
		var k: String = n.get_class()
		var s := 1
		if n is MeshInstance3D and n.mesh:
			k += ":" + (n.mesh.resource_name if n.mesh.resource_name != "" else n.mesh.get_class())
			s = n.mesh.get_surface_count()
		elif n is MultiMeshInstance3D:
			k += ":mm"
		elif n is Label3D:
			k = "Label3D"
		var p: Node = n.get_parent()
		var path: String = str(p.name) if p else ""
		if p and p.get_parent() and p.get_parent() != game.heist:
			path = str(p.get_parent().name) + "/" + path
		k += "  <" + path.left(28) + ">"
		by[k] = by.get(k, 0) + 1
		total += 1
		surf += s
	var gn: Node = game.heist.get_parent()
	print("heist parent: %s  script %s" % [gn.name, gn.get_script().resource_path if gn.get_script() else "-"])
	for ch in game.get_children():
		if ch is Node3D:
			print("  game child 3D: %s %s script %s" % [ch.name, ch.get_class(), ch.get_script().resource_path if ch.get_script() else "-"])
	var keys := by.keys()
	keys.sort_custom(func(a, b): return by[a] > by[b])
	print("visible geometry instances in the %s camera: %d (surfaces %d)" % [game.state_name(), total, surf])
	for k in keys.slice(0, 40):
		print("  %5d  %s" % [by[k], k])
	quit()
