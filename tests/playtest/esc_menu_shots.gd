extends "res://tests/playtest/ui_shots.gd"
## The Esc menu outside a heist (scripts/esc_menu.gd): over the walkable hideout, its Exit
## game question, over the classic hideout menu and over the online lobby. Needs a GPU.
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --script res://tests/playtest/esc_menu_shots.gd -- --no-save [tag] [WxH]
##   (a phone: add --touch --web-dpr=2 and 1688x780)
## -> shots/ui_<tag>_esc_<screen>_<size>.png. The save is never written.


func _esc_screens() -> void:
	var prog = game.prog
	_wallet(prog)
	var hw: HideoutWorld = game.hideout_world
	hw.force = true
	hw.visited = true
	var em: EscMenu = game.esc_menu
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	GameSettings.inst().set_value("hideout_mode", 0, false)
	prog.open_hideout(-1)
	hw.mode = "walk"
	await _wait(30)
	em.open("hideout")
	em.sel = 1
	await _u("esc_1_hideout", 40)
	em.sel = em.items().map(func(it): return it[0]).find("quit")
	em.pick("quit")
	await _u("esc_2_quit_confirm", 10)
	em.confirm = {}
	em.close()
	game.state = game.State.BRIEFING
	em.open("hideout")
	await _u("esc_3_hideout_briefing", 10)
	em.close()
	hw.leave()
	game.state = game.State.TITLE
	GameSettings.inst().set_value("hideout_mode", 1, false)
	prog.open_hideout(0)
	await _wait(10)
	em.open("hideout_menu")
	await _u("esc_4_hideout_menu", 20)
	em.close()
	prog.hideout.visible = false
	# the online lobby (seats faked: no connection)
	game.lobby_msg = ""
	game.state = game.State.LOBBY
	game.net.is_host = true
	game.net.active = true
	game.net.seat_peer = [1, 0, 0, 0, 0, 0]
	game.net.seat_name = ["Ace", "", "", "", "", ""]
	game.net.seat_ready = [true, false, false, false, false, false]
	em.open("lobby")
	await _u("esc_5_lobby", 30)
	em.close()
	game.net.active = false
	game.net.is_host = false
	game.net.seat_peer = [0, 0, 0, 0, 0, 0]
	game.state = game.State.TITLE


func _shots() -> void:
	sizes = [Vector2i(1152, 648)]
	tag = "esc"
	_uarg()
	await _wait(5)
	game.show_paths = false
	for sz in sizes:
		await _set_sz(sz)
		cur = "%dx%d" % [sz.x, sz.y]
		await _esc_screens()
	print("ESC SHOTS DONE")
	quit()
