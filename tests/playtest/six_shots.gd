extends "res://tests/playtest/take_shots.gd"
## Six in a room: the crew lobby, the draft and the match table. GPU. Writes shots/six_<name>.png.


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/six_%s.png" % name)


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.net.host(24699)
	game.state = game.State.LOBBY
	for s in range(1, 6):
		game.net.seat_peer[s] = 100 + s
		game.net.seat_name[s] = ["", "Pip", "Mochi", "Captain Waffles", "Bea", "Juno"][s]
		game.net.seat_ready[s] = s % 2 == 0
	await _wait(60)
	await _snap("lobby")
	game.net.leave()
	game.set_players(6)
	game.run_cmd("level", Rush.JOB | ((5 | RushPvp.BIT) << 8))
	var cops: Array = game.rush_cops()
	game.net.local_idx = Gfx.SEATS.find(game.players.filter(func(p): return not p in cops)[0])
	game.rush_picks[game.players.filter(func(p): return not p in cops)[1]] = "magnet"
	await _wait(60)
	await _snap("draft")
	game.pause_open = true
	await _wait(20)
	await _snap("paused")
	game.pause_open = false
	var me_was: int = game.net.local_idx
	game.net.local_idx = Gfx.SEATS.find(cops[0])
	await _wait(50)
	await _snap("draft_guard")
	game.net.local_idx = me_was
	game.rush_pick = "sprinter"
	game.start_turn()
	game.freeze_ticks = 0
	var me: Actor = game.local_view().actor
	for i in game.lives.size():
		var a: Actor = game.lives[i]
		if a != me:
			a.position = me.position + Vector2(90 + 14 * (i % 2), (i - 2.5) * 26)
			a.prev_position = a.position
			a.facing = Vector2.LEFT
	game.local_view().yaw = 0.0
	for i in 30:
		game.sim_tick(game.lives.map(func(a): return Actor.NEUTRAL if a == me else Actor.NEUTRAL | Actor.yaw_to_q(PI)))
		await process_frame
	await _snap("crew")
	for a in game.lives:
		if not a.cop:
			game.level.rush_by[a.tag] = 900 + 350 * game.lives.find(a)
			Rush.jail(game.level, a)
	game.sim_tick(game.lives.map(func(_a): return Actor.NEUTRAL))
	await _wait(30)
	await _snap("end")
	quit()
