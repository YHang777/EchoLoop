extends "res://tests/playtest/ui_shots.gd"
## Game-feel / UI effects review: the moments the HUD reacts to (loot pickup, spotted, alarm,
## rewind, the next loop's echoes, keypad success / fail, results) caught mid-animation, plus
## the menus they sit in. -> build/fx/<tag>/<name>.png. Needs a GPU; never writes the save:
##   godot --path . --script res://tests/playtest/fx_shots.gd -- --no-save <tag> [WxH] [only=<prefix>] [calm] [lite]
## `calm` turns on Reduce flashing + Reduce motion, `lite` the browser's built-in-GPU UI (Ui.lite).
## Shots 90+ (round 4) start with only=9 / only=10.

var calm := false


func _snap_fx(name: String, settle := 0.0) -> void:
	if only != "" and not name.begins_with(only):
		return
	if settle > 0.0:
		await create_timer(settle).timeout
	await process_frame
	await RenderingServer.frame_post_draw
	var dir := "res://build/fx/%s" % tag
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	root.get_texture().get_image().save_png("%s/%s.png" % [dir, name])
	print("shot fx %s/%s  draws %d" % [tag, name, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])


## Set an effect's start a little in the past, then grab the very next frame.
func _at(name: String, set_t: Callable, age: float) -> void:
	if only != "" and not name.begins_with(only):
		return
	await _wait(3)
	set_t.call(Gfx.now() - age)
	await _snap_fx(name)


func _idle_n(n: int) -> void:
	for i in n:
		var inp: Array = []
		for j in game.lives.size():
			inp.append(Actor.NEUTRAL)
		game.sim_tick(inp)


func _curtain() -> void:
	await _wait(3)
	var t0 := Time.get_ticks_msec()
	while game.curtain != null and game.curtain.is_up() and Time.get_ticks_msec() - t0 < 3000:
		await process_frame


