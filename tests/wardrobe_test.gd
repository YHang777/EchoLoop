extends RefCounted
## Tests for the wardrobe, crew perks and intel (called from tests/progression_test.gd):
## cosmetics never touch the sim or the hash, perks are deterministic and hashed, intel
## only changes what this PC's tablet shows, and the save round trip (with old saves
## migrating cleanly).

var t          # the run_tests.gd SceneTree
var game

const FANCY := {"hat": "cat_beanie", "mask": "domino", "body": "dots", "mitt": "mitt_lemon", "back": "jetpack", "trail": "trail_rose"}
const FANCY_B := {"hat": "headphones", "mask": "visor", "body": "camo", "mitt": "mitt_knit", "back": "duffel", "trail": "trail_lime"}


func run(tests) -> void:
	t = tests
	game = t.game
	_cosmetics_visual_only()
	_perks()
	_intel()
	_save_migration()
	_net_profile()
	var prog: Progression = game.prog
	prog.reset_state()
	Cosmetics.seat_outfits = {}
	game.run_cmd("loadout", 0)


## Plays the L1 duo reference plan and returns the final world hash (+ result).
func _play_l1_duo() -> Array:
	game.set_players(2)
	game.load_level(0)
	for plans in t.ref_plans(0, 2)["loops"]:
		game.start_turn()
		t._play(plans)
		if game.state_name() != "BRIEFING":
			break
	return [game.world_hash(), game.state_name(), game.tick]


func _cosmetics_visual_only() -> void:
	var prog: Progression = game.prog
	prog.reset_state()
	game.run_cmd("loadout", 0)
	Cosmetics.seat_outfits = {}
	var plain := _play_l1_duo()
	var code0 := prog.local_code(2)
	# dress both seats up (and the saved outfit), play the very same heist again
	prog.personal = 5000
	for id in FANCY.values() + FANCY_B.values():
		prog.wardrobe[id] = true
	for id in FANCY.values():
		prog.equip(id)
	Cosmetics.seat_outfits = {"A": FANCY, "B": FANCY_B}
	var dressed := _play_l1_duo()
	t._ok("cosmetics don't change the world hash (same heist, plain vs dressed crew)", plain == dressed and plain[1] == "WON",
		"(%s vs %s)" % [str(plain), str(dressed)])
	t._ok("...nor the loadout code every PC simulates with", prog.local_code(2) == code0 and game.level.gear.code == 0)
	# the look is resolved for the 3D view only, and every item builds a figure
	var look := Cosmetics.look_of("A")
	var all_ok: bool = look.get("hat", "") == "cat" and look.get("back", "") == "jetpack" and Cosmetics.look_of("C").is_empty()
	for it in Cosmetics.ITEMS:
		var o := Cosmetics.DEFAULT.duplicate()
		o[it["slot"]] = it["id"]
		for ghost in [false, true]:
			var c := Cute.thief(Gfx.PLAYER["B"], ghost, Cosmetics.outfit_look(o))
			Cute.animate_thief(c, 0.016, 1.0, true, false, true)
			all_ok = all_ok and c.has("pom") and c["tails"].size() == 2 and c["hat"] != null
			c["root"].free()
	t._ok("every wardrobe item builds (figure + ghost) and keeps the animated parts", all_ok,
		"(%d items, %d for sale)" % [Cosmetics.ITEMS.size(), Cosmetics.for_sale().size()])
	# the colour: free, chosen, and yours everywhere; "Surprise Me" is the seat's own again
	var seat_b: Color = Palette.set_for(Palette.mode)["PLAYER"]["B"]
	Cosmetics.seat_outfits = {"B": {"color": "color_pink"}, "C": {"color": "nonsense"}}
	Cosmetics.apply_colours()
	var pink: Color = Gfx.PLAYER["B"]
	Palette.apply(Palette.mode)
	var kept: bool = Gfx.PLAYER["B"] == pink
	var c_ok: bool = Gfx.PLAYER["C"] == Palette.set_for(Palette.mode)["PLAYER"]["C"]
	Cosmetics.seat_outfits = {}
	Cosmetics.apply_colours()
	t._ok("players choose their colour (free), a palette switch keeps it, the seat's comes back", pink == Cosmetics.item("color_pink")["col"]
		and kept and c_ok and Gfx.PLAYER["B"] == seat_b and Cosmetics.items_in("color").all(func(it): return int(it["price"]) == 0))
	# a paw never ends up inside the belly, whatever the pose
	var arm := Cute.thief(Color.RED, false)
	var deep := 0
	for p in [Vector3(0.2, 0.5, 0.36), Vector3(0.06, 0.66, -0.47), Vector3(0.1, 0.3, 0.0), Vector3(0.24, 1.35, -0.1), Vector3(0.0, 0.44, 0.0)]:
		Loaf.pose_arm(arm, 1, p)
		var q: Vector3 = arm["hands"][1].position
		if q.y < 0.8 and q.distance_to(Loaf.outside(q)) > 0.02:
			deep += 1
	arm["root"].free()
	t._ok("paws stay out of the belly in every pose", deep == 0, "(%d inside)" % deep)
	# buying: Personal Cut only, never the Crew Fund
	prog.reset_state()
	prog.personal = 300
	var fund := prog.crew_fund
	var ok1 := prog.buy_cosmetic("beanie_cherry")
	var ok2 := prog.buy_cosmetic("jetpack")      # too dear now
	t._ok("looks are bought with your own Personal Cut and worn at once", ok1 and not ok2 and prog.personal == 80
		and prog.crew_fund == fund and prog.outfit["hat"] == "beanie_cherry" and not prog.equip("jetpack"))
	var prices: Array = Cosmetics.for_sale().map(func(it): return int(it["price"]))
	t._ok("about 25 looks, priced for one every 1-2 heists", prices.size() >= 24 and prices.min() >= 150 and prices.max() <= 700,
		"(%d looks, $%d-$%d)" % [prices.size(), prices.min(), prices.max()])


