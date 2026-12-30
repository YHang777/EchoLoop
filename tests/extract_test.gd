extends "res://tests/playtest/slack.gd"
## Extraction validation (docs/QA.md "Extraction"): every heist can be escaped with the loot.
##   godot --headless --path . -s res://tests/extract_test.gd -- --no-save          (default)
##   ... -- --no-save --long                                                      (more seeds, every crew x modifier)
## 1. STATIC  ExtractCheck on every hand-made heist (every variant, crews 1-4, every modifier)
##            and on generated jobs per tier x seed x crew x modifier, Daily / Weekly / Spree.
## 2. DYNAMIC deal() proves a job (static checks + solver bot); the dealt job (tuned clocks) is
##            re-solved under its modifiers and must be WON; hand-made ref_plans (slack.gd) WIN.
## 3. FUZZ    seeded chaos sessions (wander, grab, throw, drop, devices in wrong orders, cuffs,
##            echoes) on the real Level sim; after each: every valuable can still reach an exit,
##            no body is trapped, a loot carrier can move, and a loop reset restores the world.

var long := false
var sum: Array = []
const MOD_BITS := [Modes.M_LIGHTS, Modes.M_TIGHT, Modes.M_QUIET, Modes.M_GLASS, Modes.M_PATROLS, Modes.M_SPEED, Modes.M_GREEDY, Modes.M_GHOST]
const SIM_MODS := [Modes.M_TIGHT, Modes.M_GLASS, Modes.M_PATROLS, Modes.M_GREEDY, Modes.M_GHOST]
const NEUTRAL_MODS := [Modes.M_LIGHTS, Modes.M_QUIET, Modes.M_SPEED]
var softlocks := {}


func _initialize() -> void:
	shots = false
	long = "--long" in OS.get_cmdline_user_args()
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	_main.call_deferred()


var parts: PackedStringArray = []

func _part(p: String) -> bool:
	return parts.is_empty() or p in parts


func _check(name: String, cond: bool, info := "") -> void:
	if not cond:
		failures += 1
		say("FAIL  %s%s" % [name, ("  (" + info + ")") if info != "" else ""])


static func _rng(a: Array) -> String:
	if a.is_empty():
		return "-"
	var s := 0.0
	for v in a:
		s += float(v)
	return "%.1f [%.1f..%.1f]" % [s / a.size(), a.min(), a.max()]


func _main() -> void:
	var t0 := Time.get_ticks_msec()
	var args := OS.get_cmdline_user_args()
	# part=static | hand | daily | t0 | t1... (commas join them): only those sections, so several
	# processes can share the work. Together they are the whole test; no part= runs all of it.
	for a in args:
		if a.begins_with("part="):
			parts = a.trim_prefix("part=").split(",")
	for p in parts:
		_check("part=%s exists" % p, p in ["static", "hand", "daily"] or (p.begins_with("t") and p.substr(1).is_valid_int() and int(p.substr(1)) in range(LevelGen.TIER_COUNT)))
	if _part("static"):
		_static_all()
		_regressions()
		_fuzz_all()
	if not "--no-dyn" in args:
		_dynamic_generated()
		if _part("hand"):
			_dynamic_handmade()
	say("== SUMMARY (%s, %.0f s)" % ["long" if long else "default", (Time.get_ticks_msec() - t0) / 1000.0])
	for l in sum:
		say("  " + l)
	say("  soft-locks found by fuzz: %s" % (str(softlocks) if not softlocks.is_empty() else "none"))
	say("ALL TESTS PASSED" if failures == 0 else "%d TEST(S) FAILED" % failures)
	quit(1 if failures > 0 else 0)


# ---------------------------------------------------------------- 1. static

func _variant_combos(d: Dictionary) -> Array:
	var out: Array = [{}]
	var vs: Dictionary = d.get("variants", {})
	for k in vs:
		var nxt: Array = []
		for c in out:
			for i in (vs[k] as Array).size():
				var e: Dictionary = c.duplicate()
				e[k] = i
				nxt.append(e)
		out = nxt
	return out


