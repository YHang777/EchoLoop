extends "res://tests/run_tests.gd"
## Design-review probes (docs/playtest/DESIGN_REVIEW.md). Headless, never touches the save.
##   godot --headless --path . -s res://tests/playtest/design_probe.gd -- --no-save [variety N] [solve N] [bypass]
## variety: N dealt layouts per tier (crew 2 and 4): device mixes, vaults, themes, guard types, size,
##          and how many distinct "puzzle signatures" exist.
## solve:   N solved jobs per tier x crew 1/2/4: loops, clocks, crack budget, police slack, what
##          the echo bodies do (stand on a plate vs a timed action), idle share of the loop.
## bypass:  can one player get past a dealt laser gate with a single gadget (no echo)?

var out: Array = []
var N := Actor.NEUTRAL


func _p(s: String) -> void:
	print(s)
	out.append(s)


func _arg(args: Array, key: String, dflt: int) -> int:
	var i := args.find(key)
	return int(args[i + 1]) if i >= 0 and i + 1 < args.size() and str(args[i + 1]).is_valid_int() else dflt


func _run_all() -> void:
	game.prog.persist = false
	var args := Array(OS.get_cmdline_user_args())
	if args.has("variety"):
		_variety(_arg(args, "variety", 50))
	margins = args.has("margins")
	if args.has("solve"):
		_solve(_arg(args, "solve", 4))
	if args.has("bypass"):
		_bypass()
	var f := FileAccess.open("res://tests/playtest/design_probe_log.txt", FileAccess.READ_WRITE if FileAccess.file_exists("res://tests/playtest/design_probe_log.txt") else FileAccess.WRITE)
	f.seek_end()
	f.store_string("\n".join(out) + "\n")
	quit(0)


func _bump(d: Dictionary, k, n := 1) -> void:
	d[k] = int(d.get(k, 0)) + n


func _top(d: Dictionary, total: int) -> String:
	var ks := d.keys()
	ks.sort_custom(func(a, b): return int(d[a]) > int(d[b]))
	var parts: Array = []
	for k in ks:
		parts.append("%s %d%%" % [k, roundi(100.0 * int(d[k]) / maxf(1, total))])
	return ", ".join(parts)


func _variety(n: int) -> void:
	for crew in [2, 4]:
		_p("== Variety: %d dealt layouts per tier, crew %d (static generate, no solve)" % [n, crew])
		for t in 4:
			var gates := {}
			var vaults := {}
			var styles := {}
			var gtypes := {}
			var extras := {}
			var sig_full := {}
			var sig_set := {}
			var rooms := 0.0
			var area := 0.0
			var posts := 0.0
			var cams := 0.0
			var guards := 0.0
			var plate_share := 0.0
			for i in n:
				var sd := (i * 104729 + 17) & LevelGen.SEED_MASK
				var d := LevelGen.generate(t, sd, crew)
				var g: Dictionary = d["gen"]
				_bump(styles, g["style"])
				rooms += int(g["rooms"])
				area += int(g["w"]) * int(g["h"])
				posts += int(g["posts"])
				cams += (d.get("cameras", []) as Array).size()
				guards += (d["guards"] as Array).size()
				for gd in d["guards"]:
					_bump(gtypes, str(gd.get("type", "guard")))
				var seq: Array = []
				var kinds_set := {}
				var plate_like := 0
				var gate_n := 0
				for dv in g["devices"]:
					var k := str(dv["kind"])
					var role := str(LevelGen.registry().get(k, {}).get("role", "?"))
					if role == "gate":
						_bump(gates, k)
						gate_n += 1
						if k in ["plate_door", "laser_plate", "deadman_door"]:
							plate_like += 1
					elif role == "vault":
						_bump(vaults, k)
					else:
						_bump(extras, k)
					seq.append(k)
					kinds_set[k] = true
				plate_share += float(plate_like) / maxf(1, gate_n)
				_bump(sig_full, "|".join(PackedStringArray(seq)))
				var ks := kinds_set.keys()
				ks.sort()
				_bump(sig_set, ",".join(PackedStringArray(ks)))
			var gate_total := 0
			for k in gates:
				gate_total += int(gates[k])
			_p("  %s: rooms %.1f, area %.0f tiles, plate posts %.1f, guards %.1f, cams %.1f" % [
				LevelGen.TIERS[t]["name"], rooms / n, area / n, posts / n, guards / n, cams / n])
			_p("    gate kinds: " + _top(gates, gate_total))
			_p("    plate-type gates (plate / laser plate / dead-man) share: %d%%" % roundi(100.0 * plate_share / n))
			_p("    vaults: " + _top(vaults, n))
			_p("    extras: " + _top(extras, n))
			_p("    themes: " + _top(styles, n))
			_p("    guard types: " + _top(gtypes, maxi(1, roundi(guards))))
			_p("    distinct device sequences: %d / %d; distinct device SETS: %d / %d" % [sig_full.size(), n, sig_set.size(), n])
			var top_set := ""
			var top_n := 0
			for k in sig_set:
				if int(sig_set[k]) > top_n:
					top_n = int(sig_set[k])
					top_set = k
			_p("    most common set (%d%%): %s" % [roundi(100.0 * top_n / n), top_set])


