extends "res://tests/playtest/rush_shots.gd"
## The Rush with a crew on screen: lobby, draft, play, result. GPU, like rush_shots.gd.
## Writes shots/rush_crew_<name>.png.


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.net.host(24699)
	game.state = game.State.LOBBY
	game.hud.title_sel = game.lobby_choices().size() - 1
	await _wait(70)
	await _snap("crew_lobby")
	game.net.leave()
	game.set_players(3)
	game.run_cmd("level", Rush.JOB | (1 << 8))
	game.run_cmd("pick", 1 | (Rush.POWERS.keys().find(Rush.offer_for(1, 1, "B", [])[1]) << 3))
	await _wait(70)
	await _snap("crew_draft1")
	for n in 2:
		for p in game.players:
			game.rush_picks[p] = Rush.offer_for(1, game.loop_no, p, game.recordings)[0]
		game.start_turn()
		while game.state_name() == "PLAYING":
			if n == 1 and game.level.tick == 400:
				await _wait(3)
				await _snap("crew_play")
			game.sim_tick(game.lives.map(func(a): return Bot.bot(game, game.level, a)))
		game._show_briefing()
	await _wait(60)
	await _snap("crew_draft3")
	game.start_turn()
	for i in 1500:
		game.sim_tick(game.lives.map(func(a): return Bot.bot(game, game.level, a)))
	game.state = game.State.WON
	await _wait(60)
	await _snap("crew_end")
	quit()
