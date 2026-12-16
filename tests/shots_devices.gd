extends "res://tests/shots.gd"
## Screens of the unlock devices (docs/DEVICES.md) in action -> shots/dev_*.png
## Run (needs a GPU, not headless):  godot --path . --script res://tests/shots_devices.gd -- --no-save

const N := Actor.NEUTRAL
const HOLD := Actor.NEUTRAL | Actor.USE_HELD


func _fresh(n_players: int, idx := H4) -> void:
	super(n_players, idx)
	game.freeze_ticks = 0


func _ticks2(n: int, f: Callable) -> void:
	for i in n:
		game.sim_tick(f.call(i))


func _stand(a: Actor, cell: Vector2i, face_dir: Vector2) -> void:
	_place(a, Level.center(cell))
	a.facing = face_dir.normalized()
	_look(face_dir.angle(), -0.08)


func _shots() -> void:
	await _wait(5)
	game.show_paths = false
	var lv: Level
	var A: Actor
	var B: Actor
	var only: String = ""
	for x in OS.get_cmdline_user_args():
		if not String(x).begins_with("--"):
			only = String(x)

	# ---- 1. mirror relay (H1): A holds the spring mirror, the beam bends to the airlock receiver
	if only == "" or "mirror" in only.split(","):
		_fresh(2, 0)
		lv = game.level
		A = game.lives[0]
		B = game.lives[1]
		_put(A, Vector2i(3, 9))
		_put(B, Vector2i(10, 8))
		_ticks2(12, func(_i): return [HOLD | Actor.yaw_to_q(PI * 0.75), N])
		game.third_person = true
		_look(PI / 2 - 0.35, -0.5)
		await _snap("dev_1_mirror")
		# B takes over the mirror, A walks down the hall to the airlock receiver
		_put(B, Vector2i(3, 9))
		_put(A, Vector2i(12, 9))
		_ticks2(3, func(_i): return [N, HOLD])
		game.third_person = false
		_stand(A, Vector2i(12, 9), Vector2(1, 0.25))
		await _snap("dev_1b_mirror_receiver")

	# ---- 2. twin palm scanner (H1): A palms the left pad; it glows in A's colour, waiting for A's echo
	if only == "" or "twin" in only.split(","):
		_fresh(2, 0)
		lv = game.level
		A = game.lives[0]
		_put(A, Vector2i(3, 1))
		_ticks2(1, func(_i): return [N | Actor.INTERACT | Actor.yaw_to_q(-PI / 2), N])
		_stand(A, Vector2i(4, 2), Vector2(0, -1))
		_ticks2(2, func(_i): return [N, N])
		await _snap("dev_2_twin")

	# ---- 3. keycard pickpocket (H2): sneak up behind the dock guard and hold E
	if only == "" or "card" in only.split(","):
		_fresh(2, 1)
		lv = game.level
		A = game.lives[0]
		B = game.lives[1]
		_ticks2(200, func(_i): return [N, N])
		var g: Dictionary = lv.guards[0]
		_place(A, g["pos"] - (g["dir"] as Vector2) * 26.0)
		_place(B, Level.center(Vector2i(10, 13)))
		_ticks2(20, func(_i): return [HOLD | Actor.yaw_to_q((lv.guards[0]["pos"] - A.position).angle()), N])
		game.third_person = true
		_look((g["dir"] as Vector2).angle() + 1.25, -0.3)
		await _snap("dev_3_card_lift")
		game.third_person = false
		var card: Dictionary = lv.dev.cards[0]      # (the lift itself is proven in the tests)
		card["guard"] = -1
		card["carrier"] = A
		card["dead_at"] = lv.tick + int(card["valid"])
		A.held = card
		# ---- 4. hold the card to the strongroom reader: the laser drops
		_stand(A, Vector2i(10, 15), Vector2(0, 1))
		_ticks2(10, func(_i): return [HOLD | Actor.yaw_to_q(PI / 2), N])
		_place(A, Level.center(Vector2i(10, 15)) + Vector2(-14, -18))
		_look(PI / 2 - 0.35, -0.12)
		await _snap("dev_4_reader")

	# ---- 5. relay chain (H2): switch 1 pressed, the chain is armed for switch 2
	if only == "" or "relay" in only.split(","):
		_fresh(2, 1)
		lv = game.level
		A = game.lives[0]
		_put(A, Vector2i(1, 5))
		_ticks2(1, func(_i): return [N | Actor.INTERACT | Actor.yaw_to_q(PI), N])
		_stand(A, Vector2i(2, 5), Vector2(-1, 0.1))
		await _snap("dev_5_relay")

	# ---- 6. tape loop terminal (H3): hacking, then looping
	if only == "" or "tape" in only.split(","):
		_fresh(2, 2)
		lv = game.level
		A = game.lives[0]
		_put(A, Vector2i(11, 1))
		_ticks2(70, func(_i): return [HOLD | Actor.yaw_to_q(-PI / 2), N])
		_stand(A, Vector2i(11, 2), Vector2(0.15, -1))
		await _snap("dev_6_tape_hack")
		_put(A, Vector2i(11, 1))
		_ticks2(60, func(_i): return [HOLD | Actor.yaw_to_q(-PI / 2), N])
		_stand(A, Vector2i(11, 2), Vector2(0.15, -1))
		_ticks2(5, func(_i): return [N, N])
		await _snap("dev_6b_tape_loop")

	# ---- 7. breaker (H3): the fuse map up close, then the fuse box with one fuse up
	if only == "" or "fuse" in only.split(","):
		_fresh(2, 2)
		lv = game.level
		A = game.lives[0]
		_stand(A, Vector2i(15, 10), Vector2(0, 1))
		_ticks2(2, func(_i): return [N, N])
		_place(A, Level.center(Vector2i(15, 10)) + Vector2(0, -14))
		A.facing = Vector2(0, 1)
		print("fuse want: ", lv.dev.fuses.map(func(f): return f["want"]))
		await _snap("dev_7_fusemap")
		var want: Array = lv.dev.fuses.filter(func(f): return f["want"])
		want[0]["up"] = true
		_stand(A, Vector2i(14, 14), Vector2(0, 1))
		_look(PI / 2, -0.25)
		await _snap("dev_7b_fusebox")

	# ---- 8. radio lure (test room): the radio plays, the posted guard walks over to it
	if only == "" or "radio" in only.split(","):
		var dt = load("res://tests/devices_tests.gd").new()
		_room(dt.radio_room(), 1)
		game.freeze_ticks = 0
		lv = game.level
		A = game.lives[0]
		var ro: Dictionary = lv.dev.radios[0]
		_place(A, Level.center(ro["front"]))
		_ticks2(1, func(_i): return [N | Actor.INTERACT])
		_ticks2(150, func(_i): return [N])
		_stand(A, Vector2i(8, 5), Vector2(0.5, 1))
		_look(Vector2(0.5, 1).angle(), -0.25)
		await _snap("dev_8_radio")
		var rn = game.heist.get_node_or_null("radio_10_8")
		print("radio node: ", rn.global_position if rn else "none", " A at ", A.position, " cam ", game.local_view().cam.global_position)

	# ---- 10. mail belt (test room): the key rides toward the wall slot; then out by the tray
	if only == "" or "belt" in only.split(","):
		var dt = load("res://tests/devices_tests.gd").new()
		_room(dt.belt_room(), 2)
		game.freeze_ticks = 0
		lv = game.level
		A = game.lives[0]
		B = game.lives[1]
		_place(A, Level.center(Vector2i(3, 5)))
		_place(B, Level.center(Vector2i(12, 5)))
		_ticks2(1, func(_i): return [N | Actor.INTERACT, N])
		_place(A, Level.center(Vector2i(2, 3)))
		_ticks2(1, func(_i): return [N | Actor.INTERACT, N])
		_ticks2(40, func(_i): return [N, N])
		_place(A, Level.center(Vector2i(2, 5)))
		game.third_person = true
		_stand(A, Vector2i(2, 5), Vector2(1, -0.35))
		_look(-0.35, -0.35)
		await _snap("dev_10_belt")
		game.third_person = false
		_ticks2(150, func(_i): return [N, N])
		_place(B, Level.center(Vector2i(13, 4)))
		game.third_person = true
		_stand(A, Vector2i(9, 5), Vector2(1, -0.8))
		_look(-0.55, -0.4)
		await _snap("dev_10b_belt_tray")
		game.third_person = false

	# ---- 11. cryptex rings (test room): one ring turned, then the sight glass up close
	if only == "" or "cryptex" in only.split(","):
		var dt = load("res://tests/devices_tests.gd").new()
		_room(dt.cryptex_room(), 1)
		game.freeze_ticks = 0
		lv = game.level
		A = game.lives[0]
		_place(A, Level.center(Vector2i(5, 1)))
		for k in 2:
			_ticks2(1, func(_i): return [N | Actor.INTERACT])
			_ticks2(1, func(_i): return [N])
		_ticks2(20, func(_i): return [N])
		_stand(A, Vector2i(5, 2), Vector2(0.1, -1))
		await _snap("dev_11_ring")
		print("rings want: ", lv.dev.rings.map(func(r): return r["want"]))
		_stand(A, Vector2i(16, 3), Vector2(1, 0))
		_place(A, Level.center(Vector2i(16, 3)) + Vector2(-8, 0))
		_look(0.0, 0.02)
		_ticks2(3, func(_i): return [N])
		await _snap("dev_11b_sight")

	# ---- 12. floor scale (test room): one body is fine; then with the gold bar it tips
	if only == "" or "scale" in only.split(","):
		var dt = load("res://tests/devices_tests.gd").new()
		_room(dt.scale_room(), 2)
		game.freeze_ticks = 0
		lv = game.level
		A = game.lives[0]
		B = game.lives[1]
		_place(B, Level.center(Vector2i(7, 2)))
		_ticks2(20, func(_i): return [N, N])
		_stand(A, Vector2i(2, 3), Vector2(1, -0.6))
		_look(-0.45, -0.12)
		await _snap("dev_12_scale")
		_place(A, Level.center(Vector2i(5, 3)))
		_ticks2(40, func(_i): return [N, N])
		_look(-0.9, -0.02)
		await _snap("dev_12b_scale_tipped")
		game.third_person = false

	# ---- 9. the tablet after a scouting loop in H3: devices and their links
	if only == "" or "tablet" in only.split(","):
		game.set_players(2)
		game.load_level(2)
		var R: Dictionary = ref_plans(2, 2)
		_loop(R["loops"][0], 60 * 20)
		game.tablet_up = true
		await _snap("dev_9_tablet")
		game.tablet_up = false
	quit()
