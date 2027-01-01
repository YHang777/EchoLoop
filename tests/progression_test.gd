extends RefCounted
## Progression MVP tests (called from tests/run_tests.gd): every MVP item's effect in the
## real simulation, ghost replay of a gadget, the payout math, save/load and Heat.

var t          # the run_tests.gd SceneTree (game, _ok, _play, V)
var game
var N := Actor.NEUTRAL


func run(tests) -> void:
	t = tests
	game = t.game
	var prog: Progression = game.prog
	t._ok("the heists above ran with an EMPTY loadout (no tools, no kit, Heat 0)",
		prog.synced_code == 0 and game.level.gear != null and game.level.gear.code == 0)
	_lockpick_tools()
	_harness()
	_scanner()
	_smoke()
	_wedge()
	_trim_and_delay()
	_damper()
	_cell()
	_heat()
	_payout_math()
	_settle()
	_save_roundtrip()
	_net_code()
	load("res://tests/wardrobe_test.gd").new().run(t)   # wardrobe, crew perks, intel, save migration
	prog.reset_state()
	game.run_cmd("loadout", 0)


## Loads a heist with this loadout (as the "loadout" net command would).
func _with(level_idx: int, players: int, seats: Array, echo := 0, cell := false, heat := 0) -> void:
	game.run_cmd("loadout", Gear.encode(seats, echo, cell, heat))
	game.set_players(players)
	game.load_level(level_idx)


func _seat(tools := 0, smoke := 0, wedge := 0) -> Dictionary:
	return {"tools": tools, "smoke": smoke, "wedge": wedge}


func _lockpick_tools() -> void:
	_with(0, 1, [_seat(Gear.T_WRENCH)])
	var base := Lockpick.new()
	var lp := Lockpick.new()
	game.prog.tune_lockpick(lp, "A")
	t._ok("Tension Wrench Set: sweet spot 20% wider", absf(lp.width / base.width - 1.2) < 0.001 and not lp.mic,
		"(%.3f -> %.3f)" % [base.width, lp.width])
	_with(0, 1, [_seat(Gear.T_MIC)])
	lp = Lockpick.new()
	game.prog.tune_lockpick(lp, "A")
	lp.blind = true
	lp.needle = 0.0
	lp.dir = 1.0
	lp.update(0.1)
	var moved := lp.needle
	var ticks := 0
	lp.needle = 0.0
	for i in 400:
		lp.update(1.0 / 60.0)
		if lp.ticked:
			ticks += 1
			lp.ticked = false
	t._ok("Contact Mic: blind needle at x0.65 and it ticks in the sweet spot",
		absf(moved - lp.speed * 0.65 * 0.1) < 0.0001 and lp.mic and ticks >= 1, "(%d ticks)" % ticks)


## Speed with a gold bar, after reaching full speed.
func _gold_speed() -> float:
	game.start_turn()
	var a: Actor = game.lives[0]
	var gold: Dictionary = game.level.items.filter(func(it): return it["kind"] == "gold")[0]
	a.position = Level.center(Vector2i(10, 9))
	a.vel = Vector2.ZERO
	a.held = gold
	gold["carrier"] = a
	for i in 15:
		game.sim_tick([Actor.encode(1, 0, 0, false, false, false)])
	var x0 := a.position.x
	game.sim_tick([Actor.encode(1, 0, 0, false, false, false)])
	return (a.position.x - x0) / Actor.WALK


func _harness() -> void:
	_with(0, 1, [_seat()])
	var plain := _gold_speed()
	_with(0, 1, [_seat(Gear.T_HARNESS)])
	var harn := _gold_speed()
	t._ok("Carry Harness: gold bar 55% -> 73% speed", absf(plain - 0.55) < 0.03 and absf(harn - 0.73) < 0.03,
		"(%.2f -> %.2f)" % [plain, harn])


func _grab_loot_police() -> int:
	game.start_turn()
	var a: Actor = game.lives[0]
	var gold: Dictionary = game.level.items.filter(func(it): return it["kind"] == "gold")[0]
	gold["locked"] = false
	a.position = gold["pos"]
	game.sim_tick([Actor.encode(0, 0, 0, true, false, false)])
	return game.level.police_ticks


