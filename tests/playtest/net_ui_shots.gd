extends "res://tests/playtest/ui_shots.gd"
## Find a crew + reconnect / drop-in screens (scripts/online_rooms.gd, scripts/net_hud.gd):
## the Play online menu, the search, the quick-play host's waiting page, Host a room's Public
## row, the crew lobby's waiting line, and in a heist: Reconnecting…, a held seat's banner,
## watching (drop-in) and catching up. Needs a GPU. The save is never written.
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --script res://tests/playtest/net_ui_shots.gd -- --no-save [tag] [WxH]
##   phone: ... -- --no-save --touch --web-dpr=2 phone 1688x780   (and 1136x640)
## -> shots/ui_<tag>_<screen>_<size>.png


func _net_reset() -> void:
	var net = game.net
	net.active = false
	net.is_host = false
	net.reconnecting = false
	net.watching = false
	net._await_resume = false
	net.seat_peer = [0, 0, 0, 0, 0, 0]
	net.seat_name = ["", "", "", "", "", ""]
	net.hold_until = [0, 0, 0, 0]
	net.local_idx = 0


func _net_screens() -> void:
	var ui = game.online_ui
	GameSettings.inst().player_name = "Pip"
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	# ---- Play online: Find a crew first
	ui.open(Callable(), 0)
	await _u("n01_online_menu")
	# ---- the search
	ui._go(ui.Page.QUICK)
	ui.busy = true
	ui.status = "Looking for an open crew…"
	await _u("n02_quick_search")
	ui.busy = false
	ui.error = "Couldn't reach the room server. Check your internet connection."
	await _u("n02b_quick_error")
	# ---- the quick-play host, waiting (Public on)
	var net = game.net
	net.active = true
	net.is_host = true
	net.seat_peer = [1, 0, 0, 0, 0, 0]
	net.seat_name = ["Pip", "", "", "", "", ""]
	ui._go(ui.Page.HOST)
	ui.room = "K7QXD4"
	ui.quick = true
	ui.public_room = true
	ui._room_at = -10.0
	await _u("n03_quick_host")
	# ---- Host a room: private until Public is flipped
	ui.quick = false
	ui.public_room = false
	ui.sel = 2
	await _u("n04_host_private")
	ui.close()
	# ---- the crew lobby while a quick-play room waits
	game.state = game.State.LOBBY
	game.lobby_msg = QuickPlay.waiting_line(1)
	await _u("n05_lobby_waiting")
	game.lobby_msg = ""
	_net_reset()
	# ---- in a heist: a crewmate's seat held for them (everyone sees it)
	_hud_scene()
	net.active = true
	net.is_host = true
	net.seat_peer = [1, -1, 0, 0, 0, 0]
	net.seat_name = ["Pip", "Mochi", "", "", "", ""]
	net.hold_until = [0, Time.get_ticks_msec() + 27500, 0, 0]
	await _u("n06_held_seat", 12)
	# ---- our own link dropped: Reconnecting…
	net.is_host = false
	net.local_idx = 1
	net.seat_peer = [1, 2, 0, 0, 0, 0]
	net.hold_until = [0, 0, 0, 0]
	net.reconnecting = true
	net.reconnect_until = Time.get_ticks_msec() + 24500
	net._retry_at = Time.get_ticks_msec() + 9999999
	await _u("n07_reconnecting", 12)
	NetHud.ask_leave = true
	await _u("n07b_reconnect_ask", 12)
	NetHud.ask_leave = false
	net.reconnecting = false
	# ---- dropped in mid-heist: watching a crewmate until the next loop
	net.watching = true
	net.local_idx = 0
	net.seat_peer = [1, 2, 0, 0, 0, 0]
	net.seat_name = ["Pip", "Mochi", "", "", "", ""]
	await _u("n08_watching", 12)
	game.pause_open = true
	await _u("n08b_watching_paused", 12)      # (the card waits under the pause menu)
	game.pause_open = false
	net.watching = false
	# ---- back in the seat, catching up
	net._await_resume = true
	net.local_idx = 1
	await _u("n09_catching_up", 12)
	_net_reset()
	# ---- a briefing's "Starting in 3…": clear of the Mastery card
	game.set_players(1)
	game.load_level(0)
	game._show_briefing()
	game.state = game.State.BRIEFING
	game.go_count_at = Gfx.now() + 30.0
	await _u("n10_go_count", 12)
	game.go_count_at = -1.0
	# ---- smooth mode on: the Graphics tab's tags and its row
	var gs := GameSettings.inst()
	gs._smooth_any = true
	gs.values["smooth_on"] = 1
	gs.smooth_refresh()
	game._open_settings()
	gs.ui.tab = 0
	await _u("n11_smooth_graphics", 12)
	var rows: Array = gs.ui._rows()
	for i in rows.size():
		if String(rows[i]["id"]) == "smooth_mode":
			gs.ui.sel[0] = i
	await _u("n11b_smooth_row", 12)
	# ---- the bug report card
	gs.ui.open_bug_report()
	await _u("n12_bug_card", 12)
	gs.values["smooth_on"] = 0
	gs.smooth_refresh()
	gs._smooth_any = false
	gs.ui.close()
	game.settings_open = false
	game.state = game.State.TITLE


func _shots() -> void:
	sizes = [Vector2i(1280, 720)]
	tag = "net"
	_uarg()
	await _wait(5)
	game.show_paths = false
	for sz in sizes:
		await _set_sz(sz)
		cur = "%dx%d" % [sz.x, sz.y]
		await _net_screens()
	quit()
