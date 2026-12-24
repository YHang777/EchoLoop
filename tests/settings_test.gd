extends "res://tests/run_tests.gd"
## Settings (scripts/settings.gd): the config file, presets really reaching the
## renderer, rebinding, and that no setting can change the simulation.
## Run:  godot --headless --path . --script res://tests/settings_test.gd -- --no-save

const TEST_PATH := "user://settings_test.cfg"

var gs: GameSettings


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	game.variant_override = BASE_LAYOUT.duplicate()
	root.add_child(game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	gs = GameSettings.inst()
	await _frames(3)
	_ok("the Settings autoload is in the tree", gs.is_inside_tree() and root.get_node_or_null("Settings") == gs)
	_ok("--no-save: settings never touch user://settings.cfg", not gs.persist)
	_ok("audio buses exist", BUSES_OK())
	_config_tests()
	game.set_players(2)
	game.load_level(0)
	await _frames(3)        # new viewports / environments / lights are configured a frame later
	_preset_tests()
	await _viewport_tests()
	_binding_tests()
	_toggle_tests()
	_palette_tests()
	_hash_tests()
	_ui_tests()
	gs.reset_all()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	print("ALL SETTINGS TESTS PASSED" if failures == 0 else "%d SETTINGS TEST(S) FAILED" % failures)
	quit(1 if failures > 0 else 0)


func BUSES_OK() -> bool:
	for b in ["Music", "SFX", "UI", "Voice"]:
		if AudioServer.get_bus_index(b) < 0:
			return false
	return true


# ---------------------------------------------------------------- file

func _config_tests() -> void:
	var a := GameSettings.new()
	a.path = TEST_PATH
	a._setup()
	a.persist = true
	a.values["fov"] = 92.0
	a.values["preset"] = 0
	a.values["mouse_invert"] = true
	a.values["vol_music"] = 35.0
	a.values["resolution"] = "1280x720"
	a.binds["p1_use"] = ["k:%d" % KEY_G, "m:%d" % MOUSE_BUTTON_RIGHT, "jb:%d" % JOY_BUTTON_B]
	a.save_file()
	var b := GameSettings.new()
	b.path = TEST_PATH
	b._setup()
	var loaded := b.load_file()
	_ok("config saves and loads", loaded and b.get_f("fov") == 92.0 and b.get_i("preset") == 0 and b.get_b("mouse_invert")
		and b.get_f("vol_music") == 35.0 and b.get_v("resolution") == "1280x720",
		str([b.get_v("fov"), b.get_v("preset"), b.get_v("mouse_invert"), b.get_v("vol_music"), b.get_v("resolution")]))
	_ok("bindings round-trip through the file", b.binds["p1_use"] == a.binds["p1_use"], str(b.binds["p1_use"]))
	var c := ConfigFile.new()
	c.load(TEST_PATH)
	c.set_value("settings", "fov", "garbage")
	c.save(TEST_PATH)
	var d := GameSettings.new()
	d.path = TEST_PATH
	d._setup()
	d.load_file()
	_ok("a corrupt value falls back to the default", d.get_f("fov") == 100.0, str(d.get_v("fov")))
	for x in [a, b, d]:
		x.free()
	GameSettings._inst = gs
	gs.apply_bindings()


# ---------------------------------------------------------------- presets reach the renderer

func _env() -> Environment:
	return game.heist._env_node.environment


func _lit_light() -> Light3D:
	for l in game.heist.find_children("*", "Light3D", true, false):
		if l.shadow_enabled and not l is DirectionalLight3D:
			return l
	return null


func _preset_tests() -> void:
	var vp: SubViewport = game.views[0].vp
	var light := _lit_light()
	_ok("the heist has a shadowed light to check", light != null)
	var want := {0: [1024, false, false, false, 20.0], 1: [2048, false, true, false, 35.0],
		2: [2048, false, true, true, 60.0], 3: [8192, true, true, true, 100.0]}
	for p in 4:
		gs.set_value("preset", p, false)
		var w: Array = want[p]
		var env := _env()
		var got := [vp.positional_shadow_atlas_size, env.ssao_enabled, env.glow_enabled, env.volumetric_fog_enabled,
			light.distance_fade_shadow if light else -1.0]
		_ok("preset %s: shadow atlas, SSAO, glow, fog, shadow distance applied" % ["Low", "Medium", "High", "Ultra"][p],
			got == w and light.distance_fade_enabled, "%s vs %s" % [got, w])
	# particles follow the density setting
	var parts: Array = game.heist.find_children("*", "CPUParticles3D", true, false)
	if not parts.is_empty():
		gs.set_value("preset", 0, false)
		var low: int = parts[0].amount
		gs.set_value("preset", 3, false)
		_ok("particle density: Low emits fewer particles than Ultra", low < parts[0].amount, "%d vs %d" % [low, parts[0].amount])
	# changing one option makes the preset Custom; matching a preset again names it
	gs.set_value("preset", 2, false)
	gs.set_value("glow", false, false)
	_ok("changing an option switches the preset to Custom", gs.get_i("preset") == 4)
	gs.set_value("glow", true, false)
	_ok("matching a preset again shows its name", gs.get_i("preset") == 2)
	gs.set_value("brightness", 130.0, false)
	_ok("brightness reaches the environment", is_equal_approx(_env().adjustment_brightness, 1.3), str(_env().adjustment_brightness))
	gs.set_value("brightness", 100.0, false)
	gs.set_value("fps_limit", 1, false)
	_ok("frame rate limit sets Engine.max_fps", Engine.max_fps == 60)
	gs.set_value("fps_limit", 6, false)
	_ok("unlimited frame rate", Engine.max_fps == 0)
	gs.set_value("fov", 90.0, false)
	_ok("FOV slider (horizontal) -> camera vertical FOV", absf(game.fov - GameSettings.vertical_fov(90.0)) < 0.01
		and absf(GameSettings.horizontal_fov(game.fov) - 90.0) < 0.01, str(game.fov))
	gs.set_value("fov", 100.0, false)
	gs.set_value("vol_sfx", 50.0, false)
	var sfx_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX"))
	_ok("SFX volume reaches its bus", absf(sfx_db - linear_to_db(0.5)) < 0.01, str(sfx_db))
	gs.set_value("vol_sfx", 0.0, false)
	_ok("0% mutes the bus", AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")))
	gs.set_value("vol_sfx", 100.0, false)


func _viewport_tests() -> void:
	var vp: SubViewport = game.views[0].vp
	var cases := [
		[{"aa": 0}, [Viewport.MSAA_DISABLED, Viewport.SCREEN_SPACE_AA_DISABLED, false]],
		[{"aa": 1}, [Viewport.MSAA_DISABLED, Viewport.SCREEN_SPACE_AA_FXAA, false]],
		[{"aa": 2}, [Viewport.MSAA_DISABLED, Viewport.SCREEN_SPACE_AA_SMAA, false]],
		[{"aa": 3}, [Viewport.MSAA_DISABLED, Viewport.SCREEN_SPACE_AA_DISABLED, true]],
		[{"aa": 4}, [Viewport.MSAA_2X, Viewport.SCREEN_SPACE_AA_DISABLED, false]],
		[{"aa": 6}, [Viewport.MSAA_8X, Viewport.SCREEN_SPACE_AA_DISABLED, false]],
	]
	for c in cases:
		for k in c[0]:
			gs.set_value(k, c[0][k], false)
		var got := [vp.msaa_3d, vp.screen_space_aa, vp.use_taa]
		_ok("anti-aliasing %s" % gs.value_text("aa"), got == c[1], "%s vs %s" % [got, c[1]])
	gs.set_value("render_scale", 50.0, false)
	gs.set_value("upscaler", 1, false)
	_ok("render scale 50% + FSR 1.0", is_equal_approx(vp.scaling_3d_scale, 0.5) and vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR)
	gs.set_value("upscaler", 2, false)
	_ok("FSR 2.2 turns MSAA / TAA off", vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2 and vp.msaa_3d == Viewport.MSAA_DISABLED
		and not vp.use_taa)
	gs.set_value("upscaler", 0, false)
	gs.set_value("render_scale", 100.0, false)
	gs.set_value("aa", 5, false)
	_ok("defaults: 100% bilinear, MSAA 4x", is_equal_approx(vp.scaling_3d_scale, 1.0) and vp.msaa_3d == Viewport.MSAA_4X)
	# a viewport created later picks the settings up by itself
	var late := SubViewport.new()
	game.add_child(late)
	await _frames(2)
	_ok("new 3D viewports are configured automatically", late.msaa_3d == Viewport.MSAA_4X
		and late.positional_shadow_atlas_size == GameSettings.SHADOW_ATLAS[gs.get_i("shadows")])
	late.queue_free()


# ---------------------------------------------------------------- input

func _binding_tests() -> void:
	var g := InputEventKey.new()
	g.physical_keycode = KEY_G
	var e := InputEventKey.new()
	e.physical_keycode = KEY_E
	var taken := gs.bind("p1_throw", 0, "k:%d" % KEY_E)
	_ok("binding E to throw takes it from use (no duplicates)", taken == "p1_use" and InputMap.event_is_action(e, "p1_throw")
		and not InputMap.event_is_action(e, "p1_use"))
	gs.bind("p1_use", 0, "k:%d" % KEY_G)
	_ok("rebinding reaches the InputMap", InputMap.event_is_action(g, "p1_use"))
	_ok("HUD hints follow the binding", gs.hint("p1_use") == "G" and game.hud.control_keys()[2][0] == "G", gs.hint("p1_use"))
	var code := GameSettings.event_code(g)
	var back := GameSettings.parse_event(code)
	_ok("event -> code -> event round-trips", back is InputEventKey and back.physical_keycode == KEY_G)
	for ev in [_mb(MOUSE_BUTTON_XBUTTON1), _jb(JOY_BUTTON_LEFT_SHOULDER), _ja(JOY_AXIS_TRIGGER_RIGHT)]:
		var c2 := GameSettings.event_code(ev)
		_ok("round-trip %s" % c2, c2 != "" and GameSettings.event_code(GameSettings.parse_event(c2)) == c2)
	gs.bind("p1_ping", 2, "ja:%d:1" % JOY_AXIS_TRIGGER_RIGHT)
	_ok("a trigger can be bound", InputMap.event_is_action(_ja(JOY_AXIS_TRIGGER_RIGHT), "p1_ping"))
	gs.binds["p1_sprint"][1] = "k:%d" % KEY_G     # G is on use: a hand-edited file can clash
	_ok("conflicts are detected", not gs.conflicts().is_empty())
	gs.reset_binds()
	_ok("reset to defaults", gs.binds == GameSettings.DEFAULT_BINDS and InputMap.event_is_action(e, "p1_use")
		and gs.conflicts().is_empty())
	gs.using_pad = true
	_ok("gamepad glyphs in hints", gs.hint("p1_use") == "A" and gs.move_hint().contains("STICK"), gs.hint("p1_use"))
	gs.values["glyphs"] = 2
	_ok("PlayStation glyphs", gs.hint("p1_use") == "✕" and gs.hint("p1_sprint") == "L2", gs.hint("p1_use"))
	gs.values["glyphs"] = 0
	gs.using_pad = false


func _mb(b: int) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = b as MouseButton
	return e


func _jb(b: int) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b as JoyButton
	return e


func _ja(a: int) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = a as JoyAxis
	e.axis_value = 1.0
	return e


func _toggle_tests() -> void:
	gs.values["sprint_mode"] = 1
	var seq: Array = []
	for down in [true, true, false, false, true, false]:
		if down:
			Input.action_press("p1_sprint")
		else:
			Input.action_release("p1_sprint")
		seq.append(gs.held("p1_sprint"))
	Input.action_release("p1_sprint")
	_ok("toggle sprint: press on, press again off", seq == [true, true, true, true, false, false], str(seq))
	gs.values["sprint_mode"] = 0
	Input.action_press("p1_sprint")
	var h1 := gs.held("p1_sprint")
	Input.action_release("p1_sprint")
	_ok("hold sprint", h1 and not gs.held("p1_sprint"))


func _palette_tests() -> void:
	gs.set_value("colorblind", 1, false)
	_ok("colour-blind palette swaps team / cone colours", Gfx.PLAYER["C"] != GameSettings.PALETTES[0]["PLAYER"]["C"]
		and Gfx.CONE_CALM == GameSettings.PALETTES[1]["CONE_CALM"])
	gs.set_value("colorblind", 0, false)
	_ok("and back", Gfx.PLAYER["C"] == GameSettings.PALETTES[0]["PLAYER"]["C"])
	gs.set_value("third_person", true, false)
	_ok("third person by default", game.third_person)
	gs.set_value("third_person", false, false)


# ---------------------------------------------------------------- the simulation can't see settings

## Plays the reference duo plan for heist 1 with the renderer updating as it would on
## screen, and returns the world hash after every tick.
func _hash_run() -> Array:
	var hashes: Array = []
	game.set_players(2)
	game.load_level(0)
	var plans: Array = ref_plans(0, 2)["loops"]
	for loop_plans in plans:
		game.start_turn()
		var sts: Array = []
		for i in game.lives.size():
			sts.append({"step": 0})
		var guard := 0
		while game.is_playing() and guard < 100000:
			guard += 1
			game.sim_tick(bot_inputs(loop_plans, sts))
			hashes.append(game.world_hash())
			if guard % 4 == 0:
				game.heist.update(1.0 / 15.0, game.ghosts + game.lives, game.pings, true)
		if game.state_name() != "BRIEFING":
			break
	hashes.append(game.state_name())
	return hashes


func _hash_tests() -> void:
	gs.set_value("preset", 0, false)
	for kv in [["aa", 0], ["render_scale", 50.0], ["colorblind", 2], ["reduce_flashing", true], ["third_person", true],
			["head_bob", false], ["camera_shake", false], ["fov", 70.0], ["sprint_mode", 1], ["particles", 0],
			["hud_scale", 75.0], ["brightness", 60.0], ["mouse_sens", 0.3], ["deadzone", 45.0],
			["touch_preset", 1], ["touch_size", 140.0], ["touch_opacity", 30.0], ["touch_stick", 1], ["touch_stick_size", 70.0],
			["touch_layout", "{\"1\": {\"p1_use\": [\"l\", \"b\", 120, 110, 1.2]}}"]]:
		gs.set_value(kv[0], kv[1], false)
	var low := _hash_run()
	gs.reset_all()
	gs.set_value("preset", 3, false)
	for kv in [["aa", 6], ["upscaler", 2], ["colorblind", 1], ["fov", 110.0], ["brightness", 140.0], ["mouse_sens", 3.0]]:
		gs.set_value(kv[0], kv[1], false)
	var ultra := _hash_run()
	_ok("world_hash is identical with Low vs Ultra settings (%d ticks, %s)" % [low.size() - 1, low[-1]],
		low == ultra and low.size() > 600 and low[-1] == "WON",
		"" if low == ultra else "first difference at tick %d" % _first_diff(low, ultra))
	gs.reset_all()


func _first_diff(a: Array, b: Array) -> int:
	for i in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return i
	return mini(a.size(), b.size())


# ---------------------------------------------------------------- the menu, driven by keys

func _key(k: int) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k as Key
	e.keycode = k as Key
	e.pressed = true
	root.push_input(e)
	var up := e.duplicate()
	up.pressed = false
	root.push_input(up)


func _ui_tests() -> void:
	game.state = game.State.TITLE
	game.menu_sel = 4
	_key(KEY_ENTER)
	var ui = gs.ui
	_ok("SETTINGS on the title opens the menu", ui.visible and game.settings_open)
	ui.tab = 0
	_key(KEY_E)
	_key(KEY_E)
	_ok("E switches tabs", ui.tab == 2)
	ui.sel[2] = 5                    # Use / interact
	ui.col = 0
	_key(KEY_ENTER)
	_ok("ENTER on a binding listens", ui.listening)
	_key(KEY_H)
	_ok("pressing a key binds it", not ui.listening and gs.binds["p1_use"][0] == "k:%d" % KEY_H)
	_key(KEY_ESCAPE)
	_ok("ESC closes the menu and tells the game", not ui.visible and not game.settings_open)
	gs.reset_binds()
	game._open_settings()
	ui.tab = 0
	ui.sel[0] = 0
	var before: int = gs.get_i("vsync")
	ui.sel[0] = gs.rows_in(0).map(func(r): return r["id"]).find("vsync")
	_key(KEY_D)
	_ok("D steps a choice", gs.get_i("vsync") == (before + 1) % 4)
	_key(KEY_A)
	_key(KEY_ESCAPE)
	_ok("closed again", not ui.visible)
