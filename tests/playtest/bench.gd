extends "res://tests/playtest/playtest.gd"
## Frame-time benchmark (windowed, GPU, vsync off). Not part of the regular test suite.
##
## Run:   godot --path . --resolution 1920x1080 --script res://tests/playtest/bench.gd -- --no-save [tag=after] [quality=0..3] [only=0..3] [quick]
##        [gen=0,1,2,3] [seed=N] [crew=1..4]: bench dealt jobs of those difficulties (scripts/levelgen.gd) instead of
##        the hand-made heists, for a crew of that size (default 4) with the max echoes it gets
##        (add --rendering-driver d3d12 or --rendering-method gl_compatibility to bench the fallbacks)
##
## Per heist (1-4), crew of 4 with the max echoes (12 ghosts in the last loop):
##   briefing overview, a scripted camera flythrough along the floor plan, the live 4-player
##   loop in first and third person (bot-driven, sim at 60 Hz), the tablet, smoke / alarm /
##   police lights, the end-of-loop rewind. Plus the hideout (wardrobe 3D preview).
## Reports avg FPS, 1% / 0.1% lows (mean of the slowest 1% / 0.1% frame times), frame-time
## p50/p95/p99, and the worst spikes with what happened on that frame (pipeline compiles,
## nodes added, phase, events). Writes tests/playtest/bench_<tag>.txt.

var tag := "run"
var quick := false
var _drive := false          # physics_frame: advance the sim with the bot plans
var _plans: Array = []
var _sts: Array = []
var _phase := ""
var _events: Array = []      # sim events since the last rendered frame
var _all: Array = []         # every measured frame of the run: {dt, gpu, cpu, comp, nodes, phase, ev}
var _cam: Node
var _fs: Node
var _rows: Array = []        # [name, stats]
var _seg_frames: Array = []
var _tick_us := 0
var _replay: Array = []      # live loop inputs per tick, recorded offline (same sim: deterministic)
var _tick_n := 0
var gen_seed := 777
var crew := 4               # crew size for dealt jobs (crew=1..4)


class CamOverride extends Node:
	var fn := Callable()
	var t_end := 0

	func _process(delta: float) -> void:
		if fn.is_valid():
			fn.call(delta)
		t_end = Time.get_ticks_usec()


## Runs before every other node's _process: with CamOverride (after them) it brackets the
## frame's script work (game._process: heist.update, cameras, HUD, minimap...).
class FrameStart extends Node:
	var t0 := 0

	func _process(_delta: float) -> void:
		t0 = Time.get_ticks_usec()


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
		if a == "quick":
			quick = true
	shots = true
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	game.variant_override = BASE_LAYOUT.duplicate()
	root.add_child(game)
	_cam = CamOverride.new()
	_cam.process_priority = 1000      # after game._process placed the cameras
	root.add_child(_cam)
	_fs = FrameStart.new()
	_fs.process_priority = -1000
	root.add_child(_fs)
	_main.call_deferred()


func _sim_loop() -> void:
	while true:
		await physics_frame
		if not _drive:
			continue
		var st: String = game.state_name()
		if st == "PLAYING":
			var before: String = game.last_event
			# inputs pre-recorded (see prerecord): the bots' path finding is not game cost
			var ins: Array = _replay[game.tick] if game.tick < _replay.size() else _neutral()
			var t0 := Time.get_ticks_usec()
			game.sim_tick(ins)
			_tick_us += Time.get_ticks_usec() - t0
			_tick_n += 1
			if game.last_event != before:
				_events.append(game.last_event)
		elif st == "REWIND":
			game._rewind_step()


func _pcomp() -> int:
	var n := 0
	for m in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH,
			Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW,
			Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += int(Performance.get_monitor(m))
	return n


