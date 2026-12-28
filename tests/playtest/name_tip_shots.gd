extends "res://tests/shots.gd"
## The online name page and pill, and a tip card's close button -> shots/name_*.png, tip_*.png.
## Run (needs a GPU, not headless):
##   godot --path . --rendering-method gl_compatibility --script res://tests/playtest/name_tip_shots.gd -- --no-save

const GS := preload("res://tests/guard_smarts_test.gd")


func _key(kc: int, unicode := 0) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.physical_keycode = kc
	e.keycode = kc
	e.unicode = unicode
	game.online_ui._input(e)


func _shots() -> void:
	await _wait(5)
	GameSettings.inst().player_name = ""
	game._open_online()
	await _snap("name_1_menu_unset")
	_key(KEY_N)
	for ch in "Pip egg":
		_key(KEY_A, ch.unicode_at(0))
	await _snap("name_2_page")
	_key(KEY_ENTER)
	await _snap("name_3_menu_set")
	_key(KEY_ESCAPE)
	await _wait(5)
	# a heist tip with its close button (mouse visible: the ×)
	_room(GS.EV_ROOM, 1)
	if game.state_name() != "PLAYING":
		game.start_turn()
	game.freeze_ticks = 0
	await _wait(60)
	await _snap("tip_1_close")
	var dh: DesignHud = null
	for c in game.get_children():
		if c is DesignHud:
			dh = c
	if dh != null and not dh._close_hits.is_empty():
		dh.close_tip(String(dh._close_hits[0][1]))
	await _snap("tip_2_closed")
	quit(0)
