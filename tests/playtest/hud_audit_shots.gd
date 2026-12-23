extends "res://tests/playtest/ui_shots.gd"
## In-heist HUD detail audit (docs/playtest/UI_AUDIT_HUD.md): every heist-time element in many
## states, sizes and themes -> shots/hudaudit/<size>_<name>.png at full resolution.
## Needs a GPU; never writes the save:
##   godot --path . --script res://tests/playtest/hud_audit_shots.gd -- --no-save [sizes...] [only=<prefix>]

var sz_tag := ""


func _h(name: String, frames := 16, settle := 0.9) -> void:
	if only != "" and not name.begins_with(only):
		return
	game.fx_turn_start = -10.0
	await _wait(frames)
	await create_timer(settle).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/hudaudit"))
	root.get_texture().get_image().save_png("res://shots/hudaudit/%s_%s.png" % [sz_tag, name])
	print("shot hudaudit %s_%s" % [sz_tag, name])


## Three consecutive rendered frames (jitter / flicker check).
func _h3(name: String) -> void:
	if only != "" and not name.begins_with(only):
		return
	await _wait(12)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/hudaudit"))
	for k in 3:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://shots/hudaudit/%s_%s_f%d.png" % [sz_tag, name, k])
	print("shot hudaudit %s_%s x3" % [sz_tag, name])


func _idle_n(n: int) -> void:
	for i in n:
		var inp: Array = []
		for j in game.lives.size():
			inp.append(Actor.NEUTRAL)
		game.sim_tick(inp)


func _near(pred: Callable) -> bool:
	var a: Actor = game.lives[0]
	var lv: Level = game.level
	for y in lv.h:
		for x in lv.w:
			if lv.tile_at(Vector2i(x, y)) != Level.FLOOR:
				continue
			_put(a, Vector2i(x, y))
			if pred.call(a):
				return true
	return false


