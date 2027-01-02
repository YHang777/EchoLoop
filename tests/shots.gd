extends "res://tests/run_tests.gd"
## Renders key screens to shots/*.png for visual review (needs a GPU, not headless).
## Run:  godot --path . --script res://tests/shots.gd -- --no-save


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_shots.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _snap(name: String) -> void:
	game.fx_turn_start = -10.0
	await _wait(40)
	# the load curtain (scripts/load_curtain.gd) fades in wall-clock time: wait it out
	var t0 := Time.get_ticks_msec()
	while game.curtain != null and game.curtain.is_up() and Time.get_ticks_msec() - t0 < 3000:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	root.get_texture().get_image().save_png("res://shots/%s.png" % name)
	print("shot ", name)


func _loop(plans: Array, until_tick := 1 << 30) -> void:
	game.start_turn()
	game.freeze_ticks = 0
	_play(plans, until_tick)
	if game.state_name() == "REWIND":
		game._show_briefing()


func _place(a: Actor, p: Vector2) -> void:
	a.position = p
	a.prev_position = p


func _look(yaw: float, pitch := -0.1) -> void:
	game.local_view().yaw = yaw
	game.local_view().pitch = pitch


func _shots() -> void:
	await _wait(5)
	game.variant_override = BASE_LAYOUT.duplicate()   # the staged routes assume layout 0 (safe at 19, 4)
	game.menu_sel = 2
	await _snap("1_title")
	game.lobby_msg = ""
	game.state = game.State.LOBBY
	game.net.is_host = true
	game.net.active = true       # fake a 3-of-4 crew lobby (no real connection)
	game.net.seat_peer = [1, 2, 3, 0, 0, 0]
	game.net.seat_name = ["Ace", "Bo", "Cy", "", "", ""]
	game.net.seat_ready = [true, true, false, false, false, false]
	game.net.seat_ping = [0, 34, 81, 0]
	await _snap("1b_lobby_host")
	game.net.active = false
	game.net.is_host = false
	game.net.seat_peer = [0, 0, 0, 0, 0, 0]

	var l1_hold_p := [V(2, 13)]
	var l1_hold_q := [V(2, 9), V(28, 9), V(28, 13), V(25, 13)]
	game.set_players(2)
	game.load_level(0)
	await _snap("2_briefing")
	_loop([l1_hold_p, l1_hold_q])

	# loop 2: A walks to the safe and starts cracking it
	game.start_turn()
	game.freeze_ticks = 0
	var sts := [{"step": 0}, {"step": 0}]
	# A is put at the safe, with nobody on patrol: a walked route went stale whenever a guard changed
	game.level.guards.clear()
	var at_safe: Dictionary = game.level.items.filter(func(it): return it["locked"])[0]
	_place(game.lives[0], at_safe["pos"] + Vector2(0, 30))
	_look(-PI / 2, -0.35)
	await _snap("3_safe")
	# stand right at the safe, or the overlay closes itself (out of reach) during the snap
	var safe: Dictionary = game.level.items.filter(func(it): return it["locked"])[0]
	_place(game.lives[0], safe["pos"] + Vector2(0, 30))
	print("shots: at the safe %s, state %s, last %s" % [game.level.locked_safe_near(game.lives[0]) != null, game.state_name(), game.last_event])
	game.lockpick = Lockpick.new()
	game.lockpick.pin = 2
	game.lockpick._new_pin()
	game.lockpick.needle = game.lockpick.zone - 0.02
	await _snap("4_lockpick_blind")
	var b_pos: Vector2 = game.lives[1].position
	_place(game.lives[1], Level.center(Devices.stand_cell(game.level, game.level.terminals[0])))
	game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])      # (the game notices who is at the desk)
	game.lockpick.needle = game.lockpick.zone + 0.2
	await _snap("4b_lockpick_spotter")
	game.lockpick = null
	# look at the terminal with B at it
	var a_pos: Vector2 = game.lives[0].position
	_place(game.lives[0], Level.center(game.level.terminals[0]) + Vector2(-80, 30))
	_look(-0.35, -0.2)
	await _snap("4c_terminal")
	# B cuffed in front of A, out in the hall
	_place(game.lives[0], Level.center(Vector2i(12, 10)))
	_place(game.lives[1], Level.center(Vector2i(14, 10)))
	game.level.cuff(game.lives[1], "the guard")
	game.lives[1].facing = Vector2.LEFT
	_place(game.lives[0], Level.center(Vector2i(13, 10)) + Vector2(-4, 0))
	_look(0.0, 0.05)
	await _snap("4d_cuffed_friend")
	game.lives[1].cuffed = false
	_place(game.lives[1], b_pos)
	_place(game.lives[0], a_pos)
	game.level.police_ticks = -1

	# cracked: grab the gold bar instead of the money (heavy!) and run with police coming
	game.sim_tick([Actor.NEUTRAL | Actor.CRACK, Actor.NEUTRAL])
	var gold := [V(17, 5), V(16, 5), {"use": 1}]
	sts = [{"step": 0}, {"step": 0}]
	while game.is_playing() and sts[0]["step"] < gold.size() and game.level.police_ticks < 0:
		game.sim_tick(bot_inputs([gold, []], sts))
	_place(game.lives[0], Level.center(Vector2i(14, 10)))
	game.lives[0].facing = Vector2.RIGHT
	game.level.police_ticks = 60 * 14      # (on the way, not here yet)
	_look(0.0, -0.05)
	await _snap("5_police_heavy")
	game.level.police_ticks = 60 * 11
	game.third_person = true
	await _snap("5b_police_tp")
	game.third_person = false

	# wait for the police
	while game.is_playing():
		game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
	await _wait(40)
	await _snap("6_busted")

	# four players, loop 2 of level 3: 4 live + 4 ghosts, two of them voted "done"
	game.set_players(4)
	game.load_level(2)
	_loop([[V(2, 8), V(10, 8)], [V(2, 8), V(11, 8), V(11, 13)], [V(4, 3), V(4, 6)], [V(4, 6), V(3, 14)]])
	game.start_turn()
	game.freeze_ticks = 0
	for i in 120:
		game.sim_tick([Actor.encode(1, 0, 0, false, false, false), Actor.NEUTRAL, Actor.NEUTRAL, Actor.NEUTRAL])
	game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL | Actor.END, Actor.NEUTRAL | Actor.END, Actor.NEUTRAL])
	_look(PI, -0.15)
	await _snap("6b_four_players")
	game.state = game.State.BRIEFING
	await _snap("6c_four_briefing")

	# solo, level 3 safe + guard
	game.set_players(1)
	game.load_level(2)
	_loop([[V(2, 8), V(9, 8)]], int(9.6 * 60))
	_look(0.1)
	await _snap("7_l3")
	quit()
