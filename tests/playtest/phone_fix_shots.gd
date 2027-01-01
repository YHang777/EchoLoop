extends "res://tests/playtest/ui_shots.gd"
## The walkable lobby's corner, Ready pill and wallet, the corner Menu button over the Esc menu
## and Settings, and a heist tip card's close button (phone, desktop and gamepad).
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --script res://tests/playtest/phone_fix_shots.gd -- --no-save [tag] [WxH...]
##   (a phone: add --touch --web-dpr=2 and 1688x780 / 1136x640)
## -> shots/ui_<tag>_<screen>_<size>.png. The save is never written.


func _lobby(prog) -> void:
	var hw: HideoutWorld = game.hideout_world
	hw.force = true
	hw.visited = true
	GameSettings.inst().set_value("hideout_mode", 0, false)
	var net = game.net
	net.active = true
	net.is_host = true
	net.local_idx = 0
	net.transport = "webrtc"
	game.online_ui.room = "K7QXD4"
	net.seat_peer = [1, 1, 1, 0, 0, 0]
	net.seat_name = ["Ace", "Bo", "Cy", "", "", ""]
	net.seat_ready = [true, false, false, false, false, false]
	game.state = game.State.LOBBY
	game.players = net.occupied()
	hw.lobby._spawn_in()
	await _wait(10)
	while game.curtain != null and game.curtain.is_up():
		await process_frame
	hw.mode = "walk"
	await _u("lobby_walk", 60)
	hw.lobby.copy_code()
	await _u("lobby_copied", 4)
	game.open_esc_menu("lobby")
	await _u("lobby_esc", 20)
	game.esc_menu.close()
	await _wait(5)
	hw.leave()
	net.active = false
	net.is_host = false
	net.seat_peer = [0, 0, 0, 0, 0, 0]
	game.state = game.State.TITLE


func _hideout(prog) -> void:
	var hw: HideoutWorld = game.hideout_world
	hw.force = true
	hw.visited = true
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	GameSettings.inst().set_value("hideout_mode", 0, false)
	prog.open_hideout(-1)
	hw.mode = "walk"
	await _u("walk", 60)
	game.open_esc_menu("hideout")
	await _u("walk_esc", 20)
	game._open_settings()
	await _u("walk_settings", 20)
	GameSettings.inst().ui.close()
	game.settings_open = false
	game.esc_menu.close()
	await _wait(5)
	hw.leave()


func _tip(prog) -> void:
	game.set_players(1)
	game.load_level(0)
	game.start_turn()
	game.state = game.State.PLAYING
	await _wait(10)
	var dh: DesignHud = game.design_hud
	dh._sight_kind = "laser"
	dh._sight_at = Gfx.now()
	dh._sight_next = Gfx.now() + 100.0
	await _u("tip", 20)
	GameSettings.inst().using_pad = true
	dh._sight_at = Gfx.now()
	await _u("tip_pad", 20)
	GameSettings.inst().using_pad = false


func _shots() -> void:
	sizes = [Vector2i(1688, 780)]
	tag = "fix"
	_uarg()
	await _wait(5)
	game.show_paths = false
	for sz in sizes:
		await _set_sz(sz)
		cur = "%dx%d" % [sz.x, sz.y]
		var prog = game.prog
		_wallet(prog)
		await _lobby(prog)
		await _hideout(prog)
		await _tip(prog)
	print("FIX SHOTS DONE")
	quit()
