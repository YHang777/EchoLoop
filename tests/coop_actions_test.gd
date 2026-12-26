extends "res://tests/run_tests.gd"
## Co-op interaction features (docs/COOP_DESIGN.md "Co-op interaction pass"), unit-level in the
## real game sim (game.sim_tick):
##   1. Two-person actions: the Boost ledge (crouch + vault, hop down, an echo crouches for
##      you), the heavy crate carried with your own echo, twin keys turned with your echo.
##   2. Rescue: in co-op a caught live player is held in cuffs for a while (no alarm); a
##      crewmate holding Use frees them; time out or everyone caught = the loop is lost; solo
##      keeps the old rule.
##   3. Pass and throw: a hand-off, an echo's replayed throw caught by the live player, the
##      landing preview matches the sim, a landing near a guard is heard.
##   4. Echo combos: boost / key / catch / carry / rescue / slip-past with an echo count, pay,
##      and reset with the loop.
## Run:  godot --headless --path . -s res://tests/coop_actions_test.gd -- --no-save

var N := Actor.NEUTRAL
var H := Actor.NEUTRAL | Actor.USE_HELD

## Boost room: the loft above (row 1-2) is sealed by a wall with a ledge 'l' in it; a lever
## up there opens door D, below. A gold bar and a gem up in the loft.
const LEDGE_ROOM := {
	"name": "T. Ledge room", "hint": "", "goal": "", "theme": "bank", "loop_seconds": 30, "police_seconds": 20,
	"max_loops": 4, "par": 2, "par_solo": 3,
	"map": [
		"############",
		"#...v..G.J.#",
		"#..........#",
		"#####l######",
		"#1.........#",
		"#2.........#",
		"#######D####",
		"#.........X#",
		"############",
	],
	"legend": {"l": {"type": "ledge", "to": [5, 2]}, "v": {"type": "lever", "ch": 3}, "D": {"type": "door", "ch": 3}},
}

var F_UP := 0       # set in _run_all: standing, looking north / south
var F_DOWN := 0


func _yaw(rad: float) -> int:
	return Actor.yaw_to_q(rad)


