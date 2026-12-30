extends "res://tests/playtest/art_shots.gd"
## The floor centrepieces (scripts/props/floor_art.gd): each theme's first piece from standing
## height and from above. Run: --script res://tests/playtest/floor_shots.gd -- --no-save [only=bank,docks]


func _shots() -> void:
	tag = "floor"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = Array(a.substr(5).split(","))
	await _wait(5)
	game.prog.persist = false
	game.show_paths = false
	pin = ArtPin.new()
	root.add_child(pin)
	for th in ["docks", "bank", "museum", "casino"]:
		if not _want(th):
			continue
		for sd in range(400, 520):
			if String(LevelGen.generate(1, sd, 2).get("theme", "")) == th:
				game.run_cmd("level", (LevelGen.JOB0 + 1) | (sd << 8))
				break
		if "ov" in OS.get_cmdline_user_args():
			game.fog.seen.fill(1)
			game.fog.version += 1
			await create_timer(3.0).timeout
			await _g(th + "_ov")
		game.start_turn()
		await _wait(30)
		var ps: Array = game.heist.floor_art
		print(th, " pieces ", ps.size(), " ", ps.map(func(q): return q[1]))
		if ps.is_empty():
			continue
		var p: Vector3 = ps[0][0]
		pin.cam = game.local_view().cam
		pin.fov = 65.0
		pin.on = true
		pin.xf = Transform3D(Basis(), p + Vector3(0.6, 1.5, 4.6)).looking_at(p + Vector3(0, 0.2, 0), Vector3.UP)
		await _g(th)
	quit()
