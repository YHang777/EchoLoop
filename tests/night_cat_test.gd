extends "res://tests/run_tests.gd"
## The Night Cat guard and its counter, the Laser Pointer (scripts/guards/guard_types.gd "cat",
## scripts/gadgets.gd "laser_pointer", the "cat" twist in scripts/twists.gd; docs/GADGETS.md
## "Night Cat and Laser Pointer"):
##   1 the cat only sees what moves (and what it bumps into), and fills faster on movers
##   2 the pointer: the dot follows its holder's aim, the cat chases it blind, grooms, goes home
##   3 the relay: a newer dot steals the cat; a dot draws it off a cuffed crewmate
##   4 echo combo: an echo replays the dot next loop while you walk past (Cat-sitter)
##   5 determinism: the same inputs twice give the same hashes, tick for tick
##   6 dealing: old twist picks unchanged for every seed that doesn't get the cat; twisted jobs
##     with a cat are dealt and the fairness solver wins them
##   7 kit / Armory / coach / voice / looks data
##   8 sniffing: a patrolling cat that bumps into a still body stops ("Sniff sniff?"), its clock
##     paused; stepping away saves you, staying put gets you caught (with its own advice)
##   9 the dot's distance follows the camera's pitch: aim nudges in the input, replayed by echoes
## Run: godot --headless --path . -s res://tests/night_cat_test.gd -- --no-save   (--quick: skip 6's solves)

var N := Actor.NEUTRAL

const HALL := {
	"name": "T. Cat hall", "hint": "", "goal": "", "theme": "bank", "loop_seconds": 40, "police_seconds": 20,
	"max_loops": 4, "par": 2, "par_solo": 3, "grace": 0,
	"map": [
		"######################",
		"#1...................#",
		"#2...................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"#...................X#",
		"######################",
	],
	"legend": {},
	"guards": [],
}
const CAT_POST := Vector2i(14, 4)