func _scanner() -> void:
	_with(0, 1, [_seat()])
	var plain := _grab_loot_police()
	_with(0, 1, [_seat(Gear.T_SCANNER)])
	var scan := _grab_loot_police()
	var base := int(float(game.levels[0]["police_seconds"]) * 60)
	t._ok("Police Scanner: police 4 s later", plain == base - 1 and scan == base + 4 * 60 - 1, "(%d -> %d ticks)" % [plain, scan])


func _smoke() -> void:
	# L3: a solo crook with 1 smoke charge throws it at 1 s, then tries again (no charge left)
	_with(2, 1, [_seat(0, 1)])
	game.start_turn()
	var a: Actor = game.lives[0]
	for i in 60:
		game.sim_tick([N])
	game.sim_tick([N | Gear.SMOKE])
	var cloud1: bool = game.level.gear.clouds.size() == 1
	var left1: int = game.level.gear.left(a, 0)
	game.sim_tick([N | Gear.SMOKE])
	var still_one: bool = game.level.gear.clouds.size() == 1
	var c: Dictionary = game.level.gear.clouds[0]
	var eye: Vector2 = c["pos"] + Vector2(-120, 0)
	var p: Vector2 = c["pos"] + Vector2(120, 0)
	var blind: bool = not game.level._sees(eye, 0.0, PI, 400.0, p)
	t._ok("Smoke Charge: one cloud per charge, and it blocks a guard's line of sight",
		cloud1 and left1 == 0 and still_one and blind, "(left %d)" % left1)
	# end the loop: the recording keeps the one real throw, not the failed second press
	while game.is_playing():
		game.sim_tick([N | Actor.END])
	var rec: Dictionary = game.recordings[0]
	var uses := Progression.count_uses([rec])
	t._ok("a failed gadget press is never recorded", uses[0] == 1, "(%d smoke bits)" % uses[0])
	# loop 2: the ghost throws it again at the same tick; the live player has no charge left
	game.start_turn()
	for i in 61:
		game.sim_tick([N])
	var ghost_threw: bool = game.level.gear.clouds.size() == 1 and int(game.level.gear.clouds[0]["until"]) == 60 + Gear.SMOKE_TICKS
	t._ok("ghost replay: Ghost A1 throws the smoke again (used once, used forever)", ghost_threw and
		game.level.gear.left(game.lives[0], 0) == 0, "(%d clouds)" % game.level.gear.clouds.size())
	var h0: int = game.world_hash()
	game.level.gear.clouds.append({"pos": Vector2(100, 100), "until": 9999})
	var h1: int = game.world_hash()
	game.level.gear.clouds.pop_back()
	t._ok("gadget state is part of world_hash()", h0 != h1 and game.world_hash() == h0)


func _wedge() -> void:
	# L1: A holds the mirror that keeps door d (ch 1) open; B wedges it; A lets go: it stays open
	for wedged in [false, true]:
		_with(0, 2, [_seat(), _seat(0, 0, 1 if wedged else 0)])
		game.start_turn()
		var a: Actor = game.lives[0]
		var b: Actor = game.lives[1]
		a.position = Level.center(Vector2i(2, 9))     # A holds the spring mirror: the beam opens d
		b.position = Level.center(Vector2i(18, 9))
		for i in 3:
			game.sim_tick([N | Actor.USE_HELD, N])
		var dr: Dictionary = game.level.doors.filter(func(d): return d["cell"] == Vector2i(18, 8))[0]
		var open_before: bool = dr["open"]
		game.sim_tick([N, N | Gear.WEDGE])
		a.position = Level.center(Vector2i(4, 13))
		b.position = Level.center(Vector2i(18, 10))
		for i in 5:
			game.sim_tick([N, N])
		if wedged:
			t._ok("Door Wedge: the door stays open after the plate is let go", open_before and dr["open"] and dr["wedged"])
		else:
			t._ok("no wedge: the door closes when the plate is let go", open_before and not dr["open"])


