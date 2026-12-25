extends SceneTree
## Debug one forced-pup contract the way twist_fair_sample.gd deals it, verbose.
##   godot --headless --path . -s res://tests/playtest/pup_debug.gd -- --no-save --tier=1 --i=1 [--v=1]

var args := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=")
			args[kv[0]] = kv[1]
	if args.get("naive", "0") == "1":
		LevelSolver.pup_aware = false     # the old bots, blind to the pup (A/B)
	_main.call_deferred()


func _main() -> void:
	var i0 := int(args.get("i", "0"))
	var ok := 0
	var ms := 0
	for i in range(i0, i0 + int(args.get("n", "1"))):
		var r := _one(i)
		ok += int(r[0])
		ms += int(r[1])
	print("TOTAL %d / %d proven, %d ms" % [ok, int(args.get("n", "1")), ms])
	quit(0)


func _one(i: int) -> Array:
	var t := int(args.get("tier", "1"))
	var many := args.has("n")
	var sd := Level.h3(i, "twist-fair", t) & LevelGen.SEED_MASK
	var crew := int(args["crew"]) if args.has("crew") else 1 + (i / 4) % 4
	var r := LevelGen.deal_ex(t, crew, sd, true, 8, 0, 15)
	var full: int = r[0]
	if args.get("bonus", "0") == "1":
		var tn := (Twists.strip(full) >> LevelGen.SEED_BITS) & LevelGen.TUNE_MASK
		var lq := tn & 63
		var pq := (tn >> 6) & 255
		lq = mini(63, lq + maxi(2, (lq + 4) / 5))
		pq = mini(255, pq + 6)
		full = (full & LevelGen.SEED_MASK) | ((lq | (pq << 6)) << LevelGen.SEED_BITS)
	var f1 := Twists.with_twist(full, Twists.DOG)
	var d := LevelGen.generate(t, f1, crew)
	var rows: Array = (d["map"] as Array).duplicate()
	var pup: Dictionary = d["guards"][int(d["twist"]["guard"])]
	if not many:
		print("pup ", pup)
	for gd in d["guards"]:
		if not many:
			print("guard ", gd.get("type", "guard"), " ", gd.get("path", gd.get("pos", "")))
	var y := int(pup["path"][0][1])
	var row: String = rows[y]
	for x in range(int(pup["path"][0][0]), int(pup["path"][1][0]) + 1):
		row = row.substr(0, x) + "P" + row.substr(x + 1)
	rows[y] = row
	for k in (0 if many else rows.size()):
		print("%2d %s" % [k, rows[k]])
	var p := d.duplicate(true)
	var tn := (Twists.strip(f1) >> LevelGen.SEED_BITS) & LevelGen.TUNE_MASK
	if tn != 0:
		p["loop_seconds"] = maxi((tn & 63) * 5, LevelGen.MIN_LOOP_S)
	var t0 := Time.get_ticks_msec()
	var rep := LevelSolver.solve(p, crew, {"human": true, "verbose": args.get("v", "0") == "1"})
	var ms := Time.get_ticks_msec() - t0
	if args.get("plain", "0") == "1":
		var d0 := LevelGen.generate(t, r[0], crew)
		d0["loop_seconds"] = p["loop_seconds"]
		var r0 := LevelSolver.solve(d0, crew, {"human": true})
		print("PLAIN %d ok=%s loop %s s ticks=%s alarm %s police_left %s" % [i, r0["ok"], p["loop_seconds"], r0.get("plan_ticks"), r0.get("alarm_tick"), r0.get("police_left")])
		print("PUP   %d ok=%s alarm %s police_left %s" % [i, rep["ok"], rep.get("alarm_tick"), rep.get("police_left")])
	var pr: Dictionary = rep.get("prof", {})
	print("RESULT %d crew %d ok=%s reason=%s loops=%s ticks=%s  %d ms (step %d ms, sneak %d ms, plans %d in %d ms, grab %d ms)" % [i, crew, rep["ok"], rep["reason"], rep.get("loops"), rep.get("plan_ticks"), ms,
		int(pr.get("step", 0)) / 1000, int(pr.get("sneak", 0)) / 1000, int(pr.get("pup_plans", 0)), int(pr.get("pup_plan", 0)) / 1000, int(pr.get("pup_grab", 0)) / 1000])
	return [rep["ok"], ms]
