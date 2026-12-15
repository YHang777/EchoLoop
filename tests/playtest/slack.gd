extends "res://tests/playtest/playtest.gd"
## Round-2 headless: slack of every reference solution (loop time, police time, safe-crack budget),
## with and without Police Scanner + Carry Harness.
## Run: godot --headless --path . --script res://tests/playtest/slack.gd -- noshots


func _measure(name: String, lvl: int, n: int, loops: Array, tools := 0, wait := 0.0) -> Dictionary:
	game.prog.persist = false
	begin(lvl, n)
	if game.level.gear and tools:
		for s in 4:
			game.level.gear.tools[s] = int(game.level.gear.tools[s]) | tools
	var out := {"name": name, "loops": []}
	for li in loops.size():
		var plans: Array = loops[li].duplicate(true)
		if li == loops.size() - 1 and wait > 0.0:
			for p in plans:
				for k in p.size():
					if p[k] is Dictionary and p[k].has("crack"):
						p.insert(k, {"wait": wait})
						break
		var sts := start()
		var done_at: Array = []
		for i in n:
			done_at.append(-1)
		var alarm_at := -1
		var g := 0
		while game.is_playing() and g < 20000:
			g += 1
			game.sim_tick(bot_inputs(plans, sts))
			if alarm_at < 0 and game.level.police_ticks > 0:
				alarm_at = game.tick
			for i in n:
				if done_at[i] < 0 and i < plans.size() and sts[i]["step"] >= plans[i].size() and not sts[i].has("path"):
					done_at[i] = game.tick
			# end the loop once everyone's plan is done (like pressing Enter), except the last loop
			if li < loops.size() - 1 and not done_at.has(-1):
				break
		var last_done := 0
		for d in done_at:
			last_done = maxi(last_done, d)
		out["loops"].append({"state": game.state_name(), "tick": game.tick, "last_done": last_done, "alarm": alarm_at,
			"police_left": game.level.police_ticks, "loop_ticks": game.loop_ticks})
		if game.is_playing():
			game._end_loop()
		finish_loop()
		if game.state_name() != "BRIEFING":
			break
	out["state"] = game.state_name()
	out["max_loops"] = game.max_loops()
	return out


func _report(r: Dictionary) -> void:
	var parts: Array = []
	for i in r["loops"].size():
		var l: Dictionary = r["loops"][i]
		parts.append("L%d: plan %.1fs/%.0fs%s" % [i + 1, l["last_done"] / 60.0, l["loop_ticks"] / 60.0,
			("  alarm@%.1fs escape@%.1fs police_left=%.1fs" % [l["alarm"] / 60.0, l["tick"] / 60.0, l["police_left"] / 60.0]) if l["alarm"] >= 0 else ""])
	say("  %-34s -> %s (max loops %d) | %s" % [r["name"], r["state"], r["max_loops"], " | ".join(parts)])


func _budget(name: String, lvl: int, n: int, loops: Array, tools := 0) -> void:
	var lo := 0.0
	var hi := 40.0
	if _measure(name, lvl, n, loops, tools, 0.01)["state"] != "WON":
		say("  %-34s crack budget: reference fails" % name)
		return
	for it in 12:
		var mid := (lo + hi) / 2.0
		if _measure(name, lvl, n, loops, tools, mid)["state"] == "WON":
			lo = mid
		else:
			hi = mid
	say("  %-34s safe-crack budget: %.1f s (a careful human needs ~5-8 s, worst ~12-29 s)" % [name, lo])


func _main() -> void:
	game.test_mode = true
	var l1p := [V(2, 13)]
	var l1q := [V(2, 9), V(28, 9), V(28, 13), V(25, 13)]
	var l1r := [V(2, 9), V(18, 9), V(18, 5), V(19, 5), {"crack": 1}, {"use": 1}, V(18, 5), V(18, 9), V(28, 9), V(28, 13), V(19, 13)]
	var l2a1 := [V(13, 2), {"use": 1}, V(13, 6), {"throw": V(0, 1)}, V(27, 6), {"until": 10.0}, {"use": 1}]
	var l2b1 := [V(2, 6), {"until": 10.05}, V(2, 10), V(10, 10), V(10, 14)]
	var l2a2 := [V(2, 6), {"until": 10.05}, V(2, 10), V(13, 10), V(13, 12), {"use": 1}, V(13, 11), V(24, 11),
		{"use": 1}, V(24, 13), V(24, 14), V(27, 14), {"crack": 1}, {"use": 1}, V(24, 14), V(24, 11), V(3, 11), V(3, 14)]
	var l3a1 := [V(2, 8), V(10, 8), V(10, 5), V(11, 3), {"use": 1}, V(11, 5), V(11, 13), V(14, 13)]
	var l3b1 := [V(2, 8), V(11, 8), V(11, 13), V(26, 13)]
	var l3rob := [V(2, 8), V(12, 8), V(12, 7), {"until": 10.2}, V(24, 7), V(24, 3), {"crack": 1}, {"use": 1}, V(24, 7),
		V(19, 7), {"until": 20.2}, V(7, 7), V(7, 8), V(3, 8), V(3, 12)]
	var P := h4_plans()
	var cases := [
		["H1 duo", 0, 2, [[l1p, l1q], [l1r, []]]],
		["H1 solo", 0, 1, [[l1p], [l1q], [l1r]]],
		["H1 quad (1 loop)", 0, 4, [[l1p, l1q, l1r, []]]],
		["H2 duo", 1, 2, [[l2a1, l2b1], [l2a2, []]]],
		["H3 duo", 2, 2, [[l3a1, l3b1], [[], l3rob]]],
		["H3 trio (1 loop)", 2, 3, [[l3a1, l3b1, l3rob]]],
		["H4 duo", 3, 2, P["duo"]],
		["H4 solo", 3, 1, P["solo"]],
	]
	say("== Slack: plan time vs loop, police time left at escape (base gear)")
	for c in cases:
		_report(_measure(c[0], c[1], c[2], c[3]))
	say("== Same with Police Scanner + Carry Harness on every seat")
	var T: int = Gear.T_SCANNER | Gear.T_HARNESS
	for c in cases:
		_report(_measure(c[0] + " +scan+harness", c[1], c[2], c[3], T))
	say("== Safe-crack time budget (wait inserted before the crack in the final loop)")
	for c in cases:
		_budget(c[0], c[1], c[2], c[3])
	for c in cases:
		_budget(c[0] + " +scan+harness", c[1], c[2], c[3], T)
	var f := FileAccess.open("res://tests/playtest/slack_log.txt", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	quit()
