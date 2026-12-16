extends RefCounted
## Unlock devices (docs/DEVICES.md), called from tests/run_tests.gd: per device its logic,
## echo replay, determinism and edge cases (rewind mid-use, two players at once, cuffed),
## each in a small test room, plus the generator spec loader and the solver helper.

var t          # the run_tests.gd SceneTree (game, _ok, _room, _put, _ticks, V)
var game
var N := Actor.NEUTRAL
var H := Actor.NEUTRAL | Actor.USE_HELD
var E := Actor.encode(0, 0, 0, true, false, false)


func V(x: int, y: int) -> Vector2i:
	return Vector2i(x, y)


static func base(name: String, rows: Array, legend: Dictionary, extra := {}) -> Dictionary:
	var d := {"name": name, "hint": "", "goal": "", "theme": "bank", "loop_seconds": 30, "police_seconds": 20,
		"max_loops": 4, "par": 2, "par_solo": 3, "map": rows, "legend": legend, "guards": [], "cameras": []}
	for k in extra:
		d[k] = extra[k]
	return d


## Emitter e shoots north; spring mirror m turns it east along row 4; fixed mirror n sends it
## south into the receiver R in the wall, which holds door D open.
static func mirror_room() -> Dictionary:
	return base("T. Mirror room", [
		"##############",
		"#1...........#",
		"#2...........#",
		"#............#",
		"#.m........n.#",
		"#............#",
		"#.e..........#",
		"######D####R##",
		"#............#",
		"#...........X#",
		"##############",
	], {"e": {"type": "emitter", "dir": "N"}, "m": {"type": "mirror", "rest": "\\", "held": "/"},
		"n": {"type": "mirror", "rest": "\\", "held": "/", "spring": false},
		"R": {"type": "receiver", "ch": 1}, "D": {"type": "door", "ch": 1}})


static func twin_room() -> Dictionary:
	return base("T. Twin room", [
		"######a#b#####",
		"#1...........#",
		"#2...........#",
		"#............#",
		"######D#######",
		"#...........X#",
		"##############",
	], {"a": {"type": "twin", "ch": 1, "window": 0.75}, "b": {"type": "twin", "ch": 1, "window": 0.75},
		"D": {"type": "door", "ch": 1}})


static func card_room() -> Dictionary:
	return base("T. Keycard room", [
		"################",
		"#1.............#",
		"#2.............#",
		"#..............#",
		"#..............#",
		"##r#######D#####",
		"#.............X#",
		"################",
	], {"r": {"type": "reader", "ch": 1, "seconds": 3.0, "guard": 0, "valid": 10.0, "lift": 0.5},
		"D": {"type": "door", "ch": 1}},
		{"guards": [{"path": [[3, 3], [12, 3]], "speed": 1.0, "range": 3.0, "fov": 60.0}]})


static func tape_room() -> Dictionary:
	return base("T. Tape room", [
		"##############",
		"#1...........#",
		"t2...........#",
		"#............#",
		"#............#",
		"#...........X#",
		"##############",
	], {"t": {"type": "tape", "ch": 1, "hack": 2.0, "loop": 5.0}},
		{"cameras": [{"cell": [12, 1], "from": 90.0, "to": 180.0, "period": 4.0, "range": 6.0, "fov": 50.0, "ch": 1}]})


static func fuse_room() -> Dictionary:
	return base("T. Breaker room", [
		"####fff###M###",
		"#1...........#",
		"#2...........#",
		"#............#",
		"######=#######",
		"#...........X#",
		"##############",
	], {"f": {"type": "fuse", "group": "b1", "ch": 1, "cut": 4.0}, "M": {"type": "fusemap", "group": "b1"},
		"=": {"type": "laser", "ch": 1}})


static func relay_room() -> Dictionary:
	return base("T. Relay room", [
		"#1#####################",
		"a.....................b",
		"#2....................#",
		"##########D############",
		"#....................X#",
		"#######################",
	], {"a": {"type": "relay", "ch": 1, "order": 1, "gap": 1.0}, "b": {"type": "relay", "ch": 1, "order": 2, "gap": 1.0},
		"D": {"type": "door", "ch": 1}})


