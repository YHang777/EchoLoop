extends SceneTree
## The win's huddle (Heist3D.plan_huddle), its camera (game._crew_frame hero) and the grin: on every
## hand-made heist, wherever the crew stands, each egg that joins gets floor of its own it can walk
## straight to, all of them fit in the picture, and the sim never notices.
## Run: godot --headless --path . --script res://tests/win_scene_test.gd -- --no-save

var fails := 0


func ok(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
		print("  FAIL ", what)


func _initialize() -> void:
	_run()


func _run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	var joined := 0
	for n in 4:
		game.set_players(4)
		game.load_level(n)
		game.start_turn()
		await process_frame
		var level = game.level
		var h: Heist3D = game.heist
		var lives: Array = game.lives
		ok(lives.size() == 4, "H%d: a crew of 4" % (n + 1))
		var floors: Array = []
		for y in level.h:
			for x in level.w:
				if level.tile_at(Vector2i(x, y)) == Level.FLOOR:
					floors.append(Vector2(x + 0.5, y + 0.5) * Level.TILE)
		var rng := RandomNumberGenerator.new()
		rng.seed = 40 + n
		for round in 40:
			var home: Vector2 = floors[rng.randi() % floors.size()]
			var near: Array = floors.filter(func(p): return p.distance_to(home) < 4.0 * Level.TILE)
			for i in 4:
				lives[i].position = near[rng.randi() % near.size()]
				lives[i].prev_position = lives[i].position
				lives[i].facing = Vector2.from_angle(rng.randf() * TAU)
			var before: Array = [game.world_hash()]
			for a in lives:
				before.append(a.position)
			h.plan_huddle(lives[0], lives)
			h._huddle_step(0.0)
			var tag := "H%d round %d" % [n + 1, round]
			for a in lives:
				ok(h.render_pos(a).is_equal_approx(a.position), tag + ": someone jumps at the start")
			h._huddle_step(1.0)
			joined += h.huddle.size()
			for a in h.huddle:
				var at: Vector2 = h.huddle[a]
				ok(h._open_line(a.position, at), tag + ": an egg walks through a wall")
				for b in h.huddle:
					ok(a == b or at.distance_to(h.huddle[b]) * Heist3D.S > 0.95, tag + ": two eggs in one place")
			for a in lives:
				if not h.huddle.has(a):
					ok(h.render_pos(a).is_equal_approx(a.position), tag + ": an egg that stays put moved")
			if h.huddle.size() == 4:       # everyone is in: they all fit in the picture
				var cam: Camera3D = game.local_view().cam
				var win := cam.get_viewport().get_visible_rect().size
				var xf: Transform3D = game._crew_frame(null, 1.0, 0.0, 0.0, false, true).affine_inverse()
				var th := tan(deg_to_rad(cam.fov) * 0.5)
				for a in lives:
					for y in [0.05, 1.25]:
						var q: Vector3 = xf * Heist3D.p3(h.render_pos(a), y)
						ok(q.z < -0.8 and absf(q.x / -q.z / th) < win.x / win.y and absf(q.y / -q.z / th) < 1.0, tag + ": out of the picture %s" % q)
			var after: Array = [game.world_hash()]
			for a in lives:
				after.append(a.position)
			ok(before == after, tag + ": the sim noticed")
	ok(joined > 300, "hardly anyone huddles: %d" % joined)
	# the real scene: they gather, grin, and it is all undone when the win is over
	game.bot_driven = true
	game.test_mode = false       # (test mode draws no figures)
	game.prog.persist = false
	game.load_level(0)
	game.start_turn()
	for i in 5:
		await process_frame
	ok(game.heist.huddle.is_empty(), "in play: a huddle")
	game.beat_forced = true
	game._win()
	for i in 3:
		await process_frame
	ok(not game.heist.huddle.is_empty(), "the win: no huddle")
	var c: Dictionary = game.heist._chars[game.lives[0].get_instance_id()]
	for i in 30:
		Cute.animate_thief(c, 0.05, i * 0.05, false, false, false)
	ok(c["grin"].visible and not c["smirk"].visible, "the win: no grin")
	game.beat_forced = false
	game.load_level(0)
	game.start_turn()
	for i in 3:
		await process_frame
	ok(game.heist.huddle.is_empty(), "the next heist starts in a huddle")
	c = game.heist._chars[game.lives[0].get_instance_id()]
	Cute.animate_thief(c, 0.05, 1.0, false, false, false)
	ok(not c["grin"].visible and c["smirk"].visible, "a plain moment: the sly smile")
	print("ALL WIN SCENE TESTS PASSED" if fails == 0 else "%d WIN SCENE TEST(S) FAILED" % fails)
	quit(1 if fails else 0)
