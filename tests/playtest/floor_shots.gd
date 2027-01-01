extends "res://tests/playtest/guard_view_shots.gd"
## Guard rounds: a guard on the floor (seen and felt), a freeze shot from the side, the van line. GPU.


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.set_players(4)
	game.run_cmd("level", Rush.JOB | ((5 | RushPvp.BIT) << 8))
	var cops: Array = game.rush_cops()
	var mine: Array = game.players.filter(func(p): return not p in cops)
	game.net.local_idx = Gfx.SEATS.find(mine[0])
	game.rush_pick = "sneak"
	await _wait(20)
	game.start_turn()
	game.freeze_ticks = 0
	await _sim(40)
	await _wait(90)
	var lv: Level = game.level
	lv.tick = RushPvp.HEAD_START + 60
	var me: Actor = game.local_view().actor
	var c: Actor = game.lives.filter(func(a): return a.cop)[0]
	for a in game.lives:
		a.ice = 0
	_stand(me, Rush.cell_at(lv) + Vector2(-200, 120), 0.0)
	game.local_view().yaw = 0.0
	_stand(c, me.position + Vector2(62, 4), PI)
	RushPvp.floor_cop(lv, c, me.tag)
	await _sim(50)
	await _snap("f_down")
	c.down = 0
	_stand(c, me.position + Vector2(-20, -110), PI / 2 - 0.18)
	c.ice_cd = 0
	await _sim(1, {c: Actor.encode(0, 0, Actor.yaw_to_q(PI / 2 - 0.18), false, true, false)})
	await _sim(6, {c: Actor.encode(0, 0, Actor.yaw_to_q(PI / 2 - 0.18), false, false, false)})
	await _snap("f_aim")
	game.net.local_idx = Gfx.SEATS.find(c.player)
	await _wait(5)
	c.wind = 0
	_stand(c, Level.center(lv.exit_cells[1]) + Vector2(RushPvp.KEEP_OFF + 20, 0), PI)
	game.local_view().yaw = PI
	game.local_view().pitch = -0.2
	await _sim(20)
	await _snap("f_line")
	_stand(c, Vector2(250, 208), PI)
	await _sim(10)
	await _snap("f_line2")
	RushPvp.floor_cop(lv, c, me.tag)
	await _sim(20)
	await _snap("f_me")
	quit()
