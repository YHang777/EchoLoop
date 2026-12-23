extends SceneTree
## Stuck-in-wall / glitch fuzzer. Bots drive every heist (1-4), every seeded layout, dealt
## jobs of every difficulty (scripts/levelgen.gd) and crew sizes 1-4 with randomized and adversarial input: wall hugging, corner wedging,
## sprinting diagonally into corners, door camping while doors slam, vent climbs and
## leg-ups, carrying the crate / gold / loot, shoving, dropping and throwing items into
## walls, interacting at random moments. Several loops per attempt, so echoes replay
## their fuzz runs into a changed world (doors their past self relied on now closed).
## After EVERY tick it asserts, for every actor (live and echo):
##   - its position is finite and inside the map
##   - its collision box is not inside a solid cell (wall, closed door, lock, wheel hub)
##   - it can still move (at least one direction is free) and stands in the crew's region
## and for every guard: finite, on walkable floor, never stepped through a wall, never
## stuck (frozen while walking a route) or lost off-route forever. Resting / flying items
## and crates must never sit inside a wall or closed door.
## Then targeted scenarios: doors closing on actors at every offset, dead-man doors, spawn
## overlap, sprinting into every corner at many angles, huge shoves, item drops at walls,
## and a determinism check (the same fuzz twice gives the same world hash).
##
## Run (fast regression, ~1-2 min):
##   godot --headless --path . --script res://tests/fuzz_collision.gd -- --no-save
## Long soak (more ticks and seeds):
##   godot --headless --path . --script res://tests/fuzz_collision.gd -- --no-save --long