func _walk_loop(frames: int) -> void:
	game.start_turn()
	for i in frames:
		game.sim_tick([Actor.encode(0, 1, 0, false, false, false)])   # strafe right = south
	while game.is_playing():
		game.sim_tick([N | Actor.END])


func _trim_and_delay() -> void:
	_with(0, 1, [_seat()], 1)       # Echo Trim
	_walk_loop(120)
	var path: PackedVector2Array = game.recordings[0]["path"]
	game.run_cmd("trim", 0 * 100000 + 40)
	game.start_turn()
	for i in 100:
		game.sim_tick([N])
	var g: Actor = game.ghosts[0]
	t._ok("Echo Trim: the echo stops where it was cut and stands still", game.recordings[0]["frames"].size() == 40
		and g.position.distance_to(path[39]) < 0.01, "(%s vs %s)" % [g.position, path[39]])
	_with(0, 1, [_seat()], 2)       # Delay Line
	_walk_loop(120)
	var spawn: Vector2 = game.level.spawns["A"]
	game.run_cmd("delay", 0 * 100000 + 90)
	game.start_turn()
	for i in 89:
		game.sim_tick([N])
	var still: bool = game.ghosts[0].position.distance_to(spawn) < 0.01
	for i in 60:
		game.sim_tick([N])
	t._ok("Delay Line: the echo waits 1.5 s, then replays its run", still and game.ghosts[0].position.y > spawn.y + 20.0
		and game.recordings[0]["delay"] == 90)
	_with(0, 1, [_seat()], 0)       # no echo-tech: the command is ignored
	_walk_loop(60)
	game.run_cmd("trim", 30)
	t._ok("trim without Echo Trim slotted does nothing", game.recordings[0]["frames"].size() > 30)


func _damper() -> void:
	for damper in [false, true]:
		_with(0, 2, [_seat(), _seat()], 3 if damper else 0)
		_walk_loop(30)
		game.start_turn()
		game.level.cuff(game.ghosts[0], "the test")
		var first: int = game.level.police_ticks
		game.level.cuff(game.ghosts[1], "the test")
		var second: int = game.level.police_ticks
		if damper:
			t._ok("Paradox Damper: the first cuffed echo doesn't call the police, the second does", first == -1 and second > 0)
		else:
			t._ok("without the damper a cuffed echo calls the police", first > 0)


func _cell() -> void:
	_with(0, 1, [_seat()])
	var base: int = game.max_loops()
	_with(0, 1, [_seat()], 0, true)
	var more: int = game.max_loops()
	_with(0, 4, [_seat(), _seat(), _seat(), _seat()], 0, true)
	t._ok("Extra Loop Cell: +1 loop (never past the ghost cap)", more == base + 1 and game.max_loops() == 4,
		"(%d -> %d, 4p %d)" % [base, more, game.max_loops()])


func _heat() -> void:
	var police: Array = []
	var cam_period: Array = []
	var guards: Array = []
	for h in 6:
		_with(2, 1, [_seat()], 0, false, h)
		police.append(game.level.police_seconds())
		cam_period.append(snappedf(float(game.level.cams[0]["period"]), 0.01))
		guards.append(game.level.guards.size())
	var p0 := float(game.levels[2]["police_seconds"])
	t._ok("Heat 1: police 2 s sooner", police[0] == p0 and police[1] == p0 - 2.0, str(police))
	t._ok("Heat 2: cameras sweep 20% faster", is_equal_approx(cam_period[1] / cam_period[2], 1.2), str(cam_period))
	t._ok("Heat 3: one extra guard", guards[2] == 1 and guards[3] == 2 and guards[5] == 2, str(guards))
	# Heat 4: suspicion fills 25% faster (same watcher, same spot)
	var fills: Array = []
	for h in [0, 4]:
		_with(2, 1, [_seat()], 0, false, h)
		game.start_turn()
		var g: Dictionary = game.level.guards[0]
		var a: Actor = game.lives[0]
		a.position = (g["pos"] as Vector2) + (g["dir"] as Vector2) * 40.0
		game.level._actors = [a]
		game.level._detect([a])
		fills.append(float(game.level.guards[0]["sus"]))
	t._ok("Heat 4: guards notice you 25% faster", absf(fills[1] / fills[0] - 1.25) < 0.001, str(fills))
	# Heat 5: the terminal is offline for the first 10 s
	_with(0, 2, [_seat(), _seat()], 0, false, 5)
	game.start_turn()
	game.lives[1].position = Level.center(game.level.terminals[0])
	game.level._actors = game.lives
	var early = game.level.spotter_for(game.lives[0])
	game.level.tick = 600
	var later = game.level.spotter_for(game.lives[0])
	t._ok("Heat 5: lockdown, no spotter for the first 10 s", early == null and later == game.lives[1])


