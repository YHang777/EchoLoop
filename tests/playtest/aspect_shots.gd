extends "res://tests/playtest/qa_shots.gd"
## Aspect-ratio pass: the heist HUD, the tablet, the hideout, settings and the intro at
## ultrawide / 16:9 / 5:4 / 16:10 window sizes, plus the third-person camera in tight
## spots (duct, doorway, corridor, vent mouth, vault). Shots -> shots/aspect_*.png
## (downscaled to 1280 px wide for review). Needs a GPU (not headless):
##   godot --path . --script res://tests/playtest/aspect_shots.gd -- --no-save [sizes] [tp] [film]  ("intro" would start the game's own intro)

const ASPECTS := [Vector2i(3440, 1440), Vector2i(2560, 1080), Vector2i(5120, 1440), Vector2i(1920, 1080),
	Vector2i(1280, 1024), Vector2i(2560, 1600)]


func _asnap(name: String) -> void:
	game.fx_turn_start = -10.0
	await _wait(20)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	var img := root.get_texture().get_image()
	var full := img.get_size()
	if img.get_width() > 1280:
		img.resize(1280, int(1280.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_LANCZOS)
	img.save_png("res://shots/aspect_%s.png" % name)
	print("shot aspect_%s (window %s, rendered %s, canvas %s)" % [name, get_root().size, full, root.get_visible_rect().size])


func _set_size(sz: Vector2i) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	get_root().min_size = Vector2i.ZERO
	get_root().size = sz
	await _wait(10)


func _aspect_sizes() -> void:
	for sz in ASPECTS:
		await _set_size(sz)
		var tag := "%dx%d" % [sz.x, sz.y]
		_hud_scene()
		await _asnap("hud_" + tag)
		game.tablet_up = true
		await _asnap("tablet_" + tag)
		game.tablet_up = false
		game._show_briefing()
		for v in game.views:
			v.cam_xform = game._overhead_xform()
		await _asnap("brief_" + tag)
		game.prog.open_hideout(0)
		await _asnap("hideout_" + tag)
		game.prog.close_hideout()
		GameSettings.inst().open_menu(Callable(), 0)
		await _asnap("settings_" + tag)
		GameSettings.inst().ui.close()
		game.state = game.State.TITLE
		await _asnap("title_" + tag)


func _intro_sizes() -> void:
	for sz in [Vector2i(3440, 1440), Vector2i(1280, 1024), Vector2i(1920, 1080)]:
		await _set_size(sz)
		game.play_intro()
		var cin: Cinematic = game.intro
		cin.playing = false
		for i in [2, 7]:
			var tm := cin.shot_mid(i)
			for k in 6:
				cin.seek(tm)
				await process_frame
			await _asnap("intro%d_%dx%d" % [i, sz.x, sz.y])
		cin.queue_free()
		game.intro = null
		await _wait(3)


## Third person in tight spots: the camera must never be inside a wall or above a duct's
## lid, and your own figure must not fill the screen.
func _tp() -> void:
	await _set_size(Vector2i(1920, 1080))
	_fresh(2)
	game.third_person = true
	var a: Actor = game.lives[0]
	var cases := [
		["duct_e", Vector2i(13, 3), Vector2.ZERO, 0.0, -0.1],
		["duct_w", Vector2i(13, 3), Vector2.ZERO, PI, -0.1],
		["duct_e_up", Vector2i(13, 3), Vector2.ZERO, 0.0, -0.7],
		["duct_e_down", Vector2i(13, 3), Vector2.ZERO, 0.0, 0.6],
		["duct_mouth", Vector2i(14, 3), Vector2(-8, 0), PI, -0.2],
		["corner", Vector2i(1, 1), Vector2(10, 10), PI * 0.25 + PI, -0.2],
		["corridor", Vector2i(20, 8), Vector2.ZERO, -PI / 2.0, -0.15],
		["doorway", Vector2i(36, 14), Vector2.ZERO, 0.0, -0.3],
		["vault", Vector2i(39, 12), Vector2.ZERO, PI, -0.2],
		["vault_wall", Vector2i(37, 10), Vector2(-10, -10), PI * 0.25, -0.2],
	]
	for c in cases:
		_place(a, Level.center(c[1]) - c[2])
		a.facing = Vector2.from_angle(c[3])
		_look(c[3], c[4])
		game.local_view().tp_dist = 2.2
		await _asnap("tp_" + c[0])
		var cam: Camera3D = game.local_view().cam
		var cp: Vector3 = cam.global_position
		var cell := Level.cell_of(Vector2(cp.x, cp.z) / Heist3D.S)
		var lid := 1.29 if game.level.crawl.has(cell) else Heist3D.WALL_H
		print("  %s: cam %s cell %s dist %.2f" % [c[0], cp, cell, game.local_view().tp_dist])
		if game.level.blocks_sight(cell) or cp.y > lid - 0.05:
			problems += 1
			print("PROBLEM third-person camera inside a wall / lid: %s cell %s y %.2f" % [c[0], cell, cp.y])
	game.third_person = false


func _shots() -> void:
	await _wait(5)
	game.show_paths = false
	if _want("tp"):
		await _tp()
	if _want("sizes"):
		await _aspect_sizes()
	if _want("film"):
		await _intro_sizes()
	print("ASPECT SHOTS DONE, %d problem(s)" % problems)
	quit()
