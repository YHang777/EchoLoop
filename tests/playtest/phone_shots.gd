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
	var s := tc._s()
	_hud_scene()
	await _u("20_touch_idle")
	# a thumb on the stick, pushed up-right
	var sc := Vector2(275 * s, Hud.H - 150 * s)
	_touch(0, _px(sc), true)
	_drag(0, _px(sc + Vector2(30, -48) * s), Vector2(30, -48))
	await _u("21_touch_stick", 6)
	_touch(0, _px(sc), false)
	# Use held (glows gold)
	var use := Vector2(Hud.W - 118 * s, Hud.H - 152 * s)
	_touch(1, _px(use), true)
	await _u("22_touch_use_held", 6)
	_touch(1, _px(use), false)
	# ping: press and slide left to "Wait"
	var ping := Vector2(Hud.W - 124 * s, Hud.H - 280 * s)
	_touch(2, _px(ping), true)
	await create_timer(0.6).timeout
	_drag(2, _px(ping + Vector2(-60, 0)), Vector2(-60, 0))
	await _u("23_touch_ping_wheel", 4)
	_touch(2, _px(ping + Vector2(-60, 0)), false)
	await _wait(6)
	# emote: press and slide up
	var emo := Vector2(Hud.W - 222 * s, Hud.H - 316 * s)
	_touch(3, _px(emo), true)
	_drag(3, _px(emo + Vector2(0, -50)), Vector2(0, -50))
	await _u("24_touch_emote_wheel", 4)
	_touch(3, _px(emo + Vector2(0, -50)), false)
	await _wait(6)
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
	await _phone()
	print("UI SHOTS DONE")
	quit()
