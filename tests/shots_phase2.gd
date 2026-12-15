extends "res://tests/shots_coop.gd"
## Phase 2 screens: a smart guard investigating, Small Talk, the crate carry, ping kinds
## and the ping wheel -> shots/p2_*.png
## Run (needs a GPU, not headless):  godot --path . --script res://tests/shots_phase2.gd -- --no-save


func _until_state(g: Dictionary, st: int, cap: int, inputs: Array) -> void:
	for i in cap:
		if g["state"] == st:
			return
		game.sim_tick(inputs)


func _shots() -> void:
	await _wait(5)
	game.show_paths = false
	game.variant_override = BASE_LAYOUT.duplicate()
	var N := Actor.NEUTRAL
	var lv: Level

	# ---- Heist 3: a key clatters down; the smart night guard turns, walks over, looks round
	_fresh(2, 2)
	lv = game.level
	var A: Actor = game.lives[0]
	var B: Actor = game.lives[1]
	_put(B, Vector2i(2, 4))
	_put(A, Vector2i(12, 7))
	var g: Dictionary = lv.guards[0]
	lv.noises.append(Level.center(Vector2i(19, 7)))
	game.sim_tick([N, N])
	game.sim_tick([N, N])
	_look(0.0, -0.12)
	await _snap("p2_1_guard_suspicious")
	_until_state(g, Level.G_INVESTIGATE, 200, [N, N])
	for i in 50:
		game.sim_tick([N, N])
	await _snap("p2_2_guard_investigate")
	_until_state(g, Level.G_LOOK, 400, [N, N])
	for i in 30:
		game.sim_tick([N, N])
	game.third_person = true
	_look(0.0, -0.2)
	await _snap("p2_3_guard_look_around")
	game.third_person = false

	# ---- Heist 4: Small Talk through the info hatch (from the wheel room, then behind the talker)
	_fresh(2)
	lv = game.level
	A = game.lives[0]
	B = game.lives[1]
	_put(B, Vector2i(46, 16))
	_put(A, Vector2i(43, 20))
	var hold := N | Actor.USE_HELD | Actor.yaw_to_q(PI / 2)
	_until_state(lv.guards[1], Level.G_TALK, 120, [N, hold])
	for i in 60:
		game.sim_tick([N, hold])
	_look(atan2(-1.0, 3.0), -0.08)
	await _snap("p2_4_small_talk")
	_fresh(2)
	lv = game.level
	A = game.lives[0]
	B = game.lives[1]
	_put(A, Vector2i(46, 16))
	_put(B, Vector2i(30, 18))
	_until_state(lv.guards[1], Level.G_TALK, 120, [hold, N])
	for i in 40:
		game.sim_tick([hold, N])
	game.third_person = true
	_look(PI / 2 + 0.35, -0.3)
	await _snap("p2_5_small_talk_hatch")
	game.third_person = false

	# ---- Heist 4: the $800 crate (moved out into the atrium for the camera), B and C on
	# opposite sides carry it west; A watches
	_fresh(3)
	lv = game.level
	A = game.lives[0]
	B = game.lives[1]
	var C: Actor = game.lives[2]
	var cc := Vector2i(24, 18)
	lv.crates[0]["pos"] = Level.center(cc)
	_put(B, cc + Vector2i(0, -1))
	_put(C, cc + Vector2i(0, 1))
	_put(A, Vector2i(20, 20))
	var hb := N | Actor.USE_HELD | Actor.yaw_to_q(PI / 2)
	var hc := N | Actor.USE_HELD | Actor.yaw_to_q(-PI / 2)
	for i in 20:
		game.sim_tick([N, hb, hc])
	for i in 50:   # both side-step west, still holding
		game.sim_tick([N, Actor.encode(0, 1, Actor.yaw_to_q(PI / 2), false, false, false) | Actor.USE_HELD,
			Actor.encode(0, -1, Actor.yaw_to_q(-PI / 2), false, false, false) | Actor.USE_HELD])
	print("crate carried: ", lv.crates[0]["ca"] != null, " at ", Level.cell_of(lv.crates[0]["pos"]))
	_look((lv.crates[0]["pos"] - A.position).angle(), -0.2)
	await _snap("p2_6_crate_carry")

	# ---- ping kinds: go here / danger / wait, then the wheel
	_fresh(2)
	lv = game.level
	A = game.lives[0]
	B = game.lives[1]
	_put(B, Vector2i(24, 18))
	_put(A, Vector2i(18, 18))
	for k in [[Vector2i(25, 17), Actor.PING_GO], [Vector2i(26, 20), Actor.PING_DANGER], [Vector2i(23, 22), Actor.PING_WAIT]]:
		_put(B, k[0])
		game.sim_tick([N, N | Actor.ping_bits(k[1])])
		game.sim_tick([N, N])
	_put(B, Vector2i(24, 16))
	_put(A, Vector2i(18, 18))
	_look(0.25, -0.12)
	await _snap("p2_7_ping_kinds")
	game.ping_wheel = true
	game.ping_aim = Vector2(70, 25)
	await _snap("p2_8_ping_wheel")
	game.ping_wheel = false
	quit()
