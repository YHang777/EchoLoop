extends "res://tests/shots.gd"
## Screens of the co-op interactions, tells, fog and the planning tablet -> shots/coop_*.png
## Run (needs a GPU, not headless):  godot --path . --script res://tests/shots_coop.gd -- --no-save


func _fresh(n_players: int, idx := H4) -> void:
	super(n_players, idx)
	game.freeze_ticks = 0


## Stand `back` tiles in front of a (wall-mounted) prop and look at it.
func _face(a: Actor, cell: Vector2i, back := 1.2, side := 0.0, pitch := -0.05) -> void:
	var lv: Level = game.level
	var d := Vector2i(0, 1)
	if lv.mounted.has(cell):
		d = lv.mounted[cell][0]
	var dir := Vector2(d)
	var p := Level.center(cell) + dir * Level.TILE * (0.5 + back) + dir.orthogonal() * side * Level.TILE
	_place(a, p)
	a.facing = -dir
	_look((-dir).angle(), pitch)


func _shots() -> void:
	await _wait(5)
	game.show_paths = false
	var lv: Level

	# ---- dual key console (first person, the console's door with its frame lamps behind)
	_fresh(2)
	lv = game.level
	var A: Actor = game.lives[0]
	var B: Actor = game.lives[1]
	_face(A, Vector2i(38, 17), 1.0, 0.6)
	_place(B, Level.center(Vector2i(46, 18)))
	await _snap("coop_1_dualkey")
	lv.dualkeys[0]["last"] = lv.tick
	lv.dualkeys[1]["last"] = lv.tick
	game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
	_face(A, Vector2i(43, 17), 2.2, 0.0)
	await _snap("coop_2_dualkey_door_open")

	# ---- keypad + its overlay
	_fresh(2)
	A = game.lives[0]
	_face(game.lives[0], Vector2i(35, 12), 0.9)
	await _snap("coop_3_keypad")
	game.keypad_open = true
	game.keypad_typed = "47"
	game.level.keypads[0]["entered"] = [4, 7]
	await _snap("coop_4_keypad_overlay")
	game.keypad_open = false

	# ---- monitor and sticky note, read up close (each shows only its half of the code)
	_fresh(2)
	_face(game.lives[0], Vector2i(17, 2), 0.35, 0.0, -0.25)
	await _snap("coop_5_monitor")
	_face(game.lives[0], Vector2i(31, 2), 0.35, 0.0, -0.25)
	await _snap("coop_6_note")
	_face(game.lives[0], Vector2i(31, 2), 3.0, 0.0, -0.15)
	await _snap("coop_6b_note_far")

	# ---- vault wheel: two crew on the handles (third person)
	_fresh(2)
	lv = game.level
	A = game.lives[0]
	B = game.lives[1]
	for ch in [1, 2, 4]:
		lv.latched[ch] = true
	game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
	_put(A, Vector2i(45, 23))
	_put(B, Vector2i(44, 24))
	var hold := Actor.NEUTRAL | Actor.USE_HELD
	for i in 140:
		game.sim_tick([hold | Actor.yaw_to_q(PI / 2), hold])
	game.third_person = true
	_look(PI / 2 + 0.5, -0.45)
	await _snap("coop_7_wheel")
	game.third_person = false

	# ---- leg-up vent: A braces, B is hauled up into the duct
	_fresh(2)
	lv = game.level
	A = game.lives[0]
	B = game.lives[1]
	var vent: Dictionary = lv.vents[0]
	var front: Vector2i = vent["front"]
	_put(A, front)
	_put(B, front + Vector2i(0, 1))
	var yaw_q := Actor.yaw_to_q(Vector2(vent["cell"] - front).angle())
	game.sim_tick([hold | yaw_q, Actor.NEUTRAL | yaw_q])
	game.sim_tick([hold | yaw_q, Actor.NEUTRAL | yaw_q | Actor.INTERACT])
	for i in 14:
		game.sim_tick([hold | yaw_q, Actor.NEUTRAL | yaw_q])
	game.third_person = true
	_look(Vector2(vent["cell"] - front).angle() + 0.6, -0.3)
	await _snap("coop_8_vent_legup")
	game.third_person = false
	_face(A, vent["cell"], 1.6, -0.5, 0.15)
	await _snap("coop_8b_vent_grille")

	# ---- dead-man's plate (armed) and the gold-room door
	_fresh(2)
	lv = game.level
	A = game.lives[0]
	_put(A, Vector2i(40, 28))
	game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
	_put(A, Vector2i(38, 27))
	_look(0.0, -0.3)
	await _snap("coop_9_deadman")

	# ---- the secret loading-bay door and its hidden latch, from inside the vault
	_fresh(2)
	_face(game.lives[0], Vector2i(35, 26), 2.0, 0.6)
	await _snap("coop_10_secret_door")
	var hb: Dictionary = game.level.buttons.filter(func(b): return game.level.secrets.has(b["cell"]))[0]
	_face(game.lives[0], hb["cell"], 0.6, 0.0, -0.2)
	await _snap("coop_11_hidden_latch")

	# ---- spring lever + conduit to the wheel-room door (held, pulsing)
	_fresh(2)
	lv = game.level
	A = game.lives[0]
	var springs: Array = lv.levers.filter(func(l): return l["spring"])
	if springs.is_empty():
		print("shots_coop: no spring lever in Heist 4 any more (the Small Talk hatch replaced it); skipped")
	else:
		var lev: Dictionary = springs[0]
		_put(A, lev["cell"] + Vector2i(0, 1))
		game.sim_tick([hold | Actor.yaw_to_q(-PI / 2), Actor.NEUTRAL])
		game.sim_tick([hold | Actor.yaw_to_q(-PI / 2), Actor.NEUTRAL])
		_place(A, Level.center(lev["cell"]) + Vector2(-1.4, 1.6) * Level.TILE)
		_look(Vector2(1.4, -1.6).angle(), -0.3)
		await _snap("coop_12_spring_lever")

	# ---- conduits on L1: plate pressed, pulse running to its door; with Guided labels on/off
	game.set_players(2)
	game.load_level(0)
	game.start_turn()
	game.freeze_ticks = 0
	lv = game.level
	A = game.lives[0]
	var plate: Dictionary = lv.plates[0]
	_put(A, plate["cell"])
	game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
	_put(A, plate["cell"])
	A.prev_position = A.position
	game.third_person = true
	_look(-PI / 2 + 0.3, -0.5)
	await _snap("coop_13_conduit_plate")
	game.guided_labels = true
	await _snap("coop_13b_guided_labels")
	game.guided_labels = false
	game.third_person = false

	# ---- planning tablet after a scouting loop (fog of war), and the compass + objective
	game.set_players(2)
	game.load_level(H4)
	var plans: Dictionary = h4_plans()
	_loop([plans["a1"], plans["b1"]], 60 * 20)
	game.tablet_up = true
	await _snap("coop_14_tablet")
	game.tablet_up = false
	await _snap("coop_15_compass_hud")
	quit()
