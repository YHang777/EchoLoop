extends "res://tests/playtest/bench.gd"
## GPU cost of each render feature on a dealt job or hand-made heist at the current preset:
## the 3D viewport's measured GPU time, averaged over several camera spots, with each feature
## switched off in turn (alternating on / off, so clock drift cancels out).
## Run: godot --path . --resolution 1920x1080 --script res://tests/playtest/gpu_cost.gd -- --no-save [gen=3 | heist=3] [quality=2] [crew=4]

var _rid: RID
var _spots: Array = []


func _gpu_at_spots(frames := 24) -> float:
	var t := 0.0
	var n := 0
	var v: PlayerView = game.local_view()
	for s in _spots:
		_cam.fn = func(_d): v.cam.global_transform = s
		for i in 6:
			await process_frame
		for i in frames:
			await RenderingServer.frame_post_draw
			t += RenderingServer.viewport_get_measured_render_time_gpu(_rid)
			n += 1
	_cam.fn = Callable()
	return t / maxf(n, 1)


func _main() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var li := LevelGen.JOB0 + 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("gen="):
			li = LevelGen.JOB0 + int(a.substr(4))
		elif a.begins_with("heist="):
			li = int(a.substr(6))
		elif a.begins_with("seed="):
			gen_seed = int(a.substr(5))
		elif a.begins_with("crew="):
			crew = int(a.substr(5))
		elif a.begins_with("quality="):
			var st = root.get_node_or_null("Settings")
			if st != null:
				st.set_value("preset", int(a.substr(8)), false)
	await _wait(10)
	_sim_loop()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	setup_heist(li, rng)
	var h: Heist3D = game.heist
	prerecord(wander_plans(rng, game.players.size()), 30.0)
	game.freeze_ticks = 0
	_drive = true
	await _wait(120)
	_drive = false
	var vp: SubViewport = game.local_view().vp
	_rid = vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_rid, true)
	# camera spots: along the fly path, looking ahead
	var pts := fly_path()
	for k in 6:
		var i := int((k + 0.5) * pts.size() / 6.0)
		var p: Vector3 = pts[clampi(i, 0, pts.size() - 1)]
		var q: Vector3 = pts[clampi(i + 2, 0, pts.size() - 1)]
		if q.distance_to(p) < 0.1:
			q = p + Vector3(1, 0, 0)
		_spots.append(Transform3D(Basis(), p).looking_at(p + (q - p).normalized() + Vector3(0, -0.08, 0), Vector3.UP))
	var env: Environment = h._env_node.environment
	var mats := {}
	for mmi in h.find_children("*", "MultiMeshInstance3D", true, false):
		if mmi.material_override is ShaderMaterial:
			mats[mmi] = mmi.material_override
	var plain := Cute.pbr(Color(0.5, 0.5, 0.5))
	var lamp_sh: Array = h._lamps.filter(func(l): return l.shadow_enabled)
	var spots: Array = h.find_children("*", "SpotLight3D", true, false)
	var guard_sh: Array = spots.filter(func(l): return l.shadow_enabled and not (l in lamp_sh))
	var omnis: Array = h.find_children("*", "OmniLight3D", true, false)
	var props: Array = h.find_children("Props", "Node3D", true, false)
	var msaa0 := vp.msaa_3d
	var toggles := {
		"msaa": func(on): vp.msaa_3d = msaa0 if on else Viewport.MSAA_DISABLED,
		"ssao": func(on): env.ssao_enabled = on,
		"glow": func(on): env.glow_enabled = on,
		"volfog": func(on): env.volumetric_fog_enabled = on,
		"depthfog": func(on): env.fog_enabled = on,
		"lamp_shadows": func(on): for l in lamp_sh: l.shadow_enabled = on,
		"guard_shadows": func(on): for l in guard_sh: l.shadow_enabled = on,
		"lamps": func(on): for l in h._lamps: l.visible = on,
		"windows": func(on): for w in h._windows: w["light"].visible = on,
		"omni_lights": func(on): for l in omnis: l.visible = on,
		"surface_shaders": func(on): for m in mats: m.material_override = mats[m] if on else plain,
		"props": func(on): for p in props: p.visible = on,
		"post": func(on): game.local_view().cam.get_node("LookPost").visible = on,
		"probes": func(on): if h._probes: h._probes.visible = on,
		"ceiling": func(on): h._ceiling_root.visible = on,
	}
	var variants := "variants" in OS.get_cmdline_user_args()
	var reps := 2
	for a in OS.get_cmdline_user_args():
		if a.begins_with("reps="):
			reps = int(a.substr(5))
	if variants:
		toggles = {
			"ssao->verylow": func(on): RenderingServer.environment_set_ssao_quality(
				RenderingServer.ENV_SSAO_QUALITY_LOW if on else RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, true, 0.5, 2, 50.0, 300.0),
			"glow bicubic->linear": func(on): RenderingServer.environment_glow_set_use_bicubic_upscale(on),
			"msaa4->2": func(on): vp.msaa_3d = msaa0 if on else Viewport.MSAA_2X,
			"msaa4->smaa": func(on):
				vp.msaa_3d = msaa0 if on else Viewport.MSAA_DISABLED
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if on else Viewport.SCREEN_SPACE_AA_SMAA,
			"lamp range 8->6": func(on): for l in h._lamps: l.spot_range = 8.0 if on else 6.0,
			"lamp specular off": func(on): for l in h._lamps: l.light_specular = 0.5 if on else 0.0,
			"lamp volfog 0": func(on): for l in h._lamps: l.light_volumetric_fog_energy = 0.7 if on else 0.0,
			"glow levels 5 off": func(on): env.set("glow_levels/5", 0.6 if on else 0.0),
			"glow levels 3+5 -> 2+4": func(on):
				env.set("glow_levels/3", 1.0 if on else 0.0); env.set("glow_levels/5", 0.6 if on else 0.0)
				env.set("glow_levels/2", 0.0 if on else 1.0); env.set("glow_levels/4", 0.0 if on else 0.6),
			"half the lamps": func(on): for i in h._lamps.size(): if i % 2 == 1: h._lamps[i].visible = on,
			"volfog 64->48": func(on): RenderingServer.environment_set_volumetric_fog_volume_size(64 if on else 48, 64 if on else 48),
		}
	# only ablate what the preset actually has on: the toggle switches a feature back ON afterwards
	if not env.ssao_enabled:
		toggles.erase("ssao")
	if not env.glow_enabled:
		toggles.erase("glow")
	if not env.volumetric_fog_enabled:
		toggles.erase("volfog")
	if vp.msaa_3d == Viewport.MSAA_DISABLED:
		toggles.erase("msaa")
	if env.ssr_enabled:
		toggles["ssr"] = func(on): env.ssr_enabled = on
	if env.ssil_enabled:
		toggles["ssil"] = func(on): env.ssil_enabled = on
	await _gpu_at_spots()
	var base := await _gpu_at_spots()
	say("== %s  base GPU %.2f ms  (lamps %d, shadowed %d + %d, omni %d, windows %d, draws ~%d)" % [game.level.def["name"], base,
		h._lamps.size(), lamp_sh.size(), guard_sh.size(), omnis.size(), h._windows.size(),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	for k in toggles:
		var d := 0.0
		for r in reps:
			var b0 := await _gpu_at_spots()
			toggles[k].call(false)
			d += b0 - await _gpu_at_spots()
			toggles[k].call(true)
		say("  %-16s %.2f ms" % [k, d / reps])
	var f := FileAccess.open("res://tests/playtest/gpu_cost_log.txt", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	quit()
