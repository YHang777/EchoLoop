extends SceneTree
## Plays the Rush greedily: every body heads for the nearest free loot, then the van. Prints what
## each loop earns, and checks that echoes repeat themselves exactly. For tuning rush.gd's numbers.

var game
var plan := {}


func _initialize() -> void:
	game = load("res://scripts/game.gd").new()
	game.test_mode = true
	root.add_child(game)
	process_frame.connect(_go, CONNECT_ONE_SHOT)


func _go() -> void:
	await process_frame
	game.prog.persist = false
	var crew := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("crew="):
			crew = int(a.get_slice("=", 1))
	var b := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("building="):
			b = int(a.get_slice("=", 1)) << Rush.SEED_BITS
	for sd in [b + 1, b + 2] if crew == 1 else [b + 1]:
		game.set_players(crew)
		game.run_cmd("level", Rush.JOB | (sd << 8))
		while game.state_name() == "BRIEFING":
			game.rush_pick = ""
			game.start_turn()
			var lv: Level = game.level
			var knocks := 0
			var powers := "/".join(game.lives.map(func(a): return a.power))
			while game.state_name() == "PLAYING":
				var me: Actor = game.lives[0]
				var n: int = game.loop_no
				if me.down == Rush.DOWN:
					knocks += 1
				var hauled := lv.haul
				var by: Dictionary = lv.rush_by.duplicate()
				game.sim_tick(game.lives.map(func(a): return bot(game, lv, a)))
				if game.state_name() != "PLAYING":
					for r in game.recordings:
						if int(r["loop"]) < n and int(by.get(r["player"] + str(r["loop"]), 0)) != int(r["earned"]) and game.state_name() != "WON":
							print("  ECHO OFF: %s%d earned %d, its echo %d" % [r["player"], r["loop"], r["earned"], by.get(r["player"] + str(r["loop"]), 0)])
					print("seed %d loop %d %s: %d by %s, flattened %d times, %s" % [sd, n, powers, maxi(hauled, lv.haul), by, knocks, game.state_name()])
	quit()


static func bot(game, lv: Level, a: Actor) -> int:
	if a.down > 0:
		return Actor.NEUTRAL
	for g in lv.guards:      # a guard in reach: a shove
		var t: Vector2 = g["pos"] - a.position
		if a.held == null and a.shove_cd == 0 and int(g["sleep_t"]) == 0 and t.length() < 38.0 and lv._reach(a.position, g["pos"]):
			return Actor.encode(0, 0, Actor.yaw_to_q(t.angle()), false, true, false)
	var goal := Vector2.INF
	var use := false
	if a.held != null or a.pocket.size() >= Rush.pocket_max(a) or lv.tick > game.loop_ticks - 600 and Rush.loaded(a):
		goal = Rush.nearest_exit(lv, a.position)
	else:
		var best := INF
		var from := Level.cell_of(a.position)
		var dist := _flood(lv, from)
		for it in lv.items:
			if it["gone"] or it["carrier"] != null or not it["kind"] in ["gem", "gold", "loot"] or not Rush.free_for(lv, a, it):
				continue
			var c := Level.cell_of(it["pos"])
			if not dist.has(c):
				continue
			var d: float = dist[c] / float(Rush.value(it["kind"])) if it["kind"] != "gem" else dist[c] / 200.0
			if d < best:
				best = d
				goal = it["pos"]
		if goal != Vector2.INF and a.position.distance_to(goal) < 30.0:
			use = true
	if goal == Vector2.INF:
		goal = Rush.nearest_exit(lv, a.position)
	var r: Array = VaultEntry.route(lv, null, Level.cell_of(a.position), Level.cell_of(goal))
	var to: Vector2 = goal if r[0] == Level.cell_of(goal) else Level.center(r[0])
	# (one cell at a time: doorways)
	var next := _next(lv, Level.cell_of(a.position), Level.cell_of(goal))
	to = goal if next == Level.cell_of(goal) else Level.center(next)
	var f := Actor.encode(1 if a.position.distance_to(to) > 6.0 else 0, 0, Actor.yaw_to_q((to - a.position).angle()), use and lv.tick % 10 == 0, false, false, true)
	return f | (Actor.USE_HELD if use else 0)


static func _flood(lv: Level, from: Vector2i) -> Dictionary:
	var out := {from: 1}
	var q: Array = [from]
	var i := 0
	while i < q.size():
		for d in VaultEntry.DIRS:
			var n: Vector2i = q[i] + d
			if not out.has(n) and lv.tile_at(n) == Level.FLOOR and not (lv._door_at.has(n) and not lv._door_at[n]["open"]):
				out[n] = out[q[i]] + 1
				q.append(n)
		i += 1
	return out


static func _next(lv: Level, from: Vector2i, to: Vector2i) -> Vector2i:
	var d := _flood(lv, to)
	var best := from
	for dir in VaultEntry.DIRS:
		var n: Vector2i = from + dir
		if d.has(n) and d[n] < d.get(best, 9999):
			best = n
	return to if from == to else best
