extends "res://tests/run_tests.gd"
## Touch controls (scripts/touch_controls.gd) and the keypad's tap map (hud.keypad_key_at):
## a tap on each keypad key types that key, a tap off the keys does nothing, a tap while
## lock picking sets the pin (p1_use), and the on-screen Use button sends p1_use. Display and
## input only: the taps go through the same actions and keys as the keyboard.
## Run:  godot --headless --path . --script res://tests/touch_test.gd -- --no-save


## TouchControls with its two outputs recorded instead of sent to Input.
class SpyControls extends TouchControls:
	var acts: Array = []
	var keys: Array = []

	func _act(action: String, down: bool) -> void:
		acts.append([action, down])

	func _key(kc: int) -> void:
		keys.append(kc)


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
	await _frames(3)
	game.set_players(1)
	game.load_level(0)
	await _frames(3)
	game.start_turn()
	game.state = game.State.PLAYING
	await _frames(2)
	_keypad_map_tests()
	_layout_tests()
	var was_on := Touch.on
	Touch.on = true
	var tc := SpyControls.new()
	tc.game = game
	game.add_child(tc)
	await _frames(1)
	_ok("touch: heist controls are up while playing", tc._play_mode())
	_lockpick_tests(tc)
	_keypad_tap_tests(tc)
	_button_tests(tc)
	_edit_tests(tc)
	tc.queue_free()
	Touch.on = was_on
	print("ALL TESTS PASSED" if failures == 0 else "%d TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


## The phone sizes the layout is planned for (window px -> the compact canvas, 2x screens).
const SIZES := [Vector2i(1688, 780), Vector2i(2400, 1080), Vector2i(1334, 750), Vector2i(2048, 1536)]


func _layout_tests() -> void:
	var all_ok := true
	var sizes_ok := true
	var notch_ok := true
	var info := ""
	for px in SIZES:
		var sz := Vector2(px) / 2.0      # (the page renders at 2x: one UI px per CSS px)
		for p in TouchLayout.PRESETS.size():
			for stick in 2:
				var o := {"preset": p, "size": 100.0, "stick": stick, "stick_size": 100.0, "custom": {}}
				var lay := TouchLayout.resolve(sz, o)
				var bad := TouchLayout.problems(lay, sz, o)
				# the fixed stick ring: on screen, off the buttons and the HUD's text
				var st: Array = TouchLayout.stick(sz, o)
				for id in lay:
					if (st[0] as Vector2).distance_to(lay[id]["c"]) < st[1] + lay[id]["r"] + 8.0:
						bad.append("stick on " + id)
				for zn in TouchLayout.hud_zones(sz, o):
					if stick == 1 and TouchLayout._circle_hits(st[0], st[1], TouchLayout.hud_zones(sz, o)[zn]):
						bad.append("stick on the HUD " + zn)
				# the guide's Skip tutorial pill and step dots (tutorial.gd): off the stick's ring
				# (the floating stick's resting ring too), the buttons (problems) and the other HUD text
				var gz: Rect2 = TouchLayout.hud_zones(sz, o)["guide"]
				if not gz.grow(0.5).encloses(game.guide.zone_row(gz, 6)[0]):
					bad.append("the guide row overflows its zone (%s in %s)" % [game.guide.zone_row(gz, 6)[0], gz])
				if TouchLayout._circle_hits(st[0], st[1] + 8.0, gz):
					bad.append("stick on the guide pill")
				for zn in ["top", "kit", "objective", "prompt", "timeline", "carry"]:
					if gz.intersects(TouchLayout.hud_zones(sz, o)[zn]):
						bad.append("guide pill on the HUD " + zn)
				if not bad.is_empty():
					all_ok = false
					info += " %s %s: %s" % [px, TouchLayout.PRESETS[p], bad]
				if lay["p1_use"]["r"] * 2.0 < 64.0 - 0.01 or lay["p1_ping"]["r"] * 2.0 < 48.0 - 0.01:
					sizes_ok = false
					info += " %s %s: Use %.0f px, Ping %.0f px" % [px, TouchLayout.PRESETS[p], lay["p1_use"]["r"] * 2.0, lay["p1_ping"]["r"] * 2.0]
			# an iPhone held sideways: the notch side and the home bar
			var o2 := {"preset": p, "size": 100.0, "custom": {}}
			var ins := [47.0, 0.0, 47.0, 21.0]
			var lay2 := TouchLayout.resolve(sz, o2, ins)
			if not TouchLayout.problems(lay2, sz, o2, ins).is_empty():
				notch_ok = false
				info += " notch %s %s: %s" % [px, TouchLayout.PRESETS[p], TouchLayout.problems(lay2, sz, o2, ins)]
	_ok("touch layout: no button on another, off screen, or on the HUD's text or the guide pill (3 presets, floating and fixed stick, 4 screens)", all_ok, info)
	_ok("touch layout: Use at least 64 px, the arc buttons at least 48 px (every preset, every screen)", sizes_ok, info)
	_ok("touch layout: clear of the notch and the home bar (safe-area insets)", notch_ok, info)
	# left-handed: the same buttons mirrored, the stick on the right
	var sz := Vector2(844, 390)
	var a := TouchLayout.resolve(sz, {"preset": 0, "custom": {}})
	var b := TouchLayout.resolve(sz, {"preset": 1, "custom": {}})
	var mirrored := a.keys() == b.keys()
	for id in a:
		mirrored = mirrored and absf(b[id]["c"].x - (sz.x - a[id]["c"].x)) < 0.01 and absf(b[id]["c"].y - a[id]["c"].y) < 0.01 \
			and absf(b[id]["r"] - a[id]["r"]) < 0.01
	var sa: Array = TouchLayout.stick(sz, {"preset": 0})
	var sb: Array = TouchLayout.stick(sz, {"preset": 1})
	mirrored = mirrored and absf(sb[0].x - (sz.x - sa[0].x)) < 0.01
	_ok("left-handed: every button and the stick mirrored left to right", mirrored)
	_ok("left-handed: the stick zone is the right 40%", TouchLayout.stick_zone(sz, {"preset": 1}).has_point(Vector2(sz.x - 20, 200))
		and not TouchLayout.stick_zone(sz, {"preset": 1}).has_point(Vector2(20, 200)))
	var c := TouchLayout.resolve(sz, {"preset": 2, "custom": {}})
	_ok("compact: smaller buttons than Default", c["p1_use"]["r"] < a["p1_use"]["r"] and c["p1_ping"]["r"] < a["p1_ping"]["r"])
	var big := TouchLayout.resolve(Vector2(667, 375), {"preset": 0, "size": 140.0, "custom": {}})
	_ok("button size 140% on the smallest phone: shrunk to fit, still no overlaps",
		TouchLayout.problems(big, Vector2(667, 375), {"preset": 0}).is_empty())


func _edit_tests(tc: SpyControls) -> void:
	var gs := GameSettings.inst()
	gs.set_value("touch_preset", 0, false)
	gs.set_value("touch_layout", "", false)
	tc.begin_edit()
	_ok("edit layout: opens with every button, Throw included", tc.editing and tc._edit_lay.size() == TouchLayout.BUTTONS.size())
	var sr := tc._sr()
	# dragged off the screen: kept on it
	var p := tc.edit_drop("p1_ping", Vector2(-500, -500))
	var r: float = tc._edit_lay["p1_ping"]["r0"] * tc._edit_lay["p1_ping"]["k"]
	_ok("edit layout: a button dragged off screen stays on it", sr.encloses(Rect2(p - Vector2.ONE * r, Vector2.ONE * r * 2.0)), str(p))
	_ok("edit layout: ...and off the HUD's text and the other buttons", tc.edit_fits("p1_ping", p, r))
	# dropped right on Use: moved to the nearest free spot
	var use_c: Vector2 = tc._edit_lay["p1_use"]["c"]
	var q := tc.edit_drop("p1_sprint", use_c)
	var rs: float = tc._edit_lay["p1_sprint"]["r0"]
	_ok("edit layout: a button dropped on another moves to a free spot", q.distance_to(use_c) >= rs + tc._edit_lay["p1_use"]["r0"] + TouchLayout.GAP - 0.01, str(q))
	_ok("edit layout: snapped to the grid", is_equal_approx(fmod(q.x, TouchLayout.GRID), 0.0) and is_equal_approx(fmod(q.y, TouchLayout.GRID), 0.0))
	tc.edit_resize("p1_use", 1.4)
	var ku: float = tc._edit_lay["p1_use"]["k"]
	_ok("edit layout: resizing never makes a button overlap", tc.edit_fits("p1_use", use_c, tc._edit_lay["p1_use"]["r0"] * ku), "k %.2f" % ku)
	# Done: saved, read back the same
	var want := {}
	for id in tc._edit_lay:
		want[id] = [tc._edit_lay[id]["c"], tc._edit_lay[id]["r0"] * tc._edit_lay[id]["k"]]
	tc.edit_commit()
	_ok("edit layout: Done closes it and saves the layout", not tc.editing and tc.edit_saved and String(gs.values["touch_layout"]) != "")
	var cfg := ConfigFile.new()
	for id in gs.values:
		cfg.set_value("settings", id, gs.values[id])
	var text := cfg.encode_to_text()
	var back := ConfigFile.new()
	back.parse(text)
	var o := TouchLayout.opts_from(gs)
	o["custom"] = TouchLayout.parse_custom(String(back.get_value("settings", "touch_layout", "")))
	var lay := TouchLayout.resolve(Vector2(tc._W(), tc._H()), o, Touch.insets(), TouchLayout.BUTTONS.keys())
	var same := true
	var diff := ""
	for id in want:
		if (lay[id]["c"] as Vector2).distance_to(want[id][0]) > 0.6 or absf(lay[id]["r"] - want[id][1]) > 0.6:
			same = false
			diff += " %s %s vs %s" % [id, lay[id]["c"], want[id][0]]
	_ok("edit layout: the settings file round trip puts every button back", same, diff)
	_ok("edit layout: the edited layout has no overlaps", TouchLayout.problems(lay, Vector2(tc._W(), tc._H()), o, Touch.insets()).is_empty(),
		str(TouchLayout.problems(lay, Vector2(tc._W(), tc._H()), o, Touch.insets())))
	# Reset to default, then Cancel: the saved layout stays as it was
	tc.begin_edit()
	tc.edit_reset()
	tc.end_edit()
	_ok("edit layout: Cancel keeps the saved layout", String(gs.values["touch_layout"]) != "" and not tc.edit_saved)
	tc.begin_edit()
	tc.edit_reset()
	tc.edit_commit()
	_ok("edit layout: Reset to default, then Done, clears it", String(gs.values["touch_layout"]) == "")


## The centre of keypad cell i (0..11: 1-9, CLR, 0, ESC), the same grid _draw_keypad uses.
func _cell(i: int) -> Vector2:
	var r := Rect2(Hud.W / 2.0 - 116, Hud.H / 2.0 - 176, 232, 330)
	return r.position + Vector2(28 + (i % 3) * 58 + 29, 107 + (i / 3) * 50 + 25)


func _keypad_map_tests() -> void:
	var hud = game.hud
	var want := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_BACKSPACE, KEY_0, KEY_ESCAPE]
	var got: Array = []
	for i in 12:
		got.append(hud.keypad_key_at(_cell(i)))
	_ok("keypad: each key's centre maps to its key (1-9, CLR = Backspace, 0, ESC)", got == want, str(got))
	var edges_ok := true
	for i in 12:      # just inside each key's corners still hits it
		var c := _cell(i)
		for d in [Vector2(-27, -23), Vector2(27, 23)]:
			if hud.keypad_key_at(c + d) != want[i]:
				edges_ok = false
	_ok("keypad: a tap near a key's edge still hits it", edges_ok)
	var off := [Vector2(4, 4), Vector2(Hud.W / 2.0, Hud.H / 2.0 - 160), _cell(0) + Vector2(-60, 0), _cell(11) + Vector2(60, 0),
		_cell(10) + Vector2(0, 60), Vector2(Hud.W - 4, Hud.H - 4)]
	_ok("keypad: taps off the keys (the display, the frame, outside) do nothing",
		off.all(func(p): return hud.keypad_key_at(p) == -1))


