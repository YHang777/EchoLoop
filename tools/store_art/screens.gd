extends "res://tests/shots_phase2.gd"
## Microsoft Store screenshots: eight clean gameplay moments, rendered natively at 1920x1080
## by the real game (bots drive the simulation; the HUD is the real HUD, the first-loop
## controls bar and the event feed are kept out of the frame).
## Needs a GPU (not --headless). Run from the project folder:
##   godot --path . --script res://tools/store_art/screens.gd -- --no-save [names...] [--out DIR]
## No names = all eight. Writes packaging/store_assets/screenshots/NN_name.png.

const SIZE := Vector2i(1920, 1080)
const CHASE_T := [160]   # ticks after the grab: running the money bag down the hall
const PICK_LOOKS := [[0.4, 0.06, false]]   # first person, level: safe, wrench and the spotter readout (mittens small)
const SHOTS_ALL := ["crew", "tablet", "wheel", "lockpick", "guard", "chase", "wardrobe", "payout"]

var out_dir := "res://packaging/store_assets/screenshots/"
var only: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		if args[i] == "--out" and i + 1 < args.size():
			out_dir = args[i + 1].trim_suffix("/") + "/"
			i += 1
		elif not args[i].begins_with("--"):
			only.append(args[i])
		i += 1
	root.size = SIZE
	super()


## Saves a frame (name gets its store number). Hides the event feed and the first-loop controls bar.
func _snap(name: String) -> void:
	game.fx_turn_start = -10.0
	game.feed.clear()
	var saved_loop: int = game.loop_no
	if game.loop_no == 1:
		game.loop_no = 2          # the controls hint bar shows only in loop 1
	print("  ", name, ": state ", game.state_name(), " loop ", saved_loop, " tick ", game.tick)
	await _wait(45)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	game.loop_no = saved_loop
	if img.get_size() != SIZE:
		root.size = SIZE
		await _wait(10)
		await RenderingServer.frame_post_draw
		img = root.get_texture().get_image()
	if img.get_size() != SIZE:
		push_error("frame is %s, not %s" % [img.get_size(), SIZE])
	img.convert(Image.FORMAT_RGB8)
	var abs_dir := ProjectSettings.globalize_path(out_dir) if out_dir.begins_with("res://") else out_dir
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var n := SHOTS_ALL.find(name) + 1
	var path := out_dir + "%02d_%s.png" % [n, name]
	img.save_png(path)
	print("shot ", path, " ", img.get_size())


func _want(n: String) -> bool:
	return only.is_empty() or n in only


## Ends the loop (everyone votes "done") and starts the next one: the ghosts replay it.
func _end_loop() -> void:
	var cap := 0
	while game.is_playing() and cap < 20000:
		cap += 1
		var ins: Array = []
		for l in game.lives:
			ins.append(Actor.NEUTRAL | Actor.END)
		game.sim_tick(ins)
	if game.state_name() == "REWIND":
		game._show_briefing()
	game.start_turn()
	game.freeze_ticks = 0


func _shots() -> void:
	await _wait(5)
	root.size = SIZE          # the project's window override (1600x900) is applied after _initialize
	await _wait(5)
	game.show_paths = false
	game.variant_override = BASE_LAYOUT.duplicate()
	game.prog.persist = false
	for n in SHOTS_ALL:
		if _want(n):
			# heist 4 shots use the hand-tuned layout 0 (as the co-op tests); heist 1 its seeded default
			game.variant_override = BASE_LAYOUT.duplicate() if n in ["crew", "tablet", "wheel", "guard"] else {}
			game.prog.payout_ui.visible = false
			game.tablet_up = false
			game.lockpick = null
			game.third_person = false
			await call("_s_" + n)
	quit()


# ------------------------------------------------------------------ the eight moments