func _fx() -> void:
	var prog = game.prog
	_wallet(prog)
	# ---- title: settled, then mid hover glide
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.TITLE
	game.menu_sel = 0
	await _wait(30)
	await _snap_fx("01_title", 2.0)
	game.menu_sel = 1
	await _snap_fx("02_title_hover", 0.06)
	game.menu_sel = 0
	# ---- first-time briefing (solo, heist 1, loop 1)
	game.load_level(0)
	await _curtain()
	game._show_briefing()
	for v in game.views:
		v.cam_xform = game._overhead_xform()
	await _wait(20)
	await _snap_fx("03_briefing_first", 1.0)
	# ---- loop 1, first seconds: what to do
	game.start_turn()
	game.freeze_ticks = 0
	_idle_n(40)
	_look(0.0, -0.08)
	await _wait(20)
	game.fx_turn_start = -10.0
	await _snap_fx("04_loop1_start", 0.8)
	# ---- loop 2 of H4 with an echo: the GO banner while frozen (echo pop-in)
	game.set_players(2)
	game.load_level(H4)
	await _curtain()
	_loop([[V(10, 3), V(17, 3)], [V(11, 3), V(11, 8)]])
	game.start_turn()
	game.freeze_ticks = 60
	await _wait(10)
	await _at("05_loop2_frozen", func(t): game.fx_turn_start = t, 0.35)
	game.freeze_ticks = 0
	await _at("06_loop2_go", func(t): game.fx_turn_start = t, 0.7)
	game.fx_turn_start = -10.0
	# ---- loot pickup (the haul plate reacts: sparkles, a squishy count)
	var a: Actor = game.lives[0]
	var gold: Dictionary = game.level.items.filter(func(it): return it["kind"] == "gold")[0]
	_put(a, Vector2i(20, 7))
	_look(0.3, -0.1)
	await _wait(30)
	await _snap_fx("07_carry_before", 0.4)
	a.held = gold
	gold["carrier"] = a
	await _wait(1)
	await _snap_fx("08_pickup_0.12", 0.1)
	await _snap_fx("09_pickup_0.4", 0.25)
	await _snap_fx("10_pickup_settled", 1.2)
	# ---- coins: a small tick-up on the banked haul
	game.level.coins_taken += 3
	await _snap_fx("11_coins_0.15", 0.12)
	# ---- the alarm: police called (edge pulse) at 0.3 s and steady
	game.level.police_ticks = 600
	game.level.alarm = true
	await _snap_fx("12_alarm_0.3", 0.3)
	await _snap_fx("13_alarm_1.0", 0.7)
	await _snap_fx("14_alarm_steady", 3.0)
	game.level.alarm = false
	game.level.police_ticks = 0
	# ---- spotted: the pulse (0.06 s, 0.25 s)
	await _at("15_spotted_0.06", func(t): game.fx_spotted_at = t, 0.06)
	await _at("16_spotted_0.25", func(t): game.fx_spotted_at = t, 0.25)
	game.fx_spotted_at = -10.0
	# ---- keypad: typing, wrong code, solved
	a.held = null
	gold["carrier"] = null
	if not game.level.keypads.is_empty():
		var kp: Dictionary = game.level.keypads[0]
		var kc: Vector2i = kp["cell"]
		for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			if not game.level._wallish(kc + d):
				a.position = Level.center(kc + d)
				a.prev_position = a.position
				break
		game.keypad_open = true
		game.keypad_typed = "47"
		await _wait(10)
		await _snap_fx("17_keypad_typing", 0.2)
		game.keypad_typed = ""
		kp["strikes"] = 1
		await _snap_fx("18_keypad_wrong_0.1", 0.08)
		await _snap_fx("19_keypad_wrong_0.35", 0.25)
		kp["solved"] = true
		await _snap_fx("20_keypad_ok_0.15", 0.13)
		await _snap_fx("21_keypad_ok_0.5", 0.35)
		kp["solved"] = false
		kp["strikes"] = 0
		game.keypad_open = false
	# ---- rewind mid-way
	game.state = game.State.REWIND
	game.fx_card_at = Gfx.now()
	game._rewind_tick = int(game.REWIND_TICKS * 0.15)
	await _snap_fx("22_rewind_early", 0.15)
	game._rewind_tick = int(game.REWIND_TICKS * 0.6)
	await _snap_fx("23_rewind_mid", 0.6)
	# ---- results: the won card mid-reveal and settled; the failed card
	game.state = game.State.WON
	game.last_stars = 3
	await _at("24_won_0.75", func(t): game.fx_card_at = t, 0.75)
	await _at("25_won_1.0", func(t): game.fx_card_at = t, 1.0)
	await _snap_fx("26_won_settled", 1.5)
	game.state = game.State.FAILED
	game.spotted_actor = game.lives[0]
	game.spotted_by = "a guard"
	game.fx_spotted_at = Gfx.now() - 1.0
	await _at("27_failed_0.4", func(t): game.fx_card_at = t, 0.4)
	await _snap_fx("28_failed_settled", 1.2)
	game.state = game.State.PLAYING
	# ---- pause: opening, settled, a hover move
	game.open_pause()
	await _snap_fx("29_pause_0.08", 0.05)
	await _snap_fx("30_pause", 0.6)
	game.pause_sel = 1
	await _snap_fx("31_pause_hover", 0.05)
	game.pause_open = false
	# ---- receipts: mid count-up and settled
	if not won_payout.is_empty():
		prog.last_payout = won_payout
		prog.payout_ui.show_receipt()
		await _snap_fx("32_receipt_0.9", 0.9)
		await _snap_fx("33_receipt_2.0", 1.1)
		await _snap_fx("34_receipt_settled", 2.5)
		prog.payout_ui.visible = false
	game.state = game.State.TITLE
	# ---- menus: settings (accessibility tab), the hideout's first tab, a hover hop on each
	var gs := GameSettings.inst()
	gs.open_menu(Callable(), GameSettings.COMFORT_TAB)
	await _snap_fx("35_settings_access", 1.0)
	gs.ui.close()
	prog.hideout.open(0)
	prog.hideout.sel[0] = 0
	await _snap_fx("36_hideout", 1.2)
	prog.hideout.sel[0] = 1
	await _snap_fx("37_hideout_hop", 0.07)
	prog.hideout.close()
	await _round2()


