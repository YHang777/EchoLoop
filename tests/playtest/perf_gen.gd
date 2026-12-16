extends "res://tests/playtest/bench.gd"
## Where the frame goes on a dealt job (scripts/levelgen.gd): crew of 4, max echoes. Ablates
## one system at a time in the briefing overview and the live loop, then times the pieces.
## Run: godot --path . --resolution 1920x1080 --script res://tests/playtest/perf_gen.gd -- --no-save [gen=3] [seed=777]


func _main() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await _wait(20)
	_sim_loop()
	var tier := 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("gen="):
			tier = int(a.substr(4))
		if a.begins_with("seed="):
			gen_seed = int(a.substr(5))
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	setup_heist(LevelGen.JOB0 + tier, rng)
	var h = game.heist
	say("== %s (%dx%d)  nodes %d  lights %d" % [game.level.def["name"], game.level.w, game.level.h,
		h.find_children("*", "Node3D", true, false).size(), h.find_children("*", "Light3D", true, false).size()])
	await _wait(30)
	var vp: SubViewport = game.local_view().vp
	# --- briefing
	await measure("briefing", 2.0)
	await prof_frames("briefing")
	game.hud.visible = false
	await measure("briefing hud hidden", 2.0)
	game.hud.visible = true
	game.set_process(false)
	await measure("briefing game._process off", 2.0)
	game.set_process(true)
	if "PROF" in h:
		h.PROF.clear()
	var t0 := Time.get_ticks_usec()
	for i in 100:
		h.update(0.004, game.ghosts + game.lives, game.pings, false)
	say("  briefing heist.update %.3f ms" % [(Time.get_ticks_usec() - t0) / 100.0 / 1000.0])
	if "PROF" in h:
		for k in h.PROF:
			if h.PROF[k] > 2000:
				say("    seg %d  %.3f ms/call" % [k, h.PROF[k] / 1000.0 / 100.0])
	# --- live
	prerecord(wander_plans(rng, 4), 60.0)
	_drive = true
	await _wait(30)
	var lk := func(i): look(sin(i / 70.0) * 2.0, -0.08)
	await measure("live baseline", 3.0, lk)
	await prof_frames("live", lk)
	game.tablet_up = true
	await measure("tablet", 2.0)
	await prof_frames("tablet")
	game.tablet_up = false
	game.hud.visible = false
	await measure("hud hidden", 3.0, lk)
	game.hud.visible = true
	_drive = false
	await measure("sim paused", 3.0, lk)
	game.set_process(false)
	await measure("+game._process off", 3.0, lk)
	game.set_process(true)
	_drive = true
	var env: Environment = h._env_node.environment
	vp.positional_shadow_atlas_size = 0
	await measure("point shadows off", 3.0, lk)
	vp.positional_shadow_atlas_size = 2048
	env.volumetric_fog_enabled = false
	await measure("vol fog off", 3.0, lk)
	env.volumetric_fog_enabled = true
	var lights: Array = h.find_children("*", "OmniLight3D", true, false)
	for l in lights:
		l.visible = false
	await measure("omni lights hidden", 3.0, lk)
	for l in lights:
		l.visible = true
	_drive = false
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	game.set_process(false)
	await measure("3D viewport off, sim/process off", 2.0, lk)
	game.set_process(true)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_drive = true
	# individual pieces
	var t := {"heist.update": 0.0, "cameras": 0.0}
	var n := 300
	if "PROF" in h:
		h.PROF.clear()
	for i in n:
		await process_frame
		var all: Array = game.ghosts + game.lives
		var a0 := Time.get_ticks_usec()
		h.update(0.004, all, game.pings, true)
		var a1 := Time.get_ticks_usec()
		game._update_cameras(0.004)
		t["heist.update"] += a1 - a0
		t["cameras"] += Time.get_ticks_usec() - a1
	for k in t:
		say("  %-14s %.3f ms/frame" % [k, t[k] / n / 1000.0])
	if "PROF" in h:
		var keys: Array = h.PROF.keys()
		keys.sort()
		for k in keys:
			say("    seg %d  %.3f ms/call" % [k, h.PROF[k] / 1000.0 / (2 * n)])
	_drive = false
	var parts := {"characters": func(): h._update_characters(0.004, game.ghosts + game.lives, true),
		"fog": func(): h._update_fog(), "fans(force)": func(): h._fan_tick = -1; h._update_fans(),
		"tells": func(): h._update_tells(), "pings": func(): h._update_pings(game.pings),
		"coop": func(): for f in h._coop: f.call(0.004)}
	for k in parts:
		var b0 := Time.get_ticks_usec()
		for i in 100:
			parts[k].call()
		say("  heist.%-12s %.3f ms" % [k, (Time.get_ticks_usec() - b0) / 100.0 / 1000.0])
	say("  coop updaters: %d  hints %d  doors %d  plates %d  guards %d  cams %d" % [h._coop.size(), h._hints.size(),
		h._doors.size(), h._plates.size(), h._guards.size(), h._cams.size()])
	var r0 := Time.get_ticks_usec()
	for i in 50:
		game.fog.reveal(game.ghosts + game.lives)
	say("  fog.reveal %.3f ms (every 6th tick)" % [(Time.get_ticks_usec() - r0) / 50.0 / 1000.0])
	var ticks: Array = []
	for i in 120:
		var s0 := Time.get_ticks_usec()
		game.sim_tick(_neutral())
		ticks.append((Time.get_ticks_usec() - s0) / 1000.0)
	ticks.sort()
	say("  sim_tick  p50 %.3f  p90 %.3f  max %.3f ms" % [ticks[60], ticks[108], ticks[-1]])
	var f := FileAccess.open("res://tests/playtest/perf_gen_log.txt", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	quit()


func prof_frames(label: String, each := Callable()) -> void:
	if not ("PROF" in game.heist):
		return
	game.heist.PROF.clear()
	var n := 240
	for i in n:
		if each.is_valid():
			each.call(i)
		await process_frame
	var keys: Array = game.heist.PROF.keys()
	keys.sort()
	var line := "  prof %s:" % label
	for k in keys:
		var v: float = game.heist.PROF[k] / 1000.0 / n
		if v > 0.02:
			line += "  %d=%.3f" % [k, v]
	say(line)