func _seat(perks := 0, tools := 0) -> Dictionary:
	return {"tools": tools, "smoke": 0, "wedge": 0, "perks": perks}


func _with(level_idx: int, seats: Array, players := 1) -> void:
	game.run_cmd("loadout", Gear.encode(seats, 0, false, 0))
	game.set_players(players)
	game.load_level(level_idx)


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


## Suspicion a guard gains from one tick of seeing (or hearing) the player at `off` from it.
func _guard_sus(perks: int, off_tiles: float, behind: bool, sprint: bool) -> float:
	_with(1, [_seat(perks)])   # heist 2: a plain (non-smart) guard, so only the sprint-noise range matters
	game.start_turn()
	var a: Actor = game.lives[0]
	# let him walk 2 tiles down his beat first: "1 tile behind" him at the start of it is the
	# chasm (an illegal spot the unstuck safety net would move you out of)
	for i in 120:
		game.sim_tick([Actor.NEUTRAL])
	var g: Dictionary = game.level.guards[0]
	var d: Vector2 = g["dir"]
	a.position = g["pos"] + d * off_tiles * Level.TILE * (-1.0 if behind else 1.0)
	a.prev_position = a.position
	var side := Vector2(-d.y, d.x)
	a.vel = side * (Actor.RUN if sprint else 0.0)
	g["sus"] = 0.0
	var yaw := Actor.yaw_to_q(side.angle())
	game.sim_tick([Actor.encode(1 if sprint else 0, 0, yaw, false, false, false, sprint)])
	var sus := float(g["sus"])
	if sprint:
		# a guard turns toward a sprint he hears (4 tiles) and spots you a moment later
		for i in 30:
			game.sim_tick([Actor.encode(1, 0, yaw, false, false, false, true)])
			sus = maxf(sus, float(g["sus"]))
	return sus


