extends "res://tests/playtest/playtest.gd"
## GPU perf + camera/model probe (playtester tool, does not change game code).
## Run: godot --path . --script res://tests/playtest/perf_probe.gd
## Walks a scripted route in real time (sim at 60 Hz via physics_frame), with vsync off,
## measuring frame time, draw calls, primitives and node counts in FP and TP, and takes
## close-up shots of the player model, ghost and guard.

var walk_fwd := 1
var walk_strafe := 0
var stats_lines: Array = []


func _initialize() -> void:
	shots = true
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_main.call_deferred()


func _drive_frames(n: int, yaw_fn: Callable) -> Dictionary:
	var dts: Array = []
	var dc := 0.0
	var prims := 0.0
	var objs := 0.0
	var t0 := Time.get_ticks_usec()
	var last := t0
	for i in n:
		await process_frame
		var now := Time.get_ticks_usec()
		dts.append((now - last) / 1000.0)
		last = now
		var v = game.local_view()
		v.yaw = yaw_fn.call(i)
		dc += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	dts.pop_front()
	var sorted := dts.duplicate()
	sorted.sort()
	var tot := 0.0
	for d in dts:
		tot += d
	var avg := tot / dts.size()
	return {"avg_ms": avg, "fps": 1000.0 / avg, "p99_ms": sorted[int(sorted.size() * 0.99)],
		"max_ms": sorted[-1], "draw_calls": dc / n, "prims": prims / n, "objects": objs / n}


func _sim_loop() -> void:
	# advance the deterministic sim once per physics tick, walking with the camera yaw
	while true:
		await physics_frame
		if game.state_name() != "PLAYING":
			continue
		var v = game.local_view()
		var f := Actor.encode(walk_fwd, walk_strafe, Actor.yaw_to_q(v.yaw), false, false, false)
		game.sim_tick([f])


func rep(tag: String, r: Dictionary) -> void:
	var s := "%-28s fps=%6.1f avg=%5.2fms p99=%5.2fms max=%6.2fms draws=%5.0f prims=%7.0f objs=%4.0f nodes=%d" % [tag, r["fps"],
		r["avg_ms"], r["p99_ms"], r["max_ms"], r["draw_calls"], r["prims"], r["objects"],
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT)]
	say(s)


func _scene_census() -> void:
	var c := {"MeshInstance3D": 0, "MultiMeshInstance3D": 0, "OmniLight3D": 0, "SpotLight3D": 0, "Label3D": 0,
		"shadow_lights": 0, "outlined_meshes": 0}
	var stack: Array = [game]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var k := n.get_class()
		if c.has(k):
			c[k] += 1
		if n is Light3D and (n as Light3D).shadow_enabled:
			c["shadow_lights"] += 1
		if n is MeshInstance3D and n.material_override is ShaderMaterial and n.material_override.next_pass != null:
			c["outlined_meshes"] += 1
	say("  census: " + str(c))


func _main() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await _wait(10)
	say("== window " + str(DisplayServer.window_get_size()) + "  adapter: " + RenderingServer.get_video_adapter_name())
	_sim_loop()
	for lvl in [0, 2]:
		begin(lvl, 1)
		await _wait(30)
		var r: Dictionary = await _drive_frames(240, func(i): return 0.0)
		rep("L%d briefing overhead" % (lvl + 1), r)
		start()
		game.freeze_ticks = 0
		walk_fwd = 0
		await _wait(20)
		_scene_census()
		for tp in [false, true]:
			game.third_person = tp
			var name := "TP" if tp else "FP"
			r = await _drive_frames(360, func(i): return sin(i / 60.0) * 1.2)
			rep("L%d %s idle, looking around" % [lvl + 1, name], r)
		# walk around in FP then TP
		walk_fwd = 1
		for tp in [false, true]:
			begin(lvl, 1)
			start()
			game.freeze_ticks = 0
			game.third_person = tp
			r = await _drive_frames(300, func(i): return 0.0 if i < 150 else PI / 2)
			rep("L%d %s walking" % [lvl + 1, "TP" if tp else "FP"], r)
		walk_fwd = 0
	# ---- screenshots
	begin(0, 1)
	start()
	game.freeze_ticks = 0
	walk_fwd = 1
	game.third_person = false
	look(0.0, -0.05)
	await _wait(90)
	walk_fwd = 0
	await snap("p_fp_corridor")
	game.third_person = true
	await snap("p_tp_corridor")
	look(PI, -0.05)
	await snap("p_tp_back_to_wall")
	look(PI / 2, -0.4)
	await snap("p_tp_look_down")
	look(-PI / 2, 0.5)
	await snap("p_tp_look_up")
	# close-ups of the player model: freeze game camera updates and place the camera ourselves
	var a = game.local_view().actor
	var ch: Dictionary = game.heist._chars[a.get_instance_id()]
	var node: Node3D = ch["root"]
	var center: Vector3 = node.global_position + Vector3(0, 0.7, 0)
	game.set_process(false)
	var cam: Camera3D = game.local_view().cam
	cam.cull_mask = 0xFFFFF
	for ang in [0.0, 0.8, PI, -PI / 2]:
		var dir := Vector3(sin(node.rotation.y + ang), 0, cos(node.rotation.y + ang))
		cam.global_position = center - dir * 2.0 + Vector3(0, 0.5, 0)
		cam.look_at(center, Vector3.UP)
		await _wait(5)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OUT + "p_model_%d.png" % int(rad_to_deg(ang)))
	game.set_process(true)
	# L3 guard
	begin(2, 1)
	start()
	game.freeze_ticks = 0
	await _wait(10)
	game.third_person = false
	if game.heist._guards.size() > 0:
		var g: Node3D = game.heist._guards[0]["root"]
		game.set_process(false)
		await _wait(2)
		var gc := g.global_position + Vector3(0, 1.0, 0)
		var gd := Vector3(sin(g.rotation.y), 0, cos(g.rotation.y))
		cam.global_position = gc - gd * 3.0 + Vector3(0, 0.4, 0)
		cam.look_at(gc, Vector3.UP)
		await _wait(5)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OUT + "p_guard.png")
		game.set_process(true)
	walk_fwd = 1
	look(0.0, -0.05)
	await _wait(120)
	walk_fwd = 0
	await snap("p_l3_fp")
	game.third_person = true
	await snap("p_l3_tp")
	var f := FileAccess.open("res://tests/playtest/perf_log.txt", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	quit()
