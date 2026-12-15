extends "res://tests/playtest/bench.gd"
## GPU cost of each render feature: H3 (museum) and H4 (biggest), 4 players, 12 echoes,
## live FP at 1920x1080. Run: godot --path . --resolution 1920x1080 --script res://tests/playtest/perf_gpu.gd -- --no-save


func _main() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await _wait(20)
	_sim_loop()
	say("== GPU feature costs (3D viewport GPU ms)  %s" % RenderingServer.get_video_adapter_name())
	for li in [2, 3]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		setup_heist(li, rng)
		prerecord(wander_plans(rng, 4), 60.0)
		_drive = true
		await _wait(60)
		say("-- H%d" % (li + 1))
		var vp: SubViewport = game.local_view().vp
		var env: Environment = game.heist._env_node.environment
		var lk := func(i): look(sin(i / 70.0) * 2.0, -0.08)
		await measure("high (as shipped)", 2.5, lk)
		vp.msaa_3d = Viewport.MSAA_2X
		await measure("msaa 2x", 2.5, lk)
		vp.msaa_3d = Viewport.MSAA_DISABLED
		await measure("msaa off", 2.5, lk)
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		await measure("msaa off + fxaa", 2.5, lk)
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		vp.msaa_3d = Viewport.MSAA_4X
		env.ssao_enabled = false
		await measure("ssao off", 2.5, lk)
		env.ssao_enabled = true
		env.volumetric_fog_enabled = false
		await measure("volumetric fog off", 2.5, lk)
		env.volumetric_fog_enabled = true
		RenderingServer.environment_set_volumetric_fog_volume_size(48, 48)
		await measure("vol fog 48^3", 2.5, lk)
		RenderingServer.environment_set_volumetric_fog_volume_size(64, 64)
		env.glow_enabled = false
		await measure("glow off", 2.5, lk)
		env.glow_enabled = true
		vp.positional_shadow_atlas_size = 0
		await measure("point shadows off", 2.5, lk)
		vp.positional_shadow_atlas_size = 2048
		RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
		await measure("shadow filter hard", 2.5, lk)
		RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
		vp.scaling_3d_scale = 0.75
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		await measure("fsr1 0.75", 2.5, lk)
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		vp.scaling_3d_scale = 0.67
		await measure("fsr2 0.67 (msaa off)", 2.5, lk)
		vp.scaling_3d_scale = 1.0
		await measure("fsr2 native AA", 2.5, lk)
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.msaa_3d = Viewport.MSAA_4X
		# all off
		vp.msaa_3d = Viewport.MSAA_DISABLED
		env.ssao_enabled = false
		env.volumetric_fog_enabled = false
		vp.positional_shadow_atlas_size = 0
		await measure("low-ish (all off)", 2.5, lk)
		vp.msaa_3d = Viewport.MSAA_4X
		env.ssao_enabled = true
		env.volumetric_fog_enabled = true
		vp.positional_shadow_atlas_size = 2048
		_drive = false
	var f := FileAccess.open("res://tests/playtest/perf_gpu_log.txt", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	quit()