func _perks() -> void:
	var prog: Progression = game.prog
	# the code carries 4 perk bits per seat, next to the rest of the loadout
	var seats := [_seat(Gear.P_FINGERS, Gear.T_WRENCH), _seat(Gear.P_SOFT | Gear.P_MULE), _seat(0), _seat(15, Gear.T_MIC)]
	var g := Gear.new(Gear.encode(seats, 2, true, 3))
	t._ok("perks ride in the loadout code (4 bits per seat) without disturbing the rest", g.perks == [1, 6, 0, 15, 0, 0]
		and g.tools == [1, 0, 0, 2, 0, 0] and g.echo_id() == "delay_line" and g.cell and g.heat == 3)
	# Packmule
	_with(0, [_seat()])
	var plain := _gold_speed()
	_with(0, [_seat(Gear.P_MULE)])
	var mule := _gold_speed()
	_with(0, [_seat(Gear.P_MULE, Gear.T_HARNESS)])
	var both := _gold_speed()
	t._ok("Packmule: gold bar 55% -> 68% speed (81% with the Carry Harness)", absf(plain - 0.55) < 0.03 and absf(mule - 0.685) < 0.03
		and absf(both - 0.81) < 0.03, "(%.2f, %.2f, %.2f)" % [plain, mule, both])
	# Quick Fingers
	_with(0, [_seat(Gear.P_FINGERS)])
	var base := Lockpick.new()
	var lp := Lockpick.new()
	prog.tune_lockpick(lp, "A")
	_with(0, [_seat(Gear.P_FINGERS, Gear.T_WRENCH)])
	var lp2 := Lockpick.new()
	prog.tune_lockpick(lp2, "A")
	t._ok("Quick Fingers: sweet spot 15% wider (x1.38 with the Tension Wrench)", absf(lp.width / base.width - 1.15) < 0.001
		and absf(lp2.width / base.width - 1.38) < 0.001, "(%.3f, %.3f)" % [lp.width / base.width, lp2.width / base.width])
	# Cool Head: a guard looking straight at you fills 20% slower
	var sus0 := _guard_sus(0, 2.0, false, false)
	var sus1 := _guard_sus(Gear.P_COOL, 2.0, false, false)
	t._ok("Cool Head: suspicion fills 20% slower on you", sus0 > 0.0 and absf(sus1 / sus0 - 0.8) < 0.001, "(%.4f -> %.4f)" % [sus0, sus1])
	# Soft Step: sprinting 1 tile behind a guard is heard, unless you have Soft Step (half range)
	var heard := _guard_sus(0, 3.0, true, true)      # (a sprint carries 4 tiles; Soft Step: 2)
	var soft := _guard_sus(Gear.P_SOFT, 3.0, true, true)
	t._ok("Soft Step: guards hear your sprint from half as far", heard > 0.0 and soft == 0.0, "(%.4f vs %.4f)" % [heard, soft])
	# hashed and deterministic: the perk code is in the world hash, and a replay matches
	_with(0, [_seat(), _seat()], 2)
	game.start_turn()
	game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
	var h_plain: int = game.world_hash()
	var runs: Array = []
	for i in 2:
		_with(0, [_seat(Gear.P_MULE | Gear.P_FINGERS), _seat(Gear.P_SOFT)], 2)
		var plans: Array = t.ref_plans(0, 2)["loops"]
		for p in plans:
			game.start_turn()
			t._play(p)
			if game.state_name() != "BRIEFING":
				break
		runs.append([game.world_hash(), game.state_name()])
		if i == 0:
			_with(0, [_seat(Gear.P_MULE | Gear.P_FINGERS), _seat(Gear.P_SOFT)], 2)
			game.start_turn()
			game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
			runs.append(game.world_hash())
	t._ok("perks are hashed (same tick, different perks -> different world hash)", runs[1] != h_plain)
	t._ok("...and deterministic (the same heist with perks replays to the same hash)", runs[0] == runs[2] and runs[0][1] == "WON",
		"(%s / %s)" % [str(runs[0]), str(runs[2])])
	# the Crew Board: one point per rank, rank gates, free respec, and the local seat's code
	prog.reset_state()
	var r1 := prog.toggle_perk("quick_fingers")
	var r2 := prog.toggle_perk("soft_step")          # needs rank 2
	prog.rep = Progression.rep_for_rank(3)
	var r3 := prog.toggle_perk("packmule")           # 2 points: 1 + 2 = 3 = rank 3
	var r4 := prog.toggle_perk("soft_step")          # out of points
	var code := Gear.new(prog.local_code(1))
	t._ok("Crew Board: one point per Crew Rank, rank gates, the perks go in your seat's code", r1 == "" and r2 != "" and r3 == ""
		and r4 == "Not enough points" and prog.perk_spent() == 3 and code.perks[0] == Gear.P_FINGERS | Gear.P_MULE,
		"(%s / %s / %s / %s)" % [r1, r2, r3, r4])
	prog.respec()
	t._ok("...respec is free and refunds every point", prog.perks.is_empty() and prog.perk_bits() == 0 and prog.perk_spent() == 0)
	prog.reset_state()
	game.run_cmd("loadout", 0)


