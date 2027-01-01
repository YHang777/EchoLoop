extends SceneTree
## The Rush (rush.gd), headless: echoes earn exactly what their loop earned, loot is never counted
## twice, being flattened spills loot and costs the echo nothing extra, the same inputs give the
## same hashes, the drafted power stays with the echo, a run ends won or out of loops.
##   godot --headless --path . --script res://tests/rush_test.gd -- --no-save

const Bot := preload("res://tests/rush_bot.gd")
var fails := 0


func ok(c: bool, what: String) -> void:
	print(("ok    " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	_main.call_deferred()


## Walks `a` to a cell (waits at shut doors), then stands there.
func _to(lv: Level, a: Actor, c: Vector2i, use := false) -> int:
	var here := Level.cell_of(a.position)
	var n: Vector2i = Bot._next(lv, here, c)
	var at := Level.center(n)
	var far: bool = a.position.distance_to(at) > 6.0
	return Actor.encode(1 if far else 0, 0, Actor.yaw_to_q((at - a.position).angle()), use and lv.tick % 10 == 0, false, false, true) | (Actor.USE_HELD if use else 0)


## The new buildings can be planned the way they are meant: echoes on the plates, you behind them.
func _chain(game) -> void:
	# casino: echo 1 on the first plate, echo 2 on the second, you empty a safe in the vault
	game.run_cmd("level", Rush.JOB | ((2 << Rush.SEED_BITS | 1) << 8))
	var P := {}
	for p in game.level.plates:
		P[int(p["ch"])] = p["cell"]
	for n in 2:
		game.rush_pick = "sneak"
		game.start_turn()
		while game.state_name() == "PLAYING":
			game.sim_tick([_to(game.level, game.lives[0], P[n + 1])])
	game.rush_pick = "cracker"
	game.start_turn()
	var lv: Level = game.level
	var out_at := -1
	for g in lv.guards:
		g["sleep_t"] = 99999      # (this is about the doors)
	while game.state_name() == "PLAYING":
		var me: Actor = game.lives[0]
		var f: int
		if me.held == null and not lv.doors.filter(func(d): return d["chs"][0] < 90).all(func(d): return d["open"]):
			f = _to(lv, me, Vector2i(17, 3))      # (go up to the door while the echoes get there)
		elif me.held == null:
			f = _to(lv, me, Vector2i(25, 1), me.position.distance_to(Level.center(Vector2i(25, 1))) < 40.0)
		else:
			f = _to(lv, me, Vector2i(1, 8))
		game.sim_tick([f])
		if lv.haul >= 1000 and out_at < 0:
			out_at = lv.tick
	ok(out_at > 0, "casino: two echoes on the plates let you carry out a safe of the vault (by %d s)" % (out_at / 60))
	# museum: one echo on the plate, you leave by the back door
	game.run_cmd("level", Rush.JOB | ((1 << Rush.SEED_BITS | 1) << 8))
	game.rush_pick = "sneak"
	game.start_turn()
	while game.state_name() == "PLAYING":
		game.sim_tick([_to(game.level, game.lives[0], game.level.plates[0]["cell"])])
	game.rush_pick = "cracker"
	game.start_turn()
	lv = game.level
	out_at = -1
	while game.state_name() == "PLAYING":
		var me: Actor = game.lives[0]
		f_to(game, lv, me)
		if lv.haul >= 1000 and out_at < 0:
			out_at = lv.tick
			ok(me.position.x > Level.center(Vector2i(26, 0)).x, "museum: the loot went out by the back door")
	ok(out_at > 0, "museum: an echo on the plate opens the back door (out by %d s)" % (out_at / 60))


func f_to(game, lv: Level, me: Actor) -> void:
	var safe := Vector2i(23, 1)
	if me.held == null:
		game.sim_tick([_to(lv, me, safe, me.position.distance_to(Level.center(safe)) < 40.0)])
	else:
		game.sim_tick([_to(lv, me, Vector2i(28, 3))])


func _run(game, sd: int, loops: int) -> Dictionary:
	var out := {"hash": [], "earned": [], "down": 0}
	game.set_players(1)
	game.run_cmd("level", Rush.JOB | (sd << 8))
	for n in loops:
		if game.state_name() != "BRIEFING":
			break
		var taken: Array = game.recordings.map(func(r): return r["power"])
		game.rush_pick = Rush.offer(sd, game.loop_no, taken)[0]
		var pick: String = game.rush_pick
		game.start_turn()
		var lv: Level = game.level
		var h := 0
		var bad := 0
		var drift := 0.0
		var fell := -9999     # the tick of the last tumble
		var gap := 9999
		var by := {}          # (the level is reset when the loop ends: read it just before)
		var haul := 0
		var carried := 0
		while game.state_name() == "PLAYING":
			var me: Actor = game.lives[0]
			if me.down > 0 and (me.held != null or not me.pocket.is_empty()):
				bad += 1
			if me.down == Rush.DOWN:
				out["down"] += 1
				gap = mini(gap, lv.tick - fell)
				fell = lv.tick
				ok(me.pocket.is_empty() and me.held == null, "seed %d loop %d: flattened, loot spilled" % [sd, n + 1])
			if lv.tick % 300 == 0:
				h = hash([h, lv.haul, me.position, game.ghosts.map(func(g): return g.position), lv.guards.map(func(g): return g["pos"])])
			by = lv.rush_by.duplicate()
			haul = lv.haul
			carried = 0
			for it in lv.items:
				if it["gone"]:
					carried += Rush.value(it["kind"])
			for g in game.ghosts:
				var rp: PackedVector2Array = game.recordings[int(g.tag.substr(1)) - 1]["path"]
				if lv.tick > 0 and lv.tick <= rp.size():
					drift = maxf(drift, g.position.distance_to(rp[lv.tick - 1]))
			game.sim_tick([Bot.bot(game, lv, me)])
		out["hash"].append(h)
		ok(drift < 1.0, "seed %d loop %d: echoes keep to their routes (%.1f px off at most)" % [sd, n + 1, drift])
		ok(gap >= Rush.DOWN + Rush.SAFE, "seed %d loop %d: time to get away between two tumbles (%d ticks at least)" % [sd, n + 1, gap])
		ok(bad == 0, "seed %d loop %d: nothing in the hands while flat (%d ticks)" % [sd, n + 1, bad])
		var sum := 0
		for k in by:
			sum += int(by[k])
		ok(sum > 0 and sum <= carried and haul >= sum, "seed %d loop %d: $%d banked, $%d gone from the building" % [sd, n + 1, sum, carried])
		for r in game.recordings:
			if int(r["loop"]) == n + 1:
				ok(r["power"] == pick, "its echo keeps the power %s" % pick)
			elif game.state_name() != "WON":
				var e := int(by.get("A%d" % int(r["loop"]), 0))
				ok(e == int(r["earned"]), "seed %d loop %d: echo %d earns $%d again (%d)" % [sd, n + 1, r["loop"], r["earned"], e])
	out["state"] = game.state_name()
	return out


func _main() -> void:
	var game = load("res://scripts/game.gd").new()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	game.prog.persist = false
	var sets := {}
	for n in range(1, 6):
		var o := Rush.offer(7, n, ["bomber", "sneak"])
		ok(o.size() == 3 and not "bomber" in o and not "sneak" in o, "loop %d offers three fresh powers %s" % [n, o])
		sets[str(o)] = true
	ok(sets.size() > 1, "the cards change from loop to loop (%d hands)" % sets.size())
	var a := _run(game, 2, 5)
	ok(a["state"] in ["WON", "OUT_OF_TURNS"], "the run ends: %s" % a["state"])
	ok(a["down"] > 0, "guards flatten a careless robber")
	# paid once, a best haul kept, and leaving afterwards files no abandoned heist
	var pr = game.prog
	var paid: Dictionary = game.rush_ui.paid
	ok(pr.crew_fund == pr.START_FUND + paid["fund"] and paid["fund"] > 0 and pr.rep == paid["rep"], "the run pays the hideout: %s" % paid)
	ok(pr.rush_best.get("0|1", 0) == game.level.haul, "the best haul is kept: %s" % pr.rush_best)
	var fund: int = pr.crew_fund
	game.rush_ui.settle(a["state"] == "WON")
	ok(pr.crew_fund == fund, "the same run never pays twice")
	var b := _run(game, 2, 3)
	ok(pr.crew_fund == fund and pr.history.is_empty(), "leaving a Rush files no abandoned heist")
	ok(b["hash"] == a["hash"].slice(0, 3), "the same inputs play out the same twice")
	# a safe opens for everybody: 2.5 s of holding E, at once for a Safecracker
	for p in Rush.POWERS:
		game.run_cmd("level", Rush.JOB | (3 << 8))
		game.rush_pick = p
		game.start_turn()
		var lv: Level = game.level
		var safe: Dictionary = lv.items.filter(func(it): return it["locked"] and not it["gone"])[0]
		for g in lv.guards:
			g["sleep_t"] = 9999
		var t := 0
		while safe["locked"] and t < 400:
			game.lives[0].position = safe["pos"] + Vector2(0, 30)
			game.sim_tick([Actor.NEUTRAL | (0 if p == "cracker" else Actor.USE_HELD)])
			t += 1
		ok(t <= (3 if p == "cracker" else Rush.CRACK + 2), "%s opens the safe in %d ticks" % [p, t])
	# a gold bar thrown into the van counts; one left on the floor is free again next loop
	game.run_cmd("level", Rush.JOB | (3 << 8))
	game.rush_pick = "sneak"
	game.start_turn()
	var lv: Level = game.level
	var me: Actor = game.lives[0]
	var bars: Array = lv.items.filter(func(it): return it["kind"] == "gold")
	for k in 2:
		me.held = bars[k]
		bars[k]["carrier"] = me
		lv._took(me, bars[k])
		me.position = Level.center(Vector2i(4 if k == 0 else 20, 7))
		me.facing = Vector2.LEFT
		game.sim_tick([Actor.encode(0, 0, Actor.yaw_to_q(PI), false, true, false)])
		for i in 60:
			game.sim_tick([Actor.NEUTRAL])
	ok(lv.haul == 400, "a bar thrown into the van counts: $%d" % lv.haul)
	while game.state_name() == "PLAYING":
		game.sim_tick([Actor.NEUTRAL])
	ok((game.recordings[0]["took"] as Array).size() == 1, "the bar left on the floor is free next loop")
	game.run_cmd("undo", 0)
	ok(game.recordings.is_empty() and game.loop_no == 1 and game.rush_ui.redo_left == 0, "one loop can be played again")
	_chain(game)
	print("rush_test: %d failures" % fails)
	quit(1 if fails else 0)
