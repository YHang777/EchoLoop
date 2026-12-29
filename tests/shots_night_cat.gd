extends "res://tests/shots_gadgets.gd"
## Screens of the Night Cat and the Laser Pointer -> shots/cat_*.png
## Run (GPU, the web renderer):
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --script res://tests/shots_night_cat.gd -- --no-save [names,...]
## Phone: add --resolution 1688x780 and, after --, --touch --web-dpr=2 (names get a "_phone" suffix).

const CAT_HALL := {
	"name": "T. Cat hall", "hint": "", "goal": "", "theme": "museum", "loop_seconds": 60, "police_seconds": 20,
	"max_loops": 4, "par": 2, "par_solo": 3,
	"map": [
		"##################",
		"#1...............#",
		"#2...............#",
		"#................#",
		"#................#",
		"#................#",
		"#................#",
		"#...............X#",
		"##################",
	],
	"legend": {},
	"guards": [],
}


func _cat_room(slots: Array, guards: Array) -> void:
	game.run_cmd("loadout", 0)
	var sl: Array = []
	for s in slots:
		sl.append([Gadgets.gid(s[0]), int(s[1])])
	while sl.size() < 3:
		sl.append([0, 0])
	var kit: int = Gear.encode_kit(0, sl, 0)
	game.run_cmd("kit", kit)
	_room(CAT_HALL, 2, {"guards": guards})
	game.prog.synced_kit = [kit, 0, 0, 0]
	game.level.gear = Gear.new(0, game.prog.synced_kit)
	game.prog.prepare_loop(game)
	game.show_paths = false
	game.level_index = LevelGen.JOB0 + 2     # (not training heist 1: no tutorial beat over the shot)


func _shots() -> void:
	await _wait(5)
	var only: Array = []
	var phone := "--touch" in OS.get_cmdline_user_args()
	for x in OS.get_cmdline_user_args():
		if not String(x).begins_with("--"):
			only = String(x).split(",")
	var want := func(n: String) -> bool: return only.is_empty() or only.has(n)
	var sfx := "_phone" if phone else ""
	var A: Actor
	var B: Actor

	# ---- the cat next to the pup and the owl (silhouette and scale)
	if want.call("lineup"):
		var row := [{"type": "pup", "post": [6, 2], "face": 90.0, "range": 0.5, "fov": 30.0},
			{"type": "cat", "post": [8, 2], "face": 90.0, "range": 0.5, "fov": 30.0},
			{"type": "watcher", "post": [10, 2], "face": 90.0, "range": 0.5, "fov": 30.0},
			{"type": "guard", "post": [12, 2], "face": 90.0, "range": 0.5, "fov": 30.0}]
		_cat_room([], row)
		A = game.lives[0]
		B = game.lives[1]
		_at(A, Vector2i(9, 6))
		_at(B, Vector2i(16, 7))
		_ticks2(20, func(_i): return [_face(-PI / 2), N])
		_tp(-PI / 2, -0.1)
		await _snap("cat_lineup" + sfx)

	# ---- the cat in front of you: its cone, its "?" while you move in it
	if want.call("guard"):
		_cat_room([["laser_pointer", 2]], [{"type": "cat", "post": [9, 4], "face": 180.0}])
		A = game.lives[0]
		B = game.lives[1]
		_at(B, Vector2i(1, 1))
		_at(A, Vector2i(5, 5))
		_ticks2(14, func(i): return [Actor.encode(0, 1 if (i / 7) % 2 == 0 else -1, Actor.yaw_to_q(-0.1), false, false, false), N])
		game.third_person = false
		_look(-0.1, -0.28)
		await _snap("cat_guard" + sfx)

	# ---- the pointer in use: the beam, the dot, the cat chasing it
	if want.call("pointer"):
		_cat_room([["laser_pointer", 2]], [{"type": "cat", "post": [12, 4], "face": 180.0}])
		A = game.lives[0]
		B = game.lives[1]
		_at(B, Vector2i(1, 1))
		_at(A, Vector2i(5, 3))
		_ticks2(1, func(_i): return [_face(0.1, 0), N])
		_ticks2(80, func(i): return [_face(0.1 + i * 0.006), N])
		game.third_person = true
		_look(0.35, -0.3)
		await _snap("cat_pointer" + sfx)
		game.third_person = false
		_look(0.45, -0.3)
		await _snap("cat_pointer_fp" + sfx)

	# ---- the first-sight tip card
	if want.call("tip"):
		_cat_room([["laser_pointer", 1]], [{"type": "cat", "path": [[7, 3], [14, 3]], "speed": 1.2}])
		A = game.lives[0]
		B = game.lives[1]
		_at(B, Vector2i(1, 1))
		_at(A, Vector2i(3, 4))
		_ticks2(30, func(_i): return [_face(0.0), N])
		game.third_person = false
		_look(0.0, -0.12)
		var dh: DesignHud = game.design_hud
		if dh != null:
			dh._sight_level = game.level.get_instance_id()
			dh._sight_kind = "cat"
			dh._sight_at = Gfx.now()
			dh._sight_cell = Level.cell_of(game.level.guards[0]["pos"])
			dh._sight_next = Gfx.now() + 60.0
		await _snap("cat_tip" + sfx)

	# ---- the briefing of a dealt job with the night cat twist
	if want.call("briefing"):
		var full := -1
		for i in 40:
			var sd := (5151 + i * 7919) & LevelGen.SEED_MASK
			var d := LevelGen.generate(2, Twists.with_twist(sd, Twists.CAT), 2)
			if int(d.get("twist", {}).get("id", 0)) == Twists.CAT:
				full = Twists.with_twist(sd, Twists.CAT)
				break
		if full >= 0:
			game.set_players(2)
			game.run_cmd("level", (LevelGen.JOB0 + 2) | (full << 8))
			await _snap("cat_briefing" + sfx)

	# ---- the Armory entry
	if want.call("armory"):
		var prog: Progression = game.prog
		prog.persist = false
		prog.reset_state()
		prog.crew_fund = 2400
		prog.rep = Progression.rep_for_rank(3)
		prog.stock = {"laser_pointer": 2, "decoy_egg": 1}
		prog.loadout["seats"][0] = {"tools": [], "kit": [["laser_pointer", 2], ["decoy_egg", 1], ["", 0]]}
		game.set_players(1)
		game.load_level(0)
		game.state = game.State.TITLE
		prog.hideout.open(2)
		var es: Array = prog.hideout.entries(2)
		for i in es.size():
			if String(es[i].get("id", "")) == "laser_pointer":
				prog.hideout.sel[2] = i
		await _snap("cat_armory" + sfx)
		prog.hideout.close()
	quit()
