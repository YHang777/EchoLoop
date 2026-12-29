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
	game.pause_open = true
	_ok("touch: a menu over the heist leaves the corner to TouchBack (no chip of its own)", tc._buttons().is_empty())
	game.pause_open = false
	_lockpick_tests(tc)
	_keypad_tap_tests(tc)
	_button_tests(tc)
	_look_tests(tc)
	_edit_tests(tc)
	tc.queue_free()
	await _back_tests()
	_guide_swallow_tests()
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
				# the guide's Skip the guide pill and step dots (tutorial.gd): off the stick's ring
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
	# short phones in landscape (Android Chrome with its bars, an SE-sized phone): every button a
	# fingertip wide with its label inside, never on another (Ping / Tablet spilled, View / Emote /
	# Done touched at 944 x 340 when the whole set shrank to fit)
	var short_ok := true
	var short_info := ""
	for ssz in [Vector2(944, 340), Vector2(844, 390), Vector2(568, 320)]:
		for p in TouchLayout.PRESETS.size():
			var so := {"preset": p, "size": 100.0, "custom": {}}
			var sl := TouchLayout.resolve(ssz, so, [], TouchLayout.BUTTONS.keys())
			for id in sl:
				if sl[id]["r"] < TouchLayout.MIN_R - 0.01 or sl[id]["r"] < TouchLayout.min_r(id) - 0.01:
					short_ok = false
					short_info += " %s %s %s r %.1f" % [ssz, TouchLayout.PRESETS[p], id, sl[id]["r"]]
			for bp in TouchLayout.problems(sl, ssz, so):
				if not " on the HUD " in String(bp):
					short_ok = false
					short_info += " %s %s: %s" % [ssz, TouchLayout.PRESETS[p], bp]
	_ok("touch layout: short phones (944 x 340, 844 x 390, 568 x 320): buttons at least 44 px, labels inside, none on another", short_ok, short_info)
	_ok("touch layout: 944 x 340 has room for all of it (nothing on the HUD's text either)",
		TouchLayout.problems(TouchLayout.resolve(Vector2(944, 340), {"preset": 0, "custom": {}}), Vector2(944, 340), {"preset": 0}).is_empty())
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