func _static_all() -> void:
	say("== static extraction checks")
	var n := 0
	var lm: Array = []
	var pm: Array = []
	var hand := Levels.all()
	for h in hand.size():
		for crew in range(1, 5):
			for vc in _variant_combos(hand[h]):
				for m in [0] + MOD_BITS:
					var r := ExtractCheck.check(hand[h], crew, m, 0, vc)
					n += 1
					_check("H%d crew %d variant %s mods %d" % [h + 1, crew, vc, m], (r["issues"] as Array).is_empty(), str(r["issues"]))
					lm.append(r["margin_loop"])
					pm.append(r["margin_police"])
	sum.append("static hand-made: %d cases; shortest-run margin loop %s s, police %s s" % [n, _rng(lm), _rng(pm)])
	var per := 40 if long else 6
	for t in LevelGen.TIER_COUNT:
		var c := 0
		lm = []
		pm = []
		for crew in range(1, 5):
			for i in per:
				var sd := 9000 + i * 37 + crew
				var d := LevelGen.generate(t, sd, crew)
				_check("T%d seed %d crew %d has gen" % [t, sd, crew], d.has("gen"))
				for m in [0] + MOD_BITS:
					var r := _gen_case(d, t, sd, crew, m, "T%d seed %d crew %d mods %d" % [t, sd, crew, m])
					c += 1
					lm.append(r["margin_loop"])
					pm.append(r["margin_police"])
		sum.append("static %-10s: %d cases; shortest-run margin loop %s s, police %s s" % [LevelGen.tier_info(t)["name"], c, _rng(lm), _rng(pm)])
	# daily / weekly / spree configs
	var c2 := 0
	var day0 := 20800
	for k in (14 if long else 4):
		var day := day0 + k
		for crew in range(1, 5):
			var d := LevelGen.generate(Modes.daily_tier(day), Modes.daily_seed(day), crew)
			_gen_case(d, Modes.daily_tier(day), Modes.daily_seed(day), crew, Modes.daily_mods(day), "daily %d crew %d" % [day, crew])
			var wk := Modes.week_of(day)
			var dw := LevelGen.generate(2, Modes.weekly_seed(wk), crew)
			_gen_case(dw, 2, Modes.weekly_seed(wk), crew, Modes.weekly_mods(wk), "weekly %d crew %d" % [wk, crew])
			c2 += 2
	var md := Modes.new()
	for sp in (8 if long else 2):
		for st in Modes.SPREE_LEN:
			for heat in 4:
				md.spree = {"active": true, "seed": 777 + sp * 13, "stage": st, "heat": heat}
				for o in md.offers():
					for crew in range(1, 5):
						var d := LevelGen.generate(int(o["tier"]), int(o["seed"]), crew)
						_gen_case(d, int(o["tier"]), int(o["seed"]), crew, int(o["mods"]), "spree %s/%d crew %d" % [o["tier"], o["seed"], crew])
						c2 += 1
	sum.append("static daily/weekly/spree: %d cases" % c2)
	sum.append("static: %d One Take layouts need more loops than par: deal() skips them (checked: it deals the next proven seed)" % tight_rejects)


var tight_rejects := 0


## A generated layout must pass; under One Take a plan longer than par is the one allowed
## miss, and then deal() must skip that layout and answer a seed that passes.
func _gen_case(d: Dictionary, t: int, sd: int, crew: int, m: int, name: String) -> Dictionary:
	var r := ExtractCheck.check(d, crew, m)
	var iss: Array = r["issues"]
	if not iss.is_empty() and m & Modes.M_TIGHT and iss.all(func(x): return String(x).begins_with("plan needs")):
		tight_rejects += 1
		var full := LevelGen.deal(t, crew, sd, false, 8, m)
		_check(name + ": deal skips a One Take layout over par", LevelGen.last_deal_proven and (full & LevelGen.SEED_MASK) != (sd & LevelGen.SEED_MASK) \
			and ExtractCheck.issues(LevelGen.generate(t, full, crew), crew, m).is_empty())
		return r
	_check(name, iss.is_empty(), str(iss))
	return r


# ---------------------------------------------------------------- regressions (soft-lock fixes)

func _lv(t: int, sd: int, crew: int) -> Level:
	var d := LevelGen.generate(t, sd, crew)
	var lv := Level.new()
	lv.crew_size = crew
	lv.level_seed = int(d["gen"]["seed"])
	lv.load_level(d)
	return lv


func _actor(lv: Level, seat: String, ghost := false) -> Actor:
	var a := Actor.new()
	a.level = lv
	a.player = seat
	a.tag = seat
	a.is_ghost = ghost
	a.position = lv.spawns.get(seat, Vector2(48, 48))
	a.prev_position = a.position
	return a


