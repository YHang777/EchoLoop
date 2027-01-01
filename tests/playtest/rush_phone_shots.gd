extends "res://tests/playtest/rush_shots.gd"
## The Rush on a phone: real touches choose the card. GPU, --resolution 1688x780.
## Writes shots/rush_phone_<name>.png.


func _tap(at: Vector2) -> void:
	var p: Vector2 = game.hud.get_global_transform_with_canvas() * at
	for down in [true, false]:
		var e := InputEventScreenTouch.new()
		e.position = root.get_screen_transform() * p
		e.pressed = down
		Input.parse_input_event(e)
		await _wait(3)


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	Touch.on = true
	Touch.last = true
	Ui.compact = true
	game.test_mode = false
	await _wait(40)
	await _snap("phone_title")
	game.set_players(1)
	game.run_cmd("level", Rush.JOB | (1 << 8))
	await _wait(70)
	await _snap("phone_draft")
	var r: Rect2 = game.rush_ui._cards[1][1]
	await _tap(r.get_center())
	await _wait(10)
	print("PHONE pick by touch: %s, state %s" % [game.rush_picks, game.state_name()])
	game.bot_driven = false
	game.focused = true
	game.pause_open = false
	game.input_override = func(v): return Bot.bot(game, game.level, v.actor) if v.actor != null else Actor.NEUTRAL
	for i in 420:
		await process_frame
		var yv = game.local_view()
		if yv.actor != null:
			yv.yaw = lerp_angle(yv.yaw, yv.actor.facing.angle(), 0.1)
	await _snap("phone_live")
	# stand in front of a guard: the shove hint
	var g: Dictionary = game.level.guards[1]
	g["pos"] = game.lives[0].position + Vector2(40, 0)
	await _wait(4)
	await _snap("phone_shove")
	game.bot_driven = true
	game.test_mode = true
	while game.state_name() == "PLAYING":
		if game.level.tick in [300, 1000]:
			await _wait(4)
			await _snap("phone_play%d" % game.level.tick)
		game.sim_tick([Bot.bot(game, game.level, game.lives[0])])
	game._show_briefing()
	game.test_mode = false
	await _wait(60)
	await _snap("phone_draft2")
	await _tap(game.rush_ui._redo.get_center())
	print("PHONE redo by touch: loop %d, redo left %d" % [game.loop_no, game.rush_ui.redo_left])
	game.state = game.State.OUT_OF_TURNS
	await _wait(60)
	await _snap("phone_end")
	await _tap(game.rush_ui._again.get_center())
	await _wait(20)
	print("PHONE again by touch: %s loop %d" % [game.state_name(), game.loop_no])
	quit()
