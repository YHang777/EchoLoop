extends "res://tests/playtest/take_shots.gd"
## The Rush's way out and its map key. GPU. Writes shots/van_<name>.png.


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/van_%s.png" % name)


func _look(at: Vector2, yaw: float, pitch := 0.0) -> void:
	var v = game.local_view()
	v.actor.position = at
	v.actor.prev_position = at
	v.yaw = yaw
	v.pitch = pitch
	for i in 20:
		game.sim_tick([Actor.NEUTRAL | Actor.yaw_to_q(yaw)])
		await process_frame


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.set_players(1)
	for b in 3:
		game.run_cmd("level", Rush.JOB | (Rush.seed_for(b) << 8))
		if b == 0:
			await _wait(70)
			await _snap("draft")
		game.rush_pick = "sprinter"
		game.start_turn()
		game.freeze_ticks = 0
		var lv: Level = game.level
		for g in lv.guards:
			g["sleep_t"] = 99999
		var c := Vector2.ZERO
		for e in lv.exit_cells.slice(0, 4):
			c += Level.center(e) / mini(4, lv.exit_cells.size())
		var side := 1.0 if c.x < lv.w * 16.0 else -1.0
		print(b, " exits ", lv.exit_cells, " w ", lv.w)
		await _look(c + Vector2(side * 130, 0), PI if side > 0 else 0.0)
		await _wait(90)
		await _snap("out%d" % b)
	quit()
