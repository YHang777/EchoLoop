extends "res://tests/playtest/bench.gd"
## Where the frame goes: H4 (biggest map), 4 players, 12 echoes, live FP. Ablates one
## system at a time. Run: godot --path . --resolution 1920x1080 --script res://tests/playtest/perf_breakdown.gd -- --no-save [h=3]


func _main() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await _wait(20)
	_sim_loop()
	var li := 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("h="):
			li = int(a.substr(2))
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	setup_heist(li, rng)
	prerecord(wander_plans(rng, 4), 60.0)
	_drive = true
	await _wait(30)
	var lk := func(i): look(sin(i / 70.0) * 2.0, -0.08)
	await measure("baseline", 3.0, lk)
	game.hud.visible = false
	await measure("hud hidden", 3.0, lk)
	game.hud.visible = true
	game.prog.set_process(false)
	await measure("prog process off", 3.0, lk)
	game.prog.set_process(true)
	_drive = false
	await measure("sim paused", 3.0, lk)
	game.set_process(false)
	await measure("+game._process off", 3.0, lk)
	game.local_view().vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	await measure("+3D viewport off", 3.0, lk)
	game.local_view().vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	game.set_process(true)
	_drive = true
	# timing of individual pieces (extra calls)
	var t := {}
	for k in ["heist.update", "cameras", "fp_arms", "held", "hud_fast", "hud_slow"]:
		t[k] = 0.0
	var n := 300
	for i in n:
		await process_frame
		var all: Array = game.ghosts + game.lives
		var t0 := Time.get_ticks_usec()
		game.heist.update(0.004, all, game.pings, true)
		var t1 := Time.get_ticks_usec()
		game._update_cameras(0.004)
		var t2 := Time.get_ticks_usec()
		game._update_fp_arms(game.local_view())
		var t3 := Time.get_ticks_usec()
		game._update_held_view(game.local_view())
		var t4 := Time.get_ticks_usec()
		t["heist.update"] += t1 - t0
		t["cameras"] += t2 - t1
		t["fp_arms"] += t3 - t2
		t["held"] += t4 - t3
	for k in t:
		say("  %-14s %.3f ms/frame" % [k, t[k] / n / 1000.0])
	# heist.update sub-parts
	var h = game.heist
	var parts := {"characters": func(): h._update_characters(0.004, game.ghosts + game.lives, true),
		"fog": func(): h._update_fog(), "fans": func(): h._update_fans(), "tells": func(): h._update_tells(),
		"pings": func(): h._update_pings(game.pings)}
	for k in parts:
		var t0 := Time.get_ticks_usec()
		for i in 100:
			parts[k].call()
		say("  heist.%-12s %.3f ms" % [k, (Time.get_ticks_usec() - t0) / 100.0 / 1000.0])
	var c0 := Time.get_ticks_usec()
	for f in h._coop:
		pass
	for i in 100:
		for f in h._coop:
			f.call(0.004)
	say("  heist.coop(%d)    %.3f ms" % [h._coop.size(), (Time.get_ticks_usec() - c0) / 100.0 / 1000.0])
	var s0 := Time.get_ticks_usec()
	for i in 60:
		game.sim_tick(_neutral())
	say("  sim_tick        %.3f ms" % [(Time.get_ticks_usec() - s0) / 60.0 / 1000.0])
	var f := FileAccess.open("res://tests/playtest/perf_breakdown_log.txt", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	quit()
