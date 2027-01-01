extends "res://tests/run_tests.gd"
## Screenshots of the progression screens for visual review (needs a GPU, not headless).
## Run:  godot --path . --script res://tests/progression_shots.gd -- --no-save     (writes shots/prog_*.png)
## The real save file is backed up first and restored at the end.

const SAVE := "user://echo_loop_save.cfg"
var _backup := PackedByteArray()
var _had_save := false


func _initialize() -> void:
	_had_save = FileAccess.file_exists(SAVE)
	if _had_save:
		_backup = FileAccess.get_file_as_bytes(SAVE)
	game = load("res://scenes/main.tscn").instantiate()
	game.bot_driven = true
	root.add_child(game)
	_shots.call_deferred()


func _restore() -> void:
	if _had_save:
		var f := FileAccess.open(SAVE, FileAccess.WRITE)
		f.store_buffer(_backup)
		f.close()
	elif FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _snap(name: String, frames := 40) -> void:
	game.fx_turn_start = -10.0
	await _wait(frames)
	await create_timer(frames / 40.0).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	root.get_texture().get_image().save_png("res://shots/prog_%s.png" % name)
	print("shot ", name)


func _demo_wallet(prog: Progression, rep := 520) -> void:
	prog.reset_state()
	prog.crew_fund = 2840
	prog.personal = 615
	prog.rep = rep
	prog.heat = 2
	prog.owned = {"tension_wrench": true, "carry_harness": true}
	prog.stock = {"smoke_charge": 3, "door_wedge": 2, "extra_loop_cell": 1}
	prog.loadout["seats"][0] = {"tools": ["tension_wrench", "carry_harness"], "kit": [["smoke_charge", 1], ["door_wedge", 1], ["", 0]]}
	prog.loadout["seats"][1] = {"tools": ["carry_harness"], "kit": [["smoke_charge", 1], ["", 0], ["", 0]]}
	prog.loadout["cell"] = true
	prog.clears = {"0": 2, "1": 1}
	prog.history = [
		{"result": "won", "level": "2. Over the Gap", "net": 1418, "heat": 2},
		{"result": "busted", "level": "3. The Night Shift", "net": 0, "heat": 1},
		{"result": "won", "level": "1. Hold the Doors", "net": 1152, "heat": 0},
	]


