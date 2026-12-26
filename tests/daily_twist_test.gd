extends "res://tests/run_tests.gd"
## Daily heist + heist twists (scripts/twists.gd, scripts/modes.gd "daily", docs/MODES.md):
##   - the same UTC date deals the same job (seed, twist, map); other dates differ
##   - the daily best / streak / stars survive a save round trip (in memory: never the real save)
##   - every twist triggers in the real sim and is deterministic (two runs, same per-tick digest)
##   - levels without a twist are untouched (no "twist" key, same def hash, same level seed)
## Run: godot --headless --path . -s res://tests/daily_twist_test.gd -- --no-save

const IDLE := Actor.NEUTRAL


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	_go.call_deferred()


func _go() -> void:
	var t0 := Time.get_ticks_msec()
	game.deal_solves = false
	_daily_tests()
	_save_tests()
	_no_twist_tests()
	for tw in [Twists.POWER, Twists.DOG, Twists.MOVE, Twists.BONUS]:
		_twist_tests(tw)
	_fair_tests()
	game.modes.day_override = -1
	print("daily_twist_test: %d failures, %.1f s" % [failures, (Time.get_ticks_msec() - t0) / 1000.0])
	quit(1 if failures > 0 else 0)


# ---------------------------------------------------------------- daily

func _daily_arg(day: int, crew: int) -> int:
	var md: Modes = game.modes
	md.day_override = day
	game.set_players(crew)
	game.run_cmd("mode", md.code_for(Modes.DAILY))
	return game.deal_arg(md.forced_job())


func _daily_tests() -> void:
	var day := 20812     # a Thursday (Mastermind)
	var a := _daily_arg(day, 2)
	var b := _daily_arg(day, 2)
	_ok("daily: the same date deals the same job", a == b, "%d vs %d" % [a, b])
	var tw := Twists.of_seed(a >> 8)
	_ok("daily: always a twist", tw != Twists.NONE, str(tw))
	_ok("daily: the twist is the date's (board shows it ahead)", tw == Modes.daily_twist(day), "%d vs %d" % [tw, Modes.daily_twist(day)])
	var c := _daily_arg(day + 1, 2)
	_ok("daily: the next date deals another job", (c >> 8) & LevelGen.SEED_MASK != (a >> 8) & LevelGen.SEED_MASK)
	var seen := {}
	for d in range(day, day + 12):
		seen[Modes.daily_twist(d)] = true
	_ok("daily: the twists vary from day to day", seen.size() >= 3, str(seen.keys()))
	# every PC builds the same map from the date
	game.run_cmd("level", a)
	var m1: Array = (game.level.def["map"] as Array).duplicate()
	var h1 := int(game.level.def["hash"])
	LevelGen._cache.clear()
	game.run_cmd("level", a)
	_ok("daily: the same date builds the same map", m1 == game.level.def["map"] and h1 == int(game.level.def["hash"]))
	_ok("daily: the level carries the twist", int(game.level.twist.get("id", 0)) != 0, str(game.level.twist))
	game.run_cmd("level", c)
	_ok("daily: another date builds another map", m1 != game.level.def["map"])
	game.run_cmd("mode", Modes.encode(Modes.STANDARD, 0, 0, 0, 0, day))


# ---------------------------------------------------------------- save round trip

