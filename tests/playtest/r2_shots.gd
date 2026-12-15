extends "res://tests/playtest/playtest.gd"
## Round-2 playtest shots -> tests/playtest/shots/r2_*.png (GPU). Never writes the save.
## Run: godot --path . --script res://tests/playtest/r2_shots.gd


func _initialize() -> void:
	shots = true
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_main.call_deferred()


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.show_paths = true
	# loop 2 start, solo, FP: the live player stands on its own ghost
	begin(0, 1)
	var sts := start()
	run([[{"wait": 3.0}, V(2, 9), V(18, 9)]], sts, 6 * 60)
	game._end_loop()
	finish_loop()
	start()
	game.freeze_ticks = 0
	for i in 20:
		game.sim_tick([Actor.NEUTRAL])
	look(0.0, -0.1)
	game.third_person = false
	await snap("r2_loop2_start_fp")
	game.third_person = true
	await snap("r2_loop2_start_tp")
	game.third_person = false
	# heist 4 briefing (does the overview reveal the fogged map?)
	begin(3, 2)
	await snap("r2_h4_briefing")
	# heist 4 title card selection
	game.state = game.State.TITLE
	game.level_index = 3
	await snap("r2_title_h4")
	# heist 4, 4p loop 1 start: FP at spawn among the crew
	begin(3, 4)
	start()
	game.freeze_ticks = 0
	for i in 5:
		game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL, Actor.NEUTRAL, Actor.NEUTRAL])
	look(0.0, -0.1)
	await snap("r2_h4_4p_spawn_fp")
	game.third_person = true
	await snap("r2_h4_4p_spawn_tp")
	game.third_person = false
	quit()
