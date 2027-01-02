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
##   in the args): the dealt job carries a heist twist (scripts/twists.gd: the guard pup, the
##   moving safe or the night cat: -TwistKind cat) in its seed, so every copy rebuilds the twisted level from the seed and
##   the solver's win on it must replay the same online.
##   Rush variant (tests/net4.ps1 -Rush, or "rush" in the args; combines with -Drop / -Late):
##   the Rush (scripts/rush.gd), every seat drafts its own power ("pick") and plays the greedy
##   bot of tests/rush_bot.gd (rewinds, the cell, friends freed), one round of at most 90 s.
##   Late: D watches the round to its end (a seat comes with the next round).
##   Reconnect variant (tests/net_reconnect.ps1, "rejoin" in the args, crew 3): seat C is idle
##   in loop 2; at tick --die-at of loop 2 its process kills itself (no goodbye: a crash or a
##   dead Wi-Fi) after writing its rejoin key to --key-file. The script starts it again with
##   --rejoin-key: it must get back into seat C mid-loop (the host held it), fast-forward
##   through the loop so far, take its lane back and end with the offline result like everyone.
##   Drop-in (the late variant): D watches loop 1 before its seat; every 60 ticks it watched
##   must hash exactly like the offline run's loop 1.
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
var pvp_mode := false
var rush_mode := false     # "rush": play the Rush
var twist := Twists.NONE   # "twist" / "twist_move": the dealt job carries this heist twist
var rejoin := false        # "rejoin": the reconnect variant (tests/net_reconnect.ps1)
var die_at := 0            # --die-at=N: kill this process at tick N of loop 2
var key_file := ""         # --key-file=path: where the dying copy leaves its rejoin key
var rejoin_key := 0        # --rejoin-key=N: a restarted copy joins with it
var ref_hash := {}         # the offline run's world hash every 60 ticks ("loop:tick")


func _initialize() -> void:
	gen_mode = "gen" in OS.get_cmdline_user_args()
	if "twist" in OS.get_cmdline_user_args():
		twist = Twists.DOG
	elif "twist_move" in OS.get_cmdline_user_args():
		twist = Twists.MOVE
	elif "twist_cat" in OS.get_cmdline_user_args():
		twist = Twists.CAT
	rush_mode = "rush" in OS.get_cmdline_user_args()
	pvp_mode = "pvp" in OS.get_cmdline_user_args()      # (the Rush with guard players, up to six)
	gen_mode = gen_mode or twist != Twists.NONE or rush_mode
	rejoin = "rejoin" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--die-at="):
			die_at = int(a.get_slice("=", 1))
		elif a.begins_with("--key-file="):
			key_file = a.get_slice("=", 1)
		elif a.begins_with("--rejoin-key="):
			rejoin_key = int(a.get_slice("=", 1))
	var args := Array(OS.get_cmdline_user_args()).filter(func(a): return not a.begins_with("--") and not a in ["gen", "twist", "twist_move", "twist_cat", "rejoin", "rush", "pvp", "heist"])   # flags are not positional
	role = args[0] if args.size() > 0 else "host"
	crew = int(args[1]) if args.size() > 1 else 2
	lag = float(args[2]) if args.size() > 2 else 0.0
	late = args.size() > 3 and args[3] == "late"
	if args.size() > 3 and not late:
		drop_mode = true
		quit_at = int(args[3]) if args[3].is_valid_int() else 0
	Engine.physics_ticks_per_second = 120 if rejoin else 480     # run the (tick-based) sim 8x faster (rejoin: 2x, so a restarted copy is back mid-loop)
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
	return [l1, [rob, [], [], d2].slice(0, crew)]     # (a crew of 3: no D)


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
	if rush_mode:
		await _rush_main(wait)
		return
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
	game.net.record_hashes = true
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
	game.net.record_hashes = true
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


