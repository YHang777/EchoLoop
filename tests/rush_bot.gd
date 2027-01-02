extends SceneTree
## Plays a round of the Rush greedily (rush.gd, docs/TAKE_IT_BACK.md): nearest loot, then the van;
## shoves a guard in reach, rewinds when one is about to catch it, frees friends from the cell.
## Prints how each round went. For tuning the numbers.  Args: crew=N building=B dumb (no rewind)

var game


func _initialize() -> void:
	game = load("res://scripts/game.gd").new()
	game.test_mode = true
	root.add_child(game)
	process_frame.connect(_go, CONNECT_ONE_SHOT)


static func arg(k: String, d: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return int(a.get_slice("=", 1))
	return d


func _go() -> void:
	await process_frame
	game.prog.persist = false
	var dumb := "dumb" in OS.get_cmdline_user_args()
	for sd in range(1, 5):
		game.set_players(arg("crew", 1))
		game.run_cmd("level", Rush.JOB | ((arg("building", 0) << Rush.SEED_BITS | sd) << 8))
		game.rush_pick = ""
		game.start_turn()
		var lv: Level = game.level
		var rew := 0
		var marks: Array = []
		while game.state_name() == "PLAYING" and lv.tick < 60 * 600:
			var fs: Array = game.lives.map(func(a): return bot(game, lv, a, not dumb))
			for f in fs:
				rew = game.lives[0].rewinds
			game.sim_tick(fs)
			if lv.tick % 1800 == 0:
				marks.append("%d/%d" % [lv.haul, Rush.level_of(lv)])
		var left := 0
		for it in lv.items:
			if not it["gone"]:
				left += Rush.value(it["kind"])
		print("seed %d %s: %s, $%d of $%d in %d s, level %d, caught %s, rewound %d, $%d left | each 30 s: %s" % [sd, "/".join(game.lives.map(func(a): return a.power)),
			game.state_name(), lv.haul, lv.def["target"], lv.tick / 60, Rush.level_of(lv), game.lives.map(func(a): return a.caught), rew, left, " ".join(marks)])
	quit()


static func bot(game, lv: Level, a: Actor, back := true) -> int:
	if a.down > 0:
		return Actor.NEUTRAL
	if a.jailed:
		return Actor.NEUTRAL | Actor.USE_HELD
	if a.grab_t > 0:
		return Actor.NEUTRAL | (Actor.CRACK if back and a.grab_t < 30 else 0)
	for g in lv.guards:
		var t: Vector2 = g["pos"] - a.position
		if int(g["sleep_t"]) > 0 or a.safe > 0 or t.length() > 60.0 or not lv._reach(a.position, g["pos"]):
			continue
		if a.held == null and a.shove_cd == 0 and t.length() < 50.0:      # a guard in reach: a shove
			return Actor.encode(0, 0, Actor.yaw_to_q(t.angle()), false, true, false)
	var goal := Vector2.INF
	var use := false
	for o in lv._actors:      # a guard player in sight: a shove, or back to the van, where none may come
		if not o.cop or o.down > 0 or a.safe > 0:
			continue
		var away: float = a.position.distance_to(o.position)
		if away < 46.0 and a.shove_cd == 0 and a.held == null and o.safe == 0 and lv._reach(a.position, o.position):
			return Actor.encode(0, 0, Actor.yaw_to_q((o.position - a.position).angle()), false, true, false)
		if away < (6.0 if Rush.loaded(a) else 2.5) * Level.TILE and lv._clear_line(a.position, o.position) and not Rush.at_van(lv, a) and a.van_t < 300:
			goal = Rush.nearest_exit(lv, a.position)
	for o in lv._actors if goal == Vector2.INF else []:      # a friend in the cell comes first
		if o.jailed and not a.held and a.pocket.size() < Rush.pocket_max(a):
			goal = Level.center(Vector2i(lv.def["jail"][0], lv.def["jail"][1] + 1))
			use = a.position.distance_to(Rush.cell_at(lv)) < 50.0
	if a.bin >= 0:      # (out again once nobody is near)
		var near: bool = lv.guards.any(func(g): return int(g["sleep_t"]) == 0 and (g["pos"] as Vector2).distance_to(a.position) < 7.0 * Level.TILE) \
			or lv._actors.any(func(o): return o.cop and o.position.distance_to(a.position) < 7.0 * Level.TILE)
		return Actor.NEUTRAL | (Actor.INTERACT if not near and lv.tick % 6 == 0 else 0)
	if RushHeist.on(lv) and a.safe == 0:      # (a guard coming this way: round the corner, before anything else)
		for g in lv.guards:
			var gd: Vector2 = a.position - g["pos"]
			if int(g["sleep_t"]) == 0 and gd.length() < 7.0 * Level.TILE and lv._clear_line(a.position, g["pos"]) \
					and (int(g["hunt"]) >= 0 or (g["dir"] as Vector2).dot(gd) > 0.0):
				goal = _away(lv, a, g["pos"])
				use = false
				if a.held == null and RushHeist.bin_near(lv, a) >= 0:
					return Actor.NEUTRAL | (Actor.INTERACT if lv.tick % 6 == 0 else 0)
				if a.held == null:
					for i in (lv.def["bins"] as Array).size():
						var b := RushHeist.bin_at(lv, i)
						if b.distance_to(a.position) < 6.0 * Level.TILE and b.distance_to(a.position) < b.distance_to(g["pos"]):
							goal = b
	if goal == Vector2.INF and RushHeist.on(lv):
		var h := _heist(lv, a)
		if h[0] != Vector2.INF:
			goal = h[0]
			use = h[1]
	if goal == Vector2.INF and (a.held != null or a.pocket.size() >= Rush.pocket_max(a)):
		goal = Rush.nearest_exit(lv, a.position)
	elif goal == Vector2.INF:
		var best := INF
		var dist := _flood(lv, Level.cell_of(a.position))
		for it in lv.items:
			if it["gone"] or it["carrier"] != null or not it["kind"] in ["gem", "gold", "loot"]:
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
		if goal == Vector2.INF and Rush.loaded(a):
			goal = Rush.nearest_exit(lv, a.position)
		if goal == Vector2.INF:      # nothing left in reach: a plate opens more
			for p in lv.plates:
				if dist.has(p["cell"]) and not lv.latched.get(p["ch"], false):
					goal = Level.center(p["cell"])
	if goal == Vector2.INF:
		goal = Rush.nearest_exit(lv, a.position)
	var next := _next(lv, Level.cell_of(a.position), Level.cell_of(goal))      # (one cell at a time: doorways)
	var to: Vector2 = goal if next == Level.cell_of(goal) else Level.center(next)
	var f := Actor.encode(1 if a.position.distance_to(to) > 6.0 else 0, 0, Actor.yaw_to_q((to - a.position).angle()), use and lv.tick % 6 == 0, false, false, true)
	return f | (Actor.USE_HELD if use else 0)


## The nearest cell the guard can't see, further from him than from me.
static func _away(lv: Level, a: Actor, from: Vector2) -> Vector2:
	var d := _flood(lv, Level.cell_of(a.position))
	for c in d:      # (nearest first)
		if d[c] > 2 and not lv._clear_line(from, Level.center(c)) and Level.center(c).distance_to(from) > d[c] * Level.TILE * 0.8:
			return Level.center(c)
	return Rush.nearest_exit(lv, a.position)


## A heist: a key to the nearest locked room, the drill kept running by the first thief with free hands.
static func _heist(lv: Level, a: Actor) -> Array:
	var shut: Array = lv.locks.filter(func(l): return not l["open"])
	if a.held != null and a.held["kind"] == "key" and not shut.is_empty():
		var d := _flood(lv, Level.cell_of(a.position))
		var best := Vector2.INF
		var n := INF
		for l in shut:
			for dir in VaultEntry.DIRS:
				var c: Vector2i = l["cell"] + dir
				if d.has(c) and d[c] < n:
					n = d[c]
					best = Level.center(c)
		return [best, a.position.distance_to(best) < 20.0]
	if a.held != null or not a.pocket.is_empty():
		return [Vector2.INF, false]
	if RushStatue.on(lv):
		var free: Array = lv._actors.filter(func(o): return not o.cop and not o.jailed and o.held == null and o.pocket.is_empty())
		if a in free.slice(0, 2) and not lv.rush_statue["gone"]:
			if not RushStatue.open(lv):
				return [RushHeist.drill_at(lv) + Vector2(Level.TILE, 0), RushHeist.at_drill(lv, a)]
			if RushStatue.holds(lv, a):
				return [Rush.nearest_exit(lv, a.position), true]
			return [lv.rush_statue["pos"], RushStatue.near(lv, a)]
	elif not RushHeist.vault_open(lv) and not lv.rush_drill["on"]:
		var free: Array = lv._actors.filter(func(o): return not o.cop and not o.jailed and o.held == null and o.pocket.is_empty())
		var risky: bool = lv.guards.any(func(g): return int(g["sleep_t"]) == 0 and (g["pos"] as Vector2).distance_to(RushHeist.drill_at(lv)) < 5.0 * Level.TILE)
		if not free.is_empty() and free[0] == a and not risky:
			return [RushHeist.drill_at(lv) - Vector2(Level.TILE, 0), RushHeist.at_drill(lv, a)]
	if not shut.is_empty():
		var d := _flood(lv, Level.cell_of(a.position))
		for it in lv.items:
			if it["kind"] == "key" and not it["gone"] and it["carrier"] == null and d.has(Level.cell_of(it["pos"])) \
					and not lv._actors.any(func(o): return o != a and o.held != null and o.held["kind"] == "key"):
				return [it["pos"], a.position.distance_to(it["pos"]) < 30.0]
	return [Vector2.INF, false]


static func _flood(lv: Level, from: Vector2i) -> Dictionary:
	var out := {from: 1}
	var q: Array = [from]
	var i := 0
	while i < q.size():
		for d in VaultEntry.DIRS:
			var n: Vector2i = q[i] + d
			if not out.has(n) and lv.tile_at(n) == Level.FLOOR and not (lv._door_at.has(n) and not lv._door_at[n]["open"]) and not (lv._lock_at.has(n) and not lv._lock_at[n]["open"]):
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


## A guard player: after the nearest thief he can see, else to the last clue, else round the building.
static func cop(lv: Level, a: Actor) -> int:
	var goal := Vector2.INF
	var best := INF
	for t in lv._actors:
		if t.cop or t.jailed or t.safe > 0 or Rush.at_van(lv, t) or a.van_t > 300:
			continue
		var d: float = a.position.distance_to(t.position)
		if d < best and d < 12 * Level.TILE and lv._clear_line(a.position, t.position):
			best = d
			goal = t.position
	var f := 0
	if goal != Vector2.INF and a.ice_cd == 0 and best > 60.0:
		f = Actor.THROW
	if goal == Vector2.INF and not lv.rush_clues.is_empty() and a.van_t <= 300:
		goal = lv.rush_clues[-1]["pts"][0]
	if goal == Vector2.INF:
		var pts := [Vector2i(5, 6), Vector2i(25, 6), Vector2i(25, 12), Vector2i(7, 12)]
		if RushHeist.on(lv):
			pts = [Vector2i(12, 9), Vector2i(30, 9), Vector2i(31, 17), Vector2i(12, 17)]
			if lv.rush_drill["on"] and lv.tick % 1200 < 700:      # (he hears it)
				pts = [Vector2i(31, 13)]
		goal = Level.center(pts[(lv.tick / 300) % pts.size()])
		if RushHeist.on(lv) and lv.rush_drill["on"] and RushHeist.at_drill(lv, a):
			return Actor.NEUTRAL | Actor.USE_HELD
	var at := goal if lv._clear_line(a.position, goal) else Level.center(_next(lv, Level.cell_of(a.position), Level.cell_of(goal)))
	return f | Actor.encode(1 if a.position.distance_to(at) > 6.0 else 0, 0, Actor.yaw_to_q((at - a.position).angle()), false, false, false, true)
