extends SceneTree
## How long LevelGen.deal() takes per tier (the host proves every dealt job), and where it goes.
##   godot --headless --path . -s res://tests/playtest/deal_profile.gd -- --no-save [n=6] [tiers=0,1,2,3] [mods=0]
## Prints per tier: median / worst deal time, seeds tried, time in generate / static checks / solver.

func _initialize() -> void:
	var n := 6
	var tiers: Array = [0, 1, 2, 3]
	var mods := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("n="):
			n = int(a.substr(2))
		elif a.begins_with("tiers="):
			tiers = []
			for s in a.substr(6).split(","):
				tiers.append(int(s))
		elif a.begins_with("mods="):
			mods = int(a.substr(5))
	for t in tiers:
		var times: Array = []
		var crew := 2
		for i in n:
			var seed: int = (1000 + i * 7717 + t * 31) & LevelGen.SEED_MASK
			LevelGen.prof = {}
			LevelGen._cache.clear()
			var t0 := Time.get_ticks_usec()
			var full := LevelGen.deal(t, crew, seed, true, 8, mods)
			var ms := (Time.get_ticks_usec() - t0) / 1000.0
			times.append(ms)
			print("  tier %d seed %d -> %d  %.0f ms  %s" % [t, seed, full & LevelGen.SEED_MASK, ms, LevelGen.prof])
		times.sort()
		print("TIER %d  median %.0f ms  worst %.0f ms" % [t, times[times.size() / 2], times[-1]])
	quit()