var margins := false


func _solve(n: int) -> void:
	_p("== Solver: %d dealt jobs per tier x crew (tuned clocks, what echoes do)" % n)
	for t in 4:
		for crew in [1, 2, 4]:
			var acc := {"ok": 0, "loops": 0.0, "loop_s": 0.0, "police_s": 0.0, "slack": 0.0, "crack": 0.0, "esc": 0.0,
				"alarm": 0.0, "post": 0, "press": 0, "sync": 0, "shuttle": 0, "rob": 0, "bot_loop": 0.0, "bot_slack": 0.0, "bot_n": 0, "ms": 0.0, "bodies": 0.0, "minslack": 99.0, "mincrack": 99.0}
			for i in n:
				var sd := (i * 7919 + 101 + t * 31) & LevelGen.SEED_MASK
				var d := LevelGen.generate(t, sd, crew)
				if not ExtractCheck.issues(d, crew, 0).is_empty():
					continue
				var rep := {}
				var t0 := Time.get_ticks_msec()
				var full := LevelGen.tune(t, sd, crew, rep)
				acc["ms"] += Time.get_ticks_msec() - t0
				if full < 0:
					continue
				acc["ok"] += 1
				acc["loops"] += int(rep.get("loops_planned", 0))
				acc["loop_s"] += float(rep["tuned_loop"])
				acc["police_s"] += float(rep["tuned_police"])
				acc["slack"] += float(rep["tuned_police_slack"])
				acc["crack"] += float(rep["tuned_crack_budget"])
				acc["minslack"] = minf(acc["minslack"], float(rep["tuned_police_slack"]))
				acc["mincrack"] = minf(acc["mincrack"], float(rep["tuned_crack_budget"]))
				acc["esc"] += float(rep["escape_tick"]) / 60.0
				acc["alarm"] += float(rep["alarm_tick"]) / 60.0
				acc["bodies"] += int(rep.get("bodies", 0))
				if margins:
					var rb := {}
					if LevelGen.tune(t, sd, crew, rb, {}, false) >= 0:
						acc["bot_n"] += 1
						acc["bot_loop"] += float(rep["tuned_loop"]) - float(rb["tuned_loop"])
						acc["bot_slack"] += float(rep["tuned_police"]) - float(rb["tuned_police"])
				var s := LevelSolver.new()
				s.def = d
				s.crew = crew
				for tk in s._tasks():
					var k := str(tk.get("t", "?"))
					if acc.has(k):
						acc[k] += 1
			var k2: int = maxi(1, int(acc["ok"]))
			var tot: int = maxi(1, int(acc["post"]) + int(acc["press"]) + int(acc["sync"]) + int(acc["shuttle"]))
			_p("  %-10s crew %d: proved %d/%d  loops %.1f  loop %.0fs  escape@%.1fs (idle tail %.1fs)  police %.1fs (alarm@%.1fs)  slack %.1fs (min %.1f)  crack budget %.1fs (min %.1f)  echo tasks: stand %d%% / timed press %d%% / sync %d%% / moving %d%%  solve %.1fs%s" % [
				LevelGen.TIERS[t]["name"], crew, acc["ok"], n, acc["loops"] / k2, acc["loop_s"] / k2, acc["esc"] / k2,
				(acc["loop_s"] - acc["esc"]) / k2, acc["police_s"] / k2, acc["alarm"] / k2, acc["slack"] / k2, acc["minslack"],
				acc["crack"] / k2, acc["mincrack"], roundi(100.0 * int(acc["post"]) / tot), roundi(100.0 * int(acc["press"]) / tot),
				roundi(100.0 * int(acc["sync"]) / tot), roundi(100.0 * int(acc["shuttle"]) / tot), acc["ms"] / 1000.0 / maxi(1, n),
				("  human-vs-bot margin: loop +%.1fs, police +%.1fs" % [acc["bot_loop"] / maxi(1, acc["bot_n"]), acc["bot_slack"] / maxi(1, acc["bot_n"])]) if margins else ""])


