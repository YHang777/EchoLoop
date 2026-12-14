extends "res://tests/run_tests.gd"
## Watchable demo: bots play two heists in real time (you see Player A's view).
## Run:  godot --path . --script res://tests/demo.gd -- --no-save
## Press V to switch first / third person while watching.

var _sts: Array = []


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_demo.call_deferred()


func _wait(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < sec * 1000.0:
		await process_frame


## Play one loop in real time (one sim tick per physics frame).
func _loop_live(plans: Array) -> void:
	game.start_turn()
	await _wait(1.2)
	game.freeze_ticks = 0
	_sts = []
	for i in game.lives.size():
		_sts.append({"step": 0})
	while game.is_playing():
		await physics_frame
		if not game.is_playing():
			break
		var inputs := []
		for i in game.lives.size():
			var plan: Array = plans[i] if i < plans.size() else []
			var st: Dictionary = _sts[i]
			var step = plan[st["step"]] if st["step"] < plan.size() else null
			if step is Dictionary and step.has("crack"):
				inputs.append(_crack_frame(i, st))
			else:
				inputs.append(bot_frame(plan, st, game.lives[i]))
		game.sim_tick(inputs)
		_aim_camera(delta_t())
	await _wait(0.3)


func delta_t() -> float:
	return 1.0 / 60.0


## The local player (A) plays the lock-picking puzzle for real on screen.
func _crack_frame(i: int, st: Dictionary) -> int:
	var yaw := Actor.yaw_to_q(game.lives[i].facing.angle())
	var still := Actor.encode(0, 0, yaw, false, false, false)
	if i != game.net.local_idx:
		st["step"] += 1
		return still | Actor.CRACK
	if game.lockpick == null and not st.get("cracking", false):
		game.lockpick = Lockpick.new()
		st["cracking"] = true
		st["miss_once"] = true
		return still
	var lp: Lockpick = game.lockpick
	if lp == null:   # finished (the game closes the panel after it opens)
		st["cracking"] = false
		st["step"] += 1
		return still
	if not lp.done and lp.in_zone() and absf(lp.needle - lp.zone) < lp.width * 0.25:
		if st.get("miss_once", false) and lp.pin == 2:
			pass
		game._lockpick_press()
	if lp.done:
		var bits: int = game._pending_bits
		game._pending_bits = 0
		return still | bits
	return still


## Point the camera where the bot is walking/looking, smoothly.
func _aim_camera(delta: float) -> void:
	var v: PlayerView = game.local_view()
	if v.actor == null:
		return
	var want: float = v.actor.facing.angle()
	v.yaw = lerp_angle(v.yaw, want, clampf(delta * 6.0, 0.0, 1.0))
	v.pitch = lerpf(v.pitch, -0.12, delta * 3.0)


func _between_loops(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while game.state_name() == "REWIND" and Time.get_ticks_msec() - t0 < 8000:
		await process_frame
	await _wait(sec)


func _demo() -> void:
	await _wait(2.5)                      # title screen
	game.third_person = true

	# ---------- Heist 1: duo. Loop 1 both hold plates; loop 2 the ghosts hold
	# them, B spots at the terminal, A cracks the safe and runs.
	game.set_players(2)
	game.load_level(0)
	await _wait(5.0)                      # briefing
	var l1_hold_p := [V(2, 13)]
	var l1_hold_q := [V(2, 9), V(28, 9), V(28, 13), V(25, 13)]
	await _loop_live([l1_hold_p, l1_hold_q])
	await _between_loops(4.5)
	var l1_rob := [V(2, 9), V(18, 9), V(18, 5), V(19, 5), {"crack": 1}, {"use": 1}, V(18, 5), V(18, 9),
		V(28, 9), V(28, 13), V(19, 13)]
	var b_spot := [V(2, 9), V(27, 9), V(27, 4), V(28, 4)]
	await _loop_live([l1_rob, b_spot])
	await _wait(6.0)

	# ---------- Heist 3: lever turns the camera off, plates for laser + door,
	# then sneak past the guard with the loot.
	game.load_level(2)
	await _wait(5.0)
	var l3_a1 := [V(2, 8), V(10, 8), V(10, 5), V(11, 3), {"use": 1}, V(11, 5), V(11, 13), V(14, 13)]
	var l3_b1 := [V(2, 8), V(11, 8), V(11, 13), V(26, 13)]
	await _loop_live([l3_a1, l3_b1])
	await _between_loops(4.5)
	var l3_rob := [V(2, 8), V(12, 8), V(12, 7), {"until": 10.2}, V(24, 7), V(24, 3), {"crack": 1}, {"use": 1}, V(24, 7),
		V(19, 7), {"until": 20.2}, V(7, 7), V(7, 8), V(3, 8), V(3, 12)]
	await _loop_live([l3_rob, []])
	await _wait(8.0)
	quit()
