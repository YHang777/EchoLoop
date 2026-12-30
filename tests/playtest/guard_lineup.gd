extends SceneTree
## Guard review (docs/ART_BIBLE.md "Guards"): every guard type side by side, in the calm,
## curious and alarm states, so the threat lights can be judged together.
## Run:  godot --path . --script res://tests/playtest/guard_lineup.gd -- --no-save [tag=new] [art=old] [walk] [nobake]
## Writes shots/art_guards_<tag>_<state>.png (gitignored).

const TYPES := ["guard", "sleepy", "hound", "chief", "drone", "watcher", "pup", "cat"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var tag := "new"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
	var vp := SubViewport.new()
	vp.size = Vector2i(2400, 720)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var w := Node3D.new()
	vp.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.05, 0.06, 0.08)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.45, 0.52, 0.66)
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.environment.glow_enabled = true
	env.environment.glow_hdr_threshold = 1.35
	w.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.7, 0.45, 0)
	key.light_color = Color(1.0, 0.8, 0.6)
	key.light_energy = 1.1
	key.shadow_enabled = true
	w.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(-0.35, 2.7, 0)
	rim.light_color = Color(0.55, 0.7, 1.0)
	rim.light_energy = 0.8
	w.add_child(rim)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 12)
	floor.mesh = pm
	floor.material_override = Cute.pbr(Color(0.2, 0.2, 0.23), 0.8)
	w.add_child(floor)
	var cam := Camera3D.new()
	cam.fov = 26
	w.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.7, 10.0), Vector3(0, 1.05, 0))
	var figs: Array = []
	for i in TYPES.size():
		var t: String = TYPES[i]
		var c: Dictionary = GuardModels.make(t) if GuardModels.has_model(t) else (Cute.watchman() if Art.new_look() else Cute.guard())
		c["kind"] = c.get("kind", t)
		var n0: int = c["root"].find_children("*", "MeshInstance3D", true, false).size()
		if not ("nobake" in OS.get_cmdline_user_args()):
			GuardModels.bake(c, t)
		Cute.guard_rim(c["root"])
		print("%s: %d parts, %d draws" % [t, n0, c["root"].find_children("*", "MeshInstance3D", true, false).size()])
		w.add_child(c["root"])
		(c["root"] as Node3D).position = Vector3((i - (TYPES.size() - 1) * 0.5) * 1.75, 0, 0)
		(c["root"] as Node3D).rotation.y = PI + 0.25      # face the camera, a little turned
		figs.append(c)
	# walk: four moments of a stride per type, stacked (feet planted, body rolling over them)
	if "walk" in OS.get_cmdline_user_args():
		var sheet := Image.create(2400, 720 * 4, false, Image.FORMAT_RGBA8)
		var wt := 0.0
		for f in 60:
			wt += 1.0 / 30.0
			for c: Dictionary in figs:
				(c["root"] as Node3D).rotation.y = PI / 2 + 0.35
				c["pace"] = 1.3
				if GuardModels.has_model(String(c["kind"])):
					GuardModels.animate(c, {}, 1.0 / 30.0, wt, 0.0, false, true)
				else:
					Cute.animate_guard(c, 1.0 / 30.0, wt, false, 0.0)
			await process_frame
			if f >= 48 and f % 3 == 0:
				await RenderingServer.frame_post_draw
				var im := vp.get_texture().get_image()
				im.convert(Image.FORMAT_RGBA8)
				sheet.blit_rect(im, Rect2i(0, 0, 2400, 720), Vector2i(0, 720 * ((f - 48) / 3)))
		sheet.save_png("res://shots/art_guards_%s_walk.png" % tag)
		quit()
		return
	for st in [["calm", 0.0, false], ["curious", 0.6, false], ["alarm", 1.0, true]]:
		var tt := 0.0
		for f in 50:
			tt += 1.0 / 30.0
			for c: Dictionary in figs:
				if GuardModels.has_model(String(c["kind"])):
					GuardModels.animate(c, {}, 1.0 / 30.0, tt, 1.0 if st[2] else st[1], false, false)
				else:
					Cute.animate_guard(c, 1.0 / 30.0, tt, st[2], st[1])
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("res://shots/art_guards_%s_%s.png" % [tag, st[0]])
	quit()
