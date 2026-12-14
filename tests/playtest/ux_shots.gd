extends "res://tests/shots_coop.gd"
## UX pass review: briefing framing, ghost fade, name tags, bottom HUD, pause menu, tells
## -> shots/ux_*.png.  Optional args pick sections: brief ghosts tags hud menu tells
## Run (needs a GPU, not headless):  godot --path . --script res://tests/playtest/ux_shots.gd -- --no-save [sections]


func _want(section: String) -> bool:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a): return a != "--no-save")
	return args.is_empty() or section in args


func _brief(n: int, idx: int) -> void:
	game.set_players(n)
	game.load_level(idx)
	game._show_briefing()
	for v in game.views:
		v.cam_xform = game._overhead_xform()
	await _snap("ux_brief_h%d_p%d" % [idx + 1, n])


func _shots() -> void:
	await _wait(5)
	game.show_paths = false
	if _want("brief"):
		await _brief(1, 0)
		await _brief(2, 1)
		await _brief(3, 2)
		await _brief(2, H4)
		await _brief(4, H4)
	quit()