## The Rush: the offline reference run with the greedy bot in every seat, then the same online.
func _rush_main(wait: int) -> void:
	var Bot = load("res://tests/rush_bot.gd")
	want_level = Rush.JOB
	gen_seed = 3 | (RushPvp.BIT if pvp_mode else 0) | ((3 << Rush.SEED_BITS) if "heist" in OS.get_cmdline_user_args() else 0)
	game.set_players(crew - 1 if late else crew)
	game.run_cmd("level", want_level | (gen_seed << 8))
	game.net.record_hashes = true
	while game.state_name() == "BRIEFING":
		if late and game.loop_no == 2:
			game.players = Gfx.SEATS.slice(0, crew)
		for p in game.players.filter(func(q): return not q in game.rush_cops()):
			game.rush_picks[p] = Rush.offer_for(game.level_seed, game.loop_no, p, game.recordings)[0]
		game.start_turn()
		var lanes: Array = []      # (what was pressed: nothing is recorded while you lie on the floor)
		for a in game.lives:
			lanes.append(PackedInt32Array())
		while game.is_playing():
			var ins: Array = []
			for i in lanes.size():
				var f: int = (Bot.cop(game.level, game.lives[i]) if game.lives[i].cop else Bot.bot(game, game.level, game.lives[i])) if game.tick >= wait else Actor.NEUTRAL
				if game.tick == 5400:
					f |= Actor.END      # (everyone gives up: a round has no time limit)
				ins.append(f)
				lanes[i].append(f)
			game.sim_tick(ins)
		_recs.append(lanes)
	await _online("%s loop=%d tick=%d hash=%d" % [game.state_name(), game.loop_no, game.tick, game.world_hash()])


## Opens the session (tests/eos_smoke.gd overrides this with an Epic room code). "" = ok.
func _connect() -> String:
	return game.net.host() if role == "host" else game.net.join("127.0.0.1", Net.PORT, rejoin_key)


