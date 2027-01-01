extends "res://tests/playtest/rush_shots.gd"
## The Rush's big finish after a real win by the bot. GPU, like rush_shots.gd.
## Writes shots/rush_finale<n>.png and shots/rush_finale_end.png.


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.set_players(1)
	game.run_cmd("level", Rush.JOB | (2 << 8))
	while game.state_name() == "BRIEFING":
		game.rush_pick = ""
		game.start_turn()
		while game.state_name() == "PLAYING":
			game.sim_tick([Bot.bot(game, game.level, game.lives[0])])
		if game.state_name() == "REWIND":
			game._show_briefing()
	print("FINALE ", game.state_name(), " haul ", game.level.haul)
	await _wait(90)      # (the load curtain)
	for k in 2:
		game.rush_ui.finale_at = Gfx.now() - [2.6, 5.9][k]
		await _wait(3)
		await _snap("finale%d" % k)
	game.rush_ui.finale_at = -100.0
	await _wait(3)
	await _snap("finale_end")
	quit()
