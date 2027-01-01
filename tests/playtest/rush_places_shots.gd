extends "res://tests/playtest/rush_shots.gd"
## The Rush's other buildings: their plan and two views each. GPU, like rush_shots.gd.
## Writes shots/rush_place<n>_<name>.png.


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.set_players(1)
	for b in [1, 2]:
		game.run_cmd("level", Rush.JOB | (((b << Rush.SEED_BITS) | 1) << 8))
		await _wait(70)
		await _snap("place%d_draft" % b)
		game.rush_pick = "sneak"
		game.start_turn()
		game.freeze_ticks = 0
		var lv: Level = game.level
		var v = game.local_view()
		var spots: Array = [[Vector2i(24, 7), -2.4], [Vector2i(21, 3) if b == 2 else Vector2i(24, 3), 0.0]]
		for k in 2:
			for i in 40:
				await process_frame
				game.lives[0].position = Level.center(spots[k][0])
				game.lives[0].prev_position = game.lives[0].position
				v.yaw = spots[k][1]
				v.pitch = -0.05
				game.sim_tick([Actor.encode(0, 0, Actor.yaw_to_q(v.yaw), false, false, false)])
			await _snap("place%d_view%d" % [b, k])
	quit()
