extends "res://tests/playtest/playtest.gd"
## Round-2: heist 4 briefing overview (fog?) and the title with heist 4 picked. GPU. No save writes.
func _initialize() -> void:
	shots = true
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_main.call_deferred()

func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	begin(3, 2)
	await snap("r2_h4_briefing")
	game.state = game.State.TITLE
	game.level_index = 3
	game.menu_sel = 0
	await snap("r2_title_h4")
	quit()