## One live player, a single gadget, standing at a dealt laser gate: are they through?
func _bypass() -> void:
	_p("== Gadget bypass of dealt laser gates (1 player, guards and cameras removed, no echo)")
	for gid in ["grapple_line", "emp_puck"]:
		var tried := 0
		var through := 0
		var notes: Array = []
		for t in [1, 2, 3]:
			for i in 40:
				if tried >= 12:
					break
				var sd := (i * 104729 + 17) & LevelGen.SEED_MASK
				var d := LevelGen.generate(t, sd, 1)
				var gate = null
				for dv in d["gen"]["devices"]:
					if str(dv["kind"]) in ["laser_plate", "breaker_laser"]:
						gate = dv
						break
				if gate == null:
					continue
				var cells: Array = gate.get("lasers", [])
				if cells.is_empty():
					for lz in _lasers_near(d, gate):
						cells.append(lz)
				if cells.is_empty():
					continue
				tried += 1
				game.run_cmd("loadout", 0)
				game.run_cmd("kit", Gear.encode_kit(0, [[Gadgets.gid(gid), 2], [0, 0], [0, 0]], 0))
				_room(d, 1, {"guards": [], "cameras": []})
				var lc: Vector2i = cells[1] if cells.size() > 1 else cells[0]
				var a: Actor = game.lives[0]
				var start := lc + Vector2i(-2 if gid == "emp_puck" else -1, 0)
				_put(a, start)
				var active0: bool = _laser_live(lc)
				var walk := Actor.encode(1, 0, Actor.yaw_to_q(0.0), false, false, false)
				game.sim_tick([N | Gear.slot_bits(0)])
				_ticks(150, func(_t): return [walk if gid == "emp_puck" else N])
				var past: bool = a.cell().x > lc.x and game.level.police_ticks < 0 and not game.level.alarm
				if active0 and past and game.is_playing():
					through += 1
				elif notes.size() < 3:
					notes.append("%s seed %d: at %s (gate x %d) laser live %s state %s" % [LevelGen.TIERS[t]["name"], sd, a.cell(), lc.x, active0, game.state_name()])
		_p("  %s: past a live laser gate solo in %d / %d dealt jobs %s" % [gid, through, tried, ("; " + "; ".join(PackedStringArray(notes))) if not notes.is_empty() else ""])
	game.run_cmd("loadout", 0)


func _lasers_near(d: Dictionary, gate: Dictionary) -> Array:
	var outc: Array = []
	var gx: Array = d["gen"]["gate_x"]
	var rows: Array = d["map"]
	for x in gx:
		for y in rows.size():
			var ch := str(rows[y])[x] if x < str(rows[y]).length() else "#"
			var info = d["legend"].get(ch, null)
			if info is Dictionary and str(info.get("type", "")) == "laser":
				outc.append(Vector2i(x, y))
		if not outc.is_empty():
			return outc
	return outc


func _laser_live(c: Vector2i) -> bool:
	for lz in game.level.lasers:
		if lz["cell"] == c:
			return bool(lz["active"])
	return false
