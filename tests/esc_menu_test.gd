extends "res://tests/run_tests.gd"
## The Esc menu outside a heist (scripts/esc_menu.gd): Esc in the walkable hideout, the classic
## hideout menu and the online waiting lobby (2D and walkable) opens Resume / Settings / a way
## out / Exit game; Settings opens Settings and closes back to the menu; Esc again resumes;
## Esc still steps back one layer first (a station's tab closes back to walking); gamepad
## Start reaches it; the corner chip says Menu at the top and Back over the menu; nothing
## pauses. Events go through the real viewport (push_input). Headless, never touches the save.
##   godot --headless --path . -s res://tests/esc_menu_test.gd -- --no-save

var hw: HideoutWorld
var em: EscMenu
const HideoutUi := preload("res://scripts/hideout_ui.gd")


func _run_all() -> void:
	game.prog.persist = false
	game.persist_save = false
	hw = game.hideout_world
	hw.force = true
	em = game.esc_menu
	_ok("the game has an Esc menu", em != null and not em.is_open())
	var gs := GameSettings.inst()
	print("== walkable hideout")
	gs.set_value("hideout_mode", 0, false)
	await _walkable()
	print("== classic hideout menu")
	gs.set_value("hideout_mode", 1, false)
	await _menu_hideout()
	gs.set_value("hideout_mode", 0, false)
	print("== online lobby")
	await _lobby()
	print("== corner chip (touch)")
	await _chip()
	print("ALL ESC MENU TESTS PASSED" if failures == 0 else "%d ESC MENU TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _push_key(kc: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = kc as Key
		e.keycode = kc as Key
		e.pressed = down
		root.push_input(e)


func _push_pad(b: int) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b as JoyButton
		e.pressed = down
		root.push_input(e)


func _ids() -> Array:
	return em.items().map(func(it): return String(it[0]))


func _row(id: String) -> int:
	return _ids().find(id)


## Settings from the menu, then Esc closes Settings back to the menu, then Esc resumes.
func _settings_round(where: String) -> void:
	em.sel = _row("settings")
	_push_key(KEY_ENTER)
	await _frames(2)
	_ok("%s: Settings opens Settings" % where, game.settings_open and gs_open())
	_push_key(KEY_ESCAPE)
	await _frames(3)
	_ok("%s: Esc closes Settings back to the menu" % where, not game.settings_open and not gs_open() and em.is_open())
	_push_key(KEY_ESCAPE)
	await _frames(2)
	_ok("%s: Esc again resumes" % where, not em.is_open())


func gs_open() -> bool:
	return GameSettings.inst().menu_open()


func _walkable() -> void:
	var prog: Progression = game.prog
	game.load_level(0)
	game.state = game.State.TITLE
	prog.open_hideout(-1)
	hw.mode = "walk"
	await _frames(2)
	_ok("walking the hideout", hw.active and hw.walking())
	_push_key(KEY_ESCAPE)
	await _frames(1)
	_ok("hideout: Esc opens the Esc menu (not leaving)", em.is_open() and em.ctx == "hideout" and hw.active, em.ctx)
	_ok("hideout: walking stops under it", not hw.walking())
	_ok("hideout: Resume, Settings, Back to title, Exit game", _ids() == ["resume", "settings", "leave", "quit"], str(_ids()))
	_ok("hideout: nothing pauses", not paused and not game.pause_open)
	await _settings_round("hideout")
	_ok("hideout: walking again after Resume", hw.active and hw.walking())
	# Down / Enter on the menu (keyboard), and Resume
	_push_key(KEY_ESCAPE)
	_push_key(KEY_DOWN)
	_ok("hideout: Down moves the selection", em.sel == 1)
	em.sel = 0
	_push_key(KEY_ENTER)
	_ok("hideout: Resume closes it", not em.is_open())
	# gamepad Start
	_push_pad(JOY_BUTTON_START)
	_ok("hideout: gamepad Start opens it", em.is_open())
	_push_pad(JOY_BUTTON_B)
	_ok("hideout: gamepad B closes it", not em.is_open() and hw.active)
	# Exit game asks first; Esc cancels the question, not the menu
	_push_key(KEY_ESCAPE)
	em.sel = _row("quit")
	_push_key(KEY_ENTER)
	_ok("hideout: Exit game asks first", not em.confirm.is_empty() and String(em.confirm["yes"]) == "quit")
	_push_key(KEY_ESCAPE)
	_ok("hideout: Esc cancels the question, the menu stays", em.confirm.is_empty() and em.is_open())
	# the mouse: a click on a drawn row picks it
	await _frames(2)
	var at := Vector2.INF
	for h in em._hits:
		if int(h[1]) == _row("settings"):
			at = em._view.get_global_transform_with_canvas() * (h[0] as Rect2).get_center()
	_ok("hideout: the rows are drawn with hit rects", at != Vector2.INF and em._hits.size() == em.items().size(), str(em._hits.size()))
	if at != Vector2.INF:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = true
		mb.position = at
		mb.global_position = at
		em._input(mb)       # (straight in: push_input re-maps by the headless window's stretch)
		_ok("hideout: clicking Settings opens Settings", game.settings_open)
		_push_key(KEY_ESCAPE)
		await _frames(3)
	_ok("hideout: back on the menu", em.is_open() and not game.settings_open)
	# a station's tab: Esc steps back to walking first, never to the menu
	em.close()
	hw.open_menu(HideoutUi.T_FENCE, false)
	await _frames(1)
	_ok("hideout: a station's tab is up", prog.hideout.visible)
	_push_key(KEY_ESCAPE)
	await _frames(1)
	_ok("hideout: Esc on a station's tab closes it (one layer back), no menu", not prog.hideout.visible and not em.is_open() and hw.active)
	for i in 4:
		hw._process(0.25)
	_ok("hideout: walking again", hw.walking(), hw.mode)
	# H still leaves at once; Back to title (from the title) leaves too
	_push_key(KEY_H)
	await _frames(1)
	_ok("hideout: H leaves", not hw.active and game.state == game.State.TITLE)
	prog.open_hideout(-1)
	hw.mode = "walk"
	_push_key(KEY_ESCAPE)
	em.sel = _row("leave")
	_push_key(KEY_ENTER)
	await _frames(1)
	_ok("hideout: Back to title leaves the hideout", not hw.active and not em.is_open() and game.state == game.State.TITLE)
	# from a briefing: Leave hideout + Back to title
	game.state = game.State.BRIEFING
	prog.open_hideout(-1)
	hw.mode = "walk"
	_push_key(KEY_ESCAPE)
	_ok("briefing hideout: Leave hideout and Back to title", _ids() == ["resume", "settings", "leave", "title", "quit"], str(_ids()))
	em.sel = _row("leave")
	_push_key(KEY_ENTER)
	await _frames(1)
	_ok("briefing hideout: Leave hideout goes back to the briefing", not hw.active and game.state == game.State.BRIEFING)
	game.state = game.State.TITLE


func _menu_hideout() -> void:
	var prog: Progression = game.prog
	game.state = game.State.TITLE
	_ok("classic: the walkable hideout is off", not hw.wants())
	prog.open_hideout(HideoutUi.T_JOBS)
	await _frames(1)
	_ok("classic: the hideout menu is up", prog.hideout.visible and not hw.active)
	_push_key(KEY_ESCAPE)
	await _frames(1)
	_ok("classic: Esc opens the Esc menu over it", em.is_open() and em.ctx == "hideout_menu" and prog.hideout.visible, em.ctx)
	await _settings_round("classic")
	_ok("classic: the hideout menu is still up", prog.hideout.visible)
	_push_pad(JOY_BUTTON_START)
	_ok("classic: gamepad Start opens it too", em.is_open())
	em.sel = _row("leave")
	_push_key(KEY_ENTER)
	await _frames(1)
	_ok("classic: Back to title closes the hideout", not prog.hideout.visible and not em.is_open() and game.state == game.State.TITLE)
	prog.open_hideout(HideoutUi.T_JOBS)
	_push_key(KEY_H)
	_ok("classic: H still closes it at once", not prog.hideout.visible and not em.is_open())


func _fake_online(host: bool) -> void:
	var net = game.net
	net.active = true
	net.is_host = host
	net.local_idx = 0 if host else 1
	net.seat_peer = [1, 7, 0, 0, 0, 0]
	net.seat_ready = [true, false, false, false, false, false]
	game.players = net.occupied()
	game.state = game.State.LOBBY


func _lobby() -> void:
	var net = game.net
	# the 2D lobby screen
	_fake_online(true)
	var tick0: int = game.tick
	_push_key(KEY_ESCAPE)
	await _frames(1)
	_ok("lobby: Esc opens the Esc menu, still in the lobby", em.is_open() and em.ctx == "lobby" and game.state == game.State.LOBBY
		and net.active, em.ctx)
	_ok("lobby: Resume, Settings, Leave lobby, Exit game", _ids() == ["resume", "settings", "lobby", "quit"], str(_ids()))
	_ok("lobby: nothing pauses", not paused and not game.pause_open and game.tick == tick0)
	await _settings_round("lobby")
	_ok("lobby: still in the lobby", game.state == game.State.LOBBY and net.active)
	_push_key(KEY_ESCAPE)
	em.sel = _row("lobby")
	_push_key(KEY_ENTER)
	_ok("lobby: Leave lobby asks first (online)", not em.confirm.is_empty() and game.state == game.State.LOBBY)
	_push_key(KEY_ENTER)
	await _frames(1)
	_ok("lobby: confirmed, back on the title and offline", game.state == game.State.TITLE and not net.active and not em.is_open())
	# the walkable waiting lobby (a client walked in)
	_fake_online(false)
	hw.enter()
	hw.mode = "walk"
	await _frames(1)
	_ok("walkable lobby: in the hideout", hw.active and hw.lobby.lobby_on())
	_push_key(KEY_ESCAPE)
	await _frames(1)
	_ok("walkable lobby: Esc opens the menu", em.is_open() and em.ctx == "hideout" and hw.active and game.state == game.State.LOBBY)
	_ok("walkable lobby: Leave hideout and Leave lobby", _ids() == ["resume", "settings", "leave", "lobby", "quit"], str(_ids()))
	_push_key(KEY_R)
	_ok("walkable lobby: R doesn't ready up under the menu", not hw.lobby.on_mat and not net.seat_ready[1])
	await _settings_round("walkable lobby")
	_ok("walkable lobby: walking again", hw.walking())
	_push_key(KEY_ESCAPE)
	em.sel = _row("lobby")
	_push_key(KEY_ENTER)
	_push_key(KEY_ENTER)
	await _frames(2)
	_ok("walkable lobby: Leave lobby leaves the hideout and the crew", not hw.active and not net.active and game.state == game.State.TITLE)
	net.leave()
	game.state = game.State.TITLE


func _chip() -> void:
	var prog: Progression = game.prog
	var was := Touch.on
	Touch.on = true
	game.state = game.State.TITLE
	prog.open_hideout(-1)
	hw.mode = "walk"
	_ok("chip: walking the hideout it says Menu", TouchBack.target(game) == "Menu", TouchBack.target(game))
	Ui.send_key(KEY_ESCAPE)       # (what the chip's tap does)
	await _frames(2)
	_ok("chip: its Esc opens the menu", em.is_open())
	var gs := GameSettings.inst()
	var pad0: bool = gs.using_pad
	var last0 := Touch.last
	gs.using_pad = false
	Touch.last = false            # (even after a stray key: a phone's footer has no keycaps)
	_ok("touch: no footer keys (no ESC keycap; the rows are tapped, the corner chip is Back)", em.footer_keys().is_empty(), str(em.footer_keys()))
	gs.using_pad = true
	var fk := em.footer_keys()
	_ok("touch with a pad: the pad's buttons", fk.size() == 3 and gs.menu_glyph(String(fk[2][0])) != "ESC" \
		and gs.menu_glyph(String(fk[1][0])) != "ENTER", str(fk) + " -> " + gs.menu_glyph(String(fk[2][0])))
	gs.using_pad = pad0
	Touch.last = last0
	_ok("chip: over the menu it says Back", TouchBack.target(game) == "Back")
	em.close()
	hw.open_menu(HideoutUi.T_FENCE, false)
	_ok("chip: on a station's tab it says Back", TouchBack.target(game) == "Back")
	prog.hideout.close()
	hw.leave()
	GameSettings.inst().set_value("hideout_mode", 1, false)
	prog.open_hideout(HideoutUi.T_JOBS)
	_ok("chip: the classic hideout menu says Menu", TouchBack.target(game) == "Menu")
	prog.hideout.visible = false
	GameSettings.inst().set_value("hideout_mode", 0, false)
	_fake_online(true)
	_ok("chip: the online lobby says Menu", TouchBack.target(game) == "Menu")
	game.net.leave()
	game.state = game.State.TITLE
	Touch.on = was
