extends "res://tests/shots.gd"
## Screens of the co-op interaction pass (boost ledge, rescue, throw arc, echo combo) ->
## shots/pass_*.png. Run (needs a GPU, not headless):
##   godot --path . --script res://tests/shots_coop_pass.gd -- --no-save

const CA := preload("res://tests/coop_actions_test.gd")
const GS := preload("res://tests/guard_smarts_test.gd")
const N := Actor.NEUTRAL


func _fresh(n_players: int, idx := H4) -> void:
	super(n_players, idx)
	game.freeze_ticks = 0


func _start() -> void:
	if game.state_name() != "PLAYING":
		game.start_turn()
	game.freeze_ticks = 0


func _shots() -> void:
	await _wait(5)
	game.show_paths = false
	# ---- the boost ledge: B crouched at it (braced), A in first person facing it
	_room(CA.LEDGE_ROOM, 2)
	_start()
	var A: Actor = game.lives[0]
	var B: Actor = game.lives[1]
	_put(B, V(5, 4))
	_put(A, V(8, 5))
	B.facing = Vector2.UP
	for i in 10:
		game.sim_tick([N, Actor.encode(0, 0, Actor.yaw_to_q(-PI / 2), false, false, false) | Actor.USE_HELD])
	A.facing = (Level.center(V(5, 3)) - A.position).normalized()
	_look(A.facing.angle(), -0.15)
	await _snap("pass_1_ledge_fp")
	game.third_person = true
	await _snap("pass_2_ledge_tp")
	game.third_person = false
	# ---- rescue: B held in cuffs, the (sharp) guard standing over them, A walking up
	# (marker, ring, the clock, his speech: none on top of another)
	var sharp_room: Dictionary = GUARD_ROOM.duplicate(true)
	sharp_room["sharp"] = true
	_room(sharp_room, 2)
	_start()
	A = game.lives[0]
	B = game.lives[1]
	_put(B, V(16, 2))
	for i in 90:
		game.sim_tick([N, N])
		if B.cuffed:
			break
	game.level.guards[0]["range"] = 0.0
	_put(A, V(12, 5))
	for i in 40:
		game.sim_tick([N, N])
	A.facing = (B.position - A.position).normalized()
	_look(A.facing.angle(), -0.12)
	await _snap("pass_3_rescue_marker")
	# ---- the throw arc: A carrying the key in a hall, B standing in its way to catch
	_room(CA.THROW_ROOM, 2)
	_start()
	A = game.lives[0]
	B = game.lives[1]
	var key: Dictionary = game.level.items.filter(func(it): return it["kind"] == "key")[0]
	_put(A, V(4, 3))
	key["carrier"] = A
	A.held = key
	_put(B, V(15, 5))
	for i in 3:
		game.sim_tick([N, N])
	_look(0.0, -0.1)
	await _wait(60)
	await _snap("pass_4_throw_arc")
	_put(B, V(8, 3))
	game.sim_tick([N, N])
	await _wait(10)
	await _snap("pass_5_throw_catch_hint")
	# ---- evidence: the guard found a key door left open ("?" mark, his line)
	_room(GS.EV_ROOM, 1)
	_start()
	A = game.lives[0]
	_put(A, V(15, 5))
	game.level.locks[0]["open"] = true
	game.level.locks[0]["used"] = true
	for i in 120:
		game.sim_tick([N])
		if int(game.level.guards[0]["state"]) == Level.G_SUSPICIOUS:
			break
	game.level.guards[0]["range"] = 0.0
	_put(A, V(1, 6))
	for i in 20:
		game.sim_tick([N])
	A.facing = (Level.center(V(9, 2)) - A.position).normalized()
	_look(A.facing.angle(), -0.08)
	await _snap("pass_7_evidence")
	# ---- an echo combo: the toast and the 3D burst, a moment after
	_room(CA.THROW_ROOM, 2)
	_start()
	A = game.lives[0]
	B = game.lives[1]
	key = game.level.items.filter(func(it): return it["kind"] == "key")[0]
	_put(A, V(4, 3))
	key["carrier"] = A
	A.held = key
	_put(B, V(8, 3))
	game.sim_tick([N, N])
	_look(0.0, -0.1)
	game.third_person = true
	var g := Actor.new()
	g.is_ghost = true
	g.tag = "A'"
	EchoCombos.add(game.level, "boost", A, g, A.position + Vector2(40, 0), "boost")
	g.free()
	game.hud.fx.fire("combo", "Echo boost: %s" % EchoCombos.line_of(game.level.combos[0]))
	game.fx_turn_start = -10.0
	await _wait(14)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/pass_6_combo.png")
	print("shot pass_6_combo")
	game.third_person = false
	quit(0)
