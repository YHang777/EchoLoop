extends "res://tests/playtest/guard_view_shots.gd"
## Props by the walls in each Rush building, from close by. GPU.


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	for b in 3:
		game.set_players(1)
		game.run_cmd("level", Rush.JOB | (Rush.seed_for(b) << 8))
		game.rush_pick = "sprinter"
		await _wait(20)
		game.start_turn()
		game.freeze_ticks = 0
		await _sim(100)
		await _wait(40)
		var me: Actor = game.local_view().actor
		for p in [["a", Vector2(-140, 92), -0.35], ["b", Vector2(-250, 108), 0.35]]:
			_stand(me, Rush.cell_at(game.level) + p[1], p[2])
			game.local_view().yaw = p[2]
			game.local_view().pitch = -0.3
			await _sim(12)
			await _snap("pot_%d%s" % [b, p[0]])
	quit()
