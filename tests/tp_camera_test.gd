extends SceneTree
## The third-person camera with a wall at your back (game._tp_xform, HideoutWorld._player_cam): it
## never sits in a wall, your own body never covers the middle of the picture, open floor keeps the
## usual shot, and backing up to a wall and away again never jumps.
## Run: godot --headless --path . --script res://tests/tp_camera_test.gd -- --no-save

const BODY := 0.5     # m: half the egg's width

var fails := 0


func ok(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
		print("  FAIL ", what)


func _initialize() -> void:
	_run()


## Angle (deg) between the crosshair and the near edge of your own body; < 0: it covers the crosshair.
func _clear(xf: Transform3D, body: Vector3) -> float:
	var to := body - xf.origin
	return rad_to_deg((-xf.basis.z).angle_to(to) - asin(clampf(BODY / maxf(to.length(), 0.01), 0.0, 1.0)))


func _run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	var n_tight := 0
	var covered := 0
	for n in 4:
		game.set_players(1)
		game.load_level(n)
		game.start_turn()
		await process_frame
		var level = game.level
		var v: PlayerView = game.local_view()
		var a: Actor = v.actor
		for y in level.h:
			for x in level.w:
				var cell := Vector2i(x, y)
				if level.tile_at(cell) != Level.FLOOR or level.crawl.has(cell) or level.blocks_sight(cell):     # (a closed door)
					continue
				for q in 8:
					a.position = (Vector2(cell) + Vector2(0.5, 0.5)) * Level.TILE
					a.prev_position = a.position
					v.yaw = q * PI / 4.0
					v.pitch = -0.1
					v.duct = 0.0
					v.tp_dist = 9.0
					var xf: Transform3D = game._tp_xform(v, 0.0)
					var at := "H%d %s dir %d" % [n + 1, cell, q]
					ok(not level.blocks_sight(Level.cell_of(Vector2(xf.origin.x, xf.origin.z) / Heist3D.S)), at + ": the camera is in a wall")
					ok(xf.origin.y > 0.1 and xf.origin.y < Heist3D.WALL_H, at + ": the camera is out of the room")
					if v.tight > 0.5:
						n_tight += 1
						if _clear(xf, Heist3D.p3(a.position, 0.6)) < 0.0:
							covered += 1
					elif v.tight == 0.0:
						ok(absf(xf.origin.y - (game.TP_PIVOT + xf.basis.z.y * v.tp_dist)) < 0.001, at + ": open floor, another height")
	print("wall at your back: %d spots, your body over the crosshair in %d" % [n_tight, covered])
	ok(n_tight > 100, "hardly any tight spots tested")
	ok(covered * 20 <= n_tight, "your own body covers the crosshair in %d of %d tight spots" % [covered, n_tight])
	# walking back to a wall and away: no jump
	game.load_level(0)
	game.start_turn()
	await process_frame
	var v: PlayerView = game.local_view()
	var spot := Vector2i(-1, -1)
	for y in game.level.h:
		for x in range(1, game.level.w - 6):
			if spot.x < 0 and game.level.tile_at(Vector2i(x - 1, y)) == Level.WALL and range(6).all(func(i): return game.level.tile_at(Vector2i(x + i, y)) == Level.FLOOR):
				spot = Vector2i(x, y)
	ok(spot.x > 0, "no wall to back up to")
	v.yaw = 0.0
	v.tp_dist = 2.2
	v.tight = 0.0
	var last := Vector3.INF
	var worst := 0.0
	for i in 360:
		var gap := 3.4 + 3.0 * cos(TAU * i / 360.0)       # m from the wall, up to 3.2 m/s
		v.actor.position = Vector2(spot.x * Level.TILE + gap / Heist3D.S, (spot.y + 0.5) * Level.TILE)
		v.actor.prev_position = v.actor.position
		var o: Vector3 = game._tp_xform(v, 1.0 / 60.0).origin
		if last != Vector3.INF:
			worst = maxf(worst, o.distance_to(last))
		last = o
	print("backing up to a wall: the camera moves at most %.3f m a frame" % worst)
	ok(worst < 0.16, "the camera jumps %.2f m in a frame" % worst)
	# the hideout's own camera
	var hw = game.hideout_world
	hw.third_person = true
	hw.pitch = -0.1
	for ix in range(2, int(HideoutWorld.R.x * 2) - 1):
		for iz in range(2, int(HideoutWorld.R.z * 2) - 1):
			var p := Vector2(ix, iz) * 0.5
			if HideoutStations.BLOCKS.any(func(b: Rect2): return b.grow(0.35).has_point(p)):
				continue
			for q in 8:
				hw.pos = p
				hw.yaw = q * PI / 4.0
				var o: Vector3 = hw._player_cam(0.0).origin
				ok(o.x > 0.1 and o.z > 0.1 and o.x < HideoutWorld.R.x - 0.1 and o.z < HideoutWorld.R.z - 0.1 and o.y < HideoutWorld.R.y, "hideout %s dir %d: the camera leaves the room" % [p, q])
	print("ALL THIRD-PERSON CAMERA TESTS PASSED" if fails == 0 else "%d THIRD-PERSON CAMERA TEST(S) FAILED" % fails)
	quit(1 if fails else 0)