func _payout_math() -> void:
	# docs/PROGRESSION.md 1.2 example: heist 1 in 2 loops (par), diamond + 3 coins, alarm raised
	var p := Progression.compute_payout({"loot": 1000, "haul": 250, "coins": 3, "contract": 1.0, "heat": 0,
		"ghost_job": false, "clean": true, "no_cuffs": false, "cuffed": 0, "crew": 2})
	t._ok("payout: take 1280, Clean Plan +192, fence -320, net 1152, split 806 / 173 each",
		p["take"] == 1280 and p["bonus"]["Clean Plan"] == 192 and p["fence"] == 320 and p["net"] == 1152
		and p["fund"] == 806 and p["cut_each"] == 173, str(p))
	var q := Progression.compute_payout({"loot": 1000, "haul": 400, "coins": 0, "contract": 1.3, "heat": 2,
		"ghost_job": true, "clean": true, "no_cuffs": true, "cuffed": 1, "crew": 1})
	# gross = 1400 * 1.3 * 1.2 = 2184; bonuses 350 + 210 + 140; fence 546; bail 150
	t._ok("payout: contract x Heat multipliers, all bonuses, bail", q["gross"] == 2184 and q["bonus_sum"] == 700
		and q["fence"] == 546 and q["bail"] == 150 and q["net"] == 2188 and q["cut_each"] == 2188 - roundi(2188 * 0.7), str(q))


func _settle() -> void:
	var prog: Progression = game.prog
	prog.reset_state()
	prog.stock = {"smoke_charge": 3, "door_wedge": 1}
	# a first-loop bust (nothing kept, nothing gained) is free to walk away from: no Heat, kit kept
	_with(0, 1, [_seat(0, 2, 1)])
	game.start_turn()
	game.level.police_ticks = 1
	game.sim_tick([N])
	var busted1: bool = game.state_name() == "FAILED"
	var note1: String = prog.walk_away_note(game)
	game.load_level(0)    # walk away (restart)
	t._ok("loop-1 bust + walk away: free (no Heat, kit kept, no confirm note)", busted1 and prog.heat == 0
		and prog.stock["smoke_charge"] == 3 and prog.stock["door_wedge"] == 1 and note1 == "",
		"(heat %d, stock %s, note '%s')" % [prog.heat, str(prog.stock), note1])
	# a retried bust no longer sticks
	_with(0, 1, [_seat(0, 2, 1)])
	_walk_loop(30)
	game.start_turn()
	game.level.police_ticks = 1
	game.sim_tick([N])
	game.start_turn()     # retry the busted loop
	var unstuck: bool = not prog.attempt["busted"]
	# a bust after a kept loop that the crew walks away from: all kit brought is lost, Heat +2
	game.level.police_ticks = 1
	game.sim_tick([N])
	var busted: bool = game.state_name() == "FAILED" and prog.walk_away_note(game).contains("Heat +2")
	game.load_level(0)    # walk away (restart)
	t._ok("retrying a bust clears it", unstuck)
	t._ok("loop-2 bust + walk away: the kit you brought is lost, Heat +2", busted and prog.heat == 2
		and prog.stock["smoke_charge"] == 1 and prog.stock["door_wedge"] == 0 and prog.last_payout["result"] == "busted",
		"(heat %d, stock %s)" % [prog.heat, str(prog.stock)])
	# a clean win pays out: L1 duo in 2 loops
	prog.reset_state()
	var fund0 := prog.crew_fund
	game.run_cmd("loadout", 0)
	t._expect("L1 duo heist for the payout", 0, 2, t.ref_plans(0, 2)["loops"], "WON")
	var lp: Dictionary = prog.last_payout
	var q: Dictionary = lp.get("p", {})
	t._ok("a won heist pays the Crew Fund 70% and the Personal Cut 30% / crew, plus Rep",
		lp.get("result", "") == "won" and q["net"] > 0 and prog.crew_fund == fund0 + q["fund"]
		and prog.personal == q["cut_each"] and prog.rep == lp["rep"] and lp["first"] and lp["d"]["clean"],
		"(net %d, fund +%d, cut %d, rep %d)" % [q.get("net", 0), q.get("fund", 0), q.get("cut_each", 0), prog.rep])


