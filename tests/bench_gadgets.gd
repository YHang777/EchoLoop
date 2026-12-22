extends "res://tests/shots_gadget_look.gd"
## Targeted gadget-VFX bench (GPU, not headless): the worst case of 4 players + 12 echoes
## all using gadgets at once (16 placed effects, smoke clouds, a stream of bursts) against
## the same room and camera without them. Prints the average / p95 GPU and CPU frame times
## and the slowest frame right after the effects first appear (a shader compile would show
## there; GadgetModels.warm pre-compiles them behind the briefing card).
## Run:  godot --path . --script res://tests/bench_gadgets.gd -- --no-save

const FRAMES := 240


func _measure(n: int, bursts := false) -> Dictionary:
	var vp: RID = game.local_view().vp.get_viewport_rid()      # the 3D view (a SubViewport)
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var gpu: Array = []
	var cpu: Array = []
	var fx = game.prog.gadgets_fx
	for i in n:
		var t0 := Time.get_ticks_usec()
		if bursts and i % 4 == 0:
			var p := Heist3D.p3(Level.center(Vector2i(3 + (i / 4) % 11, 2 + (i / 8) % 5)), 0.2)
			fx.burst(p, GadgetModels.accent(GadgetModels.ACCENT.keys()[i % 15]), float(i % 3), 30, 0.6, 1.0, 0.04)
		await process_frame
		cpu.append((Time.get_ticks_usec() - t0) / 1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	return {"gpu": _stats(gpu.slice(10)), "cpu": _stats(cpu.slice(10)), "first": cpu.slice(0, 10).max()}


func _stats(a: Array) -> Dictionary:
	var s := a.duplicate()
	s.sort()
	var sum := 0.0
	for x in s:
		sum += float(x)
	return {"avg": sum / maxf(s.size(), 1), "p95": s[int(s.size() * 0.95)] if not s.is_empty() else 0.0}


func _shots() -> void:
	await _wait(5)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_kit_room_t("bank", [])
	var A: Actor = game.lives[0]
	_at(game.lives[1], Vector2i(1, 7))
	_at(A, Vector2i(1, 4))
	_ticks2(2, func(_i): return [_face(0.0), N])
	_tp(0.0, -0.18)
	await _wait(60)                                      # the warm-up and the curtain finish
	var base := await _measure(FRAMES)
	# 16 users: one placed effect each, plus 4 smoke clouds and a burst every 4th frame
	var gear: Gear = game.level.gear
	var t: int = game.level.tick - 90          # 1.5 s into every effect (the sim does not tick here)
	var kinds := ["emp", "decoy", "jam", "veil", "anchor", "cam", "goo", "line", "magnet", "dart",
		"emp", "jam", "decoy", "veil", "emp", "anchor"]
	for i in kinds.size():
		var c := Vector2i(3 + (i % 6) * 2, 1 + (i / 6) * 3)
		var p := Level.center(c)
		var e := {"k": kinds[i], "pos": p, "t0": t, "until": t + 6000, "by": "E%d" % i, "r": 80.0}
		match kinds[i]:
			"cam":
				e["dir"] = 0.0
				e["fov"] = Gadgets.CAM_FOV
				e["r"] = Gadgets.CAM_R[0]
			"line", "magnet", "dart":
				e["to"] = p + Vector2(96, 0)
			"jam":
				e["r"] = Gadgets.JAM_R[0]
		gear.fx.append(e)
	var args := OS.get_cmdline_user_args()
	if args.has("low"):
		GameSettings.inst().set_value("particles", 0, false)      # Particle density: Low (not saved)
	if args.has("nofx"):
		gear.fx.clear()
	for i in (0 if args.has("noclouds") else 4):
		gear.clouds.append({"pos": Level.center(Vector2i(4 + i * 3, 6)), "until": t + 6000, "r": Gadgets.SMOKE_R[0], "t0": t})
	var loaded := await _measure(FRAMES, true)
	await _snap("gadget_bench_worst_case")
	# the same effects built a second time (materials long compiled): node building alone
	var keep: Array = gear.fx.duplicate()
	var keep_c: Array = gear.clouds.duplicate()
	gear.fx.clear()
	gear.clouds.clear()
	await _wait(30)
	gear.fx.append_array(keep)
	gear.clouds.append_array(keep_c)
	var again := await _measure(20)
	print("BENCH gadgets (16 users, %d frames each, %s)" % [FRAMES, RenderingServer.get_video_adapter_name()])
	print("  baseline   GPU avg %.3f ms  p95 %.3f   CPU avg %.3f ms  p95 %.3f" % [base["gpu"]["avg"], base["gpu"]["p95"], base["cpu"]["avg"], base["cpu"]["p95"]])
	print("  16 users   GPU avg %.3f ms  p95 %.3f   CPU avg %.3f ms  p95 %.3f" % [loaded["gpu"]["avg"], loaded["gpu"]["p95"], loaded["cpu"]["avg"], loaded["cpu"]["p95"]])
	print("  delta      GPU avg %+.3f ms   CPU avg %+.3f ms" % [loaded["gpu"]["avg"] - base["gpu"]["avg"], loaded["cpu"]["avg"] - base["cpu"]["avg"]])
	print("  first frames with every effect: slowest %.2f ms; rebuilt (no compile possible) %.2f ms; baseline %.2f ms" % [loaded["first"], again["first"], base["first"]])
	quit()
