extends "res://tests/playtest/bench.gd"
## Briefing overview ablation on a dealt job (where the CPU frame goes before the loop starts).
## Run: godot --path . --resolution 1920x1080 --script res://tests/playtest/perf_brief.gd -- --no-save [gen=3]

func _main() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await _wait(20)
	_sim_loop()
	var tier := 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("gen="):
			tier = int(a.substr(4))
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	setup_heist(LevelGen.JOB0 + tier, rng)
	await _wait(60)
	var h = game.heist
	for rep in 2:
		await measure("briefing", 2.0)
		await measure("minimap frozen", 2.0, func(_i): game._minimap_t = 1e9)
		game._minimap_t = 0.0
		game.hud.visible = false
		await measure("hud hidden", 2.0)
		game.hud.visible = true
		h.visible = false
		await measure("heist 3D hidden", 2.0)
		h.visible = true
		game.set_process(false)
		await measure("game._process off", 2.0)
		game.set_process(true)
		var lights: Array = h.find_children("*", "Light3D", true, false).filter(func(l): return l.visible and not (l in h._lamps) and not l is DirectionalLight3D)
		for l in lights:
			l.visible = false
		await measure("%d non-lamp lights hidden" % lights.size(), 2.0)
		for l in lights:
			l.visible = true
		var lbl: Array = h.find_children("*", "Label3D", true, false).filter(func(l): return l.visible)
		for l in lbl:
			l.visible = false
		await measure("%d labels hidden" % lbl.size(), 2.0)
		for l in lbl:
			l.visible = true
		for c in h._chars.values():
			c["root"].visible = false
		await measure("bodies hidden", 2.0)
	var f := FileAccess.open("res://tests/playtest/perf_brief_log.txt", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	quit()