static func radio_room() -> Dictionary:
	return base("T. Radio room", [
		"######################",
		"#1...................#",
		"#2...................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"##########o###########",
	], {"o": {"type": "radio", "range": 9.0, "play": 12.0}},
		{"guards": [{"post": [17, 2], "face": 0.0, "range": 3.0, "fov": 60.0, "smart": true, "hear": 5.0}]})


func run(tests) -> void:
	t = tests
	game = t.game
	_mirror()
	_twin()
	_card()
	_tape()
	_fuse()
	_relay()
	_radio()
	_specs()
	_determinism()


func _door(c: Vector2i) -> bool:
	return game.level._door_at[c]["open"]


func _next_loop() -> void:
	game._end_loop()
	game.start_turn()


# ---------------------------------------------------------------- mirror relay

func _mirror() -> void:
	var D := V(6, 7)
	t._room(mirror_room(), 2)
	var a: Actor = game.lives[0]
	var b: Actor = game.lives[1]
	t._put(a, V(1, 1))
	t._put(b, V(1, 2))
	t._ticks(3, func(_t): return [N, N])
	var beam: Dictionary = game.level.dev.beams[0]
	t._ok("mirror: at rest the beam goes nowhere, the door stays shut", not _door(D) and beam["stop"] == "wall"
		and (beam["cells"] as Array).size() == 3, str(beam["cells"]))
	t._put(a, V(2, 3))    # north of the spring mirror: off the beam
	t._ticks(3, func(_t): return [H, N])
	t._ok("mirror: hold E by the spring mirror: the beam runs to the receiver, the door opens",
		_door(D) and game.level.dev.beams[0]["stop"] == "receiver" and game.level.dev.receivers[0]["lit"])
	t._put(b, V(6, 4))
	t._ticks(2, func(_t): return [H, N])
	t._ok("mirror: a body in the beam blocks it (door shuts)", not _door(D) and game.level.dev.beams[0]["stop"] == "body")
	t._put(b, V(6, 5))
	t._ticks(2, func(_t): return [H, N])
	t._ok("mirror: step out of it and the light comes back", _door(D))
	t._ticks(2, func(_t): return [N, N])
	t._ok("mirror: let go and it springs back", not _door(D) and not game.level.dev.mirrors[0]["turned"])
	# a fixed (non-spring) mirror turns with a press and stays turned
	t._put(b, V(11, 3))
	t._ticks(1, func(_t): return [H, E])
	t._ticks(1, func(_t): return [H, N])
	t._ok("mirror: a non-spring mirror flips on a press (and stays): the beam is sent away", not _door(D)
		and game.level.dev.mirrors[1]["flip"])
	t._put(b, V(12, 3))
	t._ticks(1, func(_t): return [H, E])
	t._ticks(1, func(_t): return [H, N])
	t._ok("mirror: press again to flip it back", _door(D))
	# cuffed: no hands
	game.level.cuff(a, "the test")
	t._ticks(2, func(_t): return [H, N])
	t._ok("mirror: a cuffed crewmate can't hold it", not _door(D))
	# echo: hold it in loop 1, your ghost holds it in loop 2 at the same ticks
	t._room(mirror_room(), 1)
	t._put(game.lives[0], V(2, 3))
	var opened: Array = []
	t._ticks(200, func(tk):
		if _door(D): opened.append(tk)
		return [H if tk >= 60 and tk < 140 else N])
	_next_loop()
	t._put(game.ghosts[0], V(2, 3))
	t._put(game.lives[0], V(8, 8))
	var opened2: Array = []
	t._ticks(200, func(tk):
		if _door(D): opened2.append(tk)
		return [N])
	t._ok("mirror: your echo holds the mirror at the same moments next loop", opened.size() > 60 and opened == opened2,
		"(%d / %d ticks open)" % [opened.size(), opened2.size()])
	# rewind mid-use: the loop ends while it's held; next loop starts at rest
	t._room(mirror_room(), 1)
	t._put(game.lives[0], V(2, 3))
	t._ticks(30, func(_t): return [H])
	game._end_loop()
	game.start_turn()
	t._ok("mirror: rewound mid-hold, the next loop starts with the mirror at rest", not game.level.dev.mirrors[0]["turned"]
		and not game.level.dev.receivers[0]["lit"])


