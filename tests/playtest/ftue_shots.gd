extends "res://tests/run_tests.gd"
## First-time-user walkthrough (docs/playtest/UX_REVIEW.md): the REAL game (not bot_driven),
## a fresh profile and default settings, driven by key events like a player would, from the
## story intro through the title, the four training heists (fail, retry, echoes, win) and the
## hideout tabs. Movement inside a loop uses the reference bot plans through input_override.
## Shots -> shots/ftue/NN_<name>.png at 1920x1080. Never writes a save (needs `--no-save`).
## Run (GPU):  godot --path . --script res://tests/playtest/ftue_shots.gd -- --no-save [sections]
## sections: intro title h1 h2 h3 h4 hideout settings (default: all)

const OUT := "res://shots/ftue/"
var n := 0
var _plan: Array = []
var _st := {"step": 0}


func _initialize() -> void:
	if not "--no-save" in OS.get_cmdline_user_args():
		push_error("ftue_shots: pass -- --no-save (never touch the real save)")
		quit(1)
		return
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	_main.call_deferred()


func _want(s: String) -> bool:
	var a := Array(OS.get_cmdline_user_args()).filter(func(x): return x != "--no-save")
	return a.is_empty() or s in a


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _secs(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	n += 1
	var p := OUT + "%02d_%s.png" % [n, name]
	root.get_texture().get_image().save_png(p)
	print("shot %s  state=%s" % [p, game.state_name()])


func _key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame


func _bot(v) -> int:
	if v.actor == null:
		return Actor.NEUTRAL
	var f := bot_frame(_plan, _st, v.actor)
	if v.actor.facing.length() > 0.1:     # the camera follows the bot's heading (as a player would look)
		v.yaw = lerp_angle(v.yaw, v.actor.facing.angle(), 0.15)
		v.pitch = -0.12
	return f


func _drive(plan: Array) -> void:
	_plan = plan
	_st = {"step": 0}
	game.input_override = _bot


func _until(cond: Callable, timeout: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < timeout * 1000.0:
		await process_frame
	return cond.call()


func _fresh_profile() -> void:
	var gs := GameSettings.inst()
	gs.persist = false
	gs.reset_all()
	game.prog.persist = false
	game.prog.reset_state()
	game.persist_save = false
	game._save.clear()
	game.variant_override = BASE_LAYOUT.duplicate()   # the reference plans assume layout 0


## Plays one heist to a win on the solo reference plans, shooting the loops' key moments.
func _win_heist(h: int, tag: String, shoot_loops := true, started := false) -> void:
	var R := ref_plans(h, 1)
	var loops: Array = R["loops"]
	for li in loops.size():
		if not (started and li == 0):
			await _until(func(): return game.state_name() == "BRIEFING", 15.0)
			await _secs(0.8)
			if shoot_loops and li > 0:
				await _shot("%s_briefing_loop%d" % [tag, li + 1])
			_drive(loops[li][0])
			await _key(KEY_ENTER)
		if shoot_loops and li > 0:
			Engine.time_scale = 1.0
			await _secs(4.5)
			await _shot("%s_loop%d_echo_running" % [tag, li + 1])
		Engine.time_scale = 6.0
		await _until(func(): return game.state_name() not in ["PLAYING"], 90.0)
		Engine.time_scale = 1.0
		if game.state_name() == "REWIND" and shoot_loops and li == 0:
			await _secs(0.4)
			await _shot("%s_rewind" % tag)
		if game.state_name() in ["WON", "FAILED"]:
			break
	game.input_override = Callable()
	await _until(func(): return game.state_name() in ["WON", "FAILED", "OUT_OF_TURNS"], 20.0)
	await _secs(1.0)
	await _shot("%s_end_%s_1s" % [tag, game.state_name().to_lower()])
	await _secs(3.0)
	await _shot("%s_end_%s_4s" % [tag, game.state_name().to_lower()])
	if game.prog.payout_ui and game.prog.payout_ui.visible:
		await _shot("%s_payout" % tag)


## Walks straight at a guard (or into a laser), no sneaking: the typical first bust.
func _get_busted(tag: String) -> void:
	var lv: Level = game.level
	var me: Vector2i = Level.cell_of(game.lives[0].position)
	var cands: Array = []
	for g in lv.guards:
		cands.append(Level.cell_of(g["pos"]))
	for l in lv.lasers:
		cands.append(l["cell"])
	var target := Vector2i(-1, -1)
	for c in cands:
		if not bfs_path(me, c).is_empty():
			target = c
			break
	print("ftue: bust target ", target, " of ", cands)
	if target.x >= 0:
		_drive([{"go": target}, {"go": target}])
		Engine.time_scale = 3.0
		await _until(func(): return game.state_name() != "PLAYING", 40.0)
		Engine.time_scale = 1.0
	if game.state_name() == "PLAYING":
		print("ftue: no reachable guard / laser: forcing the bust")
		game._fail({"actor": game.lives[0], "by": "a laser"})
	game.input_override = Callable()
	await _secs(0.7)
	await _shot("%s_busted_0s7" % tag)
	await _secs(2.5)
	await _shot("%s_busted_3s" % tag)


## ENTER on the bust card (retry), the first loop driven at once.
func _retry_and_win(h: int, tag: String) -> void:
	var R := ref_plans(h, 1)
	_drive(R["loops"][0][0])
	await _key(KEY_ENTER)
	await _secs(0.3)
	await _shot("%s_after_retry" % tag)
	await _win_heist(h, tag, true, true)


## Back to a clean briefing of training heist h (closes receipts / the hideout).
func _reset_to(h: int) -> void:
	game.input_override = Callable()
	if game.prog.payout_ui:
		game.prog.payout_ui.visible = false
	game.prog.close_hideout()
	game.pause_open = false
	game.confirm = {}
	game.state = game.State.TITLE
	await _wait(3)
	game.set_players(1)
	game.modes.use_standard()
	game.run_cmd("level", h)
	await _until(func(): return game.state_name() == "BRIEFING", 15.0)


func _hideout_tour(tag: String) -> void:
	game.state = game.State.TITLE
	game.menu_sel = 1
	await _secs(0.5)
	await _key(KEY_ENTER)
	await _secs(1.5)
	await _shot(tag + "_open_from_title")
	var hu = game.prog.hideout
	for t in hu.TABS.size():
		hu.tab = t
		await _secs(1.2)
		await _shot("%s_tab%d_%s" % [tag, t, String(hu.TABS[t]).to_lower().replace(" ", "_")])
	game.prog.close_hideout()
	game.state = game.State.TITLE
	game.menu_sel = 0
	await _secs(0.5)


func _main() -> void:
	get_root().size = Vector2i(1920, 1080)
	await _wait(10)
	_fresh_profile()
	var t_launch := Time.get_ticks_msec()
	if _want("intro"):
		if game.intro == null:
			game.play_intro()
		for s in [1.5, 6.0, 14.0, 30.0]:
			game.intro.seek(s)
			await _wait(8)
			await _shot("intro_%04.1f" % s)
		# a key press: the hold-to-skip hint
		await _key(KEY_SPACE)
		await _wait(10)
		await _shot("intro_after_keypress")
		var e := InputEventKey.new()
		e.physical_keycode = KEY_ESCAPE
		e.pressed = true
		Input.parse_input_event(e)
		await _secs(0.6)
		await _shot("intro_skip_hold")
		game.intro.skip()      # (holding Esc on through the skip lands on the title's quit prompt)
		await _wait(2)
		e = e.duplicate()
		e.pressed = false
		Input.parse_input_event(e)
	elif game.intro != null:
		game.intro.skip()
	await _secs(1.5)
	if _want("title"):
		await _shot("title_first_launch")
		for i in 2:
			await _key(KEY_DOWN)
		await _shot("title_menu_down2")
		await _key(KEY_UP)
		await _key(KEY_UP)
		await _key(KEY_RIGHT)
		await _shot("title_job_right")
		await _key(KEY_LEFT)
	if _want("hideout0"):
		await _hideout_tour("hideout0")
	# ---------------- Heist 1: title ENTER -> briefing (count the presses)
	if _want("h1"):
		await _key(KEY_ENTER)            # press 1: Play
		await _secs(2.5)
		await _shot("h1_after_enter_from_title")
		await _until(func(): return game.state_name() == "BRIEFING", 15.0)
		await _secs(1.0)
		await _shot("h1_briefing_loop1")
		print("ftue: from launch to briefing %.1f s" % ((Time.get_ticks_msec() - t_launch) / 1000.0))
		# start loop 1, standing still: the first seconds a new player sees
		game.input_override = func(_v): return Actor.NEUTRAL
		await _key(KEY_ENTER)
		await _secs(0.3)
		await _shot("h1_loop1_countdown")
		await _secs(1.6)
		await _shot("h1_loop1_go")
		await _secs(3.0)
		await _shot("h1_loop1_5s_idle")
		game.tablet_up = true      # (_read_input is bypassed while input_override is set)
		await _secs(0.8)
		await _shot("h1_tablet")
		game.tablet_up = false
		game.input_override = Callable()
		await _wait(5)
		await _key(KEY_ESCAPE)
		await _secs(0.5)
		await _shot("h1_pause_menu")
		await _key(KEY_ESCAPE)
		await _secs(0.3)
		await _get_busted("h1")
		await _retry_and_win(0, "h1")
		await _key(KEY_ENTER)
		await _secs(2.0)
		await _shot("h1_after_win_enter")
	# ---------------- Heists 2-4 (ENTER on the win screen deals the next training heist)
	for h in [1, 2, 3]:
		var tag := "h%d" % (h + 1)
		if not _want(tag):
			continue
		if game.level_index != h or game.state_name() != "BRIEFING":
			await _reset_to(h)
		await _until(func(): return game.state_name() == "BRIEFING", 15.0)
		await _secs(1.2)
		await _shot("%s_briefing_loop1" % tag)
		if h == 2:
			# a fail on heist 3 too: what does the card teach the second time?
			await _key(KEY_ENTER)
			await _secs(2.2)
			await _shot("%s_loop1_start" % tag)
			await _get_busted(tag)
		else:
			await _key(KEY_ENTER)
			await _secs(2.5)
			await _shot("%s_loop1_start" % tag)
			await _reset_to(h)
		if h == 2:
			await _retry_and_win(h, tag)
		else:
			await _win_heist(h, tag, false)
		await _key(KEY_ENTER)
		await _secs(2.0)
		await _shot("%s_after_win_enter" % tag)
	# ---------------- hideout + meta
	if _want("hideout"):
		await _reset_to(0)
		game.state = game.State.TITLE
		await _secs(1.0)
		await _shot("title_after_training")
		await _hideout_tour("hideout")
	if _want("settings"):
		game.state = game.State.TITLE
		game._open_settings()
		var ui = GameSettings.inst().ui
		for t in 4:
			ui.tab = t
			await _secs(0.8)
			await _shot("settings_tab%d" % t)
	quit(0)