func _regressions() -> void:
	say("== regressions")
	# an echo standing in a doorway never blocks a live body (actors don't collide)
	var lv := _lv(1, 4242, 2)
	var g := _actor(lv, "B", true)
	var a := _actor(lv, "A")
	var walk := func(with_echo: bool) -> Vector2:
		a.position = lv.spawns["A"]
		a.prev_position = a.position
		a.vel = Vector2.ZERO
		g.position = a.position + Vector2(10, 0)
		lv.reset()
		for i in 60:
			a.apply_move(Actor.encode(1, 0, 0, false, false, false))
			g.apply_move(Actor.NEUTRAL)
			lv.step([a, g] if with_echo else [a])
		return a.position
	var p_alone: Vector2 = walk.call(false)
	var p_echo: Vector2 = walk.call(true)
	_check("an echo in the way never blocks a live body", p_alone == p_echo and p_alone != lv.spawns["A"], "%s vs %s" % [p_alone, p_echo])
	# a dropped / thrown bag never rests inside a wall or prop (Level._settle_props)
	var it: Dictionary = {}
	for x in lv.items:
		if x["kind"] == "loot":
			it = x
	var wall := Vector2i(-1, -1)
	for y in lv.h:
		for x in lv.w:
			if wall.x < 0 and lv.tile_at(Vector2i(x, y)) == Level.WALL and lv.tile_at(Vector2i(x + 1, y)) == Level.FLOOR:
				wall = Vector2i(x, y)
	it["locked"] = false
	it["pos"] = Level.center(wall)
	lv.step([a])
	_check("a bag inside a wall is pushed back onto the floor", not lv.blocks_item(Level.cell_of(it["pos"])) and ExtractCheck.carry_ok(lv, "loot", it["pos"]))
	# a loop reset restores everything (doors, devices, keycards, items): nothing latches across loops
	var h0 := lv.hash_into(0)
	lv.reset()
	var h1 := lv.hash_into(0)
	var lv2 := _lv(1, 4242, 2)
	_check("reset == fresh load", h1 == lv2.hash_into(0), "%d %d %d" % [h0, h1, lv2.hash_into(0)])
	for x in [a, g]:
		x.free()
	lv.free()
	lv2.free()
	# soft-lock fix: a room that lost its last doorway sealed a bonus bar / diamond inside (these
	# seeds built such a layout first; the generator now rejects that attempt)
	for c in [[3, 9115, 4], [2, 440374, 1]]:
		_check("sealed-room layout %s rejected by the generator" % [c], ExtractCheck.issues(LevelGen.generate(c[0], c[1], c[2]), c[2]).is_empty())
	# soft-lock fix: One Take (budget = par) on a layout whose plan needs more loops than par
	var tight := LevelGen.deal(1, 2, 9076, false, 8, Modes.M_TIGHT)
	_check("One Take: deal skips a layout over par", LevelGen.last_deal_proven and (tight & LevelGen.SEED_MASK) != 9076)
	# deal() rejects a job failing the static checks and only ever answers a proven seed
	var full := LevelGen.deal(0, 2, 31337, false)
	_check("deal (static) answers a proven seed", LevelGen.last_deal_proven and ExtractCheck.issues(LevelGen.generate(0, full, 2), 2).is_empty())


# ---------------------------------------------------------------- 3. fuzz

func _fuzz_all() -> void:
	var sessions := 0
	var per := 8 if long else 2
	var cases: Array = []
	for h in 4:
		for crew in range(1, 5):
			cases.append([Levels.all()[h], crew, "H%d" % (h + 1)])
	for t in LevelGen.TIER_COUNT:
		for crew in range(1, 5):
			for i in (3 if long else 1):
				cases.append([LevelGen.generate(t, 6100 + i * 53 + crew, crew), crew, "T%d" % t])
	say("== soft-lock fuzz: %d cases x %d sessions" % [cases.size(), per])
	for c in cases:
		for s in per:
			_fuzz(c[0], c[1], "%s crew %d s%d" % [c[2], c[1], s], 1 + s * 7919 + c[1] * 31, s % 2 == 1, s % 4 < 2)
			sessions += 1
	sum.append("fuzz: %d sessions (%d ticks each, 2 loops with echoes on odd sessions, the bag loose in the building on half); events %s" % [sessions, 3600 if long else 1800, fstats])


