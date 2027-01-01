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
		var by := {}          # (the level is reset when the loop ends: read it just before)
		var haul := 0
		var carried := 0
		while game.state_name() == "PLAYING":
			var me: Actor = game.lives[0]
			if me.down > 0 and (me.held != null or not me.pocket.is_empty()):
				bad += 1
			if me.down == Rush.DOWN:
				out["down"] += 1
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
	var b := _run(game, 2, 3)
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
	print("rush_test: %d failures" % fails)
	quit(1 if fails else 0)