## Measures `secs` seconds of rendered frames. `each` (optional) runs before every frame.
func measure(name: String, secs: float, each := Callable()) -> void:
	_phase = name
	var frames: Array = []
	var vp_rid: RID = game.local_view().vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	await RenderingServer.frame_post_draw
	var last := Time.get_ticks_usec()
	var comp0 := _pcomp()
	var nodes0 := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var t0 := last
	var i := 0
	var tn0 := _tick_n
	var tu0 := _tick_us
	while (Time.get_ticks_usec() - t0) < secs * 1e6:
		if each.is_valid():
			each.call(i)
		i += 1
		_events.clear()
		await RenderingServer.frame_post_draw   # (frame = physics + process + draw of one main-loop iteration)
		var now := Time.get_ticks_usec()
		var comp := _pcomp()
		var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		var fr := {"dt": (now - last) / 1000.0,
			"gpu": RenderingServer.viewport_get_measured_render_time_gpu(vp_rid),
			"cpu": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			"comp": comp - comp0, "nodes": nodes - nodes0, "phase": name, "t": (now - t0) / 1e6,
			"ev": " | ".join(_events), "st": game.state_name(),
			"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			"phys": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			"rcpu": RenderingServer.viewport_get_measured_render_time_cpu(vp_rid),
			"scr": maxf(0.0, (_cam.t_end - _fs.t0) / 1000.0),
			"tk": _tick_n - tn0, "sim": (_tick_us - tu0) / 1000.0}
		tn0 = _tick_n
		tu0 = _tick_us
		comp0 = comp
		nodes0 = nodes
		last = now
		frames.append(fr)
	if frames.size() > 2:
		frames.pop_front()     # the frame that straddled the segment start
	_all.append_array(frames)
	_seg_frames.append_array(frames)
	var s := stats(frames)
	say("  %-30s %s  gpu %.2f | process %.2f physics %.2f render-cpu %.2f ms | draws %.0f" % [name, fmt(s), s["gpu"],
		s["cpu"], s["phys"], s["rcpu"], s["draws"]])
	say("  %-30s %s" % ["", tick_split(frames)])


## Frames that ran a sim tick vs frames that didn't: how many, mean frame time, the
## frame's script time (_process work) and the sim time on that frame.
func tick_split(frames: Array) -> String:
	var out := ""
	for want in [true, false]:
		var n := 0
		var dt := 0.0
		var scr := 0.0
		var sim := 0.0
		var dts: Array = []
		for f in frames:
			if (int(f.get("tk", 0)) > 0) == want:
				n += 1
				dt += f["dt"]
				scr += f.get("scr", 0.0)
				sim += f.get("sim", 0.0)
				dts.append(f["dt"])
		dts.sort()
		var p99: float = dts[clampi(int(dts.size() * 0.99), 0, dts.size() - 1)] if not dts.is_empty() else 0.0
		out += "%s %d frames: dt %.2f (p99 %.2f) script %.2f sim %.2f ms   " % ["tick" if want else "no-tick", n,
			dt / maxi(n, 1), p99, scr / maxi(n, 1), sim / maxi(n, 1)]
	return out


func stats(frames: Array) -> Dictionary:
	var dts: Array = []
	var tot := 0.0
	var gpu := 0.0
	var draws := 0.0
	var cpu := 0.0
	var phys := 0.0
	var rcpu := 0.0
	var scr: Array = []
	for f in frames:
		scr.append(f.get("scr", 0.0))
		cpu += minf(f["cpu"], 100.0)
		phys += f.get("phys", 0.0)
		rcpu += f.get("rcpu", 0.0)
		dts.append(f["dt"])
		tot += f["dt"]
		gpu += f["gpu"]
		draws += f["draws"]
	var n := maxi(dts.size(), 1)
	dts.sort()
	scr.sort()
	var scr_avg := 0.0
	for v in scr:
		scr_avg += v
	var low := func(frac: float) -> float:
		var k := maxi(1, int(ceil(dts.size() * frac)))
		var s := 0.0
		for j in k:
			s += dts[dts.size() - 1 - j]
		return 1000.0 / (s / k)
	var pct := func(p: float) -> float:
		return dts[clampi(int(dts.size() * p), 0, dts.size() - 1)]
	return {"fps": 1000.0 * n / maxf(tot, 0.001), "low1": low.call(0.01), "low01": low.call(0.001),
		"p50": pct.call(0.5), "p95": pct.call(0.95), "p99": pct.call(0.99), "max": dts[-1], "n": dts.size(),
		"gpu": gpu / n, "draws": draws / n, "cpu": cpu / n, "phys": phys / n, "rcpu": rcpu / n,
		"scr": scr_avg / n, "scr99": scr[clampi(int(scr.size() * 0.99), 0, scr.size() - 1)] if not scr.is_empty() else 0.0}


