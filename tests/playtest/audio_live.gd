extends "res://tests/run_tests.gd"
## GPU + real audio driver check of the interactive score: bots play H2 (duo) live for about a
## minute while the director logs every section change, stem entry and clock tick against the
## music's beat grid (sfx.log_transitions), plus its own CPU time. At 22 s the harness calls the
## police (a test hook: it writes the sim, the audio never does) so the chase transition shows.
## Run:  godot --path . -s res://tests/playtest/audio_live.gd -- --no-save --audio-log

var _sts: Array = []


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_run.call_deferred()


func _wait(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < sec * 1000.0:
		await process_frame


func _run() -> void:
	await _wait(1.5)
	game.sfx.log_transitions = true
	game.third_person = true
	game.set_players(2)
	game.load_level(1)
	await _wait(2.0)
	var t_start := Time.get_ticks_msec()
	var plans: Array = ref_plans(1, 2)["loops"]
	var li := 0
	while Time.get_ticks_msec() - t_start < 62000 and li < plans.size() + 1:
		game.start_turn()
		await _wait(1.0)
		game.freeze_ticks = 0
		_sts = []
		for i in game.lives.size():
			_sts.append({"step": 0})
		var plan: Array = plans[mini(li, plans.size() - 1)]
		var t_loop := Time.get_ticks_msec()
		var called := false
		while game.is_playing() and Time.get_ticks_msec() - t_start < 62000:
			await physics_frame
			if not game.is_playing():
				break
			if not called and Time.get_ticks_msec() - t_loop > 22000 and game.level.police_ticks < 0:
				called = true
				game.level.police_ticks = int(game.level.police_seconds() * 60.0)
				print("[audio-live] police called at %.2f s" % (float(Time.get_ticks_msec() - t_start) / 1000.0))
			game.sim_tick(bot_inputs(plan, _sts))
			var v: PlayerView = game.local_view()
			if v.actor != null:
				v.yaw = lerp_angle(v.yaw, v.actor.facing.angle(), 0.1)
		li += 1
		var tw := Time.get_ticks_msec()
		while game.state_name() in ["REWIND", "FAILED", "WON", "OUT_OF_TURNS"] and Time.get_ticks_msec() - tw < 7000:
			await process_frame
	var s: Sfx = game.sfx
	print("\n[audio-live] %d section changes:" % s.transitions.size())
	var worst := 0.0
	for t in s.transitions:
		# [time, music s, distance to the nearest bar line s, from, to, offset after the beat s]
		var beat := 60.0 / float(Sfx.BPM.get(s._theme, 104.0))
		var off_beat := minf(float(t[5]), beat - float(t[5]))
		var grid := float(t[2]) if int(t[4]) != 2 else off_beat
		worst = maxf(worst, grid)
		print("  %d -> %d at %.2f s: music %.3f s, %.1f ms from the %s line" % [t[3], t[4], t[0], t[1], grid * 1000.0,
			"bar" if int(t[4]) != 2 else "beat"])
	print("[audio-live] worst distance to the grid: %.1f ms" % (worst * 1000.0))
	quit()
