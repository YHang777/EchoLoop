extends "res://tests/run_tests.gd"
## Game modes (scripts/modes.gd, docs/MODES.md): daily / weekly seeds, contract modifiers in
## the simulation, the crime spree flow, rewards and mastery, save robustness, and that a
## client can't force a mode, a modifier or a seed. Headless, never touches the real save.
##   godot --headless --path . -s res://tests/modes_test.gd -- --no-save

var t_start := 0
const DAY := 20800        # a fixed UTC day (2026-12-12, a Saturday) so the test never depends on the clock


func _run_all() -> void:
	t_start = Time.get_ticks_msec()
	game.prog.persist = false
	game.persist_save = false
	game.modes.day_override = DAY
	print("== daily / weekly seeds")
	_seeds()
	print("== modifiers in the simulation")
	_modifiers()
	print("== crime spree")
	_spree()
	print("== rewards, mastery, boards")
	_rewards()
	print("== save robustness")
	_save()
	print("== a client can't force a mode or a seed")
	_client()
	print("== solo: a proven daily job")
	_solo_daily()
	game.modes.apply_code(0)
	game.run_cmd("loadout", 0)
	print("modes suite: %.1f s" % ((Time.get_ticks_msec() - t_start) / 1000.0))
	print("ALL MODES TESTS PASSED" if failures == 0 else "%d MODES TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


func _load_mode(code: int, job: int, crew := 1) -> int:
	game.set_players(crew)
	game.run_cmd("mode", code)
	var got := [-1]
	game.with_level_arg(job, func(a: int) -> void: got[0] = a, true)
	game.run_cmd("level", got[0])
	return got[0]


# ---------------------------------------------------------------- seeds

func _seeds() -> void:
	var md: Modes = game.modes
	var same := Modes.daily_seed(DAY) == Modes.daily_seed(DAY) and Modes.daily_mods(DAY) == Modes.daily_mods(DAY)
	var differ := 0
	for d in range(DAY, DAY + 14):
		if Modes.daily_seed(d) != Modes.daily_seed(d + 1):
			differ += 1
	_ok("daily: the same UTC day gives the same seed and modifiers; days differ", same and differ >= 13)
	var wk := Modes.week_of(DAY)
	var week_same := true
	for d in range(DAY - 10, DAY + 10):
		if Modes.week_of(d) == wk:
			week_same = week_same and Modes.weekly_seed(Modes.week_of(d)) == Modes.weekly_seed(wk)
	_ok("weekly: every day of the week deals the same heist; weeks start on Monday", week_same
		and Modes.weekday(Modes.week_of(DAY) * 7 - 3) == 0 and Modes.week_of(DAY + 7) == wk + 1)
	var n_mods := Modes.mod_list(Modes.daily_mods(DAY)).size()
	_ok("daily modifiers: 1 on weekdays, 2 at the weekend; weekly always 2", n_mods == (2 if Modes.weekday(DAY) >= 5 else 1)
		and Modes.mod_list(Modes.daily_mods(DAY + 2)).size() == (2 if Modes.weekday(DAY + 2) >= 5 else 1)
		and Modes.mod_list(Modes.weekly_mods(wk)).size() == 2)
	_ok("share code: stable text for the day", Modes.share_code(Modes.DAILY, DAY) == Modes.share_code(Modes.DAILY, DAY)
		and Modes.share_code(Modes.DAILY, DAY).begins_with("D" + Modes.date_text(DAY).replace("-", "")), Modes.share_code(Modes.DAILY, DAY))
	# the deal itself: the host's random seed is replaced by the date's
	game.deal_solves = false
	var code := md.code_for(Modes.DAILY)
	var a1 := _load_mode(code, LevelGen.JOB0 + 3)        # asks Legend: the mode's job is dealt instead
	var h1: int = game.world_hash()
	var a2 := _load_mode(code, LevelGen.JOB0)
	_ok("daily deal: whatever difficulty is asked, everyone gets the day's job and seed", a1 == a2
		and (a1 & 255) == LevelGen.JOB0 + Modes.daily_tier(DAY) and ((a1 >> 8) & LevelGen.SEED_MASK) == Modes.daily_seed(DAY)
		and game.world_hash() == h1, "(%d %d)" % [a1, a2])
	var w := _load_mode(md.code_for(Modes.WEEKLY), LevelGen.JOB0)
	_ok("weekly deal: a Mastermind job from the week's seed", (w & 255) == LevelGen.JOB0 + 2
		and ((w >> 8) & LevelGen.SEED_MASK) == Modes.weekly_seed(wk))
	var s1 := _load_mode(Modes.encode(Modes.STANDARD, 0, 0, 0, 0, DAY), LevelGen.JOB0 + 1)
	var s2 := _load_mode(Modes.encode(Modes.STANDARD, 0, 0, 0, 0, DAY), LevelGen.JOB0 + 1)
	_ok("plain contracts still deal a fresh seed every time", s1 != s2 and (s1 & 255) == LevelGen.JOB0 + 1)
	game.deal_solves = true


# ---------------------------------------------------------------- modifiers

func _code(mods: int, boons := 0) -> int:
	return Modes.encode(Modes.STANDARD, mods, boons, 0, 0, DAY)


func _modifiers() -> void:
	game.deal_solves = false
	# find a Pro seed with a patrolling guard and a camera
	var job := LevelGen.JOB0 + 2
	var arg := 0
	game.set_players(2)
	game.run_cmd("mode", _code(0))
	for i in 12:
		arg = job | ((i * 977 + 5) << 8)
		game.run_cmd("level", arg)
		if not game.level.cams.is_empty() and not game.level.guards.filter(func(gg): return float(gg.get("total", 0.0)) > 0.0).is_empty():
			break
	var g0: int = game.level.guards.size()
	var w0: int = game.level.guards.filter(func(gg): return float(gg.get("total", 0.0)) > 0.0).size()
	var cam0: float = float(game.level.cams[0]["period"]) if not game.level.cams.is_empty() else 0.0
	var loops0: int = game.max_loops()
	var pol0: float = game.level.police_seconds()
	var hash0: int = game.world_hash()
	game.run_cmd("mode", _code(Modes.M_PATROLS | Modes.M_TIGHT, Modes.B_BENT_COP | Modes.H_DRIVER | Modes.H_HACKER))
	game.run_cmd("level", arg)
	_ok("Double Patrols: every patrolling guard gets a twin", game.level.guards.size() == g0 + w0 and w0 > 0,
		"(%d -> %d, walkers %d)" % [g0, game.level.guards.size(), w0])
	_ok("One Take: the loop budget is par", game.max_loops() == game.par() and loops0 > game.par())
	_ok("Bent Cop + Getaway Driver: police 8 s later", is_equal_approx(game.level.police_seconds(), pol0 + 8.0))
	_ok("Hacker: cameras sweep 25% slower", game.level.cams.is_empty() or is_equal_approx(float(game.level.cams[0]["period"]), cam0 * 1.25))
	_ok("modifiers are in the world hash (a desync if PCs disagree)", game.world_hash() != hash0)
	game.run_cmd("mode", _code(0, Modes.B_SPARE))
	game.run_cmd("level", arg)
	_ok("Spare Loop: one more loop", game.max_loops() == loops0 + 1)
	# Lights Out: the tablet maps only up close
	game.run_cmd("mode", _code(Modes.M_LIGHTS))
	game.run_cmd("level", arg)
	_ok("Lights Out: the tablet's mapping range is halved", is_equal_approx(game.fog.range_tiles, Fog.RANGE * 0.5))
	game.run_cmd("mode", _code(0))
	game.run_cmd("level", arg)
	_ok("no modifiers: the normal mapping range", is_equal_approx(game.fog.range_tiles, Fog.RANGE))
	# Greedy: heavier
	var gr := Gear.new(0)
	gr.mode_bits = Modes.M_GREEDY
	var a := Actor.new()
	a.player = "A"
	_ok("Greedy: a gold bar slows you more", gr.weight(a, 0.55) < Gear.new(0).weight(a, 0.55) and gr.weight(a, 0.55) >= 0.3)
	var gl := Gear.new(0)
	gl.mode_bits = Modes.M_GLASS | (Modes.H_LOOKOUT << 8)
	_ok("Glass Cannon x2 suspicion (Lookout x0.85)", is_equal_approx(gl.sus_mult(a), 2.0 * Modes.LOOKOUT_FILL))
	a.free()
	# No Talking: a ping never reaches the simulation or the recording
	game.set_players(1)
	game.run_cmd("mode", _code(Modes.M_QUIET))
	game.run_cmd("level", arg)
	game.start_turn()
	game.sim_tick([Actor.NEUTRAL | Actor.ping_bits(1)])
	var f: int = game.cur[0]["frames"][0]
	_ok("No Talking: pings are dropped (not recorded, not shown)", game.pings.is_empty() and not (f & Actor.PING)
		and Actor.digit_of(f) == -1)
	game.run_cmd("mode", _code(0))
	game.run_cmd("level", arg)
	game.start_turn()
	game.sim_tick([Actor.NEUTRAL | Actor.ping_bits(1)])
	_ok("without it, pings go out", not game.pings.is_empty())
	# Glass Cannon: a cuff is a bust
	game.run_cmd("mode", _code(Modes.M_GLASS))
	game.run_cmd("level", arg)
	game.start_turn()
	game.level.cuff(game.lives[0], "a test")
	for i in 4:
		game.sim_tick([Actor.NEUTRAL])
	_ok("Glass Cannon: one cuff and the police are there", game.state_name() == "FAILED" and game.spotted_by == "police",
		"(%s %s)" % [game.state_name(), game.message])
	game.run_cmd("mode", _code(0))
	game.run_cmd("level", arg)
	game.start_turn()
	game.level.cuff(game.lives[0], "a test")
	for i in 4:
		game.sim_tick([Actor.NEUTRAL])
	_ok("without it, a cuff only calls the police (time to rescue)", game.state_name() == "PLAYING" and game.level.police_ticks > 60)
	# Ghost: an alarm that isn't the theft is a bust; the theft alarm is fine
	game.run_cmd("mode", _code(Modes.M_GHOST))
	game.run_cmd("level", arg)
	game.start_turn()
	game.level.police_ticks = 600
	game.level.theft_alarm = false
	game._mode_alarms(-1)
	var ghost_bust: bool = game.level.police_ticks == 1
	game.level.police_ticks = 600
	game.level.theft_alarm = true
	game._mode_alarms(-1)
	_ok("Ghost: a non-theft alarm is a bust, lifting the loot is not", ghost_bust and game.level.police_ticks == 600)
	# two identical runs with every modifier stay identical tick for tick
	var all := 0
	for m in Modes.MUTATORS:
		all |= int(m["bit"])
	var hs: Array = []
	for run in 2:
		game.set_players(2)
		game.run_cmd("mode", _code(all & ~Modes.M_GLASS & ~Modes.M_GHOST, Modes.H_LOOKOUT))
		game.run_cmd("level", arg)
		game.start_turn()
		var rng := RandomNumberGenerator.new()
		rng.seed = 99
		var h := 0
		for t in 600:
			if game.state_name() != "PLAYING":
				break
			game.sim_tick([Actor.encode(rng.randi_range(-1, 1), rng.randi_range(-1, 1), 0, rng.randf() < 0.3, rng.randf() < 0.05, false),
				Actor.encode(rng.randi_range(-1, 1), 0, 0, true, false, false)])
			h = (h * 31 + game.world_hash()) % 1000000007
		hs.append(h)
	_ok("determinism: two runs with every modifier match tick for tick", hs[0] == hs[1])
	game.set_players(1)
	game.deal_solves = true


# ---------------------------------------------------------------- spree

func _spree() -> void:
	var md: Modes = game.modes
	game.deal_solves = false
	game.prog.reset_state()
	md.spree = {}
	md.counters = {"dailies": 0, "weeklies": 0, "sprees": 0}
	_ok("no spree: nothing on offer, can't start it", md.offers().is_empty() and md.start(Modes.SPREE) != "")
	md.new_spree()
	# (new_spree() seeds with randi(): pin it, so the offered contract's seed is one LevelGen deals
	# as-is. A seed whose layout fails the static extraction check is stepped on by deal_ex, and
	# the "dealt with its seed" check below then failed now and then)
	md.spree["seed"] = 424242
	var seed: int = md.spree["seed"]
	var o1 := md.offers()
	var o2 := md.offers()
	_ok("spree: 3 sealed contracts, a pure function of the spree seed, rising tiers", o1 == o2 and o1.size() == 3
		and int(o1[0]["tier"]) <= int(o1[2]["tier"]) and int(o1[0]["mods"]) == 0 and int(o1[1]["mods"]) != 0)
	_ok("spree: can't buy beyond the bag; boons come from the bag", md.boon_reason(Modes.H_DRIVER) != ""
		and md.buy_boon(Modes.B_BENT_COP) and int(md.spree["bag"]) == Modes.SPREE_STAKE - 450 and not md.buy_boon(Modes.H_DRIVER))
	_ok("spree: PLAY needs a chosen contract", md.start(Modes.SPREE) != "")
	md.pick_offer(1)
	var why := md.start(Modes.SPREE)
	var o: Dictionary = md.current_offer()
	_ok("spree: the chosen contract is dealt with its seed, modifiers and the boon", why == ""
		and game.level_index == LevelGen.JOB0 + int(o["tier"]) and (game.level_seed & LevelGen.SEED_MASK) == int(o["seed"])
		and game.level.gear.has_boon(Modes.B_BENT_COP) and (game.level.gear.mode_bits & Modes.MOD_MASK) == int(o["mods"]), "%s %d %d %d %d %s" % [why, game.level_index, game.level_seed & LevelGen.SEED_MASK, int(o["seed"]), game.level.gear.mode_bits, o])
	var fund0: int = game.prog.crew_fund
	for st in Modes.SPREE_LEN:
		if st > 0:
			md.pick_offer(0)
			md.start(Modes.SPREE)
		game.start_turn()
		md.on_won(game, {"p": {"net": 2000}})
		if st == 0:
			_ok("spree: a won job moves on, fills the bag, spends one-shot boons", int(md.spree["stage"]) == 1
				and int(md.spree["boons"]) == 0 and int(md.spree["bag"]) == Modes.SPREE_STAKE - 450 + 1000 and md.spree_active())
	_ok("spree: the Big Score ends it and the bag pays out double; a spree unlocks the Spree Mittens",
		not md.spree_active() and md.spree["result"] == "won" and game.prog.crew_fund > fund0 and int(md.counters["sprees"]) == 1
		and game.prog.wardrobe.has("mitt_spree"), "(%s fund %d -> %d)" % [md.spree.get("result"), fund0, game.prog.crew_fund])
	# a bust ends a spree, at once (even if the loop is retried afterwards)
	md.new_spree()
	md.pick_offer(0)
	md.start(Modes.SPREE)
	game.start_turn()
	game.prog.on_result(game, "busted")
	_ok("spree: a bust ends the spree and the bag is lost", not md.spree_active() and md.spree["result"] == "busted"
		and md.bust_is_final())
	# cash out between jobs
	md.new_spree()
	md.pick_offer(0)
	md.start(Modes.SPREE)
	game.start_turn()
	md.on_won(game, {"p": {"net": 2000}})
	var f1: int = game.prog.crew_fund
	game.recordings.clear()
	var paid := md.cash_out()
	_ok("spree: cashing out between jobs keeps half the bag", paid == roundi((Modes.SPREE_STAKE + 1000) * 0.5)
		and game.prog.crew_fund == f1 + paid and not md.spree_active(), "(%d %d %d %s)" % [paid, f1, game.prog.crew_fund, md.spree])
	md.spree = {}
	game.deal_solves = true


# ---------------------------------------------------------------- rewards

func _rewards() -> void:
	var md: Modes = game.modes
	game.deal_solves = false
	md.boards = {}
	md.mastery = {}
	game.run_cmd("mode", md.code_for(Modes.DAILY))
	game.set_players(1)
	game.with_level_arg(LevelGen.JOB0, func(a: int) -> void: game.run_cmd("level", a), true)
	game.start_turn()
	var ex := md.payout_extra(game, 1000)
	var pct := Modes.mod_bonus(Modes.daily_mods(DAY))
	if Modes.daily_mods(DAY) & Modes.M_SPEED:
		pct -= 0 if Modes.run_ticks(game) <= Modes.speed_target(game) else 25
	_ok("payout: modifiers pay their bonus on the take, the day's first clear pays the Daily bonus",
		int(ex.get("Modifiers", 0)) == roundi(1000 * pct / 100.0) and int(ex.get("Daily Job", 0)) == Modes.DAILY_CASH, str(ex))
	var p := Progression.compute_payout({"loot": 1000, "extra": ex})
	_ok("payout: the job bonuses land on the receipt", int(p["bonus"].get("Daily Job", 0)) == Modes.DAILY_CASH)
	var rep0: int = game.prog.rep
	md.on_won(game, {"p": {"net": 1500}})
	var b := md.board_for(Modes.DAILY, DAY)
	_ok("daily: the run is on the local board with time, loops, loot and stealth", b.size() == 1 and int(b[0]["loot"]) == 1500
		and String(b[0]["stealth"]) in ["S", "A", "B", "C"] and int(md.counters["dailies"]) == 1 and game.prog.rep > rep0)
	_ok("daily: the first-clear bonus pays once a day", not md.payout_extra(game, 1000).has("Daily Job"))
	_ok("mastery: a quiet win ticks Ghost on this job", int(md.mastery.get(str(game.level_index), 0)) & Modes.C_GHOST != 0)
	for i in 8:
		md._record(Modes.DAILY, {"score": i * 100, "ticks": 100, "loops": 2, "loot": 1, "stealth": "A", "crew": 1, "day": DAY})
	b = md.board_for(Modes.DAILY, DAY)
	_ok("board: best first, at most 5 kept", b.size() == Modes.BOARD_KEEP and int(b[0]["score"]) >= int(b[1]["score"]))
	for d in 40:
		md._record(Modes.DAILY, {"score": 1, "ticks": 1, "loops": 1, "loot": 1, "stealth": "A", "crew": 1, "day": DAY + d})
	_ok("boards: old days are dropped", md.boards.size() <= Modes.BOARDS_KEPT)
	_ok("score: fewer loops and a cleaner run score higher", Modes.score_of(2, 2, 3000, 0, "S", 0) > Modes.score_of(3, 2, 3000, 0, "S", 0)
		and Modes.score_of(2, 2, 3000, 0, "S", 0) > Modes.score_of(2, 2, 3000, 0, "C", 0)
		and Modes.score_of(2, 2, 3000, 0, "A", Modes.M_GLASS) > Modes.score_of(2, 2, 3000, 0, "A", 0))
	md.mastery = {"4": 7, "5": 7}
	game.prog.wardrobe.erase("beanie_gold")
	var got := md.grant_earned(game.prog)
	_ok("earned looks: 6 mastery stars unlock the Gold Beanie (never for sale)", "beanie_gold" in got
		and Cosmetics.for_sale().filter(func(it): return it["id"] == "beanie_gold").is_empty()
		and game.prog.cosmetic_reason("trail_gold").begins_with("Earn"), "(%s %s)" % [got, game.prog.cosmetic_reason("trail_gold")])
	game.run_cmd("mode", 0)
	game.deal_solves = true


# ---------------------------------------------------------------- save

func _save() -> void:
	var md: Modes = game.modes
	md.new_spree()
	md.std_mods = Modes.M_GLASS | Modes.M_LIGHTS
	md.mastery = {"5": 3}
	var c := ConfigFile.new()
	md.save_to(c)
	var keep := [md.spree.duplicate(true), md.std_mods, md.mastery.duplicate(), md.boards.duplicate(true)]
	md.spree = {}
	md.std_mods = 0
	md.load_from(c)
	_ok("save: the modes section round-trips", md.spree == keep[0] and md.std_mods == keep[1] and md.mastery == keep[2]
		and md.boards == keep[3])
	var bad := ConfigFile.new()
	bad.set_value("modes", "std_mods", "lots")
	bad.set_value("modes", "spree", {"active": true, "seed": -5, "stage": 99, "bag": 1e300, "heat": "hot", "hires": -1,
		"boons": 9999, "pick": 77, "log": [1, {"name": 5, "net": -1}, "x"]})
	bad.set_value("modes", "boards", {"d1": [{"score": NAN, "stealth": "Z", "crew": 99}, 7], "zz": [], 5: [], "w": "x"})
	bad.set_value("modes", "mastery", {"5": 99, "-1": 3, "x": 1, "100": 7})
	bad.set_value("modes", "counters", {"dailies": -3, "sprees": "many"})
	md.load_from(bad)
	_ok("save: a garbage modes section loads clamped, never crashes", md.std_mods == 0 and int(md.spree["stage"]) <= 3
		and int(md.spree["bag"]) <= Modes.MAX_BAG and int(md.spree["pick"]) <= 2 and int(md.spree["heat"]) == 0
		and md.boards.size() == 1 and String(md.boards["d1"][0]["stealth"]) == "C" and int(md.boards["d1"][0]["crew"]) == 4
		and md.mastery == {"5": 7} and int(md.counters["dailies"]) == 0, "(%s %s %s)" % [md.spree, md.boards, md.mastery])
	md.load_from(ConfigFile.new())
	_ok("save: an old save without the section starts clean", md.spree.is_empty() and md.boards.is_empty() and md.std_mods == 0)
	_ok("save: the modes section is part of the integrity signature", "modes" in SaveIO.SIGNED)


# ---------------------------------------------------------------- clients

func _client() -> void:
	var md: Modes = game.modes
	_ok("'mode' is host-only (not a client command)", not ("mode" in Net.CLIENT_CMDS))
	var junk_ok := true
	for c in [-1, -999999999999, 0x7FFFFFFFFFFFFFFF, 3, 1 << 62]:
		md.apply_code(c)
		junk_ok = junk_ok and md.code >= 0 and Modes.mode_of(md.code) < Modes.MODE_COUNT and Modes.stage_of(md.code) < Modes.SPREE_LEN
	_ok("junk mode codes from a host are sanitized", junk_ok)
	# a client's "level" request while a daily is on: the host deals the day's job and seed
	game.deal_solves = false
	game.set_players(2)
	game.run_cmd("mode", md.code_for(Modes.DAILY))
	var got := [-1]
	game.host_level((LevelGen.JOB0 + 1) | (12345 << 8), func(a: int) -> void: got[0] = a)
	_ok("client: asking for another job / seed in a daily gets the day's job", (got[0] & 255) == LevelGen.JOB0 + Modes.daily_tier(DAY)
		and ((got[0] >> 8) & LevelGen.SEED_MASK) == Modes.daily_seed(DAY), "(%d)" % got[0])
	# a late joiner gets the mode with the snapshot; a junk mode in a snapshot is harmless
	game.run_cmd("level", got[0])
	var snap: PackedByteArray = game.snapshot()
	var code0: int = md.code
	md.apply_code(0)
	game.apply_snapshot(snap)
	_ok("snapshot: a joiner gets the mode (same world hash)", md.code == code0 and game.level.gear.mode_bits == Modes.sim_bits_of(code0))
	# a client can't start a mode or spend the crew's spree
	game.net.active = true
	game.net.is_host = false
	var why := md.start(Modes.DAILY)
	game.net.active = false
	game.net.is_host = false
	_ok("client: starting a mode is the host's call", why != "")
	game.set_players(1)
	md.apply_code(0)
	game.deal_solves = true


# ---------------------------------------------------------------- solo

func _solo_daily() -> void:
	var md: Modes = game.modes
	# a Casing day: the solver proves the solo job, a replay deals at once from the cache
	var d := DAY
	while Modes.daily_tier(d) != 0:
		d += 1
	md.day_override = d
	game.set_players(1)
	game.run_cmd("mode", md.code_for(Modes.DAILY))
	var a: int = game.deal_arg(LevelGen.JOB0)
	var t0 := Time.get_ticks_msec()
	var b: int = game.deal_arg(LevelGen.JOB0)
	var replay_ms := Time.get_ticks_msec() - t0
	# the plain layout and, on top, the day's heist twist (twists.gd) are both proven: the
	# fairness gate keeps the twist (maybe softened, maybe on the next layout seed)
	var rep := {}
	var tuned := LevelGen.tune(0, (a >> 8) & LevelGen.SEED_MASK, 1, rep)
	var tp := LevelGen.twist_proof(0, 1, a >> 8, game.modes.mods())
	_ok("solo daily: the day's job is proven winnable solo by the solver (in its loop budget)", tuned >= 0 and rep.get("ok", false)
		and Twists.of_seed(a >> 8) == Modes.daily_twist(d) and tp.get("ok", false), "(%s / %s)" % [rep.get("reason", ""), tp.get("reason", "")])
	_ok("solo daily: replays deal the proven job at once (cached)", b == a and replay_ms < 200, "(%d ms)" % replay_ms)
	md.day_override = DAY