func _shots() -> void:
	await _wait(5)
	var prog: Progression = game.prog
	prog.persist = false
	_demo_wallet(prog)
	await _snap("0_title")

	# ---- a won heist: L1 duo at Heat 2, the payout receipt
	game.run_cmd("loadout", Gear.encode([{"tools": Gear.T_HARNESS, "smoke": 1}, {}], 0, false, 2))
	prog.synced_code = Gear.encode([{"tools": Gear.T_HARNESS, "smoke": 1}, {}], 0, false, 2)
	game.test_mode = true                      # the sim code path of the tests (no REWIND), visuals off for a moment
	game.set_players(2)
	game.load_level(0)
	var hold_p := [V(2, 13)]
	var hold_q := [V(2, 9), V(28, 9), V(28, 13), V(25, 13)]
	var rob := [V(2, 9), V(18, 9), V(18, 5), V(17, 5), V(16, 4), V(18, 5), V(19, 5), {"crack": 1}, {"use": 1}, V(18, 5), V(18, 9),
		V(28, 9), V(28, 13), V(19, 13)]
	game.start_turn()
	_play([hold_p, hold_q])
	game.start_turn()
	_play([rob, []])
	game.test_mode = false
	prog.payout_ui.show_receipt()
	await _snap("1_payout_won", 90)

	# ---- busted and walked away
	prog.payout_ui.visible = false
	prog.last_payout = {"result": "busted", "level": "3. The Night Shift", "level_index": 2, "loops": 3, "rep": 25,
		"rank_before": 4, "rep_before": 495, "heat_before": 2, "heat_after": 4,
		"lost": {"smoke_charge": 2, "door_wedge": 1}, "crew": 2, "boss": true}
	prog.payout_ui.show_receipt()
	await _snap("2_payout_busted", 70)
	prog.payout_ui.visible = false

	# ---- the hideout tabs
	_demo_wallet(prog)
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	prog.hideout.open(0)
	await _snap("3_contracts")
	prog.hideout.open(2)
	prog.hideout.sel[2] = 0
	await _snap("4_armory")
	# armory with a 3-player online crew (host)
	game.net.active = true
	game.net.is_host = true
	game.net.seat_peer = [1, 2, 3, 0, 0, 0]
	prog.hideout.seat = 1
	prog.hideout.sel[2] = _buy_rows() + 1
	await _snap("4b_armory_crew")
	game.net.active = false
	game.net.is_host = false
	game.net.seat_peer = [0, 0, 0, 0, 0, 0]
	prog.hideout.seat = 0
	prog.hideout.open(3)
	prog.hideout.sel[3] = 1
	await _snap("5_workshop")
	prog.hideout.open(4)
	await _snap("6_echo_lab_locked")
	_demo_wallet(prog, 760)
	prog.owned["echo_trim"] = true
	prog.owned["paradox_damper"] = true
	prog.loadout["echo"] = "echo_trim"
	prog.hideout.open(4)
	prog.hideout.sel[4] = 1
	await _snap("7_echo_lab")
	prog.hideout.open(7)
	await _snap("8_fence")
	prog.hideout.toast("Bought Smoke Charge  (-$60)")
	prog.hideout.open(2)
	await _snap("9_armory_toast", 12)
	await _new_tabs()
	prog.hideout.close()

	# ---- briefing: loadout card, then the Echo Trim editor after one loop
	game.test_mode = true
	game.run_cmd("loadout", Gear.encode([{"tools": Gear.T_WRENCH | Gear.T_HARNESS, "smoke": 1, "wedge": 1}], 1, true, 2))
	game.set_players(1)
	game.load_level(0)
	game.start_turn()
	_play([[V(2, 9), V(18, 9), V(18, 5), V(19, 5), {"until": 20.0}]], 60 * 21)
	while game.is_playing():
		game.sim_tick([Actor.NEUTRAL | Actor.END])
	game.test_mode = false
	await _snap("10_briefing_loadout")
	prog.gear_hud.begin_edit()
	prog.gear_hud.edit_ticks = 60 * 12
	await _snap("11_echo_trim")
	prog.gear_hud.editing = false

	# ---- in the heist: smoke in front of the guard (L3), gadget chips, scanner ETA
	game.test_mode = true
	game.run_cmd("loadout", Gear.encode([{"tools": Gear.T_SCANNER, "smoke": 2, "wedge": 1}], 0, false, 0))
	game.set_players(1)
	game.load_level(2)
	game.start_turn()
	_play([[V(2, 8), V(9, 8), {"smoke": 1}]], 60 * 6)
	game.level.police_ticks = 17 * 60 + 24
	game.test_mode = false
	game.freeze_ticks = 0
	game.local_view().yaw = 0.0
	game.local_view().pitch = -0.1
	await _snap("12_smoke_ingame")
	game.third_person = true
	await _snap("12b_smoke_tp")
	game.third_person = false
	await _flow()
	_restore()
	quit()


