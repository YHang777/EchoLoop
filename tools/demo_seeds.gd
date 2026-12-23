extends SceneTree
## Pins the Casing jobs the browser demo deals (scripts/demo_mode.gd PINNED): the solver bot
## proves them here, so the browser never runs it.
##   godot --headless --path . -s res://tools/demo_seeds.gd -- --no-save [count]
## Paste the printed array into DemoMode.PINNED. Re-run after a level-generator change
## (tests/demo_test.gd fails when a pinned job no longer proves).


func _initialize() -> void:
	var n := 8
	for a in OS.get_cmdline_user_args():
		if a.is_valid_int():
			n = int(a)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261223
	var out: Array = []
	while out.size() < n:
		var sd := rng.randi() & LevelGen.SEED_MASK
		if LevelGen.landmark_for(0, sd) >= 0:
			continue
		var r := LevelGen.deal_ex(0, 1, sd, true, 8, 0, 15)   # (every district)
		if not bool(r[1]) or LevelGen.landmark_for(0, int(r[0]) & LevelGen.SEED_MASK) >= 0:
			continue
		out.append(int(r[0]))
		print("pinned %d: seed %d -> full %d" % [out.size(), sd, int(r[0])])
	print("PINNED := ", out)
	quit()
