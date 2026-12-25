extends "res://tests/run_tests.gd"
## Online lockstep test, 2-4 copies of the game in separate processes.
##   2 players (default):
##     godot --headless --path . --script res://tests/net_test.gd -- host
##     godot --headless --path . --script res://tests/net_test.gd -- join
##   4 players (or run tests/net4.ps1):
##     godot --headless --path . --script res://tests/net_test.gd -- host 4 [extra_ping_ms]
##     godot --headless --path . --script res://tests/net_test.gd -- join 4     (x3)
##   Disconnect variant (tests/net4.ps1 -Drop): the last joiner gets "-- join 4 0 600" and
##   leaves at tick 600 of loop 1; the others get "drop" as 4th arg. The rest can't match
##   the offline run any more (the host picks the drop tick), so they must instead finish
##   the heist with no desync and identical hashes (net4.ps1 compares them).
##   Late-join variant (tests/net4.ps1 -Late): everyone gets "late" as 4th arg; A-C play
##   loop 1, D connects mid-loop, is seated at the briefing and plays loop 2 with them.
##   Dealt-job variant (tests/net4.ps1 -Gen, or "gen" anywhere in the args): instead of heist
##   3, a generated Pro job (scripts/levelgen.gd) that the solver bot wins in two loops; the
##   inputs are the solver's. Every copy rebuilds the same heist from (difficulty, seed, crew).
##   Heist-twist variant (tests/net4.ps1 -Twist [-TwistKind move], or "twist" / "twist_move"
##   in the args): the dealt job carries a heist twist (scripts/twists.gd: the guard pup, or
##   the moving safe) in its seed, so every copy rebuilds the twisted level from the seed and
##   the solver's win on it must replay the same online.
## Every copy first plays the heist offline to record each player's exact inputs,
## then replays its own seat's inputs over the network. Lockstep must give the same
## result and the same world checksum as offline, on every PC.
## The 2-player run uses the fixed minimum input delay; the 4-player run uses the
## delay the host measures from ping (the offline run waits MAX_DELAY ticks first,
## so any delay from 4 to 10 replays the same inputs).

var role := "host"
var crew := 2
var lag := 0.0             # host: extra pretend ping (ms), to exercise the adaptive input delay
var drop_mode := false     # 4th arg: "drop" = someone will disconnect mid-loop; a number = I am that someone
var quit_at := 0           # ... and disconnect at this tick of loop 1
var late := false          # 4th arg "late": D joins between loop 1 and loop 2 (snapshot + seats command)
var _recs: Array = []      # per loop: [frames per lane]
var gear_code := 0         # progression: the crew loadout every copy plays with (sent with "loadout")
var gen_mode := false      # "gen": play a dealt job instead of heist 3
var want_level := 2        # the job id every copy plays
var gen_seed := 0
var twist := Twists.NONE   # "twist" / "twist_move": the dealt job carries this heist twist


func _initialize() -> void:
	gen_mode = "gen" in OS.get_cmdline_user_args()
	if "twist" in OS.get_cmdline_user_args():
		twist = Twists.DOG
	elif "twist_move" in OS.get_cmdline_user_args():
		twist = Twists.MOVE
	gen_mode = gen_mode or twist != Twists.NONE
	var args := Array(OS.get_cmdline_user_args()).filter(func(a): return not a.begins_with("--") and not a in ["gen", "twist", "twist_move"])   # flags are not positional
	role = args[0] if args.size() > 0 else "host"
	crew = int(args[1]) if args.size() > 1 else 2
	lag = float(args[2]) if args.size() > 2 else 0.0
	late = args.size() > 3 and args[3] == "late"
	if args.size() > 3 and not late:
		drop_mode = true
		quit_at = int(args[3]) if args[3].is_valid_int() else 0
	Engine.physics_ticks_per_second = 480     # run the (tick-based) sim 8x faster
	Engine.max_physics_steps_per_frame = 16
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	_net_main.call_deferred()


func _bot(_v) -> int:
	var t: int = game.net._next_local
	var li: int = game.loop_no - 1
	if li >= _recs.size():
		return Actor.NEUTRAL
	var lane: int = game.players.find(Gfx.SEATS[game.net.local_idx])
	var frames: PackedInt32Array = _recs[li][lane]
	return frames[t] if t < frames.size() else Actor.NEUTRAL


