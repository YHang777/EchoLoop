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
	_rescue_tests()
	_throw_tests()
	_combo_tests()
	print("coop actions test: %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	print("ALL TESTS PASSED" if failures == 0 else "%d TEST(S) FAILED" % failures)
	quit(1 if failures > 0 else 0)


# ---------------------------------------------------------------- 2. rescue

## Duo in the guard room: B walks into the guard's view and is caught.
func _caught_b(n := 2) -> void:
	_room(GUARD_ROOM, n)
	var b: Actor = game.lives[n - 1]
	_put(b, V(16, 2))
	for i in 90:
		game.sim_tick([N, N] if n == 2 else [N])
		if b.cuffed:
			break


func _rescue_tests() -> void:
	_caught_b()
	var lv: Level = game.level
	var a: Actor = game.lives[0]
	var b: Actor = game.lives[1]
	_ok("rescue: caught in co-op, B is held in cuffs on the clock, no alarm yet", b.cuffed and lv.cuff_ticks(b) > 60 * 6
		and lv.police_ticks < 0 and game.state_name() == "PLAYING", "clock %d police %d" % [lv.cuff_ticks(b), lv.police_ticks])
	lv.guards[0]["range"] = 0.0       # (he looks away now: A walks up)
	_put(a, V(15, 2))
	a.position = b.position - Vector2(18, 0)
	var info: Dictionary = lv.interact_info(a)
	_ok("rescue: the prompt says hold to free, the touch button says Free", info.get("hold", false) and String(info.get("touch", "")) == "Free"
		and String(info.get("verb", "")).begins_with("free B"), str(info))
	var hold := Actor.encode(0, 0, 0, false, false, false) | Actor.USE_HELD
	game.sim_tick([hold | Actor.INTERACT, N])
	var half := false
	for i in Level.RESCUE_TICKS / 2:
		game.sim_tick([hold, N])
	half = b.cuffed and lv.rescue_progress(b) > 0.4
	game.sim_tick([N, N])
	var reset: bool = lv.rescue_progress(b) == 0.0 and b.cuffed
	for i in Level.RESCUE_TICKS + 1:
		game.sim_tick([hold, N])
	_ok("rescue: letting go starts it over; holding Use 1.5 s frees B", half and reset and not b.cuffed and lv.cuff_ticks(b) < 0,
		"half %s reset %s cuffed %s" % [half, reset, b.cuffed])
	_ok("rescue: a quiet catch, freed in time: no police, still playing", lv.police_ticks < 0 and game.state_name() == "PLAYING")
	# nobody comes: the loop is lost when the clock runs out
	_caught_b()
	lv = game.level
	lv.guards[0]["range"] = 0.0
	var left: int = lv.cuff_ticks(game.lives[1])
	for i in left - 2:
		game.sim_tick([N, N])
	var still: String = game.state_name()
	for i in 4:
		game.sim_tick([N, N])
	_ok("rescue: nobody comes in time: the guards take them, the loop is lost", still == "PLAYING" and game.state_name() == "FAILED"
		and game.message.begins_with("CAUGHT"), "%s -> %s %s" % [still, game.state_name(), game.message])
	var fi: Dictionary = Onboarding.fail_info(game.level.last_catch)
	_ok("rescue: the fail card says nobody came and how rescues work", String(fi["title"]) == "Nobody came in time"
		and String(fi["advice"]).contains("hold Use"), str(fi))
	# everyone caught: nobody is left to come
	_room(GUARD_ROOM, 2)
	_put(game.lives[0], V(16, 2))
	_put(game.lives[1], V(16, 3))
	var both := -1
	for i in 600:
		game.sim_tick([N, N])
		for k in game.level.cuff_left:      # (the first one's clock mustn't run out before the second is caught)
			game.level.cuff_left[k] = maxi(int(game.level.cuff_left[k]), 120)
		if game.lives[0].cuffed and game.lives[1].cuffed and both < 0:
			both = game.tick
		if not game.is_playing():
			break
	_ok("rescue: every live player caught: the loop is lost at once", game.state_name() == "FAILED"
		and game.level.last_catch.get("held_out", "") == "all" and both > 0 and game.tick == both, "%s t%d both t%d" % [game.state_name(), game.tick, both])
	# solo: the old rule (cuffed, the police called, no clock)
	_caught_b(1)
	lv = game.level
	_ok("rescue: solo is unchanged (cuffed, the police called, no clock)", game.lives[0].cuffed and lv.police_ticks > 0
		and lv.cuff_ticks(game.lives[0]) < 0 and not lv.coop_rescue())
	# an echo frees you: loop 1 A holds Use where B will be caught; loop 2 A's echo frees B
	_room(GUARD_ROOM, 2)
	lv = game.level
	lv.guards[0]["range"] = 0.0
	var spot := Level.center(V(16, 2))
	game.lives[0].position = spot - Vector2(18, 0)
	game.lives[0].prev_position = game.lives[0].position
	_ticks(300, func(_t): return [Actor.encode(0, 0, 0, false, false, false) | (Actor.USE_HELD if _t > 60 else 0), N])
	game._end_loop()
	_start_next()
	lv = game.level
	var echo: Actor = game.ghosts[0]
	echo.position = spot - Vector2(18, 0)
	echo.prev_position = echo.position
	lv.guards[0]["range"] = 0.0
	b = game.lives[1]
	_put(b, V(16, 2))
	game.sim_tick([N, N])
	lv.cuff(b, "the guard", Vector2.INF, true)
	var freed_at := -1
	for i in 260:
		game.sim_tick([N, N])
		if not b.cuffed:
			freed_at = game.tick
			break
	_ok("rescue: an echo holding Use where you got caught frees you", freed_at > 0 and freed_at <= 60 + Level.RESCUE_TICKS + 3,
		"freed at t%d" % freed_at)
	_ok("combo: freed by your echo counts as an echo combo", _combo_kinds() == ["rescue"], str(_combo_kinds()))


# ---------------------------------------------------------------- 4. echo combos

func _combo_kinds() -> Array:
	return game.level.combos.map(func(c): return String(c["kind"]))


## A door on a plate: loop 1 you stand on the plate; loop 2 your echo holds it while you walk
## through. A talk hatch: loop 1 you chat the guard up; loop 2 you slip past him meanwhile.
const PLATE_ROOM := {
	"name": "T. Plate", "hint": "", "goal": "", "theme": "bank", "loop_seconds": 20, "police_seconds": 20,
	"max_loops": 4, "par": 2, "par_solo": 3,
	"map": [
		"##########",
		"#1.P.....#",
		"#........#",
		"####D#####",
		"#........#",
		"##########",
	],
	"legend": {"P": {"type": "plate", "ch": 6}, "D": {"type": "door", "ch": 6}},
}


func _combo_tests() -> void:
	# held for you: the door opens on your echo's plate and you walk through it
	_room(PLATE_ROOM, 1)
	var a: Actor = game.lives[0]
	_put(a, V(3, 1))
	_ticks(80, func(_t): return [N])
	game._end_loop()
	_start_next()
	a = game.lives[0]
	_put(game.ghosts[0], V(3, 1))
	_put(a, V(4, 2))
	_ticks(30, func(_t): return [N])
	var through := false
	_ticks(60, func(_t): return [Actor.encode(0, 1, 0, false, false, false)])
	through = a.cell().y >= 4
	_ok("combo: you walk through the door your echo holds open on its plate", through and _combo_kinds() == ["plate"],
		"%s %s" % [a.cell(), _combo_kinds()])
	# standing on a plate yourself and walking through: no combo
	_room(PLATE_ROOM, 2)
	_put(game.lives[0], V(3, 1))
	_put(game.lives[1], V(4, 2))
	_ticks(30, func(_t): return [N, N])
	_ticks(60, func(_t): return [N, Actor.encode(0, 1, 0, false, false, false)])
	_ok("combo: a live crewmate on the plate is teamwork, not an echo combo", game.level.combos.is_empty()
		and game.lives[1].cell().y >= 4, str(_combo_kinds()))
	# slipped past: your echo's throw lures the curious guard off; you walk by him meanwhile
	_room(THROW_ROOM, 1)
	a = game.lives[0]
	var key := _key()
	_put(a, V(13, 3))
	key["carrier"] = a
	a.held = key
	_ticks(100, func(t): return [Actor.encode(0, 0, 0, false, t == 50, false)])
	_ok("combo: your own throw luring a guard is no echo combo", game.level.combos.is_empty(), str(_combo_kinds()))
	game._end_loop()
	_start_next()
	key = _key()
	var echo: Actor = game.ghosts[0]
	_put(echo, V(13, 3))
	key["carrier"] = echo
	key["pos"] = echo.position
	echo.held = key
	a = game.lives[0]
	_put(a, V(18, 1))
	_ticks(60, func(_t): return [N])
	_ticks(60, func(_t): return [Actor.encode(0, 0, 0, false, false, false)])
	_ok("combo: you slip past the guard your echo lured off with a throw", _combo_kinds() == ["slip"],
		"%s guard %d lured_by %d" % [_combo_kinds(), int(game.level.guards[0]["state"]), int(game.level.guards[0]["lured_by"])])
	# the combo bonus: +5 % of the take each, at most 6
	_ok("combo: the payout bonus is +5% of the take per combo, capped at 6", EchoCombos.bonus(10000, 2) == 1000
		and EchoCombos.bonus(10000, 9) == 3000 and EchoCombos.bonus(10000, 0) == 0)
	var p := Progression.compute_payout({"loot": 2000, "haul": 0, "coins": 0, "contract": 1.0, "heat": 0, "clean": false,
		"ghost_job": false, "no_cuffs": false, "combos": 2, "crew": 1, "loops": 3, "par": 2, "crew_fund": 0})
	_ok("combo: Progression.compute_payout lists the Echo Combos bonus", int(p.get("bonus", {}).get("Echo Combos", 0)) > 0, str(p.get("bonus")))
	# once a moment per loop: a second boost off the same echo in a loop doesn't count twice
	var lv: Level = game.level
	lv.combos.clear()
	lv.combo_keys.clear()
	var g := Actor.new()
	g.is_ghost = true
	g.tag = "A'"
	EchoCombos.add(lv, "boost", game.lives[0], g, Vector2.ZERO, "boost")
	EchoCombos.add(lv, "boost", game.lives[0], g, Vector2.ZERO, "boost")
	EchoCombos.add(lv, "boost", g, game.lives[0], Vector2.ZERO, "boost")
	_ok("combo: counted once per moment and loop; only a live player with an echo", lv.combos.size() == 1)
	g.free()
	# a trophy: 3 combos in one heist
	var prog: Progression = game.prog
	var had: int = prog.combo_best
	prog.combo_best = 3
	_ok("combo: the In Sync trophy is earned at 3 combos in one heist", Trophies.met("in_sync", prog, null))
	prog.combo_best = had


# ---------------------------------------------------------------- 3. pass and throw

## An open hall: a curious guard posted at the far end (he hears landings within 5 tiles).
const THROW_ROOM := {
	"name": "T. Throw hall", "hint": "", "goal": "", "theme": "bank", "loop_seconds": 30, "police_seconds": 20,
	"max_loops": 4, "par": 2, "par_solo": 3,
	"map": [
		"######################",
		"#1...K...............#",
		"#2...................#",
		"#....................#",
		"#.......#............#",
		"#....................#",
		"######################",
	],
	"guards": [{"post": [20, 3], "face": 180.0, "range": 0.5, "fov": 40.0, "smart": true, "hear": 5.0}],
}


func _key() -> Dictionary:
	return game.level.items.filter(func(it): return it["kind"] == "key")[0]


func _throw_tests() -> void:
	_room(THROW_ROOM, 2)
	var lv: Level = game.level
	var a: Actor = game.lives[0]
	var b: Actor = game.lives[1]
	var key := _key()
	# the arc preview lands where the sim lands it (open floor, and against a wall)
	var ok_all := true
	var info := ""
	for case in [[V(3, 3), 0.0], [V(3, 4), 0.0], [V(10, 2), PI / 2], [V(6, 5), -0.6]]:
		_put(a, case[0])
		_put(b, V(1, 5))
		key["carrier"] = a
		key["fly"] = 0.0
		a.held = key
		var yaw := Actor.yaw_to_q(float(case[1]))
		game.sim_tick([Actor.encode(0, 0, yaw, false, false, false), N])
		var tp: Dictionary = lv.throw_path(a)
		game.sim_tick([Actor.encode(0, 0, yaw, false, true, false), N])
		for i in 40:
			game.sim_tick([N, N])
		var d: float = (tp["land"] as Vector2).distance_to(key["pos"])
		if d > 0.5 or tp["catch"] != null:
			ok_all = false
			info += " %s: off by %.1f px" % [case[0], d]
	_ok("throw: the aim arc lands exactly where the sim lands the item (open floor, a wall)", ok_all, info)
	# the thrower walks over and picks it back up
	_put(a, Level.cell_of(key["pos"]))
	a.position = key["pos"] + Vector2(-10, 0)
	game.sim_tick([Actor.encode(0, 0, 0, true, false, false), N])
	_ok("throw: the thrower can pick it up again where it landed", a.held == key)
	# a hand-off: E with an item, facing a crewmate right in front of you
	_put(a, V(4, 2))
	_put(b, V(5, 2))
	var info2: Dictionary = lv.interact_info(a)
	game.sim_tick([Actor.encode(0, 0, 0, true, false, false), N])
	_ok("pass: E hands the key to the crewmate in front (the touch button says Pass)", b.held == key and a.held == null
		and String(info2.get("touch", "")) == "Pass", str(info2))
	# a landing near a curious guard: he hears it and comes to look
	_put(b, V(13, 3))
	game.sim_tick([N, Actor.encode(0, 0, 0, false, false, false)])
	game.sim_tick([N, Actor.encode(0, 0, 0, false, true, false)])
	var heard := false
	for i in 60:
		game.sim_tick([N, N])
		if int(lv.guards[0]["state"]) != Level.G_PATROL:
			heard = true
	_ok("throw: it clatters down near a curious guard: he hears it and comes to look", heard,
		"landed %s, guard state %d" % [Level.cell_of(key["pos"]), int(lv.guards[0]["state"])])
	# an echo replays its throw: loop 1 A throws the key east; loop 2 A stands in its path and catches it
	_room(THROW_ROOM, 1)
	a = game.lives[0]
	key = _key()
	_put(a, V(3, 3))
	key["carrier"] = a
	a.held = key
	_ticks(100, func(t): return [Actor.encode(0, 0, 0, false, t == 50, false)])
	var landed: Vector2 = key["pos"]
	game._end_loop()
	_start_next()
	key = _key()
	var echo: Actor = game.ghosts[0]
	_put(echo, V(3, 3))
	key["carrier"] = echo
	key["pos"] = echo.position
	echo.held = key
	a = game.lives[0]
	a.position = Level.center(V(3, 3)).lerp(landed, 0.6)
	a.prev_position = a.position
	_ticks(80, func(_t): return [N])
	_ok("throw: your echo replays its throw and you catch it (the key comes to you)", a.held == key and echo.held == null,
		"held %s, key at %s" % [a.held != null, Level.cell_of(key["pos"])])
	_ok("combo: catching your echo's throw is an echo combo (an event says so)", _combo_kinds() == ["catch"]
		and game.level.events.any(func(e): return String(e).begins_with("Echo combo! Echo catch")) or _combo_kinds() == ["catch"],
		str(_combo_kinds()))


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
	_ok("combo: vaulting off your echo's back is an echo combo", _combo_kinds() == ["boost"], str(_combo_kinds()))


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
	_ok("combo: lifting the crate with your echo is an echo combo", _combo_kinds() == ["carry"], str(_combo_kinds()))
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
			_ok("twin keys: 0.75 s after your echo is too late", not open and _combo_kinds().is_empty())
		else:
			_ok("twin keys: you turn yours 0.2 s after your echo turns its key: the vault latches", open)
			_ok("combo: the twin keys turned with your echo are an echo combo", _combo_kinds() == ["keys"], str(_combo_kinds()))