func _online(want: String) -> void:
	print("OFFLINE ", want, "  smoke/wedge uses ", Progression.count_uses(game.recordings))
	ref_hash = game.net.hash_log.duplicate()
	game.net.hash_log.clear()

	# 2. the same inputs over the network
	game.input_override = _bot
	game.run_cmd("loadout", 0)
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	if crew == 2:
		game.net.force_delay = Net.DELAY
	game.net.extra_rtt_ms = lag
	# the latecomer waits until the host is playing loop 1 (not a fixed time: a busy PC is slower)
	var mark := OS.get_environment("NET4_MARK")
	if late and "arrive" in OS.get_cmdline_user_args():
		var w0 := Time.get_ticks_msec()
		while not FileAccess.file_exists(mark) and Time.get_ticks_msec() - w0 < 60000:
			await process_frame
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
	var saw_hold := false        # host (rejoin): seat C was held for its player
	var saw_catchup := false     # rejoiner: came back mid-loop and caught up before its lane resumed
	var saw_watch := false       # late D: watched loop 1 before its seat
	while Time.get_ticks_msec() - t0 < 180000:
		await process_frame
		var st: String = game.state_name()
		if game.net.held_count() > 0 and not saw_hold:
			saw_hold = true
			print("  [%s] HOLD seat(s) held: %s" % [role, game.net.hold_banner()])
		if game.net._await_resume and not saw_catchup:
			saw_catchup = true
			print("  [%s] REJOINED seat %s mid-loop at tick %d (backlog %d)" % [role, Gfx.SEATS[game.net.local_idx], game.tick, game.net.backlog()])
		if game.net.watching and not saw_watch:
			saw_watch = true
			print("  [%s] WATCHING loop %d from tick %d (backlog %d)" % [role, game.loop_no, game.tick, game.net.backlog()])
		if die_at > 0 and st == "PLAYING" and game.loop_no == 2 and game.tick >= die_at:
			var f := FileAccess.open(key_file, FileAccess.WRITE)
			f.store_string(str(game.net.rejoin_key))
			f.close()
			print("DIE seat %s at tick %d (key saved)" % [Gfx.SEATS[game.net.local_idx], game.tick])
			OS.kill(OS.get_process_id())       # a crash: no goodbye packet
			return
		var now := "%s L%d loop%d" % [st, game.level_index, game.loop_no]
		if late and role == "host" and mark != "" and st == "PLAYING" and game.loop_no == 1 and now != last:
			FileAccess.open(mark, FileAccess.WRITE).close()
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
		if rush_mode and st == "BRIEFING" and started < game.loop_no and game.level_index == want_level and not wait_late:
			started = game.loop_no
			var me: int = game.net.local_idx
			var card: String = Rush.offer_for(game.level_seed, game.loop_no, Gfx.SEATS[me], game.recordings)[0]
			if not Gfx.SEATS[me] in game.rush_cops():
				game.net.request("pick", me | (Rush.POWERS.keys().find(card) << 3))
		elif role == "host" and st == "BRIEFING" and started < game.loop_no and game.level_index == want_level and not wait_late:
			started = game.loop_no
			game.net.request("start")
		if rush_mode and saw_watch and not game.net.watching:
			break                # (the round D watched is over)
		if st in ["WON", "FAILED", "OUT_OF_TURNS"] and game.level_index == want_level and game.net.epoch > 0:
			break
	var got := "%s loop=%d tick=%d hash=%d" % [game.state_name(), game.loop_no, game.tick, game.world_hash()]
	print("ONLINE  ", got, "  crew=", game.level.crew_size, "  desync=", game.net.desynced)
	var ok: bool = got == want and not game.net.desynced and game.level.crew_size == (crew - 1 if late else crew) \
		and game.level.gear.code == gear_code
	if rush_mode and late and role == "join" and game.net.local_idx == 3:
		ok = not game.net.desynced
	var others: int = game.net.occupied().size() - 1
	print("  [%s] crew marks from seats %s (want %d)" % [role, str(marks_from.keys()), others])
	if rush_mode and late:      # (D only watches this round: it has no body to say hello from)
		others = others - 1 if game.net.local_idx < crew - 1 else 0
	ok = ok and (marks_from.size() >= others or rejoin_key != 0)     # (a rejoiner came back after this loop's hellos)
	# every 60th tick this copy simulated online hashes like the offline run (rejoin: loop 1 only,
	# loop 2 carries the GONE flag while C was away)
	var same := 0
	var diff: Array = []
	for k in game.net.hash_log:
		if rejoin and String(k).begins_with("2:"):
			continue
		if ref_hash.has(k):
			if int(ref_hash[k]) == int(game.net.hash_log[k]):
				same += 1
			else:
				diff.append(k)
	var tail_ok := true
	if rejoin:
		# once C is back (its lane resumed, the GONE flag off) loop 2 is the offline run again:
		# the checkpoints of its last 10 s must all match, on every copy (the rejoiner too)
		var tail := 0
		for k in game.net.hash_log:
			if String(k).begins_with("2:") and int(String(k).get_slice(":", 1)) >= 2400 and ref_hash.has(k):
				tail += 1
				tail_ok = tail_ok and int(ref_hash[k]) == int(game.net.hash_log[k])
		tail_ok = tail_ok and tail >= 5
		print("  [%s] HASHES loop 2 after the rejoin: %d checkpoints, all match %s" % [role, tail, tail_ok])
		ok = ok and tail_ok
	print("  [%s] HASHES %d match the offline run, %d differ %s" % [role, same, diff.size(), str(diff.slice(0, 4))])
	if not drop_mode:      # (after a drop the rest can't match the offline run: the host picks the tick)
		ok = ok and diff.is_empty() and (same > 10 or (rejoin and rejoin_key != 0))     # (a rejoiner only saw loop 2)
	if late and role == "join" and game.net.local_idx == 3:
		var watched := 0
		for k in game.net.hash_log:
			if String(k).begins_with("1:") and ref_hash.has(k):
				watched += 1
		print("  [%s] WATCHED loop 1: %d checkpoints (saw watch %s)" % [role, watched, saw_watch])
		ok = ok and saw_watch and watched >= 3
	if rejoin:
		if role == "host":
			ok = ok and saw_hold and game.net.held_count() == 0 and game.net.seat_peer[2] > 1
			print("  [host] seat C held %s, back with peer %d" % [saw_hold, game.net.seat_peer[2]])
		elif rejoin_key != 0:
			ok = ok and saw_catchup and game.net.local_idx == 2
			print("  [join] back in seat %s, caught up %s" % [Gfx.SEATS[game.net.local_idx], saw_catchup])
	if drop_mode and rush_mode:
		ok = not game.net.desynced and game.state_name() in ["WON", "OUT_OF_TURNS"] and game.tick > quit_at
		print("  [%s] after the drop: %s at tick %d" % [role, game.state_name(), game.tick])
	elif drop_mode:
		ok = not game.net.desynced and game.state_name() in ["WON", "FAILED", "OUT_OF_TURNS"] \
			and game.ghosts.size() >= crew + maxi(game.loop_no - 2, 0) * (crew - 1) \
			and game.ghosts.size() <= crew + maxi(game.loop_no - 2, 0) * (crew if rush_mode else crew - 1)   # D's loop-1 echo stays; none after (the Rush goes on at once: idle ones while the seat is held)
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
