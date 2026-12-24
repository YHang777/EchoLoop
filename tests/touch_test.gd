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
	tc.queue_free()
	Touch.on = was_on
	print("ALL TESTS PASSED" if failures == 0 else "%d TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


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
