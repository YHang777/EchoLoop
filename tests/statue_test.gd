extends "res://tests/heist_test.gd"
## The museum (rush_statue.gd): the gate, the golden raccoon alone and together, and a round of bots.


func _gallery(crew: int, sd := 1, bits := 0) -> Level:
	game.set_players(crew)
	game.run_cmd("level", Rush.JOB | ((Rush.base(4) | sd | bits) << 8))
	for p in game.players:
		game.rush_picks[p] = "thief"
	game.start_turn()
	game.freeze_ticks = 0
	return game.level


func _nap(lv: Level) -> void:
	for g in lv.guards:
		g["sleep_t"] = 1 << 20


func _all(fs: Array, n: int) -> void:
	for i in n:
		game.sim_tick(fs)


func _go() -> void:
	await process_frame
	game.prog.persist = false
	for b in Rush.BUILDINGS.size():
		for n in 4:
			var s := RushPvp.seed_for(b, n)
			if Rush.building_of(s) != b or RushPvp.round_of(s) != n or not RushPvp.on(s) or RushPvp.on(Rush.seed_for(b)) or Rush.building_of(Rush.seed_for(b)) != b:
				ok(false, "seed of building %d, round %d" % [b, n])
	var spots := {}
	for sd in 10:
		var l := _gallery(1 + sd % 4, sd)
		var reach := _flood(l, Level.cell_of(l.spawns["A"]))
		var keys: Array = l.items.filter(func(it): return it["kind"] == "key")
		ok(keys.size() == 3 and l.locks.size() == 3 and keys.all(func(it): return reach.has(Level.cell_of(it["pos"]))), "seed %d: three keys in reach, three locked rooms" % sd)
		spots[str(keys.map(func(it): return Level.cell_of(it["pos"])))] = true
		ok(l.items.all(func(it): return l.tile_at(Level.cell_of(it["pos"])) == Level.FLOOR), "...and no loot in a wall")
	ok(spots.size() > 4, "the keys lie somewhere else every time (%d ways)" % spots.size())

	# the gate
	var lv := _gallery(1)
	_nap(lv)
	var a: Actor = game.lives[0]
	ok(lv.def["name"] == "The Golden Raccoon" and not RushStatue.open(lv), "the museum, and its hall is shut")
	_put(a, Vector2i(30, 12))
	_all([Actor.NEUTRAL | Actor.USE_HELD], 300)
	var half := int(lv.rush_drill["t"])
	ok(half >= 290 and not RushStatue.open(lv), "cranking: %d after 5 s" % half)
	_all([Actor.NEUTRAL], 60)
	ok(int(lv.rush_drill["t"]) == half, "let go: it stays where it is")
	_all([Actor.NEUTRAL | Actor.USE_HELD], RushStatue.CRANK - half + 2)
	ok(RushStatue.open(lv), "cranked all the way: open")

	# alone
	var q: Dictionary = lv.rush_statue
	_put(a, Vector2i(19, 12))
	_all([Actor.encode(1, 0, Actor.yaw_to_q(0.0), false, false, false)], 2)
	ok(q["by"].is_empty(), "without Use nobody holds it")
	_put(a, Vector2i(19, 12))
	var x0: float = q["pos"].x
	_all([Actor.encode(1, 0, Actor.yaw_to_q(0.0), false, false, false, true) | Actor.USE_HELD], 120)
	var one: float = q["pos"].x - x0
	ok(one > 20.0 and q["moved"] and lv.rush_heat >= RushStatue.HEAT, "alone it is dragged: %d px in 2 s, and the guards know" % one)
	ok(a.position.distance_to(q["pos"]) < RushStatue.LOSE, "...and it stays in your hands")
	_all([Actor.NEUTRAL], 5)
	ok(q["by"].is_empty(), "let go, and it stands there")

	# together
	lv = _gallery(2)
	_nap(lv)
	lv.latched[1] = true
	q = lv.rush_statue
	a = game.lives[0]
	var b: Actor = game.lives[1]
	a.position = q["pos"] + Vector2(20, -12)
	b.position = q["pos"] + Vector2(20, 12)
	var go := Actor.encode(1, 0, Actor.yaw_to_q(0.0), false, false, false, true) | Actor.USE_HELD
	x0 = q["pos"].x
	_all([go, go], 120)
	var two: float = q["pos"].x - x0
	ok(two > one * 1.7, "two carry it: %d px in 2 s" % two)
	a.jailed = true
	_all([Actor.NEUTRAL, go], 3)
	ok(q["by"] == [1], "whoever is caught lets go")
	a.jailed = false
	a.position = Level.center(Vector2i(2, 12))
	b.position = Level.center(Vector2i(2, 13))
	q["pos"] = Level.center(Vector2i(2, 12)) + Vector2(20, 0)
	_all([Actor.NEUTRAL | Actor.USE_HELD, Actor.NEUTRAL | Actor.USE_HELD], 20)
	a.position.x -= 32.0
	b.position.x -= 32.0
	_all([Actor.NEUTRAL | Actor.USE_HELD, Actor.NEUTRAL | Actor.USE_HELD], 20)
	ok(q["gone"] and lv.haul >= RushStatue.worth(lv) and lv.rush_by.size() == 2, "into the van: $%d, shared" % lv.haul)

	# whole rounds, guards awake, twice the same way
	for crew in [1, 2]:
		var ends: Array = []
		for twice in 2:
			lv = _gallery(crew, 3)
			while game.state_name() == "PLAYING" and lv.tick < 60 * 150:
				game.sim_tick(game.lives.map(func(o): return bot(game, lv, o)))
			ends.append([lv.tick, lv.haul, lv.rush_statue["pos"], lv.rush_statue["gone"]])
		ok(ends[0] == ends[1], "%d: the same round twice: %s" % [crew, ends[0]])
		ok(ends[0][1] > 0 or ends[0][2] != Level.center(Vector2i(18, 12)), "%d: bots get somewhere" % crew)
	print("statue_test: %d failures, %d checks" % [_bad, _n])
	quit(1 if _bad > 0 else 0)
