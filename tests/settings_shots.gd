extends "res://tests/run_tests.gd"
## Screenshots of the Settings menu (every tab) and Low vs Ultra in a heist.
## Run:  godot --path . --resolution 1920x1080 --script res://tests/settings_shots.gd -- --no-save
## Writes shots/settings_*.png.

var gs: GameSettings
var _img: Image
var _last := {}


func _hud(on: bool) -> void:
	game.hud._slow.visible = on
	game.hud._slow2.visible = on
	game.hud._fast.visible = on
	game.prog._layer.visible = on


## Left half Low, right half Ultra, split by a thin amber line.
func _split(name: String) -> void:
	var out: Image = _last["low"].duplicate()
	out.blit_rect(_last["ultra"], Rect2i(960, 0, 960, 1080), Vector2i(960, 0))
	out.fill_rect(Rect2i(959, 0, 2, 1080), Color(0.96, 0.74, 0.32))
	out.save_png("res://shots/settings_%s.png" % name)


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_shots.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _snap(name: String, frames := 30) -> void:
	game.fx_turn_start = -10.0
	await _wait(frames)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	var img := root.get_texture().get_image()
	img.resize(1920, 1080, Image.INTERPOLATE_LANCZOS)
	img.save_png("res://shots/settings_%s.png" % name)
	_img = img
	print("shot ", name, " ", root.get_texture().get_size())


func _ui():
	return gs.ui


func _shots() -> void:
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	gs = GameSettings.inst()
	await _wait(10)
	# ---- the menu over the title
	game._open_settings()
	var ui = _ui()
	ui.tab = 0
	ui.sel[0] = 0
	await _snap("1_graphics")
	ui.sel[0] = settings_index(0, "preset")
	ui._snap_scroll()
	await _snap("2_graphics_quality")
	ui.sel[0] = settings_index(0, "fov")
	ui._snap_scroll()
	await _snap("3_graphics_camera")
	ui._set_tab(1)
	ui.sel[1] = 0
	await _snap("4_audio")
	ui._set_tab(2)
	ui.sel[2] = settings_index(2, "p1_use")
	ui.col = 2
	await _snap("5_controls")
	ui.sel[2] = settings_index(2, "p1_throw")
	ui.col = 0
	ui.listening = true
	ui._listen_at = Gfx.now()
	await _snap("6_controls_listen")
	ui.listening = false
	ui.sel[2] = settings_index(2, "mouse_sens")
	ui._snap_scroll()
	await _snap("7_controls_mouse_pad")
	ui._set_tab(3)
	ui.sel[3] = 0
	await _snap("8_gameplay")
	ui._set_tab(GameSettings.COMFORT_TAB)
	ui.sel[GameSettings.COMFORT_TAB] = settings_index(GameSettings.COMFORT_TAB, "colorblind")
	for m in Palette.MODES.size():
		gs.set_value("colorblind", m, false)
		await _snap("8_comfort_palette_%d" % m)
	gs.set_value("colorblind", 0, false)
	ui.sel[GameSettings.COMFORT_TAB] = settings_index(GameSettings.COMFORT_TAB, "use_mode")
	ui._snap_scroll()
	await _snap("8_comfort_hold")
	# the display revert prompt (drawn without changing the real window)
	ui._set_tab(0)
	ui.sel[0] = settings_index(0, "display_mode")
	gs.revert_until = Gfx.now() + 11.4
	await _snap("9_revert", 10)
	gs.revert_until = -1.0
	ui.close()

	# ---- in a heist: pause menu, then Low vs Ultra
	game.set_players(1)
	game.load_level(0)
	await _wait(5)
	game.start_turn()
	game.freeze_ticks = 0
	var sts := [{"step": 0}]
	var path := [V(2, 9), V(9, 9)]
	while game.is_playing() and sts[0]["step"] < path.size():
		game.sim_tick(bot_inputs([path], sts))
	game.local_view().yaw = 0.15
	game.local_view().pitch = -0.12
	for p in [["low", 0], ["ultra", 3]]:
		gs.set_value("preset", p[1], false)
		await _snap("10_heist_%s" % p[0], 40)
		_last[p[0]] = _img
	_split("10_heist_low_vs_ultra")
	gs.set_value("preset", 2, false)
	game.open_pause()
	await _snap("11_pause")
	game.pause_open = false
	game._open_settings()
	ui.tab = 0
	ui.sel[0] = settings_index(0, "brightness")
	ui._snap_scroll()
	await _snap("12_ingame_settings")
	ui.close()
	quit()


func settings_index(tab: int, id: String) -> int:
	var rs: Array = gs.rows_in(tab)
	for i in rs.size():
		if rs[i]["id"] == id:
			return i
	return 0
