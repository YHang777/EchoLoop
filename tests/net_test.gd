extends "res://tests/run_tests.gd"
## Online lockstep test. Run two copies at once:
##   godot --headless --path . --script res://tests/net_test.gd -- host
##   godot --headless --path . --script res://tests/net_test.gd -- join
## Both first play the heist offline to record each player's exact inputs, then
## replay them over the network. Lockstep must give the same result and the same
## world checksum as offline, on both PCs.

var role := "host"
var _recs: Array = []      # per loop: [frames A, frames B]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0] if args.size() > 0 else "host"
	Engine.physics_ticks_per_second = 480     # run the (tick-based) sim 8x faster
	Engine.max_physics_steps_per_frame = 16
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _bot(_v) -> int:
	var t: int = game.net._next_local
	var li: int = game.loop_no - 1
	if li >= _recs.size():
		return Actor.NEUTRAL
	var frames: PackedInt32Array = _recs[li][game.net.local_idx]
	return frames[t] if t < frames.size() else Actor.NEUTRAL


func _run() -> void:
	# 1. offline reference run (Level 3: lever, plates, guard, safe, police)
	var l3_a1 := [V(2, 8), V(10, 8), V(10, 5), V(11, 3), {"use": 1}, V(11, 5), V(11, 13), V(14, 13)]
	var l3_b1 := [V(2, 8), V(11, 8), V(11, 13), V(26, 13)]
	var l3_rob := [V(2, 8), V(12, 8), V(12, 7), {"until": 10.2}, V(24, 7), V(24, 3), {"crack": 1}, {"use": 1}, V(24, 7),
		V(19, 7), {"until": 20.2}, V(7, 7), V(7, 8), V(3, 8), V(3, 12)]
	var loops := [[l3_a1, l3_b1], [[], l3_rob]]
	# online, the first Net.DELAY ticks of every loop have no input yet: do the same offline
	for plans in loops:
		for i in plans.size():
			plans[i] = [{"until": float(Net.DELAY) / 60.0}] + plans[i]
	game.set_players(2)
	game.load_level(2)
	for plans in loops:
		game.start_turn()
		_play(plans)
		var n: int = game.lives.size()
		if game.state_name() == "BRIEFING":
			var recs: Array = game.recordings.slice(game.recordings.size() - n)
			_recs.append([recs[0]["frames"], recs[1]["frames"]])
		else:
			_recs.append([game.cur[0]["frames"], game.cur[1]["frames"]])
	var want := "%s loop=%d tick=%d hash=%d" % [game.state_name(), game.loop_no, game.tick, game.world_hash()]
	print("OFFLINE ", want)

	# 2. the same inputs over the network
	game.input_override = _bot
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	var err: String = game.net.host() if role == "host" else game.net.join("127.0.0.1")
	if err != "":
		print("NETFAIL ", err)
		quit(1)
		return
	var t0 := Time.get_ticks_msec()
	while not game.net.active and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	if not game.net.active:
		print("NETFAIL no connection")
		quit(1)
		return
	if role == "host":
		game.net.request("level", 2)
	var started := 0
	var last := ""
	while Time.get_ticks_msec() - t0 < 120000:
		await process_frame
		var st: String = game.state_name()
		var now := "%s L%d loop%d" % [st, game.level_index, game.loop_no]
		if now != last:
			print("  [%s] %s tick=%d epoch=%d t=%d" % [role, now, game.tick, game.net.epoch, Time.get_ticks_msec() - t0])
			last = now
		if role == "host" and st == "BRIEFING" and started < game.loop_no and game.level_index == 2:
			started = game.loop_no
			game.net.request("start")
		if st in ["WON", "FAILED", "OUT_OF_TURNS"] and game.level_index == 2 and game.net.epoch > 0:
			break
	var got := "%s loop=%d tick=%d hash=%d" % [game.state_name(), game.loop_no, game.tick, game.world_hash()]
	print("ONLINE  ", got, "  desync=", game.net.desynced)
	var ok: bool = got == want and not game.net.desynced
	print("NET %s %s" % [role.to_upper(), "PASS" if ok else "FAIL"])
	# give the partner a moment to finish before we disconnect
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 1500:
		await process_frame
	quit(0 if ok else 1)