func _intel() -> void:
	var prog: Progression = game.prog
	prog.reset_state()
	game.run_cmd("loadout", 0)
	# the same few seconds of heist 4, without and with every intel
	var res: Array = []
	for with_intel in [false, true]:
		prog.intel = {"3": ["blueprint", "guard_schedule", "camera_feed", "insider_tip"]} if with_intel else {}
		game.set_players(2)
		game.load_level(3)
		game.start_turn()
		var seen_at_start := 0
		for i in game.fog.seen.size():
			seen_at_start += game.fog.seen[i]
		var plans: Dictionary = t.h4_plans()
		t._play([plans["a1"], plans["b1"]], 60 * 12)
		res.append({"hash": game.world_hash(), "intel": game.fog.intel, "tip": game.fog.tip, "seen": seen_at_start,
			"code": game.level.gear.code})
	t._ok("intel only affects the viewer: same world hash and loadout code with or without it",
		res[0]["hash"] == res[1]["hash"] and res[0]["code"] == res[1]["code"] and res[0]["intel"] == 0 and res[1]["intel"] == 15,
		"(%d vs %d)" % [res[0]["hash"], res[1]["hash"]])
	t._ok("...the Blueprint shows the layout without marking anything as scouted; the tip marks a secret",
		res[0]["seen"] == res[1]["seen"] and res[1]["tip"] != Vector2i(-1, -1) and game.level.secrets.has(res[1]["tip"]),
		"(scouted %d vs %d, tip %s)" % [res[0]["seen"], res[1]["seen"], str(res[1]["tip"])])
	# buying: Crew Fund, per contract, once each; rank-gated tip; spent when the contract pays out
	prog.reset_state()
	var fund := prog.crew_fund
	var b1 := prog.buy_intel(0, "blueprint")
	var b2 := prog.buy_intel(0, "blueprint")
	var b3 := prog.buy_intel(0, "insider_tip")      # Crew Rank 3
	t._ok("intel is bought per contract from the Crew Fund, once each (the tip needs Crew Rank 3)", b1 and not b2 and not b3
		and prog.crew_fund == fund - 200 and prog.intel_mask(0) == Fog.I_BLUEPRINT and prog.intel_mask(1) == 0)
	game.run_cmd("loadout", 0)
	game.set_players(2)
	game.load_level(0)
	var on_tablet: int = game.fog.intel
	for plans in t.ref_plans(0, 2)["loops"]:
		game.start_turn()
		t._play(plans)
		if game.state_name() != "BRIEFING":
			break
	t._ok("...shows on the tablet for that heist and is used up when it pays out", on_tablet == Fog.I_BLUEPRINT
		and game.state_name() == "WON" and prog.intel_for(0).is_empty())
	prog.reset_state()
	game.run_cmd("loadout", 0)