## Heist 4, loop 2: the live crew walks in past their own echoes boosting into the vent.
func _s_crew() -> void:
	var plans: Dictionary = h4_plans()
	game.set_players(2)
	game.load_level(H4)
	game.start_turn()
	game.freeze_ticks = 0
	_play([plans["a1"], plans["b1"]], 60 * 26)
	_end_loop()
	var N := Actor.NEUTRAL
	for i in int(60 * 1.9):
		game.sim_tick([N, N])
	var A: Actor = game.lives[0]
	var B: Actor = game.lives[1]
	var ga: Actor = game.ghosts[0]
	var gb: Actor = game.ghosts[1]
	print("  ghosts ", Level.cell_of(ga.position), " ", Level.cell_of(gb.position), " live ", Level.cell_of(A.position), " ", Level.cell_of(B.position))
	var mid: Vector2 = (ga.position + gb.position) * 0.5
	_place(A, mid + Vector2(-1.2, 3.2) * Level.TILE)
	_place(B, mid + Vector2(0.9, 2.4) * Level.TILE)
	A.facing = (mid - A.position).normalized()
	B.facing = (A.position - B.position).normalized()
	game.sim_tick([N | Actor.yaw_to_q((mid - A.position).angle()), N | Actor.yaw_to_q(B.facing.angle())])
	game.third_person = true
	_look((mid - A.position).angle() + 0.12, -0.25)
	await _snap("crew")
	game.third_person = false


## Heist 4, loop 2: the planning tablet with the scouted map and the ghosts' marks.
func _s_tablet() -> void:
	var plans: Dictionary = h4_plans()
	game.set_players(2)
	game.load_level(H4)
	game.start_turn()
	game.freeze_ticks = 0
	_play([plans["a1"], plans["b1"]], 60 * 26)
	_end_loop()
	_play([plans["a2"], []], 60 * 8)
	game.tablet_up = true
	await _snap("tablet")
	game.tablet_up = false


## Heist 4, loop 2: live A takes the second spoke of the vault wheel, B's echo holds the first.
func _s_wheel() -> void:
	var plans: Dictionary = h4_plans()
	game.set_players(2)
	game.load_level(H4)
	game.start_turn()
	game.freeze_ticks = 0
	_play([plans["a1"], plans["b1"]])
	_end_loop()
	var lv: Level = game.level
	var sts := [{"step": 0}, {"step": 0}]
	var a2: Array = plans["a2"]
	var A: Actor = game.lives[0]
	var cap := 0
	while game.is_playing() and cap < 60 * 60:
		cap += 1
		game.sim_tick(bot_inputs([a2, []], sts))
		if A.position.distance_to(Level.center(Vector2i(44, 24))) < 6.0 and sts[0]["step"] >= a2.find({"hold": true}) + 1:
			break
	for i in 70:
		game.sim_tick(bot_inputs([a2, []], sts))
	game.third_person = true
	var gB: Actor = game.ghosts[1]
	print("  wheel: A ", Level.cell_of(A.position), " ghost B ", Level.cell_of(gB.position))
	_look((gB.position - A.position).angle() + 0.55, -0.42)
	await _snap("wheel")
	game.third_person = false


## Heist 1, loop 2: A cracks the safe while B spots from the terminal (third person).
func _s_lockpick() -> void:
	var R: Dictionary = ref_plans(0, 2)
	game.set_players(2)
	game.load_level(0)
	_loop(R["loops"][0])
	game.start_turn()
	game.freeze_ticks = 0
	var rob: Array = R["loops"][1][0]
	var at_safe := rob.find({"crack": 1})
	var sts := [{"step": 0}, {"step": 0}]
	while game.is_playing() and sts[0]["step"] < at_safe:
		game.sim_tick(bot_inputs([rob, []], sts))
	_place(game.lives[1], Level.center(game.level.terminals[0]))
	game.sim_tick([Actor.NEUTRAL, Actor.NEUTRAL])
	game.lockpick = Lockpick.new()
	game.lockpick.pin = 2
	game.lockpick._new_pin()
	game.lockpick.needle = game.lockpick.zone + 0.2
	for i in PICK_LOOKS.size():
		game.third_person = PICK_LOOKS[i][2]
		_look(-PI / 2 + PICK_LOOKS[i][0], PICK_LOOKS[i][1])
		await _snap("lockpick" if PICK_LOOKS.size() == 1 else "lockpick_%d" % i)
	game.lockpick = null
	game.third_person = false


const GUARD_AX := 15
const GUARD_LOOKS := [[-0.25, -0.2]]   # from behind the crew member, the guard walking over to the noise

