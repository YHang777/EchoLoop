extends "res://tests/run_tests.gd"
## Room codes and the "Play online" screen (scripts/room_code.gd, scripts/online_rooms.gd),
## headless and without Epic: codes, forgiving entry, the no-credentials fallback, Direct IP
## still reachable, and the transport seam in net.gd (ENet by default, reset by leave()).
## Run:  godot --headless --path . --script res://tests/online_rooms_test.gd -- --no-save --no-eos


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _key(kc: int, unicode := 0, ctrl := false) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.physical_keycode = kc
	e.keycode = kc
	e.unicode = unicode
	e.ctrl_pressed = ctrl
	game.online_ui._input(e)


func _run() -> void:
	for i in 3:
		await process_frame
	# codes
	var bad := false
	for i in 200:
		var c := RoomCode.generate()
		if not RoomCode.is_valid(c) or c.length() != 6:
			bad = true
		for ch in "ILOU":
			if c.contains(ch):
				bad = true
	_ok("200 codes: 6 characters, never I / L / O / U", not bad)
	_ok("typing is forgiving (case, dash, spaces)", RoomCode.normalize(" k7q-4mx ") == "K7Q4MX")
	_ok("look-alikes read as the code character", RoomCode.normalize("o1lu") == "011V")
	_ok("codes show as ABC-DEF", RoomCode.pretty("K7Q4MX") == "K7Q-4MX")
	_ok("junk is dropped, length capped", RoomCode.normalize("K7Q4MX99!!") == "K7Q4MX")
	_ok("invite text names the code", game.online_ui.invite_text("K7Q4MX").contains("K7Q-4MX"))
	# no credentials (--no-eos): rooms off, Direct IP on
	RoomCode.force_off = true	# also on a PC that has eos_credentials.cfg
	_ok("--no-eos: room codes off", not RoomCode.available())
	_ok("an unavailable reason is given", RoomCode.unavailable_reason().begins_with("Online rooms unavailable"))
	if DirAccess.dir_exists_absolute("res://addons/epic-online-services-godot/bin"):
		_ok("the EOS plugin loads in this Godot", RoomCode.plugin_loaded())
	else:
		print("SKIP  the EOS plugin loads (no plugin binaries in this checkout: bin/ is gitignored)")
	game._open_online()
	await process_frame
	var ui = game.online_ui
	_ok("Play online opens, as a menu over the title", ui.visible and game.settings_open)
	var items: Array = ui._items()
	var q_on: bool = load("res://scripts/webrtc_transport.gd").available()
	_ok("5 choices: Find a crew first, EOS room ones disabled without credentials", items.size() == 5 and str(items[0][0]) == "Find a crew"
		and items[0][2] == q_on and not items[1][2] and not items[2][2] and items[3][2] and items[4][2], str(items))
	_ok("the 5th is Room code (browser friends)", str(items[4][0]) == "Room code (browser friends)")
	_ok("focus starts on what works (Find a crew over the browser rooms, else Direct IP)", ui.sel == (0 if q_on else 3))
	ui._activate(1)
	_ok("a disabled choice explains itself instead of acting", ui.page == ui.Page.MENU and ui._toast != "" and not game.net.active)
	ui.sel = 3
	_key(KEY_ENTER)
	_ok("Direct IP page", ui.page == ui.Page.DIRECT)
	ui.queue_redraw()
	await process_frame
	_key(KEY_ESCAPE)
	_ok("Esc goes back a page", ui.page == ui.Page.MENU and ui.visible)
	# browser friends (cross-play): WebRTC rooms on desktop, via the webrtc-native GDExtension
	ui.sel = 4
	_key(KEY_ENTER)
	_ok("Room code (browser friends) page", ui.page == ui.Page.BROWSER and ui._items().size() == 2)
	_ok("desktop has WebRTC (webrtc-native GDExtension loaded)", _rtc_ok())
	var b_items: Array = ui._items()
	var b_on: bool = load("res://scripts/webrtc_transport.gd").available()
	_ok("browser rooms on exactly when WebRTC + a room server are there", b_items[0][2] == b_on and b_items[1][2] == b_on,
		str(b_items))
	if not b_on:
		ui._activate(0)
		_ok("...a disabled one explains itself", ui.page == ui.Page.BROWSER and ui._toast != "" and not game.net.active)
	ui.rtc_rooms = true
	ui._go(ui.Page.JOIN)
	_ok("joining from there goes over WebRTC", ui._rtc_on())
	_key(KEY_ESCAPE)
	_ok("Esc from its join box goes back to the browser page", ui.page == ui.Page.BROWSER)
	_key(KEY_ESCAPE)
	_ok("...and Esc again to the menu, EOS rooms again", ui.page == ui.Page.MENU and not ui._rtc_on())
	ui.queue_redraw()
	await process_frame
	# the player's name (shown to the crew): the pill (N) opens the name page
	GameSettings.inst().player_name = ""
	_key(KEY_N)
	_ok("N opens the name page", ui.page == ui.Page.NAME)
	ui.queue_redraw()
	await process_frame
	_key(KEY_ENTER)
	_ok("an empty name is refused, with a reason", ui.page == ui.Page.NAME and ui.error != "")
	for ch in "  Pip  egg":
		_key(KEY_A, ch.unicode_at(0))
	_ok("typing fills the name (no leading or double spaces)", ui.name_entry == "Pip egg", ui.name_entry)
	_key(KEY_BACKSPACE)
	_key(KEY_A, "g".unicode_at(0))
	for ch in "abcdefghijklmnopqrstuvwxyz":
		_key(KEY_A, ch.unicode_at(0))
	_ok("a name is at most %d characters" % Net.MAX_NAME, ui.name_entry.length() == Net.MAX_NAME)
	for i in Net.MAX_NAME - 7:
		_key(KEY_BACKSPACE)
	_key(KEY_A, 0x202E)      # a direction override: never in a name
	_key(KEY_ENTER)
	_ok("Enter saves the name and goes back", ui.page == ui.Page.MENU and GameSettings.inst().player_name == "Pip egg")
	_ok("...and the crew will see it", game.net.my_name == "Pip egg" and game.net._name_or_default(0) == "Pip egg")
	_key(KEY_N)
	_ok("the page opens with the saved name", ui.name_entry == "Pip egg")
	_key(KEY_TAB)
	_ok("Tab deals a random name", ui.name_entry in ui.NAME_IDEAS)
	_key(KEY_ESCAPE)
	_ok("Esc keeps the saved name", ui.page == ui.Page.MENU and GameSettings.inst().player_name == "Pip egg")
	GameSettings.inst().player_name = ""
	ui._go(ui.Page.BROWSER)
	ui.rtc_rooms = true
	if load("res://scripts/webrtc_transport.gd").available():
		ui._activate(0)
	else:
		ui._ask_name(0)
	_ok("hosting without a name asks for one first", ui.page == ui.Page.NAME and ui._name_then == 0)
	_key(KEY_ESCAPE)
	_ok("...Esc goes back to where it was", ui.page == ui.Page.BROWSER)
	ui._go(ui.Page.MENU)
	GameSettings.inst().player_name = ""
	game.net.my_name = ""
	ui.queue_redraw()
	await process_frame
	# the join box (drawn and typed into even without Epic; joining itself needs credentials)
	ui._go(ui.Page.JOIN)
	for ch in "k7q-4m":
		_key(KEY_A, ch.unicode_at(0))
	_ok("typing fills the code box", ui.entry == "K7Q4M")
	_key(KEY_BACKSPACE)
	_ok("backspace deletes", ui.entry == "K7Q4")
	ui.paste_text("Join my Take It Back crew! Play online > Join with code > ab1-o2z")
	_ok("paste takes the code out of an invite", ui.entry == "AB102Z", ui.entry)
	ui.paste_text("hello there friend")
	_ok("pasting text without a code keeps the box and says so", ui.entry == "AB102Z" and ui.error != "")
	# the Join page fills itself from a copied room code (and only from one)
	ui._go(ui.Page.JOIN)
	_ok("Copy puts only the code on the clipboard", ui.invite_text("K7Q4MX") == "K7Q-4MX")
	_ok("a copied code fills the empty box by itself", ui.take_clipboard(" k7q-4mx \n") and ui.entry == "K7Q4MX")
	ui._go(ui.Page.JOIN)
	_ok("six code characters with a digit count too", ui.take_clipboard("AB12CD") and ui.entry == "AB12CD")
	ui._go(ui.Page.JOIN)
	_ok("a plain word is not taken for a code", not ui.take_clipboard("banana") and ui.entry == "")
	_ok("nor a sentence", not ui.take_clipboard("see you at K7Q-4MX tonight") and ui.entry == "")
	ui.entry = "K7"
	_ok("a box being typed in is left alone", not ui.take_clipboard("K7Q-4MX") and ui.entry == "K7")
	ui.entry = "AB102Z"
	ui.queue_redraw()
	await process_frame
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_ok("Esc twice closes it", not ui.visible and not game.settings_open)
	# Direct IP host through the overlay: the ENet transport, unchanged
	game._open_online(true)
	ui._activate(0)
	_ok("Host by IP without a name asks for one first", ui.page == ui.Page.NAME and ui._name_then == 0)
	_key(KEY_TAB)
	_key(KEY_ENTER)
	_ok("Host by IP hosts on ENet", game.net.active and game.net.is_host and game.net.transport == "enet" and not ui.visible)
	_ok("the lobby shows the host IP", game.lobby_invite_text().begins_with("Host IP"))
	var closed := [false]
	game.net.leave()
	game.net.host_with(OfflineMultiplayerPeer.new(), "eos", func() -> void: closed[0] = true)
	_ok("host_with takes any peer and names the transport", game.net.transport == "eos" and game.net.is_host)
	game.net.leave()
	_ok("leave() runs the transport clean-up once and resets to ENet", closed[0] and game.net.transport == "enet")
	GameSettings.inst().player_name = ""
	game.net.my_name = ""
	game.state = game.State.TITLE
	print("online_rooms_test: %d failures" % failures)
	quit(1 if failures > 0 else 0)


func _rtc_ok() -> bool:
	return load("res://scripts/webrtc_transport.gd").rtc_available()