func _save_migration() -> void:
	# an MVP-era save: none of the new keys
	var old := ConfigFile.new()
	old.set_value("progression", "crew_fund", 1234)
	old.set_value("progression", "personal_cut", 400)
	old.set_value("progression", "rep", 1000)     # Crew Rank 3 (design pass 2 rep curve)
	old.set_value("progression", "owned", {"tension_wrench": true})
	old.set_value("progress", "intro_seen", true)
	var a := Progression.new()
	a.persist = false
	a.load_from(old)
	t._ok("an old save without the new keys loads with the classic look, no perks, no intel", a.crew_fund == 1234 and a.personal == 400
		and a.outfit == Cosmetics.DEFAULT and a.wardrobe.is_empty() and a.perks.is_empty() and a.intel.is_empty()
		and a.owned.has("tension_wrench"))
	# new keys, round trip through a real file
	a.wardrobe = {"beret": true, "trail_amber": true}
	a.outfit = {"color": "color_pink", "hat": "beret", "mask": "band", "body": "stripes", "mitt": "mitt_classic", "back": "back_none", "trail": "trail_amber"}
	a.perks = {"quick_fingers": true, "soft_step": true}
	a.intel = {"2": ["camera_feed", "guard_schedule"]}
	a.save_to(old)
	var path := "user://test_wardrobe_roundtrip.cfg"
	old.save(path)
	var cfg2 := ConfigFile.new()
	cfg2.load(path)
	var b := Progression.new()
	b.load_from(cfg2)
	t._ok("save/load round trip keeps the wardrobe, outfit, perks and intel", b.wardrobe.has("beret") and b.outfit == a.outfit
		and b.perks.has("quick_fingers") and b.perks.has("soft_step") and b.intel_mask(2) == Fog.I_CAMS | Fog.I_GUARDS
		and b.local_code(1) == a.local_code(1) and cfg2.get_value("progress", "intro_seen", false) == true)
	# a tampered / out-of-date save is cleaned up
	cfg2.set_value("progression", "outfit", {"hat": "jetpack", "mask": "nope", "body": 7, "trail": "trail_rose"})
	cfg2.set_value("progression", "wardrobe", {"jetpack": true, "bogus": true, "beanie": true})
	cfg2.set_value("progression", "perks", {"cool_head": true, "silver_tongue": true, "quick_fingers": true})
	cfg2.set_value("progression", "intel", {"1": ["blueprint", "bent_cop", 5], "x": "junk"})
	var c := Progression.new()
	c.load_from(cfg2)
	t._ok("...and a tampered save is cleaned up (wrong slot, unowned, unknown, over the points)",
		c.outfit == Cosmetics.DEFAULT and c.wardrobe.keys() == ["jetpack"] and c.perks.keys() == ["quick_fingers"]
		and c.intel_for(1) == ["blueprint", "bent_cop"] and not c.intel.has("x"), "(%s, %s, %s)" % [str(c.outfit), str(c.perks), str(c.intel)])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	a.free()
	b.free()
	c.free()


func _net_profile() -> void:
	var net: Net = game.net
	var clean := Cosmetics.sanitize({"hat": "headphones", "mask": 3, "back": "nonexistent"})
	t._ok("seat styles from the network are sanitized", clean["hat"] == "headphones" and clean["mask"] == "band"
		and clean["back"] == "back_none")
	# an older peer's seats info (no style / perks / intel keys) still works
	var keep: Array = net.seat_style.duplicate()
	net._seats({"peer": [0, 0, 0, 0, 0, 0], "name": ["", "", "", "", "", ""], "ready": [false, false, false, false, false, false], "ping": [0, 0, 0, 0, 0, 0]})
	t._ok("...and seats info without the profile keys is accepted", net.seat_style == keep and net.crew_intel == 0)
	net._seats({"peer": [0, 0, 0, 0, 0, 0], "name": ["", "", "", "", "", ""], "ready": [false, false, false, false, false, false], "ping": [0, 0, 0, 0, 0, 0],
		"style": [{}, FANCY_B, {"hat": "bogus"}, {}, {}, {}], "perks": [0, 6, 0, 0, 0, 0], "intel": 0})
	t._ok("...with them, every seat's look and perks arrive", net.seat_style[1]["hat"] == "headphones"
		and net.seat_style[2]["hat"] == "beanie" and net.seat_perks[1] == 6)
	net.seat_style = [{}, {}, {}, {}, {}, {}]
	net.seat_perks = [0, 0, 0, 0, 0, 0]
