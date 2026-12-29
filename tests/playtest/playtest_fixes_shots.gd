extends SceneTree
## The playtest fixes, seen through the real game with real input (Input.parse_input_event on
## main.tscn): the guide's first steps, its pause menu, tip cards, the loop choice, Settings
## over a heist, the online menu on small screens. Shots -> shots/pf_<scen>_NN_<name>.png.
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --position 3000,0 \
##     --script res://tests/playtest/playtest_fixes_shots.gd -- --no-save scen=desk|phone|small [--touch --web-dpr=2]

var game
var scen := "desk"
var n := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("scen="):
			scen = a.substr(5)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_go.call_deferred()


func fr(k: int) -> void:
	for i in k:
		await process_frame


func sec(s: float) -> void:
	await create_timer(s).timeout


func key(kc: int, hold := 2) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = kc as Key
	e.keycode = kc as Key
	e.pressed = true
	if kc >= 32 and kc < 127:
		e.unicode = kc
	Input.parse_input_event(e)
	await fr(hold)
	var u := e.duplicate()
	u.pressed = false
	Input.parse_input_event(u)
	await fr(2)


func kdown(kc: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = kc as Key
	e.keycode = kc as Key
	e.pressed = down
	Input.parse_input_event(e)


func holdk(kc: int, s: float) -> void:
	kdown(kc, true)
	await sec(s)
	kdown(kc, false)
	await fr(2)


func pad(b: int, hold := 2) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = b as JoyButton
	e.pressed = true
	e.device = 0
	Input.parse_input_event(e)
	await fr(hold)
	var u := e.duplicate()
	u.pressed = false
	Input.parse_input_event(u)
	await fr(2)


func axis(ax: int, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = ax as JoyAxis
	e.axis_value = v
	e.device = 0
	Input.parse_input_event(e)


## window pixel coords
func touch(p: Vector2, down: bool, idx := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = p
	e.pressed = down
	Input.parse_input_event(e)


func drag(p: Vector2, rel: Vector2, idx := 0) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = p
	e.relative = rel
	e.screen_relative = rel
	Input.parse_input_event(e)


func tap(p: Vector2, idx := 0) -> void:
	touch(p, true, idx)
	await fr(3)
	touch(p, false, idx)
	await fr(4)


## UI canvas coords -> window coords
func ui2win(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func click(p: Vector2, btn := MOUSE_BUTTON_LEFT) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	Input.parse_input_event(m)
	await fr(1)
	var e := InputEventMouseButton.new()
	e.button_index = btn
	e.position = p
	e.global_position = p
	e.pressed = true
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(e)
	await fr(2)
	var u := e.duplicate()
	u.pressed = false
	u.button_mask = 0
	Input.parse_input_event(u)
	await fr(3)


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	n += 1
	var img := root.get_texture().get_image()
	if img.get_width() > 1400:
		img.resize(1400, int(1400.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	var p := "res://shots/pf_%s_%02d_%s.png" % [scen, n, name]
	img.save_png(p)
	print("SHOT ", p)


func dump(tag: String) -> void:
	var g = game
	var d := {
		"st": g.state_name(), "intro": g.intro != null, "pause": g.pause_open, "settings": g.settings_open,
		"confirm": String(g.confirm.get("title", "")), "ask": g.guide.asking, "guide": g.guide.active,
		"lock": g.lockpick != null, "keypad": g.keypad_open, "esc": g.esc_menu_open(),
		"hide_world": g.hideout_world.active, "hide_ui": g.prog.hideout.visible, "payout": g.prog.payout_ui.visible,
		"online": g.online_ui.visible, "curtain": g.curtain != null and g.curtain.is_up(), "dealing": g.dealing,
		"lc": g.loop_choice.st["mode"],
		"mouse": Input.mouse_mode, "title_msg": g.title_msg, "lvl": g.level_index, "lobby_msg": g.lobby_msg,
	}
	if g.lives.size() > 0 and g.lives[0] != null:
		d["pos"] = g.lives[0].position.snapped(Vector2(0.1, 0.1))
	if g.design_hud != null:
		d["tips"] = g.design_hud._tips.map(func(t): return str(t[4]) if t.size() > 4 else "?")
	print("DUMP ", tag, " ", d)


func _go() -> void:
	await fr(10)
	print("SCEN ", scen, " touch=", Touch.on, " win=", root.size, " ui=", root.content_scale_size)
	await call("s_" + scen)
	print("SCEN DONE")
	game.quit_game()
	await sec(1.0)
	quit()


func fresh() -> void:
	game.prog.persist = false
	game.prog.reset_state()
	game.prog.guide_state = 0
	game.guide._asked_session = false


func skip_intro() -> void:
	for i in 40:
		if game.intro == null:
			break
		await key(KEY_ESCAPE)
		await sec(0.3)
		await key(KEY_SPACE)
		await sec(0.3)



## a hud hit rect centre (by its key) -> window coords
func hud_at(group: String, key) -> Vector2:
	var hs: Array = game.hud._mhits.get(group, [])
	for h in hs:
		if h.size() > 1 and str(h[1]) == str(key):
			return root.get_final_transform() * (game.hud.get_global_transform_with_canvas() * (h[0] as Rect2).get_center())
	print("NO HIT ", group, " ", key)
	return Vector2(-1, -1)


func ask_at(i: int) -> Vector2:
	for h in game.guide._ask_hits:
		if int(h[1]) == i:
			return root.get_final_transform() * (game.guide._ui.get_global_transform_with_canvas() * (h[0] as Rect2).get_center())
	return Vector2(-1, -1)


func resize(sz: Vector2i) -> void:
	DisplayServer.window_set_size(sz)
	root.size = sz
	await fr(6)


# ---------------------------------------------------------------- scenarios

## Desktop: the first-launch question, the guide's briefing tip, its first view, Esc in the
## guide (the pause menu with Skip the guide), Settings over the heist (Audio), the loop choice.
func s_desk() -> void:
	fresh()
	await skip_intro()
	await sec(2.0)
	await shot("ask")
	await key(KEY_ENTER)
	await sec(3.5)
	dump("guide briefing")
	await shot("guide_brief")
	await key(KEY_ENTER)
	await sec(2.5)
	dump("guide play")
	await shot("guide_first_view")
	await key(KEY_ESCAPE)
	await sec(0.5)
	dump("esc in guide")
	await shot("guide_pause")
	game.pause_sel = game.pause_items().map(func(it): return it[0]).find("settings")
	await key(KEY_ENTER)
	await sec(0.6)
	await shot("settings_over_heist")
	await key(KEY_E)
	await sec(0.5)
	await shot("settings_audio")
	await key(KEY_ESCAPE)
	await sec(0.4)
	game.pause_sel = game.pause_items().map(func(it): return it[0]).find("skip_guide")
	await key(KEY_ENTER)
	await sec(0.4)
	dump("skip confirm")
	await shot("skip_confirm")
	await key(KEY_ESCAPE)
	await sec(0.3)
	await key(KEY_ESCAPE)
	await sec(0.3)
	# a pad user: the tip card's B, the loadout hint
	await pad(JOY_BUTTON_DPAD_LEFT)
	await sec(0.3)
	await shot("pad_tip")
	# a controller unplugged while a keyboard player plays: no pause
	GameSettings.inst().using_pad = false
	Input.joy_connection_changed.emit(0, false)
	await sec(0.3)
	dump("unplug kb")
	GameSettings.inst().using_pad = true
	Input.joy_connection_changed.emit(0, false)
	await sec(0.4)
	dump("unplug pad")
	await shot("unplug_pad")
	await key(KEY_ESCAPE)
	await sec(0.3)
	# leave the guide; a real heist's loop choice
	game.guide.skip()
	await sec(1.5)
	await key(KEY_ENTER)
	await sec(3.0)
	dump("heist brief")
	await shot("heist_brief")
	await pad(JOY_BUTTON_START)
	await sec(0.5)
	await shot("brief_pause_pad")
	await pad(JOY_BUTTON_B)
	await sec(0.3)
	await key(KEY_ENTER)
	await sec(2.0)
	await holdk(KEY_W, 0.8)
	await key(KEY_G)
	for i in 30:
		await sec(0.25)
		if game.state_name() == "BRIEFING":
			break
	await sec(0.6)
	await shot("loop_choice")
	await key(KEY_P)
	await sec(0.6)
	await shot("replay")
	await pad(JOY_BUTTON_B)
	await sec(0.4)
	dump("pad B in replay")
	await shot("after_pad_b")
	# the online menu
	game.guide.skip()
	game._leave_to_title()
	await sec(1.5)
	game.menu_sel = 2
	await key(KEY_ENTER)
	await sec(1.0)
	await shot("online_menu")
	await key(KEY_UP)
	await key(KEY_UP)
	await key(KEY_UP)
	await sec(0.3)
	await shot("online_name_focus")


## A phone (--touch --web-dpr=2): the guide's first tip clear of the stick and Note, the Skip
## pill and its step dots, at 1688x780 and 1136x640.
func s_phone() -> void:
	fresh()
	await skip_intro()
	await sec(2.0)
	await shot("ask")
	await tap(ask_at(0))
	await sec(3.5)
	await shot("brief")
	await tap(hud_at("card_keys", "ENTER"))
	await sec(2.5)
	await shot("play_1688")
	await resize(Vector2i(1136, 640))
	await sec(1.0)
	await shot("play_1136")
	var dh = game.design_hud
	print("BAND hits=", dh._close_hits, " size=", dh.size, " band=", dh._free_band(232.0, 290.0), " btns=", game.touch_ui._buttons().map(func(b): return [b[0], b[1], b[2]]))
	await resize(Vector2i(780, 1688))
	await sec(0.6)
	dump("portrait")
	await resize(Vector2i(1688, 780))
	await sec(0.6)
	await shot("after_portrait")


## Small screens: the online menu at 568x320 with touch (desktop build: 4 cards), the title's
## job cards, and the online pages at 1280x720.
func s_small() -> void:
	fresh()
	game.prog.guide_state = 1
	await skip_intro()
	await sec(1.5)
	if game.guide.asking:
		await key(KEY_ESCAPE)
	await sec(0.5)
	await shot("title")
	game.menu_sel = 2
	await key(KEY_ENTER)
	await sec(1.0)
	await shot("online")
	game.online_ui.sel = 2
	await key(KEY_ENTER)
	await sec(0.8)
	await shot("direct")
	# the smallest phone canvas (an iPhone SE's 568 x 320), the same pages
	get_root().min_size = Vector2i.ZERO
	await resize(Vector2i(568, 320))
	await sec(0.6)
	await shot("direct_568")
	await key(KEY_ESCAPE)
	await sec(0.5)
	await shot("online_568")
	await key(KEY_ESCAPE)
	await sec(0.6)
	await shot("title_568")
