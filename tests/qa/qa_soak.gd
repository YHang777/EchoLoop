extends SceneTree
## QA: 30 heists back to back in one process (real game, not test mode; bots press random inputs).
## Tracks nodes, orphan nodes, objects, resources and static memory after every heist and flags growth.
##   godot_console --headless --path . --script res://tests/qa/qa_soak.gd -- --no-save [heists]

var game
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_run.call_deferred()


func snap() -> Dictionary:
	return {"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
		"tex_mb": snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, 0.1)}


func frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var n := 30
	for a in OS.get_cmdline_user_args():
		if a.is_valid_int():
			n = int(a)
	rng.seed = 4242
	game.deal_solves = false            # no background proofs: measure the game, not the solver
	await frames(5)
	var jobs := [0, 1, 2, 3, LevelGen.JOB0, LevelGen.JOB0 + 1, LevelGen.JOB0 + 2, LevelGen.JOB0 + 3]
	var series: Array = []
	var t0 := Time.get_ticks_msec()
	for i in n:
		var job: int = jobs[i % jobs.size()]
		game.set_players(1 + i % 4)
		game.players = ["A", "B", "C", "D"].slice(0, 1 + i % 4)
		game.level_seed = (i * 7919) & LevelGen.SEED_MASK
		game.load_level(job)
		await frames(2)
		for lp in 2:
			game.start_turn()
			game.freeze_ticks = 0
			for t in 900:
				if game.state != game.State.PLAYING:
					break
				var ins: Array = []
				for p in game.players.size():
					ins.append(Actor.encode_axes(rng.randi_range(-3, 3), rng.randi_range(-3, 3), rng.randi_range(0, 255), rng.randf() < 0.05, rng.randf() < 0.01, false, rng.randf() < 0.3))
				game.sim_tick(ins)
				if t % 150 == 0:
					await process_frame
			if game.state == game.State.PLAYING:
				game._end_loop()
			while game.state == game.State.REWIND:
				game._rewind_step()
			await frames(2)
			if game.state != game.State.BRIEFING:
				break
		# visit the title, a result screen and the hideout between heists, as a player would
		game.prog.open_hideout(0)
		await frames(3)
		game.prog.close_hideout()
		game.state = game.State.TITLE
		await frames(3)
		var s := snap()
		s["heist"] = i
		s["job"] = job
		s["crew"] = game.players.size()
		series.append(s)
		print("SOAK ", s)
	print("SOAK time %d s" % ((Time.get_ticks_msec() - t0) / 1000))
	# growth: compare heists that share a job (i and i + 8) late vs early
	var grow := []
	for k in ["nodes", "orphans", "objects", "resources", "static_mb"]:
		var early: float = series[jobs.size() - 1][k] if series.size() > jobs.size() else series[0][k]
		var late: float = series[-1][k] if series.size() > 0 else 0.0
		var a0: float = 0.0
		var a1: float = 0.0
		var m := mini(jobs.size(), series.size() / 2)
		for j in m:
			a0 += float(series[j][k])
			a1 += float(series[series.size() - m + j][k])
		print("SOAK growth %s: first %d heists avg %.1f, last %d avg %.1f" % [k, m, a0 / m, m, a1 / m])
		if a1 > a0 * 1.10 + 50:
			grow.append(k)
	print("QA %s soak growth: %s" % ["FAIL" if not grow.is_empty() else "OK", grow])
	if game != null and is_instance_valid(game) and game.has_method("quit_game"):
		game.quit_game(0 if grow.is_empty() else 1)     # the game's own quit (audio let go first: m14)
	else:
		quit(0 if grow.is_empty() else 1)
