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
	# ---- Level 1: two plates hold two doors -> needs 3 people at once.
	var l1_hold_p := [V(2, 13)]
	var l1_hold_q := [V(2, 9), V(28, 9), V(28, 13), V(25, 13)]
	var l1_rob := [V(2, 9), V(18, 9), V(18, 5), V(19, 5), {"crack": 1}, {"use": 1}, V(18, 5), V(18, 9), V(28, 9), V(28, 13), V(19, 13)]
	_expect("L1 duo: hold both plates, then rob with your ghosts", 0, 2, [
		[l1_hold_p, l1_hold_q],
		[l1_rob, []],
	], "WON")
	_expect("L1 duo can't do it in one loop (needs 3 people)", 0, 2, [
		[l1_hold_p, l1_rob],
	], "BRIEFING")
	_expect("L1 solo: three loops, two ghosts", 0, 1, [
		[l1_hold_p], [l1_hold_q], [l1_rob],
	], "WON")
	var no_crack := l1_rob.filter(func(st): return not (st is Dictionary and st.has("crack")))
	_expect("L1 the safe must be cracked first (E alone does nothing)", 0, 2, [
		[l1_hold_p, l1_hold_q], [no_crack, []],
	], "BRIEFING")
	_expect("L1 taking the loot and dawdling: police bust you", 0, 2, [
		[l1_hold_p, l1_hold_q], [[V(2, 9), V(18, 9), V(18, 5), V(19, 5), {"crack": 1}, {"use": 1}], []],
	], "BUSTED")
	_check_weight()

	# ---- Level 2: button (timed gap door), plate (vault laser), key, loot.
	var l2_a1 := [V(13, 2), {"use": 1}, V(13, 6), {"throw": V(0, 1)}, V(27, 6), {"until": 10.0}, {"use": 1}]
	var l2_b1 := [V(2, 6), {"until": 10.05}, V(2, 10), V(10, 10), V(10, 14)]
	var l2_a2 := [V(2, 6), {"until": 10.05}, V(2, 10), V(13, 10), V(13, 12), {"use": 1}, V(13, 11), V(24, 11),
		{"use": 1}, V(24, 13), V(24, 14), V(27, 14), {"crack": 1}, {"use": 1}, V(24, 14), V(24, 11), V(3, 11), V(3, 14)]
	_expect("L2 duo: button + plate, then rob", 1, 2, [[l2_a1, l2_b1], [l2_a2, []]], "WON")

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

	# ---- 3 and 4 live players
	_expect("L3 trio: lever + plates + robber, all live in one loop", 2, 3, [[l3_a1, l3_b1, l3_rob]], "WON")
	var c1 := [V(4, 3), V(4, 6), {"ping": 1}]
	var d1 := [V(4, 6), V(3, 14)]
	_expect("L3 quad: A+B hold, C+D scout; then C robs past 3 ghosts", 2, 4, [
		[l3_a1, l3_b1, c1, d1], [[], [], l3_rob, [V(4, 9), {"ping": 1}, V(4, 2)]],
	], "WON")
	_expect("L1 quad: hold, hold, rob, idle: one loop is enough with 4", 0, 4, [[l1_hold_p, l1_hold_q, l1_rob, []]], "WON")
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
	if got == want:
		print("PASS  %s  (%s, %s)" % [name, got, game.last_event])
	else:
		failures += 1
		print("FAIL  %s: wanted %s, got %s\n      %s\n      last event: %s" % [
			name, want, got, game.message.replace("\n", " "), game.last_event])


## Bot input: looks east (yaw 0) so forward = +x and strafe-right = +y on the map.
## Bots sprint unless the plan says {"walk": true}, and brake early so momentum
## doesn't carry them past a waypoint.
func bot_frame(plan: Array, st: Dictionary, a: Actor) -> int:
	var run: bool = not st.get("walk", false)
	var input: int = Actor.encode(0, 0, 0, false, false, false)
	if st["step"] >= plan.size():
		return input
	var s = plan[st["step"]]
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
		input = Actor.encode(0, 0, 0, false, false, true)
		st["step"] += 1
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
	return input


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
