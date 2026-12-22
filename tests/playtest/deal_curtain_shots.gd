extends "res://tests/playtest/playtest.gd"
## The dealing curtain (scripts/load_curtain.gd wait, scripts/predeal.gd): a Legend job proved on
## a worker thread from the title, the worst main-thread frame while it works, Esc, then the deal
## again to the end (level build behind the curtain) -> tests/playtest/shots/deal_*.png
## Run (needs a GPU):  godot --path . --script res://tests/playtest/deal_curtain_shots.gd -- --no-save
func _main() -> void:
	get_root().size = Vector2i(1280, 720)
	await _wait(10)
	game.prog.persist = false
	var job := LevelGen.JOB0 + 3
	var done := [false]
	game.with_level_arg(job, func(a: int) -> void:
		game.run_cmd("level", a)
		done[0] = true)
	await _wait(20)
	snap("deal_wait")
	await _wait(60)
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_ESCAPE
	ev.pressed = true
	Input.parse_input_event(ev)
	await _wait(30)
	print("after Esc: dealing '%s'  level loaded %s" % [game.dealing, done[0]])
	snap("deal_cancelled")
	game.with_level_arg(job, func(a: int) -> void:
		game.run_cmd("level", a)
		done[0] = true)
	var worst := 0
	var last := Time.get_ticks_usec()
	var t0 := last
	while not done[0] and Time.get_ticks_usec() - t0 < 60e6:
		await process_frame
		var now := Time.get_ticks_usec()
		if done[0]:
			break      # (that frame built the level: behind the opaque curtain)
		worst = maxi(worst, now - last)
		last = now
	print("deal done %s after %.1f s, worst main-thread frame while waiting %.1f ms" % [done[0], (last - t0) / 1e6, worst / 1000.0])
	await snap("deal_loaded")
	quit()