func _save_tests() -> void:
	var md := Modes.new()
	md.day_override = 20800
	md._streak_clear(20798)
	md._streak_clear(20799)
	md._streak_clear(20799)       # (twice the same day: counted once)
	md._streak_clear(20800)
	_ok("streak: three days in a row", md.streak_now() == 3 and int(md.streak["best"]) == 3, str(md.streak))
	md._record(Modes.DAILY, {"score": 5100, "ticks": 3600, "loops": 2, "loot": 1800, "stealth": "A", "crew": 2, "stars": 3, "day": 20800})
	md._record(Modes.DAILY, {"score": 4200, "ticks": 4000, "loops": 3, "loot": 900, "stealth": "B", "crew": 2, "stars": 1, "day": 20800})
	var cfg := ConfigFile.new()       # in memory only (--no-save: the real save is never touched)
	md.save_to(cfg)
	var back := Modes.new()
	back.day_override = 20800
	back.load_from(ConfigFile.new())
	_ok("save: an empty save has no streak", back.streak_now() == 0)
	var cfg2 := ConfigFile.new()
	cfg2.parse(cfg.encode_to_text())
	back.load_from(cfg2)
	_ok("save: the streak survives", back.streak_now() == 3 and int(back.streak["best"]) == 3, str(back.streak))
	var best := back.daily_best(20800)
	_ok("save: the date's best run survives (score, time, take, stars)", int(best.get("score", 0)) == 5100 and int(best.get("ticks", 0)) == 3600
		and int(best.get("loot", 0)) == 1800 and int(best.get("stars", -1)) == 3, str(best))
	back.day_override = 20802
	_ok("streak: a missed day breaks it", back.streak_now() == 0)
	back._streak_clear(20802)
	_ok("streak: a new one starts at 1, the best stays", back.streak_now() == 1 and int(back.streak["best"]) == 3, str(back.streak))
	var bad := ConfigFile.new()
	bad.set_value(Modes.SECTION, "streak", {"last": "x", "n": -5, "best": 1e12})
	back.load_from(bad)
	_ok("save: a broken streak is clamped", int(back.streak["n"]) == 0 and int(back.streak["best"]) <= 100000, str(back.streak))


# ---------------------------------------------------------------- no twist

func _no_twist_tests() -> void:
	for t in LevelGen.TIER_COUNT:
		var sd := 777 + t * 31 + 2
		var d := LevelGen.generate(t, sd, 2)
		_ok("no twist: tier %d job has no twist key" % t, not d.has("twist") and Twists.of_seed(sd) == 0)
		var tw := LevelGen.generate(t, Twists.with_twist(sd, Twists.POWER), 2)
		_ok("twisted copy leaves the plain job alone (tier %d)" % t, not d.has("twist") and tw.has("twist")
			and int(d["hash"]) == LevelGen.def_hash(d) and int(tw["hash"]) != int(d["hash"]) and tw["map"] == d["map"])
	_ok("contracts: Casing and Pro never get a twist", range(200).all(func(s): return Twists.pick(0, s) == 0 and Twists.pick(1, s) == 0))
	var n2 := 0
	for s in 400:
		if Twists.pick(2, s * 7919) != 0:
			n2 += 1
	_ok("contracts: Mastermind gets one some of the time", n2 > 100 and n2 < 300, str(n2))
	# a plain dealt job: the level seed is the arg's (no twist bits), the level has none
	game.set_players(2)
	game.run_cmd("level", (LevelGen.JOB0 + 2) | ((777 + 2 * 31 + 2) << 8))
	_ok("no twist: plain job loads without a twist", game.level.twist.is_empty() and game.level.level_seed == game.level_seed)


# ---------------------------------------------------------------- twists

## A dealt job whose layout really takes this twist (not the power-cut fallback).
func _find(tw: int) -> Array:
	for t in [2, 3]:
		for i in 40:
			var sd := (4242 + i * 7919 + tw * 131) & LevelGen.SEED_MASK
			var d := LevelGen.generate(t, Twists.with_twist(sd, tw), 2)
			if int(d.get("twist", {}).get("id", 0)) == tw:
				return [t, Twists.with_twist(sd, tw)]
	return []


func _load(t: int, full: int) -> void:
	game.set_players(2)
	game.run_cmd("level", (LevelGen.JOB0 + t) | (full << 8))
	game.start_turn()
	game.freeze_ticks = 0


func _digest_run(t: int, full: int, ticks: int) -> Array:
	_load(t, full)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99 + full % 1000
	var cells: Array = []
	var lv: Level = game.level
	for y in lv.h:
		for x in lv.w:
			if lv.tile_at(Vector2i(x, y)) == Level.FLOOR and not lv._solid.has(Vector2i(x, y)):
				cells.append(Vector2i(x, y))
	var plans: Array = []
	for i in 2:
		var p: Array = [{"sneak": i == 0}]
		for k in 8:
			p.append({"go": cells[rng.randi() % cells.size()]})
		plans.append(p)
	var sts: Array = [{"step": 0}, {"step": 0}]
	var out: Array = []
	var n := 0
	while game.is_playing() and n < ticks:
		game.sim_tick(bot_inputs(plans, sts))
		out.append(hash([game.world_hash(), _deep()]))
		n += 1
	return out


