extends SceneTree
## Batch test of the level generator and its fairness gate (docs/LEVELGEN.md).
##   godot --headless --path . --script res://tests/levelgen_test.gd -- --no-save          (fast)
##   ... -- --no-save --long                       (200 layouts and 25 solved jobs per tier x crew)
##   ... -- --no-save --gen 50 --solve 6           (custom counts)
## Checks: every (tier, seed, crew) builds a valid layout (no fallback) and the same one twice
## (determinism); the solver bot wins the dealt job with echoes inside the loop budget (and
## never in one loop: the job needs echoes); tuned clocks leave the tier's police slack and
## crack budget; the tiers really differ (map size, co-op locks, guards, clocks); a solved job
## replayed through the real game (game.sim_tick) is WON too.

var failures := 0
var game


func _ok(name: String, cond: bool, info := "") -> void:
	if cond:
		print("PASS  %s%s" % [name, ("  (" + info + ")") if info != "" else ""])
	else:
		failures += 1
		print("FAIL  %s%s" % [name, ("  (" + info + ")") if info != "" else ""])


func _arg(args: Array, key: String, dflt: int) -> int:
	var i := args.find(key)
	return int(args[i + 1]) if i >= 0 and i + 1 < args.size() else dflt


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var long := args.has("--long")
	var n_gen := _arg(args, "--gen", 200 if long else 12)
	var n_solve := _arg(args, "--solve", 25 if long else 2)
	var t0 := Time.get_ticks_msec()
	_layouts(n_gen)
	_registry()
	_ledges(_arg(args, "--ledges", 12 if long else 3))
	_solved(n_solve)
	_game_replay()
	print("levelgen test: %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	print("ALL TESTS PASSED" if failures == 0 else "%d TEST(S) FAILED" % failures)
	quit(1 if failures > 0 else 0)


static func _mean(a: Array) -> float:
	var s := 0.0
	for v in a:
		s += float(v)
	return s / maxf(a.size(), 1.0)


static func _range(a: Array) -> String:
	if a.is_empty():
		return "-"
	return "%.1f [%.0f-%.0f]" % [_mean(a), a.min(), a.max()]


# ---------------------------------------------------------------- layouts (cheap)

func _layouts(n: int) -> void:
	print("== layouts: %d seeds x 4 tiers x crews 1-4 (static checks inside generate)" % n)
	var means := []
	for t in LevelGen.TIER_COUNT:
		var m := {"area": [], "rooms": [], "locks": [], "guards": [], "smart": [], "cams": [], "lasers": [], "loop": [],
			"police": [], "ms": []}
		var fallback := 0
		var nondet := 0
		var styles := {}
		var names := {}
		for crew in range(1, 5):
			for i in n:
				var sd := 1000 + i * 37
				var tu := Time.get_ticks_usec()
				var d := LevelGen.generate(t, sd, int(crew))
				m["ms"].append((Time.get_ticks_usec() - tu) / 1000.0)
				if not d.has("gen"):
					fallback += 1
					continue
				if i < 3:
					LevelGen._cache.clear()
					if LevelGen.generate(t, sd, crew)["hash"] != d["hash"]:
						nondet += 1
				var gen: Dictionary = d["gen"]
				m["area"].append(int(gen["w"]) * int(gen["h"]))
				m["rooms"].append(int(gen["rooms"]))
				var locks := 0
				for dv in gen["devices"]:
					if LevelGen.registry().get(dv["kind"], {}).get("role", "") in ["gate", "vault"]:
						locks += 1
				m["locks"].append(locks)
				m["guards"].append(d["guards"].size())
				m["smart"].append(d["guards"].filter(func(g): return g.get("smart", false)).size())
				m["cams"].append(d["cameras"].size())
				var lz := 0
				for k in d["legend"]:
					if d["legend"][k] is Dictionary and d["legend"][k].get("type", "") == "laser":
						lz += d["map"].reduce(func(acc, row): return acc + String(row).count(k), 0)
				m["lasers"].append(lz)
				m["loop"].append(float(d["loop_seconds"]))
				m["police"].append(float(d["police_seconds"]))
				styles[gen["style"]] = true
				names[d["name"]] = true
		var T: Dictionary = LevelGen.tier_info(t)
		print("  %-10s area %s  rooms %s  co-op locks %s  guards %s (smart %s)  cams %s  lasers %s  gen %s ms" % [T["name"],
			_range(m["area"]), _range(m["rooms"]), _range(m["locks"]), _range(m["guards"]), _range(m["smart"]), _range(m["cams"]),
			_range(m["lasers"]), _range(m["ms"])])
		_ok("%s: every layout valid (no fallback)" % T["name"], fallback == 0, "%d fallbacks" % fallback)
		_ok("%s: deterministic (same seed, same heist)" % T["name"], nondet == 0)
		_ok("%s: varied (themes, names)" % T["name"], styles.size() >= mini(4, n) and names.size() >= mini(n, 8),
			"%d themes, %d names" % [styles.size(), names.size()])
		means.append(m)
	for t in range(1, LevelGen.TIER_COUNT):
		var a: Dictionary = means[t - 1]
		var b: Dictionary = means[t]
		_ok("%s is bigger and harder than %s" % [LevelGen.tier_info(t)["name"], LevelGen.tier_info(t - 1)["name"]],
			_mean(b["area"]) > _mean(a["area"]) and _mean(b["locks"]) > _mean(a["locks"]) and _mean(b["guards"]) + _mean(b["smart"]) > _mean(a["guards"]) + _mean(a["smart"]),
			"area %.0f > %.0f, locks %.1f > %.1f" % [_mean(b["area"]), _mean(a["area"]), _mean(b["locks"]), _mean(a["locks"])])


# ---------------------------------------------------------------- device registry

## A device registered from outside (docs/LEVELGEN.md contract) is dealt and solved.
func _registry() -> void:
	print("== device registry")
	LevelGen.register("test_twin_plates", {"role": "gate", "min_tier": 0, "weight": 1.0, "odds": 1000.0, "hands": "var",
		"needs": ["gate_wall", "post_room"], "place": "place_plate_door", "solve": "solve_posts", "intel": "Two of everything."})
	var seen := 0
	var won := 0
	var tried := 0
	var sd := 900
	while tried < 3 and sd < 960:      # seeds with no valid layout fall back to a hand-built map: skip them
		var d := LevelGen.generate(1, sd, 2)
		sd += 1
		if not d.has("gen"):
			continue
		tried += 1
		if d["gen"]["devices"].any(func(dv): return dv["kind"] == "test_twin_plates"):
			seen += 1
			if LevelSolver.solve(d, 2).get("ok", false):
				won += 1
	LevelGen.unregister("test_twin_plates")
	_ok("a registered device kind is dealt and the solver plays it", seen == 3 and won >= 2, "dealt %d/3, won %d" % [seen, won])


## Boost ledges (two-person action): forced into every Pro+ job (odds 1000), each dealt job
## must still be proved by the solver's bots (one crouches, one vaults over and throws the
## lever; solo: an echo crouches) for crews 1, 2 and 4, across seeds.
func _ledges(n: int) -> void:
	print("== boost ledges: %d seeds x tiers 1-3 x crews 1, 2, 4 (forced in, solved by the bots)" % n)
	var spec: Dictionary = LevelGen.registry()["ledge_lever"].duplicate(true)
	spec["odds"] = 1000.0
	LevelGen.register("ledge_lever", spec)
	for t in range(1, LevelGen.TIER_COUNT):
		var tried := 0
		var dealt := 0
		var won := 0
		var why := {}
		for crew in [1, 2, 4]:
			for i in n:
				var sd: int = 7300 + i * 53 + int(crew) * 11 + t * 1000
				var d := LevelGen.generate(t, sd, int(crew))
				if not d.has("gen"):
					continue
				tried += 1
				if not d["gen"]["devices"].any(func(dv): return dv["kind"] == "ledge_lever"):
					continue
				dealt += 1
				var res := LevelSolver.solve(d, int(crew))
				if res.get("ok", false):
					won += 1
				else:
					var w := String(res.get("state", "?")) + ":" + String(res.get("why", "")).left(30)
					why[w] = int(why.get(w, 0)) + 1
		print("  %-10s dealt with a ledge %d/%d, solved %d  %s" % [LevelGen.tier_info(t)["name"], dealt, tried, won,
			str(why) if not why.is_empty() else ""])
		# (Pro's one-deep wings seldom have a back room to seal: there the gate falls back to plates)
		_ok("%s: ledge jobs are dealt (a back room to seal)" % LevelGen.tier_info(t)["name"], dealt > 0 and (t == 1 or dealt * 2 >= tried),
			"%d/%d" % [dealt, tried])
		_ok("%s: the bots solve the ledge jobs (crouch, vault, lever)" % LevelGen.tier_info(t)["name"], won * 10 >= dealt * 8,
			"%d/%d" % [won, dealt])
	LevelGen.unregister("ledge_lever")
	_ok("ledge: the forced kind is gone again (the registry's own odds are back)",
		float(LevelGen.registry()["ledge_lever"]["odds"][1]) < 1.0)


# ---------------------------------------------------------------- solved jobs (the fairness gate)

var _replay: Array = []      # a few solved jobs to replay through the real game


func _solved(n: int) -> void:
	print("== fairness gate: %d jobs x 4 tiers x crews 1-4 (solver bot, echoes, real Level sim)" % n)
	var sharp_ok := true
	for t in LevelGen.TIER_COUNT:
		var dd := LevelGen.generate(t, 4242 + t, 2)
		sharp_ok = sharp_ok and GuardSmarts.sharp_for(dd) == (t >= 1)
	_ok("sharper guards (evidence, team search, guarding the cuffed): on from PRO up, off on CASING", sharp_ok)
	var slack_by_tier := []
	for t in LevelGen.TIER_COUNT:
		GuardSmarts.tally = {}
		var T: Dictionary = LevelGen.tier_info(t)
		var firsts := 0
		var tries := 0
		var dealt := 0
		var pol: Array = []
		var crack: Array = []
		var loops: Array = []
		var ms: Array = []
		var loop_s: Array = []
		var reasons := {}
		for crew in range(1, 5):
			for i in n:
				var sd := 5000 + i * 101 + crew * 7
				var got := false
				for k in 4:       # (deal() tries up to 8 seeds; count how often the first one passes)
					var rep := {}
					var tu := Time.get_ticks_msec()
					var full := LevelGen.tune(t, (sd + k * 7919) & LevelGen.SEED_MASK, crew, rep)
					ms.append(Time.get_ticks_msec() - tu)
					tries += 1
					if full < 0:
						var why := String(rep.get("reason", "?")).get_slice(":", 0).left(40)
						reasons[why] = int(reasons.get(why, 0)) + 1
						continue
					if k == 0:
						firsts += 1
					got = true
					dealt += 1
					pol.append(float(rep["tuned_police_slack"]))
					crack.append(float(rep["tuned_crack_budget"]))
					loops.append(int(rep["loops"]))
					loop_s.append(int(rep["tuned_loop"]))
					if int(rep["loops"]) < 2:
						failures += 1
						print("FAIL  %s crew %d seed %d: won in ONE loop (no echoes needed)" % [T["name"], crew, sd])
					if _replay.size() < 6 and (i == 0) and (crew == 2 or crew == 4 or (crew == 1 and t == 0)):
						_replay.append([t, full, crew])
					break
				if not got:
					print("      %s crew %d seed %d: no passing job in 4 seeds" % [T["name"], crew, sd])
		var total := n * 4
		print("  %-10s first-seed pass %d/%d (%.0f%%)  dealt %d/%d  loops %s  loop %s s  police slack %s s  crack budget %s s  solve %s ms" % [
			T["name"], firsts, total, 100.0 * firsts / maxf(total, 1), dealt, total, _range(loops), _range(loop_s), _range(pol),
			_range(crack), _range(ms)])
		if not reasons.is_empty():
			print("      fail reasons: %s" % str(reasons))
		if not GuardSmarts.tally.is_empty():
			print("      sharper guards reacted: %s" % str(GuardSmarts.tally))
		_ok("%s: every job dealt (a passing seed within 4)" % T["name"], dealt == total)
		_ok("%s: first seed passes most of the time" % T["name"], firsts * 10 >= total * 6, "%d/%d" % [firsts, total])
		if not crack.is_empty():
			_ok("%s: crack budget >= the tier's %.1f s" % [T["name"], T["crack"]], crack.min() >= float(T["crack"]) - 0.01,
				"min %.1f" % crack.min())
			_ok("%s: police slack >= %.1f s" % [T["name"], T["police_min"]], pol.min() >= float(T["police_min"]), "min %.1f" % pol.min())
		slack_by_tier.append([_mean(crack), _mean(pol)])
	for t in range(1, LevelGen.TIER_COUNT):
		_ok("%s leaves less room than %s (crack budget)" % [LevelGen.tier_info(t)["name"], LevelGen.tier_info(t - 1)["name"]],
			slack_by_tier[t][0] < slack_by_tier[t - 1][0], "%.1f < %.1f" % [slack_by_tier[t][0], slack_by_tier[t - 1][0]])


# ---------------------------------------------------------------- the real game

## Replays the solver's inputs through game.sim_tick (the code every PC runs): same WON.
func _game_replay() -> void:
	print("== solved jobs replayed in the real game")
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	for job in _replay:
		var t: int = job[0]
		var full: int = job[1]
		var crew: int = job[2]
		var d := LevelGen.generate(t, full, crew)
		var rep := LevelSolver.solve(d, crew)
		game.set_players(crew)
		game.run_cmd("level", (LevelGen.JOB0 + t) | (full << 8))
		var same: bool = game.level.def.get("hash", 0) == d["hash"]
		var log: Array = rep.get("frames", [])
		for li in log.size():
			game.start_turn()
			var lanes: Array = log[li]
			var k := 0
			while game.is_playing() and k < 60 * 400:
				var ins: Array = []
				for lane in lanes:
					var fr: PackedInt32Array = lane
					ins.append(fr[k] if k < fr.size() else Actor.NEUTRAL)
				game.sim_tick(ins)
				k += 1
			if game.state_name() != "BRIEFING":
				break
		_ok("%s crew %d (%s): the solver's plan wins in the real game too" % [LevelGen.tier_info(t)["name"], crew, d["name"]],
			same and rep.get("ok", false) and game.state_name() == "WON", "%s after %d loops" % [game.state_name(), game.loop_no])
