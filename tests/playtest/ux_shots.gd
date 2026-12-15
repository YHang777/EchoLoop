extends "res://tests/shots_coop.gd"
## UX pass review: briefing framing, ghost fade, name tags, bottom HUD, pause menu, tells
## -> shots/ux_*.png.  Optional args pick sections: brief ghosts tags hud menu tells
## Run (needs a GPU, not headless):  godot --path . --script res://tests/playtest/ux_shots.gd -- --no-save [sections]


func _want(section: String) -> bool:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a): return a != "--no-save")
	return args.is_empty() or section in args


func _brief(n: int, idx: int) -> void:
	game.set_players(n)
	game.load_level(idx)
	game._show_briefing()
	for v in game.views:
		v.cam_xform = game._overhead_xform()
	await _snap("ux_brief_h%d_p%d" % [idx + 1, n])


func _shots() -> void:
	await _wait(5)
	game.show_paths = false
	if _want("brief"):
		await _brief(1, 0)
		await _brief(2, 1)
		await _brief(3, 2)
		await _brief(2, H4)
		await _brief(4, H4)
	if _want("ghosts"):
		# loop 2 of The Harbour Exchange: both echoes start on the crew's spawn points
		game.set_players(2)
		game.load_level(H4)
		_loop([[V(10, 3), V(17, 3)], [V(11, 3), V(11, 8)]])
		game.start_turn()
		game.freeze_ticks = 0
		var a: Actor = game.lives[0]
		game.third_person = false
		_look(a.facing.angle(), -0.08)
		await _snap("ux_ghost_spawn_fp")
		game.third_person = true
		await _snap("ux_ghost_spawn_tp")
		# a live crew mate standing right in front of the camera
		var b: Actor = game.lives[1]
		_place(b, a.position + a.facing * 10.0)
		game.third_person = false
		await _snap("ux_live_close_fp")
		game.third_person = true
		_place(b, a.position - a.facing * 18.0)
		await _snap("ux_live_behind_tp")
		game.third_person = false
	if _want("tags"):
		# loop 4 with six echoes crowded in front of you: tags merge, your own hide when close
		game.set_players(2)
		game.load_level(H4)
		for i in 3:
			_loop([[V(10, 3), V(17, 3)], [V(11, 3), V(11, 8)]])
		game.start_turn()
		game.freeze_ticks = 0
		var me: Actor = game.lives[0]
		_place(me, Level.center(Vector2i(14, 6)))
		me.facing = Vector2.RIGHT
		_place(game.lives[1], Level.center(Vector2i(12, 9)))
		var spots := {"A1": Vector2(3.5, 0), "A2": Vector2(3.6, 0.2), "A3": Vector2(3.4, -0.2),
			"B1": Vector2(3.8, 0.5), "B2": Vector2(3.9, -0.4), "B3": Vector2(9.0, 1.5)}
		for g: Actor in game.ghosts:
			_place(g, me.position + spots.get(g.tag, Vector2(1.0, 0.0)) * Level.TILE)
		for g: Actor in game.ghosts:
			if g.tag == "A1":
				_place(g, me.position + Vector2(0.4, 1.0) * Level.TILE)   # your own echo, right beside you
		game.third_person = true
		_look(0.0, -0.12)
		await _snap("ux_tags_crowd_tp")
		game.third_person = false
		await _snap("ux_tags_crowd_fp")
	if _want("hud"):
		# loop 1 (controls bar up), carrying gold, police on the way, an alarm in the feed
		_fresh(2)
		var a: Actor = game.lives[0]
		_put(a, Vector2i(20, 7))
		_look(0.0, -0.08)
		a.held = {"kind": "gold"}
		game._push_feed("ALARM! A set off the alarm. Police on the way!")
		game._push_feed("ALARM! Police on the way!")
		game.level.police_ticks = 60 * 17
		await _snap("ux_hud_carry_police")
		a.held = null
		game.level.police_ticks = -1
		game.tablet_up = true
		await _snap("ux_hud_tablet_feed")
		game.tablet_up = false
		# the spring-lever pose of the playtest (looking down and to the side)
		_fresh(2)
		# Heist 4 has no spring lever any more: the same pose next to the wheel-room talk hatch
		var spot: Vector2i = game.level.talks[0]["cell"] if not game.level.talks.is_empty() else Vector2i(44, 18)
		a = game.lives[0]
		_place(a, Level.center(spot) + Vector2(-1.4, 1.6) * Level.TILE)
		a.facing = Vector2(1.4, -1.6).normalized()
		_look(Vector2(1.4, -1.6).angle(), -0.3)
		await _snap("ux_hud_spring_lever")
		_look(Vector2(1.4, -1.6).angle() + 1.2, -0.45)
		await _snap("ux_hud_belly_look_down")
	if _want("menu"):
		game.state = game.State.TITLE
		game.hud.title_sel = H4
		game.menu_sel = 0
		await _snap("ux_menu_title")
		_fresh(2)
		game.open_pause()
		game.pause_sel = 2
		await _snap("ux_menu_pause")
		game._pause_pick("title")
		await _snap("ux_menu_confirm_leave")
		game.confirm = {}
		game.pause_open = false
		game.set_players(1)
		game.load_level(0)
		game._show_briefing()
		for v in game.views:
			v.cam_xform = game._overhead_xform()
		await _snap("ux_menu_briefing_keys")
	if _want("tells"):
		_fresh(2)
		var lv: Level = game.level
		var vent: Dictionary = lv.vents[0]
		var a: Actor = game.lives[0]
		_face(a, vent["cell"], 1.6, -0.5, -0.1)
		await _snap("ux_tells_vent")
		_face(a, vent["cell"], 0.6, 0.0, -0.35)
		await _snap("ux_tells_vent_close")
		_face(game.lives[0], Vector2i(31, 2), 0.35, 0.0, -0.25)
		await _snap("ux_tells_note")
		_face(game.lives[0], Vector2i(35, 26), 2.0, 0.6)
		await _snap("ux_tells_secret_door")
	quit()