func _deep() -> int:
	var v: Array = [game.tick, game.level.tick, game.level.twist_state]
	for a in game.ghosts + game.lives:
		v.append_array([a.position, a.vel, a.cuffed])
	for g in game.level.guards:
		v.append_array([g["pos"], g["dir"], g["state"], g["range"], g["sus"]])
	for it in game.level.items:
		v.append_array([it["pos"], it["locked"], it["gone"]])
	for c in game.level.cams:
		v.append(c["on"])
	for lz in game.level.lasers:
		v.append(lz["active"])
	for dr in game.level.doors:
		v.append(dr["open"])
	return hash(v)


func _idle(n: int) -> void:
	for k in n:
		if not game.is_playing():
			return
		var e := []
		for i in game.lives.size():
			e.append(IDLE)
		game.sim_tick(e)


func _twist_tests(tw: int) -> void:
	var name := String(Twists.info(tw)["id"])
	var f := _find(tw)
	_ok("%s: a layout takes it" % name, not f.is_empty())
	if f.is_empty():
		return
	var t: int = f[0]
	var full: int = f[1]
	# determinism: the same job twice, bots wandering, the digest every tick
	var span := 0
	var tw_d: Dictionary = LevelGen.generate(t, full, 2)["twist"]
	match tw:
		Twists.POWER, Twists.BONUS: span = int(tw_d["to"]) + 120
		Twists.MOVE: span = int(tw_d["at"]) + 120
		Twists.DOG: span = 1800
	var r1 := _digest_run(t, full, span)
	var r2 := _digest_run(t, full, span)
	_ok("%s: deterministic (%d ticks, two runs)" % [name, r1.size()], r1 == r2 and r1.size() > 0)
	var plain := _digest_run(t, Twists.strip(full), mini(span, r1.size()))
	_ok("%s: changes the sim against the plain job" % name, plain != r1)
	# triggers (idle crew: nobody interferes)
	_load(t, full)
	var lv: Level = game.level
	_ok("%s: the level has the twist" % name, int(lv.twist.get("id", 0)) == tw, str(lv.twist))
	match tw:
		Twists.POWER:
			var a := int(lv.twist["from"])
			_idle(a - 2)
			var lit_cams := lv.cams.filter(func(c): return c["on"]).size()
			var r0: float = lv.guards[0]["range"]
			_idle(4)
			_ok("power: the lights go out on time", Twists.power_on(lv) and bool(lv.twist_state["dark"]))
			_ok("power: cameras and lasers are off", lv.cams.all(func(c): return not c["on"]) and lv.lasers.all(func(z): return not z["active"])
				and (lit_cams > 0 or lv.cams.is_empty()))
			_ok("power: guards see a shorter way", is_equal_approx(float(lv.guards[0]["range"]), r0 * Twists.POWER_SIGHT))
			_idle(int(lv.twist["to"]) - lv.tick + 2)
			_ok("power: the lights come back", game.is_playing() and not Twists.power_on(lv) and is_equal_approx(float(lv.guards[0]["range"]), r0))
		Twists.DOG:
			var pi := int(lv.twist["guard"])
			var pup: Dictionary = lv.guards[pi]
			_ok("dog: a guard pup patrols", GuardTypes.type_of(pup) == "pup" and GuardTypes.has_nose(pup) and lv.has_pup and GuardTypes.live_only(pup))
			var p0: Vector2 = pup["pos"]
			_idle(240)
			_ok("dog: it trots its beat", (pup["pos"] as Vector2).distance_to(p0) > 32.0)
			# (against the patrols that walk: a posted guard's "speed" is the unused default)
			var fastest := 0.0
			for gi in lv.guards.size():
				var gg: Dictionary = lv.guards[gi]
				if gi != pi and (gg["pts"] as Array).size() >= 2 and float(gg["total"]) > 0.0:
					fastest = maxf(fastest, float(gg["speed"]))
			_ok("dog: quicker than the patrols", float(pup["speed"]) > fastest,
				"pup %s, fastest patrol %s, job %d/%d" % [pup["speed"], fastest, t, full])
			# it follows a fresh trail: lay scent next to it
			_load(t, full)
			lv = game.level
			pup = lv.guards[pi]
			_idle(2)
			var c0 := Level.cell_of(pup["pos"])
			lv.scent_live[c0] = lv.tick
			lv.scent_live[c0 + Vector2i(0, 1)] = lv.tick + 1
			_idle(3)
			_ok("dog: it follows fresh scent", int(pup["state"]) == GuardTypes.G_TRACK, str(pup["state"]))
			# only the live crew's: an echo standing on its cell leaves the pup's nose nothing
			_load(t, full)
			lv = game.level
			pup = lv.guards[pi]
			_idle(2)
			var echo := Actor.new()
			echo.is_ghost = true
			echo.position = pup["pos"]
			GuardTypes.world(lv, [echo])
			var echo_left := lv.scent_live.has(Level.cell_of(pup["pos"]))
			_idle(3)
			_ok("dog: echoes leave it no scent", not echo_left and int(pup["state"]) != GuardTypes.G_TRACK, str(pup["state"]))
			echo.is_ghost = false
			GuardTypes.world(lv, [echo])
			_ok("dog: the live crew does", lv.scent_live.has(Level.cell_of(echo.position)))
			echo.free()
		Twists.MOVE:
			var at := int(lv.twist["at"])
			var loot: Dictionary = lv.items.filter(func(it): return it["kind"] == "loot")[0]
			var start: Vector2 = loot["pos"]
			_idle(at - 1)
			_ok("move: the safe stays until its tick", loot["pos"] == start)
			_idle(3)
			var to := Level.center(Vector2i(int(lv.twist["to"][0]), int(lv.twist["to"][1])))
			_ok("move: then it is wheeled away", loot["pos"] == to and to != start and bool(lv.twist_state["moved"]) and loot["locked"])
			_ok("move: the safe body follows", Twists.safe_home(lv, loot) == to)
			game.start_turn()
			_ok("move: back in place next loop", loot["pos"] == start and not bool(game.level.twist_state["moved"]))
		Twists.BONUS:
			var dc := Vector2i(int(lv.twist["door"][0]), int(lv.twist["door"][1]))
			var dr: Dictionary = lv._door_at[dc]
			var room: Array = lv.twist["room"]
			var gold := lv.items.filter(func(it): return Twists.in_room(lv, Level.cell_of(it["start"])) and it["kind"] in ["gold", "gem"])
			_ok("bonus: extra loot inside", gold.size() >= 2, str(room))
			_idle(int(lv.twist["from"]) - 2)
			_ok("bonus: shut before its window", not dr["open"])
			_idle(4)
			_ok("bonus: open in its window", dr["open"])
			# someone inside when it shuts can still get out
			var a: Actor = game.lives[0]
			_put(a, Vector2i(int(room[0]), int(room[1])))
			_idle(int(lv.twist["to"]) - lv.tick + 3)
			_ok("bonus: stays open for whoever is inside", game.is_playing() and dr["open"])
			_put(a, Level.cell_of(lv.spawns["A"]))
			_idle(4)
			_ok("bonus: shuts once they are out", not dr["open"])


