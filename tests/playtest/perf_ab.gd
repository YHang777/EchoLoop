extends "res://tests/playtest/bench.gd"
## Interleaved A/B ablation of the live first-person loop on a dealt job (crew 4, max echoes):
## each feature off vs on in alternating short segments (clock / thermal drift cancels out).
## Run: godot --path . --resolution 1920x1080 --script res://tests/playtest/perf_ab.gd -- --no-save [gen=3] [alarm] [tablet] [reps=3] [only=feature,feature]

var freeze_map := false


func seg(secs: float, each: Callable) -> Dictionary:
	var vp_rid: RID = game.local_view().vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	await RenderingServer.frame_post_draw
	var last := Time.get_ticks_usec()
	var t0 := last
	var dts: Array = []
	var gpu := 0.0
	var rcpu := 0.0
	var scr := 0.0
	var i := 0
	while Time.get_ticks_usec() - t0 < secs * 1e6:
		each.call(i)
		i += 1
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if i > 2:
			dts.append((now - last) / 1000.0)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
			rcpu += RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)
			scr += maxf(0.0, (_cam.t_end - _fs.t0) / 1000.0)
		last = now
	dts.sort()
	var n := maxi(dts.size(), 1)
	var mean := 0.0
	for d in dts:
		mean += d
	return {"mean": mean / n, "p50": dts[n / 2], "p99": dts[mini(int(n * 0.99), n - 1)], "gpu": gpu / n, "rcpu": rcpu / n, "scr": scr / n}


func _main() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await _wait(20)
	_sim_loop()
	var tier := 3
	var alarm := false
	var reps := 3
	var tablet := false
	var only := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("gen="):
			tier = int(a.substr(4))
		if a == "alarm":
			alarm = true
		if a.begins_with("reps="):
			reps = int(a.substr(5))
		if a == "tablet":
			tablet = true
		if a.begins_with("only="):
			only = a.substr(5).split(",")
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	setup_heist(LevelGen.JOB0 + tier, rng)
	prerecord(wander_plans(rng, game.players.size()), 60.0)
	game.freeze_ticks = 0
	_drive = true
	game.third_person = false
	if alarm:
		game.level.police_ticks = 9000
		game.level.alarm = true
	if tablet:
		game.tablet_up = true
	await _wait(120)
	var h = game.heist
	var vp: SubViewport = game.local_view().vp
	var env: Environment = h._env_node.environment
	var lk := func(i):
		look(sin(i / 70.0) * 2.0, -0.08 + 0.1 * sin(i / 50.0))
		if freeze_map:
			game._minimap_t = 1e9
	var props: Array = []
	for n in h.find_children("Props", "Node3D", true, false):
		props.append(n)
	var labels: Array = h.find_children("*", "Label3D", true, false)
	var guard_spots: Array = []
	for g in h._guards:
		guard_spots.append(g["spot"])
	var atlas := vp.positional_shadow_atlas_size
	var feats := {
		"minimap refresh": [func(): freeze_map = true, func(): freeze_map = false; game._minimap_t = 0.0],
		"3D view": [func(): vp.render_target_update_mode = SubViewport.UPDATE_DISABLED, func(): vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS],
		"pos shadows": [func(): vp.positional_shadow_atlas_size = 0, func(): vp.positional_shadow_atlas_size = atlas],
		"guard spot shadows": [func(): for s in guard_spots: s.shadow_enabled = false, func(): for s in guard_spots: s.shadow_enabled = true],
		"vol fog": [func(): env.volumetric_fog_enabled = false, func(): env.volumetric_fog_enabled = true],
		"ssao": [func(): env.ssao_enabled = not env.ssao_enabled, func(): env.ssao_enabled = not env.ssao_enabled],
		"ssr": [func(): env.ssr_enabled = not env.ssr_enabled, func(): env.ssr_enabled = not env.ssr_enabled],
		"glow": [func(): env.glow_enabled = not env.glow_enabled, func(): env.glow_enabled = not env.glow_enabled],
		"props": [func(): for p in props: p.visible = false, func(): for p in props: p.visible = true],
		"hud": [func(): game.hud.visible = false, func(): game.hud.visible = true],
		"game._process": [func(): game.set_process(false), func(): game.set_process(true)],
		"sim": [func(): _drive = false, func(): _drive = true],
	}
	if h._probes != null:
		feats["refl probes"] = [func(): h._probes.visible = false, func(): h._probes.visible = true]
	say("== A/B %s  %s  (%d bodies)" % [game.level.def["name"], "ALARM" if alarm else "calm", game.ghosts.size() + game.lives.size()])
	for k in feats:
		if not only.is_empty() and not (k in only):
			continue
		var on := {"mean": 0.0, "p50": 0.0, "p99": 0.0, "gpu": 0.0, "rcpu": 0.0, "scr": 0.0}
		var off := on.duplicate()
		for r in reps:
			var a: Dictionary = await seg(1.2, lk)
			feats[k][0].call()
			var b: Dictionary = await seg(1.2, lk)
			feats[k][1].call()
			for q in on:
				on[q] += a[q] / reps
				off[q] += b[q] / reps
		say("  %-20s on: mean %5.2f p50 %5.2f p99 %5.2f gpu %4.2f rcpu %4.2f scr %4.2f | off: mean %5.2f p50 %5.2f p99 %5.2f gpu %4.2f rcpu %4.2f scr %4.2f | saves %5.2f ms (p99 %5.2f)" % [k,
			on["mean"], on["p50"], on["p99"], on["gpu"], on["rcpu"], on["scr"], off["mean"], off["p50"], off["p99"], off["gpu"], off["rcpu"], off["scr"], on["mean"] - off["mean"], on["p99"] - off["p99"]])
	var f := FileAccess.open("res://tests/playtest/perf_ab_log.txt", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	quit()