# ---------------------------------------------------------------- twin palm scanners

func _twin() -> void:
	var D := V(6, 4)
	t._room(twin_room(), 2)
	t._put(game.lives[0], V(6, 1))
	t._put(game.lives[1], V(8, 1))
	t._ticks(1, func(_t): return [E, E])
	t._ticks(3, func(_t): return [N, N])
	t._ok("twin: two different people at once don't open it (one print, two hands)", not _door(D))
	t._room(twin_room(), 1)
	var a: Actor = game.lives[0]
	t._put(a, V(6, 1))
	t._ticks(1, func(_t): return [E])
	t._put(a, V(8, 1))
	t._ticks(1, func(_t): return [E])
	t._ticks(3, func(_t): return [N])
	t._ok("twin: one body palming both (even within the window) doesn't count", not _door(D))
	# you and your echo
	t._room(twin_room(), 1)
	t._put(game.lives[0], V(6, 1))
	t._ticks(90, func(tk): return [E if tk == 60 else N])
	t._ok("twin: alone it stays shut", not _door(D))
	_next_loop()
	t._put(game.ghosts[0], V(6, 1))
	t._put(game.lives[0], V(8, 1))
	t._ticks(90, func(tk): return [E if tk == 70 else N])
	t._ok("twin: you and your echo palm both within the window: it latches open", _door(D) and game.level.latched.has(1))
	t._room(twin_room(), 1)
	t._put(game.lives[0], V(6, 1))
	t._ticks(90, func(tk): return [E if tk == 20 else N])
	_next_loop()
	t._put(game.ghosts[0], V(6, 1))
	t._put(game.lives[0], V(8, 1))
	t._ticks(120, func(tk): return [E if tk == 90 else N])
	t._ok("twin: too far apart in time (> window) does nothing", not _door(D))
	# crew: B's echo and A live are different prints; B's echo and B live match
	t._room(twin_room(), 2)
	t._put(game.lives[1], V(6, 1))
	t._ticks(40, func(tk): return [N, E if tk == 30 else N])
	_next_loop()
	t._put(game.ghosts[1], V(6, 1))
	t._put(game.lives[0], V(8, 1))
	t._put(game.lives[1], V(10, 2))
	t._ticks(40, func(tk): return [E if tk == 30 else N, N])
	var wrong: bool = _door(D)
	t._room(twin_room(), 2)
	t._put(game.lives[1], V(6, 1))
	t._ticks(40, func(tk): return [N, E if tk == 30 else N])
	_next_loop()
	t._put(game.ghosts[1], V(6, 1))
	t._put(game.lives[1], V(8, 1))
	t._put(game.lives[0], V(10, 2))
	t._ticks(40, func(tk): return [N, E if tk == 30 else N])
	t._ok("twin: crew: A live + B's echo is refused, B live + B's echo opens it", not wrong and _door(D))
	t._room(twin_room(), 1)
	t._put(game.lives[0], V(6, 1))
	game.level.cuff(game.lives[0], "the test")
	t._ticks(3, func(_t): return [E])
	t._ok("twin: cuffed hands don't scan", int(game.level.dev.twins[0]["last"]) < 0)


# ---------------------------------------------------------------- keycard pickpocket