## Heist 3: a key clatters down; the smart night guard walks over to investigate (third person).
func _s_guard() -> void:
	var N := Actor.NEUTRAL
	_fresh(2, 2)
	var lv: Level = game.level
	var A: Actor = game.lives[0]
	var B: Actor = game.lives[1]
	_put(B, Vector2i(2, 4))
	_put(A, Vector2i(GUARD_AX, 7))
	var g: Dictionary = lv.guards[0]
	lv.noises.append(Level.center(Vector2i(19, 7)))
	game.sim_tick([N, N])
	game.sim_tick([N, N])
	_until_state(g, Level.G_INVESTIGATE, 200, [N, N])
	for i in 50:
		game.sim_tick([N, N])
	game.third_person = true
	for i in GUARD_LOOKS.size():
		_look(GUARD_LOOKS[i][0], GUARD_LOOKS[i][1])
		await _snap("guard" if GUARD_LOOKS.size() == 1 else "guard_%d" % i)
		print("  guard state ", g["state"], " game ", game.state_name())
	game.third_person = false


## Heist 1, loop 2: the gold bar on your back, the alarm up, police on the way.
func _s_chase() -> void:
	var R: Dictionary = ref_plans(0, 2)
	game.set_players(2)
	game.load_level(0)
	_loop(R["loops"][0])
	game.start_turn()
	game.freeze_ticks = 0
	var rob: Array = R["loops"][1][0]
	var sts := [{"step": 0}, {"step": 0}]
	var out := rob.size() - 1
	while game.is_playing() and sts[0]["step"] < out:
		game.sim_tick(bot_inputs([rob, []], sts))
	var A: Actor = game.lives[0]
	game.third_person = true
	var done_t := 0
	for t in CHASE_T:
		while done_t < t and game.is_playing():
			game.sim_tick(bot_inputs([rob, []], sts))
			done_t += 1
		print("  chase t ", t, " at ", Level.cell_of(A.position))
		_look(A.facing.angle(), -0.2)
		await _snap("chase" if CHASE_T.size() == 1 else "chase_%d" % t)
	game.third_person = false


## The hideout wardrobe: a dressed-up crew member and their echo trail on the plinth.
func _s_wardrobe() -> void:
	var prog: Progression = game.prog
	prog.reset_state()
	prog.crew_fund = 2840
	prog.personal = 1340
	prog.rep = 760
	prog.wardrobe = {"cat_beanie": true, "domino": true, "dots": true, "mitt_lemon": true, "jetpack": true, "trail_rose": true,
		"headphones": true, "visor": true, "duffel": true, "beret": true, "bandana": true, "camo": true}
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	var h = prog.hideout
	h.open(6)
	prog.outfit = Cosmetics.sanitize({"hat": "cat_beanie", "mask": "domino", "body": "dots", "mitt": "mitt_lemon",
		"back": "jetpack", "trail": "trail_rose"}, prog.wardrobe)
	h.lounge.wslot = 0
	h.sel[6] = Cosmetics.SLOTS.size() + 8
	h.lounge.preview_yaw = PI - 0.45
	await _snap("wardrobe")
	h.lounge.preview_yaw = NAN
	prog.outfit = Cosmetics.DEFAULT.duplicate()
	h.close()
	prog.reset_state()


## Heist 1 won in two loops: the payout receipt.
func _s_payout() -> void:
	var prog: Progression = game.prog
	prog.reset_state()
	prog.crew_fund = 2840
	prog.personal = 615
	prog.rep = 520
	prog.heat = 2
	game.run_cmd("loadout", Gear.encode([{"tools": Gear.T_HARNESS, "smoke": 1}, {}], 0, false, 2))
	prog.synced_code = Gear.encode([{"tools": Gear.T_HARNESS, "smoke": 1}, {}], 0, false, 2)
	game.test_mode = true
	game.set_players(2)
	game.load_level(0)
	var R: Dictionary = ref_plans(0, 2)
	game.start_turn()
	_play(R["loops"][0])
	game.start_turn()
	_play(R["loops"][1])
	print("  payout run: ", game.state_name(), " ", game.message)
	game.test_mode = false
	prog.payout_ui.show_receipt()
	await _wait(60)
	await create_timer(2.0).timeout
	await _snap("payout")
	prog.payout_ui.visible = false
