extends SceneTree
## Exit game online (tests/net_quit.ps1): two headless copies over ENet on this PC. The quitter
## calls game.quit_game() (Exit game, the pause menu's Quit, the window's X):
##   -- host <port> join   the joiner quits: the host frees its seat at once (no 30 s hold), and
##                         the joiner's rejoin note (--note=path) is gone (no "Rejoin" next launch)
##   -- host <port> host   the host quits: the joiner sees "The host left" (never Reconnecting…)
##   -- join <port> join|host   the other side
## Prints QUIT_* lines for the script. Never touches the save.

var game
var role := "host"
var port := 24680
var quitter := "join"
var note := ""
var _t0 := 0


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a): return not String(a).begins_with("--"))
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--note="):
			note = String(a).get_slice("=", 1)
	role = args[0] if args.size() > 0 else "host"
	port = int(args[1]) if args.size() > 1 else 24680
	quitter = args[2] if args.size() > 2 else "join"
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	_main.call_deferred()


func _wait(secs: float, cond: Callable) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < secs * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _main() -> void:
	await process_frame
	var net = game.net
	net.my_name = "Pip" if role == "host" else "Bo"
	if role == "host":
		var e: String = net.host(port)
		if e != "":
			print("QUIT_FAIL host: ", e)
			quit(1)
			return
		game.state = game.State.LOBBY
		var ok: bool = await _wait(20.0, func() -> bool: return int(net.seat_peer[1]) > 1)
		print("QUIT_SEATED ", ok)
		if not ok:
			quit(1)
			return
		if quitter == "host":
			await create_timer(1.0).timeout
			print("QUIT_HOST_QUITS")
			game.quit_game()
			return
		var t0 := Time.get_ticks_msec()
		var freed: bool = await _wait(6.0, func() -> bool: return int(net.seat_peer[1]) == 0)
		var held: bool = int(net.seat_peer[1]) == -1
		print("QUIT_SEAT_FREED %s held=%s after_ms=%d" % [freed, held, Time.get_ticks_msec() - t0])
		quit(0 if freed and not held else 1)
		return
	# the joiner
	if note != "":
		RejoinNote.enabled = true
		RejoinNote.path = note
	var reason := [""]
	net.left.connect(func(r: String) -> void: reason[0] = r)
	var e2: String = net.join("127.0.0.1", port)
	if e2 != "":
		print("QUIT_FAIL join: ", e2)
		quit(1)
		return
	var ok2: bool = await _wait(20.0, func() -> bool: return net.active and net.local_idx == 1 and net.rejoin_key != 0)
	print("QUIT_JOINED ", ok2)
	if not ok2:
		quit(1)
		return
	if note != "":
		RejoinNote.write("enet", "127.0.0.1:%d" % port, net.rejoin_key, net.local_idx)
		print("QUIT_NOTE_WRITTEN ", FileAccess.file_exists(note))
	if quitter == "join":
		await create_timer(0.5).timeout
		print("QUIT_JOIN_QUITS")
		game.quit_game()
		return
	var got: bool = await _wait(8.0, func() -> bool: return reason[0] != "" or net.reconnecting)
	print("QUIT_LEFT %s reconnecting=%s reason=%s" % [got, net.reconnecting, reason[0]])
	quit(0 if got and not net.reconnecting and String(reason[0]).begins_with("The host left") else 1)
