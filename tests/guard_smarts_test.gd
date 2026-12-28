extends "res://tests/run_tests.gd"
## Sharper guards (scripts/guards/guard_smarts.gd), unit-level in the real game sim
## (game.sim_tick):
##   0. Every loop starts with identical patrols, whatever the last loop stirred up.
##   1. Notice evidence: an open key door in his cone -> "Huh?", a mark, he walks over, the
##      alert goes up; once a loop; shut the door and he sees nothing; out of range or a
##      plain level: nothing; an empty display case; a darted colleague (woken); the Radio
##      Chief radios it in (two steps).
##   2. Search as a team: a sighting calls up to two smart guards in earshot: one sweeps, one
##      holds a doorway; a plain guard doesn't join; the same picks every time; all go back.
##   3. Guard the cuffed: he stays by the cuffed crewmate for most of the window; walking up
##      in his sight gets you caught; a thrown lure draws him off and the rescue works.
## Run:  godot --headless --path . -s res://tests/guard_smarts_test.gd -- --no-save

var N := Actor.NEUTRAL
var H := Actor.NEUTRAL | Actor.USE_HELD

## Two rooms split by a wall with a key door 'L' at (9, 2). The guard paces row 3 of the west
## room facing the door; a gold bar sits on its display in the west room too.
const EV_ROOM := {
	"name": "T. Evidence room", "hint": "", "goal": "", "theme": "bank", "loop_seconds": 40, "police_seconds": 20,
	"max_loops": 3, "par": 2, "par_solo": 3, "sharp": true,
	"map": [
		"##################",
		"#........#......1#",
		"#........L......2#",
		"#........#.......#",
		"#........#.......#",
		"#......G.#.......#",
		"#........#.......#",
		"##################",
	],
	"guards": [{"path": [[3, 3], [7, 3]], "speed": 1.0, "range": 7.0, "fov": 70.0, "smart": true, "hear": 3.0}],
}

## Search room: a big hall, a door in the north wall at (11, 0) side (a lock), three guards.
const TEAM_ROOM := {
	"name": "T. Team room", "hint": "", "goal": "", "theme": "bank", "loop_seconds": 60, "police_seconds": 20,
	"max_loops": 3, "par": 2, "par_solo": 3, "sharp": true,
	"map": [
		"###########L##########",
		"#1...................#",
		"#2...................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"#....................#",
		"######################",
	],
	"guards": [
		{"path": [[14, 2], [19, 2]], "speed": 1.0, "range": 3.0, "fov": 60.0, "smart": true, "hear": 5.0},
		{"path": [[14, 6], [19, 6]], "speed": 1.0, "range": 3.0, "fov": 60.0, "smart": true, "hear": 5.0},
		{"path": [[9, 7], [12, 7]], "speed": 1.0, "range": 3.0, "fov": 60.0, "smart": true, "hear": 5.0},
	],
}


