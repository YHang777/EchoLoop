extends SceneTree
## Draw-count probe for character / prop art (docs/PERFORMANCE.md "built-in GPUs"): loads a
## heist with the browser build's lite path forced on, stands in first person and averages the
## draws a frame; then starts every crew reaction at once (sweat drops, dizzy stars) and
## measures again. Run under Compatibility to match the browser:
##   godot --rendering-method gl_compatibility --path . --script res://tests/playtest/draw_probe.gd -- --no-save [job=<id>]
## Prints "draws <label>: avg / max".

var game


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_run.call_deferred()


func _measure(label: String, frames: int) -> void:
	var sum := 0.0
	var mx := 0.0
	for i in frames:
		await process_frame
		var d := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		sum += d
		mx = maxf(mx, d)
	print("draws %s: avg %.0f / max %.0f" % [label, sum / frames, mx])


func _run() -> void:
	for i in 10:
		await process_frame
	game.prog.persist = false
	var jobs: Array = [["h1", 0]]
	for sd in range(400, 520):
		if String(LevelGen.generate(1, sd, 2).get("theme", "")) == "docks":
			jobs.append(["casing_docks", (LevelGen.JOB0 + 1) | (sd << 8)])
			break
	for j in jobs:
		game.heist.web_lite = true
		game.set_players(4)
		if int(j[1]) >= LevelGen.JOB0:
			game.run_cmd("level", j[1])
		else:
			game.load_level(j[1])
		for i in 20:
			await process_frame
		game.start_turn()
		game.freeze_ticks = 0
		for i in 40:
			await process_frame
		await _measure(String(j[0]) + " play", 90)
		for id in game.heist._chars:
			var c: Dictionary = game.heist._chars[id]
			Cute.trigger(c, "spot")
			c["was_alert"] = true
		await _measure(String(j[0]) + " reactions", 30)
	quit()
