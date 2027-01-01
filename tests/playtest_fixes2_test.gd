extends "res://tests/run_tests.gd"
## The second real-input playtest's findings (2026-12-29), fixed and held, headless:
##  1. Copy bug report: Windows' clipboard reads back \r\n for \n: still "Copied"
##  3. smooth mode: a row it lowered changes back when the player changes it (glow, film grain,
##     shadows, render scale); the "Smooth" tag, "Auto · on now", "Lowered: …", the toast
##  4. Find a crew: Esc / pad B / Cancel at any stage; an unreachable room server says so at
##     once; a host that refuses us after connecting (full) -> the next room, else our own
##  5. bug report: whole-word name scrubbing ("Al" never makes "f<name>se")
##  6. a reconnect inside the walkable lobby lands back in it (LobbyReady's re-entry)
##  7. the online status cards: no tips while watching, never over the pause menu, the held
##     banner under the tip stack; Esc on "Getting you back in…" asks first (2 s grace)
##  8. the walkable lobby's crew corner: held seat, Find a crew's wait, "Public · Strangers can join"
##  9/10. seats for watchers, the perk mask, a joiner during "Starting in 3…" keeps it
## UX: "Go to the lobby", "Skip the guide", the countdown clear of the Mastery card, the bug card
## (Exit game's goodbye: tests/net_quit.ps1.)  Never touches the save.
##   godot --headless --path . -s res://tests/playtest_fixes2_test.gd -- --no-save

class FakeRooms:
	extends Node
	signal status(text: String)
	var rooms: Array = []
	var list_err := ""
	var hang_join := false
	var full_codes: Array = []
	var joins: Array = []
	var hosted := 0
	var closed := 0
	var failed_reason := ""
	var port := 0

	func list_public(_n := "") -> Dictionary:
		await get_tree().process_frame
		if list_err != "":
			return {"err": list_err}
		return {"err": "", "rooms": rooms.duplicate(true)}

	func join_room(code: String, _n := "") -> Dictionary:
		await get_tree().process_frame
		joins.append(code)
		if hang_join:
			await get_tree().create_timer(3.0).timeout
		if code in full_codes:
			return {"err": "That room is full (4 players)."}
		var p := ENetMultiplayerPeer.new()
		p.create_client("127.0.0.1", port)
		return {"err": "", "peer": p}

	func host_room(_n := "") -> Dictionary:
		await get_tree().process_frame
		hosted += 1
		var p := ENetMultiplayerPeer.new()
		var e := p.create_server(port, 3)
		if e != OK:
			return {"err": "Couldn't host (%s)" % error_string(e)}
		return {"err": "", "code": "K7QXD4", "peer": p}

	func set_public(_on: bool, _open: bool) -> void:
		pass

	func close_room() -> void:
		closed += 1