var _r := 1
var fstats := {}
func _rnd(n: int) -> int:
	_r = (_r * 1103515245 + 12345) & 0x7fffffff
	return (_r >> 8) % maxi(n, 1)


## One chaos session; loops = 2 records loop 1 as echoes and replays them in loop 2.
func _fuzz(d: Dictionary, crew: int, name: String, sd: int, echoes: bool, loose := false) -> void:
	_r = sd
	var lv := Level.new()
	lv.crew_size = crew
	lv.level_seed = sd & 0xffff
	lv.load_level(d)
	var fresh := lv.hash_into(0)
	var floor_cells: Array = ExtractCheck.region(lv, [Level.cell_of(lv.spawns["A"])], true).keys()
	var ticks := 3600 if long else 1800
	var recs: Array = []
	for loop_i in (2 if echoes else 1):
		lv.reset()
		_check("%s loop %d: reset restores the world" % [name, loop_i + 1], lv.hash_into(0) == fresh)
		if loose:
			# semi-random: the bag is already out of the safe, lying somewhere in the building
			for it in lv.items:
				if it["kind"] == "loot":
					it["locked"] = false
					it["pos"] = Level.center(floor_cells[_rnd(floor_cells.size())])
		var ghosts: Array = []
		for r in recs:
			var gg := _actor(lv, r[0], true)
			gg.frames = r[1]
			ghosts.append(gg)
		var lives: Array = []
		var plans: Array = []
		var cur: Array = []
		for i in crew:
			lives.append(_actor(lv, ["A", "B", "C", "D"][i]))
			plans.append({"target": floor_cells[_rnd(floor_cells.size())], "mode": _rnd(3)})
			cur.append(PackedInt32Array())
		for t in ticks:
			for gg in ghosts:
				var f: int = gg.frames[gg.frame_i] if gg.frame_i < gg.frames.size() else Actor.NEUTRAL
				gg.frame_i += 1
				_apply(lv, gg, Actor.NEUTRAL if gg.cuffed else f)
			for i in lives.size():
				var f := _chaos(lv, lives[i], plans[i], floor_cells)
				cur[i].append(f)
				_apply(lv, lives[i], f)
			lv._actors = ghosts + lives
			lv.step(ghosts + lives)
			for e in lv.take_events():
				for k in ["cracked", "grabbed", "threw", "dropped", "caught", "cuffed", "climbed", "unlocked", "ALARM", "fell", "handed", "code"]:
					if k in String(e):
						fstats[k] = int(fstats.get(k, 0)) + 1
			lv.sounds.clear()
			if t % 300 == 299:
				_probe(lv, ghosts + lives, name + " t%d" % t)
		_probe(lv, ghosts + lives, name + " end")
		for i in lives.size():
			recs.append([lives[i].player, cur[i]])
		for x in ghosts + lives:
			x.free()
	lv.reset()
	_check("%s: reset after chaos restores the world" % name, lv.hash_into(0) == fresh)
	lv.free()


func _apply(lv: Level, a: Actor, f: int) -> void:
	a.apply_move(f)
	if f & Actor.INTERACT:
		lv.interact(a)
	if f & Actor.CRACK:
		lv.crack(a)
	var dg := Actor.digit_of(f)
	if dg >= 0:
		lv.keypad_input(a, dg)
	if f & Actor.THROW:
		lv.throw(a)


## Wander to random cells / the loot / the exit, mashing E, throwing, cracking, typing codes.
func _chaos(lv: Level, a: Actor, p: Dictionary, cells: Array) -> int:
	if a.cell() == p["target"] or _rnd(400) == 0:
		var m := int(p["mode"])
		if m == 1 and _rnd(2) == 0:
			for it in lv.items:
				if it["kind"] == "loot":
					p["target"] = Level.cell_of(it["pos"])
		elif m == 2 and _rnd(3) == 0:
			p["target"] = lv.exit_cells[_rnd(lv.exit_cells.size())]
		else:
			p["target"] = cells[_rnd(cells.size())]
	var to: Vector2 = Level.center(p["target"]) - a.position
	var dx := 0 if absf(to.x) < 3.0 else int(signf(to.x))
	var dy := 0 if absf(to.y) < 3.0 else int(signf(to.y))
	if _rnd(6) == 0:
		dx = _rnd(3) - 1
		dy = _rnd(3) - 1
	var f := Actor.encode(dx, dy, 0, _rnd(12) == 0, _rnd(90) == 0, false, _rnd(3) == 0)
	if _rnd(40) == 0 or lv.locked_safe_near(a) != null:
		f |= Actor.CRACK
	if _rnd(25) == 0:
		f |= Actor.digit_bits(_rnd(10))
	if _rnd(5) == 0:
		f |= Actor.USE_HELD
	return f


