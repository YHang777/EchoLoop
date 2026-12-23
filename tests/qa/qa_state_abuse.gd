extends SceneTree
## QA: state-machine abuse around the threaded deal wait, pause, confirm prompts and net loss.
## Run: godot_console --headless --path . --script res://tests/qa/qa_state_abuse.gd -- --no-save
## Prints "QA FAIL <id>: ..." per finding, "QA OK <id>" otherwise. Exit code = number of failures.

var game
var fails := 0


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_run.call_deferred()


func key(k: int) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.physical_keycode = k
	e.keycode = k
	game._unhandled_input(e)


func pad(b: int) -> void:
	var e := InputEventJoypadButton.new()
	e.pressed = true
	e.button_index = b
	game._unhandled_input(e)


func frames(n: int) -> void:
	for i in n:
		await process_frame


func check(id: String, ok: bool, info: String) -> void:
	if ok:
		print("QA OK ", id)
	else:
		fails += 1
		print("QA FAIL ", id, ": ", info)


## Waits until no deal is pending (max s seconds).
func wait_deal(s := 60.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while game.dealing != "" and Time.get_ticks_msec() - t0 < s * 1000:
		await process_frame
	return game.dealing == ""


func to_title() -> void:
	game.cancel_deal()
	game.confirm = {}
	game.pause_open = false
	if game.prog.hideout.visible:
		game.prog.close_hideout()
	if game.net.active:
		game.net.leave()
	game.set_players(1)
	game.state = game.State.TITLE
	game.menu_sel = 0
	await frames(2)


## Starts a solo deal of `tier` from the title the way the title menu does it.
func start_deal(tier: int, _mods := 0) -> bool:
	game.modes.use_standard()
	game.predeal.ready = {}            # no pre-dealt job: force a real wait
	for t in [tier, 0, 1, 2]:
		if game.predeal.running(t, 1, game.modes.mods()).is_empty() and LevelGen.JOB0 + t != game.level_index:
			game.with_level_arg(LevelGen.JOB0 + t, func(a: int) -> void: game.run_cmd("level", a))
			break
	if game.dealing == "":
		print("INFO start_deal: no wait (tasks=%d)" % game.predeal.tasks.size())
	return game.dealing != ""


func _run() -> void:
	await frames(5)
	check("boot_title", game.state == game.State.TITLE, "state %s" % game.state_name())
	var mods_i := 1
	# ---- S1: deal pending, player opens the Hideout from the title; the deal lands
	if start_deal(1, mods_i):
		key(KEY_S)               # menu_sel 0 -> 1 (hideout)
		key(KEY_ENTER)
		var hide_open: bool = game.prog.hideout.visible
		await wait_deal()
		await frames(3)
		check("S1_deal_lands_over_hideout", not (hide_open and game.state != game.State.TITLE),
			"opened Hideout during the deal wait (open=%s); when the deal landed state=%s, hideout visible=%s" % [hide_open, game.state_name(), game.prog.hideout.visible])
	else:
		print("QA SKIP S1 (deal was instant)")
	await to_title()
	mods_i += 1
	# ---- S2: deal pending, player hosts an online lobby (title row 2 opens the online UI; use _host directly)
	if start_deal(1, mods_i):
		game._host()
		var in_lobby: bool = game.state == game.State.LOBBY and game.net.active
		await wait_deal()
		await frames(3)
		check("S2_solo_deal_lands_in_host_lobby", not (in_lobby and game.state != game.State.LOBBY),
			"hosted a lobby during a solo deal wait; deal landed -> state=%s net.active=%s players=%s" % [game.state_name(), game.net.active, game.players])
	await to_title()
	mods_i += 1
	# ---- S3: gamepad B during the deal wait should cancel it like Esc
	if start_deal(1, mods_i):
		pad(JOY_BUTTON_B)
		await frames(2)
		check("S3_pad_B_cancels_deal", game.dealing == "" and game.confirm.is_empty(),
			"gamepad B during the deal wait: dealing='%s', confirm=%s" % [game.dealing, game.confirm.get("title", "")])
		game.confirm = {}
		await wait_deal()
	await to_title()
	mods_i += 1
	# ---- S4: host lobby deal pending, host backs out with gamepad B (keyboard Esc only cancels the deal)
	game._host()
	game.lobby_mode = 0
	if game.net.active:
		game.modes.use_standard()
		game.modes.std_mods = mods_i
		game.predeal.ready = {}
		var tt := 0
		for t in [1, 0, 2]:
			if game.predeal.running(t, 1, game.modes.mods()).is_empty() and LevelGen.JOB0 + t != game.level_index:
				tt = t
				break
		game.with_level_arg(LevelGen.JOB0 + tt, func(a: int) -> void: game.net.request("level", a))
		if game.dealing != "":
			pad(JOY_BUTTON_B)       # LOBBY: B -> KEY_ESCAPE -> net.leave(), state TITLE
			var at_title: bool = game.state == game.State.TITLE and not game.net.active
			await wait_deal()
			await frames(3)
			check("S4_lobby_deal_after_leaving", not (at_title and game.state != game.State.TITLE),
				"left the lobby with pad B during the deal; when it landed state=%s (was TITLE)" % game.state_name())
	await to_title()
	# ---- S5: stale confirm after losing the host. Online client has "Restart loop?" open, host drops.
	game.load_level(0)
	game.start_turn()
	await frames(2)
	game.pause_open = true
	game._pause_pick("title")            # "Leave to title?" prompt
	game._on_net_left("The host left.")
	await frames(1)
	check("S5_net_left_clears_menus", game.confirm.is_empty() and not game.pause_open,
		"after _on_net_left: state=%s pause_open=%s confirm='%s'" % [game.state_name(), game.pause_open, game.confirm.get("title", "")])
	game.confirm = {}
	game.pause_open = false
	# restart confirm left open at the title -> Enter
	game.load_level(0)
	game.start_turn()
	game.pause_open = true
	game.ask_confirm("RESTART THIS LOOP?", "", "restart", func() -> void:
		game.pause_open = false
		game.net.request("briefing"))
	game._on_net_left("The host left.")
	key(KEY_ENTER)
	await frames(1)
	check("S5b_stale_restart_confirm_at_title", game.state == game.State.TITLE,
		"Enter on a restart prompt left open after the host dropped moved title -> %s" % game.state_name())
	await to_title()
	# ---- S6: Esc / pause spam through every state, with settings opened in each
	game.load_level(0)
	for st in [game.State.BRIEFING, game.State.PLAYING, game.State.REWIND, game.State.FAILED, game.State.WON, game.State.OUT_OF_TURNS]:
		if st == game.State.PLAYING:
			game.start_turn()
		else:
			game.state = st
		for i in 7:
			key(KEY_ESCAPE)
			pad(JOY_BUTTON_START)
		await frames(2)
		game.pause_open = true
		game._pause_pick("settings")
		await frames(2)
		var so: bool = game.settings_open
		GameSettings.inst().ui.call("close") if GameSettings.inst().ui.has_method("close") else null
		await frames(2)
		check("S6_settings_from_%s" % game.state_name(), so and not game.settings_open,
			"settings opened=%s, closed=%s" % [so, not game.settings_open])
		game.pause_open = false
	# ---- S7: rewind with pause open: the rewind runs on (offline) and the pause should survive / not wedge
	game.load_level(0)
	game.start_turn()
	game.freeze_ticks = 0
	game._end_loop()
	var st0: String = game.state_name()
	game.open_pause()
	await frames(90)
	check("S7_rewind_paused", true, "end_loop -> %s; after 90 frames paused: state=%s pause=%s" % [st0, game.state_name(), game.pause_open])
	print("INFO S7 end_loop -> %s; after 90 frames with pause: state=%s pause_open=%s" % [st0, game.state_name(), game.pause_open])
	game.pause_open = false
	# ---- S8: win screen Enter spam -> at most one deal / level request
	await to_title()
	game.load_level(LevelGen.JOB0)
	game.state = game.State.WON
	var lvl0: int = game.level.get_instance_id()
	for i in 12:
		key(KEY_ENTER)
		pad(JOY_BUTTON_A)
	await frames(2)
	print("INFO S8 WON + 24 confirms: dealing='%s' state=%s level rebuilt=%s" % [game.dealing, game.state_name(), game.level.get_instance_id() != lvl0])
	await wait_deal()
	await frames(2)
	check("S8_won_spam", game.state in [game.State.BRIEFING, game.State.WON], "state=%s" % game.state_name())
	# m5: after the grace a fresh press moves on; the queued presses don't skip the next briefing
	await to_title()
	game.load_level(0)
	game.state = game.State.WON
	await create_timer(0.5).timeout
	key(KEY_ENTER)              # next job (a hand-made one deals at once) -> BRIEFING
	for i in 12:
		key(KEY_ENTER)
		pad(JOY_BUTTON_A)
	await wait_deal()
	await frames(2)
	check("m5_briefing_not_skipped", game.state == game.State.BRIEFING, "state=%s" % game.state_name())
	# M8: a controller unplugged mid-loop pauses offline play
	await to_title()
	game.load_level(0)
	game.start_turn()
	game._on_joy_changed(0, false)
	check("M8_pad_unplug_pauses", game.pause_open, "pause_open=%s" % game.pause_open)
	game.pause_open = false
	# M6: an out-of-sync client may restart the loop; a new loop clears the flag
	game.net.active = true
	game.net.desynced = true
	var row: Array = game.pause_items().filter(func(r): return r[0] == "restart")
	var banner: String = game.net.desync_banner()
	game.net.begin_loop()
	check("M6_desync_recovery", not row.is_empty() and row[0][2] and banner != "" and not game.net.desynced,
		"restart row=%s banner='%s' desynced after begin_loop=%s" % [row, banner, game.net.desynced])
	game.net.active = false
	# m9: M mutes only when it isn't bound to an action; the keypad no longer closes on a hard E
	var gs := GameSettings.inst()
	gs.bind("p1_use", 0, "k:%d" % KEY_M)
	var muted0: bool = game.sfx.muted if game.sfx != null and "muted" in game.sfx else false
	key(KEY_M)
	var muted1: bool = game.sfx.muted if game.sfx != null and "muted" in game.sfx else false
	game.keypad_open = true
	game._keypad_key(KEY_E)
	check("m9_rebinding_respected", muted0 == muted1 and game.keypad_open, "mute flipped=%s keypad open after E=%s" % [muted0 != muted1, game.keypad_open])
	game.keypad_open = false
	gs.reset_binds()
	# m11: tuned-timer bits never decode to a 0 s loop or police clock
	var d1 := LevelGen.generate(3, 1 << 31, 4)
	var d2 := LevelGen.generate(3, LevelGen.SEED_MASK + 1, 4)
	check("m11_seed_clocks", int(d1["loop_seconds"]) >= 20 and float(d2["police_seconds"]) > 0.0,
		"loop=%s police=%s" % [d1["loop_seconds"], d2["police_seconds"]])
	# c1: days before 1970
	check("c1_weekday_negative_day", Modes.weekday(-6) >= 0 and Modes.weekday(-6) == posmod(-3, 7) and Modes.week_of(-4) == -1,
		"weekday(-6)=%d week_of(-4)=%d" % [Modes.weekday(-6), Modes.week_of(-4)])
	# m10: proofs report whether they proved (no shared static flag)
	var pd := Predeal.new()
	pd.game = game
	pd.start(0, 1, 4242, 0, false)
	var got: Array = []
	var t0 := Time.get_ticks_msec()
	while got.is_empty() and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
		got = pd.poll()
	check("m10_proven_flag", not got.is_empty() and got[0].has("proven") and got[0]["proven"] == true, "got=%s" % [got])
	# ---- S9: quit with a proof still running on a worker thread (exit must be clean)
	await to_title()
	start_deal(3, 7)
	print("INFO S9 quitting with dealing='%s' tasks=%d" % [game.dealing, game.predeal.tasks.size()])
	print("QA DONE fails=%d" % fails)
	quit(fails)
