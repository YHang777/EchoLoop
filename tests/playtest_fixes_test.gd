extends "res://tests/run_tests.gd"
## The real-input playtest's findings, fixed and held, through the real viewport
## (root.push_input / Input.parse_input_event, real notifications and window sizes), headless:
##  1. a window in the background holds the offline loop choice (and a loop that would start
##     unseen opens the pause menu); online the crew plays on, and the pause card greets the return
##  2. a phone turned upright mid-heist lets go of every finger (offline it pauses too)
##  3. a controller unplugged pauses only a gamepad player, and the card says why
##  4. B / H on the "Skip the guide?" question never close the tip card behind it
##  5. B leaves the Rewind replay (it opened Pause)
##  6. in the guide Esc / Start open the pause menu, with a "Skip the guide" row that asks first
##  7. the loadout card stays under the pause menu; a gamepad's hint says Pause › Hideout
## 11. newcomer words ("Drag the left stick to walk"), the guide's first view faces its goal,
##     a gamepad reaches the online pages' "Set your name" pill with D-pad up
## 12. online: Settings says when the crew started a loop; a briefing's start counts down 3 s
## Never touches the save.
##   godot --headless --path . -s res://tests/playtest_fixes_test.gd -- --no-save

var dh: DesignHud
var tc: TouchControls


