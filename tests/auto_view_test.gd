extends "res://tests/run_tests.gd"
## First person's automatic third-person view (game._auto_tp): holding E at something, or an
## emote, blends the camera out to third person and back once it ends; a tap never moves it; a
## third-person player is left alone; a V press mid-action wins until the action ends; the View
## setting and the sim never change. Presentation only.
## Run:  godot --headless --path . --script res://tests/auto_view_test.gd -- --no-save

const DT := 1.0 / 60.0


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	game.variant_override = BASE_LAYOUT.duplicate()
	root.add_child(game)
	_run.call_deferred()


## `n` sim ticks with the input `f`, the camera blend stepped a 60th of a second each.
func _step(n: int, f := Actor.NEUTRAL) -> float:
	var v: PlayerView = game.local_view()
	for i in n:
		game.sim_tick([f])
		game._auto_tp(v, DT)
	return v.auto_k


func _press_view() -> void:
	var ev := InputEventAction.new()
	ev.action = "p1_camera"
	ev.pressed = true
	game._unhandled_input(ev)


func _run() -> void:
	for i in 3:
		await process_frame
	game.set_players(1)
	game.load_level(0)
	for i in 3:
		await process_frame
	game.start_turn()
	game.state = game.State.PLAYING
	game.freeze_ticks = 0
	game.third_person = false
	var saved := GameSettings.inst().get_b("third_person")
	var v: PlayerView = game.local_view()
	var hold := Actor.NEUTRAL | Actor.USE_HELD

	_ok("auto view: first person rests in first person", _step(30) == 0.0)
	_ok("auto view: a tap of E never moves the camera", _step(6, hold) == 0.0 and _step(60) == 0.0)
	var mid := _step(12, hold)
	_ok("auto view: no move in the first moments of a hold (%.2f)" % mid, mid == 0.0)
	_ok("auto view: E held a moment: out to third person (%.2f)" % _step(60, hold), v.auto_k >= 0.99)
	_ok("auto view: the View itself stays first person", not game.third_person)
	_ok("auto view: still third person a beat after letting go", _step(6) > 0.9)
	_ok("auto view: back in first person after the action (%.2f)" % _step(60), v.auto_k == 0.0)

	# an emote: straight out (it is short), back after it ends
	game._on_emote(v.actor, 1)      # Twirl
	_ok("auto view: an emote blends out at once (%.2f)" % _step(20), v.auto_k > 0.5)
	_step(int(Cute.EMOTES["twirl"] * 60.0) + 60)
	_ok("auto view: back in first person after the emote (%.2f)" % v.auto_k, v.auto_k == 0.0)

	# V mid-action: back to first person and it stays there until the action ends
	_step(60, hold)
	_press_view()
	_ok("auto view: V mid-action does not flip the View", not game.third_person)
	_ok("auto view: V mid-action goes back to first person (%.2f)" % _step(40, hold), v.auto_k == 0.0)
	_step(60)
	_ok("auto view: the next action blends out again", _step(60, hold) >= 0.99)
	_step(60)

	# third person: never touched, and stays third person after an action
	game.third_person = true
	_ok("auto view: third person is left alone", _step(60, hold) == 0.0 and game.third_person)
	_step(60)
	_ok("auto view: third person stays after the action", game.third_person)
	# third person, V mid-action to first person: the action does not pull it back out
	_step(30, hold)
	_press_view()
	_ok("auto view: V mid-action (third person) gives first person", not game.third_person)
	_ok("auto view: ...and the action does not fight it", _step(60, hold) == 0.0)
	_step(60)
	_ok("auto view: the View setting is never written", GameSettings.inst().get_b("third_person") == saved)
	game.third_person = false
	print("ALL TESTS PASSED" if failures == 0 else "%d TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)
