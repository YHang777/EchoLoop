extends "res://tests/playtest/rush_shots.gd"
## The Rush's big finish after a win (the bot's first $3,000). GPU, like rush_shots.gd.
## Writes shots/rush_finale<n>.png and shots/rush_finale_end.png.


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.set_players(1)
	game.run_cmd("level", Rush.JOB | (2 << 8))
	game.rush_pick = ""
	game.start_turn()
	while game.state_name() == "PLAYING" and game.level.haul < 3000:
		game.sim_tick([Bot.bot(game, game.level, game.lives[0])])
	if game.state_name() == "PLAYING":      # (the picture is of a win, whatever the bot would have made of it)
		game.beat_forced = true      # (the crew's own little win scene, as in a real game)
		game._win()
		for n in 2:
			await _wait(25)
			await _snap("cheer%d" % n)
	print("FINALE ", game.state_name(), " haul ", game.level.haul)
	await _wait(90)      # (the load curtain)
	for k in 3:
		game.rush_ui.finale_at = Gfx.now() - [3.6, 7.0, 0.6][k]
		await _wait(3)
		await _snap("finale%d" % k)
	game.rush_ui.finale_at = -100.0
	await _wait(3)
	await _snap("finale_end")
	quit()
