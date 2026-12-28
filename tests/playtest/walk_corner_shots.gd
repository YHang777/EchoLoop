extends "res://tests/playtest/ui_shots.gd"
## The phone's corner Menu button while walking the hideout (top left, clear of the move stick).
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --script res://tests/playtest/walk_corner_shots.gd -- --no-save --touch --web-dpr=2 walk 1688x780
## -> shots/ui_walk_corner_<size>.png. The save is never written.


func _shots() -> void:
	sizes = [Vector2i(1688, 780)]
	tag = "walk"
	_uarg()
	await _wait(5)
	game.show_paths = false
	for sz in sizes:
		await _set_sz(sz)
		cur = "%dx%d" % [sz.x, sz.y]
		var prog = game.prog
		_wallet(prog)
		var hw: HideoutWorld = game.hideout_world
		hw.force = true
		hw.visited = true
		game.set_players(1)
		game.load_level(0)
		game.state = game.State.TITLE
		GameSettings.inst().set_value("hideout_mode", 0, false)
		prog.open_hideout(-1)
		hw.mode = "walk"
		await _u("corner", 60)
		hw.leave()
	print("WALK SHOTS DONE")
	quit()
