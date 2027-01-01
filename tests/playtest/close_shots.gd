extends "res://tests/playtest/guard_view_shots.gd"
## Things right at the camera in the Rush: carrying gold (the throw dots), a money bag at your
## feet, a robot guard walking through you; and G hammered with real key presses. GPU.


func _key(down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_G
	e.physical_keycode = KEY_G
	e.pressed = down
	Input.parse_input_event(e)


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	game.set_players(2)
	game.run_cmd("level", Rush.JOB | (Rush.seed_for(0) << 8))
	game.rush_pick = "sprinter"
	await _wait(20)
	game.start_turn()
	game.freeze_ticks = 0
	await _sim(60)
	await _wait(90)
	var lv: Level = game.level
	var me: Actor = game.local_view().actor
	var gold: Dictionary = lv.items.filter(func(it): return it["kind"] == "gold")[0]
	var bag: Dictionary = lv.items.filter(func(it): return it["kind"] == "loot")[0]
	_stand(me, Rush.cell_at(lv) + Vector2(-200, 120), 0.0)
	game.local_view().yaw = 0.0
	bag["locked"] = false
	bag["safe"] = false
	bag["pos"] = me.position + Vector2(16, 3)
	await _sim(4)
	await _snap("c_bag")
	bag["pos"] = me.position + Vector2(900, 3)
	gold["locked"] = false
	gold["pos"] = me.position + Vector2(6, 0)
	await _sim(3, {me: Actor.NEUTRAL | Actor.INTERACT | Actor.USE_HELD})
	print("held ", me.held != null)
	await _sim(40)
	await _wait(50)
	await _snap("c_arc")
	lv.guards[0]["pos"] = me.position + Vector2(5, 0)
	lv.guards[0]["sleep_t"] = 600
	await _sim(2)
	await _snap("c_robot")
	for gap in [3, 9, 20]:
		game._pending_bits = 0
		game.rush_ui.give_at = -10.0
		game.rush_ui.voted_at = -10.0
		for i in 3:
			_key(true)
			await _wait(gap)
			_key(false)
			await _wait(gap)
		print("G three times, %d frames apart: voted %s" % [gap, game._pending_bits & Actor.END != 0])
	quit()
