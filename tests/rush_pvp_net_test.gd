extends SceneTree
## A match with guard players online, as players do it: two headless copies, real key presses:
## the crew lobby, ready up, each takes a card, the countdown, a loop, "play it again" by the
## joiner, a rewind each, both give up, then "Rob it again" by the joiner. Run tests/rush_pvp_net.ps1.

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
	if role == "join":
		await key(KEY_V)
	ok(await until(func(): return not game.rush_match.is_empty() and game.state_name() == "BRIEFING", 10), "the joiner asks for guard players: both see it")
	var first: Array = []
	for n in 2:
		var me: String = Gfx.SEATS[game.net.local_idx]
		var cops: Array = game.rush_cops()
		ok(cops.size() == 1 and cops != first, "round %d: %s guards" % [n + 1, str(cops)])
		first = cops
		await key(KEY_1)
		ok(await until(at("PLAYING"), 15), "the thief chose: the round runs")
		ok(game.lives.all(func(a): return a.cop == (a.player in cops) and (a.power == "") == a.cop), "a guard without a power, a thief with one")
		var mine: Actor = game.lives.filter(func(a): return a.player == me)[0]
		await until(func(): return game.tick > RushPvp.HEAD_START + 20, 20)
		if mine.cop:
			for down in [true, false]:      # (the throw key is polled: it goes through Input)
				var e := InputEventKey.new()
				e.physical_keycode = KEY_F
				e.pressed = down
				Input.parse_input_event(e)
				await create_timer(0.15).timeout
		else:
			await key(KEY_R)
		ok(await until(func(): return game.lives.all(func(a): return a.ice_cd > 0 if a.cop else a.back_cd > 0), 10), "the freeze shot and the rewind, on both screens")
		await key(KEY_G)
		await key(KEY_G)
		ok(await until(at("OUT_OF_TURNS"), 30), "both give up: the round is over")
		ok(int(game.rush_match["total"].get(cops[0], 0)) > 1000 and RushPvp.final(game.rush_match) == (n == 1), "the match: %s, %s" % [str(game.rush_match["total"]), RushPvpUi.headline(game.rush_ui)])
		if n == 0:
			if role == "join":
				await create_timer(1.0).timeout
				await key(KEY_ENTER)
			ok(await until(at("BRIEFING"), 20), "the next round")
	ok(not game.net.desynced, "in sync")
	print("FLOW_SEED %s" % str(game.rush_match["total"]))
	print("FLOW_DONE %s %d failures" % [role, bad])
	await create_timer(2.5).timeout
	quit(1 if bad else 0)