func _card() -> void:
	var D := V(10, 5)
	t._room(card_room(), 1)
	var lv: Level = game.level
	var card: Dictionary = lv.dev.cards[0]
	var g: Dictionary = lv.guards[0]
	t._ok("keycard: the guard carries one (it follows him, nobody can just grab it)", card["guard"] == 0
		and lv._item_near(game.lives[0]) == null)
	# wait until he walks east, then stalk him from behind (west of him)
	t._ticks(30, func(_t): return [N])
	var a: Actor = game.lives[0]
	var got := [-1]
	var behind := func(_tk):
		var gp: Vector2 = g["pos"] - (g["dir"] as Vector2) * 24.0
		a.position = gp
		a.prev_position = gp
		if a.held != null and got[0] < 0:
			got[0] = game.tick
		return [H]
	t._ticks(40, behind)
	t._ok("keycard: hold E right behind him for 0.5 s: the card is yours", a.held == card and card["guard"] == -1
		and not a.cuffed, "(after %d ticks)" % (got[0] - 30))
	t._put(a, V(2, 4))
	t._ticks(1, func(_t): return [E])
	t._ticks(2, func(_t): return [N])
	t._ok("keycard: swipe it at the reader: the door opens", _door(D))
	t._ticks(200, func(_t): return [N])
	t._ok("keycard: ...for 'seconds' (3 s), then shuts", not _door(D))
	t._ticks(60 * 7, func(_t): return [N])
	t._ticks(1, func(_t): return [E])
	t._ticks(2, func(_t): return [N])
	t._ok("keycard: after 'valid' s security has cancelled it: refused", not _door(D) and not lv.dev.card_live(card))
	# from the front he sees you (and no card)
	t._room(card_room(), 1)
	lv = game.level
	g = lv.guards[0]
	a = game.lives[0]
	t._ticks(30, func(_t): return [N])
	t._ticks(40, func(_t):
		var gp: Vector2 = g["pos"] + (g["dir"] as Vector2) * 24.0
		a.position = gp
		a.prev_position = gp
		return [H])
	t._ok("keycard: from in front of him: no card, and he cuffs you", a.held == null and a.cuffed)
	# echo: lift in loop 1, the echo lifts it at the same tick in loop 2 (and swipes)
	t._room(card_room(), 2)
	var plan := [{"lift": 0}, {"go": V(2, 4)}, {"use": 1}]
	var opened: Array = []
	t._play_probe([plan, []], func(): if _door(D): opened.append(game.tick), 60 * 12)
	_next_loop()
	var opened2: Array = []
	t._play_probe([[], []], func(): if _door(D): opened2.append(game.tick), 60 * 12)
	t._ok("keycard: the bot lifts and swipes; its echo does the same at the same ticks next loop",
		opened.size() > 100 and opened == opened2, "(%d / %d ticks)" % [opened.size(), opened2.size()])
	t._ok("keycard: the card can be handed on and thrown like any light item", Level.LIGHT_ITEMS.has("card")
		and not Level.ITEMS["card"]["valuable"])


# ---------------------------------------------------------------- tape loop

func _tape() -> void:
	t._room(tape_room(), 2)
	var cam: Dictionary = game.level.cams[0]
	t._put(game.lives[0], V(1, 2))
	t._ticks(60, func(_t): return [H, N])
	game.sim_tick([N, N])
	t._ok("tape: let go before the hack is done: nothing", cam["on"] and game.level.dev.tapes[0]["progress"] == 0)
	t._ticks(121, func(_t): return [H, N])
	t._ok("tape: hold E for 'hack' (2 s): the camera loops old footage (off)", not cam["on"])
	t._ticks(60 * 4, func(_t): return [N, N])
	t._ok("tape: still looping a few seconds later", not cam["on"])
	t._ticks(60 * 2, func(_t): return [N, N])
	t._ok("tape: ...and live again after 'loop' (5 s)", cam["on"])
	# two at once count once
	t._put(game.lives[1], V(1, 1))
	t._ticks(60, func(_t): return [H, H])
	t._ok("tape: two people holding hack no faster", game.level.dev.tapes[0]["progress"] == 60)
	# chain: echo hacks at 0 s, you re-hack as its window ends
	t._room(tape_room(), 1)
	t._put(game.lives[0], V(1, 2))
	t._ticks(130, func(tk): return [H if tk < 125 else N])
	_next_loop()
	t._put(game.ghosts[0], V(1, 2))
	t._put(game.lives[0], V(1, 3))
	var off := [0]
	t._ticks(60 * 12, func(tk):
		if not game.level.cams[0]["on"]: off[0] += 1
		return [H if tk >= 300 and tk < 425 else N])
	t._ok("tape: echo hacks first, you re-hack as it runs out: one long window", off[0] >= 60 * 9,
		"(%.1f s off)" % (off[0] / 60.0))
	game.level.cuff(game.lives[0], "the test")
	game.level.dev.tapes[0]["progress"] = 0
	t._ticks(30, func(_t): return [H])
	t._ok("tape: cuffed: no hacking", game.level.dev.tapes[0]["progress"] == 0 or game.ghosts[0].use_held)


