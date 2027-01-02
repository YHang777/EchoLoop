extends "res://tests/playtest/rush_shots.gd"
## The casino's walls, the camera beside a tall prop, a guard's line at the side of the picture and
## the results with guard players (`only=<casino|cam|end>`). GPU. Writes shots/rush_x_<name>.png.


func _main() -> void:
	await _wait(5)
	game.prog.persist = false
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5)
	if only in ["", "casino", "cam"]:
		game.set_players(1)
		game.run_cmd("level", Rush.JOB | (((2 << Rush.SEED_BITS) | 1) << 8))
		await _wait(40)
		game.rush_pick = "sneak"
		game.start_turn()
		game.freeze_ticks = 0
		var v = game.local_view()
		for s in [["wall1", Vector2i(24, 7), -2.4, false], ["wall2", Vector2i(21, 3), 0.0, false]]:
			await _stand(s[1], s[2])
			await _snap("x_" + s[0])
		# the camera with its back to every tall prop: how often is it inside one?
		var bad := 0
		var n := 0
		var h: Heist3D = game.heist
		for c in h.cam_boxes:
			if game.level.tile_at(c) != Level.FLOOR:
				continue
			for k in 8:
				game.lives[0].position = Level.center(c)
				game.lives[0].prev_position = game.lives[0].position
				v.yaw = k * TAU / 8.0
				v.tp_dist = 9.0
				var x: Transform3D = game._tp_xform(v, 0.0)
				n += 1
				if h.in_prop(x.origin) and not h.in_prop(Heist3D.p3(game.lives[0].position, game.TP_PIVOT)):
					bad += 1
		print("camera inside a prop: %d of %d views, %d cells" % [bad, n, h.cam_boxes.size()])
	if only in ["", "door"]:      # a cracked door, and a guard player: from behind, on the floor, arms after the sides swap
		game.set_players(2)
		game.run_cmd("level", Rush.JOB | (((1 << Rush.SEED_BITS) | 1) << 8))
		await _wait(40)
		game.rush_pick = "sneak"
		game.start_turn()
		game.freeze_ticks = 0
		var lv: Level = game.level
		for g in lv.guards:
			g["sleep_t"] = 1 << 20
		var dr: Dictionary = lv.doors.filter(func(d): return d["chs"][0] in lv.def["weak"])[0]
		var at: Vector2 = Level.center(dr["cell"])
		for dir in [Vector2.DOWN, Vector2.UP, Vector2.LEFT, Vector2.RIGHT]:
			if lv.tile_at(dr["cell"] + Vector2i(dir) * 2) == Level.FLOOR and lv.tile_at(dr["cell"] + Vector2i(dir) * 3) == Level.FLOOR:
				await _stand(dr["cell"] + Vector2i(dir) * 2, (-dir).angle())
				break
		game.third_person = true
		await _snap("x_door_tp")
		game.third_person = false
		await _snap("x_door")
		var me: Actor = game.local_view().actor
		me.cop = true
		await _snap("x_arms_cop")
		me.down = 100000
		await _snap("x_floor")
		me.down = 0
		game.third_person = true
		await _snap("x_cop_tp")
	if only in ["", "start"]:      # the camera where a round starts, and with a wall close behind you
		game.set_players(1)
		game.run_cmd("level", Rush.JOB | (((2 << Rush.SEED_BITS) | 1) << 8))
		await _wait(40)
		game.rush_pick = "sneak"
		game.start_turn()
		game.freeze_ticks = 0
		game.third_person = true
		for i in 30:
			await process_frame
		await _snap("x_start0")
		print("tight at the start: %.2f" % game.local_view().tight)
		var lv: Level = game.level
		var n := 0
		for y in lv.h:
			for x in lv.w:
				var c := Vector2i(x, y)
				if n < 4 and lv.tile_at(c) == Level.FLOOR and lv.tile_at(c + Vector2i.UP) == Level.WALL and lv.tile_at(c + Vector2i.DOWN * 3) == Level.FLOOR and (x * 7 + y * 3) % 11 == 0:
					n += 1
					await _stand(c, PI / 2.0 + [0.0, 0.6, -0.6, 0.0][n - 1])
					await _snap("x_start%d" % n)
	if only in ["", "pick"]:      # the choice before a round with four
		game.set_players(4)
		for m in 2:
			game.run_cmd("level", Rush.JOB | ((((1 << Rush.SEED_BITS) | 1) | (RushPvp.BIT if m == 1 else 0)) << 8))
			await _wait(90)
			await _snap("x_pick%d" % m)
	if only in ["", "cell"]:      # a crew of four: the first look, then in the cell, and the result of a lost round
		game.set_players(4)
		game.run_cmd("level", Rush.JOB | (((0 << Rush.SEED_BITS) | 1) << 8))
		await _wait(60)
		for p in game.players:
			game.rush_picks[p] = "sprinter"
		game.start_turn()
		game.freeze_ticks = 0
		game.third_person = true
		await _wait(40)
		await _snap("x_first")
		Rush.jail(game.level, game.local_view().actor)
		Rush.jail(game.level, game.lives[2])
		await _wait(25)
		await _snap("x_cell0")
		await _wait(130)
		await _snap("x_cell1")
		for a in game.lives:
			if not a.jailed:
				Rush.jail(game.level, a)
		game.sim_tick(game.lives.map(func(_a): return Actor.NEUTRAL))
		await _wait(60)
		await _snap("x_lost")
	if only in ["", "cap"]:      # a round with guard players: the guard from behind, and his catch
		game.set_players(2)
		game.run_cmd("level", Rush.JOB | ((((1 << Rush.SEED_BITS) | 1) | RushPvp.BIT) << 8))
		await _wait(40)
		game.rush_pick = ""
		game.start_turn()
		game.freeze_ticks = 0
		game.third_person = true
		await _wait(20)
		await _snap("x_wait")
		var lv: Level = game.level
		for g in lv.guards:
			g["sleep_t"] = 1 << 20
		var cop: Actor = game.lives.filter(func(a): return a.cop)[0]
		var thief: Actor = game.lives.filter(func(a): return not a.cop)[0]
		cop.position = Level.center(Vector2i(10, 6))
		cop.prev_position = cop.position
		for v in game.views:
			v.yaw = 0.0
		await _wait(30)
		await _snap("x_cap")
		lv.tick = 900
		cop.nabbed += 1
		thief.jailed = true
		await _wait(20)
		await _snap("x_nab")
	if only in ["", "edge"]:      # a guard's line, he himself at either side of the picture
		game.set_players(1)
		game.run_cmd("level", Rush.JOB | (((2 << Rush.SEED_BITS) | 1) << 8))
		await _wait(40)
		game.rush_pick = "sneak"
		game.start_turn()
		game.freeze_ticks = 0
		for k in 2:
			await _stand(Vector2i(24, 7), -2.4)
			var v = game.local_view()
			for n in game.heist.find_children("*", "Label3D", true, false):
				if n.has_meta("speech_bg") and n.text != "":
					var at: Vector3 = v.cam.global_transform.affine_inverse() * n.global_position
					v.yaw += atan2(at.x, -at.z) + (0.82 if k == 0 else -0.82)
					break
			for i in 4:
				await process_frame
			await _snap("x_edge%d" % k)
	if only in ["", "hunt"]:      # a guard's tracks to follow, a noise, holding a thief, and the van filling up
		game.set_players(2)
		game.run_cmd("level", Rush.JOB | ((((1 << Rush.SEED_BITS) | 1) | RushPvp.BIT) << 8))
		await _wait(40)
		game.rush_pick = ""
		game.start_turn()
		game.freeze_ticks = 0
		game.third_person = true
		var lv: Level = game.level
		for g in lv.guards:
			g["sleep_t"] = 1 << 20
		var cop: Actor = game.lives.filter(func(a): return a.cop)[0]
		var thief: Actor = game.lives.filter(func(a): return not a.cop)[0]
		for i in 700:
			game.sim_tick(game.lives.map(func(a): return Actor.NEUTRAL if a.cop else Bot.bot(game, lv, a)))
			if i > 300 and lv.rush_prints.size() > 30:
				break
		print("prints %d, tick %d" % [lv.rush_prints.size(), lv.tick])
		var q: Dictionary = lv.rush_prints[0]
		var aim := 0.0
		for i in lv.rush_prints.size() - 9:      # a straight piece of the run
			var far: Vector2 = lv.rush_prints[i + 8]["p"] - lv.rush_prints[i]["p"]
			if far.length() > 170.0 and lv.tick - int(lv.rush_prints[i + 8]["t"]) > RushPvp.PRINT_LATE:
				q = lv.rush_prints[i]
				aim = far.angle()
		cop.position = q["p"]
		cop.prev_position = cop.position
		cop.ice = 0
		for v in game.views:
			v.yaw = aim
			v.pitch = -0.2
		lv.rush_hint = {"c": Vector2(lv.w, lv.h) * 27.0, "cell": Vector2i(lv.w - 3, lv.h - 3), "t": lv.tick}
		for v in game.views:
			v.pitch = -0.35
		await _wait(12)
		await _snap("x_hunt")
		thief.position = cop.position + Vector2(20, 0)
		thief.prev_position = thief.position
		thief.grab_t = Rush.GRAB
		thief.grab_cop = game.lives.find(cop)
		cop.ice = 200
		for v in game.views:
			v.yaw = 0.0
			v.pitch = -0.1
		for i in 25:
			thief.grab_t = Rush.GRAB
			await process_frame
		await _snap("x_hold")
		thief.grab_t = 0
		lv.haul = int(lv.def["target"] * 0.7)
		cop.ice = 0
		cop.position = lv.spawns["A"] + Vector2(70, 0)
		cop.prev_position = cop.position
		for v in game.views:
			v.yaw = PI
		await _wait(30)
		await _snap("x_vanload")
		game.level.haul = 500
		for a in game.lives:
			game.done.fill(true)
		await _wait(30)
	if only in ["", "heist"]:      # the heist without loops: the choice, the lobby, a key, the vault and its drill, the plan
		game.set_players(1)
		game.run_cmd("level", Rush.JOB | (((3 << Rush.SEED_BITS) | 1) << 8))
		await _wait(50)
		await _snap("x_bank_pick")
		game.rush_pick = "thief"
		game.start_turn()
		game.freeze_ticks = 0
		var lv: Level = game.level
		for g in lv.guards:
			g["sleep_t"] = 1 << 20
		await _stand(Vector2i(3, 12), 0.0)
		await _snap("x_bank_start")
		var k: Dictionary = lv.items.filter(func(it): return it["kind"] == "key")[0]
		await _stand(Level.cell_of(k["pos"]) + Vector2i(-1 if lv.tile_at(Level.cell_of(k["pos"]) + Vector2i(-1, 0)) == Level.FLOOR else 1, 0), 0.0 if lv.tile_at(Level.cell_of(k["pos"]) + Vector2i(-1, 0)) == Level.FLOOR else PI)
		await _snap("x_bank_key")
		var lk: Vector2i = lv.locks[0]["cell"]
		await _stand(lk + Vector2i(0, 2), -PI / 2.0)
		await _snap("x_bank_lock")
		await _stand(Vector2i(30, 13), 0.0)
		await _snap("x_bank_vault")
		lv.rush_drill["on"] = true
		lv.rush_drill["t"] = 500
		await _stand(Vector2i(30, 12), 0.35)
		await _snap("x_bank_drill")
		lv.rush_drill["on"] = false
		lv.rush_drill["jam"] = true
		await _stand(Vector2i(31, 12), 0.6)
		await _snap("x_bank_stuck")
		lv.latched[1] = true
		await _stand(Vector2i(31, 13), 0.0)
		await _wait(40)
		await _snap("x_bank_open")
		await _stand(Vector2i(35, 13), 0.0)
		await _snap("x_bank_inside")
		game.tablet_up = true
		await _wait(10)
		await _snap("x_bank_plan")
		game.tablet_up = false
	if only in ["", "bins"]:      # hiding in a heist's bins, the vault's bags, and a guard at a bin
		game.set_players(2)
		game.run_cmd("level", Rush.JOB | (((3 << Rush.SEED_BITS) | 1) << 8))
		await _wait(50)
		game.rush_pick = "thief"
		game.start_turn()
		game.freeze_ticks = 0
		var lv: Level = game.level
		for g in lv.guards:
			g["sleep_t"] = 1 << 20
		await _stand2(Vector2i(8, 5), 0.75, Vector2i(5, 12))
		await _snap("x_bin_empty")
		var mate: Actor = game.lives[1]
		mate.position = Level.center(Vector2i(9, 6))
		RushHeist.use_bin(lv, mate)
		await _stand2(Vector2i(8, 5), 0.75, Vector2i(9, 6))
		await _snap("x_bin_mate")
		game.lives[0].position = Level.center(Vector2i(20, 9))
		game.local_view().yaw = -0.3
		game.sim_tick([Actor.encode(0, 0, 0, true, false, false), Actor.NEUTRAL])
		await _wait(40)
		await _snap("x_bin_inside")
		RushHeist.use_bin(lv, game.lives[0])
		lv.latched[1] = true
		await _stand2(Vector2i(34, 13), 0.0, Vector2i(9, 6))
		await _wait(30)
		await _snap("x_bin_vault")
		game.run_cmd("level", Rush.JOB | (((3 << Rush.SEED_BITS) | 1 | RushPvp.BIT) << 8))
		await _wait(50)
		game.rush_pick = "thief"
		game.start_turn()
		game.freeze_ticks = 0
		lv = game.level
		lv.tick = 2000
		for a in game.lives:
			a.ice = 0
		var cop: Actor = game.lives.filter(func(a): return a.cop)[0]
		var thief: Actor = game.lives.filter(func(a): return not a.cop)[0]
		for v in game.views:
			v.actor = cop
		thief.position = Level.center(Vector2i(9, 6))
		RushHeist.use_bin(lv, thief)
		for i in 40:
			await process_frame
			cop.position = Level.center(Vector2i(8, 5))
			cop.prev_position = cop.position
			game.local_view().yaw = 0.75
			game.sim_tick(game.lives.map(func(a): return Actor.encode(0, 0, Actor.yaw_to_q(0.75), false, false, false)))
		await _snap("x_bin_cop")
	if only in ["", "floor"]:      # a knocked-out guard, the shove's ring, and the throw that says so
		game.set_players(1)
		game.run_cmd("level", Rush.JOB | (((3 << Rush.SEED_BITS) | 1) << 8))
		await _wait(50)
		game.rush_pick = "thief"
		game.start_turn()
		game.freeze_ticks = 0
		var lv: Level = game.level
		for g in lv.guards:
			g["sleep_t"] = 1 << 20
		var me: Actor = game.lives[0]
		var g0: Dictionary = lv.guards[0]
		for n in 3:
			for i in 50:
				await process_frame
				me.position = Level.center(Vector2i(6, 9))
				me.prev_position = me.position
				g0["pos"] = me.position + Vector2(50 if n < 2 else 90, -8)
				g0["prev"] = g0["pos"]
				g0["dir"] = Vector2.LEFT
				g0["rest"] = 5
				g0["sleep_t"] = 300 if n == 1 else 0
				me.shove_cd = 70 if n == 1 else 0
				me.grab_t = 0
				if n == 2 and me.held == null:
					me.held = lv.items.filter(func(it): return Rush.worth(it) == 400)[0]
					me.held["carrier"] = me
				game.local_view().yaw = 0.0
				game.local_view().pitch = -0.15
				game.sim_tick([Actor.encode(0, 0, 0, false, false, false)])
			await _snap("x_floor_%d" % n)
		# grabbed from behind, and a near miss
		me.held = null
		g0["sleep_t"] = 0
		g0["pos"] = me.position + Vector2(-20, 0)
		g0["prev"] = g0["pos"]
		g0["rest"] = 500
		me.grab_by = 0
		me.grab_t = Rush.GRAB
		game.local_view().yaw = 0.0
		for i in 40:
			await process_frame
		await _snap("x_floor_3")
		me.grab_t = 0
		lv.haul = 4300
		me.caught = 5
		game.sim_tick([Actor.NEUTRAL])
		await _wait(200)
		await _snap("x_floor_4")
	if only in ["", "end"]:
		game.set_players(6)
		game.run_cmd("level", Rush.JOB | ((((1 << Rush.SEED_BITS) | 1) | RushPvp.BIT) << 8))
		await _wait(40)
		game.rush_pick = ""
		game.start_turn()
		var lv: Level = game.level
		while game.state_name() == "PLAYING" and lv.tick < 60 * 150:
			game.sim_tick(game.lives.map(func(a): return Bot.cop(lv, a) if a.cop else Bot.bot(game, lv, a)))
		await _wait(5)
		game.rush_ui.finale_at = -100.0
		await _wait(60)
		for e in lv.events.slice(-60):
			if "door" in str(e):
				print(e)
		await _snap("x_end")
		game.prog.open_hideout(6)
		await _wait(90)
		await _snap("x_hide")
	quit()


func _stand(c: Vector2i, yaw: float) -> void:
	var v = game.local_view()
	for i in 40:
		await process_frame
		game.lives[0].position = Level.center(c)
		game.lives[0].prev_position = game.lives[0].position
		v.yaw = yaw
		v.pitch = -0.05
		game.sim_tick([Actor.encode(0, 0, Actor.yaw_to_q(v.yaw), false, false, false)])


func _stand2(c: Vector2i, yaw: float, mate: Vector2i) -> void:
	var v = game.local_view()
	for i in 40:
		await process_frame
		game.lives[0].position = Level.center(c)
		game.lives[0].prev_position = game.lives[0].position
		game.lives[1].position = Level.center(mate)
		game.lives[1].prev_position = game.lives[1].position
		v.yaw = yaw
		v.pitch = -0.2
		game.sim_tick([Actor.encode(0, 0, Actor.yaw_to_q(v.yaw), false, false, false), Actor.NEUTRAL])
