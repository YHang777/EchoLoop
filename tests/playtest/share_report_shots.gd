extends "res://tests/playtest/ui_shots.gd"
## The bug report and the share card: Settings > Gameplay with the Copy bug report row, the
## report's preview card, a won receipt with Share, the Share sheet, and the share picture itself.
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --script res://tests/playtest/share_report_shots.gd -- --no-save [tag] [WxH...]
##   (a phone: add --touch --web-dpr=2 and 1688x780 / 1136x640)
## -> shots/ui_<tag>_<screen>_<size>.png and shots/share_card_<size>_<crew>.png. The save is never written.


func _report() -> void:
	var gs := GameSettings.inst()
	game.set_players(1)
	game.load_level(0)
	game.start_turn()
	game.state = game.State.PLAYING
	await _wait(20)
	game._open_settings()
	var ui = gs.ui
	ui._set_tab(3)
	ui.sel[3] = gs.rows_in(3).map(func(r): return r["id"]).find("bug_report")
	ui._snap_scroll()
	await _u("settings_bug_row", 20)
	push_warning("A sample warning for the shot")
	ui.open_bug_report()
	await _u("bug_card", 20)
	ui._bug.scroll_by(2000.0)
	await _u("bug_card_end", 10)
	ui._bug.close()
	ui.toast(ui._bug.COPIED)
	await _u("bug_copied", 2)
	ui.close()
	game.settings_open = false
	game.state = game.State.TITLE


func _share(prog) -> void:
	game.fx_card_at = Gfx.now() - 30.0
	prog.last_payout = won_payout.duplicate(true)
	prog.payout_ui.show_receipt()
	prog.payout_ui._t0 = Gfx.now() - 2.5     # (past the win card's moment)
	await _u("receipt_share", 60)
	prog.payout_ui.open_share()
	var sh = prog.payout_ui._share
	for i in 60:
		if sh.image != null:
			break
		await process_frame
	await _u("share_sheet", 10)
	if sh.image != null:
		sh.image.save_png("res://shots/share_card_%s_%d.png" % [cur, game.players.size()])
		print("shot share_card_%s" % cur)
	sh.close()
	# a crew of four, online names (one long), to see the card with every seat
	var net = game.net
	net.active = true
	net.seat_peer = [1, 7, 8, 9, 0, 0]
	net.seat_name = ["Pipkin", "Mossbeard the Bold", "Bo", "Player D", "", ""]
	game.players = ["A", "B", "C", "D"]
	prog.payout_ui.open_share()
	for i in 60:
		if sh.image != null:
			break
		await process_frame
	await _wait(3)
	if sh.image != null:
		sh.image.save_png("res://shots/share_card_%s_4.png" % cur)
	sh.close()
	net.active = false
	net.seat_peer = [0, 0, 0, 0, 0, 0]
	net.seat_name = ["", "", "", "", "", ""]
	game.players = ["A", "B"]
	prog.payout_ui.visible = false


func _shots() -> void:
	sizes = [Vector2i(1600, 900)]
	tag = "share"
	_uarg()
	await _wait(5)
	game.show_paths = false
	game.variant_override = BASE_LAYOUT.duplicate()
	_make_win()
	for sz in sizes:
		await _set_sz(sz)
		cur = "%dx%d" % [sz.x, sz.y]
		var prog = game.prog
		_wallet(prog)
		await _report()
		await _share(prog)
	print("SHARE SHOTS DONE")
	quit()