func _run_all() -> void:
	game.prog.persist = false
	game.persist_save = false
	await _frames(3)
	print("== 1. clipboard line endings")
	_ok("clip: \\r\\n read back equals \\n", Clip.same_text("a\r\nb\r\n", "a\nb\n") and not Clip.same_text("a\nc", "a\nb"))
	print("== 3. smooth mode")
	_smooth()
	print("== 4. Find a crew: cancel, unreachable, refused")
	await _quick()
	print("== 5. bug report names")
	_names()
	print("== 6. reconnect into the walkable lobby")
	await _lobby_reconnect()
	print("== 7. online status cards")
	await _cards()
	print("== 8. walkable lobby notes")
	_corner_notes()
	print("== 9/10. watchers, perks, countdown")
	_net_rules()
	print("== UX")
	_ux()
	print("ALL PLAYTEST FIX 2 TESTS PASSED" if failures == 0 else "%d PLAYTEST FIX 2 TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _until(cond: Callable, secs := 10.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < secs * 1000.0:
		await process_frame
	return cond.call()


func _key(kc: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = kc as Key
		e.keycode = kc as Key
		e.pressed = down
		root.push_input(e, true)


func _pad(b: int) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b as JoyButton
		e.pressed = down
		root.push_input(e, true)


func _smooth() -> void:
	var s := GameSettings.new()
	s.path = "user://__smooth2_test.cfg"
	s.persist = false
	s._setup()
	s._smooth_any = true
	s.values["smooth_on"] = 1
	s.smooth_refresh()
	var g0 := bool(s.row("glow")["default"])
	_ok("smooth: glow lowered and tagged", not s.get_b("glow") and s.smooth_lowered("glow") == g0)
	_ok("smooth: the row reads Auto · on now", s.value_text("smooth_mode") == "Auto · on now", s.value_text("smooth_mode"))
	_ok("smooth: its description lists what it lowered", s.row_desc("smooth_mode").contains("Lowered: render scale"), s.row_desc("smooth_mode"))
	# the toggles: one step turns them back on (the saved value was already On)
	for id in ["glow", "film_grain"]:
		if not bool(s.row(id)["default"]):
			continue
		s.step(id, 1)
		_ok("smooth: %s steps back On (the player's choice wins)" % id, s.get_b(id) and s.smooth_picked(id) and not s.smooth_lowered(id))
		s.step(id, 1)
		_ok("smooth: ...and Off again", not s.get_b(id))
		s.step(id, 1)
		_ok("smooth: ...and On again", s.get_b(id))
	# shadows: Off -> Low -> the default (2) and on, never stuck
	var sd := int(s.row("shadows")["default"])
	_ok("smooth: shadows lowered to Off", s.get_i("shadows") == 0)
	var seen: Array = []
	for i in 4:
		s.step("shadows", 1)
		seen.append(s.get_i("shadows"))
	_ok("smooth: shadows step through every level (%s)" % str(seen), seen.has(sd) and seen.has(1) and seen.size() == 4 and seen[0] == 1 and seen[1] == 2, str(seen))
	# render scale: up from the lowered value, past it, to 100
	var rs := s.get_f("render_scale")
	for i in 10:
		s.step("render_scale", 1)
	_ok("smooth: render scale climbs back to 100", s.get_f("render_scale") == 100.0 and rs < 100.0, "%s -> %s" % [rs, s.get_f("render_scale")])
	_ok("smooth: AA still lowered (untouched rows stay lighter)", s.smooth_lowered("aa"))
	s.reset_tab(0)
	_ok("smooth: Reset graphics lets smooth mode lighten them again", s.smooth_lowered("glow") == g0 and not s.smooth_picked("render_scale"))
	s.set_value("smooth_mode", 1, false)
	_ok("smooth: Off reads Off", s.value_text("smooth_mode") == "Off")
	s.set_value("smooth_mode", 0, false)
	s.values["smooth_on"] = 0
	s.smooth_refresh()
	_ok("smooth: Auto, not on, reads Auto · off", s.value_text("smooth_mode") == "Auto · off")
	_ok("smooth: the toast says where", GameSettings.SMOOTH_TOAST == "Smooth mode on · Settings > Graphics > Smooth mode")
	s.free()


func _quick() -> void:
	var ui = game.online_ui
	GameSettings.inst().player_name = "Pip"
	game.net.my_name = "Pip"
	var fake := FakeRooms.new()
	fake.port = 29500 + randi() % 900
	ui.add_child(fake)
	ui.transport_override = fake
	# a. the room server can't be reached: said at once, no public room opened
	game.state = game.State.TITLE
	fake.list_err = "Couldn't reach the room server. Check your internet connection."
	game._open_online()
	await _frames(2)
	_key(KEY_ENTER)
	var ok := await _until(func() -> bool: return not ui.busy, 3.0)
	_ok("quick: unreachable -> says so right away", ok and ui.page == ui.Page.QUICK and ui.error == ui.UNREACHABLE and fake.hosted == 0, ui.error)
	_ok("quick: ...Try again is there", str(ui._items()[0][0]) == "Try again")
	fake.list_err = ""
	# b. Esc while joining (the join hangs): back to the menu, the link closed
	fake.rooms = [{"code": "AAAAAA", "n": 2}]
	fake.hang_join = true
	fake.joins.clear()
	ui._go(ui.Page.MENU)
	ui.sel = 0
	_key(KEY_ENTER)
	ok = await _until(func() -> bool: return fake.joins.size() == 1, 3.0)
	_ok("quick: joining (busy), a Cancel is offered", ok and ui.busy)
	ui.queue_redraw()
	await _frames(2)
	var has_cancel := false
	for h in ui._hits:
		has_cancel = has_cancel or h[1] == ui.HIT_CANCEL
	_ok("quick: ...a Cancel button is drawn (a tap)", has_cancel)
	var closed0 := fake.closed
	_key(KEY_ESCAPE)
	await _frames(2)
	_ok("quick: Esc cancels mid-join -> the menu", not ui.busy and ui.page == ui.Page.MENU and fake.closed > closed0 and not game.net.active)
	await create_timer(3.2).timeout
	_ok("quick: the late answer is dropped (no lobby)", ui.visible and ui.page == ui.Page.MENU and game.state == game.State.TITLE, "%s %s %s" % [ui.visible, ui.page, game.state_name()])
	fake.hang_join = false
	# c. pad B while the room opens
	fake.rooms = []
	ui.sel = 0
	_key(KEY_ENTER)
	await _frames(1)
	_pad(JOY_BUTTON_B)
	await _frames(3)
	_ok("quick: pad B cancels the search", not ui.busy and ui.page == ui.Page.MENU)
	await _frames(6)
	_ok("quick: ...and no room opens behind it", ui.room == "" and not game.net.active and game.state == game.State.TITLE, "%s %s %s" % [ui.room, game.net.active, game.state_name()])
	var hosted0 := fake.hosted
	# d. a host that refuses us after connecting (full meanwhile): the next room
	fake.rooms = [{"code": "AAAAAA", "n": 3}, {"code": "BBBBBB", "n": 1}]
	fake.joins.clear()
	ui.sel = 0
	_key(KEY_ENTER)
	ok = await _until(func() -> bool: return not ui.visible, 3.0)
	_ok("quick: joined the first room", ok and fake.joins == ["AAAAAA"] and game.state == game.State.LOBBY, str(fake.joins))
	game.net.leave()
	game.net.failed.emit("The crew is full (4 players).")      # (what the host's _kick does)
	ok = await _until(func() -> bool: return fake.joins.size() == 2 and not ui.visible, 3.0)
	_ok("quick: refused after connecting -> tries the next room", ok and fake.joins == ["AAAAAA", "BBBBBB"], str(fake.joins))
	game.net.leave()
	game.net.failed.emit("The crew is full (4 players).")
	ok = await _until(func() -> bool: return ui.room != "", 3.0)
	_ok("quick: ...none left -> opens a public room", ok and fake.hosted == hosted0 + 1 and ui.quick and ui.page == ui.Page.HOST, "%s %s %s %s" % [fake.hosted, ui.quick, ui.page, ui.error])
	_ok("quick: the room page says Go to the lobby + how to start", str(ui._items()[0][0]) == "Go to the lobby"
		and String(ui._items()[0][1]).contains("start"), str(ui._items()[0]))
	game.net.leave()
	ui.transport_override = null
	ui.close()
	game.state = game.State.TITLE
	fake.queue_free()
	await _frames(2)


func _names() -> void:
	BugLog.add_secret("Al", "<name>")
	BugLog.add_secret("Mochi", "<name>")
	BugLog.add_secret("K7QXD4", "<room>")
	var s := BugReport._names_out("is_host false, alarm off; Mochi joined; mochiness; room K7Q-XD4")
	_ok("names: no mangled words", s.contains("false") and s.contains("alarm") and not s.contains("f<name>se"), s)
	_ok("names: whole names go, any case", s.contains("<name> joined") and s.contains("mochiness") and s.contains("room <room>"), s)
	_ok("names: a short name as a feed line's subject goes", BugReport._names_out("Al joined as Player B.") == "<name> joined as Player B.")
	_ok("names: a short name alone goes", BugReport._names_out("Al") == "<name>")
	_ok("names: regex characters are literal", BugReport._names_out("a.b c") == "a.b c")


func _lobby_reconnect() -> void:
	var hw := HideoutWorld.new()
	hw.game = game
	hw.force = true
	var old_test: bool = game.test_mode
	game.hideout_world = hw
	game.add_child(hw)
	await _frames(2)
	var lr: LobbyReady = hw.lobby
	if lr == null:
		for c in hw.get_children():
			if c is LobbyReady:
				lr = c
	_ok("lobby: a LobbyReady under the hideout", lr != null)
	if lr == null:
		return
	var net = game.net
	game.set_players(2)
	game.load_level(0)
	net.active = true
	net.is_host = false
	net.local_idx = 1
	net.seat_peer = [1, 2, 0, 0, 0, 0]
	game.state = game.State.LOBBY
	lr._spawn_in()
	await _frames(2)
	_ok("lobby: in the walkable lobby", hw.active)
	# the reconnect: the host's welcome reloads the level while we're still in, then 'joined'
	game.load_level(0)
	game.state = game.State.LOBBY      # (apply_snapshot: the level, then the state)
	lr._on_joined()
	await _frames(6)
	_ok("lobby: after the reconnect we're back in the walkable lobby (not the 2D crew lobby)", hw.active and game.state == game.State.LOBBY, "%s %s" % [hw.active, game.state_name()])
	hw.leave()
	net.active = false
	net.seat_peer = [0, 0, 0, 0, 0, 0]
	net.local_idx = 0
	game.state = game.State.TITLE
	game.test_mode = old_test
	game.hideout_world = null
	hw.queue_free()
	await _frames(2)


func _cards() -> void:
	var net = game.net
	game.set_players(2)
	game.load_level(0)
	game.start_turn()
	net.active = true
	net.watching = true
	net.local_idx = 0
	_ok("cards: watching is a card that replaces tips", NetHud.card_up(game))
	var dh := DesignHud.new()
	dh.game = game
	var layer := CanvasLayer.new()
	game.add_child(layer)
	layer.add_child(dh)
	await _frames(3)
	dh._collect(Gfx.now())
	_ok("cards: no tip cards while watching", dh._tips.is_empty())
	net.watching = false
	# a held seat: under the tip stack
	DesignHud.tips_end = 210.0
	_ok("cards: no card up for a held seat alone", not NetHud.card_up(game))
	game.pause_open = true
	_ok("cards: the pause menu counts as a modal (cards wait under it)", DesignHud.modal_up(game))
	game.pause_open = false
	# reconnect: Esc in the first 2 s does nothing, then it asks first
	net.reconnecting = true
	net.reconnect_until = Time.get_ticks_msec() + Net.HOLD_MS - 500
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	game._reconnect_input(esc)
	_ok("reconnect: Esc in the first 2 s is ignored", net.reconnecting and not NetHud.ask_leave)
	net.reconnect_until = Time.get_ticks_msec() + Net.HOLD_MS - 2500
	game._reconnect_input(esc)
	_ok("reconnect: Esc asks Leave your crew?", net.reconnecting and NetHud.ask_leave)
	game._reconnect_input(esc)
	_ok("reconnect: Esc again stays", net.reconnecting and not NetHud.ask_leave)
	net.reconnecting = false
	net.active = false
	DesignHud.tips_end = 0.0
	layer.queue_free()
	game.state = game.State.TITLE
	await _frames(2)


func _corner_notes() -> void:
	var lr := LobbyReady.new()
	lr.game = game
	var net = game.net
	net.active = true
	net.is_host = true
	net.local_idx = 0
	net.seat_peer = [1, -1, 0, 0, 0, 0]
	net.seat_name = ["Pip", "Mochi", "", "", "", ""]
	net.hold_until = [0, Time.get_ticks_msec() + 26500, 0, 0]
	game.state = game.State.LOBBY
	var ui = game.online_ui
	ui.quick = true
	ui.public_room = true
	ui.room = "K7QXD4"
	var notes := lr.corner_notes()
	var texts := notes.map(func(n): return String(n[0]))
	_ok("corner: the held seat shows", texts.any(func(t): return t.begins_with("Mochi lost connection  ·  Waiting 2")), str(texts))
	_ok("corner: the public room shows", texts.any(func(t): return t.begins_with("Public  ·  Strangers can join  ·  ")), str(texts))
	net.seat_peer = [1, 0, 0, 0, 0, 0]
	texts = lr.corner_notes().map(func(n): return String(n[0]))
	_ok("corner: Find a crew's wait shows", texts.has(QuickPlay.waiting_line(1)), str(texts))
	_ok("corner: the card grows for them", LobbyReady.corner_rect(Vector2(1152, 648), 1, 2).size.y > LobbyReady.corner_rect(Vector2(1152, 648), 1).size.y)
	ui.quick = false
	ui.public_room = false
	ui.room = ""
	net.active = false
	net.is_host = false
	net.seat_peer = [0, 0, 0, 0, 0, 0]
	net.seat_name = ["", "", "", "", "", ""]
	net.hold_until = [0, 0, 0, 0, 0, 0]
	game.state = game.State.TITLE
	lr.free()


func _net_rules() -> void:
	var net = game.net
	net._seats({"peer": [1, 2, 0, 0, 0, 0], "name": ["Pip", "Bo", "", "", "", ""], "ready": [true, false, false, false, false, false], "ping": [0, 0, 0, 0, 0, 0],
		"perks": [0, 127, 0, 0, 0, 0]})
	_ok("perks: all 7 crew perk bits reach the crew (& 127)", int(net.seat_perks[1]) == 127)
	var info: Dictionary = net._seat_info()
	_ok("seats: one table for seated players and watchers", info.has("name") and info.has("hold"))
	var src := FileAccess.get_file_as_string("res://scripts/net.gd")
	_ok("seats: watchers get them", src.contains("_seats.rpc_id(id, _seat_info())") and src.contains("for id in _watchers:"))
	_ok("countdown: a joiner waits it out unseated", src.contains("if go_counting:\n\t\treturn      # (seated after the countdown"))
	_ok("net: protocol 14+ (the host's goodbye)", Net.PROTOCOL >= 14)
	net.leave()


func _ux() -> void:
	var items: Array = []
	var src := FileAccess.get_file_as_string("res://scripts/game.gd") + FileAccess.get_file_as_string("res://scripts/tutorial.gd")
	_ok("guide: one word everywhere (no \"Skip tutorial\")", not src.contains("Skip tutorial") and src.contains("Skip the guide"))
	# the countdown pill clear of the Mastery card
	var mr: Rect2 = ModesHud.briefing_rect(game)
	_ok("countdown: the map gap left of Mastery fits the pill at 1280x720", mr.position.x - 12.0 - 434.0 >= Gfx.text_w(Gfx.bold(), "Starting in 3…", 20) + 60.0)
	_ok("bug card: copy keycaps hide under touch", FileAccess.get_file_as_string("res://scripts/bug_report_ui.gd").contains("var touch: bool = Touch.on and not"))
	items.clear()
