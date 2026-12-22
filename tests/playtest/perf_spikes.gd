extends "res://tests/playtest/bench.gd"
## The slowest 1% of live first-person frames on a dealt job, with what each one held
## (GPU time of the 3D view, render CPU, script, sim ticks, frame-to-frame spacing).
## Run: godot --path . --resolution 1920x1080 --script res://tests/playtest/perf_spikes.gd -- --no-save [gen=3] [alarm] [tp] [brief] [census]
var census_done := false


## What the camera's frustum holds right now, by node kind and owner (draw-call hunting).
func census() -> void:
	var cam: Camera3D = game.local_view().cam
	var ids := RenderingServer.instances_cull_convex(cam.get_frustum(), cam.get_world_3d().scenario)
	var by := {}
	for id in ids:
		var o = instance_from_id(id)
		if not (o is GeometryInstance3D) or not o.is_visible_in_tree():
			continue
		var k: String = o.get_class()
		if o is MeshInstance3D and o.mesh:
			k += ":" + o.mesh.get_class()
		var p: Node = o.get_parent()
		var lbl := ""
		for d in 3:
			if p == null or p == game.heist:
				break
			lbl = str(p.name).left(14) + "/" + lbl
			p = p.get_parent()
		var dist := cam.global_position.distance_to(o.global_position)
		var bucket := "near" if dist < 12 else ("mid" if dist < 26 else "far")
		k += " " + bucket
		by[k] = by.get(k, 0) + 1
	var keys := by.keys()
	keys.sort_custom(func(a, b): return by[a] > by[b])
	print("CENSUS %d in frustum" % ids.size())
	for k in keys.slice(0, 30):
		print("  %4d  %s" % [by[k], k])


func _main() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await _wait(20)
	_sim_loop()
	var tier := 3
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("gen="):
			tier = int(a.substr(4))
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	setup_heist(LevelGen.JOB0 + tier, rng)
	if not ("brief" in args):
		prerecord(wander_plans(rng, game.players.size()), 60.0)
		game.freeze_ticks = 0
		_drive = true
	game.third_person = "tp" in args
	if "alarm" in args:
		game.level.police_ticks = 9000
		game.level.alarm = true
	await _wait(120)
	var vp_rid: RID = game.local_view().vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	var root_rid: RID = get_root().get_viewport_rid()
	var mm_rid: RID = game.minimap_vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(root_rid, true)
	RenderingServer.viewport_set_measure_render_time(mm_rid, true)
	await RenderingServer.frame_post_draw
	var fr: Array = []
	var last := Time.get_ticks_usec()
	var t0 := last
	var tn := _tick_n
	var i := 0
	census_done = "census" not in args
	while Time.get_ticks_usec() - t0 < 8e6:
		if not ("brief" in args):
			look(sin(i / 70.0) * 2.0, -0.08 + 0.1 * sin(i / 50.0))
		i += 1
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		fr.append({"dt": (now - last) / 1000.0, "gpu": RenderingServer.viewport_get_measured_render_time_gpu(vp_rid),
			"rcpu": RenderingServer.viewport_get_measured_render_time_cpu(vp_rid),
			"root": RenderingServer.viewport_get_measured_render_time_cpu(root_rid) + RenderingServer.viewport_get_measured_render_time_gpu(root_rid) * 0.0,
			"rootg": RenderingServer.viewport_get_measured_render_time_gpu(root_rid),
			"mm": RenderingServer.viewport_get_measured_render_time_cpu(mm_rid) + RenderingServer.viewport_get_measured_render_time_gpu(mm_rid), "scr": (_cam.t_end - _fs.t0) / 1000.0,
			"tk": _tick_n - tn, "i": i, "draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)})
		tn = _tick_n
		last = now
		if fr[-1]["draws"] > 1450 and not census_done:
			census_done = true
			census()
	fr.pop_front()
	var s := fr.duplicate()
	s.sort_custom(func(a, b): return a["dt"] > b["dt"])
	var n := fr.size()
	var med: float = s[n / 2]["dt"]
	print("SPIKES  %d frames  median %.2f ms  p99 %.2f ms" % [n, med, s[n / 100]["dt"]])
	var gsum := 0.0
	for f in fr:
		gsum += f["gpu"]
	print("  mean gpu %.2f" % (gsum / n))
	for f in s.slice(0, maxi(n / 100, 8)):
		print("  dt %6.2f  gpu %5.2f  rcpu %5.2f  scr %5.2f  root cpu %5.2f gpu %5.2f  minimap %5.2f  ticks %d  draws %d  frame %d" % [f["dt"], f["gpu"], f["rcpu"], f["scr"], f["root"], f["rootg"], f["mm"], f["tk"], f["draws"], f["i"]])
	quit()
