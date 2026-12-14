extends "res://tests/playtest/perf_probe.gd"
## GPU: split frame time into script process / physics / render CPU / render GPU (L1 and L3, FP).
## Run: godot --path . --script res://tests/playtest/perf_cpu.gd

func _measure(tag: String) -> void:
	var vp: SubViewport = game.local_view().vp
	var rids := [root.get_viewport_rid(), vp.get_viewport_rid()]
	for r in rids: RenderingServer.viewport_set_measure_render_time(r, true)
	var proc := 0.0; var phys := 0.0; var cpu := [0.0, 0.0]; var gpu := [0.0, 0.0]; var n := 240
	for i in n:
		await process_frame
		game.local_view().yaw = sin(i / 60.0) * 1.2
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		for k in 2:
			cpu[k] += RenderingServer.viewport_get_measured_render_time_cpu(rids[k])
			gpu[k] += RenderingServer.viewport_get_measured_render_time_gpu(rids[k])
	say("%-10s process=%.2fms physics=%.2fms | 3D vp cpu=%.2f gpu=%.2f | root(HUD) cpu=%.2f gpu=%.2f | fps=%.0f" % [tag, proc / n, phys / n,
		cpu[1] / n, gpu[1] / n, cpu[0] / n, gpu[0] / n, Engine.get_frames_per_second()])

func _main() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait(10)
	_sim_loop()
	for lvl in [0, 2]:
		begin(lvl, 1)
		start()
		game.freeze_ticks = 0
		walk_fwd = 0
		await _wait(30)
		await _measure("L%d FP" % (lvl + 1))
		game.hud.visible = false
		await _measure("L%d noHUD" % (lvl + 1))
		game.hud.visible = true
	var f := FileAccess.open("res://tests/playtest/perf_cpu_log.txt", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	quit()
