extends SceneTree
## The Rush (rush.gd, docs/TAKE_IT_BACK.md), headless: the rewind takes you back 4 s and leaves your
## loot behind, 15 s apart; a guard puts you in the cell, a friend (or, alone, your own lock-picking)
## gets you out; the alarm rises with the loot and wakes guards; a round ends at the goal or with
## everyone locked up; the same inputs give the same round; it is paid once.
##   godot --headless --path . --script res://tests/rush_test.gd -- --no-save

const Bot := preload("res://tests/rush_bot.gd")
var fails := 0
var game


func ok(c: bool, what: String) -> void:
	print(("ok    " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	_main.call_deferred()


func _start(sd: int, power: String, crew := 1, building := 0, quiet := true) -> Level:
	game.set_players(crew)
	game.run_cmd("level", Rush.JOB | ((building << Rush.SEED_BITS | sd) << 8))
	game.rush_pick = power
	game.start_turn()
	if quiet:
		for g in game.level.guards:
			g["sleep_t"] = 99999
	return game.level


func _ticks(n: int, f := Actor.NEUTRAL) -> void:
	for i in n:
		if game.state_name() == "PLAYING":
			game.sim_tick(game.lives.map(func(_a): return f))


## Walks `a` to a cell, then stands there.
func _to(lv: Level, a: Actor, c: Vector2i, use := false) -> int:
	var at := Level.center(Bot._next(lv, Level.cell_of(a.position), c))
	var f := Actor.encode(1 if a.position.distance_to(at) > 6.0 else 0, 0, Actor.yaw_to_q((at - a.position).angle()), use and lv.tick % 10 == 0, false, false, true)
	return f | (Actor.USE_HELD if use else 0)


func _rewind() -> void:
	var lv := _start(3, "sneak")
	var me: Actor = game.lives[0]
	_ticks(20)
	game.sim_tick([Actor.NEUTRAL | Actor.CRACK])
	ok(me.back_cd == 0, "no rewind in the first half second")
	var was: Array = []
	for i in 400:
		game.sim_tick([_to(lv, me, Vector2i(20, 6))])
		was.append(me.position)
	var bar: Dictionary = lv.items.filter(func(it): return it["kind"] == "gold")[0]
	var gem: Dictionary = lv.items.filter(func(it): return it["kind"] == "gem" and not it["gone"])[0]
	me.pocket = [gem]
	gem["gone"] = true
	me.held = bar
	bar["carrier"] = me
	var from := me.position
	game.sim_tick([Actor.NEUTRAL | Actor.CRACK])
	var to: Vector2 = was[was.size() - Rush.BACK]
	ok(me.position.distance_to(to) < 4.0 and from.distance_to(to) > 100.0, "the rewind takes you to where you were 4 s ago (%d px back)" % from.distance_to(me.position))
	ok(me.held == null and me.pocket.is_empty() and (bar["pos"] as Vector2).distance_to(from) < 40.0 and not gem["gone"], "your loot stays where you were")
	var at := me.position
	_ticks(Rush.BACK_CD - 2, Actor.NEUTRAL | Actor.CRACK)
	ok(me.position.distance_to(at) < 1.0 and me.back_cd > 0, "no second one before 15 s are over")
	_ticks(3)
	ok(Rush.can_rewind(me), "then it is ready again")


func _cell() -> void:
	# alone: your own lock-picking, the third time is the last
	var lv := _start(3, "sprinter")
	var me: Actor = game.lives[0]
	_ticks(60)
	for n in 3:
		Rush.jail(lv, me)
		_ticks(10, Actor.encode(1, 0, 0, false, false, false))
		if n < 2:
			ok(me.jailed and me.position.distance_to(Rush.cell_at(lv)) < 12.0, "in the cell you stay put")
			game.sim_tick([Actor.NEUTRAL | Actor.CRACK])
			ok(me.jailed and me.back_cd == 0, "no rewind out of the cell")
			_ticks(Rush.CELL_SELF + 2, Actor.NEUTRAL | Actor.USE_HELD)
			ok(not me.jailed and me.safe > 0 and me.position.distance_to(lv.spawns["A"]) < 1.0, "alone you pick its lock in %d s" % (Rush.CELL_SELF / 60))
	ok(game.state_name() == "OUT_OF_TURNS", "caught three times alone: the round is over")
	# a crew: a friend holds E; everyone inside at once is the end
	lv = _start(3, "sprinter", 3)
	var a: Actor = game.lives[0]
	var b: Actor = game.lives[1]
	_ticks(30)
	Rush.jail(lv, a)
	for i in Rush.CELL_CREW - 10:
		game.sim_tick([Actor.NEUTRAL | Actor.USE_HELD, Actor.NEUTRAL, Actor.NEUTRAL])
	ok(a.jailed and Rush.CELL_CREW == 600, "with others the lock takes 10 s")
	for i in 12:
		game.sim_tick([Actor.NEUTRAL | Actor.USE_HELD, Actor.NEUTRAL, Actor.NEUTRAL])
	ok(not a.jailed and RushPvp.van_dist(lv, a.position) < RushPvp.KEEP_OFF, "in a crew too: out at the van")
	Rush.jail(lv, a)
	b.position = Rush.cell_at(lv) + Vector2(0, 40)
	for i in Rush.CELL_CREW / (1 + Rush.CELL_HELP) + 2:
		game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL | Actor.USE_HELD, Actor.NEUTRAL])
	ok(not a.jailed, "a friend at the cell makes it four times as quick")
	Rush.jail(lv, a)
	Rush.jail(lv, b)
	_ticks(2)
	ok(game.state_name() == "PLAYING", "one of three is still out: the round goes on")
	Rush.jail(lv, game.lives[2])
	_ticks(2)
	ok(game.state_name() == "OUT_OF_TURNS", "everyone in the cell: the guards win")


