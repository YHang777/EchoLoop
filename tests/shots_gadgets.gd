extends "res://tests/shots.gd"
## Screens of the gadgets and guard archetypes in action -> shots/gad_*.png
## Run (needs a GPU, not headless):  godot --path . --script res://tests/shots_gadgets.gd -- --no-save [names,...]

const N := Actor.NEUTRAL

const HALL := {
	"name": "T. Gadget hall", "hint": "", "goal": "", "theme": "bank", "loop_seconds": 60, "police_seconds": 20,
	"max_loops": 4, "par": 2, "par_solo": 3,
	"map": [
		"################",
		"#1.............#",
		"#2.............#",
		"#..............#",
		"#....~~........#",
		"#..............#",
		"#..........J...#",
		"#.............X#",
		"################",
	],
	"legend": {},
	"guards": [],
}


func _fresh(n_players: int, idx := H4) -> void:
	super(n_players, idx)
	game.freeze_ticks = 0


func _ticks2(n: int, f: Callable) -> void:
	for i in n:
		game.sim_tick(f.call(i))


func _kit_room(slots: Array, guards: Array, up: Array = []) -> void:
	game.run_cmd("loadout", 0)
	var sl: Array = []
	for s in slots:
		sl.append([Gadgets.gid(s[0]), int(s[1])])
	while sl.size() < 3:
		sl.append([0, 0])
	var bits := 0
	for id in up:
		bits |= 1 << Gadgets.gid(id)
	game.run_cmd("kit", Gear.encode_kit(0, sl, bits))
	var kit: int = Gear.encode_kit(0, sl, bits)
	_room(HALL, 2, {"guards": guards})
	# offline the attempt takes the saved loadout: install this kit directly (visual check only)
	game.prog.synced_kit = [kit, 0, 0, 0]
	game.level.gear = Gear.new(0, game.prog.synced_kit)
	game.prog.prepare_loop(game)
	game.show_paths = false


func _at(a: Actor, c: Vector2i) -> void:
	_place(a, Level.center(c))
	a.vel = Vector2.ZERO


func _face(yaw: float, slot := -1) -> int:
	return N | Actor.yaw_to_q(yaw) | (Gear.slot_bits(slot) if slot >= 0 else 0)


func _tp(yaw: float, pitch: float) -> void:
	game.third_person = false
	_look(yaw, pitch)