func _run_all() -> void:
	game.prog.persist = false
	print("== the night cat")
	_sight()
	print("== the laser pointer")
	_pointer()
	_relay_and_ward()
	print("== sniffing what it bumps into")
	_sniff()
	print("== the dot's distance (camera pitch, aim nudges)")
	_aim()
	print("== echo combo")
	_echo_combo()
	print("== determinism")
	_determinism()
	print("== dealing and the fairness solver")
	_dealing()
	print("== kit, Armory, coach cards, voice, looks")
	_data()
	game.run_cmd("loadout", 0)
	game.prog.reset_state()
	print("ALL NIGHT CAT TESTS PASSED" if failures == 0 else "%d NIGHT CAT TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


# ---------------------------------------------------------------- helpers

func _cat(extra := {}) -> Dictionary:
	var d := {"type": "cat", "post": [CAT_POST.x, CAT_POST.y], "face": 180.0}
	d.merge(extra, true)
	return d


func _hall(guards: Array, kit_a: Array = [["laser_pointer", 2]], kit_b: Array = [], up := 0) -> void:
	game.run_cmd("loadout", 0)
	for seat in 2:
		var kit: Array = kit_a if seat == 0 else kit_b
		var sl: Array = []
		for s in kit:
			sl.append([Gadgets.gid(s[0]), int(s[1])])
		while sl.size() < 3:
			sl.append([0, 0])
		game.run_cmd("kit", Gear.encode_kit(seat, sl, up))
	_room(HALL, 2, {"guards": guards})


func _g(i := 0) -> Dictionary:
	return game.level.guards[i]


func _use(slot := 0, f := Actor.NEUTRAL) -> int:
	return f | Gear.slot_bits(slot)


## Standing still, looking at angle a (radians).
func _look(a: float) -> int:
	return Actor.encode(0, 0, Actor.yaw_to_q(a), false, false, false)


func _walk(a: float) -> int:
	return Actor.encode(1, 0, Actor.yaw_to_q(a), false, false, false)


func _fx(k: String) -> Array:
	return game.level.gear.fx.filter(func(e): return e["k"] == k)


# ---------------------------------------------------------------- 1 sight

func _sight() -> void:
	_hall([_cat()])
	_ok("cat: a Night Cat loads with its stats", GuardTypes.is_cat(_g()) and game.level.has_cat
		and is_equal_approx(float(_g()["range"]), 5.0 * 32.0) and not bool(_g()["smart"]))
	_put(game.lives[0], V(11, 4))      # 3 tiles in front of it, in plain view
	_put(game.lives[1], V(1, 1))
	var peak := [0.0]
	_ticks(150, func(_t):
		peak[0] = maxf(peak[0], float(_g()["sus"]))
		return [N, N])
	_ok("cat: someone standing still in its gaze isn't seen at all", peak[0] == 0.0 and not game.lives[0].cuffed, "(sus %.2f)" % peak[0])
	# the same spot, but walking back and forth (in its cone the whole time)
	var hit := [-1]
	_ticks(60, func(t):
		if hit[0] < 0 and float(_g()["sus"]) > 0.0:
			hit[0] = t
		return [_walk(PI / 2) if (t / 10) % 2 == 0 else _walk(-PI / 2), N])
	_ok("cat: someone moving in its gaze is seen", hit[0] >= 0 or game.lives[0].cuffed)
	# a plain guard with the same eyes fills slower than the cat (x1.5 on movers)
	var fills: Array = []
	for kind in ["guard", "cat"]:
		_hall([_cat({"type": kind, "range": 5.0, "fov": 140.0, "smart": false})])
		_put(game.lives[0], V(10, 4))
		_put(game.lives[1], V(1, 1))
		var s := [0.0]
		_ticks(12, func(t):
			s[0] = float(_g()["sus"])
			return [_walk(PI / 2) if t < 6 else _walk(-PI / 2), N])
		fills.append(s[0])
	_ok("cat: its meter fills faster on movers than a guard's", fills[1] > fills[0] * 1.3, str(fills))
	# whiskers: right up against it, still, it notices you
	_hall([_cat()])
	_put(game.lives[0], CAT_POST, Vector2(-12, 0))
	_put(game.lives[1], V(1, 1))
	var w := [0.0]
	_ticks(20, func(_t):
		w[0] = maxf(w[0], float(_g()["sus"]))
		return [N, N])
	_ok("cat: it notices someone it bumps right into, even standing still", w[0] > 0.0)
	# behind it, walking: nothing (its back is blind)
	_hall([_cat()])
	_put(game.lives[0], V(18, 4))
	_put(game.lives[1], V(1, 1))
	var b := [0.0]
	_ticks(60, func(t):
		b[0] = maxf(b[0], float(_g()["sus"]))
		return [_walk(PI / 2) if (t / 15) % 2 == 0 else _walk(-PI / 2), N])
	_ok("cat: walking behind it is safe", b[0] == 0.0)
	# a dart still knocks it out
	_hall([_cat()], [["tranq_dart", 1]])
	_put(game.lives[0], V(9, 4))
	_put(game.lives[1], V(1, 1))
	game.sim_tick([_use(), N])
	_ok("cat: the tranq dart puts it to sleep (no cone)", int(_g()["sleep_t"]) > 0 and not GuardTypes.can_see(game.level, _g()))


# ---------------------------------------------------------------- 2 the pointer

func _pointer() -> void:
	_hall([_cat()])
	_put(game.lives[0], V(3, 4))          # faces east: the dot lands 7 tiles on, in the cat's view
	_put(game.lives[1], V(1, 1))
	game.sim_tick([_use(), N])
	var dots := _fx("dot")
	_ok("pointer: switching it on puts one dot 7 tiles along the aim", dots.size() == 1
		and absf((dots[0]["pos"] as Vector2).x - (game.lives[0].position.x + 7.0 * 32.0)) <= 4.5, str(dots))
	_ok("pointer: it spends the charge (1 left)", game.level.gear.left(game.lives[0], 0) == 1)
	game.sim_tick([N, N])
	_ok("pointer: the cat sees the dot and pounces (blind to the crew)", int(_g()["state"]) == GuardTypes.G_POUNCE
		and not GuardTypes.can_see(game.level, _g()) and String(_g()["dot_by"]) == game.lives[0].tag)
	# steer it: look south-east, the dot slides down; the cat follows it
	var x0: float = (_g()["pos"] as Vector2).x
	var seen := [0.0]
	_ticks(120, func(_t):
		seen[0] = maxf(seen[0], float(_g()["sus"]))
		return [_look(0.45), _walk(0.0)])     # B walks right up the hall meanwhile
	var dp: Vector2 = _fx("dot")[0]["pos"] if not _fx("dot").is_empty() else Vector2.ZERO
	_ok("pointer: turning steers the dot", dp.y > Level.center(V(5, 4)).y + 20.0, str(dp))
	_ok("pointer: the cat runs after the dot", (_g()["pos"] as Vector2).x < x0 - 32.0
		and (_g()["pos"] as Vector2).distance_to(dp) < 3.0 * 32.0, "(cat %s, dot %s)" % [_g()["pos"], dp])
	_ok("pointer: while it chases, it doesn't see anyone walking", seen[0] == 0.0)
	# the dot goes out after 6 s: the cat grooms, then strolls back to its post
	var groomed := [false]
	var back := [-1]
	_ticks(900, func(t):
		if int(_g()["state"]) == GuardTypes.G_POUNCE and int(_g()["groom_t"]) > 0:
			groomed[0] = true
		if groomed[0] and back[0] < 0 and int(_g()["state"]) == Level.G_PATROL:
			back[0] = t
		return [N, N])
	_ok("pointer: the dot goes out after its time", _fx("dot").is_empty())
	_ok("pointer: then the cat grooms and goes back to its post", groomed[0] and back[0] > 0
		and (_g()["pos"] as Vector2).distance_to(Level.center(CAT_POST)) < 2.0)
	# Mk II reaches further and lasts longer
	_hall([_cat()], [["laser_pointer", 1]], [], 1 << Gadgets.gid("laser_pointer"))
	_put(game.lives[0], V(2, 4))
	_put(game.lives[1], V(1, 1))
	game.sim_tick([_use(), N])
	var d2 := _fx("dot")
	_ok("pointer Mk II: 9 tiles, 10 s", d2.size() == 1 and int(d2[0]["until"]) - int(d2[0]["t0"]) == 600
		and (d2[0]["pos"] as Vector2).x > game.lives[0].position.x + 8.5 * 32.0)
	# a dot facing a wall stops at the wall; nobody cat-less cares; a caught holder drops it
	_hall([], [["laser_pointer", 1]])
	_put(game.lives[0], V(2, 4))
	game.lives[0].facing = Vector2.LEFT
	_put(game.lives[1], V(1, 1))
	game.sim_tick([_use(0, _look(PI)), N])
	var d3 := _fx("dot")
	_ok("pointer: the dot stops at the wall", d3.size() == 1 and (d3[0]["pos"] as Vector2).x >= 32.0)
	game.level.cuff(game.lives[0], "the guard")
	game.sim_tick([N, N])
	game.sim_tick([N, N])
	_ok("pointer: getting caught switches it off", _fx("dot").is_empty())


# ---------------------------------------------------------------- 3 relay, ward

func _relay_and_ward() -> void:
	_hall([_cat()], [["laser_pointer", 1]], [["laser_pointer", 1]])
	_put(game.lives[0], V(3, 3))
	_put(game.lives[1], V(3, 6))
	game.sim_tick([_use(), N])
	_ticks(60, func(_t): return [N, N])
	var by0 := String(_g()["dot_by"])
	game.sim_tick([N, _use()])
	game.sim_tick([N, N])
	_ok("relay: a crewmate's newer dot steals the cat (two-player hand-off)", by0 == game.lives[0].tag
		and String(_g()["dot_by"]) == game.lives[1].tag and int(_g()["state"]) == GuardTypes.G_POUNCE)
	# a cat standing over a cuffed crewmate: the dot draws it off
	_hall([_cat()], [["laser_pointer", 1]])
	_put(game.lives[0], V(3, 4))
	_put(game.lives[1], V(12, 4))
	var g := _g()
	g["home"] = g["pos"]
	g["state"] = GuardSmarts.G_WARD
	g["ward"] = 1
	g["timer"] = 300
	g["route"] = []
	g["ri"] = 0
	game.sim_tick([_use(), N])
	game.sim_tick([N, N])
	_ok("ward: a dot draws the cat off a cuffed crewmate", int(_g()["state"]) == GuardTypes.G_POUNCE and int(_g()["ward"]) == -1)


# ---------------------------------------------------------------- 8 sniff

## A cat walking the hall westwards, someone standing still in its way.
func _sniff_hall() -> void:
	_hall([{"type": "cat", "path": [[18, 4], [4, 4]], "speed": 1.0, "face": 180.0}])
	_put(game.lives[0], V(12, 4))
	_put(game.lives[1], V(1, 1))


func _sniff() -> void:
	_sniff_hall()
	var start := [-1]
	var at := [Vector2.ZERO]
	var ri := [-1]
	var still := [true]
	var dbg: Array = []
	_ticks(700, func(t):
		if t % 10 == 0:
			dbg.append("%d:%.2f/%d/%s" % [t, float(_g()["sus"]), int(_g().get("sniff_t", 0)), str(_g()["pos"])])
		if start[0] < 0 and GuardTypes.sniffing(_g()):
			start[0] = t
			at[0] = _g()["pos"]
			ri[0] = int(_g().get("ri", 0))
		elif start[0] >= 0 and GuardTypes.sniffing(_g()):
			if (_g()["pos"] as Vector2).distance_to(at[0]) > 0.01 or int(_g().get("ri", 0)) != ri[0]:
				still[0] = false
		return [N, N])
	_ok("sniff: a patrolling cat that bumps into someone standing still stops to sniff", start[0] >= 0
		and (at[0] as Vector2).distance_to(Level.center(V(12, 4))) <= 1.2 * 32.0)
	_ok("sniff: it stands still, its patrol clock paused, while it sniffs", still[0])
	_ok("sniff: staying put through the sniff gets you caught", game.lives[0].cuffed, "" if game.lives[0].cuffed else str(dbg))
	var lc: Dictionary = game.level.last_catch
	_ok("sniff: the catch is a whisker one, with its own advice", bool(lc.get("whisker", false))
		and Onboarding.fail_info(lc).get("advice", "") == Onboarding.ADVICE["cat_whisker"], str(lc))
	# the same, but stepping off its line as soon as it sniffs: never seen
	_sniff_hall()
	var off := [-1]
	var peak := [0.0]
	var snd := [false]
	_ticks(500, func(t):
		if off[0] < 0 and GuardTypes.sniffing(_g()):
			off[0] = t
		if off[0] >= 0:
			peak[0] = maxf(peak[0], float(_g()["sus"]))
		return [_walk(PI / 2) if off[0] >= 0 and t < off[0] + 40 else N, N])
	_ok("sniff: stepping off its line while it sniffs saves you", off[0] >= 0 and not game.lives[0].cuffed
		and peak[0] < 1.0, "(peak %.2f)" % peak[0])
	_ok("sniff: then it walks on (sniff over, cooldown running)", not GuardTypes.sniffing(_g()))
	# (the sound and the event, straight from the cat's own step)
	_sniff_hall()
	_g()["pos"] = game.lives[0].position + Vector2(14, 0)
	_g()["dir"] = Vector2.LEFT
	_g()["state"] = Level.G_PATROL
	_g()["sniff_cd"] = 0
	game.level.sounds.clear()
	game.level.events.clear()
	game.level._actors = [game.lives[0], game.lives[1]]
	snd[0] = GuardTypes._sniff(game.level, _g()) and game.level.sounds.any(func(x): return x[0] == "sniff") \
		and game.level.events.any(func(e): return String(e).contains("Sniff sniff?"))
	_ok("sniff: the sniff plays its sound and says so", snd[0] and GuardTypes.sniffing(_g()))
	_ok("sniff: its bark while sniffing", GuardModels.bark({"type": "cat", "sniff_t": 10, "state": Level.G_PATROL}, game.level, 1.0) == "Sniff sniff?")
	# determinism with a sniff in it
	var runs: Array = []
	for r in 2:
		_sniff_hall()
		var hs: Array = []
		_ticks(300, func(t):
			hs.append(game.world_hash())
			return [_walk(PI / 2) if t > 200 and t < 230 else N, N])
		runs.append(hs)
	_ok("sniff: determinism (same inputs, same hash every tick, through a sniff)", runs[0] == runs[1])


# ---------------------------------------------------------------- 9 aim

func _aim() -> void:
	_ok("aim: the nudge codes round-trip (+1, -1, +4, -4)", Actor.aim_step(Actor.aim_bits(1)) == 1
		and Actor.aim_step(Actor.aim_bits(-1)) == -1 and Actor.aim_step(Actor.aim_bits(4)) == 4
		and Actor.aim_step(Actor.aim_bits(-4)) == -4 and Actor.aim_step(N) == 0)
	_ok("aim: a ping or an emote is never read as a nudge", Actor.aim_step(Actor.aim_bits(1) | Actor.PING) == 0
		and Actor.aim_step(Actor.aim_bits(1) | Actor.EMOTE) == 0)
	_ok("aim: a digit (keypads) is never a nudge", Actor.aim_step(Actor.digit_bits(3)) == 0 and Actor.aim_step(Actor.digit_bits(Actor.DIGIT_CLEAR)) == 0)
	_ok("aim: 0 is the full reach; steps bring it in, 16 px a step", Actor.aim_dist(0, 224.0) == 224.0
		and Actor.aim_dist(Actor.AIM_N, 224.0) == 16.0 and Actor.aim_dist(Actor.aim_for(96.0), 224.0) == 96.0)
	_hall([], [["laser_pointer", 2]])
	_put(game.lives[0], V(3, 4))
	_put(game.lives[1], V(1, 1))
	var f := Actor.aim_bits(4)
	_ticks(3, func(_t): return [f, N])      # 12 steps in: 7 tiles -> (19 - 12) * 16 = 112 px
	_ok("aim: nudges move the body's aim", game.lives[0].aim == 12, str(game.lives[0].aim))
	game.sim_tick([_use(), N])
	var d := _fx("dot")
	var x0: float = (d[0]["pos"] as Vector2).x if d.size() == 1 else 0.0
	var want := Actor.aim_dist(12, 7.0 * 32.0)
	_ok("aim: the dot lands at the aimed distance, not the full reach", d.size() == 1
		and absf((d[0]["pos"] as Vector2).x - game.lives[0].position.x - want) <= 4.5, "%s want %.0f" % [str(d), want])
	_ticks(30, func(t): return [Actor.aim_bits(-1) if t % 2 == 0 else N, N])
	var d2 := _fx("dot")
	_ok("aim: looking further out moves the dot out", d2.size() == 1 and (d2[0]["pos"] as Vector2).x > x0 + 32.0, "%.0f -> %s" % [x0, str(d2)])
	_ok("aim: the aim stays inside 0..AIM_N", game.lives[0].aim >= 0 and game.lives[0].aim <= Actor.AIM_N)
	# the echo replays it: next loop the echo's dot follows the same path
	var path0: Array = []
	_hall([], [["laser_pointer", 1]])
	_put(game.lives[0], V(3, 4))
	_put(game.lives[1], V(1, 1))
	_ticks(120, func(t):
		var fr := _use() if t == 30 else (Actor.aim_bits(4 if t < 10 else -1) if t < 10 or (t > 40 and t % 5 == 0) else N)
		if t > 30 and not _fx("dot").is_empty():
			path0.append(_fx("dot")[0]["pos"])
		return [fr, N])
	game._end_loop()
	game.start_turn()
	game.freeze_ticks = 0
	_put(game.ghosts[0], V(3, 4))
	game.ghosts[0].aim = 0
	_put(game.lives[0], V(1, 6))
	_put(game.lives[1], V(1, 1))
	var path1: Array = []
	_ticks(120, func(t):
		if t > 30 and not _fx("dot").is_empty():
			path1.append(_fx("dot")[0]["pos"])
		return [N, N])
	_ok("aim: the echo replays the aim with the dot (same dot path next loop)", path0.size() > 40 and path0 == path1,
		"(%d / %d points)" % [path0.size(), path1.size()])


# ---------------------------------------------------------------- 4 echo combo

func _echo_combo() -> void:
	_hall([_cat()], [["laser_pointer", 1]])
	_put(game.lives[0], V(3, 4))
	_put(game.lives[1], V(1, 1))
	_ticks(200, func(t): return [_use() if t == 5 else N, N])
	game._end_loop()
	game.start_turn()
	game.freeze_ticks = 0
	_put(game.ghosts[0], V(3, 4))
	_put(game.lives[0], V(17, 2))
	_put(game.lives[1], V(1, 1))
	var pounced := [false]
	var seen := [0.0]
	_ticks(200, func(t):
		if int(_g()["state"]) == GuardTypes.G_POUNCE:
			pounced[0] = true
		seen[0] = maxf(seen[0], float(_g()["sus"]))
		return [_walk(PI) if t >= 30 and t < 150 else N, N])     # A walks west past the busy cat
	_ok("echo: the echo replays the dot (no new charge) and the cat chases it again", pounced[0]
		and _fx("dot").is_empty() or pounced[0] and String(_fx("dot")[0]["by"]) == game.ghosts[0].tag)
	var cats: Array = game.level.combos.filter(func(c): return c["kind"] == "cat")
	_ok("echo combo: walking past the cat while it chases your echo's dot is a Cat-sitter", cats.size() == 1
		and EchoCombos.name_of("cat") == "Cat-sitter", str(game.level.combos))
	_ok("echo combo: and nobody got seen", seen[0] == 0.0 and not game.lives[0].cuffed)


# ---------------------------------------------------------------- 5 determinism

func _determinism() -> void:
	var runs: Array = []
	var lured := [false]
	for r in 2:
		_hall([{"type": "cat", "path": [[8, 3], [16, 3]], "speed": 1.2}], [["laser_pointer", 2]], [["laser_pointer", 1]])
		_put(game.lives[0], V(3, 4))
		_put(game.lives[1], V(3, 6))
		var hs: Array = []
		_ticks(600, func(t):
			hs.append(game.world_hash())
			if int(_g()["state"]) == GuardTypes.G_POUNCE:
				lured[0] = true
			var a := _use(0, _look(0.2 * sin(t * 0.05))) if t == 20 or t == 300 else _look(0.3 * sin(t * 0.04))
			var b := _use() if t == 150 else (_walk(0.0) if (t / 40) % 3 == 0 else _walk(PI * 0.5 if (t / 40) % 2 == 0 else -PI * 0.5))
			return [a, b])
		runs.append(hs)
	_ok("determinism: same inputs, same world hash every tick (a patrolling cat, two pointers)", runs[0] == runs[1]
		and runs[0].size() == 600 and lured[0])


# ---------------------------------------------------------------- 6 dealing

func _old_pick(t: int, s: int, daily: bool) -> int:
	s = s & LevelGen.SEED_MASK
	if daily:
		return 1 + Level.h3(s, "twist-daily", t) % 4
	if t < 2:
		return 0
	var h := Level.h3(s, "twist", t)
	if h % 100 >= (45 if t == 2 else 65):
		return 0
	return 1 + (h / 100) % 4


func _dealing() -> void:
	var same := true
	var cats := [0, 0, 0]
	for s in 1500:
		var sd := s * 7919 + 13
		for t in [0, 1, 2, 3]:
			for daily in [false, true]:
				var now := Twists.pick(t, sd, daily)
				if now == Twists.CAT:
					cats[2 if daily else (t - 2 if t >= 2 else 0)] += 1
				elif now != _old_pick(t, sd, daily):
					same = false
	_ok("deal: every seed without the cat keeps exactly the twist it had", same)
	_ok("deal: the cat comes in contracts (Mastermind, Legend) and dailies, never Casing / Pro contracts", cats[0] > 20 and cats[1] > 20 and cats[2] > 100
		and range(300).all(func(s): return Twists.pick(0, s) == 0 and Twists.pick(1, s) == 0), str(cats))
	# a layout that takes the cat: on the spine, a cat guard, the twist strip text
	var found := []
	for t in [0, 2]:
		for i in 30:
			var sd := (5151 + i * 7919) & LevelGen.SEED_MASK
			var d := LevelGen.generate(t, Twists.with_twist(sd, Twists.CAT), 2)
			if int(d.get("twist", {}).get("id", 0)) == Twists.CAT:
				found.append([t, sd, d])
				break
	_ok("deal: layouts take the cat twist (Casing and Mastermind)", found.size() == 2)
	for f in found:
		var d: Dictionary = f[2]
		var cg: Array = (d["guards"] as Array).filter(func(gd): return String(gd.get("type", "")) == "cat")
		var sp: Array = d["gen"]["spine"]
		_ok("deal: the twisted job has one cat on the spine (tier %d)" % f[0], cg.size() == 1
			and absi(int(cg[0]["path"][0][1]) - int(sp[2])) <= 1 and not Onboarding.mechanics(d).is_empty()
			and Onboarding.untaught(d).is_empty() and Onboarding.mechanics(d).has("cat"))
		var soft := LevelGen.generate(int(f[0]), Twists.with_twist(int(f[1]), Twists.CAT, true), 2)
		var sc: Array = (soft["guards"] as Array).filter(func(gd): return String(gd.get("type", "")) == "cat")
		_ok("deal: a softened cat sees less and strolls slower (tier %d)" % f[0], sc.size() == 1
			and float(sc[0]["range"]) < 5.0 and float(sc[0]["speed"]) < Twists.CAT_SPEED and bool(soft["twist"].get("soft", false)))
	if "--quick" in OS.get_cmdline_user_args():
		return
	# the fairness gate: a mode's cat twist (kept, like the Daily's) is dealt and the bots win it
	var t0 := Time.get_ticks_msec()
	var proven := 0
	var full_strength := 0
	var cases := [[0, 1, 4401], [0, 2, 9113], [1, 2, 2207], [2, 2, 3331]]
	for cs in cases:
		var res := LevelGen.deal_ex(int(cs[0]), int(cs[1]), int(cs[2]), true, 4, 0, -1, Twists.CAT)
		var full: int = res[0]
		var ok: bool = res[1] and Twists.of_seed(full) == Twists.CAT
		if ok:
			proven += 1
			if not Twists.soft_of(full):
				full_strength += 1
			# what is played (the scaled loop, the real cat) is won by the human-model bot too
			var d := LevelGen.generate(int(cs[0]), full, int(cs[1]))
			var r := LevelSolver.solve(d, int(cs[1]), {"human": true})
			_ok("deal: tier %d crew %d: the dealt cat job is won as played" % [cs[0], cs[1]], r.get("ok", false), str(r.get("reason", "")))
		print("   tier %d crew %d seed %d: %s%s" % [cs[0], cs[1], cs[2], "proven" if ok else "NOT proven", " (soft)" if ok and Twists.soft_of(full) else ""])
	_ok("deal: cat jobs are dealt and proven by the fairness solver (%d / %d, %d at full strength, %.0f s)" % [proven, cases.size(), full_strength,
		(Time.get_ticks_msec() - t0) / 1000.0], proven == cases.size())


# ---------------------------------------------------------------- 7 data

func _data() -> void:
	var it := Progression.item("laser_pointer")
	var mk := Progression.item(Gadgets.mk2_id("laser_pointer"))
	_ok("armory: the Laser Pointer is for sale from Crew Rank 2, with a Mk II", not it.is_empty() and int(it["price"]) == 50
		and String(it.get("req", "")) == "rank:2" and not mk.is_empty())
	var kc := Gear.encode_kit(1, [[Gadgets.gid("laser_pointer"), 3], [0, 0], [0, 0]], 1 << Gadgets.gid("laser_pointer"))
	var dk := Gear.decode_kit(kc)
	var gear := Gear.new(0, [0, kc])
	_ok("kit: the pointer survives the kit command (index %d, charges, Mk II bit)" % Gadgets.gid("laser_pointer"),
		Gadgets.gid("laser_pointer") == 16 and int(dk[0][0]) == 16 and int(dk[0][1]) == 3 and gear.has_mk2("laser_pointer")
		and gear.slot_id(1, 0) == "laser_pointer" and int(Gadgets.def("laser_pointer")["kit"]) == 1)
	_ok("kit: the older gadget indices didn't move", Gadgets.gid("sticky_goo") == 15 and Gadgets.gid("smoke_charge") == 1)
	_ok("coach: the cat's card, the pointer's coach line, the fail advice and the first-sight tip",
		Onboarding.COACH.has("cat") and Onboarding.card("laser_pointer")["rule"].begins_with("Point") and Onboarding.ADVICE.has("cat")
		and DesignHud.tip_text("cat") != "" and DesignHud.SIGHT_TIPS.has("cat"))
	var caps := true
	for txt in [Onboarding.COACH["cat"]["rule"], Onboarding.COACH["laser_pointer"]["rule"], DesignHud.tip_text("cat"),
			Twists.info(Twists.CAT)["line"], Twists.info(Twists.CAT)["name"], Gadgets.def("laser_pointer")["desc"],
			Gadgets.def("laser_pointer")["counter"], Gadgets.def("laser_pointer")["mk2_desc"], GuardTypes.info("cat")["tip"],
			EchoCombos.name_of("cat")]:
		var s := String(txt)
		if s == "" or s[0] != s[0].to_upper():
			caps = false
	_ok("text: every new UI line starts with a capital", caps)
	_ok("voice: the cat has its own voice set", GuardVoice.TYPES.has("cat") and GuardVoice.SETS.has("cat")
		and Sfx.EVENTS.has("cat_hey") and Sfx.EVENTS.has("meow") and Sfx.EVENTS.has("pointer"))
	_ok("looks: the cat's figure, the pointer's model within budget, its accent and FX kind", GuardModels.has_model("cat")
		and GadgetModels.tris("laser_pointer") > 0 and GadgetModels.tris("laser_pointer") < GadgetModels.TRI_BUDGET
		and GadgetModels.ACCENT.has("laser_pointer") and GadgetModels.FX_ID["dot"] == "laser_pointer", str(GadgetModels.tris("laser_pointer")))
	var m := GuardModels.make("cat")
	_ok("looks: the cat figure has the rig keys the renderer drives", m.has("head") and m.has("tail") and m.has("back_feet")
		and m.has("lids") and m.has("eyes") and String(m["kind"]) == "cat")
	(m["root"] as Node).free()
