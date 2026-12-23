extends RefCounted
## Design pass 2: the rank 10-30 unlocks each do what they say in the real simulation
## (called from tests/run_tests.gd). Sim items ride in the kit codes (Gear.X_* / Gear.C_*).

var t          # the run_tests.gd SceneTree (game, _ok, _room, _put, _ticks, V)
var game

const ROOM := {
	"name": "T. Items room", "hint": "", "goal": "", "theme": "bank", "loop_seconds": 30, "police_seconds": 20,
	"max_loops": 4, "par": 2, "par_solo": 3,
	"map": [
		"##########",
		"#1.......#",
		"#2...$...#",
		"####a#####",
		"#....p..X#",
		"##########",
	],
	"legend": {"p": {"type": "plate", "ch": 1}, "a": {"type": "door", "ch": 1}},
}


func _with(bits_a: int, bits_b := 0) -> void:
	game.run_cmd("loadout", 0)
	game.run_cmd("kit", Gear.encode_kit(0, [], 0, bits_a))
	game.run_cmd("kit", Gear.encode_kit(1, [], 0, bits_b))
	t._room(ROOM, 2)


func run(tests) -> void:
	t = tests
	game = t.game
	var N := Actor.NEUTRAL
	# kit codes carry the bits, in the hash
	_with(Gear.X_SOLES | Gear.C_BENT)
	var g: Gear = game.level.gear
	t._ok("items: kit codes carry per-seat bits and crew bits", g.has_x("A", Gear.X_SOLES) and not g.has_x("B", Gear.X_SOLES)
		and g.crew_has(Gear.C_BENT) and not g.crew_has(Gear.C_TIP))
	# Soft Soles: meters fill 25% slower on you
	var a: Actor = game.lives[0]
	var b: Actor = game.lives[1]
	t._ok("Soft Soles: guards' meters fill 25% slower on you", absf(g.sus_mult(a) / g.sus_mult(b) - Gear.SOLES_FILL) < 0.001,
		"(%.3f vs %.3f)" % [g.sus_mult(a), g.sus_mult(b)])
	# Bent Cop: police 8 s later
	var pol_bent: float = game.level.police_seconds()
	_with(0)
	var pol0: float = game.level.police_seconds()
	t._ok("Bent Cop: the police take 8 s longer", absf(pol_bent - pol0 - Gear.BENT_COP_S) < 0.01, "(%.1f vs %.1f)" % [pol_bent, pol0])
	var gems0: int = game.level.items.filter(func(it): return it["kind"] == "gem").size()
	var loop0: int = game.loop_ticks
	# Light Feet / Quick Hands
	_with(Gear.X_LIGHT | Gear.X_QUICK | Gear.C_TIP | Gear.C_STRETCH | Gear.C_INSIDE)
	a = game.lives[0]
	b = game.lives[1]
	t._ok("Light Feet: 5% faster with empty hands", absf(game.level.speed_mult(a) / game.level.speed_mult(b) - 1.05) < 0.001)
	t._ok("Quick Hands: snatch / rescue reach +50%", game.level._reach_k(a) == 1.5 and game.level._reach_k(b) == 1.0)
	# Hot Tip / Loop Stretcher / Inside Man
	var gems1: int = game.level.items.filter(func(it): return it["kind"] == "gem").size()
	t._ok("Hot Tip: one extra diamond next to the safe", gems1 == gems0 + 1, "(%d -> %d)" % [gems0, gems1])
	t._ok("Loop Stretcher: +5 s on the loop", game.loop_ticks - loop0 == int(Gear.STRETCH_S * 60), "(%d -> %d)" % [loop0, game.loop_ticks])
	t._ok("Inside Man: the door nearest the spawn starts wedged", game.level.doors.any(func(dr): return dr.get("wedged", false)))
	# Shoulder Pads: shove cooldown 0.45 s
	_with(Gear.X_PADS)
	a = game.lives[0]
	b = game.lives[1]
	t._put(a, t.V(3, 1))
	t._put(b, t.V(4, 1))
	game.sim_tick([Actor.encode(0, 0, Actor.yaw_to_q(0.0), false, true, false), N])
	t._ok("Shoulder Pads: shove again after 0.45 s (was 0.75 s)", a.shove_cd == 27 or a.shove_cd == 26, "(cd %d)" % a.shove_cd)
	# Pitching Arm Brace: throws fly 35% further
	var flies: Array = []
	for bits in [0, Gear.X_BRACE]:
		_with(bits)
		a = game.lives[0]
		t._put(a, t.V(1, 1))
		var it: Dictionary = game.level._make_item("key", a.cell())
		game.level.items.append(it)
		it["carrier"] = a
		a.held = it
		game.sim_tick([Actor.encode(0, 0, Actor.yaw_to_q(0.0), false, true, false), N])
		flies.append(float(it["fly_total"]))
	t._ok("Pitching Arm Brace: throws go 35% further", absf(flies[1] / flies[0] - 1.35) < 0.01, str(flies))
	# Thermal Drill: hold E at the locked safe 12 s -> open, loud every second
	_with(Gear.X_DRILL)
	a = game.lives[0]
	var safe: Dictionary = game.level.items.filter(func(x): return x["kind"] == "loot")[0]
	t._put(a, t.V(4, 2))
	var loud := 0
	for i in Gear.DRILL_TICKS + 2:
		game.sim_tick([Actor.encode(0, 0, Actor.yaw_to_q(0.0), false, false, false) | Actor.USE_HELD, N])
		loud += game.level.noises.size()
	t._ok("Thermal Drill: 12 s of holding E opens the safe, noisy every second", not safe["locked"] and loud >= 10, "(locked %s, noises %d)" % [safe["locked"], loud])
	_with(0)
	a = game.lives[0]
	safe = game.level.items.filter(func(x): return x["kind"] == "loot")[0]
	t._put(a, t.V(4, 2))
	t._ticks(Gear.DRILL_TICKS + 2, func(_t): return [Actor.encode(0, 0, Actor.yaw_to_q(0.0), false, false, false) | Actor.USE_HELD, N])
	t._ok("...and without the drill, holding E does nothing to it", safe["locked"])
	# Residual Copy: end a loop holding a key -> a copy waits at your spawn
	game.run_cmd("loadout", Gear.encode([{}, {}], Gear.ECHO_IDS.find("residual_copy"), false, 0))
	t._room(ROOM, 2)
	a = game.lives[0]
	var key: Dictionary = game.level._make_item("key", a.cell())
	game.level.items.append(key)
	key["carrier"] = a
	a.held = key
	game.sim_tick([N, N])
	game._end_loop()
	game.start_turn()
	var copies: Array = game.level.items.filter(func(x): return x.get("residual", false))
	t._ok("Residual Copy: a key held at the loop's end waits at your spawn next loop", copies.size() == 1
		and String(copies[0]["kind"]) == "key" and Level.cell_of(copies[0]["pos"]) == Level.cell_of(game.level.spawns["A"]))
	# Ghost Whisperer: your echoes' sprints are silent
	var g2 := {"pos": Level.center(t.V(5, 1)), "smart": false, "hear": 0.0, "type": "guard"}
	_with(Gear.X_WHISPER)
	var ghost: Actor = game.lives[0]
	ghost.position = Level.center(t.V(3, 1))
	ghost.sprinting = true
	ghost.is_ghost = true
	var heard_whisper = game.level._sprint_heard(g2, [ghost])
	_with(0)
	ghost = game.lives[0]
	ghost.position = Level.center(t.V(3, 1))
	ghost.sprinting = true
	ghost.is_ghost = true
	var heard_plain = game.level._sprint_heard(g2, [ghost])
	t._ok("Ghost Whisperer: guards never hear your echoes sprint", heard_whisper == null and heard_plain == ghost)
	ghost.is_ghost = false
	# Partial Combination / Steady Rig (the lock-pick runs on the cracker's PC)
	var lp := Lockpick.new()
	lp.start_at(1)
	t._ok("Partial Combination: the lock-pick starts with its first pin set", lp.pin == 1)
	# Silver Tongue: the fence takes 5% less (settle passes "fence" when the perk is owned)
	var f0: int = Progression.compute_payout({"loot": 1000})["fence"]
	var f1: int = Progression.compute_payout({"loot": 1000, "fence": Progression.FENCE_CUT - 0.05})["fence"]
	t._ok("Silver Tongue: the fence takes 5% less", f0 - f1 == 50, "(%d -> %d)" % [f0, f1])
	t._ok("catalog: every item is a working item (no data-only entries)", Progression.CATALOG.all(func(it): return it["mvp"]))
	var track := Progression.unlock_track()
	var ranks := {}
	for u in track:
		ranks[int(u["rank"])] = true
	var top := 0
	for r in ranks:
		top = maxi(top, int(r))
	t._ok("unlock track: unlocks keep coming up to Rank 27", top >= 27 and ranks.size() >= 15, "(%d ranks, top %d)" % [ranks.size(), top])
	_onboarding()
	game.run_cmd("loadout", 0)
	game.run_cmd("kit", Gear.encode_kit(0, [], 0, 0))
	game.run_cmd("kit", Gear.encode_kit(1, [], 0, 0))


