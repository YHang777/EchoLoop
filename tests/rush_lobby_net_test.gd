extends SceneTree
## The Rush online the way players do it (two headless copies, real key presses): choose it in
## the crew lobby, ready up, each takes a card, the countdown, a loop, "play it again" by the
## joiner, to the last loop, then "Rob it again" by the joiner. Run tests/rush_lobby_net.ps1.

var game
var role := "host"
var port := 24680
var bad := 0


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a): return not a.begins_with("--"))
	role = args[0]
	port = int(args[1])
	Engine.physics_ticks_per_second = 480
	Engine.max_physics_steps_per_frame = 16
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	_go.call_deferred()


func ok(c: bool, what: String) -> void:
	print("FLOW %s %s %s" % [role, "ok  " if c else "FAIL", what])
	if not c:
		bad += 1


func key(k: int) -> void:
	await create_timer(0.7).timeout       # (the menus ignore a key right after they open)
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = down
		root.push_input(e)
		await process_frame


func until(c: Callable, secs: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not c.call() and Time.get_ticks_msec() - t0 < secs * 1000.0:
		await process_frame
	return c.call()


func at(st: String, loop := 0) -> Callable:
	return func(): return game.state_name() == st and (loop == 0 or game.loop_no == loop)


func _go() -> void:
	await process_frame
	game.net.force_delay = 8
	var err: String = game.net.host(port) if role == "host" else game.net.join("127.0.0.1", port)
	ok(err == "", "session " + err)
	if role == "host":
		game.state = game.State.LOBBY
	var up: bool = await until(func(): return game.net.active and game.net.seat_count() == 2, 20)
	ok(up, "both are in the lobby")
	game.test_mode = false
	if role == "host":
		await key(KEY_A)
		ok(game.choice_job(game.hud.title_sel) == Rush.JOB, "A steps to the Rush")
		await until(func(): return game.net.all_ready(), 20)
		await key(KEY_ENTER)
	else:
		if not game.net.seat_ready[1]:
			await key(KEY_ENTER)
	ok(await until(func(): return game.state_name() == "BRIEFING" and game.level.rush, 20), "the draft opens")
	ok(int(game.level.def["target"]) == Rush.DEF["goals"][1], "a crew of two: %s" % game.level.def["goal"])
	# one picks, the loop waits for the other
	if role == "host":
		await key(KEY_1)
		await until(func(): return game.rush_picks.has("A"), 3)
		ok(game.state_name() == "BRIEFING" and game.go_count_at < 0.0, "one card: still waiting")
	else:
		await until(func(): return game.rush_picks.has("A"), 15)
		await create_timer(1.5).timeout
		await key(KEY_2)
	ok(await until(func(): return game.go_count_at > 0.0, 10), "both cards: the countdown")
	ok(await until(at("PLAYING"), 10), "loop 1 runs")
	ok(game.lives.size() == 2 and game.lives[0].power == Rush.offer_for(game.level_seed, 1, "A", [])[0] \
		and game.lives[1].power == Rush.offer_for(game.level_seed, 1, "B", [])[1], "each has the card they took")
	ok(await until(at("BRIEFING", 2), 40), "the next draft")
	if role == "join":
		await key(KEY_BACKSPACE)
	ok(await until(at("BRIEFING", 1), 10) and game.recordings.is_empty() and game.rush_ui.redo_left == 0, "the joiner takes loop 1 back for everyone")
	for n in range(1, 6):
		if not await until(at("BRIEFING", n), 40):
			ok(false, "draft %d never came: %s loop %d" % [n, game.state_name(), game.loop_no])
			break
		await key(KEY_3)
		if not await until(at("PLAYING", n), 20):
			ok(false, "loop %d never started: %s" % [n, game.state_name()])
			break
	ok(await until(at("OUT_OF_TURNS"), 40), "out of loops after five")
	ok(not game.net.desynced, "in sync")
	var old: int = game.level_seed
	if role == "join":
		await create_timer(1.0).timeout
		await key(KEY_ENTER)
	ok(await until(func(): return game.state_name() == "BRIEFING" and game.loop_no == 1 and game.level_seed != old, 20), "Rob it again, for everyone")
	ok(game.recordings.is_empty() and game.rush_ui.redo_left == 1 and game.players.size() == 2, "a fresh run with the same crew")
	print("FLOW_SEED %d" % game.level_seed)
	print("FLOW_DONE %s %d failures" % [role, bad])
	await create_timer(2.5).timeout
	quit(1 if bad else 0)