func _key(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		ev.keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		await _wait(3)


## The real keyboard flow: title -> H -> hideout -> buy a smoke -> pack it -> contract -> briefing.
func _flow() -> void:
	var prog: Progression = game.prog
	prog.reset_state()
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	await _wait(5)
	await _key(KEY_H)
	var opened: bool = prog.hideout.visible and prog.hideout.tab == 0
	await _key(KEY_E)                         # -> INTEL
	await _key(KEY_E)                         # -> ARMORY
	prog.hideout.sel[2] = 0
	await _key(KEY_ENTER)                     # buy a Smoke Charge
	var bought: bool = int(prog.stock.get("smoke_charge", 0)) == 1 and prog.crew_fund == Progression.START_FUND - 60
	prog.hideout.sel[2] = _buy_rows() + 3              # the KIT smoke row
	await _key(KEY_D)
	var packed: bool = int(prog.loadout["seats"][0]["smoke"]) == 1
	await _key(KEY_Q)                         # -> INTEL
	await _key(KEY_Q)                         # -> CONTRACTS
	prog.hideout.sel[0] = 2
	await _key(KEY_ENTER)
	await _wait(5)
	var started: bool = game.state_name() == "BRIEFING" and game.level_index == 2 and not prog.hideout.visible \
		and game.level.gear.smoke[0] == 1
	print("FLOW %s  (opened %s, bought %s, packed %s, started %s)" % ["PASS" if opened and bought and packed and started else "FAIL",
		opened, bought, packed, started])


## Armory rows before the loadout rows (only the items for sale are listed).
func _buy_rows() -> int:
	return game.prog.hideout.entries(2).filter(func(e): return e["kind"] == "buy").size()


## INTEL, CREW and WARDROBE (several outfits, front and 3/4), then the intel-revealed tablet.
func _new_tabs() -> void:
	var prog: Progression = game.prog
	var h = prog.hideout
	# INTEL for heist 4 (guards, cameras, a secret): two bought, the Camera Feed previewed
	prog.rep = 760
	prog.intel = {"3": ["blueprint", "guard_schedule"]}
	h.open(1)
	h.intel_level = 3
	h.sel[1] = 3
	await _snap("13_intel")
	# CREW: rank 5, three perks on
	prog.perks = {"quick_fingers": true, "packmule": true, "soft_step": true}
	h.open(5)
	h.sel[5] = 3
	await _snap("14_crew")
	# WARDROBE: a few outfits, each front-on and at 3/4
	prog.personal = 1340
	prog.wardrobe = {"cat_beanie": true, "domino": true, "dots": true, "mitt_lemon": true, "jetpack": true, "trail_rose": true,
		"headphones": true, "visor": true, "duffel": true, "beret": true, "bandana": true, "camo": true}
	var outfits := [
		{"hat": "cat_beanie", "mask": "domino", "body": "dots", "mitt": "mitt_lemon", "back": "jetpack", "trail": "trail_rose"},
		{"hat": "headphones", "mask": "visor", "body": "stripes", "mitt": "mitt_classic", "back": "duffel", "trail": "trail_echo"},
		{"hat": "beret", "mask": "bandana", "body": "camo", "mitt": "mitt_classic", "back": "back_none", "trail": "trail_echo"},
	]
	h.open(6)
	for i in outfits.size():
		prog.outfit = Cosmetics.sanitize(outfits[i], prog.wardrobe)
		h.lounge.wslot = 1 + i % 2
		h.sel[6] = Cosmetics.SLOTS.size() + (5 if i == 0 else 2)
		for v in [["front", PI], ["34", PI - 0.62]]:
			h.lounge.preview_yaw = v[1]
			await _snap("15_wardrobe_%d_%s" % [i, v[0]], 30)
	# the echo trail category (a ghost joins the preview)
	h.lounge.wslot = Cosmetics.SLOTS.find("trail")
	h.sel[6] = Cosmetics.SLOTS.size() + 2
	h.lounge.preview_yaw = PI - 0.5
	await _snap("15_wardrobe_trail", 30)
	h.lounge.preview_yaw = NAN
	prog.outfit = Cosmetics.DEFAULT.duplicate()
	h.close()
	# the tablet with every intel on heist 4, at the start of the job
	prog.intel = {"3": ["blueprint", "guard_schedule", "camera_feed", "insider_tip"]}
	game.test_mode = true
	game.run_cmd("loadout", 0)
	game.set_players(1)
	game.load_level(3)
	game.start_turn()
	game.freeze_ticks = 0
	for i in 30:
		game.sim_tick([Actor.NEUTRAL])
	game.tablet_up = true
	await _snap("16_tablet_intel", 50)
	game.tablet_up = false
	game.test_mode = false