func _core() -> void:
	var lv: Level
	# ---- calm, loop 1, H1, first person (controls hints showing)
	game.set_players(2)
	game.load_level(0)
	game.start_turn()
	game.freeze_ticks = 0
	_idle_n(30)
	_look(0.0, -0.08)
	await _h("a01_calm_fp_loop1")
	await _h3("a02_calm_jitter")
	game.third_person = true
	await _h("a03_calm_tp")
	game.third_person = false
	# suspicious guard in view
	lv = game.level
	if not lv.guards.is_empty():
		var g: Dictionary = lv.guards[0]
		g["state"] = 1
		g["sus"] = 0.6
		var a: Actor = game.lives[0]
		_place(a, g["pos"] + (g["dir"] as Vector2) * 70.0)
		_look(((g["pos"] as Vector2) - a.position).angle(), -0.05)
		await _h("a04_suspicious_guard")
	# ---- the qa HUD scene: H4 loop 2, gold carried, police, feed
	_hud_scene()
	await _h("b01_carry_police_feed_fp")
	# the feed mid-transition: a new line arrives while the others slide down (must never overlap)
	if only == "" or "b01b".begins_with(only.left(4)) or only.begins_with("b01"):
		game._push_feed("B picked up a keycard")
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/hudaudit"))
		for k in 6:
			await RenderingServer.frame_post_draw
			if k % 2 == 1:
				root.get_texture().get_image().save_png("res://shots/hudaudit/%s_b01b_feed_transition_f%d.png" % [sz_tag, k / 2])
		print("shot hudaudit b01b x3")
	await _h3("b02_police_jitter")
	game.third_person = true
	await _h("b03_carry_police_tp")
	game.third_person = false
	game.level.alarm = true
	await _h("b04_alarm")
	game.level.alarm = false
	# last 10 s
	game.tick = game.loop_ticks - 560
	await _h("b05_last10s")
	await _h3("b06_last10s_jitter")
	game.tick = 600
	# vote: 1 of 2 done
	game.done[1] = true
	await _h("b07_vote_partner_done")
	game.done[0] = true
	await _h("b08_vote_both")
	game.done = [false, false]
	# cuffed
	game.lives[0].cuffed = true
	await _h("b09_cuffed")
	game.lives[0].cuffed = false
	# tablet
	game.tablet_up = true
	await _h("b10_tablet")
	game.tablet_up = false
	# ping wheel + world pings
	var a0: Actor = game.lives[0]
	for k in 3:
		game.pings.append({"pos": a0.position + Vector2(40 + 30 * k, -20 * k), "tag": a0.tag, "until": game.tick + 99999,
			"color": a0.color, "kind": k, "ghost": false})
	game.ping_wheel = true
	game.ping_aim = Vector2(0.6, -0.6)
	await _h("b11_ping_wheel")
	game.ping_wheel = false
	await _h("b12_world_pings")
	game.pings.clear()
	# a long heist name
	game.level.def["name"] = "4. The Extraordinarily Overlong Harbour Exchange Annex"
	await _h("b13_long_name")
	# ---- 4 players + 12 echoes on loop 4
	game.set_players(4)
	game.load_level(3)
	for l in 3:
		game.start_turn()
		game.freeze_ticks = 0
		game.test_mode = true
		_idle_n(90)
		game._end_loop()
	game.test_mode = false
	game._show_briefing()
	for v in game.views:
		v.cam_xform = game._overhead_xform()
	await _h("c01_briefing_4p_12echo", 30, 1.6)
	game.start_turn()
	game.freeze_ticks = 0
	_idle_n(40)
	game.lives[2].cuffed = true
	game.done[1] = true
	game.level.police_ticks = 900
	_look(0.0, -0.1)
	await _h("c02_hud_4p_12echo")
	game.third_person = true
	await _h("c03_hud_4p_12echo_tp")
	game.third_person = false
	# rewind transition
	game.state = game.State.REWIND
	game.set("_rewind_tick", 20)
	await _h("c04_rewind", 4, 0.1)
	game._show_briefing()
	# ---- briefing (2p, H4) and the out-of-loops card
	game.set_players(2)
	game.load_level(3)
	game._show_briefing()
	for v in game.views:
		v.cam_xform = game._overhead_xform()
	await _h("d01_briefing_2p", 30, 1.6)
	game.state = game.State.OUT_OF_TURNS
	game.fx_card_at = Gfx.now()
	await _h("d02_out_of_loops", 20, 1.2)
	# ---- lockpick at a safe (H1), keypad (H4)
	game.set_players(2)
	game.load_level(0)
	game.start_turn()
	game.freeze_ticks = 0
	if _near(func(a): return game.level.locked_safe_near(a) != null):
		game.lockpick = Lockpick.new()
		game.lockpick.blind = false
		game.lockpick.pin = 1
		await _h("e01_lockpick_sighted")
		game.lockpick.blind = true
		await _h("e02_lockpick_blind")
		game.lockpick = null
	game.set_players(2)
	game.load_level(3)
	game.start_turn()
	game.freeze_ticks = 0
	if not game.level.keypads.is_empty():
		var kc: Vector2i = game.level.keypads[0]["cell"]
		for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			if not game.level._wallish(kc + d):
				_put(game.lives[0], kc + d)
				_look(Vector2(-d).angle(), -0.05)
				break
		await _h("e03_prompt_keypad")
		game.keypad_open = true
		game.keypad_typed = "47"
		await _h("e04_keypad")
		game.keypad_open = false


