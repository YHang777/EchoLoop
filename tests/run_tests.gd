extends SceneTree
## Headless test: bots play each heist through the real game code, loop by loop,
## with every live player moving at the same time.
## Run:  godot --headless --path . --script res://tests/run_tests.gd

var game
var failures := 0


func V(x: int, y: int) -> Vector2i:
	return Vector2i(x, y)


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	_run_all.call_deferred()


func _run_all() -> void:
	# ---- Level 1: two plates hold two doors (crews of 3-4: one more plate each), a camera in the airlock.
	var R1 := ref_plans(0, 2)
	var l1_rob: Array = R1["loops"][1][0]
	_expect("L1 duo: hold both plates, then rob with your ghosts", 0, 2, R1["loops"], "WON")
	_expect("L1 duo can't do it in one loop (needs 3 people)", 0, 2, [R1["one"]], "BRIEFING")
	_expect("L1 solo: three loops, two ghosts", 0, 1, ref_plans(0, 1)["loops"], "WON")
	var no_crack := l1_rob.filter(func(st): return not (st is Dictionary and st.has("crack")))
	_expect("L1 the safe must be cracked first (E alone does nothing)", 0, 2, [R1["loops"][0], [no_crack, []]], "BRIEFING")
	var dawdle := l1_rob.slice(0, l1_rob.find({"use": 1}) + 1)
	_expect("L1 taking the loot and dawdling: police bust you", 0, 2, [R1["loops"][0], [dawdle, []]], "BUSTED")
	_check_weight()

	# ---- Level 2: button (timed gate), plate (vault laser), key, loot, a guard by the strongroom.
	_expect("L2 duo: button + plate, then rob past the guard", 1, 2, ref_plans(1, 2)["loops"], "WON")

	# ---- Level 3: lever (camera), plate (laser), plate (vault door), guard timing.
	var l3_a1 := [V(2, 8), V(10, 8), V(10, 5), V(11, 3), {"use": 1}, V(11, 5), V(11, 13), V(14, 13)]
	var l3_b1 := [V(2, 8), V(11, 8), V(11, 13), V(26, 13)]
	var l3_rob := [V(2, 8), V(12, 8), V(12, 7), {"until": 10.2}, V(24, 7), V(24, 3), {"crack": 1}, {"use": 1}, V(24, 7),
		V(19, 7), {"until": 20.2}, V(7, 7), V(7, 8), V(3, 8), V(3, 12)]
	_expect("L3 duo: lever + two plates, then sneak past the guard", 2, 2, [[l3_a1, l3_b1], [[], l3_rob]], "WON")
	var l3_bad := l3_rob.duplicate()
	l3_bad[3] = {"until": 12.7}
	_expect("L3 bad timing: the guard cuffs B (then the police come)", 2, 2, [[l3_a1, l3_b1], [[], l3_bad]], "CUFFED:B")
	# A turns the camera off and walks past it. Next loop B flips the lever back on,
	# so the camera catches (cuffs) Ghost A1.
	_expect("L3 changing what a ghost relied on gets the ghost cuffed", 2, 2, [
		[[V(2, 8), V(10, 8), V(10, 5), V(11, 3), {"use": 1}, V(11, 5), V(11, 7), V(12, 7), {"until": 10.2}, V(28, 7)], []],
		[[], [V(2, 8), V(10, 8), V(10, 5), V(11, 3), {"until": 8.0}, {"use": 1}]],
	], "CUFFED:A1")
	_crew_tests()
	_coop_tests()
	_heist4_tests()

	# ---- 3 and 4 live players
	_expect("L3 trio: lever + the two old plates + robber live is one body short now", 2, 3, [[l3_a1, l3_b1, l3_rob]], "BRIEFING")
	_crew_scaling_tests()
	_four_player_tests()
	load("res://tests/progression_test.gd").new().run(self)   # progression MVP: items, payout, save, Heat

	print("ALL TESTS PASSED" if failures == 0 else "%d TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


func _expect(name: String, level_idx: int, n_players: int, loops: Array, want: String) -> void:
	game.set_players(n_players)
	game.load_level(level_idx)
	for plans in loops:
		game.start_turn()
		_play(plans)
		if game.state_name() != "BRIEFING":
			break
	var got: String = game.state_name()
	if want.begins_with("CUFFED:"):
		got = "CUFFED:" + ",".join(game.caught_log)
	if got == "FAILED" and game.message.begins_with("PARADOX"):
		got = "PARADOX"
	if got == "FAILED" and game.message.begins_with("BUSTED"):
		got = "BUSTED"
	if got == want or (want == "NOT WON" and got != "WON"):
		print("PASS  %s  (%s, %s)" % [name, got, game.last_event])
	else:
		failures += 1
		print("FAIL  %s: wanted %s, got %s\n      %s\n      last event: %s" % [
			name, want, got, game.message.replace("\n", " "), game.last_event])


## Bot input: looks east (yaw 0) so forward = +x and strafe-right = +y on the map.
## Bots sprint unless the plan says {"walk": true}, and brake early so momentum
## doesn't carry them past a waypoint.
func bot_frame(plan: Array, st: Dictionary, a: Actor) -> int:
	var f := _bot_frame(plan, st, a)
	if st.has("yaw") and (f >> 10) & 63 == (Actor.NEUTRAL >> 10) & 63:
		f = (f & ~1023) | int(st["yaw"])     # standing still: look where the plan says ({"face": dir})
	if st.get("hold", false):
		f |= Actor.USE_HELD
	if not st.get("typing", []).is_empty():
		f |= Actor.digit_bits(st["typing"].pop_front())
	return f


func _bot_frame(plan: Array, st: Dictionary, a: Actor) -> int:
	var run: bool = not st.get("walk", false)
	var input: int = Actor.encode(0, 0, 0, false, false, false)
	if a.climb > 0:
		return input     # being hauled into a vent
	if st.has("path"):
		if st["path"].is_empty():
			st.erase("path")
			if not st.has("h_go"):
				st["step"] += 1
		else:
			if st.get("sneak", false):
				var hide := _sneak_wait(st["path"], a)
				if hide == 1:
					return input
				if hide == 2:
					run = false
			return _seek(st["path"][0], a, run, st)
	if st["step"] >= plan.size():
		return input
	var s = plan[st["step"]]
	if s is Dictionary and s.has("go"):
		st["path"] = bfs_path(a.cell(), s["go"])
		return _bot_frame(plan, st, a)
	if s is Dictionary and s.has("loot"):
		# walk to the safe, wherever this attempt's seed put it
		var loot: Dictionary = game.level.items.filter(func(it): return it["kind"] == "loot")[0]
		st["path"] = bfs_path(a.cell(), Level.cell_of(loot["start"]))
		return _bot_frame(plan, st, a)
	if s is Dictionary and s.has("face"):
		st["yaw"] = Actor.yaw_to_q(Vector2(s["face"]).angle())
		st["step"] += 1
		return _bot_frame(plan, st, a)
	if s is Dictionary and s.has("press_h"):
		# walk under the (seeded) hidden latch, then press it
		var hb: Dictionary = game.level.buttons[0]
		var below: Vector2i = hb["cell"] + Vector2i(game.level.mounted[hb["cell"]][0])
		if not st.has("h_go"):
			st["h_go"] = true
			st["path"] = bfs_path(a.cell(), below)
			return _bot_frame(plan, st, a)
		st.erase("h_go")
		st["step"] += 1
		return Actor.encode(0, 0, 0, true, false, false)
	if s is Vector2i:
		var d: Vector2 = Vector2(s) * 32.0 + Vector2(16, 16) - a.position
		var brake := Actor.RUN / Actor.STOP_TICKS
		var bx := a.vel.x * a.vel.x / (2.0 * brake) + absf(a.vel.x)
		var by := a.vel.y * a.vel.y / (2.0 * brake) + absf(a.vel.y)
		var dx := 0 if absf(d.x) < maxf(1.5, bx) else int(signf(d.x))
		var dy := 0 if absf(d.y) < maxf(1.5, by) else int(signf(d.y))
		if absf(d.x) < 2.5 and absf(d.y) < 2.5:
			st["step"] += 1
		input = Actor.encode(dx, dy, 0, false, false, false, run and (dx != 0 or dy != 0))
	elif s.has("sneak"):
		st["sneak"] = s["sneak"]
		st["step"] += 1
		return bot_frame(plan, st, a)
	elif s.has("walk"):
		st["walk"] = s["walk"]
		st["step"] += 1
		return bot_frame(plan, st, a)
	elif s.has("crack"):
		input = Actor.encode(0, 0, 0, false, false, false) | Actor.CRACK
		st["step"] += 1
	elif s.has("use"):
		input = Actor.encode(0, 0, 0, true, false, false)
		st["step"] += 1
	elif s.has("ping"):
		var kind: int = Actor.PING_NAMES.find(s["ping"]) if s["ping"] is String else Actor.PING_GO
		input = Actor.encode(0, 0, 0, false, false, false) | Actor.ping_bits(kind)
		st["step"] += 1
	elif s.has("until_talk"):     # wait until a guard is busy chatting
		for g in game.level.guards:
			if g["state"] == Level.G_TALK:
				st["step"] += 1
				break
	elif s.has("smoke") or s.has("wedge"):   # progression: gadget bits
		input = Actor.encode(0, 0, 0, false, false, false) | (Gear.SMOKE if s.has("smoke") else Gear.WEDGE)
		st["step"] += 1
	elif s.has("done"):
		input = Actor.NEUTRAL | Actor.END
		st["step"] += 1
	elif s.has("throw"):
		var dir: Vector2 = Vector2(s["throw"])
		input = Actor.encode(0, 0, Actor.yaw_to_q(dir.angle()), false, true, false)
		st["step"] += 1
	elif s.has("until"):
		if game.tick >= int(float(s["until"]) * 60):
			st["step"] += 1
	elif s.has("phase"):          # wait for a point in a guard's / camera's cycle: [period s, from s, to s]
		var ph: Array = s["phase"]
		var m := fmod(game.tick / 60.0, float(ph[0]))
		if m >= float(ph[1]) and m < float(ph[2]):
			st["step"] += 1
	elif s.has("until_open"):
		if game.level._door_at[s["until_open"]]["open"]:
			st["step"] += 1
	elif s.has("hold"):
		st["hold"] = s["hold"]
		st["step"] += 1
		return _bot_frame(plan, st, a)
	elif s.has("code"):
		st["typing"] = []
		var kp: Dictionary = game.level.keypads[0]
		for d in game.level.codes[kp["code"]]:
			st["typing"].append(d)
		st["step"] += 1
	elif s.has("digits"):
		st["typing"] = s["digits"].duplicate()
		st["step"] += 1
	return input


## Sneaking bots ({"sneak": true}) read the guards' and cameras' fixed timetable: they wait
## in a safe spot until the next stretch of their route stays out of sight, and walk
## (quietly) near a guard. Returns 0 go, 1 wait, 2 go but walk.
const SNEAK_LOOK := 150      # ticks of route checked ahead


func _sneak_wait(path: Array, a: Actor) -> int:
	var lv: Level = game.level
	if lv.guards.is_empty() and lv.cams.is_empty():
		return 0
	var pts: Array = [a.position]
	for c in path:
		pts.append(Level.center(c))
	var quiet := false
	for g in lv.guards:
		if (g["pos"] as Vector2).distance_to(a.position) < Level.NOISE_RANGE + 40.0:
			quiet = true
	var v: float = (Actor.WALK if quiet else Actor.RUN) * lv.speed_mult(a)
	var here_seen := false
	for k in range(0, 40, 4):
		if _watched(a.position, lv.tick + k):
			here_seen = true
			break
	var ahead_seen := false
	for k in range(0, SNEAK_LOOK, 3):
		if _watched(_along(pts, v * k), lv.tick + k):
			ahead_seen = true
			break
	if ahead_seen and not here_seen:
		return 1
	return 2 if quiet else 0


func _along(pts: Array, d: float) -> Vector2:
	for i in range(1, pts.size()):
		var seg: float = (pts[i - 1] as Vector2).distance_to(pts[i])
		if d <= seg:
			return (pts[i - 1] as Vector2).lerp(pts[i], d / maxf(seg, 0.001))
		d -= seg
	return pts[pts.size() - 1]


## Would any guard or camera see point p at level tick t? (pure: their routes are a timetable)
func _watched(p: Vector2, t: int) -> bool:
	var lv: Level = game.level
	for c in lv.cams:
		if not c["on"]:
			continue
		var ang := lerpf(c["a0"], c["a1"], 0.5 - 0.5 * cos(TAU * t / float(c["period"])))
		if lv._sees(c["pos"], ang, c["fov"], c["range"] + 8.0, p):
			return true
	for g in lv.guards:
		# patrolling: his timetable (clock) predicts him; off his route (investigating,
		# chatting): assume he stays where he is, looking where he looks
		var pose: Array = [g["pos"], g["dir"]]
		if g["state"] == Level.G_PATROL:
			pose = lv.guard_pose(g, int(g["clock"]) + t - lv.tick)
		if lv._sees(pose[0], (pose[1] as Vector2).angle(), g["fov"] + 0.2, g["range"] + 8.0, p):
			return true
	return false


func _seek(target: Vector2i, a: Actor, run: bool, st: Dictionary) -> int:
	var d: Vector2 = Vector2(target) * 32.0 + Vector2(16, 16) - a.position
	var brake := Actor.RUN / Actor.STOP_TICKS
	var last: bool = st["path"].size() == 1
	var bx := a.vel.x * a.vel.x / (2.0 * brake) + absf(a.vel.x)
	var by := a.vel.y * a.vel.y / (2.0 * brake) + absf(a.vel.y)
	var dx := 0 if absf(d.x) < maxf(1.5, bx if last else 3.0) else int(signf(d.x))
	var dy := 0 if absf(d.y) < maxf(1.5, by if last else 3.0) else int(signf(d.y))
	var tol := 2.5 if last else 6.0
	if absf(d.x) < tol and absf(d.y) < tol:
		st["path"].pop_front()
	return Actor.encode(dx, dy, 0, false, false, false, run and (dx != 0 or dy != 0))


## Shortest 4-neighbour route over walkable cells (doors count as walkable), as the
## cells where the route turns. Bots push against a closed door until it opens.
func bfs_path(from: Vector2i, to: Vector2i) -> Array:
	var lv: Level = game.level
	var prev := {from: from}
	var q: Array = [from]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		if c == to:
			break
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if prev.has(n) or lv.tile_at(n) != Level.FLOOR or lv._solid.has(n):
				continue
			prev[n] = c
			q.append(n)
	if not prev.has(to):
		push_warning("bot: no path %s -> %s" % [from, to])
		return [to]
	var cells: Array = [to]
	while cells[0] != from:
		cells.push_front(prev[cells[0]])
	var out: Array = []
	for i in range(1, cells.size()):
		if i == cells.size() - 1 or (cells[i + 1] - cells[i]) != (cells[i] - cells[i - 1]):
			out.append(cells[i])
	return out


## Walking takes a few ticks to reach full speed; carrying a gold bar should then
## slow you to 55% speed. Sprinting is 1.5x walking.
func _check_weight() -> void:
	game.set_players(1)
	game.load_level(0)
	game.start_turn()
	var a: Actor = game.lives[0]
	var speeds: Array = []
	for cfg in [[false, null], [false, {"kind": "gold"}], [true, null]]:
		a.position = Level.center(Vector2i(10, 9))
		a.vel = Vector2.ZERO
		a.held = cfg[1]
		for i in 15:
			game.sim_tick([Actor.encode(1, 0, 0, false, false, false, cfg[0])])
		var x0 := a.position.x
		game.sim_tick([Actor.encode(1, 0, 0, false, false, false, cfg[0])])
		speeds.append(a.position.x - x0)
	a.held = null
	var free: float = speeds[0]
	var loaded: float = speeds[1]
	_ok("heavy gold bar slows you down", absf(loaded / free - 0.55) < 0.05, "(%.2f px/tick -> %.2f)" % [free, loaded])
	_ok("walk is 4 m/s, sprint is 6 m/s", absf(free * 60.0 / 16.0 - 4.0) < 0.05 and absf(speeds[2] * 60.0 / 16.0 - 6.0) < 0.05,
		"(%.2f, %.2f m/s)" % [free * 60.0 / 16.0, speeds[2] * 60.0 / 16.0])
	# acceleration: full speed in ~0.1 s, stop in under 0.1 s
	a.position = Level.center(Vector2i(10, 9))
	a.vel = Vector2.ZERO
	var ticks_to_full := 0
	while a.vel.length() < Actor.WALK - 0.001 and ticks_to_full < 60:
		game.sim_tick([Actor.encode(1, 0, 0, false, false, false)])
		ticks_to_full += 1
	var ticks_to_stop := 0
	while a.walking and ticks_to_stop < 60:
		game.sim_tick([Actor.NEUTRAL])
		ticks_to_stop += 1
	_ok("acceleration is quick but not instant", ticks_to_full >= 3 and ticks_to_full <= 8 and ticks_to_stop <= 6,
		"(%d ticks to full speed, %d to stop)" % [ticks_to_full, ticks_to_stop])
	# corner nudge: walking into a 1-tile doorway 14 px off-centre slides you through instead of snagging
	a.position = Level.center(Vector2i(28, 13)) + Vector2(14, 0)
	a.vel = Vector2.ZERO
	for i in 60:
		game.sim_tick([Actor.encode(1, 0, Actor.yaw_to_q(-PI / 2), false, false, false)])
	_ok("corner nudge slides you through an off-centre doorway", a.position.y < Level.center(Vector2i(28, 12)).y - 16.0,
		"(ended at %s)" % str(Level.cell_of(a.position)))


## Seats C/D, crew size lock, ghost cap and the end-loop vote.
func _four_player_tests() -> void:
	for li in game.levels.size():
		game.set_players(4)
		game.load_level(li)
		var cells := {}
		var ok: bool = game.level.crew_size == 4
		for p in Gfx.SEATS:
			var c: Vector2i = Level.cell_of(game.level.spawns.get(p, Vector2(-99, -99)))
			ok = ok and game.level.tile_at(c) == Level.FLOOR and not cells.has(c)
			cells[c] = true
		_ok("L%d: four distinct floor spawns, crew_size 4" % (li + 1), ok, str(cells.keys()))
	var want := {1: 6, 2: 6, 3: 5, 4: 4}
	var got := {}
	for n in [1, 2, 3, 4]:
		game.set_players(n)
		game.load_level(0)
		got[n] = game.max_loops()
	_ok("max loops = min(level, 1 + 12 / crew)", got == want, str(got))
	game.set_players(2)
	game.load_level(2)
	_ok("duo on an 8-loop level gets 7 loops (12 ghosts)", game.max_loops() == 7, "(%d)" % game.max_loops())
	# ghost cap: 4 players, 4 loops of standing around -> 12 ghosts, then out of loops
	game.set_players(4)
	game.load_level(0)
	var ghosts_seen := 0
	for i in 4:
		game.start_turn()
		ghosts_seen = game.ghosts.size()
		_play([], 60)
		game.sim_tick([Actor.NEUTRAL | Actor.END, Actor.NEUTRAL | Actor.END, Actor.NEUTRAL | Actor.END, Actor.NEUTRAL | Actor.END])
	_ok("4p: 12 ghosts in loop 4, then OUT OF LOOPS", ghosts_seen == 12 and game.state_name() == "OUT_OF_TURNS",
		"(%d ghosts, %s)" % [ghosts_seen, game.state_name()])
	# vote: every live player must be done; Enter again takes it back
	var N := Actor.NEUTRAL
	var E := Actor.NEUTRAL | Actor.END
	game.set_players(3)
	game.load_level(0)
	game.start_turn()
	game.sim_tick([E, E, N])
	var after_two: String = game.state_name()
	game.sim_tick([E, N, N])          # A changes their mind
	game.sim_tick([N, N, E])
	var after_undo: String = game.state_name()
	game.sim_tick([E, N, N])
	_ok("end-loop vote: 2/3 keeps playing, un-done blocks, 3/3 ends the loop",
		after_two == "PLAYING" and after_undo == "PLAYING" and game.state_name() == "BRIEFING" and game.loop_no == 2,
		"(%s, %s, %s loop %d)" % [after_two, after_undo, game.state_name(), game.loop_no])
	# a disconnected (GONE) or cuffed player doesn't block the vote
	game.start_turn()
	game.sim_tick([N, N, N | Actor.GONE])
	game.level.cuff(game.lives[1], "the test")
	game.sim_tick([E, N, N | Actor.GONE])
	_ok("vote skips a disconnected and a cuffed player", game.state_name() == "BRIEFING" and game.loop_no == 3,
		"(%s loop %d)" % [game.state_name(), game.loop_no])
	var rec: Dictionary = game.recordings[game.recordings.size() - 1]
	_ok("a disconnected seat's ghost stands still (GONE is never recorded)",
		rec["player"] == "C" and not (rec["frames"][0] & Actor.GONE) and (rec["frames"][0] >> 10) & 63 == (Actor.NEUTRAL >> 10) & 63)


func _ok(name: String, cond: bool, info := "") -> void:
	if cond:
		print("PASS  %s  %s" % [name, info])
	else:
		failures += 1
		print("FAIL  %s  %s" % [name, info])


## Shove, snatch, cuffs + rescue and the safe spotter, on a fresh duo L1 loop.
func _crew_tests() -> void:
	var N := Actor.NEUTRAL
	game.set_players(2)
	game.load_level(0)
	game.start_turn()
	var a: Actor = game.lives[0]
	var b: Actor = game.lives[1]
	# put them side by side, A facing B, B holding the gold bar
	a.position = Level.center(Vector2i(4, 10))
	b.position = Level.center(Vector2i(5, 10))
	var gold: Dictionary = game.level.items.filter(func(it): return it["kind"] == "gold")[0]
	gold["carrier"] = b
	b.held = gold
	var face_b := Actor.encode(0, 0, 0, false, false, false)     # yaw 0 = east = towards B
	game.sim_tick([face_b | Actor.INTERACT, N])
	_ok("E snatches loot from a crewmate", a.held == gold and b.held == null, "(%s)" % game.last_event)
	game.sim_tick([face_b | Actor.THROW, N])   # A throws it away... no: A holds it, F throws
	a.held = null
	gold["carrier"] = b
	gold["fly"] = 0.0
	b.held = gold
	for i in 50:
		game.sim_tick([N, N])
	var bx := b.position.x
	game.sim_tick([face_b | Actor.THROW, N])
	for i in 20:
		game.sim_tick([N, N])
	_ok("F with empty hands shoves (B flies back and drops the gold)", b.position.x > bx + 20.0 and b.held == null,
		"(moved %.0f px)" % (b.position.x - bx))
	# cuffs and rescue
	game.level.cuff(b, "the guard")
	game.sim_tick([N, Actor.encode(1, 0, 0, false, false, false)])
	var bx2 := b.position.x
	for i in 10:
		game.sim_tick([N, Actor.encode(1, 0, 0, false, false, false)])
	_ok("a cuffed crewmate can't move", absf(b.position.x - bx2) < 0.5 and game.level.police_ticks > 0)
	a.position = b.position - Vector2(20, 0)
	game.sim_tick([face_b | Actor.INTERACT, N])
	_ok("E next to a cuffed crewmate frees them", not b.cuffed, "(%s)" % game.last_event)
	# spotter
	_ok("nobody at the terminal: cracking blind", game.level.spotter_for(a) == null)
	b.position = Level.center(game.level.terminals[0])
	_ok("crewmate at the terminal spots for the cracker", game.level.spotter_for(a) == b)


func bot_inputs(plans: Array, sts: Array) -> Array:
	var inputs: Array = []
	for i in game.lives.size():
		var plan: Array = plans[i] if i < plans.size() else []
		inputs.append(bot_frame(plan, sts[i], game.lives[i]))
	return inputs


func _play(plans: Array, until_tick := 1 << 30) -> void:
	var sts: Array = []
	for i in game.lives.size():
		sts.append({"step": 0})
	var guard := 0
	while game.is_playing() and guard < 100000 and game.tick < until_tick:
		guard += 1
		game.sim_tick(bot_inputs(plans, sts))


# ---------------------------------------------------------------- co-op mechanisms

const H4 := 3   # level index of The Harbour Exchange


func _fresh(n_players: int, idx := H4) -> void:
	game.set_players(n_players)
	game.load_level(idx)
	game.start_turn()


func _put(a: Actor, c: Vector2i, off := Vector2.ZERO) -> void:
	a.position = Level.center(c) + off
	a.prev_position = a.position
	a.vel = Vector2.ZERO
	a.facing = Vector2.RIGHT


## Runs n ticks; fn(t) returns the live inputs for loop tick t.
func _ticks(n: int, fn: Callable) -> void:
	for i in n:
		if not game.is_playing():
			return
		game.sim_tick(fn.call(game.tick))


## Wheel unit tests: the posted wheel-room guard looks away (Small Talk has its own tests).
func _blind_wheel_guard() -> void:
	game.level.guards[1]["range"] = 0.0


func _door_open(c: Vector2i) -> bool:
	return game.level._door_at[c]["open"]


func _coop_tests() -> void:
	var N := Actor.NEUTRAL
	var E := Actor.encode(0, 0, 0, true, false, false)
	var H := N | Actor.USE_HELD
	# ---- input bits
	var f := Actor.encode(1, -1, 77, false, false, false) | Actor.USE_HELD | Actor.TABLET | Actor.digit_bits(7)
	_ok("input bits: hold, tablet and keypad digit round-trip", Actor.digit_of(f) == 7 and (f & Actor.USE_HELD) != 0
		and (f & Actor.TABLET) != 0 and (f & 1023) == 77 and Actor.digit_of(N) == -1
		and Actor.digit_of(Actor.digit_bits(Actor.DIGIT_CLEAR)) == Actor.DIGIT_CLEAR and Actor.digit_of(Actor.digit_bits(0)) == 0)

	# ---- tablet: half speed, hands busy
	_fresh(1, 1)
	var a: Actor = game.lives[0]
	_put(a, Vector2i(13, 2))
	game.sim_tick([E | Actor.TABLET])
	var no_grab: bool = a.held == null
	game.sim_tick([E])
	_ok("tablet up: E does nothing; tablet down: E grabs", no_grab and a.held != null)
	_put(a, Vector2i(5, 4))
	_ticks(20, func(_t): return [Actor.encode(1, 0, 0, false, false, false) | Actor.TABLET])
	var x0 := a.position.x
	game.sim_tick([Actor.encode(1, 0, 0, false, false, false) | Actor.TABLET])
	_ok("tablet up: you walk at half speed", absf((a.position.x - x0) / Actor.WALK - 0.5) < 0.05, "(%.2f px/tick)" % (a.position.x - x0))

	# ---- dual key console (H4: keys at (38,17) and (48,17) open e (43,17))
	var ekey := Vector2i(43, 17)
	_fresh(2)
	_put(game.lives[0], Vector2i(38, 16))
	_put(game.lives[1], Vector2i(48, 16))
	game.sim_tick([E, N])
	_ticks(59, func(_t): return [N, N])
	game.sim_tick([N, E])
	_ok("dual keys: turns 1 s apart do nothing", not _door_open(ekey))
	_ticks(10, func(_t): return [N, N])
	game.sim_tick([E, N])
	_ok("dual keys: turned within 0.5 s, the door latches open", _door_open(ekey))
	_ticks(120, func(_t): return [N, N])
	_ok("dual keys: and it stays open (latch)", _door_open(ekey))
	# ghost: A turns at 0:00.5 in loop 1; next loop live B syncs with A's ghost
	for lag in [20, 70]:
		_fresh(2)
		_put(game.lives[0], Vector2i(38, 16))
		_put(game.lives[1], Vector2i(48, 16))
		_ticks(60, func(t): return [E if t == 30 else N, N])
		game._end_loop()
		game.start_turn()
		_put(game.ghosts[0], Vector2i(38, 16))
		_put(game.ghosts[1], Vector2i(48, 16))
		_put(game.lives[1], Vector2i(48, 16))
		_ticks(140, func(t): return [N, E if t == 30 + lag else N])
		if lag == 20:
			_ok("dual keys: sync with your own ghost (0.33 s after it)", _door_open(ekey))
		else:
			_ok("dual keys: 1.2 s after your ghost is too late", not _door_open(ekey))

	# ---- vault wheel (spokes around (45,24); opens v (38,21)); 2 hands for a crew of 2
	var vdoor := Vector2i(38, 21)
	_fresh(2)
	_blind_wheel_guard()
	_put(game.lives[0], Vector2i(44, 24))
	_put(game.lives[1], Vector2i(45, 23))
	_ticks(200, func(_t): return [H, N])
	var wh: Dictionary = game.level.wheels[0]
	_ok("wheel: one pair of hands isn't enough", wh["progress"] == 0 and not _door_open(vdoor))
	_ticks(150, func(_t): return [H, H])
	var mid: int = wh["progress"]
	_ticks(50, func(_t): return [H, N])
	_ok("wheel: it spins back when someone lets go", wh["progress"] == mid - 200, "(%d -> %d)" % [mid, wh["progress"]])
	_ticks(300, func(_t): return [H, H])
	_ok("wheel: two hands for 5 s latch the vault door", wh["done"] and _door_open(vdoor))
	# ghost holds one spoke, live player the other
	for late in [false, true]:
		_fresh(2)
		_blind_wheel_guard()
		_put(game.lives[1], Vector2i(45, 23))
		_ticks(500, func(_t): return [N, H])
		game._end_loop()
		game.start_turn()
		_put(game.ghosts[1], Vector2i(45, 23))
		_put(game.lives[0], Vector2i(44, 24))
		var from := 300 if late else 100
		_ticks(420, func(t): return [H if t >= from else N, N])
		if late:
			_ok("wheel: your ghost let go before you got there", not game.level.wheels[0]["done"])
		else:
			_ok("wheel: spin it with your own ghost", game.level.wheels[0]["done"])
	var lv4 := Level.new()
	lv4.crew_size = 4
	lv4.load_level(game.levels[H4])
	var lv2 := Level.new()
	lv2.crew_size = 2
	lv2.load_level(game.levels[H4])
	_ok("crew tags: 4 players get the extra plate, camera and a 4-hand wheel",
		lv4.plates.size() == 1 and lv4.cams.size() == 2 and lv4.wheels[0]["need"] == 4
		and lv2.plates.size() == 0 and lv2.cams.size() == 1 and lv2.wheels[0]["need"] == 2)
	lv4.free()
	lv2.free()

	# ---- keypad + monitor / note (code from the attempt seed)
	var ddoor := Vector2i(35, 14)
	_fresh(2)
	var code: Array = game.level.codes["vault"]
	var mon: Dictionary = game.level.infos.filter(func(i): return i["kind"] == "monitor")[0]
	var note: Dictionary = game.level.infos.filter(func(i): return i["kind"] == "note")[0]
	_ok("keypad: the code is split between the monitor and the note", code.size() == 4
		and mon["digits"] == [0, 1] and note["digits"] == [2, 3])
	var other := false
	for sd in [1, 2, 3, 4]:
		var lv := Level.new()
		lv.level_seed = sd
		lv.load_level(game.levels[H4])
		other = other or lv.codes["vault"] != code
		lv.free()
	_ok("keypad: a new attempt seed gives a new code", other)
	_put(game.lives[0], Vector2i(34, 12))
	var wrong: Array = [(code[0] + 1) % 10, code[1], code[2], code[3]]
	_ticks(6, func(t): return [N | (Actor.digit_bits(wrong[t]) if t < 4 else 0), N])
	_ok("keypad: a wrong code is a strike, no alarm yet", not _door_open(ddoor) and game.level.keypads[0]["strikes"] == 1
		and game.level.police_ticks < 0)
	_ticks(6, func(t): return [N | (Actor.digit_bits(code[t - 6]) if t >= 6 and t < 10 else 0), N])
	_ok("keypad: the right code latches the door", _door_open(ddoor))
	_fresh(2)
	_put(game.lives[0], Vector2i(34, 12))
	_ticks(10, func(t): return [N | (Actor.digit_bits(wrong[t % 4]) if t < 8 else 0), N])
	_ok("keypad: two wrong codes call the police", game.level.police_ticks > 0)
	_fresh(2)
	_put(game.lives[0], Vector2i(34, 12))
	_ticks(40, func(t): return [N | (Actor.digit_bits(code[t - 20]) if t >= 20 and t < 24 else 0), N])
	game._end_loop()
	game.start_turn()
	_put(game.ghosts[0], Vector2i(34, 12))
	_ticks(19, func(_t): return [N, N])
	var before := _door_open(ddoor)
	_ticks(10, func(_t): return [N, N])
	_ok("keypad: your ghost re-types the code at the same moment", not before and _door_open(ddoor))

	# ---- leg-up vent (V (12,3): brace on (11,3) facing east, climb to the crawl cell (13,3))
	_fresh(2)
	_put(game.lives[0], Vector2i(10, 3))
	_put(game.lives[1], Vector2i(11, 3))
	_ticks(40, func(t): return [E if t == 5 else N, N])
	_ok("vent: no one braces, you can't climb in", game.lives[0].cell() == Vector2i(10, 3))
	_ticks(50, func(t): return [E if t == 50 else N, H])
	_ok("vent: a crewmate braces, you climb through", game.lives[0].cell() == Vector2i(13, 3), str(game.lives[0].cell()))
	_ok("vent: the crawl space is slow", is_equal_approx(game.level.speed_mult(game.lives[0]), 0.6))
	for when in [40, 200]:
		_fresh(2)
		_put(game.lives[1], Vector2i(11, 3))
		_ticks(240, func(t): return [N, H if t < 120 else Actor.encode(-1, 0, 0, false, false, false)])
		game._end_loop()
		game.start_turn()
		_put(game.ghosts[1], Vector2i(11, 3))
		_put(game.lives[0], Vector2i(10, 3))
		_ticks(260, func(t): return [E if t == when else N, N])
		if when == 40:
			_ok("vent: be your own ladder (climb on your ghost)", game.lives[0].cell() == Vector2i(13, 3))
		else:
			_ok("vent: too late, your ghost walked off", game.lives[0].cell() == Vector2i(10, 3))

	# ---- give / echo relay
	var gem: Dictionary = game.level.items.filter(func(it): return it["kind"] == "gem")[0]
	_fresh(2)
	gem = game.level.items.filter(func(it): return it["kind"] == "gem")[0]
	_put(game.lives[0], Vector2i(20, 12))
	_put(game.lives[1], Vector2i(20, 12), Vector2(24, 0))
	gem["carrier"] = game.lives[0]
	game.lives[0].held = gem
	game.sim_tick([E, N])
	_ok("give: E with an item hands it to the crewmate in front of you", game.lives[1].held == gem and game.lives[0].held == null,
		"(%s)" % game.last_event)
	_fresh(2)
	gem = game.level.items.filter(func(it): return it["kind"] == "gem")[0]
	_put(game.lives[0], Vector2i(20, 12))
	_put(game.lives[1], Vector2i(26, 12))
	gem["carrier"] = game.lives[0]
	game.lives[0].held = gem
	_ticks(40, func(t): return [E if t == 20 else N, N])
	game._end_loop()
	for receiver in [true, false]:
		game.start_turn()
		gem = game.level.items.filter(func(it): return it["kind"] == "gem")[0]
		_put(game.ghosts[0], Vector2i(20, 12))
		_put(game.ghosts[1], Vector2i(26, 12))
		gem["carrier"] = game.ghosts[0]
		game.ghosts[0].held = gem
		_put(game.lives[1], Vector2i(20, 12), Vector2(24, 0) if receiver else Vector2(0, 96))
		_ticks(40, func(_t): return [N, N])
		if receiver:
			_ok("echo relay: your ghost hands you the loot at its recorded moment", game.lives[1].held == gem)
		else:
			_ok("echo relay: nobody there, the ghost fumbles it", gem["carrier"] == null and game.ghosts[0].held == null)

	# ---- dead-man's plate ('!' (40,28) holds D (41,27) open)
	var dm_cell := Vector2i(40, 28)
	var gdoor := Vector2i(41, 27)
	_fresh(2)
	_put(game.lives[1], dm_cell)
	_ticks(30, func(_t): return [N, N])
	_put(game.lives[0], dm_cell, Vector2(-4, 0))
	game.sim_tick([N, N])
	_put(game.lives[1], dm_cell + Vector2i(-2, 0))
	_ticks(60, func(_t): return [N, N])
	_ok("dead-man: swap on the plate, door stays open, no alarm", _door_open(gdoor) and game.level.police_ticks < 0)
	_put(game.lives[0], dm_cell + Vector2i(-2, 0))
	_ticks(14, func(_t): return [N, N])
	_ok("dead-man: leave it empty and the alarm goes off", game.level.police_ticks > 0 and game.level.deadmen[0]["tripped"])
	_put(game.lives[0], dm_cell)
	_ticks(30, func(_t): return [N, N])
	_ok("dead-man: once tripped, its door stays locked", not _door_open(gdoor))
	for relieve_at in [100, 140]:
		_fresh(2)
		_put(game.lives[1], dm_cell)
		_ticks(200, func(t): return [N, N if t < 110 else Actor.encode(-1, 0, 0, false, false, false)])
		game._end_loop()
		game.start_turn()
		_put(game.ghosts[1], dm_cell)
		_put(game.lives[0], dm_cell + Vector2i(-2, 0))
		for t in 200:
			if t == relieve_at:
				_put(game.lives[0], dm_cell)
			game.sim_tick([N, N])
		if relieve_at == 100:
			_ok("dead-man: relieve your ghost in time", game.level.police_ticks < 0 and _door_open(gdoor))
		else:
			_ok("dead-man: relieve your ghost too late: alarm", game.level.police_ticks > 0)

	# ---- AND doors, latches, crew tags on a test room
	game.levels.append({
		"name": "T. Test room", "hint": "", "goal": "", "theme": "bank", "loop_seconds": 20, "police_seconds": 20,
		"max_loops": 3, "par": 2, "par_solo": 3,
		"map": [
			"##########",
			"#1.p.q.l.#",
			"#2.....r.#",
			"####a#b###",
			"#........#",
			"##########",
		],
		"legend": {
			"p": {"type": "plate", "ch": 1}, "q": {"type": "plate", "ch": 2}, "a": {"type": "door", "ch": [1, 2]},
			"l": {"type": "plate", "ch": 3, "latch": true}, "b": {"type": "door", "ch": 3},
			"r": {"type": "plate", "ch": 4, "crew": [3, 4]},
		},
	})
	_fresh(2, game.levels.size() - 1)
	_put(game.lives[0], Vector2i(3, 1))
	game.sim_tick([N, N])
	var one := _door_open(Vector2i(4, 3))
	_put(game.lives[1], Vector2i(5, 1))
	game.sim_tick([N, N])
	_ok("two-channel door: opens only while both plates are held", not one and _door_open(Vector2i(4, 3)))
	_put(game.lives[0], Vector2i(7, 1))
	game.sim_tick([N, N])
	_put(game.lives[0], Vector2i(8, 2))
	_ticks(60, func(_t): return [N, N])
	_ok("latch: a latched plate keeps its door open after you step off", _door_open(Vector2i(6, 3)))
	_ok("crew tags: a 3-4 player plate is not there for 2", game.level.plates.size() == 3)
	game.levels.pop_back()

	# ---- fog of war: scouting is remembered across loops, cleared on restart
	_fresh(2)
	var far := Vector2i(30, 12)
	var fog: Fog = game.fog
	var unseen_at_start := not fog.is_seen(far)
	_play_n([[{"go": Vector2i(29, 11)}], []], 15.0)
	var seen_l1 := fog.is_seen(far)
	game._end_loop()
	game.start_turn()
	_ok("fog: unscouted at first, revealed by walking there", unseen_at_start and seen_l1)
	_ok("fog: the scouted map is remembered in the next loop", fog.is_seen(far) and game.fog == fog)
	_ok("fog: secret passages stay hidden until found", fog.hidden(Vector2i(35, 26)) and fog.hidden(Vector2i(12, 3)))
	game.load_level(H4)
	_ok("fog: restarting the heist clears it", not game.fog.is_seen(far))


## Plays the current loop with bot plans until `secs` of loop time (or the loop ends).
func _play_n(plans: Array, secs: float) -> void:
	_play(plans, int(secs * 60))


# ---------------------------------------------------------------- heist 4

func h4_plans() -> Dictionary:
	# loop 1: B gives A a leg-up into the vent, A reads the screens and types the code;
	# both turn the dual keys; A holds the spring lever, B takes a spoke.
	var a1 := [V(10, 3), {"until": 1.4}, {"use": 1}, {"until": 2.0}, {"go": V(17, 3)}, {"go": V(31, 3)},
		{"go": V(20, 7)}, {"until": 16.2}, {"go": V(34, 12)}, {"code": 1}, {"until": 22.0}, {"go": V(38, 16)}, {"until": 29.0}, {"use": 1},
		{"go": V(46, 16)}, {"face": V(0, 1)}, {"hold": true}]
	var b1 := [V(11, 3), {"hold": true}, {"until": 2.4}, {"hold": false}, {"go": V(33, 13)}, {"until": 21.0},
		{"go": V(48, 16)}, {"until": 29.1}, {"use": 1}, {"go": V(44, 20)}, {"until_talk": 1}, {"go": V(45, 23)}, {"hold": true}]
	var south := [{"go": V(11, 18)}, {"go": V(30, 18)}]   # into the atrium out of the camera's reach
	# loop 2: live A takes the second spoke, spins, cracks, and leaves through the hidden loading-bay door
	var a2 := south + [{"go": V(33, 13)}, {"until": 22.5}, {"go": V(43, 16)}, {"go": V(44, 20)}, {"until_talk": 1}, {"go": V(44, 24)},
		{"hold": true}, {"until_open": V(38, 21)}, {"hold": false}, {"go": V(45, 20)}, {"loot": 1}, {"crack": 1}, {"use": 1},
		{"press_h": 1}, {"go": V(34, 26)}, {"go": V(33, 28)}]
	# solo: no booster, so through the atrium; sync the second key with your ghost
	var s1 := south + [{"go": V(34, 12)}, {"code": 1}, {"go": V(38, 16)}, {"until": 22.5}, {"use": 1}, {"go": V(46, 16)},
		{"face": V(0, 1)}, {"hold": true}]
	var s2 := south + [{"go": V(33, 13)}, {"until": 11.0}, {"go": V(48, 16)}, {"until": 22.6}, {"use": 1}, {"go": V(44, 20)},
		{"until_talk": 1}, {"go": V(45, 23)}, {"hold": true}]
	var s3 := south + [{"go": V(33, 13)}, {"until": 11.0}, {"go": V(43, 16)}, {"go": V(44, 20)}, {"until_talk": 1}, {"go": V(44, 24)},
		{"hold": true}, {"until_open": V(38, 21)}, {"hold": false}, {"go": V(45, 20)}, {"loot": 1}, {"crack": 1}, {"use": 1},
		{"press_h": 1}, {"go": V(34, 26)}, {"go": V(33, 28)}]
	return {"duo": [[a1, b1], [a2, []]], "solo": [[s1], [s2], [s3]], "a1": a1, "b1": b1, "a2": a2}


func _heist4_tests() -> void:
	var P := h4_plans()
	var a1: Array = P["a1"]
	var b1: Array = P["b1"]
	var a2: Array = P["a2"]
	_expect("H4 duo: vent, code, dual keys, small talk, wheel, then the secret loading-bay door", H4, 2, [[a1, b1], [a2, []]], "WON")
	_expect("H4 duo can't do it in one loop (talker + 2 spokes = 3 hands)", H4, 2, [[a1, b1]], "BRIEFING")
	_expect("H4 duo can't do it in one loop either way round", H4, 2, [[a2, b1]], "BRIEFING")
	_expect("H4 solo: three loops, two ghosts", H4, 1, P["solo"], "WON")
	# the user's call: the hidden loading-bay door is the intended way to make par. With the loot,
	# the walk back to the lobby exit takes longer than the police give you.
	var times := {}
	for route in ["lobby", "secret"]:
		_fresh(1)
		for ch in [1, 2, 3, 4, 6]:
			game.level.latched[ch] = true
		var a: Actor = game.lives[0]
		_put(a, V(38, 25))
		var loot: Dictionary = game.level.items.filter(func(it): return it["kind"] == "loot")[0]
		loot["locked"] = false
		loot["carrier"] = a
		a.held = loot
		var plan: Array = [{"go": V(1, 14)}] if route == "lobby" else [{"go": V(34, 26)}, {"go": V(33, 28)}]
		var st := [{"step": 0}]
		while game.is_playing() and game.tick < 60 * 60:
			game.sim_tick(bot_inputs([plan], st))
		times[route] = game.tick / 60.0
	var police := float(game.levels[H4]["police_seconds"])
	_ok("H4 with the loot, the lobby exit is out of reach and the loading bay isn't", times["lobby"] > police
		and times["secret"] < police - 3.0, "(lobby %.1f s, loading bay %.1f s, police %d s)" % [times["lobby"], times["secret"], police])



# ---------------------------------------------------------------- reference plans

## Every heist scales with the crew: the busiest moment needs one more body than you have
## live (solo: three), so crews of 2-4 can't do it in one loop, and the reference plans
## win within the loop limit for 1-4 players. Crew-tagged parts (plates, AND-doors,
## lasers, wheel hands) only exist for the crew sizes that need them.
func _crew_scaling_tests() -> void:
	for h in 4:
		for n in [1, 2, 3, 4]:
			var R := ref_plans(h, n)
			game.set_players(n)
			game.load_level(h)
			var fits: bool = R["loops"].size() <= game.max_loops()
			_expect("H%d crew %d: the reference plan wins in %d loops%s" % [h + 1, n, R["loops"].size(), "" if fits else " (TOO MANY)"],
				h, n, R["loops"], "WON")
			if not fits:
				failures += 1
			if n >= 2:
				_expect("H%d crew %d can't do it in one loop (one body short)" % [h + 1, n], h, n, [R["one"]], "NOT WON")
	var lv := Level.new()
	var peaks := {}
	for n in [1, 2, 3, 4]:
		lv.crew_size = n
		peaks[n] = lv.chs_for({"ch": 1, "crew_ch": {"3": [1, 3], "4": [1, 3, 4]}}).size()
	lv.free()
	_ok("crew_ch: a door needs one more channel per extra crew member", peaks == {1: 1, 2: 1, 3: 2, 4: 3}, str(peaks))


## The reference bot plan for every heist and crew size (1-4 live players):
## {"loops": [[plan per seat], ...], "one": [plan per seat]} where "one" is the best
## single-loop try with everyone live (it must fail: the busiest moment needs one more
## body than the crew has). Solo takes three loops, every crew of 2-4 two.
func ref_plans(h: int, n: int) -> Dictionary:
	var holders: Array = []    # one plan per body that must hold something at the busiest moment
	var rob: Array = []
	match h:
		0:
			for c in [V(2, 13), V(25, 13), V(10, 1), V(30, 1)]:
				holders.append([{"sneak": true}, {"go": c}])
			rob = [{"sneak": true}, {"go": V(14, 9)}, {"until_open": V(18, 8)}, {"until_open": V(18, 6)}, {"go": V(19, 5)},
				{"crack": 1}, {"use": 1}, {"go": V(19, 13)}]
		1:
			# the presser grabs the key, throws it over the water and opens the gate for the others
			var press := [V(13, 2), {"use": 1}, V(13, 6), {"throw": V(0, 1)}, V(27, 6), {"until": 10.0}, {"use": 1}]
			var cross := [V(2, 6), {"until": 10.05}, V(2, 10)]
			holders.append(press)
			holders.append(cross + [{"sneak": true}, {"go": V(10, 14)}])
			holders.append([{"go": V(17, 3)}])
			holders.append([{"go": V(7, 1)}])
			rob = cross + [{"sneak": true}, {"go": V(13, 12)}, {"use": 1}, {"go": V(24, 11)}, {"use": 1}, {"go": V(27, 14)},
				{"crack": 1}, {"use": 1}, {"go": V(3, 14)}]
		2:
			holders.append([V(2, 8), V(10, 8), V(10, 5), V(11, 3), {"use": 1}, V(11, 5), V(11, 13), V(14, 13)])
			holders.append([V(2, 8), V(11, 8), V(11, 13), V(26, 13)])
			holders.append([{"sneak": true}, {"go": V(8, 15)}])
			holders.append([{"sneak": true}, {"go": V(29, 1)}])
			# the guard paces x=16 on a 5 s cycle: slip past right behind him (0.2 s into it)
			rob = [V(2, 8), V(12, 8), V(12, 7), {"until_open": V(24, 6)}, {"phase": [5.0, 0.2, 0.4]}, V(24, 7), V(24, 3),
				{"crack": 1}, {"use": 1}, V(24, 7), V(19, 7), {"phase": [5.0, 0.2, 0.4]}, V(7, 7), V(7, 8), V(3, 8), V(3, 12)]
		3:
			var P := h4_plans()
			if n == 1:
				return {"loops": P["solo"], "one": [P["a2"]]}
			# 3-4 crew: a third / fourth spoke, and the plate-switched camera over the key room
			var spoke := func(c: Vector2i, wait: Vector2i) -> Array:
				return [{"go": V(11, 18)}, {"go": V(30, 18)}, {"go": V(33, 13)}, {"until_open": V(35, 14)}, {"sneak": true},
					{"go": wait}, {"go": V(44, 20)}, {"until_talk": 1}, {"go": c}, {"hold": true}]
			holders = [P["a1"], P["b1"], spoke.call(V(46, 24), V(42, 16)), spoke.call(V(45, 25), V(44, 16))]
			rob = P["a2"]
			if n >= 3:
				holders[1] = (P["b1"] as Array).slice(0, 9) + [{"sneak": true}, {"go": V(43, 16)}, {"go": V(44, 20)}, {"until_talk": 1},
					{"go": V(45, 23)}, {"hold": true}]
				rob = (rob as Array).slice(0, 3) + [{"sneak": true}] + (rob as Array).slice(3)
	if n == 1:
		return {"loops": [[holders[0]], [holders[1]], [rob]], "one": [rob]}
	var l1: Array = holders.slice(0, n)
	var l2: Array = [rob]
	for i in n - 1:
		l2.append([])
	# everyone live at once: the robber plus every holder but the last (one body short)
	return {"loops": [l1, l2], "one": holders.slice(0, n - 1) + [rob]}