func _lockpick_tests(tc: SpyControls) -> void:
	game.lockpick = Lockpick.new()
	tc.acts.clear()
	tc._down(0, Vector2(Hud.W * 0.6, Hud.H * 0.5), true)
	_ok("lock picking: a tap anywhere presses Use (sets the pin)", tc.acts == [["p1_use", true]], str(tc.acts))
	tc._up(0, Vector2(Hud.W * 0.6, Hud.H * 0.5))
	_ok("lock picking: lifting the finger releases Use", tc.acts == [["p1_use", true], ["p1_use", false]], str(tc.acts))
	var b: Array = tc._buttons()
	_ok("lock picking: only the Give up button is on screen", b.size() == 1 and b[0][0] == "esc" and b[0][3] == "Give up")
	tc.keys.clear()
	tc._down(1, b[0][1], true)
	tc._up(1, b[0][1])
	_ok("lock picking: Give up sends Esc", tc.keys == [KEY_ESCAPE], str(tc.keys))
	game.lockpick = null


func _keypad_tap_tests(tc: SpyControls) -> void:
	game.keypad_open = true
	tc.keys.clear()
	tc.acts.clear()
	for i in [3, 6, 10, 9, 11]:      # 4, 7, 0, CLR, ESC
		tc._down(i, _cell(i), true)
		tc._up(i, _cell(i))
	_ok("keypad: taps type 4, 7, 0, then CLR (Backspace) and ESC", tc.keys == [KEY_4, KEY_7, KEY_0, KEY_BACKSPACE, KEY_ESCAPE], str(tc.keys))
	tc.keys.clear()
	tc._down(0, Vector2(8, 8), true)
	tc._up(0, Vector2(8, 8))
	_ok("keypad: a tap off the pad types nothing and moves nothing", tc.keys.is_empty() and tc.acts.is_empty() and game.touch_move == Vector2.ZERO)
	_ok("keypad: no heist buttons over the pad", tc._buttons().is_empty())
	game.keypad_open = false


