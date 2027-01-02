extends "res://tests/playtest/rush_shots.gd"
## The jewels close up and in the vault. Writes shots/rush_jewel_<n>.png.


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.set_players(1)
	game.run_cmd("level", Rush.JOB | (((3 << Rush.SEED_BITS) | 1) << 8))
	await _wait(40)
	game.rush_pick = "thief"
	game.start_turn()
	game.freeze_ticks = 0
	for g in game.level.guards:
		g["sleep_t"] = 1 << 20
	game.level.latched[1] = true
	var n := 0
	for it in game.level.items:
		if it["kind"] == "gem" and n < 3:
			for d in [Vector2(-1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(0, -1)]:
				var p: Vector2 = it["pos"] + d * (40.0 + n * 20.0)
				if game.level.tile_at(Level.cell_of(p)) == Level.FLOOR:
					for f in 30 + n * 9:
						await process_frame
						game.lives[0].position = p
						game.lives[0].prev_position = p
						for v in game.views:
							v.yaw = (-d).angle()
							v.pitch = -0.25
					break
			await _snap("jewel_%d" % n)
			n += 1
	quit()
