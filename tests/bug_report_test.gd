extends "res://tests/run_tests.gd"
## Settings > Gameplay > Help > Copy bug report (scripts/bug_report.gd, bug_log.gd,
## bug_report_ui.gd), headless:
##  1. the report holds what the developer needs (version, platform, renderer, screen,
##     graphics, frame rate, where in the game, online + protocol, the last log lines)
##  2. privacy: no player / crew name, room code, IP address (v4 or v6), email or user folder,
##     even when they were logged, and a crewmate's name stays out after they left
##  3. the log ring keeps the last BugLog.LINES lines only; frame times give avg / 1 % low
##  4. real input through the viewport (root.push_input): the row opens the preview card and
##     Copy copies exactly what the card shows, with the "copied" toast; keyboard, gamepad,
##     mouse clicks on the desktop layout and taps on a phone layout
## No address or name below is real: they are built at run time. Never touches the save.
##   godot --headless --path . -s res://tests/bug_report_test.gd -- --no-save

var gs: GameSettings
var ui


func _run_all() -> void:
	game.prog.persist = false
	game.persist_save = false
	gs = GameSettings.inst()
	ui = gs.ui
	var touch0 := [Touch.on, Touch.last, Ui.compact]
	await _frames(3)
	game.set_players(1)
	game.load_level(0)
	await _frames(2)
	game.start_turn()
	game.state = game.State.PLAYING
	await _frames(40)
	print("== 1. report content")
	_content()
	print("== 2. privacy")
	_privacy()
	print("== 3. ring buffer + frame rate")
	_ring()
	print("== 4. real input, desktop")
	await _desktop_input()
	print("== 4b. real input, phone")
	await _phone_input()
	Touch.on = touch0[0]
	Touch.last = touch0[1]
	Ui.compact = touch0[2]
	print("ALL BUG REPORT TESTS PASSED" if failures == 0 else "%d BUG REPORT TEST(S) FAILED" % failures)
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