## A guard's hold: 0.75 s in which a rewind or a friend's shove gets you out.
func _grab() -> void:
	for how in ["nothing", "rewind", "friend"]:
		var lv := _start(3, "sprinter", 2 if how == "friend" else 1)
		var me: Actor = game.lives[0]
		var g: Dictionary = lv.guards[0]
		_ticks(300)
		me.position = Level.center(Vector2i(12, 7))
		g["pos"] = me.position + Vector2(30, 0)
		g["dir"] = Vector2.LEFT
		g["sleep_t"] = 0
		var n := 0
		while me.grab_t == 0 and n < 60:
			_ticks(1)
			n += 1
		ok(me.grab_t > 0 and not me.jailed, "a guard grabs first (%s)" % how)
		if how == "rewind":
			_ticks(1, Actor.NEUTRAL | Actor.CRACK)
		elif how == "friend":
			var b: Actor = game.lives[1]
			b.position = g["pos"] + Vector2(40, 0)
			game.sim_tick([Actor.NEUTRAL, Actor.encode(0, 0, Actor.yaw_to_q(PI), false, true, false)])
		_ticks(Rush.GRAB + 2)
		ok(me.jailed == (how == "nothing"), "%s: %s" % [how, "the cell" if me.jailed else "free"])


func _alarm() -> void:
	var lv := _start(3, "sneak", 1, 0, false)
	ok(Rush.level_of(lv) == 1 and lv.guards.filter(func(g): return g["sleep_t"] > 0).size() == 2, "two guards nap while it is quiet")
	Rush._heat(lv, Rush.HEAT * 2)
	ok(Rush.level_of(lv) == 3 and lv.guards.filter(func(g): return g["sleep_t"] > 0).size() == 1, "one wakes up at alarm level 3")
	Rush._heat(lv, 999)
	ok(Rush.level_of(lv) == 5 and lv.guards.all(func(g): return g["sleep_t"] == 0), "the other at level 5, the highest")
	# a plate keeps its door open long enough to go through alone
	for b in 3:
		lv = _start(4, "sprinter", 1, b)
		var me: Actor = game.lives[0]
		var plates: Array = lv.plates.duplicate()
		plates.sort_custom(func(p, q): return p["ch"] < q["ch"])
		for p in plates:
			var t := 0
			while me.cell() != p["cell"] and t < 2400 and game.state_name() == "PLAYING":
				game.sim_tick([_to(lv, me, p["cell"])])
				t += 1
			_ticks(5)
			ok(lv.latched.get(p["ch"], false), "%s: the plate opens %s" % [lv.def["name"], lv.def["opens"][p["ch"]]])
			var door: Dictionary = lv.doors.filter(func(d): return p["ch"] in d["chs"])[0]
			var past: Vector2i = door["cell"] + Vector2i(1, 0)
			t = 0
			while me.cell() != past and t < 1300:
				game.sim_tick([_to(lv, me, past)])
				t += 1
			ok(me.cell() == past, "%s: one body gets from the plate through the door (%.1f s)" % [lv.def["name"], t / 60.0])
			_ticks(int(lv.def["hold"]) + 60)
			ok(not lv.latched.get(p["ch"], false), "%s: and it shuts again" % lv.def["name"])
			if p != plates.back():      # (on to the next plate: it is in the room behind)
				lv.rush_open[p["ch"]] = lv.tick + 600


func _rounds() -> void:
	var hs: Array = []
	for n in 2:
		var lv := _start(2, "cracker", 1, 0, false)
		var h := 0
		while game.state_name() == "PLAYING" and lv.tick < 9000:
			var f: int = Bot.bot(game, lv, game.lives[0])
			if lv.tick % 120 == 0:
				h = hash([h, game.world_hash()])
			game.sim_tick([f])
		hs.append([h, lv.haul, lv.tick])
	ok(hs[0] == hs[1], "the same inputs play out the same twice: %s" % [hs[0]])
	# paid once, a best haul kept, leaving files no abandoned heist
	var pr = game.prog
	pr.reset_state()
	var lv := _start(5, "magnet")
	lv.haul = 4990
	_ticks(3)
	lv.haul = 5100
	_ticks(3)
	ok(game.state_name() == "WON", "the goal wins the round")
	var paid: Dictionary = game.rush_ui.paid
	ok(pr.crew_fund == pr.START_FUND + paid["fund"] and paid["fund"] > 0 and pr.rep == paid["rep"], "it pays the hideout: %s" % paid)
	ok(pr.rush_best.get("0|1", 0) == 5100, "the best haul is kept")
	var fund: int = pr.crew_fund
	_start(6, "magnet")
	ok(pr.crew_fund == fund and pr.history.is_empty(), "leaving a Rush files no abandoned heist")


func _main() -> void:
	game = load("res://scripts/game.gd").new()
	game.test_mode = true
	root.add_child(game)
	await process_frame
	game.prog.persist = false
	_rewind()
	_cell()
	_grab()
	_alarm()
	_rounds()
	print("rush_test: %d failures" % fails)
	quit(1 if fails else 0)
