extends "res://tests/playtest/six_shots.gd"
## What a guard player sees: the start, near the van, a miss, holding somebody, friends side by
## side, a sprinting thief behind a wall. GPU. Writes shots/six_g_<name>.png.


func _sim(n: int, keys := {}) -> void:
	for i in n:
		game.sim_tick(game.lives.map(func(a): return keys.get(a, Actor.NEUTRAL)))
		await process_frame


func _stand(a: Actor, p: Vector2, yaw: float) -> void:
	a.position = p
	a.prev_position = p
	a.facing = Vector2.from_angle(yaw)


func _snap_map(nm: String) -> void:
	for i in 6:
		await process_frame
		game.tablet_up = true
	await _snap(nm)


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.set_players(4)
	game.run_cmd("level", Rush.JOB | ((5 | RushPvp.BIT) << 8))
	var cops: Array = game.rush_cops()
	game.net.local_idx = Gfx.SEATS.find(cops[0])
	await _wait(40)
	await _snap("g_card")
	game.start_turn()
	await _wait(12)
	await _snap("g_ready")
	game.freeze_ticks = 0
	await _sim(20)
	var lv: Level = game.level
	var me: Actor = game.local_view().actor
	var mate: Actor = game.lives.filter(func(a): return a.cop and a != me)[0]
	var th: Array = game.lives.filter(func(a): return not a.cop)
	lv.tick = RushPvp.HEAD_START + 60
	for a in game.lives:
		a.ice = 0
	# next to the van
	var van := Level.center(lv.exit_cells[0])
	var c := Vector2.ZERO
	for x in range(-8, 9):
		for y in range(-8, 9):
			var p := van + Vector2(x, y) * 32.0
			if c == Vector2.ZERO and absf(p.distance_to(van) - RushPvp.KEEP_OFF) < 8.0 and lv._clear_line(p, van):
				c = p
	_stand(me, c, 0.0)
	game.local_view().yaw = (van - c).angle()
	await _sim(20)
	await _snap("g_van")
	# a miss
	var mid := Rush.cell_at(lv) + Vector2(0, 160)
	_stand(me, mid, 0.0)
	RushPvp.act(me)
	await _sim(RushPvp.AIM + 6)
	await _snap("g_miss")
	# three side by side, a thief held
	var yaw: float = game.local_view().yaw
	var f := Vector2.from_angle(yaw)
	_stand(mate, me.position + f * 120.0, yaw + PI)
	_stand(th[1], me.position + f * 160.0 + f.orthogonal() * 8.0, yaw + PI)
	_stand(th[0], me.position + f * 18.0, yaw + PI)
	await _sim(22)
	await _snap("g_hold")
	await _sim(34)
	await _snap("g_got")
	lv.rush_clues.append({"pts": PackedVector2Array([me.position + Vector2(200, 0)]), "t": lv.tick})
	var tr := PackedVector2Array()
	for i in 10:
		tr.append(me.position + f * (70.0 + i * 14.0) + f.orthogonal() * (i * 6.0 - 40.0))
	lv.rush_clues.append({"pts": tr, "t": lv.tick})
	await _sim(8)
	await _snap("g_clue")
	game.tablet_up = true
	await _snap_map("g_map")
	game.net.local_idx = Gfx.SEATS.find(th[0].player)
	await _snap_map("g_map_thief")
	quit()
