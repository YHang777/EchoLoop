extends "res://tests/playtest/van_shots.gd"
## A dropped gold bar far away, in front and behind; the plan with its bins. Writes shots/rush_drop_<n>.png.


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.set_players(1)
	game.run_cmd("level", Rush.JOB | (((3 << Rush.SEED_BITS) | 1) << 8))
	await _wait(60)
	await _snap("drop_plan")
	game.rush_pick = "thief"
	game.start_turn()
	game.freeze_ticks = 0
	game.fx_turn_start = -10.0
	for g in game.level.guards:
		g["sleep_t"] = 1 << 20
	var bar: Dictionary = game.level.items.filter(func(it): return Rush.worth(it) == 400)[0]
	bar["pos"] = Vector2(16.5, 9.0) * 32.0
	await _at(Vector2(6.5, 9.0) * 32.0, 0.0, 60)
	await _snap("drop_front")
	await _at(Vector2(6.5, 9.0) * 32.0, PI, 30)
	await _snap("drop_back")
	await _at(Level.center(Vector2i(20, 9)), PI, 5)
	RushHeist.use_bin(game.level, game.lives[0])
	await _wait(20)
	await _snap("drop_bin")
	quit()
