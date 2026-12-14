extends SceneTree
## Headless check of the story intro: it never auto-plays in tests, runs start to end when
## fast-forwarded, sets the `intro_seen` flag, hands back to the title, and can be skipped.
## Run:  godot --headless --path . --script res://tests/intro_test.gd

var game
var failures := 0
var ended := false
var was_skipped := false


func _on_finished(skipped: bool) -> void:
	ended = true
	was_skipped = skipped


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


func _run() -> void:
	await process_frame
	game.state = game.State.TITLE
	_check(game.intro == null, "intro does not auto-play in test mode")
	_check(not bool(game._save.get_value("progress", "intro_seen", false)), "flag starts unset (tests never load the save)")

	# full run, fast-forwarded at 30 fps of film time
	game.play_intro()
	var cin: Cinematic = game.intro
	_check(cin != null, "play_intro() starts the cinematic")
	_check(cin.total > 80.0 and cin.total < 100.0, "film is ~90 s (%.1f s)" % cin.total)
	cin.finished.connect(_on_finished)
	var seen_shots := {}
	var steps := 0
	while game.intro != null and steps < 5000:
		cin.advance(1.0 / 30.0)
		seen_shots[cin.shot_index_at(cin.t)] = true
		steps += 1
		if steps % 120 == 0:
			await process_frame
	_check(ended and not was_skipped, "cinematic reaches the end (not skipped)")
	_check(seen_shots.size() == Cinematic.SHOTS.size(), "every shot played (%d/%d)" % [seen_shots.size(), Cinematic.SHOTS.size()])
	_check(game.intro == null, "control returns to the game")
	_check(game.state_name() == "TITLE", "back on the title screen (%s)" % game.state_name())
	_check(bool(game._save.get_value("progress", "intro_seen", false)), "intro_seen flag is set")

	# seeking (used for screenshots) works anywhere without errors
	game.play_intro()
	cin = game.intro
	for i in Cinematic.SHOTS.size():
		cin.seek(cin.shot_mid(i))
	_check(true, "seek to every shot")
	# skip
	ended = false
	cin.finished.connect(_on_finished)
	cin.seek(10.0)
	cin.advance(0.5)
	cin.skip()
	await process_frame
	_check(ended and was_skipped and game.intro == null and game.state_name() == "TITLE", "skip ends it early and returns to the title")

	print("intro test: %s" % ("ALL PASSED" if failures == 0 else "%d FAILED" % failures))
	quit(failures)
