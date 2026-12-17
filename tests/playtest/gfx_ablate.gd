extends "res://tests/shots.gd"
## GPU cost of each piece of the cinematic look (heist3d.gd / look.gd) at 1920x1080:
## the 3D viewport's measured GPU time with each piece switched off in turn (H4 + a dealt job).
## Run: godot --path . --resolution 1920x1080 --script res://tests/playtest/gfx_ablate.gd -- --no-save

var rid: RID


func _gpu(frames := 90) -> float:
	await _wait(20)
	var t := 0.0
	for i in frames:
		await RenderingServer.frame_post_draw
		t += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	return t / frames


func _shots() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait(5)
	for job in ["h4", "lg2"]:
		if job == "h4":
			game.set_players(2)
			game.load_level(3)
		else:
			var seed := LevelGen.deal(2, 2, 310, false)
			game.set_players(2)
			game.run_cmd("level", (LevelGen.JOB0 + 2) | (seed << 8))
		game.start_turn()
		game.freeze_ticks = 0
		var h: Heist3D = game.heist
		rid = game.views[0].vp.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid, true)
		_look(0.0, -0.08)
		var env: Environment = h._env_node.environment
		var cam: Camera3D = game.views[0].cam
		var mats := {}
		for mmi in h.find_children("*", "MultiMeshInstance3D", true, false):
			if mmi.material_override is ShaderMaterial:
				mats[mmi] = mmi.material_override
		var plain := Cute.pbr(Color(0.5, 0.5, 0.5))
		var sh: Array = h._lamps.filter(func(l): return l.shadow_enabled)
		var toggles := {
			"pcss": func(on): for l in sh: l.light_size = 0.12 if on else 0.0,
			"probes": func(on): h._probes.visible = on,
			"windows": func(on): for w in h._windows: w["light"].visible = on,
			"post": func(on): cam.get_node("LookPost").visible = on,
			"lamp_shadows": func(on): for l in sh: l.shadow_enabled = on,
			"volfog": func(on): env.volumetric_fog_enabled = on,
			"surface_shaders": func(on): for m in mats: m.material_override = mats[m] if on else plain,
		}
		await _gpu()
		var out := {}
		var base := 0.0
		for k in toggles:
			var d := 0.0
			for r in 5:
				var b0 := await _gpu(60)
				toggles[k].call(false)
				d += b0 - await _gpu(60)
				toggles[k].call(true)
				base += b0
			out[k] = d / 5.0
		base /= 5.0 * toggles.size()
		var s := "%s base %.2f ms |" % [job, base]
		for k in out: s += " %s %.2f" % [k, out[k]]
		print(s)
	quit()