func _save_roundtrip() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "intro_seen", true)
	cfg.set_value("settings", "fov", 74.0)
	cfg.set_value("stars", "0", 3)
	var a := Progression.new()
	a.persist = false
	a.load_from(cfg)
	a.crew_fund = 4321
	a.personal = 77
	a.rep = 512
	a.heat = 3
	a.owned = {"tension_wrench": true, "echo_trim": true}
	a.stock = {"smoke_charge": 2}
	a.loadout["seats"][0] = {"tools": ["tension_wrench"], "smoke": 2, "wedge": 0}
	a.loadout["echo"] = "echo_trim"
	a.save_to(cfg)
	var path := "user://test_progression_roundtrip.cfg"
	cfg.save(path)
	var cfg2 := ConfigFile.new()
	cfg2.load(path)
	var b := Progression.new()
	b.load_from(cfg2)
	t._ok("save/load round trip keeps wallet, items and loadout (an old smoke count migrates into kit slot 1)", b.crew_fund == 4321 and b.personal == 77 and b.rep == 512
		and b.heat == 3 and b.owned.has("echo_trim") and b.stock["smoke_charge"] == 2 and b.loadout["seats"][0]["tools"] == ["tension_wrench"]
		and b.loadout["seats"][0]["kit"][0] == ["smoke_charge", 2] and b.loadout["echo"] == "echo_trim" and b.local_code(1) == a.local_code(1))
	t._ok("...and leaves the save file's other sections alone", cfg2.get_value("progress", "intro_seen", false) == true
		and cfg2.get_value("settings", "fov", 0.0) == 74.0 and cfg2.get_value("stars", "0", 0) == 3)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	a.free()
	b.free()


func _net_code() -> void:
	var seats := [_seat(Gear.T_WRENCH | Gear.T_SCANNER, 2, 1), _seat(Gear.T_HARNESS), _seat(0, 0, 3), _seat(Gear.T_MIC, 1)]
	var code := Gear.encode(seats, 3, true, 4)
	var g := Gear.new(code)
	t._ok("the loadout code round-trips (4 seats, echo, cell, Heat)", g.tools == [9, 4, 0, 2, 0, 0] and g.smoke == [2, 0, 0, 1, 0, 0]
		and g.wedge == [1, 0, 3, 0, 0, 0] and g.echo_id() == "paradox_damper" and g.cell and g.heat == 4)
	game.run_cmd("loadout", code)
	game.set_players(1)
	game.load_level(1)
	t._ok("the \"loadout\" command decides the heist's gear on every PC", game.level.gear.code == code
		and game.snapshot().size() > 0)
	var catalog_ok: bool = Progression.CATALOG.size() == 66 and Progression.CATALOG.filter(func(it): return it["mvp"]).size() == 66
	t._ok("catalog: 66 items, every one works (design pass 2: 17 rank 10-30 unlocks added, 10 data-only items removed; the Laser Pointer and its Mk II)", catalog_ok, "(%d, %d)" % [Progression.CATALOG.size(),
		Progression.CATALOG.filter(func(it): return it["mvp"]).size()])