## Onboarding data: every mechanic a job can show has a coach card; cards show once; the
## fail card has advice and a culprit; an idle loop is recognised.
func _onboarding() -> void:
	var bad := ""
	var seen_kinds := {}
	for tier in LevelGen.TIER_COUNT:
		for i in 12:
			var d: Dictionary = LevelGen.generate(tier, (i * 7919 + 33 + tier) & LevelGen.SEED_MASK, 1 + i % 4)
			for id in Onboarding.mechanics(d):
				seen_kinds[id] = true
			if not Onboarding.untaught(d).is_empty():
				bad = "%s seed %d: %s" % [LevelGen.TIERS[tier]["name"], i, Onboarding.untaught(d)]
	for h in 4:
		if not Onboarding.untaught(game.levels[h]).is_empty():
			bad = "H%d: %s" % [h + 1, Onboarding.untaught(game.levels[h])]
	t._ok("coach cards: every mechanic on 48 dealt jobs and the 4 heists has a card (%d kinds seen)" % seen_kinds.size(), bad == "", bad)
	for gid in Gadgets.IDS:
		if gid != "" and Onboarding.card(gid).is_empty():
			bad = gid
	t._ok("coach cards: every gadget has one", bad == "", bad)
	var h1: Dictionary = game.levels[0]
	var first := Onboarding.new_cards(h1, {}, ["smoke_charge"], 2)
	var ids: Array = first.map(func(c): return c["id"])
	var seen := {}
	for id in ids:
		seen[id] = true
	t._ok("coach cards: heist 1 shows the plate, the mirror and your gadget once, then never again",
		ids.has("plate") and ids.has("mirror") and ids.has("smoke_charge") and Onboarding.new_cards(h1, seen, ["smoke_charge"], 2).is_empty(), str(ids))
	var fi := Onboarding.fail_info({"cause": "laser", "by": "a laser", "at": Vector2(100, 60), "ghost": false})
	t._ok("fail card: a laser catch gives advice and the laser's cell", fi["cause"] == "laser" and String(fi["advice"]) != ""
		and fi["cell"] == Level.cell_of(Vector2(100, 60)))
	var fp := Onboarding.fail_info({"cause": "police", "alarm": "theft"})
	t._ok("fail card: police after the theft alarm says plan the getaway", String(fp["advice"]).contains("loot"))
	var idle := PackedInt32Array([Actor.NEUTRAL, Actor.NEUTRAL])
	var busy := PackedInt32Array([Actor.NEUTRAL, Actor.NEUTRAL | Actor.USE_HELD])
	var still := PackedVector2Array([Vector2(48, 48), Vector2(50, 48)])
	var moved := PackedVector2Array([Vector2(48, 48), Vector2(200, 48)])
	t._ok("idle loops: standing at the spawn doing nothing is idle; any action or a walk isn't",
		Onboarding.is_idle(idle, still) and not Onboarding.is_idle(busy, still) and not Onboarding.is_idle(idle, moved))
