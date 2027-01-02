extends "res://tests/rush_bot.gd"
## The heist without loops (rush_heist.gd): keys open locked rooms, the drill opens the vault, guards
## come for the noise, nobody is ever stuck, and everybody in the cell at once is the end.

var _n := 0
var _bad := 0


func ok(c: bool, what: String) -> void:
	_n += 1
	_bad += int(not c)
	print(("ok    " if c else "FAIL  ") + what)


func _start(crew: int, sd := 1) -> Level:
	game.set_players(crew)
	game.run_cmd("level", Rush.JOB | (((3 << Rush.SEED_BITS) | sd) << 8))
	for p in game.players:
		game.rush_picks[p] = "thief"
	game.start_turn()
	game.freeze_ticks = 0
	return game.level


func _tick(f := Actor.NEUTRAL, n := 1) -> void:
	for i in n:
		game.sim_tick(game.lives.map(func(a): return f if a == game.lives[0] else Actor.NEUTRAL))


func _put(a: Actor, c: Vector2i) -> void:
	a.position = Level.center(c)
	a.prev_position = a.position
	a.hist.clear()
	a.looks.clear()


func _go() -> void:
	await process_frame
	game.prog.persist = false
	var spots := {}
	for sd in 12:
		var lv := _start(1, sd)
		var keys: Array = lv.items.filter(func(it): return it["kind"] == "key")
		ok(keys.size() == 3 and lv.locks.size() == 3, "seed %d: three keys, three locked rooms" % sd)
		var reach := _flood(lv, Level.cell_of(lv.spawns["A"]))
		if not keys.all(func(it): return reach.has(Level.cell_of(it["pos"]))):
			ok(false, "a key out of reach")
		spots[str(keys.map(func(it): return Level.cell_of(it["pos"])))] = true
		for it in lv.items:      # everything can be got once all is open
			var c := Level.cell_of(it["pos"])
			if lv.tile_at(c) != Level.FLOOR:
				ok(false, "loot in a wall %s" % c)
	ok(spots.size() > 4, "the keys lie somewhere else every time (%d ways)" % spots.size())

	var lv := _start(1)
	for g in lv.guards:
		g["sleep_t"] = 1 << 20
	var a: Actor = game.lives[0]
	ok(a.power == "thief" and Rush.offer_for(game.level_seed, 1, "A", []) == ["thief"], "no powers in a heist")
	ok(not Rush.offer(5, 1, []).has("thief"), "and no plain thief on the Rush's cards")
	var key: Dictionary = lv.items.filter(func(it): return it["kind"] == "key")[0]
	_put(a, Level.cell_of(key["pos"]))
	_tick(Actor.encode(0, 0, 0, true, false, false))
	ok(a.held == key, "a key is picked up")
	var lock: Vector2i = lv.locks[0]["cell"]
	_put(a, lock + (Vector2i(0, 1) if lv.tile_at(lock + Vector2i(0, 1)) == Level.FLOOR and _flood(lv, Level.cell_of(lv.spawns["A"])).has(lock + Vector2i(0, 1)) else Vector2i(0, -1)))
	_tick()
	_tick(Actor.encode(0, 0, 0, true, false, false))
	ok(lv.locks[0]["open"] and a.held == null, "and opens a locked room")

	# the drill
	_put(a, Vector2i(31, 13))
	_tick(Actor.NEUTRAL, 30)
	ok(not lv.rush_drill["on"], "nothing happens by itself")
	_tick(Actor.NEUTRAL | Actor.USE_HELD, RushHeist.SET_UP + 1)
	ok(lv.rush_drill["on"], "holding Use sets the drill up")
	_tick(Actor.NEUTRAL, RushHeist.DRILL / 2 + 2)
	ok(lv.rush_drill["jam"] and not RushHeist.vault_open(lv), "it gets stuck on the way")
	_tick(Actor.NEUTRAL | Actor.USE_HELD, RushHeist.SET_UP + 1)
	_tick(Actor.NEUTRAL, RushHeist.DRILL / 2 + 2)
	ok(RushHeist.vault_open(lv), "two goes and the vault is open")
	_tick(Actor.NEUTRAL, 1500)
	var inside := _flood(lv, Level.cell_of(lv.spawns["A"]))
	ok(inside.has(Vector2i(39, 13)), "and it stays open")

	# what is behind it, and what fits into your bag
	var bags: Array = lv.items.filter(func(it): return Rush.worth(it) == RushHeist.BAG)
	ok(bags.size() == 5 and bags.all(func(it): return not it["locked"]), "the vault holds five open bags of $2,000")
	ok(Rush.pocket_max(a) == 6, "a heist's bag holds six jewels")
	bags = bags.filter(func(it): return Level.cell_of(it["pos"]) == Vector2i(35, 13))
	_put(a, Vector2i(34, 13))
	_tick()
	_tick(Actor.encode(0, 0, 0, true, false, false))
	ok(a.held == bags[0], "a bag is picked up at once")
	_put(a, Vector2i(1, 12))
	_tick(Actor.NEUTRAL, 30)
	ok(lv.haul >= RushHeist.BAG, "and worth $2,000 in the van (%d)" % lv.haul)
	var goals: Array = lv.def["pvp_goals"]
	for n in [2, 3, 4, 6]:
		game.set_players(n)
		game.run_cmd("level", Rush.JOB | (((3 << Rush.SEED_BITS) | 1 | RushPvp.BIT) << 8))
		ok(game.level.def["target"] in goals, "%d with guard players: %d" % [n, game.level.def["target"]])

	# the noise
	lv = _start(1, 2)
	a = game.lives[0]
	for i in lv.guards.size():
		lv.guards[i]["sleep_t"] = 1 << 20 if i != 0 else 0
	_put(a, Vector2i(31, 13))
	a.safe = 1 << 20
	_tick(Actor.NEUTRAL | Actor.USE_HELD, RushHeist.SET_UP + 1)
	_put(a, Vector2i(3, 12))
	_tick(Actor.NEUTRAL, 850)
	ok(not lv.rush_drill["on"] and not lv.rush_drill["jam"] or int(lv.guards[0]["lure"]) > 0, "a guard hears it and comes (on %s, lure %d)" % [lv.rush_drill["on"], lv.guards[0]["lure"]])
	_tick(Actor.NEUTRAL, 900)
	ok(not lv.rush_drill["on"], "and switches it off")
	_tick(Actor.NEUTRAL, 1200)
	ok(lv.guards[0]["state"] == Level.G_PATROL, "then goes back to his round")

	# the end
	lv = _start(3)
	Rush.jail(lv, game.lives[0])
	Rush.jail(lv, game.lives[1])
	_tick()
	ok(game.state_name() == "PLAYING", "two of three in the cell: on it goes")
	Rush.jail(lv, game.lives[2])
	_tick()
	ok(game.state_name() == "OUT_OF_TURNS", "all three: the heist is over")
	print("heist_test: %d failures, %d checks" % [_bad, _n])
	quit(1 if _bad > 0 else 0)