## Round 2 moments: the settings toggles and sliders, Play online, the demo's end screen,
## the TIME LEFT plate's last seconds, a crewmate freed from cuffs, a dealt job's first camera.
func _round2() -> void:
	var gs := GameSettings.inst()
	gs.open_menu(Callable(), 3)
	await _wait(20)
	gs.ui.sel[3] = 1
	await _snap_fx("38_settings_move", 0.07)
	gs.ui.close()
	gs.open_menu(Callable(), 1)
	await _wait(20)
	await _snap_fx("39_settings_sliders", 0.6)
	gs.ui._change("vol_music", -1)        # a slider step: the knob pops (never saved: --no-save)
	gs.ui._change("dyn_music", 1)         # a toggle flip: the switch squishes, the knob stretches
	await _snap_fx("39b_settings_flip_0.06", 0.04)
	await _snap_fx("39c_settings_flip_0.15", 0.08)
	gs.ui._change("vol_music", 1)
	gs.ui._change("dyn_music", 1)
	await _wait(10)
	gs.ui.close()
	game.online_ui.open(Callable())
	await _snap_fx("40_online", 0.8)
	game.online_ui.sel = 1
	await _snap_fx("41_online_move", 0.07)
	game.online_ui.close()
	var de = load("res://scripts/demo_end.gd").new()
	de.game = game
	game.add_child(de)
	await _wait(3)
	de.open()
	await _snap_fx("42_demo_end", 1.0)
	de._hover = "keep"
	await _snap_fx("43_demo_end_hover", 0.07)
	de.close()
	de.queue_free()
	# ---- a duo on H4: the last seconds of a loop, then a crewmate cuffed and freed
	game.set_players(2)
	game.load_level(H4)
	await _curtain()
	game.prog.payout_ui.visible = false     # (the walk-away receipt of the attempt before)
	game.start_turn()
	game.freeze_ticks = 0
	await _wait(10)
	game.tick = game.loop_ticks - 60 * 15
	await _snap_fx("44_time_15s", 0.3)
	game.tick = game.loop_ticks - 60 * 9
	await _snap_fx("45_time_9s", 0.05)
	game.tick = game.loop_ticks - 60 * 4 - 50
	await _snap_fx("46_time_4s", 0.02)
	game.tick = 600
	var b: Actor = game.lives[1]
	b.cuffed = true
	await _snap_fx("47_cuffed", 0.5)
	b.cuffed = false
	await _snap_fx("48_freed_0.15", 0.12)
	await _snap_fx("49_freed_0.6", 0.45)
	await _snap_fx("50_freed_1.4", 0.8)
	# ---- a dealt Pro job: the first camera in sight gets a tip card (once per save)
	game.set_players(1)
	game.load_level(LevelGen.JOB0 + 1)
	await _curtain()
	game.prog.payout_ui.visible = false
	game.start_turn()
	game.freeze_ticks = 0
	await _wait(10)
	var lv: Level = game.level
	var me: Actor = game.lives[0]
	if not lv.cams.is_empty():
		var cp: Vector2 = lv.cams[0]["pos"]
		var cc := Vector2i(floori(cp.x / Level.TILE), floori(cp.y / Level.TILE))
		var best := Vector2i(-1, -1)
		for rad in [4, 3, 5, 2, 6]:
			for dy in range(-rad, rad + 1):
				for dx in range(-rad, rad + 1):
					var c := cc + Vector2i(dx, dy)
					if best.x < 0 and maxi(absi(dx), absi(dy)) == rad and not lv._wallish(c) \
							and DesignHud.sight_clear(lv, Level.center(c), cp):
						best = c
		if best.x >= 0:
			me.position = Level.center(best)
			me.prev_position = me.position
			var v = game.local_view()
			var w3 := Heist3D.p3(cp, 1.6)
			var by := 0.0
			var bd := INF
			for i in 24:
				v.yaw = TAU * i / 24.0
				await process_frame
				var s: Vector3 = v.to_screen(w3)
				var d := Vector2(s.x, s.y).distance_to(v.rect.get_center()) if s.z > 0.0 else INF
				if d < bd:
					bd = d
					by = v.yaw
			v.yaw = by
			v.pitch = -0.05
	await _snap_fx("51_tip_camera_0.3", 0.3)
	await _snap_fx("52_tip_camera", 1.5)
	await _round3()