# ---------------------------------------------------------------- fairness (LevelGen.fair_twist)

func _fair_tests() -> void:
	# a dropped twist: the plain job, settled (nobody adds the twist back)
	var sd := 777 + 2 * 31 + 2
	var dr := Twists.drop(sd)
	var plain := LevelGen.generate(2, sd, 2)
	var dd := LevelGen.generate(2, dr, 2)
	_ok("fair: a dropped twist plays the plain job", Twists.of_seed(dr) == Twists.NONE and Twists.dropped(dr) and Twists.decided(dr)
		and not dd.has("twist") and dd["map"] == plain["map"] and int(dd["hash"]) == int(plain["hash"]))
	_ok("fair: twisted() keeps a settled seed", game.twisted(LevelGen.JOB0 + 2, dr) == dr
		and game.twisted(LevelGen.JOB0 + 2, Twists.with_twist(sd, Twists.MOVE, true)) == Twists.with_twist(sd, Twists.MOVE, true))
	_ok("fair: the level seed drops the twist and soft bits", Twists.strip(Twists.with_twist(sd, Twists.DOG, true)) == sd
		and Twists.soft_of(Twists.with_twist(sd, Twists.DOG, true)) and not Twists.soft_of(Twists.with_twist(sd, Twists.DOG)))
	# softened twists: a sleepy pup on a shorter beat, a safe that rolls a short way
	var fd := _find(Twists.DOG)
	if not fd.is_empty():
		var hard := LevelGen.generate(fd[0], fd[1], 2)
		var soft := LevelGen.generate(fd[0], Twists.with_twist(fd[1], Twists.DOG, true), 2)
		var ph: Dictionary = hard["guards"][int(hard["twist"]["guard"])]
		var ps: Dictionary = soft["guards"][int(soft["twist"]["guard"])]
		var span := func(g: Dictionary) -> int: return absi(int(g["path"][1][0]) - int(g["path"][0][0]))
		_ok("fair: a softened pup is slower, on a shorter beat, not smart", float(ps["speed"]) < float(ph["speed"])
			and span.call(ps) <= 2 * Twists.PUP_BEAT_SOFT and not bool(ps.get("smart", true)) and bool(soft["twist"].get("soft", false))
			and int(soft["hash"]) != int(hard["hash"]), "%s vs %s" % [ps, ph])
	var fm := _find(Twists.MOVE)
	if not fm.is_empty():
		var hard := LevelGen.generate(fm[0], fm[1], 2)
		var soft := LevelGen.generate(fm[0], Twists.with_twist(fm[1], Twists.MOVE, true), 2)
		var c0 := Vector2i(int(hard["twist"]["from_cell"][0]), int(hard["twist"]["from_cell"][1]))
		var d := func(tw: Dictionary) -> int: return absi(int(tw["to"][0]) - c0.x) + absi(int(tw["to"][1]) - c0.y)
		_ok("fair: a softened safe rolls a shorter way", d.call(soft["twist"]) <= d.call(hard["twist"]), "%s vs %s" % [soft["twist"], hard["twist"]])
		# the safe never rolls from under someone standing at it
		_load(fm[0], fm[1])
		var lv: Level = game.level
		var loot: Dictionary = lv.items.filter(func(it): return it["kind"] == "loot")[0]
		var a: Actor = game.lives[0]
		var start: Vector2 = loot["pos"]
		a.position = start + Vector2(20, 0)
		lv._actors = [a]
		lv.tick = int(lv.twist["at"])
		Twists.world(lv)
		_ok("fair: the safe waits while someone stands at it", loot["pos"] == start and not bool(lv.twist_state["moved"]))
		a.position = start + Vector2(200, 0)
		lv.tick += 30
		Twists.world(lv)
		_ok("fair: it rolls once they step away", loot["pos"] != start and bool(lv.twist_state["moved"]))
	# the gate itself: deterministic, and what it deals is proven (Casing: a quick solve)
	var full := LevelGen.deal(0, 2, 4242, true)
	var r1 := {}
	var f1 := LevelGen.fair_twist(0, 2, full, Twists.DOG, 0, r1)
	var r2 := {}
	LevelGen._cache.clear()
	var f2 := LevelGen.fair_twist(0, 2, full, Twists.DOG, 0, r2)
	_ok("fair: the gate is deterministic", f1 == f2 and r1 == r2, "%d %s / %d %s" % [f1, r1, f2, r2])
	_ok("fair: what it deals is proven", Twists.dropped(f1) or bool(LevelGen.twist_proof(0, 2, f1).get("ok", false)), str(r1))

