extends SceneTree
## Heist twists vs the fairness gate (docs/LEVELGEN.md "Twists"): how many twisted jobs are
## provably winnable, before and after LevelGen.fair_twist.
##   godot --headless --path . -s res://tests/playtest/twist_fair_sample.gd -- --no-save --tier=2 --n=40 [--from=0] [--crew=0]
##   godot ... -- --no-save --daily=60 [--day0=20800]
## --twist=K forces one twist (2: the guard pup) instead of cycling; with --daily it keeps only
## the days whose twist is K (scanning on from day0 until n such days). --quick=1 skips the
## "played" checks (proof only). Each line reports the first proof's solver time. --naive=1:
## the old solver bots that ignore the guard pup (LevelSolver.pup_aware = false), for A/B.
## Contracts: per sample a fresh layout seed, the twist forced (cycling power / pup / safe /
## bonus), crew cycling 1-4 (or --crew). Per sample:
##   plain   LevelGen.deal_ex (no twist): the proven plain job and its tuned clocks
##   before  the old pipeline: the twist put on that job unchanged. "proof" = twist_proof (the
##           gate's strict clock; the safe already moved), "played" = the bot on the level as
##           played (scaled loop, the twist's real ticks)
##   after   fair_twist: kept / softened (+clock) / dropped; the played check on its job
## Daily: the date's job and twist (Modes), before = the old deal + the twist, after = deal_ex
## with the twist rule (the twist is kept; an unprovable layout moves to the next seed).

var args := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=")
			args[kv[0]] = kv[1]
	if args.get("naive", "0") == "1":
		LevelSolver.pup_aware = false     # the old bots, blind to the pup (A/B)
	_main.call_deferred()


func _played(t: int, crew: int, full: int) -> bool:
	if args.get("quick", "0") == "1":
		return false
	var d := LevelGen.generate(t, full, crew)
	return bool(LevelSolver.solve(d.duplicate(true), crew, {"human": true}).get("ok", false))