## Round 3 moments: the title's first impression, the crew lobby (a join, a ready), the room
## code, the pause menu, the graphics settings (and the built-in-GPU notice), the receipt.
func _round3() -> void:
	var prog = game.prog
	var hud = game.hud
	# ---- pause with its row icons (mid-heist)
	game.open_pause()
	await _snap_fx("60_pause_icons", 0.6)
	game.pause_open = false
	# ---- title: idle, a menu move, a job card move
	game.set_players(1)
	game.load_level(0)
	await _curtain()
	game.prog.payout_ui.visible = false
	game.state = game.State.TITLE
	game.menu_sel = 0
	await _wait(30)
	await _snap_fx("61_title_idle", 2.5)
	game.menu_sel = 1
	await _snap_fx("62_title_move_0.15", 0.13)
	await _snap_fx("63_title_move_0.45", 0.3)
	hud.title_sel = 1
	await _snap_fx("64_title_job_0.12", 0.1)
	await _snap_fx("65_title_job_settled", 1.2)
	hud.title_sel = 0
	game.menu_sel = 0
	# ---- the crew lobby: two seats, then a third joins, then one readies up
	game.lobby_msg = ""
	game.state = game.State.LOBBY
	game.net.is_host = true
	game.net.active = true
	game.net.seat_peer = [1, 2, 0, 0, 0, 0]
	game.net.seat_name = ["Ace", "Bo", "", "", "", ""]
	game.net.seat_ready = [true, false, false, false, false, false]
	game.net.seat_ping = [0, 34, 0, 0]
	await _snap_fx("66_lobby", 1.0)
	game.net.seat_peer = [1, 2, 3, 0, 0, 0]
	game.net.seat_name = ["Ace", "Bo", "Cy", "", "", ""]
	game.net.seat_ping = [0, 34, 81, 0]
	await _snap_fx("67_lobby_join_0.12", 0.1)
	await _snap_fx("68_lobby_join_0.4", 0.28)
	game.net.seat_ready = [true, true, false, false, false, false]
	await _snap_fx("69_lobby_ready_0.12", 0.1)
	await _snap_fx("70_lobby_ready_settled", 0.8)
	game.net.active = false
	game.net.is_host = false
	game.net.seat_peer = [0, 0, 0, 0, 0, 0]
	game.state = game.State.TITLE
	# ---- the room code (Play online > Host a room, once the room is up)
	game.online_ui.open(Callable(), 1)
	game.online_ui.room = "K7QF2M"
	await _snap_fx("71_room_code", 0.8)
	game.online_ui.room = ""
	game.online_ui.close()
	# ---- graphics settings: a costly option; the built-in-GPU notice (lite)
	var gs := GameSettings.inst()
	gs.open_menu(Callable(), 0)
	await _wait(10)
	gs.ui.sel[0] = 8
	await _snap_fx("72_settings_graphics", 0.6)
	var was_lite := Ui.lite
	Ui.lite = true
	await _snap_fx("73_settings_builtin_gpu", 0.3)
	Ui.lite = was_lite
	gs.ui.close()
	# ---- the receipt again: stamps and who carried what
	if not won_payout.is_empty():
		hud.fx.set("crew_tally", {"A": [1200, "Money bag"], "B": [400, "Gold bar"]})
		prog.last_payout = won_payout
		prog.payout_ui.show_receipt()
		await _snap_fx("74_receipt_stamp_1.3", 3.3)
		await _snap_fx("75_receipt_stamp_1.9", 0.6)
		await _snap_fx("76_receipt_settled", 2.0)
		prog.payout_ui.visible = false
	# ---- the crew-framing beat before the WON / FAILED cards (a duo on H4, side by side)
	game.set_players(2)
	game.load_level(H4)
	await _curtain()
	game.prog.payout_ui.visible = false
	game.start_turn()
	game.freeze_ticks = 0
	await _wait(10)
	_put(game.lives[0], Vector2i(10, 7))
	_put(game.lives[1], Vector2i(11, 7))
	await _wait(5)
	game.state = game.State.WON
	game.last_stars = 3
	game.fx_card_at = Gfx.now() + 1.3     # (game.CREW_BEAT, as _win sets it)
	game.set("_beat_until", game.fx_card_at)
	await _snap_fx("77_won_beat_0.7", 0.7)
	await _snap_fx("78_won_card_after_beat", 1.2)
	game.state = game.State.FAILED
	game.spotted_actor = game.lives[0]
	game.spotted_by = "a guard"
	game.fx_spotted_at = Gfx.now()
	game.fx_card_at = game.fx_spotted_at + 0.55 + 1.3
	game.set("_beat_until", game.fx_card_at - 0.55)
	await _snap_fx("79_failed_beat_1.0", 1.0)
	await _snap_fx("80_failed_card_after_beat", 1.4)
	game.state = game.State.PLAYING
	await _round4()


