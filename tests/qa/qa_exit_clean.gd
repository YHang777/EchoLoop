extends SceneTree
## QA: boot the real game to the title, idle, quit. Exit must be clean (no leaked ObjectDB instances,
## no resources in use). Optional arg "deal": quit while a deal proof runs on a worker thread.
##   godot_console --headless --verbose --path . --script res://tests/qa/qa_exit_clean.gd -- --no-save [deal]

func _initialize() -> void:
	var g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	for i in 60:
		await process_frame
	if "deal" in OS.get_cmdline_user_args():
		g.predeal.ready = {}
		g.with_level_arg(LevelGen.JOB0 + 3, func(_a: int) -> void: pass)
		print("QA exit_clean: quitting with %d proof task(s) running" % g.predeal.tasks.size())
		await process_frame
		# m1: tearing the game down aborts the running proofs (LevelGen.abort_deals) instead of
		# waiting up to ~15 s for the solver; exit code 1 if it takes over 1.5 s
		var t0 := Time.get_ticks_msec()
		g.free()
		var ms := Time.get_ticks_msec() - t0
		print("QA %s exit_with_proof %d ms" % ["OK" if ms < 1500 else "FAIL", ms])
		quit(0 if ms < 1500 else 1)
		return
	quit()
