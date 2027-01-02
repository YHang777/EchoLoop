extends "res://tests/playtest/rush_shots.gd"
## The casino's walls, the camera beside a tall prop, a guard's line at the side of the picture and
## the results with guard players (`only=<casino|cam|end>`). GPU. Writes shots/rush_x_<name>.png.


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5)
	if only in ["", "casino", "cam"]:
		game.set_players(1)
		game.run_cmd("level", Rush.JOB | (((2 << Rush.SEED_BITS) | 1) << 8))
		await _wait(40)
		game.rush_pick = "sneak"
		game.start_turn()
		game.freeze_ticks = 0
		var v = game.local_view()
		for s in [["wall1", Vector2i(24, 7), -2.4, false], ["wall2", Vector2i(21, 3), 0.0, false]]:
			await _stand(s[1], s[2])
			await _snap("x_" + s[0])
		# the camera with its back to every tall prop: how often is it inside one?
		var bad := 0
		var n := 0
		var h: Heist3D = game.heist
		for c in h.cam_boxes:
			if game.level.tile_at(c) != Level.FLOOR:
				continue
			for k in 8:
				game.lives[0].position = Level.center(c)
				game.lives[0].prev_position = game.lives[0].position
				v.yaw = k * TAU / 8.0
				v.tp_dist = 9.0
				var x: Transform3D = game._tp_xform(v, 0.0)
				n += 1
				if h.in_prop(x.origin) and not h.in_prop(Heist3D.p3(game.lives[0].position, game.TP_PIVOT)):
					bad += 1
		print("camera inside a prop: %d of %d views, %d cells" % [bad, n, h.cam_boxes.size()])
	if only in ["", "edge"]:      # a guard's line, he himself at either side of the picture
		game.set_players(1)
		game.run_cmd("level", Rush.JOB | (((2 << Rush.SEED_BITS) | 1) << 8))
		await _wait(40)
		game.rush_pick = "sneak"
		game.start_turn()
		game.freeze_ticks = 0
		for k in 2:
			await _stand(Vector2i(24, 7), -2.4)
			var v = game.local_view()
			for n in game.heist.find_children("*", "Label3D", true, false):
				if n.has_meta("speech_bg") and n.text != "":
					var at: Vector3 = v.cam.global_transform.affine_inverse() * n.global_position
					v.yaw += atan2(at.x, -at.z) + (0.82 if k == 0 else -0.82)
					break
			for i in 4:
				await process_frame
			await _snap("x_edge%d" % k)
	if only in ["", "end"]:
		game.set_players(6)
		game.run_cmd("level", Rush.JOB | ((((1 << Rush.SEED_BITS) | 1) | RushPvp.BIT) << 8))
		await _wait(40)
		game.rush_pick = ""
		game.start_turn()
		var lv: Level = game.level
		while game.state_name() == "PLAYING" and lv.tick < 60 * 150:
			game.sim_tick(game.lives.map(func(a): return Bot.cop(lv, a) if a.cop else Bot.bot(game, lv, a)))
		await _wait(5)
		game.rush_ui.finale_at = -100.0
		await _wait(60)
		for e in lv.events.slice(-60):
			if "door" in str(e):
				print(e)
		await _snap("x_end")
	quit()


func _stand(c: Vector2i, yaw: float) -> void:
	var v = game.local_view()
	for i in 40:
		await process_frame
		game.lives[0].position = Level.center(c)
		game.lives[0].prev_position = game.lives[0].position
		v.yaw = yaw
		v.pitch = -0.05
		game.sim_tick([Actor.encode(0, 0, Actor.yaw_to_q(v.yaw), false, false, false)])
