extends "res://tests/playtest/playtest.gd"
## The Rush without loops (docs/TAKE_IT_BACK.md) on screen. GPU. Writes shots/take_<name>.png.

const Bot := preload("res://tests/rush_bot.gd")


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/take_%s.png" % name)


func _run_bot(until: Callable, limit: int, real := false) -> void:
	var lv: Level = game.level
	var n := 0
	while game.state_name() == "PLAYING" and n < limit and not until.call():
		n += 1
		var f: int = Bot.bot(game, lv, game.lives[0], false)
		game.sim_tick([f])
		if real:
			var v = game.local_view()
			v.yaw = lerp_angle(v.yaw, Actor.q_to_yaw(f & 1023), 0.15)
			await process_frame


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.set_players(1)
	game.run_cmd("level", Rush.JOB | (2 << 8))
	await _wait(70)
	await _snap("draft")
	game.rush_pick = "sprinter"
	game.start_turn()
	game.freeze_ticks = 0
	var lv: Level = game.level
	var me: Actor = game.lives[0]
	await _run_bot(func(): return lv.tick >= 900, 900)
	await _run_bot(func(): return false, 240, true)
	await _snap("play")
	game.sim_tick([Actor.NEUTRAL | Actor.CRACK])
	await _wait(6)
	await _snap("jump")
	me.position = Level.center(Vector2i(8, 9)) + Vector2(0, 64)
	me.prev_position = me.position
	game.local_view().yaw = -0.35
	for i in 40:
		game.sim_tick([Actor.NEUTRAL])
		await process_frame
	await _snap("cage")
	await _run_bot(func(): return me.grab_t > 0, 20000)
	me.back_cd = 0
	for i in 12:
		game.sim_tick([Actor.NEUTRAL])
		await process_frame
	await _snap("grab")
	await _run_bot(func(): return me.jailed, 20000)
	for i in 90:
		game.sim_tick([Actor.NEUTRAL | Actor.USE_HELD])
		await process_frame
	await _snap("cell")
	await _run_bot(func(): return false, 60000)
	await _wait(40)
	await _snap("end")
	quit()