var game
var failures := 0
var checks := 0
var fails_by_kind := {}
var rng := RandomNumberGenerator.new()
var long_mode := false
var _region := {}            # cell -> true: the crew's connected floor (doors and locks count as passable)
var _guard_lost := {}        # guard index -> ticks spent off his patrol
var _guard_frozen := {}      # guard index -> ticks without moving while walking a route
var _ctx := ""
var _scenario := false       # targeted scenarios: no loop timer, no police (they stage their own world)
var _t_mark := 0
var bots                     # tests/run_tests.gd: the reference plans and their bot driver
var stats := {}              # what the fuzz bots actually did (timeline marks), to show coverage

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const DIAG := [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
enum { M_RANDOM, M_WALL, M_CORNER, M_DOOR, M_VENT, M_ITEM, M_CRATE, M_SHOVE, M_MECH, M_COUNT }


func _initialize() -> void:
	long_mode = "--long" in OS.get_cmdline_user_args()
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	bots = load("res://tests/run_tests.gd").new()
	bots.game = game
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	rng.seed = 20261215
	_t_mark = t0
	_scenario = true
	_spawn_tests()
	_door_tests()
	_corner_tests()
	_shove_tests()
	_drop_tests()
	_guard_return_test()
	_unstuck_test()
	_edge_tests()
	_scenario = false
	_lap("scenarios")
	_determinism_test()
	var ticks := 0
	var unstuck0 := Actor.unstuck_count
	# long: every layout x every crew size x 3 seeds, 3 long loops each. Fast (regression):
	# every layout once, the crew size cycling 1-4 through them, 3 short loops each.
	var loops := 3
	var per_loop := 1500 if long_mode else 300
	for h in 4:
		var combos := _variant_combos(h)
		for ci in combos.size():
			var crews: Array = [1, 2, 3, 4] if long_mode else [1 + (ci + h) % 4]
			for n in crews:
				var seeds: Array = [0, 7, 99] if long_mode else [ci * 13]
				for sd in seeds:
					ticks += _fuzz(h, n, combos[ci], sd, loops, per_loop)
					ticks += _fuzz_guided(h, n, combos[ci], sd + 1, per_loop)
	_lap("fuzz")
	# dealt jobs (scripts/levelgen.gd): every difficulty, two crew sizes (long: all four and
	# three seeds), the same fuzz bots and per-tick checks on the generated maps
	for t in LevelGen.TIER_COUNT:
		var crews: Array = [1, 2, 3, 4] if long_mode else [1 + t % 4, 4 - t % 4]
		for n in crews:
			for gs in ([11, 222, 3333] if long_mode else [11 + t]):
				var full := LevelGen.deal(t, n, gs * 31 + t, false)
				ticks += _fuzz(LevelGen.JOB0 + t, n, {}, full, loops, per_loop)
	_lap("fuzz dealt jobs")
	if Actor.unstuck_count != unstuck0:
		_fail("unstuck safety net fired", "%d times during the fuzz (the sim put a body in a wall)" % (Actor.unstuck_count - unstuck0))
	var keys := stats.keys()
	keys.sort()
	print("STATS " + ", ".join(keys.map(func(k): return "%s %d" % [k, stats[k]])))
	print("FUZZ  %d fuzz ticks, %d checks, %.1f s" % [ticks, checks, (Time.get_ticks_msec() - t0) / 1000.0])
	for k in fails_by_kind:
		print("      %-28s %d" % [k, fails_by_kind[k]])
	print("FUZZ COLLISION PASSED" if failures == 0 else "FUZZ COLLISION: %d FAILURE(S)" % failures)
	bots.free()
	quit(0 if failures == 0 else 1)


# ---------------------------------------------------------------- helpers

func _variant_combos(h: int) -> Array:
	var vs: Dictionary = game.levels[h].get("variants", {})
	var out: Array = [{}]
	for key in vs:
		var nxt: Array = []
		for c in out:
			for i in (vs[key] as Array).size():
				var d: Dictionary = c.duplicate()
				d[key] = i
				nxt.append(d)
		out = nxt
	return out


func _load(h: int, n: int, force: Dictionary, sd: int) -> void:
	game.level_seed = sd
	game.variant_override = force
	game.set_players(n)
	game.load_level(h)
	game.start_turn()
	_build_region()
	_flow.clear()
	_guard_lost.clear()
	_guard_frozen.clear()


func _lap(what: String) -> void:
	var now := Time.get_ticks_msec()
	print("TIME  %s %.1f s" % [what, (now - _t_mark) / 1000.0])
	_t_mark = now


func _fail(kind: String, info: String) -> void:
	failures += 1
	fails_by_kind[kind] = int(fails_by_kind.get(kind, 0)) + 1
	if int(fails_by_kind[kind]) <= 6:
		print("FAIL  [%s] %s  (%s, tick %d)" % [kind, info, _ctx, game.tick])


func _ok(name: String, cond: bool, info := "") -> void:
	checks += 1
	if cond:
		print("PASS  %s" % name)
	else:
		_fail("scenario", "%s %s" % [name, info])


func _walk_cell(lv: Level, c: Vector2i) -> bool:
	return lv.tile_at(c) == Level.FLOOR and not lv._solid.has(c)


func _build_region() -> void:
	var lv: Level = game.level
	_region = {}
	var start := Level.cell_of(lv.spawns["A"])
	var q: Array = [start]
	_region[start] = true
	var qi := 0
	while qi < q.size():
		var c: Vector2i = q[qi]
		qi += 1
		for d in DIRS:
			var nb: Vector2i = c + d
			if not _region.has(nb) and _walk_cell(lv, nb):
				_region[nb] = true
				q.append(nb)
	for v in lv.vents:     # the vent's far side (the crawl space) belongs to the crew too
		var to: Vector2i = v["to"]
		if not _region.has(to):
			q = [to]
			_region[to] = true
			qi = 0
			while qi < q.size():
				var c: Vector2i = q[qi]
				qi += 1
				for d in DIRS:
					var nb: Vector2i = c + d
					if not _region.has(nb) and _walk_cell(lv, nb):
						_region[nb] = true
						q.append(nb)


func _finite(v: Vector2) -> bool:
	return is_finite(v.x) and is_finite(v.y)


## The per-tick invariants (see the header).
func _check_world() -> void:
	var lv: Level = game.level
	checks += 1
	for a in game.ghosts + game.lives:
		var p: Vector2 = a.position
		if not _finite(p):
			_fail("actor not finite", "%s at %s" % [a.tag, p])
			continue
		if p.x < 0 or p.y < 0 or p.x > lv.w * Level.TILE or p.y > lv.h * Level.TILE:
			_fail("actor off the map", "%s at %s" % [a.tag, p])
			continue
		if lv.blocks_actor(a.rect_at(p)):
			_fail("actor inside solid", "%s at %s cell %s vel %s push %s climb %d" % [a.tag, p, a.cell(), a.vel, a.push, a.climb])
			continue
		var free := false
		for d in DIRS:
			if not lv.blocks_actor(a.rect_at(p + Vector2(d))):
				free = true
				break
		if not free:
			_fail("actor boxed in", "%s at %s" % [a.tag, p])
		if not _region.has(a.cell()):
			_fail("actor outside crew region", "%s at %s cell %s" % [a.tag, p, a.cell()])
	for gi in lv.guards.size():
		var g: Dictionary = lv.guards[gi]
		var gp: Vector2 = g["pos"]
		if not _finite(gp):
			_fail("guard not finite", "guard %d" % gi)
			continue
		var gc := Level.cell_of(gp)
		if lv.tile_at(gc) != Level.FLOOR or lv._closed(gc):
			_fail("guard inside solid", "guard %d at %s cell %s state %s" % [gi, gp, gc, Level.G_NAMES[g["state"]]])
		var pv: Vector2 = g.get("prev", gp)
		var steps := int(pv.distance_to(gp) / 2.0) + 1
		for i in range(1, steps + 1):
			var c := Level.cell_of(pv.lerp(gp, float(i) / steps))
			if lv.tile_at(c) != Level.FLOOR:
				_fail("guard walked through wall", "guard %d %s -> %s state %s" % [gi, pv, gp, Level.G_NAMES[g["state"]]])
				break
		var st: int = g["state"]
		if st == Level.G_PATROL or st == Level.G_TALK:
			_guard_lost[gi] = 0
		else:
			_guard_lost[gi] = int(_guard_lost.get(gi, 0)) + 1
			if int(_guard_lost[gi]) == 60 * 60:
				_fail("guard lost off-route", "guard %d state %s for 60 s at %s" % [gi, Level.G_NAMES[st], gp])
		if (st == Level.G_INVESTIGATE or st == Level.G_RETURN) and pv == gp:
			_guard_frozen[gi] = int(_guard_frozen.get(gi, 0)) + 1
			if int(_guard_frozen[gi]) == 30:
				_fail("guard frozen on route", "guard %d state %s at %s" % [gi, Level.G_NAMES[st], gp])
		else:
			_guard_frozen[gi] = 0
	for it in lv.items:
		if it["gone"] or it["carrier"] != null:
			continue
		if not _finite(it["pos"]):
			_fail("item not finite", it["kind"])
		elif lv.blocks_item(Level.cell_of(it["pos"])):
			_fail("item inside solid", "%s at %s (fly %.1f)" % [it["kind"], it["pos"], it["fly"]])
	for cr in lv.crates:
		if not cr["gone"] and lv.blocks_item(Level.cell_of(cr["pos"])):
			_fail("crate inside solid", "crate at %s carried %s" % [cr["pos"], cr["ca"] != null])


## One tick of the live game with these inputs, then the invariants.
func _tick(inputs: Array) -> void:
	if _scenario:
		game.loop_ticks = 1 << 30
		if game.level.police_ticks > 0:
			game.level.police_ticks = -1
	game.sim_tick(inputs)
	if _scenario and not game.is_playing():
		game.state = game.State.PLAYING     # (won / cuffed out: the scenario keeps its staged world)
	_check_world()


# ---------------------------------------------------------------- bot brains

## Next cell on a shortest 4-neighbour route over floor (doors / locks passable) from
## `from` to `to`. One BFS out of `to` per target, cached for the attempt.
var _flow := {}


func _next_cell(lv: Level, from: Vector2i, to: Vector2i) -> Vector2i:
	if from == to:
		return to
	if not _flow.has(to):
		var nxt := {to: to}
		var q: Array = [to]
		var qi := 0
		while qi < q.size():
			var c: Vector2i = q[qi]
			qi += 1
			for d in DIRS:
				var nb: Vector2i = c + d
				if nxt.has(nb) or not _walk_cell(lv, nb):
					continue
				nxt[nb] = c
				q.append(nb)
		_flow[to] = nxt
	return _flow[to].get(from, to)


## Input that walks in world direction `d` while looking at yaw `yaw_q` (analog axes).
func _dir_input(d: Vector2, yaw_q: int, sprint: bool) -> int:
	if d.length() < 0.001:
		return Actor.encode_axes(0, 0, yaw_q, false, false, false)
	d = d.normalized()
	var facing := Vector2.from_angle(Actor.q_to_yaw(yaw_q))
	var right := facing.rotated(PI / 2.0)
	return Actor.encode_axes(roundi(d.dot(facing) * Actor.AXIS), roundi(d.dot(right) * Actor.AXIS), yaw_q, false, false, false, sprint)


func _new_brain(seat: int) -> Dictionary:
	return {"mode": seat % M_COUNT, "t": 0, "target": Vector2i.ZERO, "phase": 0, "f": Actor.NEUTRAL, "yaw": rng.randi() % 1024,
		"dir": Vector2.ZERO}


func _pick_target(lv: Level, b: Dictionary, a: Actor) -> void:
	var cells: Array = []
	match int(b["mode"]):
		M_WALL:
			for c in _region:
				for d in DIRS:
					if lv.tile_at(c + d) != Level.FLOOR or lv._closed(c + d):
						cells.append([c, Vector2(d)])
						break
		M_CORNER:
			for c in _region:
				for dg in DIAG:
					var bx := lv.tile_at(c + Vector2i(dg.x, 0)) != Level.FLOOR
					var by := lv.tile_at(c + Vector2i(0, dg.y)) != Level.FLOOR
					var bd := lv.tile_at(c + dg) != Level.FLOOR
					if (bx and by) or (bd and not bx and not by):   # inside corner, or the tip of an outside corner
						cells.append([c, Vector2(dg)])
		M_DOOR:
			for dr in lv.doors:
				cells.append([dr["cell"], Vector2.ZERO])
			for lk in lv.locks:
				cells.append([lk["cell"], Vector2.ZERO])
			for dm in lv.deadmen:
				cells.append([dm["cell"], Vector2.ZERO])
		M_VENT:
			for v in lv.vents:
				cells.append([v["front"], Vector2(v["dir"])])
		M_ITEM:
			for it in lv.items:
				if not it["gone"] and it["kind"] != "coin":
					cells.append([Level.cell_of(it["pos"]), Vector2.ZERO])
		M_CRATE:
			for cr in lv.crates:
				var cc := Level.cell_of(cr["pos"])
				for d in DIRS:
					if _region.has(cc + d):
						cells.append([cc + d, -Vector2(d)])
		M_SHOVE:
			var all: Array = game.ghosts + game.lives
			var o: Actor = all[rng.randi() % all.size()]
			cells.append([o.cell(), Vector2.ZERO])
		M_MECH:
			for p in lv.plates:
				cells.append([p["cell"], Vector2.ZERO])
			for bt in lv.buttons:
				for d in lv.mounted.get(bt["cell"], [Vector2i.ZERO]):
					cells.append([bt["cell"] + d, -Vector2(d)])
			for l in lv.levers:
				cells.append([l["cell"], Vector2.ZERO])
			for wh in lv.wheels:
				for sc in wh["spokes"]:
					cells.append([sc, Vector2.ZERO])
			for dm in lv.deadmen:
				cells.append([dm["cell"], Vector2.ZERO])
	cells = cells.filter(func(e): return _region.has(e[0]))
	if cells.is_empty():
		b["mode"] = M_RANDOM
		return
	var e: Array = cells[rng.randi() % cells.size()]
	b["target"] = e[0]
	b["dir"] = e[1]
	b["phase"] = 0


func _brain_input(lv: Level, b: Dictionary, a: Actor) -> int:
	b["t"] = int(b["t"]) - 1
	if int(b["t"]) <= 0:
		if rng.randf() < 0.3:
			b["mode"] = rng.randi() % M_COUNT
		b["t"] = rng.randi_range(120, 600)
		b["yaw"] = rng.randi() % 1024
		_pick_target(lv, b, a)
	var mode: int = b["mode"]
	if mode == M_RANDOM:
		if rng.randf() < 0.08:
			var f := Actor.encode_axes(rng.randi_range(-3, 3), rng.randi_range(-3, 3), rng.randi() % 1024, false, false, false,
				rng.randf() < 0.6)
			if rng.randf() < 0.3:
				f |= Actor.USE_HELD
			if rng.randf() < 0.06:
				f |= Actor.TABLET
			b["f"] = f
		var out: int = b["f"]
		if rng.randf() < 0.03:
			out |= Actor.INTERACT
		if rng.randf() < 0.015:
			out |= Actor.THROW
		if rng.randf() < 0.004:
			out |= Actor.digit_bits(rng.randi() % 10)
		return out
	var tgt: Vector2i = b["target"]
	var here := a.cell()
	var arrived := here == tgt and a.position.distance_to(Level.center(tgt)) < 9.0
	if int(b["phase"]) == 0 and not arrived:
		var nc := _next_cell(lv, here, tgt)
		var to := Level.center(nc) - a.position
		var f := _dir_input(to, b["yaw"], rng.randf() < 0.7)
		if rng.randf() < 0.02:
			b["yaw"] = rng.randi() % 1024
		if rng.randf() < 0.01:
			f |= Actor.INTERACT
		return f
	b["phase"] = 1
	var dir: Vector2 = b["dir"]
	match mode:
		M_WALL, M_CORNER:
			# shove into it: sprinting, at an angle, with the view yaw sweeping
			var jitter := Vector2.from_angle(rng.randf_range(-0.7, 0.7))
			var d := dir.rotated(jitter.angle()) if dir != Vector2.ZERO else Vector2.from_angle(rng.randf() * TAU)
			if rng.randf() < 0.05:
				b["yaw"] = (int(b["yaw"]) + rng.randi_range(-80, 80)) & 1023
			var f := _dir_input(d, b["yaw"], true)
			if rng.randf() < 0.02:
				f |= Actor.INTERACT if rng.randf() < 0.5 else Actor.THROW
			return f
		M_DOOR:
			# loiter in the doorway: step back and forth across the threshold, stop half-in
			var ph := int(b["t"]) % 50
			var axis := Vector2.RIGHT if lv.tile_at(tgt + Vector2i(0, 1)) == Level.WALL else Vector2.DOWN
			if ph < 12:
				return _dir_input(axis, b["yaw"], rng.randf() < 0.5)
			if ph < 25:
				return Actor.NEUTRAL
			if ph < 37:
				return _dir_input(-axis, b["yaw"], rng.randf() < 0.5)
			return Actor.NEUTRAL | (Actor.USE_HELD if rng.randf() < 0.5 else 0)
		M_VENT:
			var yq := Actor.yaw_to_q(dir.angle())
			if rng.randf() < 0.5:
				return Actor.encode_axes(0, 0, yq, false, false, false) | Actor.USE_HELD
			return Actor.encode_axes(0, 0, yq, rng.randf() < 0.2, false, false)
		M_ITEM:
			var ph2 := int(b["t"]) % 90
			if ph2 == 0:
				return Actor.encode_axes(0, 0, b["yaw"], true, false, false)
			if ph2 < 60:
				# carry it into a wall, then drop or throw it against the wall
				return _dir_input(Vector2.from_angle(Actor.q_to_yaw(b["yaw"])), b["yaw"], true)
			if ph2 == 60:
				return Actor.encode_axes(0, 0, b["yaw"], rng.randf() < 0.5, rng.randf() < 0.5, false)
			return Actor.NEUTRAL
		M_CRATE:
			var f := Actor.encode_axes(0, 0, Actor.yaw_to_q(dir.angle()), false, false, false) | Actor.USE_HELD
			if int(b["t"]) % 200 < 120:
				f = _dir_input(Vector2.from_angle(Actor.q_to_yaw(b["yaw"])), b["yaw"], true) | Actor.USE_HELD
			return f
		M_SHOVE:
			var all: Array = game.ghosts + game.lives
			var best: Actor = null
			for o in all:
				if o != a and (best == null or a.position.distance_to(o.position) < a.position.distance_to(best.position)):
					best = o
			if best == null:
				return Actor.NEUTRAL
			var to2 := best.position - a.position
			var yq2 := Actor.yaw_to_q(to2.angle()) if to2.length() > 0.5 else int(b["yaw"])
			return _dir_input(to2, yq2, true) | (Actor.THROW if rng.randf() < 0.1 else 0)
		M_MECH:
			var yq3 := Actor.yaw_to_q(dir.angle()) if dir != Vector2.ZERO else int(b["yaw"])
			var f := Actor.encode_axes(0, 0, yq3, rng.randf() < 0.05, false, false)
			if rng.randf() < 0.6:
				f |= Actor.USE_HELD
			if int(b["t"]) % 97 == 0:
				b["t"] = 1    # leave the plate: whatever it held slams shut
			return f
	return Actor.NEUTRAL


## Guided fuzz: the reference plan's holders play the early loops for real (their echoes
## hold the doors and plates open), then in the robbing loop the robber follows the plan up
## to a random moment (cracking, grabbing, carrying the loot...) and goes haywire from there,
## while everyone else fuzzes from the start. One more all-fuzz loop replays all of it.
func _fuzz_guided(h: int, n: int, force: Dictionary, sd: int, rob_ticks: int) -> int:
	_ctx = "guided H%d crew %d %s seed %d" % [h + 1, n, str(force), sd]
	_load(h, n, force, sd)
	var played := 0
	var ref: Array = bots.ref_plans(h, n)["loops"]
	var brains: Array = []
	for i in n:
		brains.append(_new_brain(i + 5))
	for li in ref.size() + 1:
		if game.state_name() != "PLAYING":
			break
		var plans: Array = ref[li] if li < ref.size() else []
		var last := li >= ref.size() - 1
		var sts: Array = []
		var switch_at: Array = []
		for i in n:
			sts.append({"step": 0})
			var has_plan: bool = i < plans.size() and not (plans[i] as Array).is_empty()
			switch_at.append((1 << 30) if has_plan and not last else (rng.randi_range(300, int(game.loop_ticks * 0.85)) if has_plan else 0))
		var cap := 0
		var limit: int = game.loop_ticks
		if last:
			limit = rob_ticks if li >= ref.size() else mini(game.loop_ticks, switch_at.max() + rob_ticks)
		while game.is_playing() and cap < limit:
			cap += 1
			var inputs: Array = []
			var all_done := true
			for i in n:
				var plan: Array = plans[i] if i < plans.size() else []
				if game.tick < int(switch_at[i]):
					inputs.append(bots.bot_frame(plan, sts[i], game.lives[i]))
					if int(sts[i]["step"]) < plan.size() or sts[i].has("path"):
						all_done = false
				else:
					inputs.append(_brain_input(game.level, brains[i], game.lives[i]))
			_tick(inputs)
			played += 1
			if not last and all_done:
				break
		_tally()
		if game.is_playing():
			game._end_loop()
		if game.state_name() != "BRIEFING":
			break
		game.start_turn()
		_build_region()
	return played


func _tally() -> void:
	for c in game.cur:
		for m in c["marks"]:
			var k := String(m["text"]).get_slice(":", 0)
			stats[k] = int(stats.get(k, 0)) + 1
	stats["loops"] = int(stats.get("loops", 0)) + 1
	stats["echo ticks"] = int(stats.get("echo ticks", 0)) + game.tick * game.ghosts.size()
	stats["cuffed"] = int(stats.get("cuffed", 0)) + game.caught_log.size()


## Fuzzes one attempt: `loops` loops of up to `per_loop` ticks each. Returns ticks played.
func _fuzz(h: int, n: int, force: Dictionary, sd: int, loops: int, per_loop: int) -> int:
	_ctx = "H%d crew %d %s seed %d" % [h + 1, n, str(force), sd]
	_load(h, n, force, sd)
	var played := 0
	var brains: Array = []
	for i in n:
		brains.append(_new_brain(i + h * 3 + sd))
	for li in loops:
		var cap := 0
		while game.is_playing() and cap < per_loop:
			cap += 1
			var inputs: Array = []
			for i in n:
				inputs.append(_brain_input(game.level, brains[i], game.lives[i]))
			_tick(inputs)
			played += 1
			if game.level.police_ticks > 0 and rng.randf() < 0.002:
				game.level.police_ticks = -1    # keep the run going past a bust now and then
		_tally()
		if game.is_playing():
			game._end_loop()
		if game.state_name() != "BRIEFING":
			game.load_level(h)    # won / busted / out of loops: a fresh attempt, same layout
		game.start_turn()
		_build_region()
	return played


# ---------------------------------------------------------------- targeted scenarios

func _spawn_tests() -> void:
	for h in 4:
		for n in [1, 2, 3, 4]:
			_ctx = "spawns H%d crew %d" % [h + 1, n]
			_load(h, n, {"vault": 0, "guards": 0, "cameras": 0}, 0)
			var lv: Level = game.level
			var ok := true
			var seen := {}
			for a in game.lives:
				if lv.blocks_actor(a.rect_at(a.position)) or not _region.has(a.cell()):
					ok = false
				seen[a.cell()] = true
			_ok("H%d crew %d: every spawn is free floor in the crew's region, one body per tile" % [h + 1, n],
				ok and seen.size() == n, str(seen.keys()))


## Doors closing on someone: an actor parked anywhere in a doorway keeps the door open,
## then walks out either side. Includes the dead-man door (tripped alarm, channel blocked).
func _door_tests() -> void:
	for h in 4:
		_ctx = "doors H%d" % (h + 1)
		_load(h, 4, {"vault": 0, "guards": 0, "cameras": 0}, 0)
		for c in game.level._door_at.keys():
			var bad := []
			for off in [-21.0, -15.0, -10.6, -6.0, 0.0, 6.0, 10.6, 15.0, 21.0]:
				for side in [1.0, -1.0]:
					_load(h, 4, {"vault": 0, "guards": 0, "cameras": 0}, 0)
					var lv: Level = game.level
					lv.guards.clear()
					lv.cams.clear()
					lv.lasers.clear()
					var dr: Dictionary = lv._door_at[c]
					var axis := Vector2.RIGHT if lv.tile_at(c + Vector2i(0, 1)) == Level.WALL else Vector2.DOWN
					dr["open"] = true      # open as if its plate were held...
					var me: Actor = game.lives[0]
					for a in game.lives:
						a.position = lv.spawns["A"]
						a.prev_position = a.position
					me.position = Level.center(c) + axis * off
					me.prev_position = me.position
					for t in 20:          # ...and released: nobody holds it now
						_tick([Actor.NEUTRAL, Actor.NEUTRAL, Actor.NEUTRAL, Actor.NEUTRAL])
					var inside: bool = me.overlaps_cell(c)
					if inside and not dr["open"]:
						bad.append("closed on %s" % off)
					var start := me.position
					for t in 45:
						_tick([_dir_input(axis * side, 0, true), Actor.NEUTRAL, Actor.NEUTRAL, Actor.NEUTRAL])
					# a body inside the doorway always gets out; one beside it may face a wall
					if inside and me.position.distance_to(start) < 4.0:
						bad.append("stuck %s %s" % [off, side])
			_ok("H%d door %s: never closes on an actor, who can always walk out" % [h + 1, c], bad.is_empty(), str(bad))
	# the dead-man door (H4 'D'): stand on the plate, stand in the door, the plate is left: tripped
	_ctx = "deadman"
	_load(3, 2, {"vault": 0, "guards": 0, "cameras": 0}, 0)
	var lv4: Level = game.level
	if not lv4.deadmen.is_empty():
		var dm: Dictionary = lv4.deadmen[0]
		var dd: Dictionary = {}
		for dr in lv4.doors:
			if int(dr["ch"]) == int(dm["ch"]):
				dd = dr
		var a: Actor = game.lives[0]
		var b: Actor = game.lives[1]
		a.position = Level.center(dm["cell"])
		b.position = Level.center(dd["cell"])
		dd["open"] = true     # (staged: B is already in the doorway the plate holds open)
		for t in 10:
			_tick([Actor.NEUTRAL, Actor.NEUTRAL])
		a.position = Level.center(dm["cell"]) + Vector2(-32, 0)
		for t in 30:
			_tick([Actor.NEUTRAL, Actor.NEUTRAL])
		_ok("H4 dead-man door: tripped while someone stands in it, stays open around them", dm["tripped"] and dd["open"])
		var start := b.position
		for t in 60:
			_tick([Actor.NEUTRAL, _dir_input(Vector2.LEFT, 0, true)])
		_ok("H4 dead-man door: ...who can walk out, and then it shuts", b.position.distance_to(start) > 20.0 and not dd["open"])


## Sprint diagonally into every inside corner at many angles: no tunnelling, no wedging.
func _corner_tests() -> void:
	for h in 4:
		_ctx = "corners H%d" % (h + 1)
		_load(h, 1, {"vault": 0, "guards": 0, "cameras": 0}, 0)
		var lv: Level = game.level
		lv.guards.clear()
		lv.cams.clear()
		lv.lasers.clear()
		var corners: Array = []
		for c in _region:
			for dg in DIAG:
				if lv.tile_at(c + Vector2i(dg.x, 0)) != Level.FLOOR and lv.tile_at(c + Vector2i(0, dg.y)) != Level.FLOOR:
					corners.append([c, Vector2(dg)])
				elif lv.tile_at(c + dg) != Level.FLOOR and lv.tile_at(c + Vector2i(dg.x, 0)) == Level.FLOOR \
						and lv.tile_at(c + Vector2i(0, dg.y)) == Level.FLOOR:
					corners.append([c, Vector2(dg)])   # the tip of an outside corner
		corners.shuffle()
		var a: Actor = game.lives[0]
		var n := 0
		var stuck := 0
		var budget := corners.size() if long_mode else mini(corners.size(), 60)
		for e in corners.slice(0, budget):
			for k in 6:
				a.position = Level.center(e[0])
				a.prev_position = a.position
				a.vel = Vector2.ZERO
				a.push = Vector2.ZERO
				var d: Vector2 = (e[1] as Vector2).rotated(rng.randf_range(-0.6, 0.6))
				var yq := rng.randi() % 1024
				for t in 40:
					_tick([_dir_input(d, yq, true)])
				# and back out the way it came
				var p0 := a.position
				for t in 30:
					_tick([_dir_input(-d, yq, true)])
				if a.position.distance_to(p0) < 3.0:
					stuck += 1
				n += 1
		_ok("H%d: sprinting into %d corners at random angles never tunnels or wedges" % [h + 1, n], stuck == 0, "stuck %d" % stuck)


## Huge shoves (and laser kickbacks) from random spots in random directions.
func _shove_tests() -> void:
	for h in 4:
		_ctx = "shoves H%d" % (h + 1)
		_load(h, 2, {"vault": 0, "guards": 0, "cameras": 0}, 0)
		var lv: Level = game.level
		lv.guards.clear()
		lv.cams.clear()
		var cells: Array = _region.keys().filter(func(c): return not lv._closed(c))   # (no staging inside a shut door)
		var a: Actor = game.lives[0]
		for k in (400 if long_mode else 120):
			var cc: Vector2 = Level.center(cells[rng.randi() % cells.size()])
			a.position = cc + Vector2(rng.randf_range(-10, 10), rng.randf_range(-10, 10))
			if lv.blocks_actor(a.rect_at(a.position)):
				a.position = cc
			a.prev_position = a.position
			a.push = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.0, 9.0)
			for t in 25:
				_tick([Actor.NEUTRAL, Actor.NEUTRAL])
		_ok("H%d: random shoves never push anyone into a wall" % (h + 1), true)


