extends "res://tests/playtest/ui_shots.gd"
## Daily heist + heist twists (scripts/twists.gd) -> shots/twist_<screen>.png. Needs a GPU;
## never writes the save:
##   godot --path . [--resolution WxH] --script res://tests/playtest/twist_shots.gd -- --no-save [WxH] [only=<screen>]
## The shots follow the window (--resolution), or a WxH after the --.


func _t(name: String, frames := 24) -> void:
	if only != "" and not name.begins_with(only):
		return
	game.fx_turn_start = -10.0
	await _wait(frames)
	await create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	root.get_texture().get_image().save_png("res://shots/twist_%s.png" % name)
	print("shot twist_%s" % name)


## A dealt job whose layout takes this twist (as daily_twist_test.gd).
func _find(tw: int, crew := 2) -> Array:
	for t in [2, 3]:
		for i in 40:
			var sd := (4242 + i * 7919 + tw * 131) & LevelGen.SEED_MASK
			var d := LevelGen.generate(t, Twists.with_twist(sd, tw), crew)
			if int(d.get("twist", {}).get("id", 0)) == tw:
				return [t, Twists.with_twist(sd, tw)]
	return []


func _idle_to(tick: int, yaw: float) -> void:
	var q := Actor.yaw_to_q(yaw)
	while game.is_playing() and game.level.tick < tick:
		var e := []
		for i in game.lives.size():
			e.append(Actor.encode(0, 0, q, false, false, false))
		game.sim_tick(e)


func _play_job(tw: int) -> bool:
	var f := _find(tw, 1)
	if f.is_empty():
		print("no layout for twist %d" % tw)
		return false
	game.set_players(1)
	game.run_cmd("level", (LevelGen.JOB0 + int(f[0])) | (int(f[1]) << 8))
	return true


## Stand the crew member `back` tiles from p, looking at it.
func _aim(p: Vector2, back: float, side := 0.0) -> float:
	var a: Actor = game.lives[0]
	var lv: Level = game.level
	var best := Vector2.INF
	var best_yaw := 0.0
	for k in 16:
		var ang := TAU * k / 16.0 + side
		var q := p + Vector2.from_angle(ang) * back * Level.TILE
		var c := Level.cell_of(q)
		if lv.tile_at(c) != Level.FLOOR or lv._closed(c) or not lv._clear_line(q, p):
			continue
		best = q
		best_yaw = (p - q).angle()
		break
	if best == Vector2.INF:
		best = p + Vector2(back * Level.TILE, 0)
		best_yaw = PI
	a.position = best
	a.prev_position = best
	a.facing = Vector2.from_angle(best_yaw)
	game.local_view().yaw = best_yaw
	game.local_view().pitch = -0.28
	return best_yaw