func _main() -> void:
	var t0 := Time.get_ticks_msec()
	if args.has("daily"):
		_daily(int(args["daily"]), int(args.get("day0", "20800")))
	else:
		_contracts(int(args.get("tier", "2")), int(args.get("n", "20")), int(args.get("from", "0")), int(args.get("crew", "0")))
	print("done in %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	quit(0)


func _contracts(t: int, n: int, from: int, crew_fix: int) -> void:
	var c := {"n": 0, "plain_fail": 0, "b_proof": 0, "b_played": 0, "a_kept": 0, "a_clock": 0, "a_soft": 0, "a_power": 0, "a_drop": 0, "a_played": 0, "a_twisted": 0}
	var per := {}
	for i in range(from, from + n):
		var sd := Level.h3(i, "twist-fair", t) & LevelGen.SEED_MASK
		var tw := int(args["twist"]) if args.has("twist") else 1 + i % 4
		var crew := crew_fix if crew_fix > 0 else 1 + (i / 4) % 4
		LevelGen._cache.clear()
		var r := LevelGen.deal_ex(t, crew, sd, true, 8, 0, 15)
		if not bool(r[1]):
			c["plain_fail"] += 1
			print("%d t%d crew %d tw %d: no plain job" % [i, t, crew, tw])
			continue
		var full: int = r[0]
		var f1 := Twists.with_twist(full, tw)
		var eff := int(LevelGen.generate(t, f1, crew).get("twist", {}).get("id", 0))     # (no room: the power cut)
		var rep := {}
		var tq := Time.get_ticks_msec()
		var fa := LevelGen.fair_twist(t, crew, full, tw, 0, rep)
		var ms := Time.get_ticks_msec() - tq
		c["ms"] = int(c.get("ms", 0)) + ms
		var b_proof: bool = rep["first"] == "ok"
		var b_played := _played(t, crew, f1)
		var a_played := b_played if fa == f1 else _played(t, crew, fa)
		c["n"] += 1
		c["b_proof"] += int(b_proof)
		c["b_played"] += int(b_played)
		c["a_played"] += int(a_played)
		c["a_" + {"kept": "kept", "clock": "clock", "soft": "soft", "power": "power", "dropped": "drop"}[rep["result"]]] += 1
		c["a_twisted"] += int(not Twists.dropped(fa))
		var k := String(Twists.info(eff)["id"])
		if not per.has(k):
			per[k] = [0, 0, 0, 0, 0]     # n, before proof, before played, after twisted, after played
		per[k][0] += 1
		per[k][1] += int(b_proof)
		per[k][2] += int(b_played)
		per[k][3] += int(not Twists.dropped(fa))
		per[k][4] += int(a_played)
		print("%d t%d crew %d %s: before proof %s played %s | after %s (%s / %s / %s) played %s  [fair_twist %d ms]" % [i, t, crew, k, b_proof, b_played,
			rep["result"], rep["first"], rep.get("clock", "-"), rep.get("soft", "-"), a_played, ms])
		if rep.has("power"):
			print("    power instead: %s" % rep["power"])
	print("SUMMARY tier %d: %s" % [t, c])
	for k in per:
		print("  %s: %s" % [k, per[k]])


func _daily(n: int, day0: int) -> void:
	var c := {"n": 0, "b_proof": 0, "b_played": 0, "a_proven": 0, "a_played": 0, "a_soft": 0, "a_moved_seed": 0, "a_kept_twist": 0, "a_full": 0, "a_full_same_seed": 0}
	var day := day0 - 1
	for i in n:
		day += 1
		if args.has("twist"):
			while Modes.daily_twist(day) != int(args["twist"]):
				day += 1
		var t := Modes.daily_tier(day)
		var sd := Modes.daily_seed(day)
		var tw := Modes.daily_twist(day)
		var crew := 1 + i % 4
		LevelGen._cache.clear()
		var r := LevelGen.deal_ex(t, crew, sd, true, 8, 0, 15)       # the old deal (then game.twisted added the twist)
		var full: int = r[0]
		var f1 := Twists.with_twist(full, tw)
		var b_proof := bool(r[1]) and bool(LevelGen.twist_proof(t, crew, f1).get("ok", false))
		var b_played := bool(r[1]) and _played(t, crew, f1)
		var tq := Time.get_ticks_msec()
		var ra := LevelGen.deal_ex(t, crew, sd, true, 8, 0, 15, tw)
		var ms := Time.get_ticks_msec() - tq
		c["ms"] = int(c.get("ms", 0)) + ms
		var fa: int = ra[0]
		var a_played := bool(ra[1]) and (b_played if fa == f1 else _played(t, crew, fa))
		c["n"] += 1
		c["b_proof"] += int(b_proof)
		c["b_played"] += int(b_played)
		c["a_proven"] += int(ra[1])
		c["a_played"] += int(a_played)
		c["a_soft"] += int(Twists.soft_of(fa))
		c["a_moved_seed"] += int((fa & LevelGen.SEED_MASK) != (full & LevelGen.SEED_MASK))
		c["a_kept_twist"] += int(Twists.of_seed(fa) == tw)
		var full_str := bool(ra[1]) and Twists.of_seed(fa) == tw and not Twists.soft_of(fa)
		c["a_full"] += int(full_str)
		c["a_full_same_seed"] += int(full_str and (fa & LevelGen.SEED_MASK) == (full & LevelGen.SEED_MASK))
		print("day %d t%d crew %d %s: before proof %s played %s | after proven %s soft %s seed %s played %s" % [day, t, crew,
			Twists.info(tw)["id"], b_proof, b_played, ra[1], Twists.soft_of(fa), "same" if (fa & LevelGen.SEED_MASK) == (full & LevelGen.SEED_MASK) else "moved", a_played])
		print("    deal_ex %d ms" % ms)
	print("SUMMARY daily: %s" % c)
