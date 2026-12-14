extends "res://tests/playtest/playtest.gd"
## Screenshots for the fog / device readability pass.
## Run (GPU): godot --path . --script res://tests/playtest/balance_shots.gd


func _put_at(c: Vector2i, yaw: float, pitch := -0.15) -> void:
	var a: Actor = game.lives[0]
	a.position = Level.center(c)
	a.prev_position = a.position
	look(yaw, pitch)


func _main() -> void:
	game.prog.persist = false
	await _wait(5)
	# 1. fogged briefing, first attempt: only the entry (and the exit you came in through)
	begin(0, 2)
	await _wait(30)
	await snap("bal_fog_briefing_h1_loop1")
	# 2. first person before anyone has seen the vault: FIND THE VAULT, no marker
	var sts := start()
	run([[], []], sts, 30)
	look(0.0, -0.08)
	await snap("bal_find_the_vault_fp")
	# 3. scout: play loop 1 of the reference plan, then the loop-2 briefing shows what was seen
	var R := ref_plans(0, 2)
	run(R["loops"][0], sts, 99999)
	if game.is_playing():
		game._end_loop()
	finish_loop()
	await _wait(30)
	await snap("bal_fog_briefing_h1_loop2")
	sts = start()
	run([[], []], sts, 30)
	look(-PI / 2, -0.08)
	await snap("bal_loot_marker_after_scouting")
	# 4. the tablet: loot ring only once scouted, unscouted cells dark
	game.tablet_up = true
	await snap("bal_tablet_h1_loop2")
	game.tablet_up = false
	begin(3, 2)
	game.prog.payout_ui.visible = false
	sts = start()
	run([[], []], sts, 30)
	game.tablet_up = true
	await snap("bal_tablet_h4_first")
	game.tablet_up = false
	await _wait(10)
	# 5. the dead-man plate (heist 4, '!' at (40,28)): empty, then held
	_put_at(Vector2i(39, 26), atan2(1.0, 0.6), -0.45)
	game.third_person = false
	await snap("bal_deadman_plate")
	# 6. monitor (17,2) and sticky note (31,2)
	_put_at(Vector2i(17, 4), -PI / 2, -0.2)
	await snap("bal_monitor_desk")
	_put_at(Vector2i(31, 4), -PI / 2, -0.2)
	await snap("bal_note_cork_board")
	quit()
