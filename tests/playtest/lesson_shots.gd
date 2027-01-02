extends "res://tests/playtest/van_shots.gd"
## The first lesson's hints, and a guard knocked out. Writes shots/rush_ls_<n>.png.


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.guide.forced_ask = true
	game.prog.guide_state = 0
	game.guide.open_ask()
	await _wait(50)
	await _snap("ls_ask")
	game.guide._answer(true)
	await _wait(50)
	game.rush_pick = game.rush_ui.offer()[0]
	game.start_turn()
	game.freeze_ticks = 0
	game.fx_turn_start = -10.0
	var lv: Level = game.level
	for g in lv.guards:
		g["sleep_t"] = 1 << 20
	await _at(Level.center(Vector2i(4, 8)), 0.0, 50)
	await _snap("ls_first")
	var g: Dictionary = lv.guards[0]
	for i in 60:
		g["pos"] = Level.center(Vector2i(8, 6))
		g["sleep_t"] = 300
		await _at(Level.center(Vector2i(6, 6)), 0.0, 1)
	await _snap("ls_flat")
	quit()
