extends "res://tests/shots.gd"
## Playtest pass 2: drives the menu flow with simulated GAMEPAD buttons only (title -> join
## screen -> solo -> briefing -> pause -> loop 1 -> results -> payout -> hideout -> contract)
## and captures every screen at 1280x720 and 3840x2160 -> shots/p2_*.png. Prints FLOW lines
## that say whether each step reached the expected state.
## Run (needs a GPU, not headless):  godot --path . --script res://tests/playtest/p2_shots.gd -- --no-save [4k]

var flow_bad := 0


func _pad(b: int) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	e.pressed = true
	Input.parse_input_event(e)
	await _wait(2)
	var u := InputEventJoypadButton.new()
	u.button_index = b
	u.pressed = false
	Input.parse_input_event(u)
	await _wait(3)


func _flow(what: String, ok: bool, detail := "") -> void:
	print("FLOW %s %s %s" % ["ok  " if ok else "FAIL", what, detail])
	if not ok:
		flow_bad += 1


func _sized(name: String) -> void:
	await _snap("p2_" + name)
	if "4k" in OS.get_cmdline_user_args():
		get_root().size = Vector2i(3840, 2160)
		await _wait(6)
		await _snap("p2_" + name + "_4k")
		get_root().size = Vector2i(1280, 720)
		await _wait(6)


func _shots() -> void:
	get_root().size = Vector2i(1280, 720)
	await _wait(5)
	game.prog.persist = false
	# ---- title: the pad moves the menu
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _sized("title_pad")
	# ---- join screen with the pad: type an IP, then back out
	game.menu_sel = 3
	await _pad(JOY_BUTTON_A)
	_flow("A on JOIN opens the IP box", game.typing_ip and game.state_name() == "LOBBY")
	game.join_ip = "192.168.1."
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	await _pad(JOY_BUTTON_DPAD_UP)
	await _pad(JOY_BUTTON_DPAD_UP)
	_flow("D-pad types digits", game.join_ip == "192.168.1.2", game.join_ip)
	await _pad(JOY_BUTTON_X)
	_flow("X deletes", game.join_ip == "192.168.1.", game.join_ip)
	game.join_ip = "192.168.1.2"
	await _sized("join_pad")
	await _pad(JOY_BUTTON_B)
	_flow("B leaves the join screen", game.state_name() == "TITLE" and not game.typing_ip)
	# ---- solo heist 1
	game.menu_sel = 0
	game.hud.title_sel = 0
	await _pad(JOY_BUTTON_A)
	_flow("A on SOLO opens the briefing", game.state_name() == "BRIEFING")
	await _sized("briefing_pad")
	await _pad(JOY_BUTTON_START)
	_flow("Start opens the pause menu in the briefing", game.pause_open)
	var ids: Array = game.pause_items().map(func(i): return i[0])
	_flow("pause menu has Hideout", "hideout" in ids, str(ids))
	await _sized("pause_briefing")
	game.pause_sel = ids.find("hideout")
	await _pad(JOY_BUTTON_A)
	_flow("Hideout from the pause menu", game.prog.hideout.visible)
	await _sized("hideout_from_briefing")
	await _pad(JOY_BUTTON_B)
	_flow("B closes the hideout", not game.prog.hideout.visible)
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	_flow("RB changes heist in the briefing", game.level_index == 1, str(game.level_index))
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	_flow("LB changes it back", game.level_index == 0, str(game.level_index))
	# ---- loop 1: first-loop hints
	await _pad(JOY_BUTTON_A)
	_flow("A starts the loop", game.state_name() == "PLAYING")
	await _wait(30)
	await _sized("loop1_hints_pad")
	await _pad(JOY_BUTTON_START)
	_flow("Start pauses in a loop", game.pause_open)
	await _sized("pause_loop")
	await _pad(JOY_BUTTON_B)
	_flow("B resumes", not game.pause_open)
	# ---- the safe: lock-pick overlay hints with a pad
	game.lockpick = Lockpick.new()
	await _sized("lockpick_pad")
	await _pad(JOY_BUTTON_B)
	_flow("B gives up lock-picking", game.lockpick == null)
	# ---- busted: the result card
	game.level.police_ticks = 1
	for i in 5:
		if game.is_playing():
			game.sim_tick([Actor.NEUTRAL])
	await _wait(60)
	_flow("busted -> FAILED", game.state_name() == "FAILED", game.state_name())
	await _sized("failed_pad")
	await _pad(JOY_BUTTON_Y)
	await _wait(10)
	_flow("Y restarts the heist", game.state_name() in ["BRIEFING"] or not game.confirm.is_empty(), game.state_name())
	if not game.confirm.is_empty():
		await _sized("confirm_restart")
		await _pad(JOY_BUTTON_A)
	if game.prog.payout_ui.visible:
		await _sized("payout_busted")
		await _wait(30)
		await _pad(JOY_BUTTON_B)
		_flow("B closes the receipt", not game.prog.payout_ui.visible)
	# ---- win heist 1 with the duo reference plan, then the payout and the hideout
	game.set_players(2)
	game.variant_override = BASE_LAYOUT.duplicate()
	game.load_level(0)
	var P: Array = ref_plans(0, 2)["loops"]
	_loop(P[0])
	game.start_turn()
	game.freeze_ticks = 0
	_play(P[1])
	await _wait(80)
	_flow("duo wins H1", game.state_name() == "WON", game.state_name())
	await _sized("won")
	_flow("payout receipt shows", game.prog.payout_ui.visible)
	await _wait(30)
	await _sized("payout_won")
	await _pad(JOY_BUTTON_A)
	_flow("A on the receipt opens the hideout", game.prog.hideout.visible)
	await _sized("hideout_contracts")
	for t in 6:
		await _pad(JOY_BUTTON_RIGHT_SHOULDER)
		await _sized("hideout_tab%d" % (t + 1))
	await _pad(JOY_BUTTON_START)
	_flow("Start in the hideout opens Settings", GameSettings.inst().menu_open())
	await _sized("settings_from_hideout")
	await _pad(JOY_BUTTON_B)
	await _wait(10)
	_flow("B closes Settings", not GameSettings.inst().menu_open())
	game.prog.hideout.tab = 0
	await _pad(JOY_BUTTON_A)
	await _wait(10)
	_flow("A on a contract starts it", game.state_name() == "BRIEFING" and not game.prog.hideout.visible,
		"%s %d" % [game.state_name(), game.level_index])
	await _sized("next_contract_briefing")
	# ---- short-handed co-op device: solo on the H4 vault wheel
	game.set_players(1)
	game.load_level(3)
	game.start_turn()
	game.freeze_ticks = 0
	var a: Actor = game.lives[0]
	_place(a, Level.center(Vector2i(44, 24)))
	for ch in [1, 2, 4]:
		game.level.latched[ch] = true
	for i in 20:
		game.sim_tick([Actor.NEUTRAL | Actor.USE_HELD])
	_look(0.0, -0.25)
	await _sized("wheel_short_handed")
	_flow("wheel alone shows 1 / 2", game.level.coop_need(a, game.ghosts + game.lives) == Vector2i(1, 2),
		str(game.level.coop_need(a, game.ghosts + game.lives)))
	# ---- first-person view a second into loop 1 of heist 1
	game.load_level(0)
	game.start_turn()
	game.freeze_ticks = 0
	for i in 60:
		game.sim_tick([Actor.NEUTRAL])
	_look(0.0, -0.1)
	await _sized("loop1_view")
	print("FLOW problems: %d" % flow_bad)
	quit()
