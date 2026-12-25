extends "res://tests/playtest/ui_shots.gd"
## Phone pass: every screen at a phone's landscape size, with the touch controls on.
## The save is never written. Needs a GPU:
##   godot --path . --script res://tests/playtest/phone_shots.gd -- --no-save --touch <tag> [WxH] [only=<screen>]
## Default size 1688x780 (an 844x390 CSS px iPhone at 2x). -> shots/ui_<tag>_<screen>_<size>.png
## Shots 20+ are the touch controls: the stick under a thumb, a held Use, the ping and emote
## wheels opened from their buttons, Settings > Controls, the online code box.


func _touch(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = down
	Input.parse_input_event(e)


func _drag(i: int, p: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = p
	e.relative = rel
	Input.parse_input_event(e)


## UI space -> window pixels (the touch events arrive in window pixels, like a browser's).
func _px(p: Vector2) -> Vector2:
	return get_root().get_final_transform() * p


func _phone() -> void:
	var tc: TouchControls = null
	for c in game.get_children():
		for d in c.get_children():
			if d is TouchControls:
				tc = d
	if tc == null:
		print("PHONE: no touch controls (run with --touch)")
		return
	_hud_scene()
	await _u("20_touch_idle")
	var b := {}
	for x in tc._buttons():
		b[x[0]] = x[1]
	# a thumb on the stick, pushed up-right
	var sc: Vector2 = TouchLayout.stick(Vector2(Hud.W, Hud.H), tc._opts(), Touch.insets())[0]
	_touch(0, _px(sc), true)
	_drag(0, _px(sc + Vector2(30, -40)), Vector2(30, -40))
	await _u("21_touch_stick", 6)
	_touch(0, _px(sc), false)
	# Use held (glows gold)
	_touch(1, _px(b["p1_use"]), true)
	await _u("22_touch_use_held", 6)
	_touch(1, _px(b["p1_use"]), false)
	# ping: press and slide left to "Wait"
	_touch(2, _px(b["p1_ping"]), true)
	await create_timer(0.6).timeout
	_drag(2, _px(b["p1_ping"] + Vector2(-60, 0)), Vector2(-60, 0))
	await _u("23_touch_ping_wheel", 4)
	_touch(2, _px(b["p1_ping"] + Vector2(-60, 0)), false)
	await _wait(6)
	# emote: press and slide down
	_touch(3, _px(b["p1_emote"]), true)
	_drag(3, _px(b["p1_emote"] + Vector2(0, 50)), Vector2(0, 50))
	await _u("24_touch_emote_wheel", 4)
	_touch(3, _px(b["p1_emote"] + Vector2(0, 50)), false)
	await _wait(6)
	# the three layouts, the fixed stick, and the layout editor
	var gs := GameSettings.inst()
	gs.set_value("touch_preset", 1, false)
	await _u("28_touch_left_handed")
	gs.set_value("touch_preset", 2, false)
	await _u("29_touch_compact")
	gs.set_value("touch_preset", 0, false)
	gs.set_value("touch_stick", 1, false)
	gs.set_value("touch_opacity", 50.0, false)
	await _u("30_touch_fixed_stick_50")
	gs.set_value("touch_stick", 0, false)
	gs.set_value("touch_opacity", 85.0, false)
	tc.begin_edit()
	await _u("31_touch_edit")
	# a button held mid-drag: the panel steps back (faint) so the screen around it shows
	if tc._edit_lay.has("p1_note"):
		tc._edit_drag[0] = {"id": "p1_note", "off": Vector2.ZERO}
		tc.queue_redraw()
		await _u("31b_touch_edit_dragging")
		tc._edit_drag.clear()
		tc.queue_redraw()
	var ping: Vector2 = tc._edit_lay["p1_ping"]["c"]
	tc._edit_sel = "p1_ping"
	tc.edit_drop("p1_ping", ping + Vector2(-140, -30))
	tc.edit_resize("p1_ping", 1.3)
	await _u("32_touch_edit_moved")
	tc.end_edit()
	# Settings > Touch: layouts, button size and opacity, the stick
	gs.open_menu(Callable(), GameSettings.TOUCH_TAB)
	await _u("33_touch_settings_touch")
	gs.ui.close()
	# Settings > Controls on a phone: the Touch rows, no key bindings
	GameSettings.inst().open_menu(Callable(), 2)
	await _u("25_touch_settings_controls")
	GameSettings.inst().ui.close()
	# the online code box
	game.online_ui.open(Callable(), 2)
	await _u("26_online_join")
	game.online_ui.open(Callable(), 0)
	await _u("27_online_menu")
	game.online_ui.close()
	print("PHONE SHOTS DONE")


func _shots() -> void:
	sizes = [Vector2i(1688, 780)]
	tag = "phone"
	_uarg()
	await _wait(5)
	game.show_paths = false
	game.variant_override = BASE_LAYOUT.duplicate()
	_make_win()
	await _set_sz(sizes[0])
	cur = "%dx%d" % [sizes[0].x, sizes[0].y]
	if only == "" or not only.begins_with("2"):
		await _screens()
	# the story intro on a phone: the 2.39:1 picture fills the width, its captions above the
	# bottom edge (a lower caption, a comic panel, the echo line), the skip ring in the corner
	if only == "" or only.begins_with("14"):
		game.play_intro()
		var cin: Cinematic = game.intro
		cin.playing = false
		for at in [["14a_intro_caption", 3.0], ["14b_intro_tag", 11.5], ["14c_intro_panel", 23.5], ["14d_intro_echo", 53.5]]:
			for k in 6:
				cin.seek(at[1])
				await process_frame
			cin._hint = 3.0
			await _u(at[0], 4)
		cin.queue_free()
		game.intro = null
		await _wait(3)
	await _phone()
	print("UI SHOTS DONE")
	quit()