## Dropping or throwing what you carry while pressed against a wall or standing in a doorway.
func _drop_tests() -> void:
	for h in 4:
		_ctx = "drops H%d" % (h + 1)
		_load(h, 1, {"vault": 0, "guards": 0, "cameras": 0}, 0)
		var lv: Level = game.level
		lv.guards.clear()
		lv.cams.clear()
		lv.lasers.clear()
		var spots: Array = []
		for c in _region:
			if lv._lock_at.has(c):
				continue          # (a locked door: nowhere to stand)
			for d in DIRS:
				if lv.tile_at(c + d) != Level.FLOOR or lv._door_at.has(c + d) or lv._door_at.has(c):
					spots.append([c, Vector2(d)])
		spots.shuffle()
		var a: Actor = game.lives[0]
		var it: Dictionary = lv.items.filter(func(x): return x["kind"] != "coin")[0]
		var before := failures
		for e in spots.slice(0, 80 if not long_mode else 400):
			it["locked"] = false
			it["gone"] = false
			it["carrier"] = a
			it["fly"] = 0.0
			a.held = it
			if lv._door_at.has(e[0]):
				lv._door_at[e[0]]["open"] = true   # (staged: as if its plate were held as we walked in)
			a.position = Level.center(e[0])
			a.prev_position = a.position
			var d: Vector2 = e[1]
			for t in 25:   # flush against the wall (or into the doorway)
				_tick([_dir_input(d, Actor.yaw_to_q(d.angle()), true)])
			if a.held == null:
				continue
			var throw := rng.randf() < 0.5
			_tick([Actor.encode_axes(0, 0, Actor.yaw_to_q(d.angle()), not throw, throw, false)])
			for t in 40:   # step back out: a doorway shuts behind us, on whatever we left in it
				_tick([_dir_input(-d, Actor.yaw_to_q(d.angle()), false)])
			if a.held != null:
				a.held["carrier"] = null
				a.held = null
		_ok("H%d: items dropped / thrown against walls and in doorways never end up inside them" % (h + 1), failures == before)


