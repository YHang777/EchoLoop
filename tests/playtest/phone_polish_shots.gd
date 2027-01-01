extends "res://tests/playtest/ui_shots.gd"
## Phone layout pass for the menus that had only the PC layout: every hideout tab (top and
## scrolled to the bottom), the wardrobe, the receipts and the win / fail cards, the crew lobby,
## the online menu, the title, the walkable hideout's pick pill and the trophy card. Needs a GPU.
##   godot --path . --script res://tests/playtest/phone_polish_shots.gd -- --no-save --touch --web-dpr=2 <tag> 1688x780 [only=<prefix>]
## (--web-dpr=2 at 1688x780: an 844x390 CSS px phone, the compact canvas the phone really gets)
## -> shots/ui_<tag>_<screen>_<size>.png. The save is never written.


func _hide() -> void:
	var ui = game.prog.hideout
	ui.scroll = 0.0


func _pp() -> void:
	var prog = game.prog
	_wallet(prog)
	var ui = prog.hideout
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	game.menu_sel = 0
	await _u("p00_title", 40)
	game.menu_sel = 4
	await _u("p00b_title_settings")
	game.menu_sel = 0
	# ---- hideout menu tabs: the top, then scrolled to the end
	for t in 9:
		ui.open(t)
		ui.sel[t] = 0
		ui.scroll = 0.0
		await _u("p01_hideout_%d" % t, 30)
		ui.scroll = 9999.0
		await _u("p01_hideout_%db" % t, 12)
	ui.open(6)
	ui.scroll = 0.0
	var ncat := Cosmetics.SLOTS.size()
	ui.sel[6] = ncat + 3
	await _u("p02_wardrobe_item", 30)
	ui.open(2)
	ui.scroll = 0.0
	ui.toast("Bought Smoke Charge  (-$60)")
	await _u("p03_hideout_toast", 8)
	ui.close()
	# ---- crew lobby (host)
	game.lobby_msg = ""
	game.state = game.State.LOBBY
	game.net.is_host = true
	game.net.active = true
	game.net.seat_peer = [1, 2, 3, 0, 0, 0]
	game.net.seat_name = ["Ace", "Bo", "Cy", "", "", ""]
	game.net.seat_ready = [true, true, false, false, false, false]
	game.net.seat_ping = [0, 34, 81, 0]
	await _u("p04_lobby_host")
	game.net.active = false
	game.net.is_host = false
	game.net.seat_peer = [0, 0, 0, 0, 0, 0]
	game.state = game.State.TITLE
	game.online_ui.open(Callable(), 0)
	await _u("p05_online_menu")
	game.online_ui.open(Callable(), 2)
	await _u("p05b_online_join")
	game.online_ui.close()
	# ---- receipts and cards
	game.set_players(2)
	game.load_level(0)
	_hud_scene()
	prog.last_payout = {"result": "busted", "level": "3. The Night Shift", "level_index": 2, "loops": 3, "rep": 25,
		"rank_before": 4, "rep_before": 495, "heat_before": 2, "heat_after": 4,
		"lost": {"smoke_charge": 2, "door_wedge": 1}, "crew": 2, "boss": true}
	prog.payout_ui.show_receipt()
	await _u("p06_bust_receipt", 60)
	prog.payout_ui.visible = false
	if not won_payout.is_empty():
		prog.last_payout = won_payout
		prog.payout_ui.show_receipt()
		await _u("p07_win_receipt", 60)
		prog.payout_ui.visible = false
	game.state = game.State.FAILED
	await _u("p08_failed_card")
	game.state = game.State.WON
	await _u("p09_won_card")
	game.state = game.State.TITLE
	await _world()
	print("PHONE POLISH SHOTS DONE")


## The walkable hideout (online, the host's pick pill) and the trophy card.
func _world() -> void:
	if only != "" and not only.begins_with("p1"):
		return
	var prog = game.prog
	var hw = game.hideout_world
	if hw == null:
		return
	hw.force = true
	hw.visited = true
	GameSettings.inst().set_value("hideout_mode", 0, false)     # the walkable Print Shop (a phone defaults to the menu)
	prog.hideout.visible = false
	game.state = game.State.TITLE
	game.set_players(1)
	prog.open_hideout(-1)
	await _wait(10)
	game.net.active = true
	game.net.is_host = true
	hw.pos = Vector2(8.0, 6.0)
	hw.yaw = 0.0
	hw.pitch = -0.1
	hw.third_person = true
	await _u("p10_world_pick", 40)
	hw.pos = Vector2(8.0, 8.4)
	hw.yaw = 0.0
	hw.pitch = 0.05
	await _u("p10b_world_pick_boards", 30)
	game.net.active = false
	game.net.is_host = false
	prog.clears = {"0": 2, "1": 1}
	prog.refresh_trophies(null, false)
	hw.room.refresh(prog, game)
	hw.pos = Vector2(10.0, 9.85)
	hw.yaw = PI + 0.15
	hw.pitch = -0.12
	await _u("p11_trophy_card", 60)
	hw.leave()
	GameSettings.inst().set_value("hideout_mode", 1, false)


func _shots() -> void:
	sizes = [Vector2i(1688, 780)]
	tag = "pp"
	_uarg()
	await _wait(5)
	game.show_paths = false
	game.variant_override = BASE_LAYOUT.duplicate()
	_make_win()
	await _set_sz(sizes[0])
	cur = "%dx%d" % [sizes[0].x, sizes[0].y]
	await _pp()
	quit()