func _shots() -> void:
	await _wait(5)
	var only: Array = []
	for x in OS.get_cmdline_user_args():
		if not String(x).begins_with("--"):
			only = String(x).split(",")
	var want := func(n: String) -> bool: return only.is_empty() or only.has(n)
	var A: Actor
	var B: Actor

	# ---- the line-up: every archetype side by side (plus the classic guard)
	if want.call("lineup"):
		var row := []
		var kinds := ["guard", "sleepy", "hound", "chief", "drone", "watcher"]
		for i in kinds.size():
			row.append({"type": kinds[i], "post": [3 + i * 2, 2], "face": 90.0, "range": 0.5, "fov": 30.0, "smart": false})
		_kit_room([], row)
		A = game.lives[0]
		B = game.lives[1]
		_at(A, Vector2i(8, 7))
		_at(B, Vector2i(14, 6))
		_ticks2(20, func(_i): return [_face(-PI / 2), N])
		game.third_person = false
		_look(-PI / 2, -0.12)
		await _snap("gad_lineup")
		_at(A, Vector2i(5, 4))
		_ticks2(2, func(_i): return [_face(-PI / 2), N])
		_look(-PI / 2 - 0.25, -0.15)
		await _snap("gad_lineup_fp")

	# ---- states: Snoozer napping, hound tracking, chief on the radio, drone EMP'd, owl double-take
	if want.call("states"):
		var gs := [
			{"type": "sleepy", "post": [4, 2], "face": 90.0, "range": 0.5},
			{"type": "hound", "path": [[7, 2], [7, 2]], "range": 0.5, "speed": 1.0},
			{"type": "chief", "post": [10, 2], "face": 90.0, "range": 0.5, "smart": true},
			{"type": "drone", "path": [[13, 2], [13, 2]], "face": 90.0, "speed": 1.0},
		]
		_kit_room([["emp_puck", 1]], gs)
		A = game.lives[0]
		B = game.lives[1]
		var lv: Level = game.level
		_at(B, Vector2i(1, 1))
		_at(A, Vector2i(13, 5))
		_ticks2(1, func(_i): return [_face(-PI / 2, 0), N])
		lv.guards[0]["sleep_t"] = 600
		lv.guards[1]["state"] = GuardTypes.G_TRACK
		lv.guards[1]["route"] = [lv.guards[1]["pos"]]
		lv._investigate(lv.guards[2], Level.center(Vector2i(10, 1)))
		_at(A, Vector2i(8, 7))
		_ticks2(20, func(_i): return [_face(-PI / 2), N])
		lv.guards[1]["state"] = GuardTypes.G_TRACK
		_tp(-PI / 2, -0.25)
		await _snap("gad_states")

	# ---- decoy egg + EMP puck dome
	if want.call("throw"):
		_kit_room([["decoy_egg", 1], ["emp_puck", 1]], [{"type": "drone", "path": [[10, 2], [10, 5]], "speed": 0.6}])
		A = game.lives[0]
		B = game.lives[1]
		_at(B, Vector2i(1, 7))
		_at(A, Vector2i(7, 3))
		_ticks2(1, func(_i): return [_face(0.0, 1), N])
		_at(A, Vector2i(3, 6))
		_ticks2(1, func(_i): return [_face(0.0, 0), N])
		_ticks2(14, func(_i): return [_face(0.0), N])
		_at(A, Vector2i(2, 6))
		_tp(-0.35, -0.3)
		await _snap("gad_decoy_emp")

	# ---- tranq dart streak + the darted guard, sticky cam on the wall
	if want.call("dart"):
		_kit_room([["tranq_dart", 1], ["sticky_cam", 1]], [{"post": [9, 3], "face": -90.0, "range": 1.0}])
		A = game.lives[0]
		B = game.lives[1]
		_at(B, Vector2i(1, 7))
		_at(A, Vector2i(4, 3))
		_ticks2(1, func(_i): return [_face(0.0, 1), N])
		_ticks2(3, func(_i): return [_face(0.0), N])
		_ticks2(1, func(_i): return [_face(0.0, 0), N])
		_ticks2(5, func(_i): return [_face(0.0), N])
		_tp(0.2, -0.25)
		await _snap("gad_dart_cam")

	# ---- grapple line over the chasm
	if want.call("grapple"):
		_kit_room([["grapple_line", 1]], [])
		A = game.lives[0]
		B = game.lives[1]
		_at(B, Vector2i(2, 6))
		_at(A, Vector2i(4, 4))
		_ticks2(1, func(_i): return [_face(0.0, 0), N])
		_ticks2(6, func(_i): return [_face(0.0), N])
		_tp(-0.9, -0.25)
		await _snap("gad_grapple")

	# ---- cardboard box, skates, jammer, goo with a stuck guard
	if want.call("box"):
		_kit_room([["cardboard_box", 1], ["signal_jammer", 1], ["sticky_goo", 1]],
			[{"path": [[11, 5], [11, 5]], "range": 0.5, "speed": 1.0}])
		A = game.lives[0]
		B = game.lives[1]
		_at(B, Vector2i(1, 1))
		_at(A, Vector2i(11, 5))
		_ticks2(1, func(_i): return [_face(0.0, 2), N])
		_at(A, Vector2i(6, 3))
		_ticks2(1, func(_i): return [_face(0.0, 1), N])
		_at(A, Vector2i(8, 6))
		_ticks2(1, func(_i): return [_face(-PI / 2, 0), N])
		_ticks2(20, func(_i): return [_face(-PI / 2), N])
		# look at the box from B's side: swap who we watch by putting A's camera far back
		_at(B, Vector2i(5, 7))
		_tp(-0.6, -0.3)
		await _snap("gad_box_jam_goo")

	# ---- echo anchor ring, ghost veil dome, magnet beam
	if want.call("echo"):
		_kit_room([["echo_anchor", 1], ["ghost_veil", 1], ["magnet_glove", 1]], [])
		A = game.lives[0]
		B = game.lives[1]
		_at(B, Vector2i(1, 1))
		_at(A, Vector2i(3, 2))
		_ticks2(1, func(_i): return [_face(0.0, 0), N])
		_at(A, Vector2i(6, 2))
		_ticks2(1, func(_i): return [_face(0.0, 1), N])
		_at(A, Vector2i(7, 6))
		_ticks2(1, func(_i): return [_face(0.0, 2), N])
		_ticks2(3, func(_i): return [_face(0.0), N])
		_at(A, Vector2i(3, 6))
		_tp(-0.55, -0.3)
		await _snap("gad_anchor_veil_magnet")

	# ---- the Armory (kit cards, slots, detail) and the Workshop's Mk II upgrades
	if want.call("armory"):
		var prog: Progression = game.prog
		prog.persist = false
		prog.reset_state()
		prog.crew_fund = 4200
		prog.rep = Progression.rep_for_rank(8)
		prog.workshop = 2
		prog.stock = {"smoke_charge": 2, "decoy_egg": 3, "tranq_dart": 2, "grapple_line": 1, "emp_puck": 1, "sticky_goo": 2}
		prog.owned["tranq_dart_mk2"] = true
		prog.loadout["seats"][0] = {"tools": [], "kit": [["decoy_egg", 2], ["tranq_dart", 1], ["", 0]]}
		game.set_players(1)
		game.load_level(0)
		game.state = game.State.TITLE
		prog.hideout.open(2)
		prog.hideout.sel[2] = 4
		await _snap("gad_armory")
		prog.hideout.open(3)
		prog.hideout.sel[3] = 8
		await _snap("gad_workshop")
		prog.hideout.close()
	quit()
