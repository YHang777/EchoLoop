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
	quit()
