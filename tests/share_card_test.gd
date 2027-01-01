extends "res://tests/run_tests.gd"
## The payout receipt's Share (scripts/share_card.gd, share_ui.gd, payout_ui.gd), headless:
##  1. the card's words: heist, stars, loops, time, take; the crew's labels: "Player A" offline,
##     the chosen names online (a seat without one: "Player C")
##  2. the card renders at 1200 × 630 (offscreen) and its drawn text has the crew's names
##  3. real input through the viewport (root.push_input) on a real won receipt: S, gamepad X,
##     a click on the Share pill (desktop) and a tap on it (phone layout) open the sheet; the
##     picture is saved (a temp folder under `--no-save`), Copy link copies the demo link,
##     Esc / B / Back close the sheet and leave the receipt up
## Names are made up; no address anywhere. Never touches the save.
##   godot --headless --path . -s res://tests/share_card_test.gd -- --no-save

var prog
var pui
var won := {}


func _run_all() -> void:
	prog = game.prog
	prog.persist = false
	game.persist_save = false
	var touch0 := [Touch.on, Touch.last, Ui.compact]
	ShareUiPath.clear()
	await _frames(3)
	print("== a real win (L1 duo)")
	game.set_players(2)
	game.load_level(0)
	for plans in ref_plans(0, 2)["loops"]:
		game.start_turn()
		_play(plans)
	won = prog.last_payout.duplicate(true)
	_ok("the heist was won", String(won.get("result", "")) == "won", str(won.get("result")))
	game.state = game.State.TITLE
	print("== 1. the card's words")
	_words()
	print("== 2. render")
	await _render()
	print("== 3. real input, desktop")
	await _desktop()
	print("== 3b. real input, phone")
	await _phone()
	Touch.on = touch0[0]
	Touch.last = touch0[1]
	Ui.compact = touch0[2]
	game.net.active = false
	ShareUiPath.clear()
	print("ALL SHARE CARD TESTS PASSED" if failures == 0 else "%d SHARE CARD TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


## The temp folder `--no-save` pictures go to (emptied before and after).
class ShareUiPath:
	static func dir() -> String:
		return load("res://scripts/share_ui.gd").shares_dir()

	static func clear() -> void:
		var d := dir()
		if not d.begins_with(OS.get_temp_dir()) or not DirAccess.dir_exists_absolute(d):
			return      # (never anything but the temp folder)
		for f in DirAccess.get_files_at(d):
			if f.begins_with("echo_loop_") and f.ends_with(".png"):
				DirAccess.remove_absolute(d.path_join(f))

	static func count() -> int:
		return Array(DirAccess.get_files_at(dir())).filter(func(f): return String(f).ends_with(".png")).size() \
			if DirAccess.dir_exists_absolute(dir()) else 0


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


## A click (desktop) or a finger (a phone: the mouse button the engine makes of a touch;
## headless makes none, so it is sent as such): down, a frame, up.
func _click(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = down
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		_push(e)
		await process_frame


func _words() -> void:
	game.net.active = false
	var inf := ShareCard.info_from(game, won)
	_ok("offline: seat labels", ShareCard.crew_labels(inf) == ["Player A", "Player B"], str(ShareCard.crew_labels(inf)))
	_ok("the heist's name without its number", String(inf["title"]) == String(won["level"]).get_slice(". ", 1), inf["title"])
	_ok("stars, loops, take", int(inf["stars"]) == int(won.get("stars", 0)) and int(inf["loops"]) == int(won["loops"])
		and String(inf["take"]) == Progression.money(int(won["p"]["net"])))
	_ok("time as m:ss", ShareCard.time_text(6125) == "1:42" and ShareCard.time_text(0) == "0:00")
	_ok("the crew's colours are the seat colours", inf["crew"][1]["color"] == Gfx.PLAYER["B"])
	var net = game.net
	net.active = true
	net.seat_peer = [1, 7, 8, 0, 0, 0]
	net.seat_name = ["Pipkin", "Mossbeard", "Player C", "", "", ""]
	game.players = ["A", "B", "C"]
	var on := ShareCard.info_from(game, won)
	_ok("online: the chosen names, a seat without one says Player C", ShareCard.crew_labels(on) == ["Pipkin", "Mossbeard", "Player C"],
		str(ShareCard.crew_labels(on)))
	net.active = false
	net.seat_peer = [0, 0, 0, 0, 0, 0]
	net.seat_name = ["", "", "", "", "", ""]
	game.players = ["A", "B"]


func _render() -> void:
	var net = game.net
	net.active = true
	net.seat_peer = [1, 7, 0, 0, 0, 0]
	net.seat_name = ["Pipkin", "Mossbeard", "", "", "", ""]
	var inf := ShareCard.info_from(game, won)
	net.active = false
	net.seat_peer = [0, 0, 0, 0, 0, 0]
	net.seat_name = ["", "", "", "", "", ""]
	ShareCard.last_drawn = PackedStringArray()
	var img: Image = await ShareCard.render(root, inf)
	_ok("the card is 1200 x 630", img != null and img.get_size() == Vector2i(1200, 630), str(img.get_size() if img else null))
	var d := ShareCard.last_drawn
	_ok("the card drew its text", not d.is_empty())
	if not d.is_empty():
		_ok("…the crew's names", "Pipkin" in d and "Mossbeard" in d, str(d))
		_ok("…the heist's name and the demo link", String(inf["title"]) in d and ShareCard.LINK_SHORT in d)
		_ok("…loops, time and take", "LOOPS" in d and "TIME" in d and String(inf["take"]) in d)
	var png := img.save_png_to_buffer()
	_ok("it saves as a PNG", png.size() > 1000 and png.slice(1, 4).get_string_from_ascii() == "PNG")


func _show_won() -> void:
	prog.last_payout = won.duplicate(true)
	pui = prog.payout_ui
	pui.show_receipt()
	pui._t0 = Gfx.now() - 3.0          # (past the win card's moment and the 0.4 s input guard)
	await _frames(4)


func _sheet():
	return pui._share


func _pill(key: String) -> Rect2:
	for h in pui._keys:
		if String(h[1]) == key:
			return h[0]
	return Rect2()


func _btn(sh, what: String) -> Rect2:
	for h in sh._hits:
		if h[1] == what:
			return h[0]
	return Rect2()


func _screen(c: CanvasItem, p: Vector2) -> Vector2:
	return c.get_global_transform_with_canvas() * p


func _wait_picture(sh) -> void:
	for i in 30:
		if sh.image != null:
			return
		await process_frame


func _desktop() -> void:
	Touch.on = false
	Touch.last = false
	Ui.compact = false
	var gs := GameSettings.inst()
	gs.using_pad = false
	await _show_won()
	_ok("the won receipt is up", pui.visible)
	_ok("its footer offers Share (S)", _pill("S").size.x > 0.0, str(pui._keys))
	var before := ShareUiPath.count()
	_key(KEY_S)
	await _frames(1)
	var sh = _sheet()
	_ok("S opens the Share sheet", sh != null and sh.visible)
	if sh == null:
		return
	await _wait_picture(sh)
	_ok("the picture is drawn (1200 x 630)", sh.image != null and sh.image.get_size() == Vector2i(1200, 630))
	_ok("desktop: it is saved at once", sh.saved_path != "" and FileAccess.file_exists(sh.saved_path) and ShareUiPath.count() == before + 1,
		sh.saved_path)
	_ok("…in the temp folder under --no-save, never the game's data", String(sh.saved_path).begins_with(OS.get_temp_dir()))
	_ok("…named after the heist", String(sh.saved_path).get_file().begins_with("echo_loop_"))
	Clip.last = ""
	_key(KEY_C)
	await _frames(1)
	_ok("C copies the demo link", Clip.last == ShareCard.LINK and sh._toast == "Link copied", sh._toast)
	_key(KEY_ENTER)
	await _frames(1)
	_ok("ENTER: Open folder (said, not opened in a test)", sh._toast == "Opened the shares folder" and sh.visible, sh._toast)
	_key(KEY_ESCAPE)
	await _frames(1)
	_ok("ESC closes the sheet, the receipt stays", not sh.visible and pui.visible)
	# gamepad: X opens, B closes
	gs.using_pad = true
	await _frames(2)
	_pad(JOY_BUTTON_X)
	await _frames(1)
	_ok("gamepad X opens the sheet", sh.visible)
	await _wait_picture(sh)
	Clip.last = ""
	_pad(JOY_BUTTON_X)
	await _frames(1)
	_ok("gamepad X in the sheet copies the link", Clip.last == ShareCard.LINK)
	_pad(JOY_BUTTON_B)
	await _frames(1)
	_ok("gamepad B closes the sheet, the receipt stays", not sh.visible and pui.visible)
	gs.using_pad = false
	await _frames(3)
	# mouse: the Share pill, then the sheet's own Close
	var pr := _pill("S")
	_ok("the Share pill was drawn", pr.size.x > 0.0)
	if pr.size.x > 0.0:
		await _click(_screen(pui, pr.get_center()))
		await _frames(2)
		_ok("a click on Share opens the sheet (not the hideout)", sh.visible and pui.visible)
		await _wait_picture(sh)
		await _frames(2)
		Clip.last = ""
		await _click(_screen(pui, _btn(sh, "link").get_center()))
		_ok("a click on Copy link copies it", Clip.last == ShareCard.LINK)
		await _click(_screen(pui, _btn(sh, "close").get_center()))
		_ok("a click on Close closes the sheet", not sh.visible and pui.visible)
	pui.visible = false
	await _frames(2)


func _phone() -> void:
	Touch.on = true
	Touch.last = true
	Ui.compact = true
	await _show_won()
	await _frames(4)
	var pr := _pill("S")
	_ok("phone: the receipt shows a Share pill", pr.size.x > 0.0, str(pui._keys))
	if pr.size.x <= 0.0:
		pui.visible = false
		return
	await _click(_screen(pui, pr.get_center()))
	await _frames(2)
	var sh = _sheet()
	_ok("phone: a tap on Share opens the sheet", sh != null and sh.visible and pui.visible)
	if sh == null or not sh.visible:
		pui.visible = false
		return
	await _wait_picture(sh)
	await _frames(3)
	var vp := root.get_visible_rect().size
	var all_on := true
	for h in sh._hits:
		if h[1] in ["card", "picture"]:
			continue
		var b: Rect2 = h[0]
		if not Rect2(Vector2.ZERO, vp).encloses(Rect2(_screen(pui, b.position), b.size)) or b.size.y < 40.0:
			all_on = false
	_ok("phone: every button on screen, 40 px tall or more", all_on)
	Clip.last = ""
	await _click(_screen(pui, _btn(sh, "link").get_center()))
	_ok("phone: a tap on Copy link copies it", Clip.last == ShareCard.LINK)
	_key(KEY_ESCAPE)          # the corner Back button sends Esc (scripts/touch_back.gd)
	await _frames(1)
	_ok("phone: Back closes the sheet, the receipt stays", not sh.visible and pui.visible)
	pui.visible = false
	await _frames(2)