## Turn the local view toward a world point (24 headings, the nearest to the centre).
func _face_at(wp: Vector2, h: float) -> void:
	var v = game.local_view()
	var w3 := Heist3D.p3(wp, h)
	var by := 0.0
	var bd := INF
	for i in 24:
		v.yaw = TAU * i / 24.0
		v.pitch = -0.05
		await process_frame
		var s: Vector3 = v.to_screen(w3)
		var d := Vector2(s.x, s.y).distance_to(v.rect.get_center()) if s.z > 0.0 else INF
		if d < bd:
			bd = d
			by = v.yaw
	v.yaw = by


## Round 4 moments: the tablet and the ping wheel (open, hover, shut), the guards' ? / !
## bubbles, the spotted burst, the hideout's next step, empty states, the loading beat, and
## pad prompts (a gamepad as the last input).
func _round4() -> void:
	var prog = game.prog
	var gs := GameSettings.inst()
	game.state = game.State.PLAYING
	game.freeze_ticks = 0
	game.fx_card_at = -10.0
	await _wait(10)
	# ---- tablet: opening, open, shutting
	game.tablet_up = true
	await _snap_fx("90_tablet_open_0.06", 0.05)
	await _snap_fx("91_tablet", 0.6)
	game.tablet_up = false
	await _snap_fx("92_tablet_shut_0.05", 0.03)
	await _wait(10)
	# ---- ping wheel: opening, a hovered wedge, settled
	game.ping_aim = Vector2(0, -70)
	game.ping_wheel = true
	await _snap_fx("93_wheel_open_0.06", 0.05)
	await _snap_fx("94_wheel_go", 0.5)
	game.ping_aim = Vector2(66, 34)
	await _snap_fx("95_wheel_hover_0.08", 0.07)
	await _snap_fx("96_wheel_danger", 0.5)
	game.ping_wheel = false
	game.ping_aim = Vector2.ZERO
	await _wait(10)
	# ---- the guards' bubbles: "?" filling, then "!" (frozen so the sim leaves them be)
	var lv: Level = game.level
	if not lv.guards.is_empty():
		var g: Dictionary = lv.guards[0]
		var me: Actor = game.lives[0]
		game.freeze_ticks = 100000
		_put(me, Vector2i(floori(g["pos"].x / Level.TILE), floori(g["pos"].y / Level.TILE)) + Vector2i(0, 3))
		await _face_at(g["pos"], 1.8)
		g["sus"] = 0.55
		await _snap_fx("97_bubble_sus", 0.5)
		g["alert_t"] = 30
		await _snap_fx("98_bubble_alarm_0.12", 0.1)
		await _snap_fx("99_bubble_alarm", 0.6)
		g["alert_t"] = 0
		g["sus"] = 0.0
		game.freeze_ticks = 0
	await _at("100_spotted_0.12", func(t): game.fx_spotted_at = t, 0.12)
	game.fx_spotted_at = -10.0
	# ---- training heist 1 with a pad as the last input: the tip names the pad button
	game.set_players(1)
	game.load_level(0)
	await _curtain()
	game.prog.payout_ui.visible = false
	game.start_turn()
	game.freeze_ticks = 0
	_put(game.lives[0], Onboarding.T_PLATE)
	_look(0.0, -0.08)
	gs.using_pad = true
	await _wait(20)
	await _snap_fx("101_tip_pad", 0.8)
	gs.using_pad = false
	await _snap_fx("102_tip_keys", 0.3)
	# ---- the loading beat (the cover card) and the casing wait panel
	game.curtain.cover()
	await _snap_fx("103_loading_cover")
	await _curtain()
	game.curtain.wait("Casing the building")
	await _snap_fx("104_loading_wait", 0.5)
	game.curtain.unwait()
	await _wait(30)
	# ---- the hideout: the next step, empty states, pad prompts
	game.state = game.State.TITLE
	prog.hideout.open(0)
	prog.hideout.sel[0] = prog.hideout.entries(0).size() - 1
	await _snap_fx("105_hideout_next_up", 1.0)
	var owned_was: Dictionary = prog.owned
	var stock_was: Dictionary = prog.stock
	var hist_was: Array = prog.history
	prog.owned = {}
	prog.stock = {}
	prog.history = []
	prog.hideout.open(prog.hideout.T_FENCE)
	await _snap_fx("106_fence_empty", 0.8)
	prog.owned = owned_was
	prog.stock = stock_was
	prog.history = hist_was
	gs.using_pad = true
	prog.hideout.open(prog.hideout.T_ARMORY)
	await _snap_fx("107_armory_pad", 0.8)
	gs.using_pad = false
	prog.hideout.close()
	await _round5()


