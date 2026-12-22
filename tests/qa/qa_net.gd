extends SceneTree
## QA: ENet edge cases on localhost, two headless processes (see tests/qa/qa_net.ps1).
##   -- host <scenario> [--no-save]     /    -- join <scenario> [--no-save]
## Scenarios:
##   hostkill   host is killed (no goodbye) 3 s into loop 1: how long until the client notices, what it sees
##   clientkill client is killed 3 s into loop 1: how long the host's lockstep stays frozen
##   hostquit   host quits normally (get_tree().quit()) 3 s into loop 1
##   dealjoin   the client connects while the host waits on a deal proof in the lobby
## Lines: "QANET <role> <key>=<value>".

var game
var role := "host"
var scen := "hostkill"
var port := 24680 + 7


func _initialize() -> void:
	var a := Array(OS.get_cmdline_user_args()).filter(func(x): return not x.begins_with("--"))
	role = a[0] if a.size() > 0 else "host"
	scen = a[1] if a.size() > 1 else "hostkill"
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_run.call_deferred()


func say(k: String, v) -> void:
	print("QANET %s %s=%s" % [role, k, v])


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func wait_until(cond: Callable, s: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < s * 1000:
		await physics_frame
	return cond.call()


func _run() -> void:
	await frames(3)
	if role == "host":
		await _host()
	else:
		await _join()
	quit()


func _host() -> void:
	var err: String = game.net.host(port)
	if err != "":
		say("host_error", err)
		return
	game.players = ["A"]
	game.state = game.State.LOBBY
	if scen == "dealjoin":
		game.predeal.ready = {}
		game.modes.use_standard()
		game.with_level_arg(LevelGen.JOB0 + 2, func(arg: int) -> void: game.net.request("level", arg))
		say("dealing_before_join", game.dealing != "")
		print("QANET-READY")
		var got := await wait_until(func(): return game.net.occupied().size() >= 2, 30.0)
		say("client_seated_during_deal", got and game.dealing != "")
		await wait_until(func(): return game.dealing == "", 90.0)
		await frames(30)
		say("state_after_deal", game.state_name())
		say("crew_now", game.net.occupied().size())
		say("level_crew", game.level.crew_size)
		say("level_def_crew", game.level.def.get("crew", "?"))
		await frames(120)
		return
	print("QANET-READY")
	if not await wait_until(func(): return game.net.occupied().size() >= 2, 30.0):
		say("no_client", true)
		return
	game.net.request("level", game.level_arg(0))
	await frames(30)
	game.net.request("start")
	await wait_until(func(): return game.state == game.State.PLAYING, 10.0)
	await frames(180)
	if scen == "hostkill":
		say("killing_at_tick", game.tick)
		OS.kill(OS.get_process_id())
	elif scen == "hostquit":
		say("quitting_at_tick", game.tick)
		quit()
		return
	elif scen == "clientkill":
		var t0 := Time.get_ticks_msec()
		var tick0: int = game.tick
		await wait_until(func(): return game.net.occupied().size() < 2, 60.0)
		say("client_gone_after_ms", Time.get_ticks_msec() - t0)
		say("ticks_advanced_while_waiting", game.tick - tick0)
		await frames(60)
		say("ticks_after_drop", game.tick - tick0)
		say("feed", game.feed.map(func(f): return f.get("text", "") if f is Dictionary else str(f)))


func _join() -> void:
	OS.delay_msec(1500)
	if scen == "dealjoin":
		OS.delay_msec(500)
	game.join_ip = "127.0.0.1:%d" % port
	game.state = game.State.LOBBY
	game._join()
	if not await wait_until(func(): return game.net.active, 20.0):
		say("join_failed", game.lobby_msg)
		return
	say("joined_state", game.state_name())
	if scen == "dealjoin":
		await wait_until(func(): return game.state == game.State.BRIEFING, 90.0)
		await frames(30)
		say("state_after_deal", game.state_name())
		say("level_crew", game.level.crew_size if game.level else -1)
		return
	await wait_until(func(): return game.state == game.State.PLAYING, 20.0)
	await frames(60)
	if scen == "clientkill":
		await frames(120)
		say("killing_at_tick", game.tick)
		OS.kill(OS.get_process_id())
		return
	var t_last := Time.get_ticks_msec()
	var last_tick: int = game.tick
	var t0 := Time.get_ticks_msec()
	while game.state == game.State.PLAYING and Time.get_ticks_msec() - t0 < 60000:
		await physics_frame
		if game.tick != last_tick:
			last_tick = game.tick
			t_last = Time.get_ticks_msec()
	say("frozen_ms_before_notice", Time.get_ticks_msec() - t_last)
	say("final_state", game.state_name())
	say("title_msg", game.title_msg)
	say("pause_open", game.pause_open)
