extends "res://tests/playtest/playtest.gd"
## Headless studies against the current build (cuffs, spotter terminal, blind cracking).
## Run: godot --headless --path . --script res://tests/playtest/study2.gd -- noshots


func _main() -> void:
	game.test_mode = true
	_lockpick_models()
	_budgets()
	_ghost_freed_drift()
	_solo_cuffed_wait()
	var f := FileAccess.open("res://tests/playtest/study2_log.txt", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	quit()


## sighted: aim at the shown zone. blind: must see the glow once per zone, then aim at the remembered spot.
func _crack_time(blind: bool, sigma: float, mem: float, rng: RandomNumberGenerator) -> Array:
	var lp := Lockpick.new()
	lp.blind = blind
	var t := 0.4
	var misses := 0
	var known := not blind
	var aim := lp.zone + (rng.randfn(0.0, mem) if blind else 0.0)
	var cur_pin := -1
	var prev := lp.needle
	var bias := 0.0
	var guard := 0
	var last_zone := lp.zone
	while not lp.done and guard < 60 * 120:
		guard += 1
		if lp.zone != last_zone:
			last_zone = lp.zone
			known = not blind
			aim = lp.zone
		lp.update(1.0 / 60.0)
		t += 1.0 / 60.0
		var spd := lp.speed * (0.8 if blind else 1.0)
		if not known:
			if lp.in_zone():
				known = true
				aim = clampf(lp.zone + rng.randfn(0.0, mem), 0.01, 0.99)
				prev = lp.needle
				bias = rng.randfn(0.0, sigma) * spd
			continue
		var target := clampf(aim + bias, 0.01, 0.99)
		if (prev - target) * (lp.needle - target) <= 0.0 and not (blind and lp.in_zone() and false):
			var before := lp.pin
			lp.press()
			if not lp.done and lp.pin <= before:
				misses += 1
			bias = rng.randfn(0.0, sigma) * spd
			t += 0.1
		prev = lp.needle
	return [t, misses]


func _lockpick_models() -> void:
	say("== Lockpick: sighted (spotter) vs blind, simulated humans, 400 tries each")
	for row in [["good", 0.035, 0.02], ["average", 0.06, 0.035], ["casual", 0.09, 0.05]]:
		for blind in [false, true]:
			var rng := RandomNumberGenerator.new()
			rng.seed = 11
			var ts: Array = []
			var ms := 0
			for i in 400:
				var r := _crack_time(blind, row[1], row[2], rng)
				ts.append(r[0])
				ms += r[1]
			ts.sort()
			say("  %-8s %-7s median %.1fs  p90 %.1fs  misses/crack %.1f" % [row[0], "BLIND" if blind else "spotter", ts[200], ts[360], ms / 400.0])


func _try(lvl: int, n: int, setup: Array, rob: Array) -> String:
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
		s = "loop ran out (" + str(game.caught_log) + ")"
	return s


func _budget(name: String, lvl: int, n: int, setup: Array, mk: Callable) -> void:
	var best := -1.0
	var why := ""
	var w := 0.0
	while w <= 25.0:
		var r := _try(lvl, n, setup, mk.call(w))
		if r == "WON":
			best = w
		elif best >= 0.0 and why == "":
			why = r
		w += 0.5
	say("  %s: max time at the safe %.1f s  (beyond that: %s)" % [name, best, why])


func _budgets() -> void:
	say("== Time budget for cracking (reference routes, bot walks axis-aligned)")
	var l1p := [V(2, 13)]
	var l1q := [V(2, 9), V(28, 9), V(28, 13), V(25, 13)]
	var rob1 := func(w): return [V(2, 9), V(18, 9), V(18, 5), V(19, 5), {"wait": w}, {"crack": 1}, {"use": 1}, V(18, 5), V(18, 9), V(28, 9), V(28, 13), V(19, 13)]
	_budget("L1 duo", 0, 2, [[l1p, l1q]], func(w): return [rob1.call(w), []])
	_budget("L1 solo", 0, 1, [[l1p], [l1q]], func(w): return [rob1.call(w)])
	var l2a1 := [V(13, 2), {"use": 1}, V(13, 6), {"throw": V(0, 1)}, V(27, 6), {"until": 10.0}, {"use": 1}]
	var l2b1 := [V(2, 6), {"until": 10.05}, V(2, 10), V(10, 10), V(10, 14)]
	_budget("L2 duo", 1, 2, [[l2a1, l2b1]], func(w): return [[V(2, 6), {"until": 10.05}, V(2, 10), V(13, 10), V(13, 12), {"use": 1}, V(13, 11), V(24, 11),
		{"use": 1}, V(24, 13), V(24, 14), V(27, 14), {"wait": w}, {"crack": 1}, {"use": 1}, V(24, 14), V(24, 11), V(3, 11), V(3, 14)], []])
	var l3a1 := [V(2, 8), V(10, 8), V(10, 5), V(11, 3), {"use": 1}, V(11, 5), V(11, 13), V(14, 13)]
	var l3b1 := [V(2, 8), V(11, 8), V(11, 13), V(26, 13)]
	# robber waits at (19,7) for the guard to be heading away; departure relative to crack end
	_budget("L3 duo", 2, 2, [[l3a1, l3b1]], func(w): return [[], [V(2, 8), V(12, 8), V(12, 7), {"until": 10.2}, V(24, 7), V(24, 3), {"wait": w}, {"crack": 1}, {"use": 1}, V(24, 7),
		V(19, 7), {"until": _next_gap(15.0 + w)}, V(7, 7), V(7, 8), V(3, 8), V(3, 12)]])


## L3 guard: safe departure windows found by scanning (see earlier study): ~14-20.5, 23.5-25.5 ...
func _next_gap(t: float) -> float:
	for g in [[14.0, 20.5], [23.5, 25.5], [32.0, 34.0], [37.5, 40.0]]:
		if t <= g[1]:
			return maxf(t, g[0])
	return t


## A ghost gets caught, a live player frees it: does the rest of its run still work?
func _ghost_freed_drift() -> void:
	say("== Ghost cuffed then freed: does it still do its job?")
	# L1 duo. Loop 1: B goes to plate q. Loop 2: A shoves ghost B1 off course? Simpler: L3 camera.
	# L3: loop 1 A flips lever (camera off) and walks east past the camera to plate r.
	var a1 := [V(2, 8), V(10, 8), V(10, 5), V(11, 3), {"use": 1}, V(11, 5), V(11, 8), V(26, 8), V(26, 13)]
	begin(2, 2)
	var sts := start()
	run([a1, []], sts, 99999)
	say("  loop1 end: %s, A1 rec %.1fs" % [game.state_name(), game.recordings[0]["frames"].size() / 60.0])
	# loop 2: B flips the lever back at 8 s so the camera catches ghost A1; then B runs over and frees it.
	sts = start()
	var b := [V(2, 8), V(10, 8), V(10, 5), V(11, 3), {"until": 8.0}, {"use": 1}, V(11, 5), V(11, 8), V(24, 8)]
	var freed_at := -1
	var guard := 0
	while game.is_playing() and guard < 5000:
		guard += 1
		var ins := bot_inputs([[], b], sts)
		var g: Actor = game.ghosts[0]
		if g.cuffed and game.lives[1].position.distance_to(g.position) < 40.0:
			ins[1] = Actor.encode(0, 0, 0, true, false, false)
		game.sim_tick(ins)
		if freed_at < 0 and game.last_event.contains("freed"):
			freed_at = game.tick
	var g2: Actor = game.ghosts[0]
	say("  caught: %s; freed at %.1fs; ghost A1 ends at cell %s (its loop-1 run ended at (26,13)); state %s" % [
		str(game.caught_log), freed_at / 60.0, str(g2.cell()), game.state_name()])
	status("after")


## Solo: you get cuffed and nobody can free you. How long until something happens?
func _solo_cuffed_wait() -> void:
	say("== Solo player cuffed by the L3 guard")
	begin(2, 1)
	var sts := start()
	run([[V(2, 8), V(16, 8)]], sts, 99999)
	var cuffed_at: int = game.tick
	var a: Actor = game.lives[0]
	say("  cuffed=%s at %.1fs" % [str(a.cuffed), cuffed_at / 60.0])
	run([[]], sts, 99999)
	status("then")
	say("  waited %.1fs in cuffs before the card" % ((game.tick - cuffed_at) / 60.0))