func _button_tests(tc: SpyControls) -> void:
	var use: Array = []
	for b in tc._buttons():
		if b[0] == "p1_use":
			use = b
	_ok("heist: a Use button is on screen", not use.is_empty())
	if use.is_empty():
		return
	tc.acts.clear()
	tc._down(0, use[1], true)
	tc._up(0, use[1])
	_ok("heist: tapping Use presses and releases p1_use", tc.acts == [["p1_use", true], ["p1_use", false]], str(tc.acts))
	tc.acts.clear()
	var done: Array = tc._buttons().filter(func(b): return b[0] == "p1_done")
	tc._down(0, done[0][1], true)
	tc._up(0, done[0][1])
	_ok("heist: Done is one-shot on the press", tc.acts == [["p1_done", true], ["p1_done", false]], str(tc.acts))
	# the left of the screen is the move stick: a drag right moves right, lifting stops
	var p := Vector2(Hud.W * 0.2, Hud.H * 0.6)
	tc._down(2, p, true)
	tc._drag(2, p + Vector2(60, 0), Vector2(60, 0))
	var moved: Vector2 = game.touch_move
	tc._up(2, p + Vector2(60, 0))
	_ok("heist: the move stick steers and lets go", moved.x > 0.5 and absf(moved.y) < 0.1 and game.touch_move == Vector2.ZERO, str(moved))
