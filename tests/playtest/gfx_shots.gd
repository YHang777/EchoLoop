extends "res://tests/shots.gd"
## Graphics review set: each hand-made heist (first person, third person, a calm view, the
## alarm and police lights), a dealt job per difficulty tier, the hideout wardrobe and the
## title -> shots/gfx_<tag>_*.png (1280x720).
## Run (needs a GPU, not headless):
##   godot --path . --script res://tests/playtest/gfx_shots.gd -- --no-save tag=after [quality=0..3] [only=h1,lg,...]

var tag := "after"
var only: Array = []


func _want(s: String) -> bool:
	return only.is_empty() or s in only


func _g(name: String) -> void:
	await _snap("gfx_%s_%s" % [tag, name])


func _shots() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("tag="):
			tag = a.substr(4)
		elif a.begins_with("only="):
			only = Array(a.substr(5).split(","))
		elif a.begins_with("quality="):
			var st = root.get_node_or_null("Settings")
			if st != null:
				st.set_value("preset", int(a.substr(8)), false)
	get_root().size = Vector2i(1280, 720)
	await _wait(5)
	game.prog.persist = false
	if _want("title"):
		game.menu_sel = 0
		await _g("title")
	if _want("hideout"):
		game.prog.open_hideout(6)
		await _g("hideout")
		game.prog.close_hideout()
	# [level, start cell offset look yaw, a cell deeper in + yaw]
	var views := [
		[0, Vector2i(12, 10), 0.0, Vector2i(17, 5), -PI / 2],
		[1, Vector2i(6, 8), 0.0, Vector2i(14, 8), PI / 2],
		[2, Vector2i(9, 8), 0.0, Vector2i(4, 4), PI],
		[3, Vector2i(10, 3), 0.3, Vector2i(20, 7), PI / 2],
	]
	for v in views:
		var li: int = v[0]
		if not _want("h%d" % (li + 1)):
			continue
		game.set_players(2)
		game.load_level(li)
		await _g("h%d_briefing" % (li + 1))
		game.start_turn()
		game.freeze_ticks = 0
		for i in 20:
			game.sim_tick(_idle())
		var a: Actor = game.lives[0]
		_safe_place(a, v[1])
		_look(v[2], -0.08)
		await _g("h%d_fp" % (li + 1))
		_safe_place(a, v[3])
		_look(v[4], -0.12)
		await _g("h%d_fp2" % (li + 1))
		game.third_person = true
		await _g("h%d_tp" % (li + 1))
		game.third_person = false
		game.level.police_ticks = 600
		await _g("h%d_police" % (li + 1))
		game.level.alarm = true
		await _g("h%d_alarm" % (li + 1))
		game.level.alarm = false
		game.level.police_ticks = -1
	if _want("lg"):
		for t in LevelGen.TIER_COUNT:
			var seed := LevelGen.deal(t, 2, 300 + 5 * t, false)
			game.set_players(2)
			game.run_cmd("level", (LevelGen.JOB0 + t) | (seed << 8))
			game.start_turn()
			game.freeze_ticks = 0
			for i in 20:
				game.sim_tick(_idle())
			_look(0.0, -0.08)
			await _g("lg%d_fp" % t)
			var gen: Dictionary = game.level.def["gen"]
			var vd: Vector2i = gen["vault_door"]
			_place(game.lives[0], Level.center(vd - Vector2i(3, 0)))
			_look(0.0, -0.12)
			await _g("lg%d_vault" % t)
	# one dealt job per building theme (only=themes): the first seed that builds each
	if _want("themes"):
		for th in ["bank", "museum", "casino", "docks"]:
			for sd in range(400, 520):
				if String(LevelGen.generate(1, sd, 2).get("theme", "")) != th:
					continue
				game.set_players(2)
				game.run_cmd("level", (LevelGen.JOB0 + 1) | (sd << 8))
				game.start_turn()
				game.freeze_ticks = 0
				for i in 20:
					game.sim_tick(_idle())
				_look(0.0, -0.08)
				await _g("theme_%s_fp" % th)
				game.third_person = true
				_look(PI * 0.5, -0.2)
				await _g("theme_%s_tp" % th)
				game.third_person = false
				game.level.alarm = true
				await _g("theme_%s_alarm" % th)
				game.level.alarm = false
				break
	quit()


func _safe_place(a: Actor, c: Vector2i) -> void:
	if game.level.tile_at(c) == Level.FLOOR:
		_place(a, Level.center(c))


func _idle() -> Array:
	var out: Array = []
	for i in game.lives.size():
		out.append(Actor.NEUTRAL)
	return out