## Can the heist still be extracted from this state?
func _probe(lv: Level, actors: Array, where: String) -> void:
	for it in lv.items:
		if it["gone"] or not it["kind"] in ["loot", "gold", "gem"] or it["carrier"] != null or float(it["fly"]) > 0.0:
			continue
		var c := Level.cell_of(it["pos"])
		if lv.blocks_item(c) and not lv.dev.belts.has(c):
			_soft("item in a wall/prop", where, "%s at %s" % [it["kind"], c])
		elif not ExtractCheck.carry_ok(lv, it["kind"], it["pos"]):
			_soft("item unreachable", where, "%s at %s" % [it["kind"], c])
	for a in actors:
		if a.cuffed or a.climb > 0:
			continue
		if lv.blocks_box(a.position):
			_soft("body inside something solid", where, "%s %s" % [a.tag, a.cell()])
			continue
		var reg := ExtractCheck.region(lv, [a.cell()], true)
		var ok := false
		for e in lv.exit_cells:
			ok = ok or reg.has(e)
		if not ok and not reg.is_empty():
			_soft("body trapped (vent / cage)", where, "%s %s" % [a.tag, a.cell()])
		if a.held != null and a.held["kind"] == "loot" and lv.speed_mult(a) <= 0.0:
			_soft("loot carrier can't move", where, a.tag)


func _soft(kind: String, where: String, info: String) -> void:
	softlocks[kind] = int(softlocks.get(kind, 0)) + 1
	_check("soft-lock: %s @ %s" % [kind, where], false, info)


# ---------------------------------------------------------------- 2. dynamic

func _dynamic_generated() -> void:
	say("== dynamic: deal() + solver bot on the dealt job")
	var seeds := 2 if long else 1
	_presolve(seeds)
	for t in LevelGen.TIER_COUNT:
		if not _part("t%d" % t):
			continue
		var lm: Array = []
		var pm: Array = []
		var n := 0
		var wins := 0
		var modsets: Array = [0]
		for m in SIM_MODS:
			modsets.append(m)
		for crew in range(1, 5):
			for i in seeds:
				for m in modsets:
					if m != 0 and not long and crew != 2:
						continue
					var sd := 7000 + i * 211 + crew * 3 + t
					var r := _solve_dealt(t, crew, sd, m)
					n += 1
					if r.get("ok", false):
						wins += 1
						lm.append(r["loop_margin"])
						pm.append(r["police_slack"])
					_check("T%d crew %d seed %d mods %d: dealt job WON" % [t, crew, sd, m], r.get("ok", false), str(r.get("reason", "")))
		# sim-neutral modifiers change nothing the solver sees
		if t <= (3 if long else 1):
			var base := _solve_dealt(t, 2, 7100 + t, 0)
			for m in NEUTRAL_MODS:
				var full := int(base.get("full", -1))
				var r2 := LevelSolver.solve(LevelGen.generate(t, full, 2), 2, {"mods": m, "human": true})
				n += 1
				wins += int(r2.get("ok", false))
				_check("T%d mods %d is sim-neutral" % [t, m], r2.get("ok", false) and int(r2.get("escape_tick", -1)) == int(base.get("escape_tick", -2)))
		sum.append("dynamic %-10s: %d/%d won; loop margin %s s, police slack %s s" % [LevelGen.tier_info(t)["name"], wins, n, _rng(lm), _rng(pm)])
	# daily / weekly with their own modifiers
	var c := 0
	var w := 0
	if not _part("daily"):
		return
	for k in (4 if long else 1):
		var day := 20800 + k * 3
		for cfg in [[Modes.daily_tier(day), Modes.daily_seed(day), Modes.daily_mods(day)], [2, Modes.weekly_seed(Modes.week_of(day)), Modes.weekly_mods(Modes.week_of(day))]]:
			var r := _solve_dealt(cfg[0], 2, cfg[1], cfg[2])
			c += 1
			w += int(r.get("ok", false))
			_check("daily/weekly %s crew 2 WON" % [cfg], r.get("ok", false), str(r.get("reason", "")))
	sum.append("dynamic daily/weekly: %d/%d won" % [w, c])