# ---------------------------------------------------------------- breaker panel

func _fuse() -> void:
	t._room(fuse_room(), 1)
	var dv: Devices = game.level.dev
	var want: Array = dv.fuses.map(func(f): return f["want"])
	t._ok("breaker: the seeded pattern never asks for all fuses down", want.has(true), str(want))
	var a: Actor = game.lives[0]
	# flip a wrong one first (if any fuse is meant to stay down)
	var wrong := -1
	for i in dv.fuses.size():
		if not dv.fuses[i]["want"]:
			wrong = i
	if wrong >= 0:
		t._put(a, dv.fuses[wrong]["cell"] + Vector2i(0, 1))
		t._ticks(1, func(_t): return [E])
	var laser: Dictionary = game.level.lasers[0]
	for f in dv.fuses:
		if f["want"]:
			t._put(a, f["cell"] + Vector2i(0, 1))
			t._ticks(2, func(_t): return [E if _t % 2 == 0 else N])
	t._ok("breaker: a wrong fuse up blocks it", wrong < 0 or laser["active"])
	if wrong >= 0:
		t._put(a, dv.fuses[wrong]["cell"] + Vector2i(0, 1))
		t._ticks(2, func(_t): return [E if _t % 2 == 0 else N])
	t._ticks(1, func(_t): return [N])
	t._ok("breaker: exactly the right fuses up: power cut, the laser drops, fuses fall back down", not laser["active"]
		and dv.fuses.all(func(f): return not f["up"]) and dv.breakers["b1"]["trips"] == 1)
	t._ticks(60 * 4, func(_t): return [N])
	t._ok("breaker: power back after 'cut' (4 s)", laser["active"])
	# echo: the flips replay, so the cut happens at the same moment next loop
	t._room(fuse_room(), 1)
	dv = game.level.dev
	var plan: Array = []
	for f in dv.fuses:
		if f["want"]:
			plan += [{"go": f["cell"] + Vector2i(0, 1)}, {"use": 1}]
	var cut1 := [-1]
	t._play_probe([plan], func(): if cut1[0] < 0 and not game.level.lasers[0]["active"]: cut1[0] = game.tick, 60 * 8)
	_next_loop()
	var cut2 := [-1]
	t._play_probe([[]], func(): if cut2[0] < 0 and not game.level.lasers[0]["active"]: cut2[0] = game.tick, 60 * 8)
	t._ok("breaker: your echo trips it at the same tick next loop", cut1[0] > 0 and cut1[0] == cut2[0], "(%d / %d)" % [cut1[0], cut2[0]])
	# a different seed, a different pattern (the fuse map is the only way to know)
	var pats := {}
	for sd in [1, 2, 3, 4, 5, 6, 7, 8]:
		game.level_seed = sd
		t._room(fuse_room(), 1)
		pats[str(game.level.dev.fuses.map(func(f): return f["want"]))] = true
	game.level_seed = 0
	t._ok("breaker: the pattern changes with the attempt seed", pats.size() > 2, str(pats.keys()))


# ---------------------------------------------------------------- relay chain

