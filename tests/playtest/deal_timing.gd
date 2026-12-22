extends SceneTree
## How long one LevelGen.deal() call takes, per tier, crew and modifier set (the game runs it on a
## worker thread or ahead of time: scripts/predeal.gd; tests/deal_thread_test.gd checks the main thread).
## Run: godot_console --headless --path . -s res://tests/playtest/deal_timing.gd -- --no-save

func _init() -> void:
	var mod_sets := [0, 1 << 1, 0xFF]
	for t in 4:
		for m in mod_sets:
			var times: Array = []
			var unproven := 0
			for s in 12:
				var crew := 1 + (s % 4)
				var t0 := Time.get_ticks_usec()
				LevelGen.deal(t, crew, 1000 + s * 7919, true, 8, m)
				times.append((Time.get_ticks_usec() - t0) / 1000.0)
				if not LevelGen.last_deal_proven:
					unproven += 1
			times.sort()
			print("tier %d mods %3d  median %7.0f ms  max %7.0f ms  unproven %d" % [t, m, times[6], times[-1], unproven])
	quit(0)