func _solve_dealt(t: int, crew: int, sd: int, m: int) -> Dictionary:
	var key := [t, crew, sd, m]
	return _dealt[key] if _dealt.has(key) else _solve_job(t, crew, sd, m)


var _dealt := {}            # [tier, crew, seed, mods] -> its result, proved ahead by _presolve


## Every job the two loops above ask for, proved WORKERS at a time (one after another they were
## most of the suite's running time). Same seeds, same checks: a job missing here is just
## solved when it is asked for.
const WORKERS := 2

func _presolve(seeds: int) -> void:
	var jobs: Array = []
	for t in LevelGen.TIER_COUNT:
		if not _part("t%d" % t):
			continue
		for crew in range(1, 5):
			for i in seeds:
				for m in [0] + SIM_MODS:
					if m == 0 or long or crew == 2:
						jobs.append([t, crew, 7000 + i * 211 + crew * 3 + t, m])
		if t <= (3 if long else 1):
			jobs.append([t, 2, 7100 + t, 0])
	for k in ((4 if long else 1) if _part("daily") else 0):
		var day := 20800 + k * 3
		jobs.append([Modes.daily_tier(day), 2, Modes.daily_seed(day), Modes.daily_mods(day)])
		jobs.append([2, 2, Modes.weekly_seed(Modes.week_of(day)), Modes.weekly_mods(Modes.week_of(day))])
	var out: Array = []
	out.resize(jobs.size())
	if jobs.is_empty():
		return
	var g := WorkerThreadPool.add_group_task(func(i: int) -> void:
		out[i] = _solve_job(jobs[i][0], jobs[i][1], jobs[i][2], jobs[i][3]), jobs.size(), WORKERS)
	WorkerThreadPool.wait_for_group_task_completion(g)
	for i in jobs.size():
		_dealt[jobs[i]] = out[i]


## (runs on worker threads: deal_ex writes no shared state)
func _solve_job(t: int, crew: int, sd: int, m: int) -> Dictionary:
	var dealt := LevelGen.deal_ex(t, crew, sd, true, 8, m)
	var full: int = dealt[0]
	if not dealt[1]:
		return {"ok": false, "reason": "deal found no provable job"}
	var d := LevelGen.generate(t, full, crew)
	if not ExtractCheck.issues(d, crew, m).is_empty():
		return {"ok": false, "reason": "static " + str(ExtractCheck.issues(d, crew, m))}
	# (design pass 2: replayed by the same human-paced bot that proved the job in deal())
	var opts := {"human": true}
	if m != 0:
		opts["mods"] = m
	var r := LevelSolver.solve(d, crew, opts)
	r["full"] = full
	if r.get("ok", false):
		r["loop_margin"] = float(d["loop_seconds"]) - float(r["escape_tick"]) / 60.0
	return r


func _dynamic_handmade() -> void:
	say("== dynamic: hand-made ref_plans (slack.gd)")
	game.variant_override = BASE_LAYOUT.duplicate()
	game.prog.persist = false
	var wins := 0
	var n := 0
	for h in 4:
		var lm: Array = []
		var pm: Array = []
		for crew in range(1, 5):
			for m in ([0] + MOD_BITS if long else [0, Modes.M_TIGHT, Modes.M_LIGHTS]):
				game.modes.apply_code(Modes.encode(Modes.STANDARD, m, 0, 0, 0, 0))
				var r := _measure("H%d crew %d" % [h + 1, crew], h, crew, ref_plans(h, crew)["loops"])
				n += 1
				var won: bool = r["state"] == "WON"
				if won:
					wins += 1
					var l: Dictionary = r["loops"].back()
					lm.append((int(l["loop_ticks"]) - int(l["tick"])) / 60.0)
					pm.append(int(l["police_left"]) / 60.0)
				if m in SIM_MODS and m != Modes.M_TIGHT:
					if not won:
						say("  info  H%d crew %d mods %d: scripted ref plan %s (a fixed plan, not proof of a soft-lock)" % [h + 1, crew, m, r["state"]])
				else:
					_check("H%d crew %d mods %d: ref plan WON" % [h + 1, crew, m], won, r["state"])
		sum.append("dynamic H%d: loop margin %s s, police left %s s" % [h + 1, _rng(lm), _rng(pm)])
	game.modes.apply_code(0)
	sum.append("dynamic hand-made: %d/%d ref-plan runs won" % [wins, n])
