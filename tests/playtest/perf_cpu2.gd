extends "res://tests/playtest/perf_probe.gd"
## GPU: frame-time cost of the minimap (2D Level redraw every frame) and the HUD redraw. L3 FP.
## Run: godot --path . --script res://tests/playtest/perf_cpu2.gd

func _m(tag: String) -> void:
	var r: Dictionary = await _drive_frames(240, func(i): return sin(i / 60.0) * 1.2)
	rep(tag, r)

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
		await _m("L%d baseline" % (lvl + 1))
		game.level.set_process(false)
		game.minimap_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		await _m("L%d minimap frozen" % (lvl + 1))
		game.hud.set_process(false)
		await _m("L%d +HUD not redrawn" % (lvl + 1))
		game.hud.set_process(true)
		game.level.set_process(true)
		game.minimap_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var t0 := Time.get_ticks_usec()
		for i in 60:
			game.sim_tick([Actor.NEUTRAL])
		say("  sim_tick avg: %.3f ms" % ((Time.get_ticks_usec() - t0) / 60000.0))
	var f := FileAccess.open("res://tests/playtest/perf_cpu2_log.txt", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	quit()
