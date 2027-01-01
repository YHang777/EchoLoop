extends "res://tests/playtest/playtest.gd"
## The Rush on screen: the draft, play with echoes, being flattened, a bomb, the result. GPU:
##   godot --path . --resolution 1600x900 --script res://tests/playtest/rush_shots.gd -- --no-save
## Writes shots/rush_<name>.png.

const Bot := preload("res://tests/rush_bot.gd")


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/rush_%s.png" % name)


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.set_players(1)
	game.run_cmd("level", Rush.JOB | (1 << 8))
	await _wait(70)
	await _snap("draft1")
	for n in 2:      # two echoes, played fast
		var taken: Array = game.recordings.map(func(r): return r["power"])
		game.rush_pick = Rush.offer(1, game.loop_no, taken)[0]
		game.start_turn()
		while game.state_name() == "PLAYING":
			game.sim_tick([Bot.bot(game, game.level, game.lives[0])])
		game._show_briefing()
	await _wait(60)
	await _snap("draft3")
	# loop 3 in real time, a bot at the controls
	game.rush_pick = "bomber"
	game.start_turn()
	game.freeze_ticks = 0
	var lv: Level = game.level
	var shot := {}
	while game.state_name() == "PLAYING":
		await process_frame
		var me: Actor = game.lives[0]
		var f: int = Bot.bot(game, lv, me)
		if lv.tick == 1000:
			f = Actor.encode(0, 0, f & 1023, false, true, false)
		var v = game.local_view()
		v.yaw = lerp_angle(v.yaw, Actor.q_to_yaw(f & 1023), 0.15)
		game.sim_tick([f])
		for at in [120, 500, 900, 1500]:
			if lv.tick >= at and not shot.has(at):
				shot[at] = true
				await _snap("play%d" % at)
		if me.down > 0 and me.down < 110 and not shot.has("down"):
			shot["down"] = true
			await _snap("down")
	game._show_briefing()
	await _wait(60)
	await _snap("draft4")
	game.level.haul = 5000
	game.level.rush_by = {"A1": 2000, "A2": 1400, "A3": 850, "A": 750}
	game.state = game.State.WON
	await _wait(60)
	await _snap("end")
	quit()
