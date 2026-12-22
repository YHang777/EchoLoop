extends "res://tests/playtest/bench.gd"
## Headless sim-tick timing: the bench's scenes (crew of 4 + max echoes; hand-made heists with
## the reference echoes, dealt jobs with wanderers), the live loop's inputs recorded once, then
## replayed REPS times through game.sim_tick (identical sim every time) and timed per tick.
## Prints avg / p50 / p90 / p99 / max per scene and, when Level.PROF is filled, per section.
## Run: godot_console --headless --path . -s res://tests/playtest/perf_sim.gd -- --no-save [only=h3,g3] [reps=3]

const REPS := 3


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	game.variant_override = BASE_LAYOUT.duplicate()
	root.add_child(game)
	_main.call_deferred()


func _main() -> void:
	var only := ""
	var reps := REPS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5)
		if a.begins_with("reps="):
			reps = int(a.substr(5))
	var scenes: Array = []
	for i in 4:
		scenes.append(["h%d" % (i + 1), i])
	for t in 4:
		scenes.append(["g%d" % t, LevelGen.JOB0 + t])
	var total := []
	for sc in scenes:
		if only != "" and not (sc[0] in only.split(",")):
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = 99
		game.variant_override = BASE_LAYOUT.duplicate() if sc[1] < 4 else {}
		setup_heist(sc[1], rng)
		prerecord(wander_plans(rng, 4), 30.0)
		var ts: Array = []
		var tsum := 0
		Level.PROF.clear()
		for r in reps:
			start()
			for ins in _replay:
				if not game.is_playing():
					break
				var t0 := Time.get_ticks_usec()
				game.sim_tick(ins)
				var dt := Time.get_ticks_usec() - t0
				ts.append(dt / 1000.0)
				tsum += dt
		ts.sort()
		var n := ts.size()
		var line := "%-3s %-28s ticks %5d  avg %.3f  p50 %.3f  p90 %.3f  p99 %.3f  max %.3f ms" % [sc[0], game.level.def["name"].left(28), n,
			tsum / 1000.0 / n, ts[n / 2], ts[n * 9 / 10], ts[n * 99 / 100], ts[-1]]
		say(line)
		total.append(line)
		var keys: Array = Level.PROF.keys()
		keys.sort()
		for k in keys:
			say("      %-18s %.3f ms/tick" % [k, Level.PROF[k] / 1000.0 / n])
	quit()
