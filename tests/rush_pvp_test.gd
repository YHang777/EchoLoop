extends SceneTree
## Guard players in the Rush (scripts/rush_pvp.gd, docs/TAKE_IT_BACK.md): the rotation, the
## freeze shot, the grab, the clues, the keys, the score of a match, and bots playing both sides
## twice with the same result.

const Bot = preload("res://tests/rush_bot.gd")
var game
var fails := 0
var checks := 0


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	_go.call_deferred()


func ok(c: bool, what: String) -> void:
	checks += 1
	print(("ok    " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _start(crew: int, n := 0, power := "sprinter", quiet := true, sd := 5) -> Level:
	if n == 0:
		game.set_players(crew)
	game.run_cmd("level", Rush.JOB | ((sd | RushPvp.BIT | (n << RushPvp.ROUND_SHIFT)) << 8))
	game.rush_pick = power
	game.start_turn()
	if quiet:
		ok(game.lives.all(func(a): return a.ice == (RushPvp.HEAD_START if a.cop else 0)), "the thieves get a head start") if n == 0 and crew == 4 else null
		for a in game.lives:
			a.ice = 0
		for g in game.level.guards:
			g["sleep_t"] = 99999
	return game.level


func _cop() -> Actor:
	return game.lives.filter(func(a): return a.cop)[0]


func _thief() -> Actor:
	return game.lives.filter(func(a): return not a.cop)[0]


## One tick: what the guard presses, what the first thief presses.
func _tick(c := Actor.NEUTRAL, t := Actor.NEUTRAL) -> void:
	game.sim_tick(game.lives.map(func(a): return c if a == _cop() else t if a == _thief() else Actor.NEUTRAL))


func _face(a: Actor, at: Vector2, keys := 0) -> int:
	return Actor.encode(0, 0, Actor.yaw_to_q((at - a.position).angle()), false, false, false) | keys


func _walk(a: Actor, at: Vector2) -> int:
	return Actor.encode(1, 0, Actor.yaw_to_q((at - a.position).angle()), false, false, false)


func _go() -> void:
	await process_frame
	_rotation()
	_freeze()
	_grab()
	_shove()
	_standoff()
	_places()
	_clues()
	_end()
	_bots()
	_breather()
	_six()
	print("rush_pvp_test: %d failures, %d checks" % [fails, checks])
	quit(1 if fails else 0)


func _rotation() -> void:
	for n in range(2, 7):
		var seats: Array = ["A", "B", "C", "D", "E", "F"].slice(0, n)
		var order := RushPvp.order_for(77, seats)
		var seen: Array = []
		for r in RushPvp.rounds(n):
			var g := RushPvp.guards(order, r)
			ok(g.size() in [1, 2] and n - g.size() in [1, 2, 3, 4], "%d players, round %d: %d guard(s)" % [n, r + 1, g.size()])
			seen += g
		seen.sort()
		ok(seen == seats, "%d players: everyone guards once" % n)
	ok(Rush.building_of(RushPvp.seed_for(2, 3)) == 2 and RushPvp.round_of(RushPvp.seed_for(2, 3)) == 3 and RushPvp.on(RushPvp.redeal(RushPvp.seed_for(1, 2))) \
		and not RushPvp.on(Rush.seed_for(2)), "building, round and kind ride in the seed")
	var first := ""
	for r in 2:
		_start(2, r)
		ok(game.lives.size() == 2 and game.lives.filter(func(a): return a.cop).size() == 1, "round %d: one guard, one thief" % (r + 1))
		ok(_cop().player != first, "the sides swapped")
		first = _cop().player
	ok(int(game.level.def["target"]) == 2000 and game.level.guards.size() == 2, "goal for one thief, two computer guards help")


func _freeze() -> void:
	for how in ["hit", "dodge", "wall"]:
		var lv := _start(2)
		var c := _cop()
		var t := _thief()
		for i in 60:
			_tick()
		c.position = Level.center(Vector2i(10 if how != "wall" else 14, 6))
		t.position = Level.center(Vector2i(16, 6)) if how != "wall" else Level.center(Vector2i(14, 2))
		_tick(_face(c, t.position, Actor.THROW))
		for i in RushPvp.AIM + 1:
			if how == "dodge":
				t.position.y += 4.0
			_tick(_face(c, Vector2(9999, c.position.y) if how != "wall" else t.position))
		ok((t.ice > 0) == (how == "hit"), "freeze, %s: %d ticks" % [how, t.ice])
		ok(c.ice_cd > 1100 and lv.rush_shots.size() == 1, "%s: the shot flew, 20 s until the next" % how)
		if how == "hit":
			var at := t.position
			_tick(Actor.NEUTRAL, Actor.encode(1, 0, 0, false, false, false, true) | Actor.CRACK)
			_tick(Actor.NEUTRAL, Actor.encode(1, 0, 0, false, false, false, true) | Actor.CRACK)
			ok(t.position == at and t.rewinds == 0, "frozen: no step, no rewind")
			for i in RushPvp.ICE:
				_tick()
			_tick(Actor.NEUTRAL, Actor.NEUTRAL | Actor.CRACK)
			ok(t.ice == 0 and t.rewinds == 1, "thawed: the rewind works again")
	# a shot at a thief who just rewound: no freeze, and the guard isn't made to wait 20 s for it
	var lv := _start(2)
	var c := _cop()
	var t := _thief()
	for i in 60:
		_tick()
	c.position = Level.center(Vector2i(10, 6))
	t.position = Level.center(Vector2i(16, 6))
	t.safe = 90
	_tick(_face(c, t.position, Actor.THROW))
	for i in RushPvp.AIM + 1:
		_tick(_face(c, Vector2(9999, c.position.y)))
	ok(t.safe > 0 and t.ice == 0 and c.hits == 0, "a safe thief isn't frozen")
	ok(lv.rush_shots.size() == 1 and lv.rush_shots[0]["spared"] and c.ice_cd > 0 and c.ice_cd <= RushPvp.SPARED, "and the next shot is ready soon (%d)" % c.ice_cd)


func _grab() -> void:
	for how in ["nothing", "rewind"]:
		_start(2)
		var c := _cop()
		var t := _thief()
		for i in 120:
			_tick()
		t.position = Level.center(Vector2i(14, 6))
		c.position = t.position + Vector2(18, 0)
		_tick()
		ok(t.grab_t > 0 and c.ice > 0, "a guard player grabs by touch")
		if how == "rewind":
			_tick(Actor.NEUTRAL, Actor.NEUTRAL | Actor.CRACK)
		var held := c.ice
		_tick(_face(c, t.position, Actor.THROW))
		ok((c.wind > 0) == (how == "rewind") and (c.ice_cd > 0) == (how == "rewind"), "%s: a freeze pressed with %s" % [how, "the hands full does nothing" if how == "nothing" else "a thief just gone is remembered"])
		if how == "rewind":
			for i in held + RushPvp.AIM:
				_tick(_face(c, t.position))
			ok(c.wind == 0 and game.level.rush_shots.size() == 1 and c.ice_cd <= RushPvp.ICE_CD, "and goes off once the guard can move")
		for i in Rush.GRAB + 2:
			_tick()
		ok(t.jailed == (how == "nothing") and c.nabbed == (1 if how == "nothing" else 0), "%s: %s" % [how, "the cell" if t.jailed else "free"])

	_start(4)
	var cops: Array = game.lives.filter(func(a): return a.cop)
	var th: Actor = _thief()
	for i in 60:
		_tick()
	th.position = Level.center(Vector2i(14, 6))
	th.ice = 60
	th.ice_cd = 240
	th.iced_by = game.lives.find(cops[0])
	cops[0].position = Level.center(Vector2i(20, 6))
	cops[1].position = th.position + Vector2(18, 0)
	for i in Rush.GRAB + 4:
		_tick()
	var s := RushPvp.score(game.level, game.lives)
	ok(th.jailed and cops[1].nabbed == 1 and cops[0].assists == 1 and cops[0].nabbed == 0 and int(s[cops[1].player]) - int(s[cops[0].player]) == RushPvp.CATCH - RushPvp.ASSIST, "a freeze that helps a mate's catch counts")



func _standoff() -> void:
	_start(4)
	var lv: Level = game.level
	var c := _cop()
	var t := _thief()
	var van := Level.center(lv.exit_cells[1])
	for i in RushPvp.HEAD_START:
		_tick()
	t.position = van + Vector2(20, 0)
	c.position = Level.center(Vector2i(20, 6))
	_tick()
	ok(Rush.at_van(lv, t), "the van protects a thief")
	for i in RushPvp.LINGER:
		_tick()
	ok(not Rush.at_van(lv, t) and RushPvp.overstayed(t), "not forever: ten seconds")
	c.position = t.position + Vector2(18, 0)
	_tick()
	ok(t.grab_t > 0, "then a guard may come in and grab them")
	t.grab_t = 0
	c.ice = 0
	t.position = Level.center(Vector2i(20, 6))
	c.position = Vector2(174, 208)      # (the open passage above the kiosk)
	for i in 240:
		_tick()
	ok(t.van_t == 0, "away from it for a while: it protects again")
	for a in game.lives:      # (nobody in sight: waiting, not a chase)
		if a != c:
			a.position = Level.center(Vector2i(24, 2))
	for i in RushPvp.CAMP:
		t.safe = 9      # (no computer guard may take them meanwhile)
		_tick()
	ok(not t.jailed and t.grab_t == 0, "the thief is free to be caught")
	t.safe = 0
	t.position = c.position + Vector2(18, 0)
	_tick()
	_tick(Actor.NEUTRAL | Actor.THROW)
	ok(RushPvp.overstayed(c) and t.grab_t == 0 and c.wind == 0, "a guard who waits at the van catches nobody")
	c.van_t = 100
	for i in 60:
		t.safe = 9
		t.grab_t = 0
		t.position = c.position + Vector2(60, 0)
		_tick()
	ok(c.van_t == 100, "a thief in sight is a chase, not waiting: the clock stands still")
	c.ice = 0
	c.van_t = 0
	c.position = Vector2(146, 208)
	t.position = Vector2(104, 208)
	t.safe = 0
	t.van_t = 0
	t.ice = 80
	for i in 40:
		_tick(_walk(c, t.position))
	ok(t.grab_t > 0 or t.jailed, "a thief frozen just over the line can be fetched")
	t.grab_t = 0
	t.ice = 0
	t.jailed = false
	c.ice = 0
	c.van_t = RushPvp.CAMP + 60
	t.position = Level.center(Vector2i(24, 2))
	c.position = Level.center(Vector2i(20, 6))
	for i in 240:
		_tick()
	ok(not RushPvp.overstayed(c), "until they have gone looking")


func _shove() -> void:
	var lv := _start(2)
	var c := _cop()
	var t := _thief()
	for i in 60:
		_tick()
	t.position = Level.center(Vector2i(14, 6))
	c.position = t.position + Vector2(44, 0)
	_tick(Actor.NEUTRAL, _face(t, c.position, Actor.THROW))
	ok(c.down > 0 and t.shove_cd > 0, "a thief shoves the guard player to the floor")
	var at := c.position
	for i in 40:
		_tick(Actor.encode(1, 0, 0, false, false, false, true))
	ok(c.position == at, "down: he stays there")
	for i in 130:
		_tick()
	ok(c.down == 0 and c.safe > 0, "up again, safe for a moment")
	# nobody can touch a thief who just rewound, and that thief touches nobody
	c.safe = 0
	t.shove_cd = 0
	t.safe = 60
	c.position = t.position + Vector2(44, 0)
	_tick(Actor.NEUTRAL, _face(t, c.position, Actor.THROW))
	ok(c.down == 0, "a safe thief can't flatten a guard player")
	# he takes nothing
	c.position = Level.center(Vector2i(24, 13))
	for it in lv.items:
		if it["kind"] == "gem" and not it["gone"]:
			c.position = it["pos"]
			_tick(Actor.NEUTRAL | Actor.INTERACT)
			break
	ok(c.pocket.is_empty() and c.held == null and lv.interact_info(c).is_empty(), "guards take no loot")


func _places() -> void:
	var lv := _start(2)
	var c := _cop()
	c.position = Level.center(Vector2i(8, 7))
	for i in 240:
		_tick(Actor.encode(1, 0, Actor.yaw_to_q(PI), false, false, false, true))
	ok(not lv.exit_cells.any(func(e): return c.position.distance_to(Level.center(e)) < RushPvp.KEEP_OFF - 8.0), "guards stay away from the van")
	c.position = Level.center(Vector2i(24, 3))
	for i in 20:
		_tick(Actor.encode(1, 0, 0, false, false, false, true))
	ok(lv.doors.any(func(d): return d["open"] and d["chs"][0] == 1), "guards have the key to the vault")


func _clues() -> void:
	for power in ["sprinter", "sneak"]:
		var lv := _start(2, 0, power)
		var t := _thief()
		for i in 60:
			_tick(Actor.NEUTRAL, Actor.encode(1, 0, 0, false, false, false, true))
		var gem: Dictionary = lv.items.filter(func(i): return i["kind"] == "gem")[0]
		t.position = gem["pos"]
		_tick()
		_tick()
		ok(lv.rush_clues.size() == (1 if power == "sprinter" else 0), "%s takes a jewel: %d clue(s)" % [power, lv.rush_clues.size()])
		var n := lv.rush_clues.size()
		_tick(Actor.NEUTRAL, Actor.NEUTRAL | Actor.CRACK)
		ok(lv.rush_clues.size() == n + 1 and (lv.rush_clues[-1]["pts"] as PackedVector2Array).size() > 2, "a rewind leaves a trail")
		for i in RushPvp.CLUE + 2:
			_tick()
		ok(lv.rush_clues.is_empty(), "clues fade")


func _end() -> void:
	_start(4)
	var thieves: Array = game.lives.filter(func(a): return not a.cop)
	ok(thieves.size() == 2, "four players: two against two")
	Rush.jail(game.level, thieves[0])
	_tick()
	ok(game.state_name() == "PLAYING", "one of two in the cell: on it goes")
	Rush.jail(game.level, thieves[1])
	_tick()
	ok(game.state_name() == "PLAYING" and RushPvp.goal(game.lives) == 10, "both in the cell: not over, the guards need ten catches")
	# a guard who stays and looks at the cell: the lock goes four times slower
	var eye: Actor = _cop()
	var home: Vector2 = eye.position
	var cell: Vector2 = Rush.cell_at(game.level)
	var spot: Vector2 = cell
	for d in [Vector2(56, 0), Vector2(-56, 0), Vector2(0, 56), Vector2(0, -56)]:
		if game.level._reach(cell + d, cell):
			spot = cell + d
	eye.position = spot
	eye.facing = (cell - spot).normalized()
	ok(spot != cell and Rush.watched(game.level), "a guard at the cell watches it")
	eye.facing = -eye.facing
	ok(not Rush.watched(game.level), "...not with his back to it")
	var t0: int = thieves[0].jail_t
	for i in 120:
		eye.position = spot
		eye.facing = (cell - spot).normalized()
		_tick(_face(eye, cell), Actor.NEUTRAL | Actor.USE_HELD)
	var slow: int = thieves[0].jail_t - t0
	eye.position = home
	eye.prev_position = home
	ok(slow >= 28 and slow < 60, "picking while watched: %d ticks' worth in 120" % slow)
	for i in Rush.CELL_CREW - thieves[0].jail_t:
		_tick(Actor.NEUTRAL, Actor.NEUTRAL | Actor.USE_HELD)
	ok(not thieves[0].jailed and thieves[1].jailed, "a thief picks the lock from the inside")
	var cops: Array = game.lives.filter(func(a): return a.cop)
	var near := INF
	for c in cops:
		near = minf(near, thieves[0].position.distance_to(c.position))
	var spots := RushPvp.vents(game.level, Level.cell_of(game.level.spawns[thieves[0].player]))
	ok(spots.size() >= 5 and near > 6.0 * Level.TILE and Level.cell_of(thieves[0].position) in spots, "and crawls out of a vent far from the guards (%d px)" % near)
	ok(spots.all(func(c): return not game.level.blocks_box(Level.center(c))), "no vent is inside something")
	thieves[0].caught = 10 - thieves[1].caught
	_tick()
	ok(game.state_name() == "OUT_OF_TURNS", "the tenth catch: the guards win")
	_start(2)
	var c := _cop()
	c.nabbed = 2
	game.level.rush_by[_thief().tag] = 1200
	Rush.jail(game.level, _thief())
	_thief().caught = 5
	_tick()
	var m: Dictionary = game.rush_match
	ok(game.state_name() == "OUT_OF_TURNS" and int(m["total"][c.player]) > 1600 and int(m["total"][_thief().player]) == 1200, "the match's totals: %s" % str(m["total"]))
	ok(not RushPvp.final(m), "one more round")
	_start(2, 1)
	ok(int(game.rush_match["total"][c.player if is_instance_valid(c) else game.rush_match["order"][0]]) > 1600 and RushPvp.final(game.rush_match), "the totals go on into the last round")


func _bots() -> void:
	for crew in [2, 4]:
		var was := 0
		for turn in 2:
			var lv := _start(crew, 0, "magnet", false, 9)
			while game.state_name() == "PLAYING" and game.tick < 7200:
				game.sim_tick(game.lives.map(func(a): return Bot.cop(lv, a) if a.cop else Bot.bot(game, lv, a)))
			var h: int = game.world_hash()
			if turn == 0:
				print("%d players: %s after %d s, %s, caught %s, frozen %s" % [crew, game.state_name(), game.tick / 60, str(game.rush_match["total"]),
					str(game.lives.map(func(a): return a.caught)), str(game.lives.map(func(a): return a.hits))])
			else:
				ok(h == was, "%d players: the same inputs, the same round" % crew)
			was = h


## No chains: a rewind and a thaw both give a moment, and a new match starts at round 1.
func _breather() -> void:
	var lv := _start(2)
	var c := _cop()
	var t := _thief()
	c.position = Vector2(lv.w * 16, 8 * 32)
	for i in 60:
		_tick()
	Rush.rewind(lv, t)
	ok(t.safe == Rush.BACK_SAFE, "after a rewind no guard can grab you for a moment")
	t.safe = 0
	t.position = Level.center(Vector2i(16, 6))
	c.position = Level.center(Vector2i(13, 6))
	for i in 2:
		c.ice_cd = 0
		_tick(_face(c, t.position, Actor.THROW))
		for k in RushPvp.AIM + 2:
			_tick(_face(c, t.position))
		ok(c.hits == 1, "the first freeze takes" if i == 0 else "...and a thief who just thawed can't be frozen again")
		t.ice = 0
		c.position = Level.center(Vector2i(13, 6))
	game.run_cmd("level", Rush.JOB | ((5 | RushPvp.BIT | (1 << RushPvp.ROUND_SHIFT)) << 8))
	var sd: int = game.level_arg(Rush.JOB) >> 8
	ok(RushPvp.on(sd) and RushPvp.round_of(sd) == 0, "left in round 2: The Rush opens a new match")


## Six in a room: the Rush takes them all (two guard), a heist is refused.
func _six() -> void:
	game.net.host(24698)
	for s in range(1, 6):
		game.net.seat_peer[s] = 100 + s
	game.state = game.State.LOBBY
	ok(game.net.seats_open() == 6, "the lobby has six seats")
	var was: int = game.net.epoch
	game.net._issue("level", 1, game.net.epoch, false)
	ok(game.net.epoch == was and game.state == game.State.LOBBY and "Rush" in game.lobby_msg, "six can't start a heist, and the lobby says why")
	game.net.leave()
	game.lobby_msg = ""
	var lv := _start(6)
	ok(game.lives.size() == 6 and game.lives.filter(func(a): return a.cop).size() == 2, "six in the Rush: two guard")
	var spots := {}
	for a in game.lives.filter(func(x): return not x.cop):
		spots[a.position] = true
	ok(spots.size() == 4 and lv.spawns.has("F"), "...and everyone has their own place to start")