func _run_all() -> void:
	game.prog.persist = false
	var t0 := Time.get_ticks_msec()
	_patrol_invariant()
	_evidence_tests()
	_door_tip_tests()
	_team_tests()
	_ward_tests()
	print("guard smarts test: %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	print("ALL TESTS PASSED" if failures == 0 else "%d TEST(S) FAILED" % failures)
	quit(1 if failures > 0 else 0)


func _yaw(rad: float) -> int:
	return Actor.yaw_to_q(rad)


func _sharp(d: Dictionary, on: bool) -> Dictionary:
	var r := d.duplicate(true)
	r["sharp"] = on
	return r


func _poses() -> Array:
	var out: Array = []
	for g in game.level.guards:
		out.append([Vector2i((g["pos"] as Vector2) * 16.0), int(g["state"]), Vector2i((g["dir"] as Vector2) * 1000.0)])
	return out


# ---------------------------------------------------------------- 0. the loop-start invariant

func _patrol_invariant() -> void:
	# loop 1: stand still for 2 s (the reference), then stir everything up: B walks into the
	# guards (a near miss, the team search), A unlocks the north door and leaves it open
	var d0: Dictionary = TEAM_ROOM.duplicate(true)
	d0["grace"] = 1           # (B's walk-in is a near miss: the loop goes on)
	_room(d0, 2)
	var lv: Level = game.level
	var ref: Array = []
	var states := {}
	for i in 120:
		game.sim_tick([N, N])
		ref.append(_poses())
	var b: Actor = game.lives[1]
	_put(b, V(13, 3))
	lv.locks[0]["open"] = true
	lv.locks[0]["used"] = true
	for i in 1200:
		if not game.is_playing():
			break
		game.sim_tick([N, N])
		if lv.spots_forgiven > 0 and b.position.distance_to(Level.center(V(1, 8))) > 4.0:
			_put(b, V(1, 8))
		for g in lv.guards:
			states[Level.G_NAMES[g["state"]]] = true
	_ok("invariant: loop 1 stirred the guards up (search, ward or evidence)", states.has("sweep") or states.has("hold")
		or states.has("ward") or states.has("suspicious"), str(states.keys()))
	game._end_loop()
	game.start_turn()
	lv = game.level
	var clean: bool = lv.alert_lvl == 0 and lv.evidence_seen.is_empty() and lv.marks.is_empty() and not lv.locks[0]["open"]
	for g in lv.guards:
		clean = clean and int(g["state"]) == Level.G_PATROL and int(g["clock"]) == 0 and String(g["say"]) == "" \
			and int(g["ward"]) == -1
	_ok("invariant: a new loop starts calm (no alert, no evidence, every guard on his rounds at clock 0)", clean)
	var same := true
	var first_diff := -1
	for i in 120:
		game.sim_tick([N, N])
		if _poses() != ref[i]:
			same = false
			first_diff = i if first_diff < 0 else first_diff
	_ok("invariant: the next loop's patrols are identical to the last loop's start (2 s, every guard)", same,
		"first diff at tick %d" % first_diff)


# ---------------------------------------------------------------- 1. notice evidence

func _evidence_tests() -> void:
	_room(EV_ROOM, 1)
	var lv: Level = game.level
	var g: Dictionary = lv.guards[0]
	var a: Actor = game.lives[0]
	_put(a, V(15, 5))
	lv.locks[0]["open"] = true          # (as if A had just unlocked it and walked off)
	lv.locks[0]["used"] = true
	var huh := -1
	for i in 120:
		game.sim_tick([N])
		if int(g["state"]) == Level.G_SUSPICIOUS:
			huh = game.tick
			break
	_ok("evidence: an open key door in his cone: he stops (?) with a line and the door gets a mark",
		huh >= 0 and String(g["say"]) == "door" and lv.marks.size() == 1 and Level.cell_of(lv.marks[0]["pos"]) == V(9, 2),
		"state %s say %s marks %d" % [Level.G_NAMES[g["state"]], g["say"], lv.marks.size()])
	var beat := 0
	while int(g["state"]) == Level.G_SUSPICIOUS and beat < 200:
		game.sim_tick([N])
		beat += 1
	var closest := 999.0
	var back := false
	for i in 1200:
		game.sim_tick([N])
		closest = minf(closest, (g["pos"] as Vector2).distance_to(Level.center(V(9, 2))))
		if int(g["state"]) == Level.G_PATROL:
			back = true
			break
	_ok("evidence: a short Huh? beat (~0.9 s), then he walks up to the door, looks round and goes back",
		beat >= 45 and beat <= 60 and closest <= 1.2 * 32.0 and back, "beat %d closest %.1f tiles back %s" % [beat, closest / 32.0, back])
	_ok("evidence: the alert went up a step", lv.alert_lvl == 1, "alert %d" % lv.alert_lvl)
	var calm := true
	for i in 900:
		game.sim_tick([N])
		calm = calm and int(g["state"]) in [Level.G_PATROL, Level.G_RETURN]
	_ok("evidence: the same open door is noticed once a loop", calm and lv.alert_lvl == 1 and lv.marks.size() == 1)
	# the counter: shut it behind you
	_room(EV_ROOM, 1)
	lv = game.level
	g = lv.guards[0]
	a = game.lives[0]
	_put(a, V(10, 2))
	lv.locks[0]["open"] = true
	lv.locks[0]["used"] = true
	var face_w := Actor.encode(0, 0, _yaw(PI), false, false, false)
	game.sim_tick([face_w])
	var info: Dictionary = lv.interact_info(a)
	_ok("doors: by an unlocked door, the prompt offers to close it", String(info.get("verb", "")) == "close the door"
		and String(info.get("touch", "")) == "Close", str(info))
	game.sim_tick([face_w | Actor.INTERACT])
	var shut: bool = not lv.locks[0]["open"]
	calm = true
	for i in 600:
		game.sim_tick([face_w])
		calm = calm and int(g["state"]) == Level.G_PATROL
	_ok("doors: [use] shuts it behind you, and the guard walks past a shut door", shut and calm and lv.alert_lvl == 0
		and lv.marks.is_empty(), "shut %s calm %s" % [shut, calm])
	game.sim_tick([face_w | Actor.INTERACT])
	_ok("doors: [use] again opens it (no key needed once unlocked)", lv.locks[0]["open"])
	# a lever door (stays open with nobody on it) can be pulled shut too; a plate door can't
	var lever_room: Dictionary = EV_ROOM.duplicate(true)
	lever_room["map"][2] = "#........D......2#"
	lever_room["map"][4] = "#........#....v..#"
	lever_room["legend"] = {"D": {"type": "door", "ch": 4}, "v": {"type": "lever", "ch": 4}}
	_room(lever_room, 1)
	lv = game.level
	a = game.lives[0]
	_put(a, V(14, 4))
	game.sim_tick([Actor.encode(0, 0, _yaw(0.0), true, false, false)])
	var opened: bool = lv.doors[0]["open"]
	_put(a, V(10, 2))
	game.sim_tick([face_w])
	game.sim_tick([face_w | Actor.INTERACT])
	game.sim_tick([face_w])
	_ok("doors: a lever door left open can be pulled shut by hand (and stays shut)", opened and not lv.doors[0]["open"]
		and lv.doors[0]["shut"], "opened %s open %s" % [opened, lv.doors[0]["open"]])
	# not on a plain (non-sharp) level, nor out of his range
	_room(_sharp(EV_ROOM, false), 1)
	lv = game.level
	_put(game.lives[0], V(15, 5))
	lv.locks[0]["open"] = true
	calm = true
	for i in 300:
		game.sim_tick([N])
		calm = calm and int(lv.guards[0]["state"]) == Level.G_PATROL
	_ok("evidence: off on plain levels (Casing, training, the demo)", calm and lv.marks.is_empty())
	var short: Dictionary = EV_ROOM.duplicate(true)
	short["guards"][0]["range"] = 1.5
	_room(short, 1)
	lv = game.level
	_put(game.lives[0], V(15, 5))
	lv.locks[0]["open"] = true
	calm = true
	for i in 600:
		game.sim_tick([N])
		calm = calm and int(lv.guards[0]["state"]) == Level.G_PATROL
	_ok("evidence: only inside his own cone and range", calm and lv.marks.is_empty())
	# an empty display case
	_room(EV_ROOM, 1)
	lv = game.level
	_put(game.lives[0], V(15, 5))
	var gold: Dictionary = lv.items.filter(func(it): return it["kind"] == "gold")[0]
	gold["gone"] = true
	var said := ""
	for i in 400:
		game.sim_tick([N])
		if String(lv.guards[0]["say"]) != "":
			said = String(lv.guards[0]["say"])
			break
	_ok("evidence: an empty display case: 'The case is empty!'", said == "case" and lv.marks.size() == 1, said)
	# a darted colleague: he goes over and wakes him
	var duo: Dictionary = EV_ROOM.duplicate(true)
	duo["guards"].append({"post": [6, 5], "face": 180.0, "range": 3.0, "fov": 60.0, "smart": false})
	_room(duo, 1)
	lv = game.level
	_put(game.lives[0], V(15, 5))
	lv.guards[1]["sleep_t"] = 1800
	said = ""
	var woke := false
	for i in 900:
		game.sim_tick([N])
		if said == "" and String(lv.guards[0]["say"]) != "":
			said = String(lv.guards[0]["say"])
		if int(lv.guards[1]["sleep_t"]) <= 1 and said != "":
			woke = true
			break
	_ok("evidence: a darted colleague: 'Hey! Wake up!', he walks over and wakes him", said == "colleague" and woke,
		"said %s sleep_t %d" % [said, lv.guards[1]["sleep_t"]])
	# the Radio Chief radios it in: two steps
	var chief: Dictionary = EV_ROOM.duplicate(true)
	chief["guards"][0]["type"] = "chief"
	_room(chief, 1)
	lv = game.level
	_put(game.lives[0], V(15, 5))
	lv.locks[0]["open"] = true
	for i in 1200:
		game.sim_tick([N])
		if lv.alert_lvl > 0 and int(lv.guards[0]["state"]) in [Level.G_RETURN, Level.G_PATROL]:
			break
	_ok("evidence: the Radio Chief radios it in (alert +2)", lv.alert_lvl == 2, "alert %d" % lv.alert_lvl)
	var k0 := GuardSmarts.sus_k(lv)
	_ok("evidence: alert makes suspicion fill faster (x1.4 at 2)", absf(k0 - 1.4) < 0.001, str(k0))


## The first-time door tip (DesignHud._door_check, presentation only): walking through a door
## left open on a sharp level, or a guard finding one, raises it once per save.
func _door_tip_tests() -> void:
	var seen0: Dictionary = game.prog.coach_seen.duplicate()
	var touch0 := [Touch.on, Touch.last]
	game.prog.coach_seen.erase("door_shut")
	var walk := func(sharp: bool) -> DesignHud:
		_room(_sharp(EV_ROOM, sharp), 1)
		var lv: Level = game.level
		lv.guards[0]["range"] = 0.0          # (he sees nothing: only the walk can raise it)
		lv.locks[0]["open"] = true
		lv.locks[0]["used"] = true
		var a: Actor = game.lives[0]
		_put(a, V(11, 2))
		var dh := DesignHud.new()
		dh.game = game
		var west := Actor.encode(1, 0, _yaw(PI), false, false, false)
		for i in 150:
			game.sim_tick([west])
			dh._door_check(game.local_view(), float(i) / 60.0)
		return dh
	var dh: DesignHud = walk.call(true)
	_ok("door tip: walking through a door left open on a sharp level raises it, at the door, once per save",
		dh._sight_kind == "door_shut" and dh._sight_cell == V(9, 2) and game.prog.coach_seen.has("door_shut")
		and game.lives[0].cell().x < 9, "kind %s cell %s at %s" % [dh._sight_kind, dh._sight_cell, game.lives[0].cell()])
	dh.free()
	dh = walk.call(true)
	_ok("door tip: never twice (the seen-tips save)", dh._sight_kind == "")
	dh.free()
	game.prog.coach_seen.erase("door_shut")
	dh = walk.call(false)
	_ok("door tip: not on a plain level", dh._sight_kind == "" and not game.prog.coach_seen.has("door_shut"))
	dh.free()
	# a guard finds it first: the tip comes with his mark, wherever you are
	_room(EV_ROOM, 1)
	var lv: Level = game.level
	_put(game.lives[0], V(15, 5))
	lv.locks[0]["open"] = true
	lv.locks[0]["used"] = true
	dh = DesignHud.new()
	dh.game = game
	for i in 120:
		game.sim_tick([N])
		dh._door_check(game.local_view(), float(i) / 60.0)
		if not lv.marks.is_empty():
			break
	_ok("door tip: or the first time a guard finds an open door", dh._sight_kind == "door_shut" and dh._sight_cell == V(9, 2),
		"kind %s marks %d" % [dh._sight_kind, lv.marks.size()])
	# every tip card closes: its × (or H in a heist) hides it before its time is up (a
	# tutorial beat stays closed for that beat, a first-sight tip ends early)
	var t_at: float = dh._sight_at + 0.05
	dh._collect(t_at)
	dh._collect(t_at + 0.5)      # (faded in)
	var had: int = dh._tips.size()
	var tid: String = String(dh._tips[0][4]) if had > 0 else ""
	dh.close_tip(tid)
	dh._collect(t_at + 0.6)
	dh._collect(t_at + 1.2)
	var still := dh._tips.filter(func(t): return String(t[4]) == tid)
	_ok("tips: a shown tip has a close id, and closing it hides it", had >= 1 and tid != "" and still.is_empty(),
		"had %d id %s left %s" % [had, tid, dh._tips])
	dh.free()
	Touch.last = false
	var keys := DesignHud.tip_text("door_shut")
	Touch.on = true
	Touch.last = true
	var tap := DesignHud.tip_text("door_shut")
	Touch.on = touch0[0]
	Touch.last = touch0[1]
	_ok("door tip: the keyboard and touch wording", keys == "Close doors behind you. Guards notice doors left open. Press E to shut it."
		and tap.contains("Tap Close") and tap.begins_with("Close doors"), tap)
	game.prog.coach_seen = seen0


# ---------------------------------------------------------------- 2. search as a team

func _team_run(plain_third: bool) -> Array:
	var d: Dictionary = TEAM_ROOM.duplicate(true)
	if plain_third:
		d["guards"][2]["smart"] = false
	_room(d, 1)
	var lv: Level = game.level
	_put(game.lives[0], V(2, 8))
	var g0: Dictionary = lv.guards[0]
	for i in 30:
		game.sim_tick([N])
	g0["saw"] = true          # (half-seen, then gone: Ghost Bait, a sighting)
	g0["sus"] = 0.6
	g0["last_seen"] = Level.center(V(15, 4))
	game.sim_tick([N])
	var trace: Array = []
	var roles: Array = []
	for g in lv.guards:
		roles.append(Level.G_NAMES[g["state"]])
	var max_away := 0
	var held_at := Vector2i(-1, -1)
	for i in 60 * 50:
		game.sim_tick([N])
		trace.append(_poses())
		var away := 0
		for g in lv.guards:
			if int(g["state"]) != Level.G_PATROL:
				away += 1
			if int(g["state"]) == GuardSmarts.G_HOLD and int(g["ri"]) >= (g["route"] as Array).size():
				held_at = Level.cell_of(g["pos"])
		max_away = maxi(max_away, away)
		if i > 60 and away == 0:
			break
	var home := true
	for g in lv.guards:
		home = home and int(g["state"]) == Level.G_PATROL
	return [roles, trace, held_at, home, max_away]


func _team_tests() -> void:
	var r1 := _team_run(false)
	var roles: Array = r1[0]
	_ok("team: a sighting calls two smart guards in earshot: one sweeps, one holds", roles[0] == "suspicious"
		and roles.has("sweep") and roles.has("hold"), str(roles))
	var held: Vector2i = r1[2]
	_ok("team: the holder covers the doorway by the spot", held.y == 1 and absi(held.x - 11) <= 0, str(held))
	_ok("team: all of them go back to their rounds", r1[3], "max away %d" % r1[4])
	var r2 := _team_run(false)
	_ok("team: the same picks and routes every time (fixed search order)", r1[0] == r2[0] and r1[1] == r2[1])
	var r3 := _team_run(true)
	_ok("team: a plain guard doesn't join (only one helper: he holds the door)", not (r3[0] as Array).has("sweep")
		and r3[0][2] == "patrol" and (r3[0] as Array).has("hold"), str(r3[0]))


# ---------------------------------------------------------------- 3. guard the cuffed

## Duo in the guard room (sharp): B walks into the guard's view and is caught.
func _caught_b(d: Dictionary) -> void:
	_room(d, 2)
	var b: Actor = game.lives[1]
	_put(b, V(16, 2))
	_put(game.lives[0], V(3, 8))
	for i in 90:
		game.sim_tick([N, N])
		if b.cuffed:
			break


func _ward_tests() -> void:
	var sharp := _sharp(GUARD_ROOM, true)
	_caught_b(sharp)
	var lv: Level = game.level
	var g: Dictionary = lv.guards[0]
	var b: Actor = game.lives[1]
	_ok("ward: B caught: the guard stands over them", b.cuffed and int(g["state"]) == GuardSmarts.G_WARD and String(g["say"]) == "ward",
		Level.G_NAMES[g["state"]])
	var near := 0
	var total := 0
	var far := 0.0
	for i in int(Level.CUFF_HOLD_S * 60) - 60:
		game.sim_tick([N, N])
		total += 1
		var d: float = (g["pos"] as Vector2).distance_to(b.position)
		far = maxf(far, d)
		if d <= 3.0 * 32.0 and int(g["state"]) == GuardSmarts.G_WARD:
			near += 1
	_ok("ward: he stays within 3 tiles for most of the 7 s window, then goes back", near >= GuardSmarts.WARD_TICKS - 30
		and int(g["state"]) in [Level.G_RETURN, Level.G_PATROL], "near %d of %d ticks, max %.1f tiles, now %s" % [near, total,
			far / 32.0, Level.G_NAMES[g["state"]]])
	_caught_b(_sharp(GUARD_ROOM, false))
	_ok("ward: off on plain levels (he walks on)", int(game.level.guards[0]["state"]) != GuardSmarts.G_WARD)
	# a plain walk-up in his sight: caught too
	_caught_b(sharp)
	lv = game.level
	var a: Actor = game.lives[0]
	b = game.lives[1]
	_put(a, V(16, 5))
	var caught := false
	for i in 400:
		if not game.is_playing():
			break
		var to := b.position - a.position
		var f := Actor.encode(1 if to.length() > 30.0 else 0, 0, _yaw(DMath.angle(to)), false, false, false) | Actor.USE_HELD
		game.sim_tick([f, N])
		if a.cuffed:
			caught = true
			break
	_ok("ward: walking up to free them in his sight gets you caught too", caught and b.cuffed)
	# a lure: A throws the key away from B, the guard goes to look, A frees B
	var kr: Dictionary = sharp.duplicate(true)
	kr["map"][8] = "#..K.................#"
	_caught_b(kr)
	lv = game.level
	a = game.lives[0]
	b = game.lives[1]
	g = lv.guards[0]
	var key: Dictionary = lv.items.filter(func(it): return it["kind"] == "key")[0]
	# (the test spends its own ticks setting up the throw: the clock is topped up so it tests the lure, not A's walk)
	for k in lv.cuff_left:
		lv.cuff_left[k] = 60 * 20
	_put(a, Level.cell_of(key["pos"]))
	game.sim_tick([Actor.encode(0, 0, 0, true, false, false), N])
	var radio_wait := 0
	while int(g["radio_t"]) > 0 and radio_wait < 200:      # (his walkie-talkie first)
		game.sim_tick([N, N])
		radio_wait += 1
	# from (10, 8) a throw east-north-east lands about 6 tiles off, within his ears, 4.5 tiles from B
	_put(a, V(10, 8))
	var aim := DMath.angle(Vector2(1.0, -0.25))
	game.sim_tick([Actor.encode(0, 0, _yaw(aim), false, false, false), N])
	var land: Vector2 = lv.throw_path(a)["land"]
	game.sim_tick([Actor.encode(0, 0, _yaw(aim), false, true, false), N])
	var lured := false
	for i in 120:
		game.sim_tick([N, N])
		if int(g["state"]) in [Level.G_SUSPICIOUS, Level.G_INVESTIGATE]:
			lured = true
			break
	_ok("ward: a thrown lure draws him off the cuffed crewmate", lured, "landed %s, he is %s" % [Level.cell_of(land), Level.G_NAMES[g["state"]]])
	var freed := false
	for i in 600:
		if not game.is_playing():
			break
		var to := b.position - a.position
		var close := to.length() <= 30.0
		var f := Actor.encode(0 if close else 1, 0, _yaw(DMath.angle(to)), false, false, false) | (Actor.USE_HELD if close else 0)
		game.sim_tick([f, N])
		if not b.cuffed:
			freed = true
			break
	_ok("ward: while he's off looking, a teammate frees them", freed and not a.cuffed, "a cuffed %s b cuffed %s" % [a.cuffed, b.cuffed])
	# a dart: he naps where he stands (eyes shut) and the rescue goes through
	_caught_b(sharp)
	lv = game.level
	a = game.lives[0]
	b = game.lives[1]
	g = lv.guards[0]
	_put(a, V(16, 5))
	g["sleep_t"] = 300             # (what the tranquilliser dart does: Gadgets)
	freed = false
	for i in 400:
		if not game.is_playing():
			break
		var to := b.position - a.position
		var close := to.length() <= 30.0
		game.sim_tick([Actor.encode(0 if close else 1, 0, _yaw(DMath.angle(to)), false, false, false) | (Actor.USE_HELD if close else 0), N])
		if not b.cuffed:
			freed = true
			break
	_ok("ward: a darted guard can't stop the rescue", freed and not a.cuffed)
