extends "res://tests/playtest/perf_probe.gd"
## GPU: which render features cost the most? (L3, FP, idle look-around). Toggles at runtime only.
## Run: godot --path . --script res://tests/playtest/perf_ablate.gd

func _main() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await _wait(10)
	_sim_loop()
	begin(2, 1)
	start()
	game.freeze_ticks = 0
	walk_fwd = 0
	game.third_person = false
	await _wait(30)
	var yf := func(i): return sin(i / 60.0) * 1.2
	rep("baseline", await _drive_frames(300, yf))
	var env: Environment = game.heist._env_node.environment
	var omnis: Array = []
	var stack: Array = [game]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is OmniLight3D and n.shadow_enabled:
			omnis.append(n)
	for l in omnis: l.shadow_enabled = false
	rep("no omni shadows (%d)" % omnis.size(), await _drive_frames(300, yf))
	for l in omnis: l.shadow_enabled = true
	env.volumetric_fog_enabled = false
	rep("no volumetric fog", await _drive_frames(300, yf))
	env.volumetric_fog_enabled = true
	env.ssao_enabled = false
	rep("no SSAO", await _drive_frames(300, yf))
	env.ssao_enabled = true
	var outl: Array = []
	stack = [game]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is MeshInstance3D and n.material_override is ShaderMaterial and n.material_override.next_pass != null:
			outl.append([n.material_override, n.material_override.next_pass])
	for o in outl: o[0].next_pass = null
	rep("no outline pass (%d mats)" % outl.size(), await _drive_frames(300, yf))
	for l in omnis: l.shadow_enabled = false
	env.volumetric_fog_enabled = false
	rep("no outline+omni shadow+fog", await _drive_frames(300, yf))
	var f := FileAccess.open("res://tests/playtest/perf_ablate_log.txt", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	quit()
