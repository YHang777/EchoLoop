extends "res://tests/playtest/playtest.gd"
## GPU: extra shots of the current build (blind lockpick, cuffed, L3 briefing).
func _main() -> void:
	await _wait(5)
	begin(2, 1)
	await snap("t1_l3_briefing_loop1")
	# solo cuffed by the guard
	var sts := start()
	run([[V(2, 8), V(16, 8)]], sts, int(9.0 * 60))
	look(0.0, -0.1)
	await snap("t2_l3_cuffed_fp")
	finish_loop()
	# L1 solo loop 3 at the safe, lockpick blind
	begin(0, 1)
	sts = start()
	run([[V(2, 13), {"end": 1}]], sts)
	finish_loop()
	sts = start()
	run([[V(2, 9), V(28, 9), V(28, 13), V(25, 13), {"end": 1}]], sts)
	finish_loop()
	sts = start()
	run([[V(2, 9), V(18, 9), V(18, 5), V(19, 5)]], sts)
	look(-PI / 2, -0.35)
	game.lockpick = Lockpick.new()
	game.lockpick.pin = 1
	game.lockpick._new_pin()
	game.lockpick.needle = 0.05
	await snap("t3_lockpick_blind")
	game.lockpick.needle = game.lockpick.zone
	await snap("t3b_lockpick_blind_glow")
	game.lockpick = null
	quit()
