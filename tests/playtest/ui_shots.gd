extends "res://tests/playtest/qa_shots.gd"
## UI pass: every screen at 1280x720 and 1920x1080 -> shots/ui_<tag>_<screen>_<size>.png.
## The save is never written (progression persist off, `--no-save`). Needs a GPU:
##   godot --path . --script res://tests/playtest/ui_shots.gd -- --no-save <tag> [sizes...] [only=<screen>]
## <tag> is "before" / "after" (default "after"). Sizes default to 1280x720 and 1920x1080.

var tag := "after"
var sizes: Array = [Vector2i(1280, 720), Vector2i(1920, 1080)]
var only := ""
var cur := ""


func _uarg() -> void:
	var custom: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			continue      # (--no-save, --touch: flags for the game itself)
		if a.begins_with("only="):
			only = a.substr(5)
		elif "x" in a and a.split("x").size() == 2 and a.split("x")[0].is_valid_int():
			custom.append(Vector2i(int(a.split("x")[0]), int(a.split("x")[1])))
		else:
			tag = a
	if not custom.is_empty():
		sizes = custom


func _u(name: String, frames := 24) -> void:
	if only != "" and not name.begins_with(only):
		return
	game.fx_turn_start = -10.0
	await _wait(frames)
	await create_timer(1.6).timeout     # entrance motion settles (count-ups, reveals)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	var img := root.get_texture().get_image()
	img.save_png("res://shots/ui_%s_%s_%s.png" % [tag, name, cur])
	print("shot ui_%s_%s_%s" % [tag, name, cur])


func _wallet(prog) -> void:
	prog.persist = false
	prog.reset_state()
	prog.crew_fund = 2840
	prog.personal = 615
	prog.rep = 760
	prog.heat = 2
	prog.owned = {"tension_wrench": true, "carry_harness": true, "echo_trim": true}
	prog.stock = {"smoke_charge": 3, "door_wedge": 2, "extra_loop_cell": 1}
	prog.loadout["seats"][0] = {"tools": ["tension_wrench", "carry_harness"], "kit": [["smoke_charge", 1], ["door_wedge", 1], ["", 0]]}
	prog.clears = {"0": 2, "1": 1}
	prog.history = [
		{"result": "won", "level": "2. Over the Gap", "net": 1418, "heat": 2},
		{"result": "busted", "level": "3. The Night Shift", "net": 0, "heat": 1},
	]


func _screens() -> void:
	var prog = game.prog
	_wallet(prog)
	var gs := GameSettings.inst()
	# ---- title
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	game.menu_sel = 0
	await _u("01_title", 40)
	# ---- lobby host + join
	game.lobby_msg = ""
	game.state = game.State.LOBBY
	game.net.is_host = true
	game.net.active = true
	game.net.seat_peer = [1, 2, 3, 0, 0, 0]
	game.net.seat_name = ["Ace", "Bo", "Cy", "", "", ""]
	game.net.seat_ready = [true, true, false, false, false, false]
	game.net.seat_ping = [0, 34, 81, 0]
	await _u("02_lobby_host")
	game.net.active = false
	game.net.is_host = false
	game.net.seat_peer = [0, 0, 0, 0, 0, 0]
	game.typing_ip = true
	game.join_ip = "192.168.1.4"
	await _u("03_lobby_join")
	game.typing_ip = false
	game.state = game.State.TITLE
	# ---- hideout tabs
	for t in 9:     # every tab, the jobs board too
		prog.hideout.open(t)
		prog.hideout.sel[t] = 0
		await _u("04_hideout_%d" % t, 30)
	prog.hideout.open(0)
	prog.hideout.sel[0] = 2
	await _u("04_hideout_0b", 30)
	prog.hideout.open(2)
	prog.hideout.toast("Bought Smoke Charge  (-$60)")
	await _u("04_hideout_toast", 8)
	prog.hideout.close()
	# ---- settings tabs
	for t in gs.TABS.size():
		gs.open_menu(Callable(), t)
		await _u("05_settings_%d" % t)
		gs.ui.close()
	# ---- briefing
	game.set_players(2)
	game.load_level(0)
	game._show_briefing()
	for v in game.views:
		v.cam_xform = game._overhead_xform()
	await _u("06_briefing", 30)
	# ---- in heist
	_hud_scene()
	await _u("07_hud")
	game.tablet_up = true
	await _u("08_tablet")
	game.tablet_up = false
	game.open_pause()
	await _u("09_pause")
	game.pause_open = false
	game.ask_confirm("Leave the heist?", "Your crew's loops so far are lost.", "LEAVE", func(): pass)
	await _u("10_confirm")
	game.confirm = {}
	# stand at the heist's keypad (the overlay closes itself when nobody is beside one)
	if not game.level.keypads.is_empty():
		var kc: Vector2i = game.level.keypads[0]["cell"]
		for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			if not game.level._wallish(kc + d):
				game.lives[0].position = Level.center(kc + d)
				break
	game.keypad_open = true
	game.keypad_typed = "47"
	await _u("11_keypad")
	game.keypad_open = false
	# ---- receipts
	prog.last_payout = {"result": "busted", "level": "3. The Night Shift", "level_index": 2, "loops": 3, "rep": 25,
		"rank_before": 4, "rep_before": 495, "heat_before": 2, "heat_after": 4,
		"lost": {"smoke_charge": 2, "door_wedge": 1}, "crew": 2, "boss": true}
	prog.payout_ui.show_receipt()
	await _u("12_bust_receipt", 60)
	prog.payout_ui.visible = false
	if not won_payout.is_empty():
		prog.last_payout = won_payout
		prog.payout_ui.show_receipt()
		await _u("13_win_receipt", 60)
		prog.payout_ui.visible = false
	game.state = game.State.FAILED
	await _u("15_failed_card")
	game.state = game.State.WON
	await _u("16_won_card")
	game.state = game.State.TITLE


var won_payout := {}


## A real won heist (L1 duo) for an honest receipt.
func _make_win() -> void:
	var prog = game.prog
	prog.persist = false
	game.test_mode = true
	game.set_players(2)
	game.load_level(0)
	var R1 := ref_plans(0, 2)
	for plans in R1["loops"]:
		game.start_turn()
		_play(plans)
	game.test_mode = false
	won_payout = prog.last_payout.duplicate(true)
	# the hud's won / failed cards
	cur = "1280x720"


func _shots() -> void:
	_uarg()
	await _wait(5)
	game.show_paths = false
	game.variant_override = BASE_LAYOUT.duplicate()
	_make_win()
	for sz in sizes:
		await _set_sz(sz)
		cur = "%dx%d" % [sz.x, sz.y]
		await _screens()
		# intro with the skip ring
		if only == "" or "14".begins_with(only) or only.begins_with("14"):
			game.play_intro()
			var cin: Cinematic = game.intro
			cin.playing = false
			var tm := cin.shot_mid(2)
			for k in 6:
				cin.seek(tm)
				await process_frame
			await _u("14_intro")
			cin.queue_free()
			game.intro = null
			await _wait(3)
	print("UI SHOTS DONE")
	quit()


func _set_sz(sz: Vector2i) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	get_root().min_size = Vector2i.ZERO
	get_root().size = sz
	await _wait(10)