func fmt(s: Dictionary) -> String:
	return "avg %6.1f fps | 1%% %6.1f | 0.1%% %6.1f | p50 %5.2f p95 %5.2f p99 %5.2f max %6.2f ms | script %.2f p99 %.2f ms (n=%d)" % [
		s["fps"], s["low1"], s["low01"], s["p50"], s["p95"], s["p99"], s["max"], s["scr"], s["scr99"], s["n"]]


func floor_cells() -> Array:
	var out: Array = []
	var lv: Level = game.level
	for y in lv.h:
		for x in lv.w:
			var c := Vector2i(x, y)
			if lv.tile_at(c) == Level.FLOOR and not lv._solid.has(c):
				out.append(c)
	return out


func wander_plans(rng: RandomNumberGenerator, n: int) -> Array:
	var cells := floor_cells()
	var plans: Array = []
	for i in n:
		var p: Array = [{"sneak": true}]
		for k in 8:
			p.append({"go": cells[rng.randi() % cells.size()]})
		plans.append(p)
	return plans


func _neutral() -> Array:
	var e := []
	for i in game.lives.size():
		e.append(Actor.NEUTRAL)
	return e


## Plays the coming loop offline with the bot plans and keeps every tick's inputs, then
## restarts the loop: the measured run replays them (identical sim, no bot cost per frame).
func prerecord(plans: Array, secs: float) -> void:
	_replay = []
	start()
	var sts := fresh_sts()
	while game.is_playing() and game.tick < int(secs * 60):
		var ins := bot_inputs(plans, sts)
		_replay.append(ins)
		game.sim_tick(ins)
	start()


func fresh_sts() -> Array:
	var sts: Array = []
	for i in game.lives.size():
		sts.append({"step": 0})
	return sts


## Records one loop as fast as possible (not rendered); everyone votes to end it.
func record_loop(plans: Array, secs: float) -> void:
	for attempt in 2:
		game.start_turn()
		game.freeze_ticks = 0
		var sts := fresh_sts()
		var g := 0
		while game.is_playing() and game.tick < int(secs * 60) and g < 20000:
			g += 1
			game.sim_tick(bot_inputs(plans, sts))
		if game.is_playing():
			var e := []
			for i in game.lives.size():
				e.append(Actor.NEUTRAL | Actor.END)
			game.sim_tick(e)
		if game.state_name() == "REWIND":
			game._show_briefing()
			return
		if game.state_name() == "BRIEFING":
			return
		plans = []     # got caught: record a quiet loop instead


## A camera path along the floor plan (spawn -> loot -> exit), at eye height.
func fly_path() -> PackedVector3Array:
	var lv: Level = game.level
	var pts := PackedVector3Array()
	var from: Vector2i = Level.cell_of(lv.spawns.get("A", Vector2(48, 48)))
	var goals: Array = []
	for it in lv.items:
		if it["kind"] == "loot":
			goals.append(Level.cell_of(it["start"]))
	if not lv.exit_cells.is_empty():
		goals.append(lv.exit_cells[0])
	var cur := from
	pts.append(Heist3D.c3(cur, Heist3D.EYE + 0.2))
	for gl in goals:
		for c in bfs_path(cur, gl):
			pts.append(Heist3D.c3(c, Heist3D.EYE + 0.2))
		cur = gl
	return pts


