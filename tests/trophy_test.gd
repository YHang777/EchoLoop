extends "res://tests/run_tests.gd"
## The hideout's trophy shelf and the trophy hats (scripts/trophies.gd, cosmetics.gd "trophy"
## items): the unlock rules, a won heist earning its trophy, the save round trip, old saves
## (no trophies key) earning what they already qualify for, junk in the save, every trophy
## hat building on the egg (figure + ghost, animated), every trophy model building within a
## small triangle budget, and the hats never touching the simulation. Headless, never touches
## the real save:
##   godot --headless --path . -s res://tests/trophy_test.gd -- --no-save

const HAT_IDS := ["hat_party", "hat_antenna", "hat_propeller", "hat_chef", "hat_top", "hat_crown", "hat_flower", "hat_halo"]


func _run_all() -> void:
	game.prog.persist = false
	game.persist_save = false
	print("== catalogue")
	_catalogue()
	print("== unlock rules")
	_rules()
	print("== a won heist")
	_won_heist()
	print("== save")
	_save()
	print("== hats build")
	_hats_build()
	print("== shelf models")
	_models()
	print("== hats are visual only")
	_visual_only()
	game.prog.reset_state()
	Cosmetics.seat_outfits = {}
	print("ALL TROPHY TESTS PASSED" if failures == 0 else "%d TROPHY TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


func _catalogue() -> void:
	var ids := Trophies.ids()
	var uniq := {}
	for id in ids:
		uniq[id] = true
	var caps := true
	for t in Trophies.LIST:
		caps = caps and String(t["name"]).left(1) == String(t["name"]).left(1).to_upper() \
			and String(t["how"]).left(1) == String(t["how"]).left(1).to_upper()
	_ok("about a dozen trophies, unique ids, every one named with a capital and a how-to", ids.size() >= 12 and uniq.size() == ids.size()
		and caps)
	var hats := Cosmetics.ITEMS.filter(func(it): return it.get("trophy", "") != "")
	var ok := hats.size() == HAT_IDS.size()
	for it in hats:
		ok = ok and it["slot"] == "hat" and Trophies.has(it["trophy"]) and it.get("earn", false) and int(it["price"]) > 0 \
			and Trophies.hat_for(it["trophy"])["id"] == it["id"] and String(it["name"]).left(1) == String(it["name"]).left(1).to_upper()
	_ok("8 trophy hats, each tied to a real trophy, never sold", ok and Cosmetics.for_sale().filter(func(it): return it.has("trophy")).is_empty(),
		"(%d)" % hats.size())


func _rules() -> void:
	var prog: Progression = game.prog
	prog.reset_state()
	var got := prog.refresh_trophies(null, false)
	_ok("a fresh save has no trophies and no trophy hats", got.is_empty() and prog.trophies.is_empty()
		and not prog.owns_cosmetic("hat_party") and not prog.equip("hat_crown"))
	_ok("a locked trophy hat says how to earn it", prog.cosmetic_reason("hat_crown") == "Trophy: Clear a Legend job",
		prog.cosmetic_reason("hat_crown"))
	_ok("...and can't be bought with money", not prog.buy_cosmetic("hat_crown") and prog.personal == 0)
	prog.personal = 99999
	_ok("...even with a fat Personal Cut", not prog.buy_cosmetic("hat_party") and prog.personal == 99999)
	# one at a time
	var cases := [
		["first_score", func(): prog.clears["1"] = 1],
		["graduate", func():
			for i in 4:
				prog.clears[str(i)] = 1],
		["casing", func(): prog.clears[str(LevelGen.JOB0)] = 1],
		["pro", func(): prog.clears[str(LevelGen.JOB0 + 1)] = 2],
		["mastermind", func(): prog.clears[str(LevelGen.JOB0 + 2)] = 1],
		["legend", func(): prog.clears[str(LevelGen.JOB0 + 3)] = 1],
		["first_star", func(): prog.star_goals["0"] = 4],
		["three_stars", func(): prog.star_goals["2"] = 7],
		["silent", func(): prog.star_goals["0"] = 2],
		["records", func():
			for i in 5:
				prog.records["k%d" % i] = {"ticks": 100, "loops": 1, "haul": 0, "runs": 1, "crew": 1}],
	]
	var all_ok := true
	var bad := ""
	for cs in cases:
		prog.reset_state()
		var before := Trophies.met(cs[0], prog, game.modes)
		(cs[1] as Callable).call()
		var after := Trophies.met(cs[0], prog, game.modes)
		if before or not after:
			all_ok = false
			bad += " " + String(cs[0])
	_ok("each trophy's rule: not met on a fresh save, met by its goal", all_ok, bad)
	prog.reset_state()
	for i in 3:
		prog.clears[str(i)] = 1
	_ok("graduate needs all four training heists (3 / 4)", not Trophies.met("graduate", prog) and Trophies.progress_text("graduate", prog) == "3 / 4")
	prog.reset_state()
	prog.star_goals = {"0": 7, "1": 7, "2": 7, "3": 3}
	_ok("the star jar counts stars across heists (11 / 12)", not Trophies.met("star_jar", prog) and Trophies.progress_text("star_jar", prog) == "11 / 12")
	prog.star_goals["4"] = 1
	_ok("...12 fills it", Trophies.met("star_jar", prog))
	prog.reset_state()
	prog.clears = {"0": 4, "4": 5}
	_ok("regulars: 9 clears is not enough", not Trophies.met("regulars", prog) and Trophies.progress_text("regulars", prog) == "9 / 10")
	prog.clears["5"] = 1
	_ok("...10 is", Trophies.met("regulars", prog))
	# the game-mode ones read Modes' counters
	var co: Dictionary = game.modes.counters.duplicate()
	prog.reset_state()
	game.modes.counters = {"dailies": 0, "weeklies": 0, "sprees": 0}
	var no_modes := not Trophies.met("daily", prog, game.modes) and not Trophies.met("spree", prog, game.modes)
	game.modes.counters = {"dailies": 1, "weeklies": 0, "sprees": 1}
	_ok("Daily Grind / Spree Survivor read the game-mode counters", no_modes and Trophies.met("daily", prog, game.modes)
		and Trophies.met("spree", prog, game.modes) and not Trophies.met("daily", prog, null))
	game.modes.counters = co
	# granting: trophy + its hat, once
	prog.reset_state()
	prog.clears[str(LevelGen.JOB0 + 3)] = 1
	got = prog.refresh_trophies(null, false)
	var again := prog.refresh_trophies(null, false)
	_ok("a met trophy goes on the shelf once and unlocks its hat", got.has("legend") and got.has("first_score") and again.is_empty()
		and prog.owns_cosmetic("hat_crown") and prog.owns_cosmetic("hat_party") and not prog.owns_cosmetic("hat_halo"), str(got))
	_ok("...which can be worn", prog.equip("hat_crown") and prog.outfit["hat"] == "hat_crown" and prog.is_equipped("hat_crown"))
	_ok("...and hangs on the wardrobe rail", prog.wardrobe.has("hat_crown"))
	# a trophy stays even if the progress behind it is later trimmed (record boards)
	prog.reset_state()
	for i in 5:
		prog.records["k%d" % i] = {"ticks": 100, "loops": 1, "haul": 0, "runs": 1, "crew": 1}
	prog.refresh_trophies(null, false)
	prog.records.clear()
	prog.refresh_trophies(null, false)
	_ok("an earned trophy is kept for good", prog.trophies.has("records"))


func _won_heist() -> void:
	var prog: Progression = game.prog
	prog.reset_state()
	game.run_cmd("loadout", 0)
	_expect("L1 duo heist for the trophy", 0, 2, ref_plans(0, 2)["loops"], "WON")
	var lp: Dictionary = prog.last_payout
	_ok("the first win puts First Score on the shelf (the receipt names it) and unlocks the Party Cone",
		lp.get("trophies", []).has("first_score") and prog.trophies.has("first_score") and prog.owns_cosmetic("hat_party"),
		str(lp.get("trophies", "none")))
	_expect("L1 duo again", 0, 2, ref_plans(0, 2)["loops"], "WON")
	_ok("a second win earns nothing new", not prog.last_payout.get("trophies", []).has("first_score"))
	prog.reset_state()


func _save() -> void:
	var prog: Progression = game.prog
	prog.reset_state()
	prog.clears = {"0": 1, str(LevelGen.JOB0 + 2): 1}
	prog.star_goals = {"0": 2}
	prog.refresh_trophies(null, false)
	prog.equip("hat_top")
	var want: Dictionary = prog.trophies.duplicate()
	var c := ConfigFile.new()
	prog.save_to(c)
	prog.reset_state()
	prog.load_from(c)
	_ok("save round trip: trophies and the worn trophy hat come back", prog.trophies == want and prog.outfit["hat"] == "hat_top"
		and prog.owns_cosmetic("hat_halo"), "(%s / %s)" % [prog.trophies, prog.outfit])
	# a trophy kept in the save stays even when its progress is gone from the file
	var c2 := ConfigFile.new()
	c2.set_value("progression", "trophies", {"legend": true})
	c2.set_value("progression", "outfit", {"hat": "hat_crown"})
	prog.load_from(c2)
	_ok("a saved trophy is kept (and its hat worn) without the progress behind it", prog.trophies.has("legend")
		and prog.outfit["hat"] == "hat_crown")
	# an old save from before trophies: no key; it earns what it already qualifies for
	var old := ConfigFile.new()
	old.set_value("progression", "crew_fund", 2500)
	old.set_value("progression", "clears", {"0": 2, "1": 1, "2": 1, "3": 1, str(LevelGen.JOB0): 1})
	old.set_value("progression", "star_goals", {"0": 7, "1": 1})
	old.set_value("progression", "wardrobe", {"beret": true})
	old.set_value("progression", "outfit", {"hat": "beret", "mask": "band"})
	prog.load_from(old)
	var exp := ["first_score", "graduate", "casing", "first_star", "three_stars", "silent"]
	var ok := true
	for id in exp:
		ok = ok and prog.trophies.has(id)
	_ok("an old save (no trophies key) loads and earns what it already qualifies for", ok and not prog.trophies.has("legend")
		and prog.crew_fund == 2500 and prog.outfit["hat"] == "beret" and prog.owns_cosmetic("beret") and prog.owns_cosmetic("hat_propeller"),
		str(prog.trophies.keys()))
	# an old save wearing a trophy hat it hasn't earned (hand edit): back to the beanie
	var lie := ConfigFile.new()
	lie.set_value("progression", "wardrobe", {"hat_crown": true})
	lie.set_value("progression", "outfit", {"hat": "hat_crown"})
	prog.load_from(lie)
	_ok("a trophy hat in the wardrobe without its trophy is not owned or worn", not prog.owns_cosmetic("hat_crown")
		and prog.outfit["hat"] == Cosmetics.DEFAULT["hat"] and not prog.wardrobe.has("hat_crown"))
	# junk
	var junk := ConfigFile.new()
	junk.set_value("progression", "trophies", {"no_such": true, 7: true, "legend": "yes"})
	prog.load_from(junk)
	var junk2 := ConfigFile.new()
	junk2.set_value("progression", "trophies", [1, 2, 3])
	prog.load_from(junk2)
	_ok("junk in the trophies key: unknown ids dropped, a non-dictionary ignored", prog.trophies.is_empty())
	junk.set_value("progression", "trophies", {"no_such": true, 7: true, "legend": "yes"})
	prog.load_from(junk)
	_ok("...a known id is kept whatever its value", prog.trophies.keys() == ["legend"])
	prog.reset_state()


func _hats_build() -> void:
	var all_ok := true
	var bad := ""
	for id in HAT_IDS:
		var o := Cosmetics.DEFAULT.duplicate()
		o["hat"] = id
		var look := Cosmetics.outfit_look(o)
		for ghost in [false, true]:
			var c := Cute.thief(Gfx.PLAYER["C"], ghost, look)
			var hat: Node3D = c["hat"]
			var meshes := hat.find_children("*", "MeshInstance3D", true, false)
			var tris := 0
			for mi in meshes:
				tris += (mi as MeshInstance3D).mesh.get_faces().size() / 3
			for i in 20:
				Cute.animate_thief(c, 0.05, i * 0.05, i > 8, false, false)
			var ok: bool = meshes.size() >= 1 and tris > 50 and tris < 12000 and c.has("pom") and c["tails"].size() == 2
			if id == "hat_propeller":
				ok = ok and hat.has_meta("spin") and absf((hat.get_meta("spin") as Node3D).rotation.y) > 0.01
			if not ok:
				all_ok = false
				bad += " %s%s(%d meshes, %d tris)" % [id, "/ghost" if ghost else "", meshes.size(), tris]
			c["root"].free()
	_ok("every trophy hat builds on the egg (figure + ghost), animates, stays light; the propeller spins", all_ok, bad)


func _models() -> void:
	var all_ok := true
	var bad := ""
	var total := 0
	for t in Trophies.LIST:
		for ghost in [false, true]:
			var m := PropMesh.new()
			Trophies.build(m, t["id"], Vector3(10, 1, 10), ghost, 1.35)
			var n := m.tri_count()
			var mesh := m.commit()
			if n <= 0 or n > 3000 or mesh == null or mesh.get_surface_count() == 0:
				all_ok = false
				bad += " %s%s(%d)" % [t["id"], "/ghost" if ghost else "", n]
			if not ghost:
				total += n
	_ok("every trophy model builds (earned + locked outline), under 3000 tris each", all_ok, bad)
	_ok("the whole shelf of trophies stays modest (< 20000 tris)", total < 20000, "(%d tris)" % total)
	# the shelf layout: every slot inside the case, none overlapping
	var ok := true
	var n := Trophies.LIST.size()
	for i in n:
		var p := HideoutSet.trophy_slot(i)
		ok = ok and p.x > 9.45 and p.x < 11.15 and p.z > 10.6 and p.z < 11.0
		for j in range(i + 1, n):
			ok = ok and HideoutSet.trophy_slot(j).distance_to(p) > 0.3
	_ok("every trophy has its own slot inside the case", ok)


func _visual_only() -> void:
	var prog: Progression = game.prog
	prog.reset_state()
	Cosmetics.seat_outfits = {}
	game.run_cmd("loadout", 0)
	var plain := _duo({})
	var dressed := _duo({"A": {"hat": "hat_crown"}, "B": {"hat": "hat_propeller", "mask": "visor"}})
	_ok("trophy hats don't change the world hash (same heist, plain vs crowned crew)", plain == dressed and plain[1] == "WON",
		"(%s vs %s)" % [str(plain), str(dressed)])
	_ok("a seat's trophy hat resolves for the 3D view only", Cosmetics.look_of("A").get("hat", "") == "crown"
		and Cosmetics.look_of("B").get("hat", "") == "propeller")
	_ok("a peer's trophy hat passes the network sanitiser", Cosmetics.sanitize({"hat": "hat_halo"})["hat"] == "hat_halo")
	Cosmetics.seat_outfits = {}


func _duo(outfits: Dictionary) -> Array:
	game.set_players(2)
	game.load_level(0)
	for plans in ref_plans(0, 2)["loops"]:
		Cosmetics.seat_outfits = outfits.duplicate(true)
		game.start_turn()
		_play(plans)
		if game.state_name() != "BRIEFING":
			break
	return [game.world_hash(), game.state_name(), game.tick]
