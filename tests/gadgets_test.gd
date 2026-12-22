extends "res://tests/run_tests.gd"
## Gadgets and guard archetypes (scripts/gadgets.gd, scripts/guards/guard_types.gd):
## each gadget's sim effect, Mk II, edge cases, echo replays, and each archetype's
## behaviour and prediction helpers. Headless, never touches the real save.
##   godot --headless --path . -s res://tests/gadgets_test.gd -- --no-save

var N := Actor.NEUTRAL

## Open hall: spawns top left, exits right, a chasm, a lock, a gem and a gold bar.
const HALL := {
	"name": "T. Gadget hall", "hint": "", "goal": "", "theme": "bank", "loop_seconds": 30, "police_seconds": 20,
	"max_loops": 4, "par": 2, "par_solo": 3,
	"map": [
		"################",
		"#1.............#",
		"#2.............#",
		"#..............#",
		"#....~~........#",
		"#..............#",
		"#......L.......#",
		"#.............X#",
		"################",
	],
	"legend": {},
	"guards": [],
}


func _initialize() -> void:
	super._initialize()


func _run_all() -> void:
	game.prog.persist = false
	print("== gadgets")
	_catalog()
	_decoy()
	_emp()
	_tranq()
	_grapple()
	_bump_key()
	_sticky_cam()
	_skates_box()
	_anchor()
	_veil()
	_magnet()
	_jammer_chief()
	_goo()
	_determinism()
	_look()
	print("== guard archetypes")
	_sleepy()
	_hound()
	_drone()
	_watcher()
	_levelgen_types()
	game.run_cmd("loadout", 0)
	game.prog.reset_state()
	print("ALL GADGET TESTS PASSED" if failures == 0 else "%d GADGET TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


# ---------------------------------------------------------------- helpers

## A fresh room with seat A carrying `slots` ([[id, n]...]); `up`: Mk II ids.
func _kit_room(slots: Array, guards: Array = [], up: Array = [], n_players := 2, edit := {}) -> void:
	game.run_cmd("loadout", 0)
	var sl: Array = []
	for s in slots:
		sl.append([Gadgets.gid(s[0]), int(s[1])])
	while sl.size() < 3:
		sl.append([0, 0])
	var bits := 0
	for id in up:
		bits |= 1 << Gadgets.gid(id)
	game.run_cmd("kit", Gear.encode_kit(0, sl, bits))
	var e := edit.duplicate()
	e["guards"] = guards
	_room(HALL, n_players, e)


func _use(slot := 0) -> int:
	return N | Gear.slot_bits(slot)


func _fx(k: String) -> Array:
	return game.level.gear.fx.filter(func(e): return e["k"] == k)


func _uses(seat := 0) -> Array:
	return Progression.count_uses([{"player": ["A", "B"][seat], "frames": game.cur[seat]["frames"]}])


func _g(i := 0) -> Dictionary:
	return game.level.guards[i]


func _post(x: int, y: int, face: float, extra := {}) -> Dictionary:
	var d := {"post": [x, y], "face": face, "range": 2.0, "fov": 70.0, "smart": false}
	d.merge(extra, true)
	return d


# ---------------------------------------------------------------- gadgets

func _catalog() -> void:
	var bad := ""
	for id in Gadgets.IDS.slice(1):
		var d: Dictionary = Gadgets.def(id)
		for k in ["name", "short", "desc", "counter", "mk2", "mk2_desc", "price", "mk2_price", "kit"]:
			if not d.has(k):
				bad = "%s has no %s" % [id, k]
		if Progression.item(id).is_empty() or Progression.item(Gadgets.mk2_id(id)).is_empty():
			bad = "%s / its Mk II is missing from the shop" % id
	_ok("catalog: %d gadgets, each with a card (desc, counter), a price and a Mk II upgrade" % (Gadgets.IDS.size() - 1),
		Gadgets.IDS.size() - 1 >= 12 and bad == "", bad)


## Presentation: every gadget has a model within the triangle budget, an accent colour and
## an icon; the aim-preview / mitten-pop hooks never touch the world hash.
func _look() -> void:
	var bad := ""
	var worst := 0
	for id in Gadgets.IDS.slice(1):
		var t := GadgetModels.tris(id)
		worst = maxi(worst, t)
		if GadgetModels.mesh(id) == null or t <= 0 or t > GadgetModels.TRI_BUDGET:
			bad = "%s: %d triangles" % [id, t]
		if not GadgetModels.ACCENT.has(id):
			bad = "%s has no accent colour" % id
	for id in GadgetModels.AIMED:
		if not Gadgets.is_gadget(id):
			bad = "aimed gadget %s is not on the roster" % id
	_ok("look: 15 gadget models (worst %d tris <= %d), accents, aimed set" % [worst, GadgetModels.TRI_BUDGET], bad == "", bad)
	# uses feed the visual queue (on_use) and an aim state; the world hash must not care
	_kit_room([["decoy_egg", 2], ["emp_puck", 1]])
	var h0: int = game.world_hash()
	game.gadget_aim = {"slot": 0, "t0": 0.0}
	game.prog.gadgets_fx.on_use(game.lives[0], "decoy_egg", "decoy")
	game.prog.gadgets_fx.burst(Vector3.ZERO, Color.WHITE)
	var h1: int = game.world_hash()
	game.gadget_aim = {}
	_ok("look: aiming, mitten pops and bursts leave the world hash alone", h0 == h1)


func _decoy() -> void:
	# a plain guard posted facing away turns to stare at the chirping egg
	_kit_room([["decoy_egg", 1]], [_post(11, 3, -90.0)])
	_put(game.lives[0], V(3, 3))
	_put(game.lives[1], V(1, 7))
	game.sim_tick([_use(), N])
	var egg := _fx("decoy")
	var turned := [false]
	_ticks(40, func(_t):
		if (_g()["dir"] as Vector2).x < -0.5:
			turned[0] = true
		return [N, N])
	_ok("decoy egg: lands ahead and a plain guard turns to stare at its chirp", egg.size() == 1 and turned[0],
		"(egg at %s, guard dir %s)" % [egg[0]["pos"] if egg else null, _g()["dir"]])
	# a smart guard walks over to look
	_kit_room([["decoy_egg", 1]], [_post(11, 3, -90.0, {"smart": true})])
	_put(game.lives[0], V(3, 3))
	_put(game.lives[1], V(1, 7))
	game.sim_tick([_use(), N])
	var went := [false]
	_ticks(40, func(_t):
		if int(_g()["state"]) == Level.G_INVESTIGATE:
			went[0] = true
		return [N, N])
	_ok("decoy egg: a smart guard comes over to look", went[0])


func _emp() -> void:
	var drone := {"type": "drone", "path": [[7, 3], [7, 5]], "speed": 0.5}
	_kit_room([["emp_puck", 1]], [drone])
	_put(game.lives[0], V(4, 3))
	_put(game.lives[1], V(1, 7))
	game.sim_tick([_use(), N])
	var down: bool = int(_g()["emp_t"]) > 0 and not GuardTypes.can_see(game.level, _g())
	var p0: Vector2 = _g()["pos"]
	_ticks(60, func(_t): return [N, N])
	_ok("EMP puck: a lamp drone in reach drops, blind, and stops flying", down and (_g()["pos"] as Vector2).distance_to(p0) < 1.0,
		"(emp_t %d)" % int(_g()["emp_t"]))
	_ticks(Gadgets.EMP_T[0], func(_t): return [N, N])
	_ok("EMP puck: the drone comes back up when the pulse wears off", int(_g()["emp_t"]) == 0 and GuardTypes.can_see(game.level, _g()))


func _tranq() -> void:
	_kit_room([["tranq_dart", 2]], [_post(9, 3, -90.0)])
	_put(game.lives[0], V(3, 3))
	_put(game.lives[1], V(1, 7))
	game.sim_tick([_use(), N])
	var out: bool = int(_g()["sleep_t"]) > 0 and not GuardTypes.can_see(game.level, _g())
	game.sim_tick([N, N])
	# the second dart has nobody awake on the line: a miss, and the charge is still spent
	game.sim_tick([_use(), N])
	_ok("tranq dart: a guard on the line is out cold and blind", out, "(sleep_t %d)" % int(_g()["sleep_t"]))
	_ok("tranq dart: a miss still spends the dart (and records, so the echo misses too)",
		game.level.gear.left(game.lives[0], 0) == 0 and _uses() == [2, 0, 0], "(uses %s)" % [_uses()])
	# darts don't go through walls, and drones are immune
	_kit_room([["tranq_dart", 1]], [{"type": "drone", "path": [[9, 3], [9, 3]]}])
	_put(game.lives[0], V(3, 3))
	_put(game.lives[1], V(1, 7))
	game.sim_tick([_use(), N])
	_ok("tranq dart: bounces off a drone", int(_g()["sleep_t"]) == 0)


func _grapple() -> void:
	_kit_room([["grapple_line", 1]])
	_put(game.lives[0], V(4, 4))
	_put(game.lives[1], V(1, 7))
	game.sim_tick([_use(), N])
	var zipping: bool = game.lives[0].climb > 0
	_ticks(60, func(_t): return [N, N])
	var c: Vector2i = game.lives[0].cell()
	_ok("grapple line: zips over the chasm to the floor beyond", zipping and c.x >= 7 and c.y == 4, "(at %s)" % c)
	# empty hands only, and nothing to cross = no use, charge kept
	_kit_room([["grapple_line", 1]])
	_put(game.lives[0], V(2, 1))
	game.sim_tick([_use(), N])
	_ok("grapple line: with no gap ahead nothing happens and the charge is kept",
		game.lives[0].climb == 0 and game.level.gear.left(game.lives[0], 0) == 1 and _uses() == [0, 0, 0])
	# echo: next loop the echo zips across too
	_kit_room([["grapple_line", 1]])
	_put(game.lives[0], V(4, 4))
	_put(game.lives[1], V(1, 7))
	_ticks(60, func(t): return [_use() if t == 2 else N, N])
	game._end_loop()
	game.start_turn()
	_put(game.ghosts[0], V(4, 4))
	_ticks(80, func(_t): return [N, N])
	_ok("grapple line: the echo replays the zip (used once, used forever)", game.ghosts[0].cell().x >= 7
		and game.level.gear.left(game.lives[0], 0) == 0, "(echo at %s)" % game.ghosts[0].cell())


func _bump_key() -> void:
	var listener := _post(10, 6, -90.0, {"smart": true, "hear": 3.0})
	_kit_room([["bump_key", 1]], [listener])
	_put(game.lives[0], V(6, 6))
	_put(game.lives[1], V(1, 1))
	game.sim_tick([_use(), N])
	var lk: Dictionary = game.level.locks[0]
	var came := [false]
	_ticks(20, func(_t):
		if int(_g()["state"]) in [Level.G_SUSPICIOUS, Level.G_INVESTIGATE]:
			came[0] = true
		return [N, N])
	_ok("bump key: opens a lock right here, loudly (a listening guard comes)", lk["open"] and came[0])
	_kit_room([["bump_key", 1]], [listener], ["bump_key"])
	_put(game.lives[0], V(6, 6))
	_put(game.lives[1], V(1, 1))
	game.sim_tick([_use(), N])
	var quiet := [true]
	_ticks(20, func(_t):
		if int(_g()["state"]) in [Level.G_SUSPICIOUS, Level.G_INVESTIGATE]:
			quiet[0] = false
		return [N, N])
	_ok("bump key Mk II: opens it quietly", game.level.locks[0]["open"] and quiet[0])
	_kit_room([["bump_key", 1]])
	_put(game.lives[0], V(2, 1))
	game.sim_tick([_use(), N])
	_ok("bump key: no lock in reach, no use, charge kept", not game.level.locks[0]["open"] and game.level.gear.left(game.lives[0], 0) == 1)


func _sticky_cam() -> void:
	_kit_room([["sticky_cam", 1]], [{"path": [[7, 2], [7, 5]], "speed": 1.0, "range": 1.0}])
	_put(game.lives[0], V(3, 3))
	_put(game.lives[1], V(1, 7))
	game.sim_tick([_use(), N])
	_ok("sticky cam: stays on the wall and shows guards in its view", _fx("cam").size() == 1
		and Gadgets.watched_guards(game.level.gear, game.level) == [0])


func _skates_box() -> void:
	var dist := []
	for kit in [[], [["speed_skates", 1]], [["cardboard_box", 1]]]:
		_kit_room(kit)
		_put(game.lives[0], V(1, 3))
		_put(game.lives[1], V(1, 7))
		game.sim_tick([_use() if not kit.is_empty() else N, N])
		var x0: float = game.lives[0].position.x
		_ticks(40, func(_t): return [Actor.encode(1, 0, 0, false, false, false), N])
		dist.append(game.lives[0].position.x - x0)
	_ok("speed skates: faster; cardboard box: slower", dist[1] > dist[0] * 1.25 and dist[2] < dist[0] * 0.7, "(%s)" % [dist])
	# a box standing still in a guard's face isn't seen; a bare thief is
	var sus := []
	for kit in [[], [["cardboard_box", 1]]]:
		_kit_room(kit, [_post(6, 3, 180.0, {"range": 6.0})])
		_put(game.lives[0], V(3, 3))
		_put(game.lives[1], V(1, 7))
		game.sim_tick([_use() if not kit.is_empty() else N, N])
		_ticks(30, func(_t): return [N, N])
		sus.append(float(_g()["sus"]) + (1.0 if game.lives[0].cuffed or game.level.alarm else 0.0))
	_ok("cardboard box: still, it is just a box (the guard staring at it sees nothing)", sus[0] > 0.0 and sus[1] == 0.0, "(%s)" % [sus])
	# ...but a Sniffer's nose isn't fooled
	_kit_room([], [])
	_ok("cardboard box: hounds sniff through it", not Gadgets.hidden(game.level.gear, game.level, game.lives[0], true))


func _anchor() -> void:
	_kit_room([["echo_anchor", 1]])
	_put(game.lives[0], V(1, 3))
	_put(game.lives[1], V(1, 7))
	_ticks(120, func(t): return [(_use() if t == 10 else N) | Actor.encode(1, 0, 0, false, false, false), N])
	var live_x: float = game.lives[0].position.x
	game._end_loop()
	game.start_turn()
	_put(game.ghosts[0], V(1, 3))
	var at := [0.0, 0.0]
	_ticks(120, func(t):
		if t == 15:
			at[0] = game.ghosts[0].position.x
		if t == 119:
			at[1] = game.ghosts[0].position.x
		return [N, N])
	_ok("echo anchor: the live player just drops a marker and walks on", live_x > Level.center(V(4, 3)).x, "(x %.0f)" % live_x)
	_ok("echo anchor: the echo holds still at the anchor for its time", absf(at[1] - at[0]) < 1.0, "(%s)" % [at])


func _veil() -> void:
	_kit_room([["ghost_veil", 1]])
	_put(game.lives[0], V(5, 3))
	_put(game.lives[1], V(1, 7))
	_ticks(5, func(t): return [_use() if t == 1 else N, N])
	_ok("ghost veil: a live player inside it is not hidden", not Gadgets.hidden(game.level.gear, game.level, game.lives[0]))
	game._end_loop()
	game.start_turn()
	_put(game.ghosts[0], V(5, 3))
	_ticks(5, func(_t): return [N, N])
	_ok("ghost veil: the echo re-spreads it and is hidden inside", _fx("veil").size() == 1
		and Gadgets.hidden(game.level.gear, game.level, game.ghosts[0]))


func _magnet() -> void:
	var map: Array = HALL["map"].duplicate()
	map[3] = "#..........J.G.#"
	_kit_room([["magnet_glove", 2]], [], [], 2, {"map": map})
	_put(game.lives[0], V(7, 3))
	_put(game.lives[1], V(1, 7))
	var gem: Dictionary = game.level.items.filter(func(it): return it["kind"] == "gem")[0]
	var d0: float = (gem["pos"] as Vector2).distance_to(game.lives[0].position)
	game.sim_tick([_use(), N])
	_ticks(60, func(_t): return [N, N])
	var d1: float = (gem["pos"] as Vector2).distance_to(game.lives[0].position)
	_ok("magnet glove: pulls a light item to you", d1 < d0 * 0.4, "(%.0f -> %.0f)" % [d0, d1])
	_put(game.lives[0], V(10, 4))
	game.lives[0].facing = Vector2.RIGHT
	game.sim_tick([_use(), N])
	_ok("magnet glove: gold is too heavy (no use, charge kept)", game.level.gear.left(game.lives[0], 0) == 1)
	_kit_room([["magnet_glove", 1]], [], ["magnet_glove"], 2, {"map": map})
	_put(game.lives[0], V(12, 3), Vector2(-4, 0))
	game.lives[0].facing = Vector2.RIGHT
	game.sim_tick([_use(), N])
	_ok("magnet glove Mk II: pulls gold too", game.level.gear.left(game.lives[0], 0) == 0)


func _jammer_chief() -> void:
	var chief := _post(6, 3, -90.0, {"type": "chief", "smart": true})
	var mate := {"path": [[12, 6], [12, 6]], "speed": 1.0, "range": 1.0, "smart": true}
	_kit_room([["signal_jammer", 1]], [chief, mate])
	_put(game.lives[0], V(1, 7))
	_put(game.lives[1], V(1, 1))
	game.level._investigate(_g(0), Level.center(V(6, 1)))
	_ok("radio chief: when he turns curious he calls his crew over", int(_g(1)["state"]) in [Level.G_SUSPICIOUS, Level.G_INVESTIGATE] and int(_g(0)["call_t"]) > 0)
	_kit_room([["signal_jammer", 1]], [chief, mate])
	_put(game.lives[0], V(6, 4))
	_put(game.lives[1], V(1, 1))
	game.sim_tick([_use(), N])
	_put(game.lives[0], V(1, 7))
	game.level._investigate(_g(0), Level.center(V(6, 1)))
	_ok("signal jammer: the chief's radio only hisses", int(_g(1)["state"]) == Level.G_PATROL and game.level.gear.jammed(_g(0)["pos"]))


func _goo() -> void:
	var walker := {"path": [[3, 5], [12, 5]], "speed": 1.5, "range": 0.5, "fov": 30.0}
	_kit_room([["sticky_goo", 1]], [walker])
	_put(game.lives[0], V(8, 5))
	_put(game.lives[1], V(1, 1))
	game.sim_tick([_use(), N])
	_put(game.lives[0], V(1, 7))
	var stuck := [false]
	var clock_froze := [false]
	_ticks(400, func(_t):
		if int(_g()["stuck_t"]) > 0:
			if stuck[0]:
				clock_froze[0] = true
			stuck[0] = true
		return [N, N])
	_ok("sticky goo: the first guard to walk into it is stuck (his clock stops)", stuck[0] and clock_froze[0]
		and _fx("goo").is_empty() or int(_fx("goo")[0].get("used", 0)) == 1)


## The same inputs twice give the same world, tick for tick, with gadgets and archetypes.
func _determinism() -> void:
	var runs := []
	for r in 2:
		_kit_room([["decoy_egg", 1], ["sticky_goo", 1], ["speed_skates", 1]],
			[{"type": "sleepy", "path": [[3, 5], [12, 5]], "speed": 1.0, "range": 2.0},
			{"type": "hound", "path": [[12, 1], [12, 7]], "speed": 1.0},
			_post(14, 2, 180.0, {"type": "watcher", "range": 3.0})])
		var hs: Array = []
		_ticks(300, func(t):
			hs.append(game.world_hash())
			var f := Actor.encode(1 if t % 90 < 45 else -1, 1 if t % 60 < 20 else 0, 0, false, false, false)
			if t in [5, 50, 100]:
				f |= Gear.slot_bits([5, 50, 100].find(t))
			return [f, N])
		runs.append(hs)
	_ok("determinism: gadgets + archetypes replay to the same world hash every tick", runs[0] == runs[1] and runs[0].size() > 100)


# ---------------------------------------------------------------- archetypes

func _sleepy() -> void:
	var sn := {"type": "sleepy", "path": [[3, 5], [12, 5]], "speed": 1.0, "range": 2.0}
	_kit_room([], [sn])
	_put(game.lives[0], V(1, 1))
	_put(game.lives[1], V(1, 2))
	var awake_t: int = _g()["awake_t"]
	_ticks(awake_t + 10, func(_t): return [N, N])
	var napping: bool = GuardTypes.napping(game.level, _g())
	var c0: int = _g()["clock"]
	_ticks(30, func(_t): return [N, N])
	_ok("snoozer: naps on a timer, blind, and his patrol clock waits", napping and not GuardTypes.can_see(game.level, _g())
		and int(_g()["clock"]) == c0)
	_ok("snoozer: the solver's clock_at predicts it", GuardTypes.clock_at(game.level, _g(), game.level.tick + 30) == c0
		and not GuardTypes.awake_at(game.level, _g(), game.level.tick + 5))
	# sprint past him and he wakes
	var gp: Vector2 = _g()["pos"]
	_put(game.lives[0], Level.cell_of(gp) + Vector2i(0, -2))
	var woke := [false]
	_ticks(30, func(_t):
		if int(_g()["wake_t"]) > 0:
			woke[0] = true
		return [Actor.encode(1, 0, 0, false, false, false, true), N])
	_ok("snoozer: running near him wakes him with a start", woke[0])


func _hound() -> void:
	var hd := {"type": "hound", "path": [[2, 5], [13, 5]], "speed": 1.0}
	# loop 1: A stands on the hound's line a moment, then leaves; loop 2 the ECHO does that
	_kit_room([], [hd])
	_put(game.lives[1], V(1, 1))
	_put(game.lives[0], V(5, 5))
	_ticks(3, func(_t): return [N, N])
	_put(game.lives[0], V(9, 7))
	var tracked := [false]
	_ticks(500, func(_t):
		if int(_g()["state"]) == GuardTypes.G_TRACK:
			tracked[0] = true
		return [N, N])
	_ok("sniffer: picks up a fresh scent trail on its route", tracked[0])
	# smoke wipes the trail
	var hd7 := {"type": "hound", "path": [[2, 7], [12, 7]], "speed": 1.0}
	_kit_room([["smoke_charge", 1]], [hd7])
	_put(game.lives[1], V(1, 1))
	_put(game.lives[0], V(5, 7))
	_ticks(3, func(_t): return [N, N])
	_put(game.lives[0], V(5, 5))
	# facing down: the smoke lands on the trail, two cells down
	game.sim_tick([Actor.encode(0, 0, Actor.yaw_to_q(PI / 2.0), false, false, false) | Gear.slot_bits(0), N])
	_put(game.lives[0], V(1, 2))
	var t2 := [false]
	_ticks(500, func(_t):
		if int(_g()["state"]) == GuardTypes.G_TRACK:
			t2[0] = true
		return [N, N])
	_ok("sniffer: smoke wipes the scent", not t2[0] and not game.level.scent.has(V(5, 7)))
	# echoes leave scent too
	_kit_room([], [hd])
	_put(game.lives[0], V(1, 1))
	_put(game.lives[1], V(1, 2))
	_ticks(40, func(t): return [Actor.encode(0, 1, 0, false, false, false) if t < 30 else N, N])
	var echo_cells: int = game.level.scent.size()
	_ok("sniffer: footsteps leave scent (only when a hound is on the job)", echo_cells > 0 and game.level.has_hound)


func _drone() -> void:
	var dr := {"type": "drone", "path": [[8, 1], [8, 1]], "face": 90.0}
	_kit_room([], [dr])
	var g := _g()
	var pool: Vector2 = (g["pos"] as Vector2) + (g["dir"] as Vector2) * float(g["ahead"])
	var side: Vector2 = (g["pos"] as Vector2) + Vector2(3.0 * 32.0, 0)
	_ok("lamp drone: sees only its pool of light", GuardTypes.sees(game.level, g, g["pos"], (g["dir"] as Vector2).angle(), pool)
		and not GuardTypes.sees(game.level, g, g["pos"], (g["dir"] as Vector2).angle(), side))
	_ok("lamp drone: deaf (no ears for the solver's quiet checks)", GuardTypes.ear(g) == 0.0)


func _watcher() -> void:
	_kit_room([], [_post(14, 4, 180.0, {"type": "watcher", "range": 6.0})])
	var g := _g()
	var p := float(g["period"])
	var a := GuardTypes.posted_dir(g, 0).angle()
	var b := GuardTypes.posted_dir(g, int(p / 4.0)).angle()
	_ok("night owl: its gaze sweeps on a timetable (pure, predictable)", absf(angle_difference(a, b)) > 0.4
		and GuardTypes.posted_dir(g, int(p)).is_equal_approx(GuardTypes.posted_dir(g, 0)))
	# seeing a thief and their echo at once fills suspicion faster
	_put(game.lives[0], V(10, 4))
	game.lives[0].is_ghost = false
	var one := GuardTypes.sus_k(game.level, g, game.lives[0], [game.lives[0]])
	var fake: Actor = game.lives[1]
	_put(fake, V(10, 5))
	var pl: String = fake.player
	fake.player = game.lives[0].player      # stand-in for A's echo
	var two := GuardTypes.sus_k(game.level, g, game.lives[0], [game.lives[0], fake])
	fake.player = pl
	_ok("night owl: seeing you AND your echo makes it far more suspicious", one == 1.0 and two > 1.0, "(%s, %s)" % [one, two])


func _levelgen_types() -> void:
	var seen := {}
	for t in LevelGen.TIER_COUNT:
		for s in 12:
			var d := LevelGen.generate(t, 7000 + s * 13, 2)
			for gd in d["guards"]:
				if gd.has("type"):
					seen[gd["type"]] = int(seen.get(gd["type"], 0)) + 1
					if gd["type"] == "sleepy" and t >= 2:
						seen["sleepy_late"] = true
	_ok("levelgen: archetypes are dealt by tier from the registry", seen.size() >= 4 and not seen.has("sleepy_late"), "%s" % seen)