func flythrough(secs: float) -> void:
	var pts := fly_path()
	if pts.size() < 2:
		return
	var lens: Array = [0.0]
	for i in range(1, pts.size()):
		lens.append(lens[-1] + pts[i].distance_to(pts[i - 1]))
	var total: float = lens[-1]
	var v: PlayerView = game.local_view()
	var t := [0.0]
	var dir := [Vector3.FORWARD]
	_cam.fn = func(delta: float) -> void:
		t[0] += delta
		var d: float = clampf(t[0] / secs, 0.0, 1.0) * total
		var j := 1
		while j < lens.size() - 1 and lens[j] < d:
			j += 1
		var seg: float = maxf(lens[j] - lens[j - 1], 0.001)
		var p: Vector3 = pts[j - 1].lerp(pts[j], clampf((d - lens[j - 1]) / seg, 0.0, 1.0))
		var want: Vector3 = (pts[j] - pts[j - 1]).normalized()
		dir[0] = dir[0].slerp(want, 1.0 - exp(-delta * 4.0)).normalized()
		var look: Vector3 = dir[0].rotated(Vector3.UP, sin(t[0] * 0.9) * 0.6)
		v.cam.global_transform = Transform3D(Basis(), p).looking_at(p + look + Vector3(0, -0.05, 0), Vector3.UP)
	await measure("flythrough", secs)
	_cam.fn = Callable()


## Loads heist li for a crew of 4 and records the echoes (max loops - 1 of them).
func setup_heist(li: int, rng: RandomNumberGenerator) -> void:
	if li >= LevelGen.JOB0:
		# a dealt job: echoes wander (the cost is the bodies, not the plan)
		game.set_players(crew)
		game.run_cmd("level", li | (gen_seed << 8))
		for k in game.max_loops() - 1:
			record_loop(wander_plans(rng, crew), 25.0)
		return
	game.set_players(4)
	game.load_level(li)
	var ref: Dictionary = ref_plans(li, 4)
	var secs := 25.0
	# echoes: loop 1 the reference holders, loop 2 the reference heist, then wanderers
	var n_rec: int = game.max_loops() - 1
	for k in n_rec:
		var plans: Array
		if k == 0:
			plans = ref["loops"][0]
		elif k == 1:
			plans = ref["one"]
		else:
			plans = wander_plans(rng, 4)
		record_loop(plans, secs)