## A drag event as a browser sends it: `rel` is what the engine's web layer reports, which
## with two fingers down can be the other finger's motion (tc must use each finger's own step).
func _drag_ev(tc: TouchControls, i: int, p: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = p
	e.relative = rel
	tc._input(e)


func _touch_ev(tc: TouchControls, i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = down
	tc._input(e)


## The look drag: the same turn per pixel of the look finger whether the stick is idle, moving,
## lifted mid-drag, or the look finger came first; the stick finger never turns the view.
func _look_tests(tc: TouchControls) -> void:
	var v = game.local_view()
	var gs := GameSettings.inst()
	var sens0 := gs.get_f("touch_sens")
	gs.set_value("touch_sens", 1.0, false)
	var stick := Vector2(Hud.W * 0.2, Hud.H * 0.6)
	var look0 := Vector2(Hud.W * 0.62, Hud.H * 0.45)
	var rates := {}
	for case_name in ["alone", "stick idle", "stick moving", "stick lifted", "look first"]:
		tc._release_all()
		v.yaw = 0.0
		v.pitch = 0.0
		var look_i := 1
		var stick_i := 0
		if case_name == "look first":
			look_i = 0
			stick_i = 1
		if case_name == "look first":
			_touch_ev(tc, look_i, look0, true)
		if case_name != "alone":
			_touch_ev(tc, stick_i, stick, true)
		if case_name != "look first":
			_touch_ev(tc, look_i, look0, true)
		var lp := look0
		var sp := stick
		for k in 10:
			lp += Vector2(12, 0)
			if case_name in ["stick moving", "look first"]:
				sp += Vector2(0, -7)
				# the browser's relative for the stick finger carries the look finger's step and back
				_drag_ev(tc, stick_i, sp, Vector2(12, -7))
			if case_name == "stick lifted" and k == 4:
				_touch_ev(tc, stick_i, sp, false)
			_drag_ev(tc, look_i, lp, Vector2(-30, 9) if case_name != "alone" else Vector2(12, 0))
		rates[case_name] = v.yaw / (lp.x - look0.x)
		tc._release_all()
	var same := true
	for c in rates:
		same = same and absf(rates[c] - TouchControls.LOOK_K) < 1e-6
	_ok("touch look: the same turn per pixel in every case (stick idle / moving / lifted, look finger first)", same, str(rates))
	# the stick finger alone never turns the view
	v.yaw = 0.3
	_touch_ev(tc, 0, stick, true)
	for k in 8:
		_drag_ev(tc, 0, stick + Vector2(5 * k, -6 * k), Vector2(40, 0))
	_touch_ev(tc, 0, stick + Vector2(40, -48), false)
	_ok("touch look: the move stick never turns the view", absf(v.yaw - 0.3) < 1e-6, str(v.yaw))
	# a long step (the browser skipped frames) counts in full, up to the guard
	v.yaw = 0.0
	_touch_ev(tc, 1, look0, true)
	_drag_ev(tc, 1, look0 + Vector2(200, 0), Vector2.ZERO)
	_touch_ev(tc, 1, look0 + Vector2(200, 0), false)
	_ok("touch look: a long step through a hitch turns in full", absf(v.yaw - 200.0 * TouchControls.LOOK_K) < 1e-6, str(v.yaw))
	# the default: a swipe across the right half of a phone (844 x 390 CSS px) turns 90-120 degrees
	var deg := rad_to_deg(422.0 * TouchControls.LOOK_K)
	_ok("touch look: the default turns %.0f degrees for a swipe across the right half of a phone" % deg, deg >= 90.0 and deg <= 120.0)
	gs.set_value("touch_sens", sens0, false)
	v.yaw = 0.0
	v.pitch = 0.0


## The first-launch question's answering finger (scripts/tutorial.gd): its own release and the
## mouse copy of it stay with the question (else they land on the job card under Skip), and the
## very next tap is the player's, however soon (a time window used to eat a quick Solo tap, and
## missed a release that came after a long frame).
func _guide_swallow_tests() -> void:
	var gd = game.guide
	if gd == null:
		_ok("guide: the tutorial node exists", false)
		return
	var keep: int = game.prog.guide_state
	var tap := InputEventScreenTouch.new()
	tap.index = 0
	tap.pressed = true
	gd.asking = true
	gd._answer(false, tap)
	var mouse := func(down: bool, emu := true) -> InputEventMouseButton:
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_BUTTON_LEFT
		m.pressed = down
		m.device = InputEvent.DEVICE_ID_EMULATION if emu else 0
		return m
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	_ok("guide: the answering tap's mouse copy stays with the question", gd._swallow(mouse.call(true)))
	_ok("guide: ...and its release", gd._swallow(mouse.call(false)) and gd._swallow(up))
	var next := InputEventScreenTouch.new()
	next.index = 0
	next.pressed = true
	_ok("guide: the next tap goes through at once (Solo right after Skip)", not gd._swallow(next) and not gd._swallow(mouse.call(true)))
	# a second finger while the first is still down is never eaten
	gd._answer(false, tap)
	var other := InputEventScreenTouch.new()
	other.index = 1
	other.pressed = true
	_ok("guide: another finger is never swallowed", not gd._swallow(other))
	gd._swallow(mouse.call(false))
	gd._swallow(up)
	# a key answer swallows nothing
	gd._answer(false, null)
	_ok("guide: a key answer swallows no tap", not gd._swallow(next) and not gd._swallow(mouse.call(true)))
	game.prog.guide_state = keep


## The corner Back button (scripts/touch_back.gd): up over every screen Esc closes, never on the
## bare title or in play; a tap is the screen's own Esc (from the title as from a heist); the
## footers' "Back" hint taps / clicks do the same.
func _back_tests() -> void:
	var tb := TouchBack.new()
	tb.game = game
	root.add_child(tb)
	game.touch_back = tb
	game.state = game.State.TITLE
	game.pause_open = false
	game.lockpick = null
	await _frames(2)
	_ok("back: none on the bare title", TouchBack.target(game) == "" and not TouchBack.showing)
	# Settings from the title: the corner button closes it, back on the title
	game._open_settings()
	await _frames(2)
	_ok("back: up over Settings opened from the title", TouchBack.target(game) == "Back" and TouchBack.showing)
	tb.press()
	await _frames(2)
	_ok("back: closes Settings opened from the title", not game.settings_open and not GameSettings.inst().menu_open() and game.state == game.State.TITLE)
	# the Settings footer's Back (a PC's ESC keycap / a phone's pill): the same close, from the title
	Touch.on = false
	game._open_settings()
	await _frames(2)
	var ui = GameSettings.inst().ui
	ui.queue_redraw()
	await _frames(2)
	var esc_r := Rect2()
	for h in ui._foot:
		if h[1] == "ESC":
			esc_r = h[0]
	_ok("back: the Settings footer has a Back hint (PC)", esc_r.size != Vector2.ZERO, str(ui._foot))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = ui.get_global_transform_with_canvas() * esc_r.get_center()
	ui._input(click)
	await _frames(2)
	_ok("back: clicking the Settings footer's Back closes it from the title", not game.settings_open and not ui.visible and game.state == game.State.TITLE)
	Touch.on = true
	# Play online from the title
	game._open_online()
	await _frames(2)
	_ok("back: up over Play online", TouchBack.target(game) == "Back")
	tb.press()
	await _frames(2)
	_ok("back: closes Play online from the title", not game.settings_open and not game.online_ui.visible and game.state == game.State.TITLE)
	# the hideout menu from the title
	game.prog.open_hideout(game.prog.hideout.T_JOBS)
	await _frames(2)
	var hid: bool = game.prog.hideout.visible
	_ok("back: the hideout's top layer says Menu", hid and TouchBack.target(game) == "Menu", TouchBack.target(game))
	tb.press()
	await _frames(2)
	_ok("back: Menu opens the Esc menu over the hideout", game.esc_menu_open() and game.prog.hideout.visible
		and TouchBack.target(game) == "Back")
	tb.press()
	await _frames(2)
	_ok("back: Back closes the Esc menu, the hideout stays", not game.esc_menu_open() and game.prog.hideout.visible)
	tb.press()
	await _frames(2)
	game.esc_menu.pick("leave")
	await _frames(1)
	_ok("back: the menu's Back to title closes the hideout from the title", not game.prog.hideout.visible
		and not game.esc_menu_open() and game.state == game.State.TITLE)
	# a confirm (title: Quit?)
	game._ask_quit()
	_ok("back: up over a confirm", TouchBack.target(game) == "Back")
	tb.press()
	await _frames(2)
	_ok("back: cancels the confirm", game.confirm.is_empty() and game.state == game.State.TITLE)
	# a heist: none in play, the pause menu closes, Settings from the pause menu goes back to it
	game.state = game.State.PLAYING
	await _frames(1)
	_ok("back: none in play (the heist's own Menu button)", TouchBack.target(game) == "")
	game.open_pause()
	_ok("back: up over the pause menu", TouchBack.target(game) == "Back")
	game._open_settings()
	await _frames(1)
	tb.press()
	await _frames(2)
	_ok("back: Settings from the pause menu goes back to the pause menu", not game.settings_open and game.pause_open)
	tb.press()
	await _frames(2)
	_ok("back: then the pause menu closes (play goes on)", not game.pause_open and game.state == game.State.PLAYING)
	# kit editor (Echo Trim) in a heist
	game.prog.gear_hud.editing = true
	_ok("back: up over the kit editor", TouchBack.target(game) == "Back")
	game.prog.gear_hud.editing = false
	# a result card: Menu
	game.state = game.State.FAILED
	_ok("back: a result card says Menu", TouchBack.target(game) == "Menu")
	# on screen, in the safe area, 44 px tall, on every phone size, clear of the heist buttons
	var fit := true
	var info := ""
	for px in SIZES + [Vector2i(1792, 828), Vector2i(2532, 1170), Vector2i(1600, 720), Vector2i(2340, 1080)]:
		var sz := Vector2(px) / 2.0
		var r: Rect2 = TouchLayout.safe_rect(sz, [47.0, 0.0, 47.0, 21.0])
		var w := maxf(Gfx.text_w(Gfx.bold(), "Back", 15) + 44.0, 88.0)
		var br := Rect2(r.position.x + 12.0, r.end.y - 8.0 - TouchBack.H_PX, w, TouchBack.H_PX)
		if not r.encloses(br) or br.size.y < 44.0:
			fit = false
			info += " %s %s" % [px, br]
	_ok("back: the button fits the safe area at 44 px on every phone size", fit, info)
	game.state = game.State.TITLE
	tb.queue_free()
	game.touch_back = null
	await _frames(1)
