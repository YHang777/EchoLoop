extends "res://tests/playtest/rush_shots.gd"
## A guard player's head start: the plan of each building. Writes shots/rush_wait_<n>.png.
##   on a phone: -- phone --touch, --resolution 1560x720


func _main() -> void:
	await _wait(5)
	if "phone" in OS.get_cmdline_user_args():
		Touch.on = true
		Touch.last = true
		Ui.compact = true
		game.test_mode = false
		await _wait(40)
	game.prog.persist = false
	for b in [0, 3]:
		game.set_players(4)
		game.run_cmd("level", Rush.JOB | (((b << Rush.SEED_BITS) | 1 | RushPvp.BIT) << 8))
		await _wait(40)
		for p in game.players:
			game.rush_picks[p] = "thief"
		game.rush_pick = "thief"
		game.start_turn()
		game.freeze_ticks = 0
		game.fx_turn_start = -10.0
		var cop: int = range(4).filter(func(i): return game.lives[i].cop)[0]
		for v in game.views:
			v.actor = game.lives[cop]
		game.lives[cop].ice = 800
		await _wait(20)
		await _snap("wait_%d%s" % [b, "_phone" if Touch.on else ""])
	quit()