func _run_all() -> void:
	game.prog.persist = false
	game.persist_save = false
	var touch0 := [Touch.on, Touch.last]
	var pad0: bool = GameSettings.inst().using_pad
	await _frames(3)
	_build_overlays()
	print("== 1. focus")
	await _focus()
	print("== 2. portrait")
	await _portrait()
	print("== 3. controller unplugged")
	await _unplug()
	print("== 4. skip question over a tip")
	await _confirm_over_tip()
	print("== 5. B leaves the replay")
	await _replay_b()
	print("== 6. the guide's pause menu")
	await _guide_pause()
	print("== 7. the loadout card under the pause menu")
	_loadout()
	print("== 11. newcomer words and the online name pill")
	await _newcomer()
	print("== 12. online: Settings banner, start countdown")
	await _online_flow()
	Touch.on = touch0[0]
	Touch.last = touch0[1]
	GameSettings.inst().using_pad = pad0
	game.test_mode = true
	print("ALL PLAYTEST FIX TESTS PASSED" if failures == 0 else "%d PLAYTEST FIX TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _push(e: InputEvent) -> void:
	root.push_input(e, true)


func _key(kc: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = kc as Key
		e.keycode = kc as Key
		e.pressed = down
		_push(e)


func _pad(b: int) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b as JoyButton
		e.pressed = down
		_push(e)


func _touch(at: Vector2, down: bool, idx := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = at
	e.pressed = down
	_push(e)


func _drag(at: Vector2, rel: Vector2, idx := 0) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = at
	e.relative = rel
	e.screen_relative = rel
	_push(e)


func _notify(what: int) -> void:
	root.propagate_notification(what)     # (how the window tells the tree it lost / got focus)


## The tip cards and the touch controls as the game makes them (test mode makes neither).
func _build_overlays() -> void:
	var layer := CanvasLayer.new()
	game.add_child(layer)
	dh = DesignHud.new()
	dh.game = game
	layer.add_child(dh)
	game.design_hud = dh
	var tl := CanvasLayer.new()
	tl.layer = 4
	game.add_child(tl)
	tc = TouchControls.new()
	tc.game = game
	tl.add_child(tc)
	game.touch_ui = tc


func _end_loop_by_vote(steps := 90) -> void:
	for i in steps:
		game.sim_tick([Actor.encode(1, 0, 0, false, false, false)])
	game.sim_tick([Actor.NEUTRAL | Actor.END])
	var n := 0
	while game.is_playing() and n < 5:
		game.sim_tick([Actor.NEUTRAL])
		n += 1


## A briefing with the loop choice up (loop 1 played and ended by the vote).
func _to_choice() -> LoopChoice:
	var lc: LoopChoice = game.loop_choice
	lc.forced = true
	lc.auto = false
	game.set_players(1)
	game.load_level(0)
	game.start_turn()
	_end_loop_by_vote()
	return lc


func _reset() -> void:
	game.pause_open = false
	game.confirm = {}
	game.focused = true
	game._away = false
	game.test_mode = true


func _focus() -> void:
	var lc := _to_choice()
	_ok("focus: the loop choice is up", game.state_name() == "BRIEFING" and lc.mode() == LoopChoice.CHOICE)
	game.test_mode = false            # (the real game's focus rules; test mode turns them off)
	_notify(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_ok("focus: the window lost focus", game.focused == false)
	lc.update(1.0)
	lc.update(5.0)
	_ok("focus: offline, the choice waits while the window is in the background", game.state_name() == "BRIEFING"
		and lc.mode() == LoopChoice.CHOICE and int(lc.stats["auto"]) == 0, "%s auto %d" % [game.state_name(), lc.stats["auto"]])
	lc.st["left"] = 0.4
	_notify(NOTIFICATION_APPLICATION_FOCUS_IN)
	_ok("focus: back: a full 3 s to choose again", is_equal_approx(float(lc.st["left"]), LoopChoice.COUNT) and game.focused)
	lc.update(3.1)
	_ok("focus: then the countdown starts the loop as before", game.state_name() == "PLAYING" and not game.pause_open)
	# mid-loop: the pause menu, and it says why
	_notify(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_ok("focus: mid-loop, offline: paused, with a reason", game.pause_open and String(game.pause_note).contains("background"),
		game.pause_note)
	_notify(NOTIFICATION_APPLICATION_FOCUS_IN)
	_key(KEY_ESCAPE)
	_ok("focus: Esc resumes", not game.pause_open)
	# a loop that would start without anyone at the window opens the pause menu instead
	game.undo_turn()
	_ok("focus: back on a briefing", game.state_name() == "BRIEFING")
	lc.close()
	game.focused = false
	await create_timer(game.CONFIRM_GRACE_MS / 1000.0 + 0.1).timeout     # (a fresh screen ignores a held Enter)
	_key(KEY_ENTER)
	_ok("focus: a loop starting unseen opens the pause menu", game.state_name() == "PLAYING" and game.pause_open, game.state_name())
	game.pause_open = false
	game.focused = true
	# online: the crew plays on; coming back shows the pause card ("You were away")
	var net = game.net
	net.active = true
	net.is_host = true
	_notify(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_ok("focus: online, losing focus doesn't pause the crew", not game.pause_open and game._away)
	_notify(NOTIFICATION_APPLICATION_FOCUS_IN)
	_ok("focus: online, coming back shows the pause card and why", game.pause_open and String(game.pause_note).begins_with("You were away"),
		game.pause_note)
	net.active = false
	net.is_host = false
	lc.forced = false
	lc.auto = true
	_reset()


func _portrait() -> void:
	game.set_players(1)
	game.load_level(0)
	game.start_turn()
	Touch.on = true
	Touch.last = true
	game.test_mode = false
	await _frames(2)
	var st: Array = TouchLayout.stick(Vector2(Hud.W, Hud.H), TouchLayout.opts_from(GameSettings.inst()), Touch.insets())
	var at: Vector2 = tc.get_global_transform_with_canvas() * (st[0] as Vector2)
	_touch(at, true, 0)
	for i in 4:
		_drag(at + Vector2(0, -12.0 * (i + 1)), Vector2(0, -12), 0)
	_ok("portrait: a thumb on the stick walks", tc._fingers.has(0) and game.touch_move != Vector2.ZERO, "%s %s" % [tc._fingers, game.touch_move])
	var sz0 := root.size
	root.size = Vector2i(390, 844)          # the phone turned upright
	await _frames(2)
	_ok("portrait: every finger let go, nothing keeps walking", tc._fingers.is_empty() and game.touch_move == Vector2.ZERO,
		"%s %s" % [tc._fingers, game.touch_move])
	_ok("portrait: offline, the loop pauses", game.pause_open and String(game.pause_note).contains("sideways"), game.pause_note)
	_drag(at + Vector2(0, -80), Vector2(0, -10), 0)
	_ok("portrait: the old finger's drags move nothing", game.touch_move == Vector2.ZERO)
	_touch(at, false, 0)
	root.size = sz0
	await _frames(2)
	game.pause_open = false
	# online: fingers only
	game.net.active = true
	_touch(at, true, 0)
	_drag(at + Vector2(0, -40), Vector2(0, -40), 0)
	root.size = Vector2i(390, 844)
	await _frames(2)
	_ok("portrait: online, fingers let go, no pause (the crew plays on)", tc._fingers.is_empty() and game.touch_move == Vector2.ZERO
		and not game.pause_open)
	_touch(at, false, 0)
	root.size = sz0
	await _frames(2)
	game.net.active = false
	Touch.on = false
	Touch.last = false
	_reset()


func _unplug() -> void:
	game.set_players(1)
	game.load_level(0)
	game.start_turn()
	game.test_mode = false
	_key(KEY_W)                          # a keyboard player
	_ok("unplug: the last input was the keyboard", not GameSettings.inst().using_pad)
	Input.joy_connection_changed.emit(0, false)
	_ok("unplug: a stray controller going doesn't pause a keyboard player", not game.pause_open)
	_pad(JOY_BUTTON_DPAD_UP)             # now a gamepad player
	_ok("unplug: the last input was the gamepad", GameSettings.inst().using_pad)
	Input.joy_connection_changed.emit(0, false)
	_ok("unplug: the gamepad player's loop pauses", game.pause_open)
	_ok("unplug: the card says what to do", String(game.pause_note).begins_with("Controller disconnected. Reconnect it, or press Esc"),
		game.pause_note)
	_key(KEY_ESCAPE)
	_ok("unplug: Esc keeps playing on the keyboard", not game.pause_open)
	Input.joy_connection_changed.emit(0, true)
	GameSettings.inst().using_pad = false
	_reset()


## A first-sight tip up now: its close id.
func _a_tip() -> String:
	dh._closed.clear()
	dh._sight_level = game.level.get_instance_id()
	dh._sight_kind = "laser"
	dh._sight_at = Gfx.now()
	dh._sight_next = Gfx.now() + 100.0
	for i in 30:
		await process_frame
		if not dh._close_hits.is_empty():
			break
	if dh._close_hits.is_empty() and not dh._tips.is_empty():
		dh._close_hits = [[Rect2(Vector2(dh.size.x * 0.5 + 200.0, 140.0), Vector2(44, 44)), dh._tips[0][4]]]
	return String(dh._close_hits[0][1]) if not dh._close_hits.is_empty() else ""


func _confirm_over_tip() -> void:
	game.set_players(1)
	game.load_level(0)
	game.start_turn()
	var id := await _a_tip()
	_ok("tip: a tip card is up", id != "")
	if id == "":
		return
	game.ask_confirm("Skip the guide?", "You can play it again any time from Guide on the title screen.", "Skip the guide", func() -> void: pass)
	_key(KEY_H)
	_ok("tip: H under the question leaves the tip alone", not dh._closed.has(id) and not game.confirm.is_empty())
	var x: Vector2 = dh._tip_layer.get_global_transform_with_canvas() * (dh._close_hits[0][0] as Rect2).get_center()
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = x
	e.pressed = true
	_push(e)
	var e2 := e.duplicate()
	e2.pressed = false
	_push(e2)
	_ok("tip: a click on the × under the question doesn't close it", not dh._closed.has(id))
	Touch.on = true
	Touch.last = true
	_touch(x, true, 3)
	_touch(x, false, 3)
	Touch.on = false
	Touch.last = false
	_ok("tip: nor a tap", not dh._closed.has(id))
	GameSettings.inst().using_pad = true
	_pad(JOY_BUTTON_B)
	_ok("tip: pad B cancels the question", game.confirm.is_empty())
	_ok("tip: ... and the tip behind it stays", not dh._closed.has(id))
	_pad(JOY_BUTTON_B)
	_ok("tip: with the question gone, B closes the tip", dh._closed.has(id))
	GameSettings.inst().using_pad = false
	_reset()


func _replay_b() -> void:
	var lc := _to_choice()
	_key(KEY_P)
	_ok("replay: P plays it", lc.replaying())
	GameSettings.inst().using_pad = true
	_pad(JOY_BUTTON_B)
	_ok("replay: pad B leaves the replay, back to the choice", lc.mode() == LoopChoice.CHOICE and not game.pause_open,
		"mode %d pause %s" % [lc.mode(), game.pause_open])
	_ok("replay: the hint on Back is B", GameSettings.inst().menu_glyph("ESC") in ["B", "○"])
	GameSettings.inst().using_pad = false
	lc.close()
	lc.forced = false
	lc.auto = true
	_reset()


func _guide_pause() -> void:
	var g: Tutorial = game.guide
	g.start()
	await _frames(2)
	_ok("guide: the guide's briefing", g.active and game.state_name() == "BRIEFING")
	_key(KEY_ESCAPE)
	_ok("guide: Esc opens the pause menu, not the skip question", game.pause_open and game.confirm.is_empty())
	var ids: Array = game.pause_items().map(func(it): return String(it[0]))
	_ok("guide: Settings and Skip the guide are on it", "settings" in ids and "skip_guide" in ids, str(ids))
	_key(KEY_ESCAPE)
	_ok("guide: Esc closes it", not game.pause_open)
	_pad(JOY_BUTTON_START)
	_ok("guide: pad Start opens it too", game.pause_open and game.confirm.is_empty())
	game.pause_sel = ids.find("skip_guide")
	_key(KEY_ENTER)
	_ok("guide: Skip the guide asks first", String(game.confirm.get("title", "")) == "Skip the guide?" and g.active)
	_key(KEY_ESCAPE)
	_ok("guide: Esc keeps the guide", game.confirm.is_empty() and g.active and game.pause_open)
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	_ok("guide: Enter skips it: back to the title", not g.active and game.state_name() == "TITLE" and not game.pause_open)
	# the guide's first view looks at its goal (the doorway), not a wall
	g.start()
	await _frames(1)
	game.start_turn()
	var a: Actor = game.lives[0]
	var want := (Level.center(Tutorial.C_DOORWAY) - a.position).angle()
	_ok("guide: the first view faces the doorway", absf(angle_difference(game.local_view().yaw, want)) < 0.05,
		"yaw %.2f want %.2f" % [game.local_view().yaw, want])
	g.skip(false)
	_reset()


func _loadout() -> void:
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.BRIEFING
	var gh = game.prog.gear_hud
	game.open_pause()
	_ok("loadout: under the pause menu (not drawn over it)", gh.covered())
	game.pause_open = false
	_ok("loadout: shown on a plain briefing", not gh.covered())
	game.ask_confirm("Leave to the title?", "", "leave", func() -> void: pass)
	_ok("loadout: under a question too", gh.covered())
	game.confirm = {}
	GameSettings.inst().using_pad = true
	_ok("loadout: a gamepad's hint names the way (Pause, then Hideout)", gh.hideout_caption() == "Pause › Hideout")
	GameSettings.inst().using_pad = false
	_ok("loadout: the keyboard's H goes straight there", gh.hideout_caption() == "Hideout")
	_reset()


func _newcomer() -> void:
	var gs := GameSettings.inst()
	Touch.on = true
	Touch.last = true
	_ok("words: a phone: drag the left stick", gs.walk_phrase() == "Drag the left stick to walk", gs.walk_phrase())
	Touch.on = false
	Touch.last = false
	gs.using_pad = true
	_ok("words: a gamepad: push the left stick", gs.walk_phrase() == "Push the left stick to walk", gs.walk_phrase())
	gs.using_pad = false
	_ok("words: the keyboard: its keys", gs.walk_phrase().begins_with("Walk with "), gs.walk_phrase())
	for p in [true, false]:
		Touch.on = p
		Touch.last = p
		var g: Tutorial = game.guide
		g.start()
		game.start_turn()
		var b := g.beat()
		_ok("words: the guide's first step reads as a sentence (%s)" % ("touch" if p else "keys"), not String(b.get("text", "")).contains("STICK")
			and String(b.get("text", "")).ends_with("Head through the doorway."), String(b.get("text", "")))
		g.skip(false)
	Touch.on = false
	Touch.last = false
	# the online pages' name pill, reached with the D-pad
	game.state = game.State.TITLE
	game._open_online()
	await _frames(1)
	var ui = game.online_ui
	ui.sel = 0
	gs.using_pad = true
	_pad(JOY_BUTTON_DPAD_UP)
	_ok("online: D-pad up from the first card lands on the name pill", ui.sel == ui.SEL_NAME, str(ui.sel))
	_pad(JOY_BUTTON_DPAD_DOWN)
	_ok("online: D-pad down goes back to the first card", ui.sel == 0)
	_pad(JOY_BUTTON_DPAD_UP)
	_pad(JOY_BUTTON_A)
	_ok("online: A on the pill opens Set your name", ui.page == ui.Page.NAME)
	_pad(JOY_BUTTON_B)
	_ok("online: B comes back", ui.page == ui.Page.MENU)
	var items: Array = ui._items()
	_ok("online: no card line carries a port number", items.all(func(it): return not String(it[1]).contains(str(Net.PORT))))
	gs.using_pad = false
	_key(KEY_ESCAPE)
	game.settings_open = false
	_reset()


func _online_flow() -> void:
	var net = game.net
	game.set_players(1)
	game.load_level(0)
	game.state = game.State.BRIEFING
	# Settings opened in the briefing; the crew starts the loop
	game._open_settings()
	await _frames(1)
	var sui = GameSettings.inst().ui
	net.active = true
	_ok("settings: no banner before the loop", sui.crew_started_text() == "")
	game.start_turn()
	_ok("settings: the crew started: Settings says so", sui.crew_started_text().begins_with("Your crew started loop 1"),
		sui.crew_started_text())
	_key(KEY_ESCAPE)
	await _frames(1)
	_ok("settings: Esc jumps in", not game.settings_open)
	net.active = false
	# the briefing's start: a 3 s countdown for the crew, the host can't skip it
	game.set_players(1)
	game.load_level(0)
	_ok("countdown: a briefing", game.state_name() == "BRIEFING")
	net.active = true
	net.is_host = true
	net.seat_peer = [1, 0, 0, 0, 0, 0]
	game.test_mode = false
	await create_timer(game.CONFIRM_GRACE_MS / 1000.0 + 0.1).timeout
	_key(KEY_ENTER)
	_ok("countdown: Enter shows Starting in 3 (the loop waits)", game.state_name() == "BRIEFING" and net.go_counting
		and game.go_count_at > Gfx.now() + 2.5)
	_key(KEY_ENTER)
	_ok("countdown: a second Enter doesn't skip it", game.state_name() == "BRIEFING")
	await create_timer(1.5).timeout
	_ok("countdown: still waiting at 1.5 s", game.state_name() == "BRIEFING")
	await create_timer(1.8).timeout
	_ok("countdown: the loop starts at 3 s", game.state_name() == "PLAYING" and not net.go_counting and game.go_count_at < 0.0,
		game.state_name())
	game.test_mode = true
	net.leave()
	_ok("countdown: leaving clears it", not net.go_counting)
	_ok("net: protocol bumped for the countdown", Net.PROTOCOL >= 12)
	_reset()
