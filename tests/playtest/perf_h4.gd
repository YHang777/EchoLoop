extends "res://tests/playtest/perf_probe.gd"
## Round-2 perf: every heist (solo + 4p), heist 4 with 4 live + 12 ghosts, tablet up, smoke.
## Run: godot --path . --script res://tests/playtest/perf_h4.gd

var live_plans: Array = []
var live_sts: Array = []


func _sim_loop() -> void:
	while true:
		await physics_frame
		if game.state_name() == "FAILED":
			game.state = game.State.PLAYING   # keep animating: we measure rendering, not play
		if game.state_name() != "PLAYING":
			continue
		if live_plans.is_empty():
			var v = game.local_view()
			var ins := [Actor.encode(walk_fwd, 0, Actor.yaw_to_q(v.yaw), false, false, false)]
			for i in range(1, game.lives.size()):
				ins.append(Actor.NEUTRAL)
			game.sim_tick(ins)
		else:
			game.sim_tick(bot_inputs(live_plans, live_sts))


func _wander(lvl: int, seed_i: int) -> Array:
	# random reachable cells as "go" targets
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_i
	var lv: Level = game.level
	var plan: Array = []
	for k in 6:
		for t in 200:
			var c := Vector2i(rng.randi_range(1, lv.w - 2), rng.randi_range(1, lv.h - 2))
			if lv.tile_at(c) == Level.FLOOR and not lv._solid.has(c):
				plan.append({"go": c})
				break
	return plan


func _record_ghosts(lvl: int, n: int, loops: int) -> void:
	begin(lvl, n)
	for l in loops:
		var sts := start()
		var plans: Array = []
		for i in n:
			plans.append(_wander(lvl, 100 * l + i))
		var g := 0
		while game.is_playing() and game.tick < 30 * 60 and g < 5000:
			g += 1
			game.sim_tick(bot_inputs(plans, sts))
			if game.state_name() == "FAILED":
				game.state = game.State.PLAYING
		if game.is_playing():
			game._end_loop()
		finish_loop()


func _main() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	game.prog.persist = false
	await _wait(10)
	say("== window " + str(DisplayServer.window_get_size()) + "  adapter: " + RenderingServer.get_video_adapter_name())
	_sim_loop()
	var spin := func(i): return sin(i / 60.0) * 2.0
	for lvl in [0, 1, 2, 3]:
		for n in [1, 4]:
			var loops := 3 if n == 4 else 4
			game.test_mode = true
			_record_ghosts(lvl, n, loops)
			game.test_mode = false
			game.bot_driven = true
			say("L%d %dp: ghosts=%d lives=%d state=%s" % [lvl + 1, n, game.recordings.size(), game.players.size(), game.state_name()])
			start()
			game.freeze_ticks = 0
			live_plans = []
			for i in n:
				live_plans.append(_wander(lvl, 999 + i))
			live_sts = []
			for i in n:
				live_sts.append({"step": 0})
			await _wait(20)
			for tp in [false, true]:
				game.third_person = tp
				var r: Dictionary = await _drive_frames(300, spin)
				rep("L%d %dp+%dg %s" % [lvl + 1, n, game.ghosts.size(), "TP" if tp else "FP"], r)
			game.third_person = false
			game.tablet_up = true
			var r2: Dictionary = await _drive_frames(300, spin)
			rep("L%d %dp TABLET" % [lvl + 1, n], r2)
			if lvl == 3 and n == 4:
				await snap("perf_h4_tablet_4p12g")
			game.tablet_up = false
			# smoke: 6 clouds around the local player
			var a: Actor = game.local_view().actor
			for k in 6:
				game.level.gear.clouds.append({"pos": a.position + Vector2(cos(k) * 40, sin(k) * 40), "until": game.level.tick + 240})
			r2 = await _drive_frames(200, spin)
			rep("L%d %dp SMOKE x6 FP" % [lvl + 1, n], r2)
			if lvl == 3 and n == 4:
				await snap("perf_h4_smoke_fp")
				game.third_person = true
				await snap("perf_h4_smoke_tp")
				game.third_person = false
			live_plans = []
	# briefing for H4 (big overhead)
	begin(3, 4)
	await _wait(30)
	rep("L4 briefing overhead", await _drive_frames(240, func(i): return 0.0))
	var f := FileAccess.open("res://tests/playtest/perf_h4_log.txt", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	quit()
