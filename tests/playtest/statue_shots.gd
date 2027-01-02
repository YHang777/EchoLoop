extends "res://tests/playtest/van_shots.gd"
## The museum and its golden raccoon: the plan, the gate, the statue, dragging and carrying it.
## Writes shots/rush_st_<n>.png.


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.set_players(2)
	game.run_cmd("level", Rush.JOB | ((Rush.base(4) | 1) << 8))
	await _wait(60)
	await _snap("st_plan")
	for p in game.players:
		game.rush_picks[p] = "thief"
	game.start_turn()
	game.freeze_ticks = 0
	game.fx_turn_start = -10.0
	var lv: Level = game.level
	for g in lv.guards:
		g["sleep_t"] = 1 << 20
	var a: Actor = game.lives[0]
	var b: Actor = game.lives[1]
	b.position = Level.center(Vector2i(31, 12))
	lv.rush_drill["t"] = 360
	await _at(Level.center(Vector2i(31, 13)) + Vector2(0, 8), PI, 30)
	await _snap("st_gate")
	lv.latched[1] = true
	await _at(Level.center(Vector2i(24, 12)), PI, 90)
	await _snap("st_hall")
	var q: Dictionary = lv.rush_statue
	b.position = q["pos"] + Vector2(30, 14)
	await _at(q["pos"] + Vector2(36, -6), PI, 20)
	await _snap("st_near")
	lv._actors = game.lives
	RushHeist.lights_out(lv)
	game.freeze_ticks = 0
	await _at(Level.center(Vector2i(24, 12)), PI, 90)
	await _snap("st_dark")
	lv.rush_dark = 0
	q["moved"] = true
	q["pos"] = Level.center(Vector2i(8, 7))
	q["by"] = [0, 1]
	b.position = q["pos"] + Vector2(-10, 26)
	game.third_person = true
	await _at(q["pos"] + Vector2(-10, -26), PI, 40)
	await _snap("st_carry")
	quit()
