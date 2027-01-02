extends "res://tests/playtest/rush_shots.gd"
## The result page with its raccoons: alone / crew / against guards, won and lost.
##   godot --path . --resolution 1280x720 --script res://tests/playtest/podium_shots.gd
## Writes shots/rush_pod_<name>.png.


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	for c in [["solo_won", 1, 0, true], ["solo_lost", 1, 0, false], ["crew_won", 3, 0, true], ["pvp_lost", 4, RushPvp.BIT, false]]:
		game.set_players(c[1])
		game.run_cmd("level", Rush.JOB | (((3 << Rush.SEED_BITS) | 1 | c[2]) << 8))
		await _wait(40)
		for p in game.players:
			game.rush_picks[p] = "thief"
		game.rush_pick = "thief"
		game.start_turn()
		game.freeze_ticks = 0
		var lv: Level = game.level
		lv.tick = 9000
		for a in game.lives:
			if not a.cop:
				if c[3]:
					lv.haul = int(lv.def["target"]) + 900
				else:
					lv.haul = int(int(lv.def["target"]) * 0.7)
					a.jailed = true
					a.caught = 9
		game.state = game.State.WON if c[3] else game.State.OUT_OF_TURNS
		await _wait(3)
		game.rush_ui.finale_at = -100.0
		await _wait(75)
		await _snap("pod_" + c[0])
	quit()