func _loops() -> Array:
	# Level 3: tape loop, breaker (seeded fuses), plate, the smart guard (the robber's sprint
	# makes him investigate), safe, police, ping kinds
	var l3_a1: Array = L3_HACK + [{"smoke": 1}]
	var l3_b1 := [V(2, 8), {"ping": "wait"}, V(11, 8), V(11, 13), {"ping": "danger"}, V(26, 13)]
	# the robber: the tuned reference route (sneaks past the smart guard on his timetable, so
	# the scripted run ends WON; an older hand-timed route got caught and ended FAILED)
	var l3_rob: Array = L3_ROB
	if crew == 2:
		return [[l3_a1, l3_b1], [[], l3_rob]]
	# 4 seats (3 in loop 1 when D joins late): the crew-scaled reference plan (every plate
	# held, one more than the live crew), then A robs past everyone's ghosts while D pings.
	var R: Dictionary = ref_plans(2, crew - 1 if late else crew)
	var l1: Array = R["loops"][0].duplicate(true)
	l1[0] = l3_a1
	var rob: Array = R["loops"][1][0]
	var d2 := [V(4, 9), {"ping": "danger"}, V(4, 2), {"ping": "wait"}]
	return [l1, [rob, [], [], d2]]


## Dealt-job mode: the first Pro job (from a fixed seed) the solver wins in exactly two loops
## for the loop-1 crew; its per-loop inputs, each lane delayed by `wait` idle ticks (online
## the first ticks of a loop have no input yet). Returns [loop][lane] -> frames.
func _gen_loops(wait: int) -> Array:
	var n := crew - 1 if late else crew
	for k in 40:
		var sd := LevelGen.deal(1, n, 4242 + k * 7919, false)
		if twist != Twists.NONE:
			sd = Twists.with_twist(sd, twist)
		var d := LevelGen.generate(1, sd, n)
		if twist != Twists.NONE and int(d.get("twist", {}).get("id", 0)) != twist:
			continue       # (no room for it in this layout: the power cut instead)
		var rep := LevelSolver.solve(d, n)
		if not rep.get("ok", false) or int(rep["loops"]) != 2:
			continue
		gen_seed = sd
		want_level = LevelGen.JOB0 + 1
		print("  dealt job: %s (seed %d, crew %d, twist %s)" % [d["name"], sd, n, d.get("twist", {}).get("kind", "none")])
		var out: Array = []
		for lanes in rep["frames"]:
			var ls: Array = []
			for fr in lanes:
				var pad := PackedInt32Array()
				pad.resize(wait)
				pad.fill(Actor.NEUTRAL)
				ls.append(pad + fr)
			out.append(ls)
		# every seated player plays every loop: lanes the plan doesn't need stand by at spawn
		# (late: D joins for loop 2 and stands by)
		for li in out.size():
			var want: int = crew if late and li == 1 else n
			while out[li].size() < want:
				var idle := PackedInt32Array()
				idle.resize(wait + 60)
				idle.fill(Actor.NEUTRAL)
				out[li].append(idle)
		return out
	return []


func _net_main() -> void:
	# 1. offline reference run
	var wait := Net.DELAY if crew == 2 else Net.MAX_DELAY
	if gen_mode:
		await _gen_main(wait)
		return
	var loops := _loops()
	# online, the first `delay` ticks of every loop have no input yet: do the same offline
	for plans in loops:
		for i in plans.size():
			plans[i] = [{"until": float(wait) / 60.0}] + plans[i]
	# progression: tools, a smoke charge (A throws it; its ghost throws it again) and the Paradox Damper
	gear_code = Gear.encode([{"tools": Gear.T_SCANNER | Gear.T_WRENCH, "smoke": 1}, {"tools": Gear.T_HARNESS, "wedge": 1},
		{"smoke": 1}, {}], 3, false, 0)
	game.run_cmd("loadout", gear_code)
	game.set_players(crew - 1 if late else crew)
	game.load_level(2)
	for plans in loops:
		game.players = Gfx.SEATS.slice(0, plans.size())    # late: D joins for loop 2 (crew_size stays 3)
		game.start_turn()
		_play(plans)
		var n: int = game.lives.size()
		var recs: Array = []
		if game.state_name() == "BRIEFING":
			for r in game.recordings.slice(game.recordings.size() - n):
				recs.append(r["frames"])
		else:
			for c in game.cur:
				recs.append(c["frames"])
		_recs.append(recs)
	await _online("%s loop=%d tick=%d hash=%d" % [game.state_name(), game.loop_no, game.tick, game.world_hash()])


## Dealt job: the offline reference run from the solver's inputs, then the same online.
func _gen_main(wait: int) -> void:
	var loops := _gen_loops(wait)
	if loops.is_empty():
		print("NETFAIL no two-loop dealt job found")
		quit(1)
		return
	game.set_players(crew - 1 if late else crew)
	game.run_cmd("level", want_level | (gen_seed << 8))
	for lanes in loops:
		game.players = Gfx.SEATS.slice(0, lanes.size())
		game.start_turn()
		var k := 0
		while game.is_playing() and k < 60 * 300:
			var ins: Array = []
			for fr in lanes:
				ins.append(fr[k] if k < fr.size() else Actor.NEUTRAL)
			game.sim_tick(ins)
			k += 1
		var n: int = game.lives.size()
		var recs: Array = []
		if game.state_name() == "BRIEFING":
			for r in game.recordings.slice(game.recordings.size() - n):
				recs.append(r["frames"])
		else:
			for c in game.cur:
				recs.append(c["frames"])
		_recs.append(recs)
	await _online("%s loop=%d tick=%d hash=%d" % [game.state_name(), game.loop_no, game.tick, game.world_hash()])


