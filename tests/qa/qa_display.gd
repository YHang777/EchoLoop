extends SceneTree
## QA (GPU, ~20 s): tiny / ultra-wide windows, minimise, every risky display setting, reset to
## defaults. Run with a throw-away user dir (tests/qa/qa_display.ps1), windowed, not headless:
##   godot_console --path . --script res://tests/qa/qa_display.gd -- --no-safe-mode
## Watch the log for SCRIPT ERROR / ERROR lines; "QA FAIL" lines are checked failures.

var game
var fails := 0


func check(id: String, ok: bool, info := "") -> void:
	print("QA %s %s %s" % ["OK" if ok else "FAIL", id, info])
	if not ok:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_run.call_deferred()


func _run() -> void:
	await frames(10)
	var win := root.get_window()
	var st := GameSettings.inst()
	print("INFO boot window=%s mode=%d resolution setting=%s" % [win.size, win.mode, st.values.get("resolution")])
	check("boot_window_usable", win.size.x >= 640 and win.size.y >= 360, "window %s from resolution=%s" % [win.size, st.values.get("resolution")])
	if game.intro != null:
		game.intro.finished.emit(true)
		await frames(2)
	game.load_level(LevelGen.JOB0 + 1)
	game.start_turn()
	await frames(30)
	for sz in [Vector2i(640, 360), Vector2i(320, 180), Vector2i(100, 40), Vector2i(1, 1), Vector2i(3440, 1440), Vector2i(5120, 1080), Vector2i(1280, 720)]:
		win.size = sz
		await frames(6)
		game.tablet_up = true
		await frames(4)
		game.tablet_up = false
		game.open_pause()
		await frames(4)
		game.pause_open = false
		print("INFO window asked %s got %s" % [sz, win.size])
	win.size = Vector2i(100, 40)
	await frames(6)
	check("min_window_size", win.min_size.x >= 640 and win.size.x >= 640 and win.size.y >= 360, "min_size=%s, a 100x40 request gave %s" % [win.min_size, win.size])
	win.mode = Window.MODE_MINIMIZED
	await frames(20)
	print("INFO minimised: state=%s tick=%d pause=%s" % [game.state_name(), game.tick, game.pause_open])
	win.mode = Window.MODE_WINDOWED
	await frames(10)
	var combos := [["render_scale", 50.0], ["upscaler", 2], ["upscaler", 1], ["render_scale", 100.0], ["upscaler", 0],
		["vsync", 0], ["fps_limit", 6], ["aa", 3], ["aa", 6], ["aa", 0], ["gi", 2], ["reflections", 2], ["vol_fog", 2], ["ssao", 4],
		["shadows", 4], ["preset", 3], ["preset", 0], ["display_mode", 1], ["display_mode", 2], ["display_mode", 0],
		["brightness", 50.0], ["brightness", 150.0], ["fov", 70.0], ["fov", 110.0], ["hud_scale", 75.0]]
	for c in combos:
		st.set_value(c[0], c[1], false)
		await frames(5)
		print("INFO set %s=%s -> %s; window %s mode %d max_fps %d" % [c[0], c[1], st.values.get(c[0]), win.size, win.mode, Engine.max_fps])
	win.size = Vector2i(700, 400)
	st.values["resolution"] = "700x400"
	st.reset_tab(0)                 # the Graphics tab's reset now includes the display keys (m4)
	await frames(10)
	var want := GameSettings._parse_res(st._default_resolution())
	check("reset_tab_display", st.values["resolution"] == st._default_resolution() and win.size != Vector2i(700, 400), "resolution=%s window %s" % [st.values["resolution"], win.size])
	st.keep_display()
	st.reset_all(true)
	await frames(10)
	check("reset_defaults_window", win.mode == Window.MODE_WINDOWED and win.size.x >= mini(want.x, 640), "mode %d size %s" % [win.mode, win.size])
	print("QA DONE fails=%d" % fails)
	quit(fails)
