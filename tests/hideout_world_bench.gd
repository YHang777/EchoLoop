extends SceneTree
## Frame times in the walkable hideout at the High preset (GPU, not headless). Settings are
## changed in memory only (never saved). Run:
##   godot --path . --resolution 1920x1080 --script res://tests/hideout_world_bench.gd -- --no-save [preset 0-3]

var game


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_bench.call_deferred()


func _bench() -> void:
	for i in 5:
		await process_frame
	var args := OS.get_cmdline_user_args()
	var preset := 2
	for a in args:
		if a.is_valid_int():
			preset = int(a)
	var gs := GameSettings.inst()
	gs.set_value("preset", preset, false)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	game.prog.persist = false
	var hw: HideoutWorld = game.hideout_world
	hw.force = true
	game.state = game.State.TITLE
	var t0 := Time.get_ticks_usec()
	game.prog.open_hideout(-1)
	print("enter (build) ms: %.1f" % ((Time.get_ticks_usec() - t0) / 1000.0))
	var first: Array = []
	for i in 10:
		var a := Time.get_ticks_usec()
		await process_frame
		first.append((Time.get_ticks_usec() - a) / 1000.0)
	print("first frames ms: ", first.map(func(x): return snappedf(x, 0.1)))
	var times: Array = []
	var T := 12.0
	var t := 0.0
	while t < T:
		var a := Time.get_ticks_usec()
		await process_frame
		var dt := (Time.get_ticks_usec() - a) / 1e6
		t += dt
		times.append(dt)
		if dt > 0.0095 and OS.get_environment("BENCH_SPIKES") != "":
			print("  spike %.1f ms at t=%.2f pos=%s mirror_live=%s" % [dt * 1000.0, t, hw.pos, hw.room.mirror_live])
		# walk a loop past every station, looking around
		var ang := t / T * TAU
		hw.pos = HideoutStations.collide(Vector2(8.0 + cos(ang) * 5.2, 5.4 + sin(ang) * 3.6))
		hw.yaw = -ang + PI * 0.5
		hw.vel = Vector2(1, 0)
	print("preset %d  walk loop  %s" % [preset, _stats(times)])
	# standing at the wardrobe, facing the live mirror
	hw.pos = HideoutStations.by_id("wardrobe")["use"]
	hw.yaw = PI
	hw.vel = Vector2.ZERO
	hw.third_person = false
	for i in 30:
		await process_frame
	times = []
	t = 0.0
	while t < 4.0:
		var a := Time.get_ticks_usec()
		await process_frame
		var dt := (Time.get_ticks_usec() - a) / 1e6
		t += dt
		times.append(dt)
	print("preset %d  at mirror  %s  (live %s)" % [preset, _stats(times), hw.room.mirror_live])
	quit()


func _stats(times: Array) -> String:
	times.sort()
	var n := times.size()
	var avg := 0.0
	for x in times:
		avg += x
	avg /= n
	var worst := times.slice(int(n * 0.99))
	var w := 0.0
	for x in worst:
		w += x
	w /= maxf(worst.size(), 1)
	return "frames %d  avg %.1f fps  1%% low %.1f fps  max %.1f ms" % [n, 1.0 / avg, 1.0 / w, times[n - 1] * 1000.0]