## Opens the session (tests/eos_smoke.gd overrides this with an Epic room code). "" = ok.
func _connect() -> String:
	return game.net.host() if role == "host" else game.net.join("127.0.0.1")


func _online(want: String) -> void:
	print("OFFLINE ", want, "  smoke/wedge uses ", Progression.count_uses(game.recordings))

	# 2. the same inputs over the network
	game.input_override = _bot
	game.run_cmd("loadout", 0)
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	if crew == 2:
		game.net.force_delay = Net.DELAY
	game.net.extra_rtt_ms = lag
	var err: String = await _connect()
	if err != "":
		print("NETFAIL ", err)
		quit(1)
		return
	var t0 := Time.get_ticks_msec()
	if role == "host":
		game.state = game.State.LOBBY
		while game.net.seat_count() < (crew - 1 if late else crew) and Time.get_ticks_msec() - t0 < 30000:
			await process_frame
		# measure ping for a moment so the adaptive delay has data
		var tp := Time.get_ticks_msec()
		while Time.get_ticks_msec() - tp < 1200:
			await process_frame
	else:
		while not game.net.active and Time.get_ticks_msec() - t0 < 30000:
			await process_frame
	if (role == "host" and game.net.seat_count() < (crew - 1 if late else crew)) or not game.net.active:
		print("NETFAIL no connection (%d seats)" % game.net.seat_count())
		quit(1)
		return
	print("  [%s] seat %s, crew %s" % [role, Gfx.SEATS[game.net.local_idx], str(game.net.occupied())])
	if role == "host":
		game.net.request("loadout", gear_code)
		game.net.request("level", want_level | (gen_seed << 8) if gen_mode else 2)
	var started := 0
	var last := ""
	# crew marks (presentation, scripts/net.gd send_mark): every copy says hello each loop
	# and must hear from every other seat (aimed pings ride the same RPCs)
	var marks_from := {}
	game.net.crew_mark.connect(func(seat: int, _m: Array) -> void: marks_from[seat] = true)
	var hello_epoch := -1
	while Time.get_ticks_msec() - t0 < 180000:
		await process_frame
		var st: String = game.state_name()
		var now := "%s L%d loop%d" % [st, game.level_index, game.loop_no]
		if now != last:
			print("  [%s] %s tick=%d epoch=%d delay=%d t=%d" % [role, now, game.tick, game.net.epoch, game.net.delay,
				Time.get_ticks_msec() - t0])
			last = now
		if quit_at > 0 and st == "PLAYING" and game.loop_no == 1 and game.tick >= quit_at:
			print("QUIT seat %s at tick %d" % [Gfx.SEATS[game.net.local_idx], game.tick])
			game.net.leave()
			quit(0)
			return
		if st == "PLAYING" and game.net.epoch != hello_epoch:
			hello_epoch = game.net.epoch
			game.net.send_mark([99, game.net.local_idx, game.net.epoch])
		var wait_late: bool = late and game.loop_no == 2 and game.players.size() < crew
		if role == "host" and st == "BRIEFING" and started < game.loop_no and game.level_index == want_level and not wait_late:
			started = game.loop_no
			game.net.request("start")
		if st in ["WON", "FAILED", "OUT_OF_TURNS"] and game.level_index == want_level and game.net.epoch > 0:
			break
	var got := "%s loop=%d tick=%d hash=%d" % [game.state_name(), game.loop_no, game.tick, game.world_hash()]
	print("ONLINE  ", got, "  crew=", game.level.crew_size, "  desync=", game.net.desynced)
	var ok: bool = got == want and not game.net.desynced and game.level.crew_size == (crew - 1 if late else crew) \
		and game.level.gear.code == gear_code
	var others: int = game.net.occupied().size() - 1
	print("  [%s] crew marks from seats %s (want %d)" % [role, str(marks_from.keys()), others])
	ok = ok and marks_from.size() >= others
	if drop_mode:
		ok = not game.net.desynced and game.state_name() in ["WON", "FAILED", "OUT_OF_TURNS"] \
			and game.ghosts.size() == crew + maxi(game.loop_no - 2, 0) * (crew - 1)   # D's loop-1 echo stays; none after
		print("  [%s] after the drop: crew %s, ghosts %d, players %s" % [role, str(game.net.occupied()), game.ghosts.size(),
			str(game.players)])
	print("NET %s %s %s" % [role.to_upper(), Gfx.SEATS[game.net.local_idx], "PASS" if ok else "FAIL"])
	# give the others a moment to finish (and the host to compare hashes) before we disconnect
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 2500:
		await process_frame
	if game.net.desynced:
		print("NET %s DESYNC %s" % [role.to_upper(), game.net.desync_info])
		ok = false
	quit(0 if ok else 1)