## Round 5 moments: a brand-new crew's title (START HERE), sound captions in a heist, the
## title's disconnect notice, the Here marker kept clear of the tip card.
func _round5() -> void:
	var prog = game.prog
	var gs := GameSettings.inst()
	var clears_was: Dictionary = prog.clears.duplicate()
	prog.clears.clear()
	game.state = game.State.TITLE
	game.menu_sel = 0
	game.hud.title_sel = 0
	await _snap_fx("110_title_fresh", 2.5)
	game.title_msg = "Lost connection to the host. Your progress is saved: join again from Play online."
	await _snap_fx("111_title_disconnect", 0.6)
	game.title_msg = ""
	# training heist 1 again (fresh): the tip and the Here marker; then sound captions
	game.set_players(1)
	game.load_level(0)
	await _curtain()
	game.prog.payout_ui.visible = false
	game.start_turn()
	game.freeze_ticks = 0
	_look(PI * 0.5, -0.02)
	await _wait(20)
	await _snap_fx("112_here_under_tip", 0.6)
	var was_caps: bool = gs.values.get("sound_captions", false)
	gs.set_value("sound_captions", true, false)
	var me: Actor = game.lives[0]
	if game.hud.has_method("sound_caption"):     # (round 5: absent from the "before" build)
		game.hud.sound_caption("door", me.position + Vector2(-200, 0))
		game.hud.sound_caption("code_bad", me.position + Vector2(0, 300))
		game.hud.sound_caption("alarm")
	await _snap_fx("113_sound_captions", 0.3)
	gs.set_value("sound_captions", was_caps, false)
	prog.clears = clears_was


func _shots() -> void:
	sizes = [Vector2i(1280, 720)]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--"):
			continue
		if arg == "calm":
			calm = true
		elif arg == "lite":
			Ui.lite = true
		elif arg.begins_with("only="):
			only = arg.substr(5)
		elif "x" in arg and arg.split("x").size() == 2 and arg.split("x")[0].is_valid_int():
			sizes = [Vector2i(int(arg.split("x")[0]), int(arg.split("x")[1]))]
		else:
			tag = arg
	if calm:
		Gfx.calm_fx = true
		Ui.calm_motion = true
	await _wait(5)
	game.show_paths = false
	game.variant_override = BASE_LAYOUT.duplicate()
	_make_win()
	await _set_sz(sizes[0])
	cur = "%dx%d" % [sizes[0].x, sizes[0].y]
	await _fx()
	print("FX SHOTS DONE")
	quit()