func _relay() -> void:
	var D := V(10, 3)
	t._room(relay_room(), 2)
	t._put(game.lives[0], V(1, 1))
	t._put(game.lives[1], V(21, 1))
	t._ticks(1, func(_t): return [N, E])
	t._ticks(30, func(tk): return [E if tk == 10 else N, N])
	t._ok("relay: out of order (2 then 1) does nothing", not _door(D))
	t._ticks(30, func(tk): return [N, E if tk == 35 else N])
	t._ok("relay: 1 then 2 within the gap: it latches", _door(D) and game.level.latched.has(1))
	t._room(relay_room(), 2)
	t._put(game.lives[0], V(1, 1))
	t._put(game.lives[1], V(21, 1))
	t._ticks(100, func(tk): return [E if tk == 0 else N, E if tk == 80 else N])
	t._ok("relay: too slow (> gap) and the chain goes dark", not _door(D) and game.level.dev.chains[1]["stage"] == 0)
	t._room(relay_room(), 1)
	t._put(game.lives[0], V(1, 1))
	t._ticks(100, func(tk): return [E if tk == 50 else N])
	_next_loop()
	t._put(game.ghosts[0], V(1, 1))
	t._put(game.lives[0], V(21, 1))
	t._ticks(100, func(tk): return [E if tk == 80 else N])
	t._ok("relay: your echo presses 1, you press 2 in time", _door(D))
	t._room(relay_room(), 1)
	var dist: float = Level.center(V(1, 1)).distance_to(Level.center(V(21, 1)))
	t._ok("relay: the switches are further apart than one sprint inside the gap", dist / (Actor.RUN * 60.0) > 1.0,
		"(%.1f s sprint, gap 1 s)" % (dist / (Actor.RUN * 60.0)))
	t._room(relay_room(), 2)
	t._put(game.lives[0], V(1, 1))
	t._put(game.lives[1], V(1, 2))
	t._ticks(1, func(_t): return [E, E])
	t._ok("relay: two pressing the same switch on one tick: one press", game.level.dev.chains[1]["stage"] == 1)


# ---------------------------------------------------------------- radio lure

func _radio() -> void:
	t._room(radio_room(), 1)
	var g: Dictionary = game.level.guards[0]
	var r: Dictionary = game.level.dev.radios[0]
	t._put(game.lives[0], V(10, 7))
	var states := {}
	var near := [99.0]
	var trace: Array = []
	t._ticks(60 * 18, func(tk):
		states[Level.G_NAMES[g["state"]]] = true
		near[0] = minf(near[0], (g["pos"] as Vector2).distance_to(Level.center(V(10, 7))))
		trace.append(Vector2i(g["pos"] * 8.0))
		return [E if tk == 10 else N] if tk < 12 else [Actor.encode(-1, 0, 0, false, false, false) if tk < 60 else N])
	t._ok("radio: switched on, the smart guard walks over, looks, switches it off and goes back",
		states.has("investigate") and states.has("look") and states.has("return") and not r["on"] and near[0] < 2.0 * 32.0
		and g["state"] == Level.G_PATROL, "(%s, came within %.1f tiles, on %s, now %s)" % [str(states.keys()), near[0] / 32.0, r["on"], Level.G_NAMES[g["state"]]])
	_next_loop()
	t._put(game.ghosts[0], V(10, 7))
	var trace2: Array = []
	t._ticks(60 * 18, func(_t):
		trace2.append(Vector2i(g["pos"] * 8.0))
		return [N])
	t._ok("radio: your echo switches it on at the same moment: a scheduled distraction", trace == trace2)
	t._room(radio_room(), 1, {"guards": [{"post": [17, 2], "face": 0.0, "range": 3.0, "fov": 60.0, "smart": false}]})
	t._put(game.lives[0], V(10, 7))
	var calm := [true]
	t._ticks(60 * 5, func(tk):
		calm[0] = calm[0] and game.level.guards[0]["state"] == Level.G_PATROL
		return [E if tk == 1 else N])
	t._ok("radio: a plain guard keeps to his post", calm[0])
	t._ticks(60 * 12, func(_t): return [N])
	t._ok("radio: the song ends after 'play' s if nobody comes", not game.level.dev.radios[0]["on"])


