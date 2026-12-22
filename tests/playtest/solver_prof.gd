extends SceneTree
## Solver hot spots on one dealt layout:  ... -s res://tests/playtest/solver_prof.gd -- --no-save tier=3 seed=8810
func _initialize() -> void:
	var t := 3
	var seed := 8810
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tier="): t = int(a.substr(5))
		if a.begins_with("seed="): seed = int(a.substr(5))
	var d := LevelGen.generate(t, seed, 2)
	var t0 := Time.get_ticks_usec()
	var rep := LevelSolver.solve(d, 2)
	print("total %d ms  pass %s  ok %s  prof %s  plan_ticks %s" % [(Time.get_ticks_usec() - t0) / 1000, rep.get("pass"), rep.get("ok"), rep.get("prof"), rep.get("plan_ticks")])
	quit()