## A smart guard who investigated two noises in a row must find his way back to his post
## (he used to walk straight through the walls when the way home was longer than an
## investigation route: 18 tiles).
const U_ROOM := {
	"name": "T. U corridor", "hint": "", "goal": "", "theme": "bank", "loop_seconds": 60, "police_seconds": 20,
	"max_loops": 3, "par": 2, "par_solo": 3,
	"map": [
		"##############################",
		"#1...........................#",
		"############################.#",
		"#............................#",
		"##############################",
	],
	"guards": [{"post": [2, 3], "face": 0.0, "range": 0.0, "fov": 10.0, "smart": true, "hear": 30.0}],
}


func _guard_return_test() -> void:
	_ctx = "guard return"
	game.levels.append(U_ROOM.duplicate(true))
	game.level_seed = 0
	game.variant_override = {}
	game.set_players(1)
	game.load_level(game.levels.size() - 1)
	game.levels.pop_back()
	game.start_turn()
	_build_region()
	_guard_lost.clear()
	var lv: Level = game.level
	var g: Dictionary = lv.guards[0]
	lv._investigate(g, Level.center(Vector2i(20, 3)))   # 18 tiles along the bottom corridor
	var t := 0
	while g["state"] != Level.G_LOOK and t < 3000:
		_tick([Actor.NEUTRAL])
		t += 1
	lv._investigate(g, Level.center(Vector2i(20, 1)))   # round the U: 18 more, 36 from his post
	var back := false
	for k in 6000:
		_tick([Actor.NEUTRAL])
		if g["state"] == Level.G_PATROL:
			back = true
			break
	_ok("guard: two noises in a row (36 tiles from his post), he walks home the long way round",
		back and Level.cell_of(g["pos"]) == Vector2i(2, 3), "state %s at %s" % [Level.G_NAMES[g["state"]], g["pos"]])
	game.level_index = 0