func _run_all() -> void:
	game.prog.persist = false
	F_UP = Actor.encode(0, 0, _yaw(-PI / 2), false, false, false)     # standing, looking north (-y)
	F_DOWN = Actor.encode(0, 0, _yaw(PI / 2), false, false, false)
	var t0 := Time.get_ticks_msec()
	_ledge_tests()
	_crate_echo_test()
	_dualkey_echo_test()
	print("coop actions test: %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	print("ALL TESTS PASSED" if failures == 0 else "%d TEST(S) FAILED" % failures)
	quit(1 if failures > 0 else 0)


# ---------------------------------------------------------------- 1. two-person actions

func _ledge_tests() -> void:
	_room(LEDGE_ROOM, 2)
	var lv: Level = game.level
	_ok("ledge: loaded as a boost spot (a solid low wall that never blocks sight)",
		lv.vents.size() == 1 and lv.vents[0].get("ledge", false) and lv._solid.has(V(5, 3)) and not lv.blocks_sight(V(5, 3)))
	var a: Actor = game.lives[0]
	var b: Actor = game.lives[1]
	# alone: walking into it and pressing E does nothing
	_put(a, V(5, 4))
	_put(b, V(9, 5))
	_ticks(40, func(_t): return [Actor.encode(1, 0, _yaw(-PI / 2), false, false, false), N])
	_ticks(2, func(_t): return [F_UP | Actor.INTERACT, N])
	_ok("ledge: nobody gets over it alone (walk into it, press E)", a.cell().y >= 4 and a.climb == 0, str(a.cell()))
	# B crouches at its foot (holds E facing it), A vaults over off B's back
	_put(a, V(5, 4), Vector2(8, 0))
	_put(b, V(5, 4))
	_ticks(3, func(_t): return [N, F_UP | Actor.USE_HELD])
	var info: Dictionary = lv.interact_info(a)
	_ok("ledge: the prompt offers the vault while a crewmate crouches", String(info.get("verb", "")).begins_with("vault over")
		and String(info.get("touch", "")) == "Vault", str(info))
	_ticks(1, func(_t): return [F_UP | Actor.INTERACT, F_UP | Actor.USE_HELD])
	_ticks(Level.CLIMB_TICKS + 2, func(_t): return [N, F_UP | Actor.USE_HELD])
	_ok("ledge: A vaulted over off B's back and stands in the loft", a.cell() == V(5, 2) and a.climb == 0, str(a.cell()))
	_ok("ledge: the booster stays below", b.cell() == V(5, 4))
	# up there: flip the lever, hop back down alone
	_put(a, V(4, 1))
	_ticks(1, func(_t): return [Actor.encode(0, 0, 0, true, false, false), N])
	_ticks(1, func(_t): return [N, N])
	_ok("ledge: the lever in the loft opens the door below", _door_open(V(7, 6)))
	_put(a, V(5, 2))
	_ticks(1, func(_t): return [F_DOWN, N])
	var hop: Dictionary = lv.interact_info(a)
	_ticks(1, func(_t): return [F_DOWN | Actor.INTERACT, N])
	_ticks(Level.CLIMB_TICKS + 2, func(_t): return [N, N])
	_ok("ledge: from the loft anyone hops down alone", a.cell() == V(5, 4) and String(hop.get("verb", "")) == "hop down",
		"%s %s" % [a.cell(), hop])
	# heavy things don't go up: the gold can't be vaulted with
	var gold: Dictionary = lv.items.filter(func(it): return it["kind"] == "gold")[0]
	gold["carrier"] = a
	a.held = gold
	_put(a, V(5, 4), Vector2(8, 0))
	_ticks(3, func(_t): return [N, F_UP | Actor.USE_HELD])
	_ticks(1, func(_t): return [F_UP | Actor.INTERACT, F_UP | Actor.USE_HELD])
	_ticks(Level.CLIMB_TICKS + 2, func(_t): return [N, F_UP | Actor.USE_HELD])
	_ok("ledge: nobody vaults carrying a gold bar", a.cell().y >= 4 and a.held == gold)
	a.held = null
	gold["carrier"] = null

	# solo with an echo: loop 1 you crouch at the ledge; loop 2 you vault off your own echo
	_room(LEDGE_ROOM, 1)
	a = game.lives[0]
	_put(a, V(5, 4))
	_ticks(200, func(_t): return [F_UP | Actor.USE_HELD])
	game._end_loop()
	_start_next()
	a = game.lives[0]
	var echo: Actor = game.ghosts[0]
	_put(echo, V(5, 4))
	_put(a, V(5, 4), Vector2(8, 0))
	_ticks(20, func(_t): return [N])
	_ticks(1, func(_t): return [F_UP | Actor.INTERACT])
	_ticks(Level.CLIMB_TICKS + 2, func(_t): return [N])
	_ok("ledge: solo, your own echo crouches for you and you vault over", a.cell() == V(5, 2), str(a.cell()))


## Starts the next loop from the briefing (the echoes of the last loop replay).
func _start_next() -> void:
	if game.state_name() != "PLAYING":
		game.start_turn()


## Heavy crate with your own echo: loop 1 you grip the west side and walk east; loop 2 you
## grip the east side at the same moment and walk east too: the crate lifts and rides.
func _crate_echo_test() -> void:
	_room(TALK_ROOM, 1)
	game.level.guards[0]["range"] = 0.0
	var a: Actor = game.lives[0]
	var cr: Dictionary = game.level.crates[0]
	var c0: Vector2 = cr["pos"]
	var west := c0 - Vector2(20, 0)
	var east := c0 + Vector2(20, 0)
	a.position = west
	a.prev_position = west
	var walk_e := Actor.encode(1, 0, 0, false, false, false) | Actor.USE_HELD
	_ticks(120, func(t): return [H if t < 60 else walk_e])
	game._end_loop()
	_start_next()
	var echo: Actor = game.ghosts[0]
	echo.position = west
	echo.prev_position = west
	a = game.lives[0]
	a.position = east
	a.prev_position = east
	var lifted := [false]
	for i in 120:
		game.sim_tick([H if game.tick < 60 else walk_e])
		if cr["ca"] != null:
			lifted[0] = true
	var moved: float = (cr["pos"] as Vector2).x - c0.x
	_ok("crate: you and your own echo lift it from opposite sides and carry it", lifted[0] and moved > 20.0,
		"lifted %s, moved %.0f px" % [lifted[0], moved])
	# either carrier lets go: it drops
	game.sim_tick([N])
	_ok("crate: either carrier lets go and it drops", cr["ca"] == null)


## Twin keys with your echo: loop 1 you turn key 1 at t; loop 2 you turn key 2 a few ticks
## after your echo turns key 1: the vault latches. Too late (outside the window): it doesn't.
func _dualkey_echo_test() -> void:
	var room := {
		"name": "T. Keys", "hint": "", "goal": "", "theme": "bank", "loop_seconds": 20, "police_seconds": 20,
		"max_loops": 4, "par": 2, "par_solo": 3,
		"map": ["############", "#1........X#", "#y........y#", "#####D######", "#..........#", "############"],
		"legend": {"y": {"type": "dualkey", "ch": 4, "window": 0.5}, "D": {"type": "door", "ch": 4}},
	}
	for late in [false, true]:
		_room(room, 1)
		var a: Actor = game.lives[0]
		_put(a, V(1, 2), Vector2(6, 0))
		var turn := Actor.encode(0, 0, _yaw(PI), true, false, false)
		_ticks(80, func(t): return [turn if t == 60 else N])
		game._end_loop()
		_start_next()
		a = game.lives[0]
		_put(game.ghosts[0], V(1, 2), Vector2(6, 0))
		_put(a, V(10, 2), Vector2(-6, 0))
		var at := 60 + (45 if late else 12)
		var turn_e := Actor.encode(0, 0, 0, true, false, false)
		_ticks(at + 4, func(t): return [turn_e if t == at else N])
		var open: bool = game.level.latched.has(4)
		if late:
			_ok("twin keys: 0.75 s after your echo is too late", not open)
		else:
			_ok("twin keys: you turn yours 0.2 s after your echo turns its key: the vault latches", open)
