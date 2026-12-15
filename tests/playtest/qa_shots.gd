extends "res://tests/shots_coop.gd"
## QA pass (docs/QA.md): HUD / menus at several window sizes, the third-person camera
## backed into walls and corners, first person pressed against a wall, then the real game
## loop (not bot-driven) at 15 and 500 fps, resized, minimised and alt-tabbed mid-loop.
## Shots -> shots/qa_*.png (downscaled to 1280 px wide for review).
## Run (needs a GPU, not headless):
##   godot --path . --script res://tests/playtest/qa_shots.gd -- --no-save [sizes] [camera] [live]

const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160), Vector2i(3440, 1440)]
var problems := 0


func _want(section: String) -> bool:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a): return a != "--no-save")
	return args.is_empty() or section in args


func _qsnap(name: String) -> void:
	game.fx_turn_start = -10.0
	await _wait(20)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	var img := root.get_texture().get_image()
	var full := img.get_size()
	if img.get_width() > 1280:
		img.resize(1280, int(1280.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_LANCZOS)
	img.save_png("res://shots/qa_%s.png" % name)
	print("shot qa_%s (window %s, rendered %s)" % [name, get_root().size, full])


func _hud_scene() -> void:
	# loop 2 of the Harbour Exchange: an echo about, gold in hand, police on the way, a feed
	game.set_players(2)
	game.load_level(H4)
	_loop([[V(10, 3), V(17, 3)], [V(11, 3), V(11, 8)]])
	game.start_turn()
	game.freeze_ticks = 0
	var a: Actor = game.lives[0]
	var gold: Dictionary = game.level.items.filter(func(it): return it["kind"] == "gold")[0]
	_put(a, Vector2i(20, 7))
	a.held = gold
	gold["carrier"] = a
	game.level.police_ticks = 600
	for e in ["A grabbed the gold bar", "ALARM! A set off the alarm. Police on the way!", "B pressed the button"]:
		game._push_feed(e)
	_look(0.3, -0.1)


func _sizes() -> void:
	for sz in SIZES:
		get_root().size = sz
		await _wait(10)
		var tag := "%dx%d" % [sz.x, sz.y]
		_hud_scene()
		await _qsnap("hud_" + tag)
		game.tablet_up = true
		await _qsnap("tablet_" + tag)
		game.tablet_up = false
		game.open_pause()
		await _qsnap("pause_" + tag)
		game.pause_open = false
		game._show_briefing()
		for v in game.views:
			v.cam_xform = game._overhead_xform()
		await _qsnap("brief_" + tag)


## Third person with the camera's boom pointing straight into a wall / a corner / along a
## one-tile duct: the camera must pull in (never show the inside of a wall).
func _camera() -> void:
	get_root().size = Vector2i(1600, 900)
	await _wait(10)
	_fresh(2)
	game.third_person = true
	var a: Actor = game.lives[0]
	var cases := [
		["corner", Vector2i(1, 1), Vector2(10, 10), PI * 0.25 + PI, -0.2],   # backed into the room's NW corner, looking SE... boom NW
		["wall_back", Vector2i(5, 1), Vector2(0, -10), PI / 2.0, -0.15],     # back to the north wall, looking south
		["duct", Vector2i(13, 3), Vector2.ZERO, 0.0, -0.1],                  # in the crawl duct, looking east
		["doorway", Vector2i(36, 14), Vector2(0, 0), 0.0, -0.3],             # in the keypad door's frame
	]
	for c in cases:
		_place(a, Level.center(c[1]) - c[2])
		a.facing = Vector2.from_angle(c[3])
		_look(c[3], c[4])
		game.local_view().tp_dist = 2.2
		await _qsnap("tp_" + c[0])
		var cam: Camera3D = game.local_view().cam
		var cp: Vector3 = cam.global_position
		var cell := Level.cell_of(Vector2(cp.x, cp.z) / Heist3D.S)
		if game.level.blocks_sight(cell):
			problems += 1
			print("PROBLEM third-person camera inside a wall: %s cell %s" % [c[0], cell])
	game.third_person = false
	for c in [["fp_wall", Vector2i(5, 1), Vector2(0, -(16.0 - Actor.HALF) + 0.1), -PI / 2.0, 0.0],
			["fp_wall_down", Vector2i(5, 1), Vector2(0, -(16.0 - Actor.HALF) + 0.1), -PI / 2.0, -1.2],
			["fp_corner", Vector2i(1, 1), Vector2(-10.3, -10.3), -PI * 0.75, -0.3]]:
		_place(a, Level.center(c[1]) + c[2])
		a.facing = Vector2.from_angle(c[3])
		_look(c[3], c[4])
		await _qsnap(c[0])


## The real game loop (physics-driven, not bot-driven) under extreme frame rates, resizes,
## minimise and alt-tab. The fixed 60 Hz sim must keep its rate; nothing may error.
func _live() -> void:
	get_root().size = Vector2i(1280, 720)
	game.bot_driven = false
	game.set_players(1)
	game.load_level(0)
	game.start_turn()
	game.freeze_ticks = 0     # (the "LOOP 1" banner freeze is not sim time)
	var sts := {"step": 0}
	var plan := [V(2, 9), V(20, 9), V(28, 10), V(28, 3), V(10, 3), V(2, 9)]
	game.input_override = func(_v): return bot_frame(plan, sts, game.lives[0])
	for fps in [15, 500, 0]:
		Engine.max_fps = fps
		var t0: int = game.tick
		var ms := Time.get_ticks_msec()
		await create_timer(2.0).timeout
		var rate: float = (game.tick - t0) / ((Time.get_ticks_msec() - ms) / 1000.0)
		print("LIVE max_fps %d: sim %.1f ticks/s, %d fps" % [fps, rate, Engine.get_frames_per_second()])
		if game.is_playing() and absf(rate - 60.0) > 6.0:
			problems += 1
			print("PROBLEM sim rate %.1f at max_fps %d" % [rate, fps])
	for sz in [Vector2i(800, 450), Vector2i(1700, 700), Vector2i(1280, 1024), Vector2i(1280, 720)]:
		get_root().size = sz
		await _wait(5)
	await _qsnap("live_after_resize")
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
	await create_timer(1.0).timeout
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	await _wait(10)
	game._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	var t1: int = game.tick
	await create_timer(0.5).timeout
	print("LIVE alt-tab: pause menu %s, ticks while paused %d" % [game.pause_open, game.tick - t1])
	if not game.pause_open or game.tick != t1:
		problems += 1
		print("PROBLEM alt-tab did not pause the loop")
	await _qsnap("live_alt_tab_paused")
	game.pause_open = false
	game.input_override = Callable()
	game.bot_driven = true
	Engine.max_fps = 0


func _shots() -> void:
	await _wait(5)
	game.show_paths = false
	if _want("sizes"):
		await _sizes()
	if _want("camera"):
		await _camera()
	if _want("live"):
		await _live()
	print("QA SHOTS DONE, %d problem(s)" % problems)
	quit()