func _shots() -> void:
	var custom := false
	for a in OS.get_cmdline_user_args():
		custom = custom or ("x" in a and a.split("x").size() == 2 and a.split("x")[0].is_valid_int())
	_uarg()     # (only=<screen>, a WxH)
	await _wait(5)
	game.show_paths = false
	game.deal_solves = false
	var prog = game.prog
	_wallet(prog)
	await _set_sz(sizes[0] if custom else DisplayServer.window_get_size())
	var md: Modes = game.modes
	md.boards = {}
	var day := md.today()
	md.streak = {"last": day - 1, "n": 4, "best": 6}
	md._record(Modes.DAILY, {"score": 9420, "ticks": 4210, "loops": 3, "loot": 2140, "stealth": "A", "crew": 1, "stars": 3, "day": day})
	md._record(Modes.DAILY, {"score": 7310, "ticks": 5380, "loops": 4, "loot": 1460, "stealth": "B", "crew": 2, "stars": 2, "day": day})
	md._record(Modes.DAILY, {"score": 5120, "ticks": 6100, "loops": 4, "loot": 640, "stealth": "C", "crew": 2, "stars": 1, "day": day})
	# the Job Board: the daily card and its panel (today's twist, the streak, stars per run)
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	var h = prog.hideout
	h.open(h.T_JOBS)
	h.board._focus(0, Modes.DAILY)
	await _t("01_board_daily", 30)
	md.day_override = day + posmod(5 - Modes.weekday(day), 7)      # a Saturday: two modifiers and the twist
	h.board._focus(0, Modes.STANDARD)
	h.board._focus(0, Modes.DAILY)
	await _t("01b_board_weekend", 20)
	md.day_override = -1
	h.close()
	# briefings: one per twist (the daily first: its date, its twist)
	game.set_players(1)
	game.run_cmd("mode", md.code_for(Modes.DAILY))
	var arg: int = game.deal_arg(md.forced_job())
	game.run_cmd("level", arg)
	game._show_briefing()
	for v in game.views:
		v.cam_xform = game._overhead_xform()
	await _t("02_briefing_daily", 40)
	game.run_cmd("mode", Modes.encode(Modes.STANDARD, 0, 0, 0, 0, day))
	for tw in [Twists.POWER, Twists.DOG, Twists.MOVE, Twists.BONUS]:
		if not _play_job(tw):
			continue
		game._show_briefing()
		for v in game.views:
			v.cam_xform = game._overhead_xform()
		await _t("03_briefing_%s" % Twists.info(tw)["id"], 40)
	game.test_mode = false
	# the power cut: lights out, a guard's torch and a short cone
	if _play_job(Twists.POWER):
		game.start_turn()
		game.freeze_ticks = 0
		var lv: Level = game.level
		var y := _aim(lv.guards[0]["pos"], 3.5)
		_idle_to(int(lv.twist["from"]) - 120, y)
		y = _aim(lv.guards[0]["pos"], 3.5)
		await _t("04a_before_power_cut", 30)
		_idle_to(int(lv.twist["from"]) + 90, y)
		y = _aim(lv.guards[0]["pos"], 3.5)
		_idle_to(lv.tick + 2, y)
		await _t("04b_power_cut", 40)
	# the guard pup on its beat
	if _play_job(Twists.DOG):
		game.start_turn()
		game.freeze_ticks = 0
		var lv: Level = game.level
		var pup: Dictionary = lv.guards[int(lv.twist["guard"])]
		_idle_to(150, 0.0)
		var y := _aim(pup["pos"], 2.2, 0.6)
		_idle_to(lv.tick + 2, y)
		_aim(pup["pos"], 2.2, 0.6)
		await _t("05_guard_pup", 30)
		game.local_view().pitch = -0.12
		_aim(pup["pos"], 1.4, 1.2)
		await _t("05b_guard_pup_close", 30)
	# the bonus room open, the moving safe about to roll
	if _play_job(Twists.BONUS):
		game.start_turn()
		game.freeze_ticks = 0
		var lv: Level = game.level
		var dc := Level.center(Vector2i(int(lv.twist["door"][0]), int(lv.twist["door"][1])))
		_idle_to(int(lv.twist["from"]) + 60, 0.0)
		_aim(dc, 4.0)
		await _t("06_bonus_room", 30)
	if _play_job(Twists.MOVE):
		game.start_turn()
		game.freeze_ticks = 0
		var lv: Level = game.level
		var to := Level.center(Vector2i(int(lv.twist["to"][0]), int(lv.twist["to"][1])))
		for g in lv.guards:
			g["range"] = 1.0       # (staging: nobody gets cuffed in front of the camera)
		_idle_to(int(lv.twist["at"]) - 300, 0.0)
		_aim(to, 3.0)
		await _t("07a_safe_before", 30)
		_idle_to(int(lv.twist["at"]) + 30, 0.0)
		_aim(to, 3.0)
		await _t("07b_safe_moved", 150)
	print("TWIST SHOTS DONE")
	quit(0)
