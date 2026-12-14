extends "res://tests/playtest/playtest.gd"
## Balance probe: every heist x crew size with the reference plans (run_tests.ref_plans):
## result, escape time, police time left, safe-crack budget, and the one-loop try.
## Run: godot --headless --path . --script res://tests/playtest/balance.gd -- noshots [heist]


func _run(h: int, n: int, loops: Array, wait := 0.0) -> Dictionary:
	game.prog.persist = false
	begin(h, n)
	var out := {"alarm": -1, "tick": 0, "left": 0, "caught": []}
	for li in loops.size():
		var plans: Array = loops[li].duplicate(true)
		if li == loops.size() - 1 and wait > 0.0:
			for p in plans:
				for k in p.size():
					if p[k] is Dictionary and p[k].has("crack"):
						p.insert(k, {"wait": wait})
						break
		var sts := start()
		var g := 0
		while game.is_playing() and g < 20000:
			g += 1
			game.sim_tick(bot_inputs(plans, sts))
			if out["alarm"] < 0 and game.level.police_ticks > 0 and li == loops.size() - 1:
				out["alarm"] = game.tick
		out["caught"] += game.caught_log
		out["tick"] = game.tick
		out["left"] = game.level.police_ticks
		if game.is_playing():
			game._end_loop()
		finish_loop()
		if game.state_name() != "BRIEFING":
			break
	out["state"] = game.state_name()
	out["msg"] = game.message.replace("\n", " ").left(80)
	return out


func _main() -> void:
	game.test_mode = true
	var only := -1
	for a in OS.get_cmdline_user_args():
		if a.is_valid_int():
			only = int(a)
	var crews := [1, 2, 3, 4]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("crew="):
			crews = [int(a.substr(5))]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("wait="):
			var rw := _run(only, crews[0], ref_plans(only, crews[0])["loops"], float(a.substr(5)))
			say("wait %s: %s %s caught %s tick %.1f" % [a.substr(5), rw["state"], rw["msg"], rw["caught"], rw["tick"] / 60.0])
			quit()
			return
	for h in 4:
		if only >= 0 and h != only:
			continue
		var d: Dictionary = game.levels[h]
		say("== %s  loop %ss  police %ss" % [d["name"], d["loop_seconds"], d["police_seconds"]])
		for n in crews:
			var R := ref_plans(h, n)
			var r := _run(h, n, R["loops"])
			var line := "  crew %d: %-8s" % [n, r["state"]]
			if r["state"] == "WON":
				line += " escape %.1fs  police left %.1fs (carry %.1fs)" % [r["tick"] / 60.0, r["left"] / 60.0, (r["tick"] - r["alarm"]) / 60.0]
				# the longest safe-crack every shorter one also gets away with (0.5 s steps)
				var lo := 0.0
				var worst: float = r["left"] / 60.0
				while lo < 25.0:
					var rw := _run(h, n, R["loops"], lo + 0.5)
					if rw["state"] != "WON":
						break
					lo += 0.5
					worst = minf(worst, rw["left"] / 60.0)
				line += "  crack budget %.1fs (police left >= %.1fs)" % [lo, worst]
			else:
				line += " " + str(r["msg"]) + " caught " + str(r["caught"])
			var one := _run(h, n, [R["one"]])
			line += "  | one loop: %s" % one["state"]
			say(line)
	quit()
