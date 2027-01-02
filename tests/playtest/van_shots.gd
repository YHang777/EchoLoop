extends "res://tests/playtest/rush_shots.gd"
## The throwing arc, and loot flying into the van. Writes shots/rush_van_<name>.png.


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.set_players(1)
	game.run_cmd("level", Rush.JOB | (((3 << Rush.SEED_BITS) | 1) << 8))
	await _wait(40)
	game.rush_pick = "thief"
	game.start_turn()
	game.freeze_ticks = 0
	game.fx_turn_start = -10.0
	var lv: Level = game.level
	for g in lv.guards:
		g["sleep_t"] = 1 << 20
	var me: Actor = game.lives[0]
	var bar: Dictionary = lv.items.filter(func(it): return Rush.worth(it) == 400)[0]
	bar["carrier"] = me
	me.held = bar
	await _at(Vector2(6.5, 9.0) * 32.0, 0.0, 60)
	await _snap("van_arc")
	var ex := Rush.nearest_exit(lv, me.position)
	await _at(ex + Vector2(70, 0), PI, 40)
	await _snap("van_far")
	Rush._credit(lv, me, [bar])
	me.held = null
	await _at(ex + Vector2(20, 0), PI, 16)
	await _snap("van_fly")
	await _at(ex + Vector2(20, 0), PI, 30)
	await _snap("van_near")
	quit()


func _at(p: Vector2, yaw: float, n: int) -> void:
	for f in n:
		await process_frame
		var me: Actor = game.lives[0]
		me.position = p
		me.prev_position = p
		me.facing = Vector2.from_angle(yaw)
		for v in game.views:
			v.yaw = yaw
			v.pitch = -0.12