func _click(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = down
		if down:
			e.button_mask = MOUSE_BUTTON_MASK_LEFT
		_push(e)


## A finger, as the menus get it on a phone: the left mouse button the engine makes of a
## touch (emulate_mouse_from_touch; headless makes none, so it is sent as such), down then up a
## frame later, with no movement between (a tap, not a drag).
func _tap(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = down
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		_push(e)
		await process_frame


## A made-up IPv4 / IPv6 address, built here so no address is ever written in a file.
func _ip4() -> String:
	return ".".join(PackedStringArray([str(10 * 19 + 2), str(84 * 2), "1", str(46 / 2)]))


func _ip6() -> String:
	return ":".join(PackedStringArray(["fe80", "", "1ff", "fe23", "4567", "890a"]))


func _content() -> void:
	var r := BugReport.build(game)
	var ver := str(ProjectSettings.get_setting("application/config/version"))
	for want in ["Take It Back bug report", "Version: " + ver, "Platform: ", "touch: ", "Renderer: ", "Screen: ", "Graphics: ",
			"Quality preset", "Frame rate: ", "Where: PLAYING", String(game.level.def["name"]), "seed %d" % game.level_seed,
			"Online: no (protocol %d)" % Net.PROTOCOL, "Log (last", "What happened?"]:
		_ok("the report has \"%s\"" % want, r.contains(want), r.left(400) if not r.contains(want) else "")
	_ok("it is short (under 8 KB)", r.length() < 8192, str(r.length()))
	_ok("the browser family is cut from a user agent", BugReport.browser_family(
		"Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36")
		== "Chrome 131 on Android")
	_ok("…Safari on an iPhone", BugReport.browser_family(
		"Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1")
		== "Safari 18 on iOS")
	_ok("…Firefox on Windows", BugReport.browser_family("Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:133.0) Gecko/20100101 Firefox/133.0")
		== "Firefox 133 on Windows")
	print("--- sample report ---\n%s\n---" % r)


func _privacy() -> void:
	var name0 := gs.player_name
	gs.player_name = "Zuzu Quokka"
	var net = game.net
	net.seat_name = ["Zuzu Quokka", "Mossbeard", "", "", "", ""]
	game.online_ui.room = "K7QXD4"
	BugLog.remember_secrets(game)
	net.seat_name = ["", "", "", "", "", ""]          # Mossbeard left: still kept out of the log lines
	game.online_ui.room = ""
	print("joined: Zuzu Quokka and Mossbeard in room K7QXD4 (K7Q-XD4)")
	push_warning("relay from %s failed, retry %s" % [_ip4(), _ip6()])
	print("loading C:\\Users\\Zuzu Q\\AppData\\Roaming\\Godot\\app_userdata\\Take It Back\\save.cfg")
	print("loading C:/Users/zuzu/AppData/Roaming/Godot/x.cfg and /home/zuzu/.local/share/x and /Users/zuzu/Library/x")
	print("contact zuzu.quokka+echo@example.com about room k7qxd4")
	game.push_feed_line("Mossbeard grabbed the money bag", 1)
	var r := BugReport.build(game)
	for bad in ["Zuzu", "Quokka", "Mossbeard", "K7QXD4", "K7Q-XD4", "k7qxd4", _ip4(), "fe80", "1ff:fe23", "example.com", "zuzu",
			"Zuzu Q\\"]:
		_ok("no \"%s\" in the report" % bad, not r.containsn(bad), _around(r, bad))
	_ok("names say <name>", r.contains("<name>"))
	_ok("folders keep their shape (C:\\Users\\<user>\\...)", r.contains("C:\\Users\\<user>\\AppData") and r.contains("/home/<user>/"))
	_ok("addresses say <ip>", r.contains("<ip>"))
	_ok("the room code says <room>", r.contains("<room>"))
	_ok("the email says <email>", r.contains("<email>"))
	_ok("the scrub leaves the version and the renderer alone", r.contains("Version: ") and BugReport.scrub("Vulkan Forward+ 0.1.3")
		== "Vulkan Forward+ 0.1.3")
	gs.player_name = name0


func _around(r: String, s: String) -> String:
	var i := r.findn(s)
	return "" if i < 0 else r.substr(maxi(0, i - 40), 100)


func _ring() -> void:
	for i in 100:
		print("ring line %d" % i)
	var l := BugLog.lines()
	_ok("the ring keeps %d lines" % BugLog.LINES, l.size() == BugLog.LINES, str(l.size()))
	_ok("…the newest last", String(l[-1]).ends_with("ring line 99") and String(l[0]).ends_with("ring line 60"), "%s .. %s" % [l[0], l[-1]])
	var r := BugReport.build(game)
	_ok("the report shows the ring, not more", r.count("ring line") == BugLog.LINES, str(r.count("ring line")))
	print("x".repeat(1000))
	_ok("a long line is cut", BugLog.lines()[-1].length() <= BugLog.LINE_MAX + 1)
	BugLog.clear()
	for i in 99:
		BugLog.add_frame(16.0)
	BugLog.add_frame(50.0)
	var f := BugLog.fps()
	_ok("frame rate: average from the frame times", absf(f["avg"] - 100000.0 / (99 * 16 + 50)) < 0.5, str(f))
	_ok("frame rate: 1% low is the slowest frame's", absf(f["low"] - 20.0) < 0.5, str(f))
	for i in BugLog.FRAMES + 50:
		BugLog.add_frame(10.0)
	_ok("frame times stay bounded", absf(BugLog.fps()["avg"] - 100.0) < 0.5)


func _row_index() -> int:
	return gs.rows_in(3).map(func(r): return r["id"]).find("bug_report")


func _desktop_input() -> void:
	Touch.on = false
	Touch.last = false
	Ui.compact = false
	gs.using_pad = false
	game._open_settings()
	await _frames(2)
	_ok("Settings is open", ui.visible)
	ui._set_tab(3)
	_ok("the Gameplay tab has the Copy bug report row", _row_index() >= 0)
	ui.sel[3] = _row_index()
	_key(KEY_ENTER)
	await _frames(2)
	var card = ui._bug
	_ok("ENTER on the row opens the preview card", card != null and card.visible)
	if card == null:
		return
	_ok("the card shows the report", card.text.begins_with("Take It Back bug report"))
	Clip.last = ""
	_key(KEY_ENTER)
	await _frames(1)
	_ok("ENTER copies exactly what the card shows", Clip.last == card.text and Clip.last != "")
	_ok("…closes the card and says so", not card.visible and ui._toast == card.COPIED, ui._toast)
	_ok("Settings stays open behind it", ui.visible)
	# gamepad: A opens, B closes the card only
	gs.using_pad = true
	_pad(JOY_BUTTON_A)
	await _frames(1)
	_ok("gamepad A opens the card", card.visible)
	_pad(JOY_BUTTON_DPAD_DOWN)
	_pad(JOY_BUTTON_B)
	await _frames(1)
	_ok("gamepad B closes the card, not Settings", not card.visible and ui.visible)
	gs.using_pad = false
	# Esc closes the card, a second Esc Settings
	_key(KEY_ENTER)
	await _frames(1)
	_key(KEY_ESCAPE)
	await _frames(1)
	_ok("ESC closes the card first", not card.visible and ui.visible)
	# mouse: a click on the row, then on Copy (the card's own button rects)
	await _frames(3)
	var row_r := _hit_rect(ui._hits, "row", _row_index())
	_ok("the row was drawn with a hit rect", row_r.size.x > 0.0)
	if row_r.size.x > 0.0:
		_click(_to_screen(ui, row_r.get_center()))
		await _frames(3)
		_ok("a click on the row opens the card", card.visible)
		var copy_r := _card_rect(card, "copy")
		_ok("the card drew a Copy button", copy_r.size.x > 0.0)
		Clip.last = ""
		_click(_to_screen(ui, copy_r.get_center()))
		await _frames(1)
		_ok("a click on Copy copies and closes", Clip.last == card.text and not card.visible)
		_click(_to_screen(ui, row_r.get_center()))
		await _frames(3)
		_click(_to_screen(ui, _card_rect(card, "close").get_center()))
		await _frames(1)
		_ok("a click on Close closes it without copying", not card.visible)
	ui.close()
	game.settings_open = false
	await _frames(2)


func _phone_input() -> void:
	Touch.on = true
	Touch.last = true
	Ui.compact = true
	gs.using_pad = false
	game._open_settings()
	await _frames(4)
	ui._set_tab(3)
	ui.sel[3] = _row_index()
	ui._snap_scroll()
	ui.scroll = ui._scroll_to
	await _frames(4)
	var row_r := _hit_rect(ui._hits, "row", _row_index())
	_ok("phone: the row is on screen", row_r.size.x > 0.0, str(row_r))
	if row_r.size.x <= 0.0:
		ui.close()
		return
	await _tap(_to_screen(ui, row_r.get_center()))
	await _frames(3)
	var card = ui._bug
	_ok("phone: a tap on the row opens the card", card != null and card.visible)
	if card == null or not card.visible:
		ui.close()
		return
	var copy_r := _card_rect(card, "copy")
	var vp := root.get_visible_rect().size
	var on_screen := Rect2(Vector2.ZERO, vp).encloses(Rect2(_to_screen(ui, copy_r.position), copy_r.size))
	_ok("phone: Copy is on the screen", on_screen, "%s in %s" % [copy_r, vp])
	Clip.last = ""
	await _tap(_to_screen(ui, copy_r.get_center()))
	await _frames(1)
	_ok("phone: a tap on Copy copies and closes", Clip.last == card.text and not card.visible)
	await _tap(_to_screen(ui, row_r.get_center()))
	await _frames(3)
	_key(KEY_ESCAPE)          # the corner Back button sends Esc (scripts/touch_back.gd)
	await _frames(1)
	_ok("phone: Back closes the card, Settings stays", not card.visible and ui.visible)
	ui.close()
	game.settings_open = false
	await _frames(2)


func _hit_rect(hits: Array, kind: String, i: int) -> Rect2:
	for h in hits:
		if h[1] == kind and h[2] is Dictionary and int(h[2].get("i", -1)) == i:
			return h[0]
	return Rect2()


func _card_rect(card, kind: String) -> Rect2:
	for h in card._hits:
		if h[1] == kind:
			return h[0]
	return Rect2()


func _to_screen(c: CanvasItem, p: Vector2) -> Vector2:
	return c.get_global_transform_with_canvas() * p