func heist(li: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234 + li
	setup_heist(li, rng)
	say("== %s: %s  (%d players, %d echoes, loop %d/%d)" % [game.job_label(li), game.level.def["name"], game.players.size(),
		game.recordings.size(), game.loop_no, game.max_loops()])
	_seg_frames = []
	var d := 1.5 if quick else 3.0
	await _wait(10)
	await measure("briefing overview", d)
	# live loop: echoes replay, the live crew wanders
	prerecord(wander_plans(rng, game.players.size()), 60.0)
	game.freeze_ticks = 0
	await _wait(5)
	await flythrough(d * 3.0)
	_drive = true
	game.third_person = false
	await measure("live FP (%d bodies)" % (game.ghosts.size() + game.lives.size()), d * 2.5, func(i): look(sin(i / 70.0) * 2.0, -0.08 + 0.1 * sin(i / 50.0)))
	game.third_person = true
	await measure("live TP", d * 2.5, func(i): look(sin(i / 90.0) * 2.5, -0.15))
	game.third_person = false
	game.tablet_up = true
	await measure("tablet up", d)
	game.tablet_up = false
	if game.level.gear != null:
		var me: Actor = game.local_view().actor
		game.level.gear.clouds.append({"pos": me.position + Vector2(48, 0), "until": game.tick + 600})
		await measure("smoke (first)", d, func(i): look(0.0, -0.1))
	game.level.police_ticks = 900
	await measure("police lights", d)
	game.level.alarm = true
	await measure("alarm", d)
	# end the loop: rewind (visual) back to the briefing
	var e := []
	for i in game.lives.size():
		e.append(Actor.NEUTRAL | Actor.END)
	_drive = false
	if game.is_playing():
		game.sim_tick(e)
	_drive = true
	if game.state_name() == "REWIND":
		await measure("rewind", 1.2)
	_drive = false
	_rows.append(["%s %s (crew %d)" % [game.job_label(li), game.level.def["name"], game.players.size()], stats(_seg_frames)])


func hideout() -> void:
	say("== Hideout (wardrobe preview)")
	_seg_frames = []
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	await _wait(10)
	await measure("title", 2.0)
	game.prog.open_hideout(0)
	await measure("hideout", 2.0)
	var ui = game.prog.hideout
	if "tab" in ui:
		ui.tab = ui.T_WARDROBE
	await measure("hideout wardrobe", 3.0)
	game.prog.close_hideout()
	_rows.append(["Hideout", stats(_seg_frames)])


func _main() -> void:
	var win := DisplayServer.window_get_size()
	if win != Vector2i(1920, 1080):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		DisplayServer.window_set_position(Vector2i.ZERO)
		DisplayServer.window_set_size(Vector2i(1920, 1080))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var q := "as shipped"
	var st = root.get_node_or_null("Settings")      # settings.gd autoload, when merged
	for a in OS.get_cmdline_user_args():
		if a.begins_with("quality=") and st != null:
			st.set_value("preset", int(a.substr(8)), false)
			q = "preset " + a.substr(8)
	await _wait(20)
	say("== Echo Loop bench [%s]  %s" % [tag, Time.get_datetime_string_from_system()])
	say("   window %s  vsync off  adapter %s (%s)  driver %s %s  %s" % [str(DisplayServer.window_get_size()),
		RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(),
		RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_current_rendering_method(),
		str(OS.get_video_adapter_driver_info())])
	say("   cpu %s x%d  screen %.0f Hz  quality %s" % [OS.get_processor_name(), OS.get_processor_count(),
		DisplayServer.screen_get_refresh_rate(), q])
	_sim_loop()
	var only := -1           # only=<heist index> benches just that heist
	var gens: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = int(a.substr(5))
		if a.begins_with("gen="):
			for t in a.substr(4).split(","):
				gens.append(int(t))
		if a.begins_with("seed="):
			gen_seed = int(a.substr(5))
		if a.begins_with("crew="):
			crew = clampi(int(a.substr(5)), 1, 4)
	for t in gens:
		await heist(LevelGen.JOB0 + t)
	for li in game.levels.size():
		if gens.is_empty() and (only < 0 or li == only):
			await heist(li)
	if only < 0 and gens.is_empty():
		await hideout()
	say("")
	say("== Summary [%s]" % tag)
	for r in _rows:
		say("  %-30s %s" % [r[0], fmt(r[1])])
	say("  %-30s %s" % ["ALL", fmt(stats(_all))])
	say("")
	say("== Worst frames (cause = what happened that frame)")
	var worst := _all.duplicate()
	worst.sort_custom(func(a, b): return a["dt"] > b["dt"])
	for k in mini(30, worst.size()):
		var f: Dictionary = worst[k]
		say("  %6.2f ms  gpu %5.2f  rcpu %5.2f  script %5.2f  sim %5.2f (%d ticks)  pipelines+%d  nodes%+d  [%s @%.2fs %s] %s" % [f["dt"], f["gpu"],
			f.get("rcpu", 0.0), f.get("scr", 0.0), f.get("sim", 0.0), f.get("tk", 0), f["comp"], f["nodes"], f["phase"], f["t"], f["st"], f["ev"]])
	say("  game.sim_tick: %.3f ms avg over %d ticks (60 Hz, on the main thread)" % [_tick_us / 1000.0 / maxi(_tick_n, 1), _tick_n])
	var pk: Array = Level.PROF.keys()
	pk.sort()
	for k in pk:
		say("    sim %-18s %.3f ms/tick" % [k, Level.PROF[k] / 1000.0 / maxi(_tick_n, 1)])
	var comp_total := 0
	for f in _all:
		comp_total += int(f["comp"])
	say("  pipeline compilations during measured frames: %d" % comp_total)
	var f := FileAccess.open("res://tests/playtest/bench_%s.txt" % tag, FileAccess.WRITE)
	if f:
		f.store_string("\n".join(log_lines))
	quit()