## The safety net: a body somehow inside a wall steps out next tick, deterministically, logged.
func _unstuck_test() -> void:
	_ctx = "unstuck"
	_load(0, 1, {"vault": 0, "guards": 0, "cameras": 0}, 0)
	var a: Actor = game.lives[0]
	var n0 := Actor.unstuck_count
	a.position = Vector2(8 * 32 + 5, 5 * 32 + 16)     # H1 (8,5) is wall: 5 px into it
	a.apply_move(Actor.NEUTRAL)
	var p1 := a.position
	_ok("unstuck: a body inside a wall steps out to the nearest free spot (and it is counted)",
		not game.level.blocks_actor(a.rect_at(p1)) and Actor.unstuck_count == n0 + 1 and p1.distance_to(Vector2(261, 176)) < 20.0, str(p1))
	a.position = Vector2(8 * 32 + 5, 5 * 32 + 16)
	a.apply_move(Actor.NEUTRAL)
	_ok("unstuck: ...to the same spot every time (deterministic)", a.position == p1)
	_load(0, 1, {"vault": 0, "guards": 0, "cameras": 0}, 0)


## Glitch hunt: same-tick races and reach-through-walls.
func _edge_tests() -> void:
	var N := Actor.NEUTRAL
	var E := Actor.NEUTRAL | Actor.INTERACT
	var W := Actor.encode_axes(0, 0, Actor.yaw_to_q(PI), true, false, false)   # E, facing west
	# two players grab the same item on the same tick: the first keeps it, no instant snatch
	_ctx = "edge same-tick grab"
	_load(1, 2, {"vault": 0, "guards": 0, "cameras": 0}, 0)
	var lv: Level = game.level
	var key: Dictionary = lv.items.filter(func(x): return x["kind"] == "key")[0]
	var a: Actor = game.lives[0]
	var b: Actor = game.lives[1]
	a.position = key["pos"] + Vector2(-12, 0)
	b.position = key["pos"] + Vector2(12, 0)
	_tick([E, E])
	var holders := int(a.held == key) + int(b.held == key)
	_ok("same-tick grab: exactly one of two players holds the key, nobody snatched it in the same frame",
		holders == 1 and not game.feed.any(func(e): return "snatched" in String(e["text"])), game.last_event)
	_tick([N, N])
	_tick([E if a.held == null else N, E if b.held == null else N])
	_ok("...a tick later the other one can snatch it", int(a.held == key) + int(b.held == key) == 1 and "snatched" in game.last_event,
		game.last_event)
	# reach through a wall: H1 column 8 is a one-tile wall with floor both sides (rows 1-8)
	_ctx = "edge reach"
	_load(0, 2, {"vault": 0, "guards": 0, "cameras": 0}, 0)
	lv = game.level
	lv.cams.clear()
	a = game.lives[0]
	b = game.lives[1]
	var gold: Dictionary = lv.items.filter(func(x): return x["kind"] == "gold")[0]
	gold["pos"] = Vector2(8 * 32 - 6, 2 * 32 + 16)            # dropped flush against the wall's west face
	a.position = Vector2(9 * 32 + Actor.HALF + 0.5, 2 * 32 + 16)  # A flush against its east face
	_tick([W, N])
	_ok("no picking an item up through a wall", a.held == null, game.last_event)
	a.position = Vector2(8 * 32 - Actor.HALF - 3, 2 * 32 + 22)
	_tick([W, N])
	_ok("...but from the same side, yes", a.held == gold, game.last_event)
	a.held = null
	gold["carrier"] = null
	gold["pos"] = gold["start"]
	b.position = Vector2(8 * 32 - Actor.HALF - 0.5, 4 * 32 + 16)
	lv.cuff(b, "a test")
	a.position = Vector2(9 * 32 + Actor.HALF + 0.5, 4 * 32 + 16)
	_tick([W, N])
	_ok("no freeing a cuffed crewmate through a wall", b.cuffed)
	# climbing into the vent (H4): can't be shoved out of it, can't throw from it
	_ctx = "edge climb"
	_load(3, 2, {"vault": 0, "guards": 0, "cameras": 0}, 0)
	lv = game.level
	lv.guards.clear()
	lv.cams.clear()
	a = game.lives[0]
	b = game.lives[1]
	var v: Dictionary = lv.vents[0]
	var front: Vector2 = Level.center(v["front"])
	var into := Actor.yaw_to_q(Vector2(v["dir"]).angle())
	a.position = front
	b.position = front + Vector2(0, 14)
	for t in 3:
		_tick([Actor.encode_axes(0, 0, into, false, false, false) | Actor.USE_HELD, Actor.NEUTRAL])
	var coin_key: Dictionary = lv.items.filter(func(x): return x["kind"] != "loot")[0]
	_tick([Actor.encode_axes(0, 0, into, false, false, false) | Actor.USE_HELD, Actor.NEUTRAL | Actor.INTERACT])
	_ok("vent: B is hauled up", b.climb > 0, game.last_event)
	var at := b.position
	a.shove_cd = 0
	_tick([Actor.encode_axes(0, 0, Actor.yaw_to_q((b.position - a.position).angle()), false, true, false), Actor.NEUTRAL | Actor.THROW])
	_ok("vent: a climber can't be shoved off the ledge, nor shove / throw", b.push == Vector2.ZERO and b.position == at)
	for t in Level.CLIMB_TICKS + 2:
		_tick([N, N])
	_ok("vent: ...and comes out on the far side", b.cell() == v["to"], str(b.cell()))
	# interact at the exact tick the loop ends, and on the tick the police arrive
	_scenario = false
	_ctx = "edge loop end"
	_load(1, 2, {"vault": 0, "guards": 0, "cameras": 0}, 0)
	a = game.lives[0]
	a.position = key["pos"] if false else game.level.items.filter(func(x): return x["kind"] == "key")[0]["pos"]
	game.tick = game.loop_ticks - 1
	game.sim_tick([E, E])
	_ok("E on the last tick of a loop: the loop ends cleanly (recorded, next briefing)", game.state_name() == "BRIEFING"
		and game.recordings.size() == 2 and (game.recordings[0]["frames"] as PackedInt32Array)[-1] & Actor.INTERACT)
	_ctx = "edge police tick"
	_load(1, 2, {"vault": 0, "guards": 0, "cameras": 0}, 0)
	a = game.lives[0]
	a.position = game.level.items.filter(func(x): return x["kind"] == "key")[0]["pos"]
	game.level.police_ticks = 1
	game.sim_tick([E, N])
	_ok("E on the tick the police arrive: busted, no half-state", game.state_name() == "FAILED" and game.message.begins_with("BUSTED"))
	_scenario = true
	# tablet up while cuffed: no tablet, no hands
	_ctx = "edge cuffed tablet"
	_load(1, 2, {"vault": 0, "guards": 0, "cameras": 0}, 0)
	a = game.lives[0]
	a.position = game.level.items.filter(func(x): return x["kind"] == "key")[0]["pos"]
	game.level.cuff(a, "a test")
	_tick([Actor.NEUTRAL | Actor.TABLET | Actor.INTERACT, N])
	_ok("cuffed with the tablet up: no tablet, can't grab", not a.tablet and a.held == null)
	# a cuffed body in a doorway keeps the door open
	_ctx = "edge cuffed door"
	_load(0, 2, {"vault": 0, "guards": 0, "cameras": 0}, 0)
	lv = game.level
	lv.cams.clear()
	var dr: Dictionary = lv._door_at[Vector2i(18, 8)]
	dr["open"] = true
	a = game.lives[0]
	a.position = Level.center(Vector2i(18, 8)) + Vector2(0, 9)
	lv.cuff(a, "a test")
	for t in 20:
		_tick([N, N])
	_ok("a door never closes on a cuffed crewmate in its doorway", dr["open"] and not lv.blocks_actor(a.rect_at(a.position)))
	# a door shuts on a dropped item / a crate left in its doorway: they slide out, still reachable
	_ctx = "edge door on item"
	_load(0, 2, {"vault": 0, "guards": 0, "cameras": 0}, 0)
	lv = game.level
	lv.cams.clear()
	dr = lv._door_at[Vector2i(18, 8)]
	dr["open"] = true
	var g2: Dictionary = lv.items.filter(func(x): return x["kind"] == "gold")[0]
	g2["pos"] = Level.center(Vector2i(18, 8)) + Vector2(3, 5)
	for t in 3:
		_tick([N, N])
	a = game.lives[0]
	a.position = Level.center(Vector2i(18, 9))
	a.facing = Vector2.UP
	_tick([Actor.encode_axes(0, 0, Actor.yaw_to_q(-PI / 2), true, false, false), N])
	_ok("a door shutting on a dropped gold bar pushes it out of the doorway, where it can be picked up",
		not dr["open"] and Level.cell_of(g2["pos"]) == Vector2i(18, 9) and a.held == g2, "%s %s" % [g2["pos"], game.last_event])
	# a heist with a crate and a door in an east-west passage (layouts get retuned: don't pin cells)
	var dc := Vector2i(-1, -1)
	# (the training heists dropped their crate: the dealt Pro jobs still carry one)
	for k in 16:
		_load(LevelGen.JOB0 + 2, 2, {"vault": 0, "guards": 0, "cameras": 0}, 4100 + k)
		lv = game.level
		if lv.crates.is_empty():
			continue
		for c in lv._door_at.keys():
			if lv.tile_at(c + Vector2i(-1, 0)) == Level.FLOOR and lv.tile_at(c + Vector2i(1, 0)) == Level.FLOOR:
				dc = c
				break
		if dc.x >= 0:
			break
	_ok("a dealt job has a crate and a door in an east-west passage", dc.x >= 0)
	if dc.x >= 0:
		var dd: Dictionary = lv._door_at[dc]
		dd["open"] = true
		var cr: Dictionary = lv.crates[0]
		cr["pos"] = Level.center(dc) + Vector2(-4, 0)
		for t in 3:
			_tick([N, N])
		_ok("...and a crate left in a doorway", not dd["open"] and Level.cell_of(cr["pos"]) == dc + Vector2i(-1, 0), "%s door %s" % [cr["pos"], dc])


## The same seeded fuzz twice must give bit-identical worlds (lockstep / ghost replay).
func _determinism_test() -> void:
	var hashes: Array = []
	for rep in 2:
		rng.seed = 4242
		_ctx = "determinism"
		_load(3, 4, {}, 31337)
		var brains: Array = []
		for i in 4:
			brains.append(_new_brain(i))
		for t in 900:
			var inputs: Array = []
			for i in 4:
				inputs.append(_brain_input(game.level, brains[i], game.lives[i]))
			_tick(inputs)
			if not game.is_playing():
				break
		hashes.append(game.world_hash())
	_ok("determinism: the same fuzz on H4 crew 4 twice gives the same world hash", hashes[0] == hashes[1], str(hashes))
	rng.seed = 20261215
