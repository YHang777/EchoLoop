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
	_tick(Actor.NEUTRAL, RushHeist.DRILL[0] / 2 + 2)
	ok(lv.rush_drill["on"] and not RushHeist.vault_open(lv), "alone it runs on without getting stuck")
	_tick(Actor.NEUTRAL, RushHeist.DRILL[0] / 2)
	ok(RushHeist.vault_open(lv), "and after 20 s the vault is open")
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

	# two things within reach: the one you look at
	game.set_players(1)
	game.run_cmd("level", Rush.JOB | (((3 << Rush.SEED_BITS) | 1) << 8))
	game.rush_pick = "thief"
	game.start_turn()
	game.freeze_ticks = 0
	var who: Actor = game.lives[0]
	var lvl: Level = game.level
	lvl._actors = game.lives
	var two: Array = lvl.items.filter(func(it): return Rush.worth(it) >= 400 and not it["locked"]).slice(0, 2)
	two[0]["pos"] = who.position + Vector2(20, 0)
	two[1]["pos"] = who.position + Vector2(0, 28)
	who.facing = Vector2.DOWN
	ok(lvl._item_near(who) == two[1], "E takes the one you look at, though the other is nearer")
	who.facing = Vector2.RIGHT
	ok(lvl._item_near(who) == two[0], "...and the other one when you turn")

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

	# a crew's drill takes longer and gets stuck once
	lv = _start(2, 1)
	a = game.lives[0]
	for g in lv.guards:
		g["sleep_t"] = 1 << 20
	_tick()
	lv.rush_drill["on"] = true
	for i in RushHeist.DRILL[1] / 2 + 2:
		RushHeist.step(lv, lv._actors)
	ok(RushHeist.drill_time(lv) == 1500 and lv.rush_drill["jam"] and not lv.rush_drill["on"], "two thieves: 25 s, stuck once on the way (%d, %s)" % [RushHeist.drill_time(lv), lv.rush_drill])

	# the lights go out when the vault opens: everyone to the fuse box
	lv = _start(1, 1)
	a = game.lives[0]
	_put(a, Vector2i(2, 2))
	a.safe = 1 << 20
	_tick(Actor.NEUTRAL, 2)
	lv.rush_drill["on"] = true
	lv.rush_drill["t"] = RushHeist.drill_time(lv) - 1
	_tick()
	ok(RushHeist.vault_open(lv) and lv.rush_dark > 0, "the vault opens and the lights go out")
	var fuse := Level.center(Vector2i(lv.def["fuse"][0], lv.def["fuse"][1]))
	var up: Array = lv.guards.filter(func(g): return int(g["sleep_t"]) == 0)
	_tick(Actor.NEUTRAL, 840)
	ok(up.size() >= 3 and up.all(func(g): return (g["pos"] as Vector2).distance_to(fuse) < 5.0 * Level.TILE), "14 s later every guard is at the fuse box: %s tiles" % [up.map(func(g): return roundi((g["pos"] as Vector2).distance_to(fuse) / Level.TILE))])
	_tick(Actor.NEUTRAL, 250)
	ok(lv.rush_dark == 0, "then the lights are back")
	_tick(Actor.NEUTRAL, 1500)
	ok(up.all(func(g): return g["state"] == Level.G_PATROL), "and everyone is on his round again")

	# the bins
	for b in lv.def["bins"]:
		var c := Vector2i(b[0], b[1])
		if lv.tile_at(c) != Level.FLOOR or lv.items.any(func(it): return Level.cell_of(it["start"]) == c):
			ok(false, "bin %s stands on free floor" % c)
	lv = _start(1, 1)
	a = game.lives[0]
	for i in lv.guards.size():
		lv.guards[i]["sleep_t"] = 1 << 20 if i != 0 else 0
	lv.tick = 2000
	_put(a, Vector2i(20, 9))
	_tick(Actor.encode(0, 0, 0, true, false, false))
	ok(a.bin >= 0, "Use at a bin: in you go")
	_tick(Actor.encode(1, 0, 0, false, false, false), 30)
	ok(a.bin >= 0 and a.position == RushHeist.bin_at(lv, a.bin), "you stay in there")
	_tick(Actor.NEUTRAL, 1500)
	ok(a.caught == 0 and a.bin >= 0, "a guard walks past it again and again")
	_tick(Actor.encode(0, 0, 0, true, false, false))
	ok(a.bin < 0, "and out again")
	lv = _start(1, 1)
	a = game.lives[0]
	for i in lv.guards.size():
		lv.guards[i]["sleep_t"] = 1 << 20 if i != 0 else 0
	lv.tick = 2000
	_put(a, Vector2i(20, 9))
	lv.guards[0]["hunt"] = 0
	lv.guards[0]["lost"] = 150
	lv.guards[0]["pos"] = Level.center(Vector2i(25, 9))
	_tick(Actor.encode(0, 0, 0, true, false, false))
	_tick(Actor.NEUTRAL, 300)
	ok(a.caught == 1 or a.grab_t > 0, "a guard who saw you climb in pulls you out")
	game.set_players(2)
	game.run_cmd("level", Rush.JOB | (((3 << Rush.SEED_BITS) | 1 | RushPvp.BIT) << 8))
	game.rush_pick = "thief"
	game.start_turn()
	game.freeze_ticks = 0
	lv = game.level
	var cop: Actor = game.lives.filter(func(o): return o.cop)[0]
	var thief: Actor = game.lives.filter(func(o): return not o.cop)[0]
	cop.ice = 0
	lv.tick = 2000
	_put(thief, Vector2i(20, 9))
	RushHeist.use_bin(lv, thief)
	_put(cop, Vector2i(20, 9))
	_tick(Actor.NEUTRAL, 20)
	ok(thief.grab_t == 0 and thief.bin >= 0, "a guard player next to it catches nobody by walking past")
	RushHeist.use_bin(lv, cop)
	ok(thief.grab_t > 0 and thief.bin < 0, "but finds you by looking inside")
	_tick(Actor.NEUTRAL, 2)
	ok(thief.position.distance_to(Level.center(Vector2i(20, 9))) > 10.0, "pulled out, you stand beside the bin")
	lv.called_off = true
	ok(RushPvp.saved(lv, game.lives) > 0, "everybody agreed to stop: guards still get their share of the loot left")
	lv.called_off = false
	var g: Dictionary = {"pos": Level.center(Vector2i(17, 9)), "dir": Vector2.RIGHT, "path_t": 0, "cells": []}
	var closest := INF
	var there := false
	for i in 900:
		there = there or Rush._run(lv, g, Level.center(Vector2i(24, 9)), 1.0)
		closest = minf(closest, (g["pos"] as Vector2).distance_to(Level.center(Vector2i(20, 9))))
	ok(there and closest > 11.0, "a computer guard walks round a bin (closest %.1f)" % closest)

	# after a look at the drill, or out of a locked room, a guard finds his way back
	for way in [[Vector2i(31, 14), Vector2(28.43, 18.5)], [Vector2i(24, 10), Vector2(21.02, 8.5)]]:
		g = {"pos": Level.center(way[0]), "dir": Vector2.RIGHT, "path_t": 0, "cells": []}
		there = false
		for i in 900:
			there = there or Rush._run(lv, g, (way[1] as Vector2) * 32.0, 1.0)
		ok(there, "a guard walks home from %s" % way[0])

	# the "!" and the shove
	lv = _start(1, 1)
	a = game.lives[0]
	for i in lv.guards.size():
		lv.guards[i]["sleep_t"] = 0 if i < 2 else 1 << 20
		lv.guards[i]["wake"] = 0
	_tick()
	_put(a, Vector2i(6, 9))
	for i in 2:
		lv.guards[i]["pos"] = a.position + Vector2(40, 10 - 20 * i)
		lv.guards[i]["hunt"] = 0
		lv.guards[i]["lost"] = 150
		lv.guards[i]["alert_t"] = 30
	a.facing = Vector2.RIGHT
	Rush.act(lv, a)
	ok(lv.guards[0]["sleep_t"] > 0 and lv.guards[1]["sleep_t"] > 0, "a shove flattens both guards in front of you")
	ok(a.shove_cd == Rush.SHOVE_CD / 2, "alone you can shove again sooner")
	ok(lv.guards[0]["alert_t"] == 0, "a flattened guard is no longer after you")
	lv.guards[0]["sleep_t"] = 0
	lv.guards[0]["alert_t"] = 30
	lv.guards[0]["pos"] = Level.center(Vector2i(41, 18))
	_tick()
	ok(Level.watch_stage(lv.guards[0]) < 2, "a guard who isn't after anybody shows no \"!\"")
	_put(a, Vector2i(31, 13))
	var bar: Dictionary = lv.items.filter(func(it): return Rush.worth(it) == 400 and not it["gone"])[0]
	bar["pos"] = a.position
	_tick(Actor.encode(0, 0, 0, true, false, false) | Actor.USE_HELD)
	ok(a.held == null and int(lv.rush_drill["set"]) > 0, "at the drill, Use works the drill and not the gold bar on the floor")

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
