extends "res://tests/run_tests.gd"
## Small UI fixes, through the real viewport (root.push_input), headless:
##  1. a phone closes a heist tip card with a tap on its × (TouchControls hands the finger to
##     DesignHud.close_at instead of starting a look finger)
##  2. a gamepad closes it with B (free in a loop), not while B gives up a lock-pick / keypad
##  3. the walkable lobby copies only the room code: C, gamepad X, a click or a tap on the code
##  5. the classic hideout menu's pad hints say what the buttons do (Start: Menu, B: Leave / Back)
##  9. the heist's pause menu (and the briefing's) has Exit game, which asks first
## Never touches the save.
##   godot --headless --path . -s res://tests/ui_fixes_test.gd -- --no-save

const HideoutUi := preload("res://scripts/hideout_ui.gd")
var dh: DesignHud
var tc: TouchControls


func _run_all() -> void:
	game.prog.persist = false
	game.persist_save = false
	var touch0 := [Touch.on, Touch.last]
	var pad0: bool = GameSettings.inst().using_pad
	await _heist()
	print("== 1. a tip's × under touch")
	await _tip_touch()
	print("== 2. a tip under a gamepad")
	await _tip_pad()
	print("== 9. Exit game in the pause menu")
	_pause_quit()
	print("== 3. copy the room code in the walkable lobby")
	await _lobby_copy()
	print("== 5. classic hideout pad hints")
	await _hideout_hints()
	Touch.on = touch0[0]
	Touch.last = touch0[1]
	GameSettings.inst().using_pad = pad0
	print("ALL UI FIX TESTS PASSED" if failures == 0 else "%d UI FIX TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _push(e: InputEvent) -> void:
	root.push_input(e, true)      # (positions in the viewport's own coordinates)


func _touch(at: Vector2, down: bool, idx := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = at
	e.pressed = down
	_push(e)


func _pad(b: int) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b as JoyButton
		e.pressed = down
		_push(e)


func _key(kc: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = kc as Key
		e.keycode = kc as Key
		e.pressed = down
		_push(e)


## A heist in play with the tip cards and the touch controls as the game makes them (test mode
## makes neither: built here the same way, the touch layer after the HUD's so it hears first).
func _heist() -> void:
	await _frames(3)
	game.set_players(1)
	game.load_level(0)
	await _frames(3)
	game.start_turn()
	game.state = game.State.PLAYING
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
	await _frames(2)


## A first-sight tip up now (or the tutorial beat, if this heist has one): its close id.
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
		# (headless may skip the draw pass that records the × rects: one where the card puts it)
		dh._close_hits = [[Rect2(Vector2(dh.size.x * 0.5 + 200.0, 140.0), Vector2(44, 44)), dh._tips[0][4]]]
	return String(dh._close_hits[0][1]) if not dh._close_hits.is_empty() else ""


func _x_at() -> Vector2:
	return dh._tip_layer.get_global_transform_with_canvas() * (dh._close_hits[0][0] as Rect2).get_center()


func _tip_touch() -> void:
	Touch.on = true
	Touch.last = true
	_ok("touch: heist controls are up", tc._play_mode())
	var id := await _a_tip()
	_ok("touch: a tip card is up with a close button", id != "" and dh.visible, id)
	if id == "":
		return
	var at := _x_at()
	_touch(at, true)
	_ok("touch: the tap on × starts no look / stick finger", tc._fingers.is_empty(), str(tc._fingers))
	_touch(at, false)
	_ok("touch: the tap on × closes the tip", dh._closed.has(id) and dh._close_hits.filter(func(h): return h[1] == id).is_empty())
	# a tap away from the card and the buttons still looks around
	var p := Vector2(Hud.W * 0.62, Hud.H * 0.62)
	var free_spot: bool = tc._hit(tc._local(p)).is_empty() and tc._stick_start(tc._local(p)) == Vector2.INF
	_touch(p, true, 1)
	_ok("touch: a tap elsewhere is still a look finger", not free_spot or (tc._fingers.has(1) and tc._fingers[1]["kind"] == "look"),
		str(tc._fingers))
	_touch(p, false, 1)
	Touch.on = false
	Touch.last = false


func _tip_pad() -> void:
	GameSettings.inst().using_pad = true
	_ok("pad: B is free in a loop by default", DesignHud.pad_close_free(game))
	var id := await _a_tip()
	_ok("pad: a tip is up", id != "")
	game.keypad_open = true
	_pad(DesignHud.PAD_CLOSE)
	_ok("pad: B doesn't close it while the keypad is open (B is its way out)", not dh._closed.has(id))
	game.keypad_open = false
	_pad(DesignHud.PAD_CLOSE)
	_ok("pad: B closes the tip", dh._closed.has(id))
	var b: Dictionary = GameSettings.inst().binds
	var use0: Array = b["p1_use"].duplicate()
	b["p1_use"] = [use0[0], use0[1], "jb:%d" % JOY_BUTTON_B]
	_ok("pad: B bound to an action doesn't close tips", not DesignHud.pad_close_free(game))
	b["p1_use"] = use0
	_ok("pad: the glyph drawn on the × is B's", GameSettings.inst().code_label("jb:%d" % DesignHud.PAD_CLOSE) in ["B", "○"])
	GameSettings.inst().using_pad = false


func _pause_quit() -> void:
	game.state = game.State.PLAYING
	game.open_pause()
	var ids: Array = game.pause_items().map(func(it): return String(it[0]))
	_ok("pause: Exit game is on the heist's menu (desktop)", "quit" in ids and ids[-1] == "quit", str(ids))
	game._pause_pick("quit")
	_ok("pause: Exit game asks first", game.confirm.get("yes", "") == "quit" and String(game.confirm.get("title", "")) == "Quit Take It Back?"
		and String(game.confirm.get("body", "")).begins_with("Your crew"), str(game.confirm.get("body", "")))
	_key(KEY_ESCAPE)
	_ok("pause: Esc cancels the question (still in the heist)", game.confirm.is_empty() and game.state == game.State.PLAYING)
	game.pause_open = false
	game.state = game.State.BRIEFING
	ids = game.pause_items().map(func(it): return String(it[0]))
	_ok("pause: the briefing's menu has it too", "quit" in ids, str(ids))
	game.state = game.State.WON
	ids = game.pause_items().map(func(it): return String(it[0]))
	_ok("pause: and the results'", "quit" in ids, str(ids))
	game.state = game.State.TITLE


func _lobby_copy() -> void:
	var hw: HideoutWorld = game.hideout_world
	hw.force = true
	GameSettings.inst().set_value("hideout_mode", 0, false)
	var net = game.net
	net.active = true
	net.is_host = true
	net.local_idx = 0
	net.transport = "webrtc"
	game.online_ui.room = "K7QXD4"
	net.seat_peer = [1, 7, 0, 0, 0, 0]
	net.seat_ready = [true, false, false, false, false, false]
	game.players = net.occupied()
	game.state = game.State.LOBBY
	hw.enter()
	hw.mode = "walk"
	await _frames(3)
	var lr: LobbyReady = hw.lobby
	_ok("lobby: walking the walkable lobby with a room code", hw.walking() and lr.room_code() == "K7Q-XD4", lr.room_code())
	Clip.last = ""
	hw._toast = ""
	_key(KEY_C)
	_ok("lobby: C copies only the code", Clip.last == "K7Q-XD4" and hw._toast == "Room code copied" and hw._toast_good,
		"%s / %s" % [Clip.last, hw._toast])
	_ok("lobby: the copied text is the invite text (no address)", Clip.last == game.online_ui.invite_text("K7QXD4"))
	Clip.last = ""
	hw._toast = ""
	_pad(LobbyReady.COPY_PAD)
	_ok("lobby: gamepad X copies it too", Clip.last == "K7Q-XD4" and hw._toast == "Room code copied")
	_ok("lobby: X is free there (not Use / Ready / Leave / Tabs)", not LobbyReady.COPY_PAD in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_Y,
		JOY_BUTTON_BACK, JOY_BUTTON_START, JOY_BUTTON_RIGHT_STICK, JOY_BUTTON_DPAD_LEFT])
	# a click / tap on the code in the crew corner
	for i in 3:
		await process_frame
	if lr.code_r.size.x <= 0.0:
		lr.code_r = Rect2(24, 96, 200, 36)      # (headless may skip the draw that records it)
	var at := lr._ui.get_global_transform_with_canvas() * lr.code_r.get_center()
	Clip.last = ""
	hw._toast = ""
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = at
	e.pressed = true
	_push(e)
	_ok("lobby: a click on the code copies it", Clip.last == "K7Q-XD4" and hw._toast == "Room code copied", "%s at %s xf %s" % [lr.code_r, at, lr._ui.get_global_transform_with_canvas()])
	var e2 := e.duplicate()
	e2.pressed = false
	_push(e2)
	# a phone: the tap reaches the lobby past the touch controls (no stick / look finger)
	Touch.on = true
	Touch.last = true
	await _frames(1)
	if lr.code_r.size.x <= 0.0:
		lr.code_r = Rect2(LobbyReady.corner_rect(Vector2(Hud.W, Hud.H), 2).position, Vector2(200, 30))
	at = lr._ui.get_global_transform_with_canvas() * lr.code_r.get_center()
	Clip.last = ""
	hw._toast = ""
	_ok("lobby: touch: walking (the touch controls are on)", tc._walk_mode())
	_touch(at, true, 2)
	_ok("lobby: touch: a tap on the code copies it, no finger taken", Clip.last == "K7Q-XD4" and not tc._fingers.has(2),
		"%s %s" % [Clip.last, tc._fingers])
	_touch(at, false, 2)
	# the phone's corner, Ready pill and wallet keep off each other and the move stick
	var sz := Vector2(568, 320)
	var cr := LobbyReady.corner_rect(sz, 4)
	var st: Array = TouchLayout.stick(sz, TouchLayout.opts_from(GameSettings.inst()), [])
	var ring := Rect2(st[0] - Vector2(st[1], st[1]), Vector2(st[1], st[1]) * 2.0)
	var mb := TouchBack.corner_rect("Menu", true, sz)
	_ok("lobby: touch: the crew corner (4 crew) ends above the move stick's ring on a 568 x 320 phone",
		cr.end.y <= ring.position.y and not cr.intersects(mb), "%s ring %s" % [cr, ring])
	Touch.on = false
	Touch.last = false
	hw.leave()
	net.active = false
	net.is_host = false
	net.seat_peer = [0, 0, 0, 0, 0, 0]
	net.transport = ""
	game.state = game.State.TITLE


func _hideout_hints() -> void:
	var prog: Progression = game.prog
	var gs := GameSettings.inst()
	gs.set_value("hideout_mode", 1, false)
	game.state = game.State.TITLE
	prog.open_hideout(HideoutUi.T_JOBS)
	await _frames(1)
	gs.using_pad = false
	var keys: Array = prog.hideout.footer_keys()
	_ok("classic hints, keyboard: H Leave, Esc Menu", ["H", "Leave"] in keys and ["ESC", "Menu"] in keys, str(keys))
	gs.using_pad = true
	keys = prog.hideout.footer_keys()
	_ok("classic hints, pad: Start Menu, B Leave", ["O", "Menu"] in keys and ["ESC", "Leave"] in keys
		and not ["H", "Leave"] in keys and not ["O", "Settings"] in keys, str(keys))
	_ok("classic hints, pad: O shows Start, ESC shows B", gs.menu_glyph("O") == gs.code_label("jb:%d" % JOY_BUTTON_START)
		and gs.menu_glyph("ESC") == gs.code_label("jb:%d" % JOY_BUTTON_B))
	_pad(JOY_BUTTON_START)
	await _frames(1)
	_ok("classic, pad: Start opens the Esc menu", game.esc_menu.is_open())
	game.esc_menu.close()
	await _frames(1)
	_pad(JOY_BUTTON_B)
	await _frames(1)
	_ok("classic, pad: B leaves the hideout, as its hint says", not prog.hideout.visible and not game.esc_menu.is_open())
	# the walkable hideout's station tab: B is Back
	gs.set_value("hideout_mode", 0, false)
	var hw: HideoutWorld = game.hideout_world
	prog.open_hideout(-1)
	hw.mode = "walk"
	hw.open_menu(HideoutUi.T_FENCE, false)
	await _frames(1)
	keys = prog.hideout.footer_keys()
	_ok("station tab hints, pad: Start Menu, B Back", ["O", "Menu"] in keys and ["ESC", "Back"] in keys, str(keys))
	_pad(JOY_BUTTON_B)
	await _frames(1)
	_ok("station tab, pad: B goes back to walking", not prog.hideout.visible and hw.active)
	hw.leave()
	gs.using_pad = false
	game.state = game.State.TITLE