## Online seat pill, a modified job (mode chip + speedrun clock), a steady-hold device, guided labels.
func _extra() -> void:
	const N := Actor.NEUTRAL
	const HOLD := Actor.NEUTRAL | Actor.USE_HELD
	# online: the PLAYER A pill and the feed
	_hud_scene()
	game.net.active = true
	game.net.local_idx = 0
	await _h("n01_online_pill_feed")
	game.net.active = false
	# guided labels: the spelled-out prompt
	game.guided_labels = true
	await _h("n02_guided_prompt")
	game.guided_labels = false
	# a modified job in play: mode chip, modifier glyphs, speedrun clock, feed under them
	var md: Modes = game.modes
	game.set_players(1)
	game.run_cmd("mode", Modes.encode(Modes.DAILY, Modes.M_LIGHTS | Modes.M_PATROLS | Modes.M_SPEED, 0, 0, 0, md.today()))
	var arg := [-1]
	game.with_level_arg(LevelGen.JOB0 + 1, func(a: int) -> void: arg[0] = a, true)
	game.run_cmd("level", arg[0])
	game._show_briefing()
	for v in game.views:
		v.cam_xform = game._overhead_xform()
	await _h("m01_mode_briefing", 30, 1.6)
	game.start_turn()
	game.freeze_ticks = 0
	_idle_n(200)
	game._push_feed("A picked up a keycard")
	game._push_feed("ALARM! A set off the alarm. Police on the way!")
	await _h("m02_mode_playing")
	game.run_cmd("mode", 0)
	# a steady hold: lifting the dock guard's keycard (H2)
	game.set_players(2)
	game.load_level(1)
	game.start_turn()
	game.freeze_ticks = 0
	var lv: Level = game.level
	var A: Actor = game.lives[0]
	for i in 200:
		game.sim_tick([N, N])
	var g: Dictionary = lv.guards[0]
	_place(A, g["pos"] - (g["dir"] as Vector2) * 26.0)
	_place(game.lives[1], Level.center(Vector2i(10, 13)))
	for i in 20:
		game.sim_tick([HOLD | Actor.yaw_to_q((lv.guards[0]["pos"] - A.position).angle()), N])
	_look((lv.guards[0]["pos"] - A.position).angle(), -0.2)
	await _h("h01_hold_progress_fp")
	game.third_person = true
	await _h("h02_hold_progress_tp")
	game.third_person = false


func _themes() -> void:
	for th in ["bank", "museum", "casino", "docks"]:
		for sd in range(400, 520):
			if String(LevelGen.generate(1, sd, 2).get("theme", "")) != th:
				continue
			game.set_players(2)
			game.run_cmd("level", (LevelGen.JOB0 + 1) | (sd << 8))
			game._show_briefing()
			for v in game.views:
				v.cam_xform = game._overhead_xform()
			await _h("t_%s_0briefing" % th, 30, 1.6)
			game.start_turn()
			game.freeze_ticks = 0
			_idle_n(30)
			_look(0.0, -0.08)
			await _h("t_%s_1fp" % th)
			game.third_person = true
			_look(PI * 0.5, -0.25)
			await _h("t_%s_2tp" % th)
			game.third_person = false
			var loot: Array = game.level.items.filter(func(it): return it.get("carrier") == null and it["kind"] != "coin")
			if not loot.is_empty():
				var a: Actor = game.lives[0]
				a.held = loot[0]
				loot[0]["carrier"] = a
			game.level.police_ticks = 700
			game.level.alarm = true
			game._push_feed("A grabbed the %s" % (String(loot[0]["kind"]) if not loot.is_empty() else "loot"))
			game._push_feed("ALARM! A set off the alarm. Police on the way!")
			await _h("t_%s_3alarm_carry" % th)
			game.tablet_up = true
			await _h("t_%s_4tablet" % th)
			game.tablet_up = false
			game.level.alarm = false
			game.level.police_ticks = -1
			break


func _shots() -> void:
	_uarg()
	await _wait(5)
	game.show_paths = false
	game.deal_solves = false
	game.prog.persist = false
	game.variant_override = BASE_LAYOUT.duplicate()
	if not Array(OS.get_cmdline_user_args()).any(func(a): return "x" in a and a.split("x")[0].is_valid_int()):
		sizes = [Vector2i(1920, 1080)]     # default: the full set at 1080p (themes included)
	for sz in sizes:
		await _set_sz(sz)
		sz_tag = "%dx%d" % [sz.x, sz.y]
		if only != "" and only[0] in "nmh":
			await _extra()
			continue
		await _core()
		if sz == Vector2i(1920, 1080):
			await _extra()
			await _themes()
	print("HUD AUDIT SHOTS DONE")
	quit()
