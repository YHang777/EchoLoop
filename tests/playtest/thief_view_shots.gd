extends "res://tests/playtest/guard_view_shots.gd"
## What a thief sees against guard players: the start, frozen, grabbed, the cell (alone in it, a
## friend at the lock), one catch before the end, the result. GPU. Writes shots/six_t_<name>.png.


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.set_players(4)
	game.run_cmd("level", Rush.JOB | ((5 | RushPvp.BIT) << 8))
	var cops: Array = game.rush_cops()
	var mine: Array = game.players.filter(func(p): return not p in cops)
	game.net.local_idx = Gfx.SEATS.find(mine[0])
	game.rush_pick = "sprinter"
	await _wait(20)
	game.start_turn()
	game.freeze_ticks = 0
	await _sim(40)
	await _snap("t_start")
	var lv: Level = game.level
	var me: Actor = game.local_view().actor
	var mate: Actor = game.lives.filter(func(a): return not a.cop and a != me)[0]
	var c: Actor = game.lives.filter(func(a): return a.cop)[0]
	await _wait(80)      # (the GO banner goes by the clock)
	lv.tick = RushPvp.HEAD_START + 60
	for a in game.lives:
		a.ice = 0
	var van := Level.center(lv.exit_cells[1])
	_stand(me, van + Vector2(10, 0), 0.0)
	game.local_view().yaw = 0.0
	me.van_t = RushPvp.LINGER - 200
	await _sim(10)
	await _snap("t_van")
	_stand(me, Rush.cell_at(lv) + Vector2(-200, 120), 0.0)
	_stand(c, me.position + Vector2(-90, 0), 0.0)
	c.safe = 0
	me.van_t = 0
	await _sim(4)
	await _snap("t_behind")
	_stand(me, Rush.cell_at(lv) + Vector2(0, 160), -PI / 2)
	game.local_view().yaw = -PI / 2
	_stand(c, me.position + Vector2(10, -120), PI / 2)
	_stand(mate, Rush.cell_at(lv) + Vector2(-200, 150), 0.0)
	me.ice = RushPvp.ICE
	me.ice_cd = RushPvp.ICE + RushPvp.THAW
	await _sim(20)
	await _snap("t_ice")
	await _sim(RushPvp.ICE)
	me.safe = 0
	_stand(c, me.position + Vector2(4, -19), PI / 2)
	c.ice = 0
	await _sim(20)
	await _snap("t_grab")
	await _sim(Rush.GRAB)
	await _sim(60, {me: Actor.NEUTRAL | Actor.USE_HELD})
	await _snap("t_cell")
	_stand(mate, Rush.cell_at(lv) + Vector2(0, 44), -PI / 2)
	mate.caught = 4
	await _sim(30, {mate: Actor.NEUTRAL | Actor.USE_HELD})
	await _snap("t_help")
	mate.caught = 10
	lv.rush_by[me.tag] = 1400
	await _sim(2)
	await _wait(40)
	await _snap("t_end")
	game.set_players(6)
	game.run_cmd("level", Rush.JOB | ((5 | RushPvp.BIT) << 8))
	await _wait(10)
	game.start_turn()
	game.freeze_ticks = 0
	await _sim(5)
	for a in game.lives:
		a.caught = 16
	await _sim(2)
	await _wait(40)
	await _snap("t_end6")
	quit()