# ---------------------------------------------------------------- generator contract

func _specs() -> void:
	# the mirror room, but with its devices given as generator specs instead of legend chars
	var d := mirror_room()
	var rows: Array = d["map"].duplicate()
	for y in rows.size():
		rows[y] = String(rows[y]).replace("e", ".").replace("m", ".").replace("n", ".").replace("R", "#")
	d["map"] = rows
	d["legend"] = {"D": {"type": "door", "ch": 1}}
	d["devices"] = [
		{"kind": "emitter", "cells": [[2, 6]], "params": {"dir": "N"}},
		{"kind": "mirror", "cells": [[2, 4]], "params": {"rest": "\\", "held": "/"}},
		{"kind": "mirror", "cells": [[11, 4]], "params": {"rest": "\\", "spring": false}},
		{"kind": "receiver", "cells": [[11, 7]], "links": [1]},
	]
	t._room(d, 1)
	var dv: Devices = game.level.dev
	t._ok("specs: a generator's device specs load like legend chars", dv.emitters.size() == 1 and dv.mirrors.size() == 2
		and dv.receivers.size() == 1 and game.level.mounted.has(V(11, 7)))
	var plan := Devices.plan_for({"kind": "mirror", "cells": [[2, 4]], "params": {}}, game.level)
	var stand: Vector2i = plan["roles"][0][0]["go"]
	t._ok("solver: plan_for(mirror) stands off the beam", plan["hands"] == 1 and not dv.static_beam(true).has(stand)
		and not dv.static_beam(false).has(stand), str(stand))
	t._play_probe([plan["roles"][0]], func(): pass, 60 * 3)
	t._ok("solver: following plan_for(mirror) opens the door", _door(V(6, 7)))
	var tw := Devices.plan_for({"kind": "twin", "cells": [[6, 0], [8, 0]], "params": {"at": 2.0}}, null)
	t._ok("solver: plan_for(twin) asks for one player twice", tw["same_player"] and tw["hands"] == 2)
	t._room(fuse_room(), 1)
	var fp := Devices.plan_for({"kind": "fuse", "cells": [[4, 0], [5, 0], [6, 0]]}, game.level)
	t._play_probe([fp["roles"][0]], func(): pass, 60 * 6)
	t._ok("solver: following plan_for(fuse) trips the breaker", game.level.dev.breakers["b1"]["trips"] == 1)
	for k in Devices.KINDS:
		var p := Devices.plan_for({"kind": k, "cells": [[1, 1]]}, null)
		if not (p.has("hands") and p.has("roles")):
			t._ok("solver: plan_for(%s) answers" % k, false)


# ---------------------------------------------------------------- determinism

func _determinism() -> void:
	var rooms := [mirror_room(), card_room(), tape_room(), fuse_room(), relay_room(), radio_room(), twin_room()]
	var all_same := true
	for room in rooms:
		var runs: Array = []
		for r in 2:
			t._room(room, 2)
			var hs: Array = []
			var seed := 0
			for loop in 2:
				var plans := [_noise_plan(seed), _noise_plan(seed + 7)] if loop == 0 else [[], _noise_plan(seed + 3)]
				t._play_probe(plans, func(): hs.append(game.world_hash()), 60 * 6)
				if loop == 0:
					_next_loop()
			runs.append(hs)
		all_same = all_same and runs[0] == runs[1]
	t._ok("devices: every test room twice from the same inputs, identical world hash every tick", all_same)


## A scripted wander with presses and holds, the same every time.
func _noise_plan(s: int) -> Array:
	var out: Array = []
	for i in 6:
		var h := Level.h3(s, "wander", i)
		out.append(Vector2i(1 + h % 10, 1 + (h >> 5) % 3))
		out.append({"use": 1} if (h >> 9) & 1 else {"hold": (h >> 10) & 1 == 1})
	return out
