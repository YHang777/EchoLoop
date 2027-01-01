extends "res://tests/playtest/guard_view_shots.gd"
## Your own mitts and body in first person: walking, using, carrying, aiming, holding, looking down. GPU.


func _live(c: Actor, n: int, keys := 0) -> void:
	for i in n:
		await _sim(1, {c: Actor.encode(0, 0, Actor.yaw_to_q(game.local_view().yaw), false, false, false) | keys})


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
	await _wait(60)
	var lv: Level = game.level
	lv.tick = RushPvp.HEAD_START + 60
	var v = game.local_view()
	var me: Actor = v.actor
	for a in game.lives:
		a.ice = 0
	_stand(me, Vector2(250, 208), PI)
	v.yaw = PI
	await _live(me, 30)
	await _snap("h_idle")
	v.use_at = Gfx.now() - 0.1
	await _live(me, 8)
	await _snap("h_use")
	for it in lv.items:
		if it["kind"] == "gold" and not it["gone"]:
			me.held = it
			it["holder"] = me
			break
	await _live(me, 30)
	await _snap("h_gold")
	me.held = null
	v.throw_at = Gfx.now() - 0.05
	await _live(me, 12)
	await _snap("h_throw")
	await _live(me, 30)
	v.pitch = -0.9
	await _live(me, 20)
	await _snap("h_down")
	v.pitch = 0.0
	var c: Actor = game.lives.filter(func(a): return a.cop)[0]
	game.net.local_idx = Gfx.SEATS.find(c.player)
	_stand(c, Vector2(250, 208), PI)
	game.local_view().yaw = PI
	await _wait(10)
	for a in game.lives:
		if a != c:
			_stand(a, Level.center(Vector2i(24, 2)), 0.0)
	c.ice = 0
	c.ice_cd = 0
	c.wind = RushPvp.AIM
	await _live(c, 14)
	await _wait(30)
	await _snap("h_aim")
	quit()
