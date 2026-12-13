extends "res://tests/playtest/playtest.gd"
## Headless: how long may the safe-cracking take before the reference solution fails?
## Also: duo gold-bar run, and Enter-truncation of the partner's ghost.
## Run: godot --headless --path . --script res://tests/playtest/budget.gd -- noshots


func _main() -> void:
	game.test_mode = true
	say("== Lockpick time budget (max seconds at the safe that still wins)")
	var l1p := [V(2, 13)]
	var l1q := [V(2, 9), V(28, 9), V(28, 13), V(25, 13)]
	if false: _budget("L1 duo", 0, 2, [[l1p, l1q]], func(w): return [[V(2, 9), V(18, 9), V(18, 5), V(19, 5), {"wait": w}, {"crack": 1}, {"use": 1}, V(18, 5), V(18, 9), V(28, 9), V(28, 13), V(19, 13)], []], 0)
	if false: _budget("L1 solo", 0, 1, [[l1p], [l1q]], func(w): return [[V(2, 9), V(18, 9), V(18, 5), V(19, 5), {"wait": w}, {"crack": 1}, {"use": 1}, V(18, 5), V(18, 9), V(28, 9), V(28, 13), V(19, 13)]], 0)
	var l2a1 := [V(13, 2), {"use": 1}, V(13, 6), {"throw": V(0, 1)}, V(27, 6), {"until": 10.0}, {"use": 1}]
	var l2b1 := [V(2, 6), {"until": 10.05}, V(2, 10), V(10, 10), V(10, 14)]
	if false: _budget("L2 duo", 1, 2, [[l2a1, l2b1]], func(w): return [[V(2, 6), {"until": 10.05}, V(2, 10), V(13, 10), V(13, 12), {"use": 1}, V(13, 11), V(24, 11),
		{"use": 1}, V(24, 13), V(24, 14), V(27, 14), {"wait": w}, {"crack": 1}, {"use": 1}, V(24, 14), V(24, 11), V(3, 11), V(3, 14)], []], 0)
	var l3a1 := [V(2, 8), V(10, 8), V(10, 5), V(11, 3), {"use": 1}, V(11, 5), V(11, 13), V(14, 13)]
	var l3b1 := [V(2, 8), V(11, 8), V(11, 13), V(26, 13)]
	for back in []:
		var b: float = back
		_budget("L3 duo (wait for guard until %.1f)" % b, 2, 2, [[l3a1, l3b1]], func(w): return [[], [V(2, 8), V(12, 8), V(12, 7), {"until": 10.2}, V(24, 7), V(24, 3), {"wait": w}, {"crack": 1}, {"use": 1}, V(24, 7),
			V(19, 7), {"until": b}, V(7, 7), V(7, 8), V(3, 8), V(3, 12)]], 1)
	pass

	say("== Duo L1 loop 2: A robs, B grabs the gold bar")
	for gw in [0.0, 2.0, 4.0, 8.0]:
		begin(0, 2)
		var sts := start()
		run([l1p, l1q], sts, 99999)
		sts = start()
		var a := [V(2, 9), V(18, 9), V(18, 5), V(19, 5), {"wait": 5.0}, {"crack": 1}, {"use": 1}, V(18, 5), V(18, 9), V(28, 9), V(28, 13), V(19, 13)]
		var bb := [V(2, 10), V(18, 10), V(18, 5), V(16, 5), {"wait": gw}, {"use": 1}, V(18, 5), V(18, 10), V(28, 10), V(28, 13), V(19, 13)]
		run([a, bb], sts, 99999)
		status("B waits %.0fs then grabs gold" % gw)
		say("    B cell %s held %s" % [str(game.lives[1].cell()), str(game.lives[1].held)])

	say("== Enter in duo: A ends the loop early, B's ghost is cut short")
	begin(0, 2)
	var s2 := start()
	run([[V(2, 13), {"end": 1}], l1q], s2, 99999)
	for r in game.recordings:
		var p: PackedVector2Array = r["path"]
		say("  rec %s%d: %.1fs, ends at cell %s" % [r["player"], r["loop"], r["frames"].size() / 60.0, str(Level.cell_of(p[p.size() - 1]))])
	var f := FileAccess.open("res://tests/playtest/budget_log.txt", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	quit()


func _try(lvl: int, n: int, setup: Array, rob: Array, rob_loop_idx: int) -> String:
	begin(lvl, n)
	for plans in setup:
		var sts := start()
		run(plans, sts, 99999)
		if game.state_name() != "BRIEFING":
			return "setup " + game.state_name()
	var sts := start()
	run(rob, sts, 99999)
	var s: String = game.state_name()
	if s == "FAILED":
		s += ": " + game.message.split("\n")[0]
	elif s == "BRIEFING":
		s = "loop ran out"
	return s


func _budget(name: String, lvl: int, n: int, setup: Array, mk: Callable, rob_idx: int) -> void:
	var best := -1.0
	var why := ""
	var w := 0.0
	while w <= 30.0:
		var r := _try(lvl, n, setup, mk.call(w), rob_idx)
		if r == "WON":
			best = w
		elif best >= 0.0 and why == "":
			why = r
		w += 0.5
	say("  %s: max lockpick time %.1f s  (then: %s)" % [name, best, why])


## L3: which "wait for the guard" times work on the way back?
func _guard_windows() -> void:
	var l3a1 := [V(2, 8), V(10, 8), V(10, 5), V(11, 3), {"use": 1}, V(11, 5), V(11, 13), V(14, 13)]
	var l3b1 := [V(2, 8), V(11, 8), V(11, 13), V(26, 13)]
	var ok: Array = []
	var t := 14.0
	while t < 40.0:
		var r := _try(2, 2, [[l3a1, l3b1]], [[], [V(2, 8), V(12, 8), V(12, 7), {"until": 10.2}, V(24, 7), V(24, 3), {"crack": 1}, {"use": 1}, V(24, 7),
			V(19, 7), {"until": t}, V(7, 7), V(7, 8), V(3, 8), V(3, 12)]], 1)
		ok.append("%.1f:%s" % [t, "ok" if r == "WON" else r.substr(0, 14)])
		t += 0.5
	say("  L3 crossing-the-guard departure times (instant crack): " + ", ".join(ok))
