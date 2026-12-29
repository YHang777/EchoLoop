extends Control
## "Play online": room codes over Epic Online Services (no port forwarding), with Direct IP
## (LAN / advanced) one level down. Drawn in code with the Ui design system like the
## Settings menu; opened from the title (game.gd), it takes input while game.settings_open.
##
## Pages: MENU (Host a room / Join with code / Direct IP) -> HOST (the big code, Copy room
## code: only the code goes on the clipboard, Open crew lobby) / JOIN (6-character code box) / DIRECT (Host by IP / Join by IP).
## Keyboard: W / S or arrows select, ENTER use, ESC back; typing, BACKSPACE and Ctrl+V in
## the code box. Gamepad: D-pad, A use, B back; in the code box D-pad ↑↓ spins the
## character, ←→ moves, X deletes, Y pastes. Mouse: hover and click.
## Without the EOS plugin or credentials (RoomCode.available() false) the room options are
## greyed out with the reason, and Direct IP works as before.
## In the browser (web demo) the rooms run over WebRTC instead (scripts/webrtc_transport.gd,
## docs/WEB_ONLINE.md): the same codes and pages, no Direct IP (a browser has no UDP).
## On desktop, "Room code (browser friends)" (page BROWSER) opens the same WebRTC rooms, so a
## desktop crew can play with friends in the browser demo (cross-play: the sim is bit-identical
## on both, scripts/dmath.gd). Needs the webrtc-native GDExtension (addons/webrtc_native).
## Page NAME: the name the crew sees (lobby, nameplates, feed, results), saved in settings.cfg.
## Asked once before the first Host / Join (room code or Direct IP); the name pill at the
## panel's top right (or N) changes it later. A phone types it in the browser's own text box;
## TAB, a gamepad's Y or a phone's Random pill deals a random cute name.

enum Page { MENU, HOST, JOIN, DIRECT, BROWSER, NAME }
const NAME_IDEAS := ["Pip", "Bean", "Mochi", "Waffle", "Nugget", "Biscuit", "Pebble", "Noodle", "Dumpling",
	"Sprout", "Toffee", "Puddle", "Bubbles", "Pickle", "Sesame", "Jellybean", "Muffin", "Button"]
const HIT_NAME := -2             # _hits index: the name pill

# (vars: a phone's compact canvas lays the page out to its own size, _fit_phone)
var W := 1152.0
var H := 648.0
const PANEL_W := 520.0
const PANEL_H := 476.0           # menu / host / direct: room for 3 cards and a PAD under the last
const PANEL_H_JOIN := 352.0
var PAD := 40.0
const CARD_H := 76.0
const CARD_GAP := 16.0
const CARD_H_SM := 66.0          # the desktop menu's 4 cards
const CARD_GAP_SM := 10.0

var game
var page := Page.MENU
var sel := 0
var busy := false
var status := ""                 # progress line ("Connecting to Epic…")
var error := ""                  # last failure, in plain words
var room := ""                   # HOST: our code once the room is ready
var entry := ""                  # JOIN: the code typed so far (normalized)
var cursor := 0                  # JOIN: gamepad cursor
var _eos: Node = null            # scripts/eos_transport.gd, made on first use
var _rtc: Node = null            # scripts/webrtc_transport.gd (browser rooms), made on first use
static var force_rtc := false    # tests: use the WebRTC rooms on desktop (needs webrtc-native)
var rtc_rooms := false           # desktop: this host / join goes over WebRTC (browser friends)
const WebRTCT := preload("res://scripts/webrtc_transport.gd")
var _joining := false            # a room join is in flight / connecting (net failures come back here)
var _t0 := 0.0
var _toast := ""
var _toast_t := -10.0
var _toast_col := Gfx.GOOD
var _hits: Array = []            # [Rect2, index]
var _foot: Array = []            # the footer's hints as drawn: a tap or click on one is its key ("Back" = Esc)
var _press := [-10.0, -1]        # [Gfx.now(), card index] of the last press: the card squishes
var _deny_at := -10.0            # a locked card pressed: it shakes its head
var _typed := [-10.0, 0]         # JOIN: [when the code last grew, its length then]: the new letter pops
var _err_seen := ""
var _room_seen := ""
var _room_at := -10.0            # HOST: the room code came up (its ticket slides out)
var _err_at := -10.0             # JOIN: a refused code: the slots shake once
var _on_close := Callable()
var name_entry := ""             # NAME: the name typed so far
var _name_back := Page.MENU      # NAME: the page to go back to
var _name_then := -1             # NAME: the card to use once a name is saved (Host / Join), or -1
var _name_rtc := false           # (rtc_rooms when the name was asked: _go(MENU) clears it)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	Gfx.keep_centered(self)


func open(on_close := Callable(), p := Page.MENU) -> void:
	_on_close = on_close
	visible = true
	_t0 = Gfx.now()
	_go(p)


func close() -> void:
	visible = false
	var cb := _on_close
	_on_close = Callable()
	if cb.is_valid():
		cb.call()


func _go(p: int) -> void:
	page = p
	if p == Page.MENU:
		rtc_rooms = false
	sel = 2 if p == Page.MENU and not rooms_on() and not use_rtc() else 0     # focus what works
	error = ""
	status = ""
	if p == Page.JOIN:
		entry = ""
		cursor = 0
		_auto_paste()
	queue_redraw()


# ---------------------------------------------------------------- clipboard auto-paste

var _clip_wait := -10.0          # web: when the page's async clipboard read was asked for


## The Join page looks at the clipboard once: a room code there (a friend's "Copy room code")
## fills the box by itself. On the web the browser reads it asynchronously (it may ask the
## player once to allow it); a refusal simply leaves the box empty. Only where the browser has a
## clipboard-read permission (Chrome, Edge): Firefox and Safari have none and pop a "Paste"
## bubble at every read instead, which an unasked read shouldn't do (there the player pastes
## or types the code). The query fails there, and the read is skipped.
func _auto_paste() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__echoClip = null; try { navigator.permissions.query({ name: 'clipboard-read' })" +
			".then((p) => { if (p.state === 'denied') throw 0; return navigator.clipboard.readText(); })" +
			".then((t) => { window.__echoClip = t || ''; }, () => { window.__echoClip = ''; }); } catch (e) { window.__echoClip = ''; }", true)
		_clip_wait = Gfx.now()
	elif DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD) and DisplayServer.get_name() != "headless":
		take_clipboard(DisplayServer.clipboard_get())


## Fills the empty code box from clipboard text that clearly is a room code (ABC-DEF, or six
## code characters with a digit: not just any six-letter word). True when it did.
func take_clipboard(text: String) -> bool:
	if page != Page.JOIN or entry != "" or busy:
		return false
	var t := text.strip_edges().to_upper()
	var rx := RegEx.create_from_string("^[A-Z0-9]{3}-[A-Z0-9]{3}$|^(?=[A-Z]*[0-9])[A-Z0-9]{6}$")
	if rx.search(t) == null:
		return false
	var code := RoomCode.normalize(t)
	if code.length() != RoomCode.LEN:
		return false
	entry = code
	cursor = RoomCode.LEN - 1
	error = ""
	_flash("Pasted the room code from your clipboard")
	return true


# ---------------------------------------------------------------- the player's name

## The saved name, or "" before the player chose one.
static func saved_name() -> String:
	return GameSettings.inst().player_name


## Opens the name page; then_card: the Host / Join card to use once a name is saved.
func _ask_name(then_card := -1) -> void:
	_name_back = page
	_name_then = then_card
	_name_rtc = rtc_rooms
	name_entry = saved_name()
	page = Page.NAME
	error = ""
	status = ""
	_t0 = Gfx.now() - Ui.MED
	if Touch.on:
		_touch_name.call_deferred()


func _save_name() -> void:
	var n := Net.clean_name(name_entry)
	if n == "":
		error = "Type a name first (up to %d letters)." % Net.MAX_NAME
		return
	var gs := GameSettings.inst()
	gs.player_name = n
	gs.save_file()
	game.net.my_name = n
	game._play_ui("lever", -14.0, 1.6)
	var then := _name_then
	_name_then = -1
	_go(_name_back)
	rtc_rooms = _name_rtc
	_flash("Your crew will see you as %s" % n)
	if then >= 0:
		_activate(then)


func _cancel_name() -> void:
	_name_then = -1
	_go(_name_back)
	rtc_rooms = _name_rtc


func _random_name() -> void:
	var pick: String = NAME_IDEAS[randi() % NAME_IDEAS.size()]
	if pick == name_entry and NAME_IDEAS.size() > 1:
		pick = NAME_IDEAS[(NAME_IDEAS.find(pick) + 1) % NAME_IDEAS.size()]
	name_entry = pick
	error = ""


## A phone: the browser's own text box (its on-screen keyboard) types the name.
func _touch_name() -> void:
	if not OS.has_feature("web") or page != Page.NAME:
		return
	var v = JavaScriptBridge.eval("window.prompt('Your name (shown to your crew)', %s) || ''" % JSON.stringify(name_entry), true)
	var got := Net.clean_name(String(v) if v != null else "")
	if got != "":
		name_entry = got
		_save_name()


func _name_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		var kc: int = event.physical_keycode
		if kc == KEY_V and (event.ctrl_pressed or event.meta_pressed):
			if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
				name_entry = Net.clean_name(name_entry + DisplayServer.clipboard_get())
		elif kc == KEY_BACKSPACE:
			name_entry = name_entry.left(-1)
			error = ""
		elif kc in [KEY_ENTER, KEY_KP_ENTER]:
			_save_name()
		elif kc == KEY_ESCAPE:
			_cancel_name()
		elif kc == KEY_TAB and not event.echo:
			_random_name()
		elif event.unicode >= 32 and name_entry.length() < Net.MAX_NAME:
			var ch := char(event.unicode)
			if Net.clean_name("a" + ch + "a").length() == 3 and not (ch == " " and (name_entry == "" or name_entry.ends_with(" "))):
				name_entry += ch     # (cleaned again on save: no invisible or control characters)
			error = ""
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_A, JOY_BUTTON_START:
				_save_name()
			JOY_BUTTON_B:
				_cancel_name()
			JOY_BUTTON_Y:
				_random_name()
			JOY_BUTTON_X:
				name_entry = name_entry.left(-1)


func _process(_d: float) -> void:
	if visible:
		queue_redraw()
	if _clip_wait > 0.0 and OS.has_feature("web"):
		var v = JavaScriptBridge.eval("window.__echoClip", true)
		if v != null:
			_clip_wait = -10.0
			if visible:
				take_clipboard(String(v))
		elif Gfx.now() - _clip_wait > 20.0:
			_clip_wait = -10.0      # (the browser never answered: no paste)


func _eos_node() -> Node:
	if _eos == null:
		_eos = load("res://scripts/eos_transport.gd").new()
		_eos.name = "EosTransport"
		add_child(_eos)
		_eos.status.connect(func(s: String) -> void: status = s)
	return _eos


## Rooms over WebRTC (the browser) instead of Epic Online Services.
static func use_rtc() -> bool:
	return OS.has_feature("web") or force_rtc


static func rooms_on() -> bool:
	return WebRTCT.available() if use_rtc() else RoomCode.available()


static func rooms_reason() -> String:
	return WebRTCT.unavailable_reason() if use_rtc() else RoomCode.unavailable_reason()


## This page's rooms run over WebRTC: always in the browser, on desktop for browser friends.
func _rtc_on() -> bool:
	return use_rtc() or rtc_rooms


## The room transport in use: the WebRTC one in the browser (or for browser friends), else EOS.
func _room_node() -> Node:
	if not _rtc_on():
		return _eos_node()
	if _rtc == null:
		_rtc = WebRTCT.new()
		_rtc.name = "WebRTCTransport"
		add_child(_rtc)
		_rtc.status.connect(func(s: String) -> void: status = s)
	return _rtc


# ---------------------------------------------------------------- actions

## The rows of the current page: [label, detail, enabled].
func _items() -> Array:
	var on := rooms_on()
	match page:
		Page.MENU:
			var why := rooms_reason() if use_rtc() else "Needs Epic Online Services (not in this build)"
			var rows := [["Host a room", "Get a short code to send to your friends" if on else why, on],
				["Join with code", "Type the code a friend sent you" if on else why, on]]
			if not use_rtc():
				rows.append(["Direct IP", "Same network (LAN), or over the internet by IP", true])
				rows.append(["Room code (browser friends)", "Play with friends in the free browser demo", true])
			return rows
		Page.BROWSER:
			var b_on := WebRTCT.available()
			var b_why := WebRTCT.unavailable_reason()
			return [["Host a room", "Friends in the browser join with your code" if b_on else b_why, b_on],
				["Join with code", "Type the code a browser friend sent you" if b_on else b_why, b_on]]
		Page.HOST:
			if room != "":
				return [["Open the crew lobby", "Friends appear here as they join", true],
					["Copy room code", "Puts only the code on your clipboard, ready to paste", true]]
			if error != "":
				return [["Try again", "", true]]
			return []
		Page.DIRECT:
			return [["Host by IP", "Friends type in your address to join", true],
				["Join by IP", "Type the host's IP address", true]]
	return []


func _activate(i: int) -> void:
	var items := _items()
	if i >= 0 and i < items.size():
		if items[i][2] and not busy:
			_press = [Gfx.now(), i]
		elif not items[i][2]:
			_deny_at = Gfx.now()
	if i < 0 or i >= items.size() or not items[i][2] or busy:
		if i >= 0 and i < items.size() and not items[i][2]:
			if page == Page.BROWSER:
				_flash(WebRTCT.unavailable_reason(), Gfx.GOLD)
			else:
				_flash(rooms_reason() if use_rtc() else "Room codes need Epic Online Services in this build. Use Direct IP.", Gfx.GOLD)
		return
	if ((page == Page.MENU or page == Page.BROWSER) and i <= 1 or page == Page.DIRECT) and saved_name() == "":
		_ask_name(i)       # the first room or direct IP game: the crew should see a name, not "Player B"
		return
	game._play_ui("lever", -14.0, 1.6)
	match page:
		Page.MENU:
			match i:
				0: _host_room()
				1: _go(Page.JOIN)
				2: _go(Page.DIRECT)
				3: _go(Page.BROWSER)
		Page.BROWSER:
			rtc_rooms = true
			if i == 0:
				_host_room()
			else:
				_go(Page.JOIN)
		Page.HOST:
			if room != "":
				if i == 0:
					close()
				else:
					_copy_invite()
			elif i == 0:
				_host_room()
			else:
				_back()
		Page.DIRECT:
			close()
			if i == 0:
				game._host()
			else:
				game.typing_ip = true
				game.lobby_msg = ""
				game.state = game.State.LOBBY


## What Copy puts on the clipboard: only the code (a friend's Join page pastes it by itself).
static func invite_text(code: String) -> String:
	return RoomCode.pretty(code)


func _back() -> void:
	if busy:
		return
	match page:
		Page.MENU:
			close()
		Page.HOST:
			if room != "":
				close()           # the room stays open: the crew lobby is behind this
			else:
				_go(Page.BROWSER if rtc_rooms and not use_rtc() else Page.MENU)
		Page.JOIN:
			_go(Page.BROWSER if rtc_rooms and not use_rtc() else Page.MENU)
		Page.NAME:
			_cancel_name()
		_:
			_go(Page.MENU)


func _host_room() -> void:
	_go(Page.HOST)
	room = ""
	busy = true
	game.net.leave()
	var tr := _room_node()
	var r: Dictionary = await tr.host_room(game.net.my_name)
	busy = false
	if r["err"] != "":
		error = r["err"]
		status = ""
		return
	var e: String = game.net.host_with(r["peer"], "webrtc" if _rtc_on() else "eos", tr.close_room)
	if e != "":
		tr.close_room()
		error = e
		return
	room = r["code"]
	status = "Room ready"
	game.players = ["A"]
	game.lobby_msg = ""
	game.state = game.State.LOBBY      # the crew lobby is behind this page: friends show up there
	sel = 0


func _join_room() -> void:
	if entry.length() != RoomCode.LEN or busy:
		if not busy:
			error = "A room code has %d characters." % RoomCode.LEN
		return
	error = ""
	busy = true
	game.net.leave()
	var tr := _room_node()
	var r: Dictionary = await tr.join_room(entry, game.net.my_name)
	busy = false
	if r["err"] != "":
		error = r["err"]
		status = ""
		return
	var e: String = game.net.join_with(r["peer"], "webrtc" if _rtc_on() else "eos", tr.close_room)
	if e != "":
		tr.close_room()
		error = e
		return
	_joining = true
	game.lobby_msg = "Connecting to room %s…" % RoomCode.pretty(entry)
	game.typing_ip = false
	game.state = game.State.LOBBY
	close()


## game._on_net_failed asks first: a failed room join comes back to the code box with the
## reason (instead of the IP box). True = handled here.
func take_failure(reason: String) -> bool:
	if not _joining:
		return false
	_joining = false
	game.state = game.State.TITLE
	game.settings_open = true
	open(func() -> void: game.settings_open = false, Page.JOIN)
	error = _rtc.failed_reason if _rtc != null and _rtc_on() and _rtc.failed_reason != "" else reason
	if _rtc != null:
		_rtc.failed_reason = ""
	return true


## Net welcomed us into a seat: room joins no longer come back here.
func joined() -> void:
	_joining = false


func _copy_invite() -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(invite_text(room))
		_flash("Room code copied")
	else:
		_flash("Tell your friends: " + RoomCode.pretty(room))


func _flash(s: String, col := Gfx.GOOD) -> void:
	_toast = s
	_toast_t = Gfx.now()
	_toast_col = col


func _paste() -> void:
	paste_text(DisplayServer.clipboard_get() if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD) else "")


func paste_text(text: String) -> void:
	var got := RoomCode.from_text(text)
	if got == "":
		error = "No room code on the clipboard."
		return
	entry = got
	cursor = mini(entry.length(), RoomCode.LEN - 1)
	error = ""


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if not visible:
		return
	get_viewport().set_input_as_handled()
	if event is InputEventMouseMotion:
		for h in _hits:
			if h[0].has_point(_local(event.position)):
				if sel != h[1]:
					game._play_ui("ui_hover")
				sel = h[1]
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var fk := Ui.hint_key_at(_foot, _local(event.position))
		if fk > 0:
			Ui.send_key(fk)       # the footer's hints: "Back" is Esc (back a page, or closed from the title)
			return
		for h in _hits:
			if h[0].has_point(_local(event.position)):
				if h[1] == HIT_NAME:
					game._play_ui("lever", -14.0, 1.6)
					if page == Page.NAME:
						_touch_name()
					else:
						_ask_name()
					return
				sel = h[1]
				if page == Page.JOIN and Touch.on and entry.length() < RoomCode.LEN and not busy:
					_touch_type()       # a phone: the on-screen keyboard types the code
				elif page == Page.JOIN:
					_join_room()
				else:
					_activate(h[1])
				return
		return
	if page == Page.JOIN:
		_join_input(event)
		return
	if page == Page.NAME:
		_name_input(event)
		return
	var n := _items().size()
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_W, KEY_UP:
				_step_sel(-1, n)
			KEY_S, KEY_DOWN, KEY_TAB:
				_step_sel(1, n)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E:
				if sel == SEL_NAME:
					_ask_name()
				else:
					_activate(sel)
			KEY_ESCAPE, KEY_BACKSPACE:
				_back()
			KEY_C:
				if event.ctrl_pressed and room != "":
					_copy_invite()
			KEY_N:
				if _name_pill_on():
					_ask_name()
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_UP:
				_step_sel(-1, n)
			JOY_BUTTON_DPAD_DOWN:
				_step_sel(1, n)
			JOY_BUTTON_A, JOY_BUTTON_START:
				if sel == SEL_NAME:
					_ask_name()
				else:
					_activate(sel)
			JOY_BUTTON_B:
				_back()
			JOY_BUTTON_Y:
				if _name_pill_on():
					_ask_name()


## A phone or tablet has no keys: the browser's own text box (its on-screen keyboard)
## types the room code, which then joins straight away when it is complete.
func _touch_type() -> void:
	if not OS.has_feature("web"):
		return
	var v = JavaScriptBridge.eval("window.prompt('Room code (6 letters or numbers)', %s) || ''" % JSON.stringify(RoomCode.pretty(entry)), true)
	var code := RoomCode.normalize(String(v) if v != null else "")
	if code == "":
		return
	entry = code.left(RoomCode.LEN)
	cursor = mini(entry.length(), RoomCode.LEN - 1)
	error = ""
	if entry.length() == RoomCode.LEN:
		_join_room()


func _join_input(event: InputEvent) -> void:
	if busy:
		if (event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE) or \
				(event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
			pass      # an EOS request can't be cancelled midway; it ends with a result or a timeout
		return
	if event is InputEventKey and event.pressed:
		var kc: int = event.physical_keycode
		if kc == KEY_V and (event.ctrl_pressed or event.meta_pressed):
			_paste()
		elif kc == KEY_BACKSPACE:
			entry = entry.left(-1)
			cursor = entry.length()
			error = ""
		elif kc in [KEY_ENTER, KEY_KP_ENTER]:
			_join_room()
		elif kc == KEY_ESCAPE:
			_back()
		elif event.unicode > 0 and entry.length() < RoomCode.LEN:
			var add := RoomCode.normalize(char(event.unicode))
			if add != "":
				entry += add
				cursor = mini(entry.length(), RoomCode.LEN - 1)
				error = ""
	elif event is InputEventJoypadButton and event.pressed:
		var A := RoomCode.ALPHABET
		match event.button_index:
			JOY_BUTTON_A, JOY_BUTTON_START:
				_join_room()
			JOY_BUTTON_B:
				_back()
			JOY_BUTTON_Y:
				_paste()
			JOY_BUTTON_X:
				entry = entry.left(-1)
				cursor = entry.length()
			JOY_BUTTON_DPAD_LEFT:
				cursor = maxi(cursor - 1, 0)
			JOY_BUTTON_DPAD_RIGHT:
				if cursor < entry.length():
					cursor = mini(cursor + 1, RoomCode.LEN - 1)
			JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
				var d := 1 if event.button_index == JOY_BUTTON_DPAD_UP else -1
				if cursor >= entry.length():
					entry += A[0] if d > 0 else A[A.length() - 1]
				else:
					var i := A.find(entry[cursor])
					entry = entry.left(cursor) + A[posmod(i + d, A.length())] + entry.substr(cursor + 1)
				error = ""
		game._play_ui("lever", -14.0, 1.6)


func _local(p: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * p


# ---------------------------------------------------------------- drawing

## A phone (Ui.compact): the page fills the small screen, the cards in two columns.
func _fit_phone() -> void:
	if Ui.compact:
		W = size.x
		H = size.y
		PAD = 24.0


func _draw() -> void:
	_fit_phone()
	_hits.clear()
	var a := Ui.ease_out((Gfx.now() - _t0) / Ui.MED)
	Ui.backdrop(self, Gfx.bleed(self, Rect2(0, 0, W, H)))
	var r := panel_rect()
	r.position.y += (1.0 - a) * 10.0
	Ui.panel(self, r, 1, a, Gfx.GOLD)
	var eyebrow := "Play online"
	var title: String = ["Play online", "Host a room", "Join with code", "Direct IP", "Browser friends", "Your name"][page]
	if page == Page.MENU:
		eyebrow = "Online"
	elif page == Page.DIRECT:
		eyebrow = "Play online"
	Ui.header(self, r.position + Vector2(PAD, 40 if Ui.compact else 44), eyebrow.to_upper(), title, a)
	var y := r.position.y + (84.0 if Ui.compact else 112.0)
	match page:
		Page.MENU:
			y = _draw_note(r, y, a)
			_draw_items(r, y, a)
		Page.HOST:
			_draw_host(r, y, a)
		Page.JOIN:
			_draw_join(r, y, a)
		Page.DIRECT:
			y = _draw_text(r, y, "Same network (LAN) works straight away. Over the internet the host's UDP port %d must be open (Echo Loop asks the router automatically)." % Net.PORT, Gfx.TEXT_DIM, a)
			_draw_items(r, y + Ui.S4, a)
		Page.BROWSER:
			y = _draw_text(r, y, "Room codes over WebRTC, the same as in the free browser demo. Your friends open the demo page and join with your code.", Gfx.TEXT_DIM, a)
			_draw_items(r, y + Ui.S4, a)
		Page.NAME:
			_draw_name(r, y, a)
	if _name_pill_on():
		_draw_name_pill(r, a)
	_draw_footer(a)
	if _toast != "":
		Ui.toast(self, Vector2(W / 2.0, H - 84.0 if Ui.compact else panel_rect().end.y + 19 + Ui.S3), _toast, _toast_col, Gfx.now() - _toast_t, 2.4)


## The page's panel, centred above the footer (the join page is shorter: no empty half).
func panel_rect() -> Rect2:
	if Ui.compact:
		return Rect2(12, 8, W - 24, H - 16 - 52)
	var h := PANEL_H_JOIN if page == Page.JOIN or page == Page.NAME or (page == Page.HOST and room == "") else PANEL_H
	if _compact():
		h += 4 * (CARD_H_SM + CARD_GAP_SM) - CARD_GAP_SM - (3 * (CARD_H + CARD_GAP) - CARD_GAP)
	return Rect2((W - PANEL_W) / 2.0, 92.0 + (PANEL_H - h) / 2.0, PANEL_W, h)


## The "unavailable in this build" note on the first page. Returns the y below it.
func _draw_note(r: Rect2, y: float, a: float) -> float:
	var why := rooms_reason()
	if why == "" and use_rtc():
		return _draw_text(r, y, "Room codes connect browsers directly (WebRTC). No account and no router setup needed. Your crew plays the free demo jobs.", Gfx.TEXT_DIM, a) + Ui.S4
	if why == "":
		return _draw_text(r, y, "Room codes connect through Epic Online Services. No Epic account and no router setup needed.", Gfx.TEXT_DIM, a) + Ui.S4
	return _draw_text(r, y, why, Gfx.GOLD, a) + Ui.S4


## Wrapped body text across the panel. Returns the y below it.
func _draw_text(r: Rect2, y: float, s: String, col: Color, a: float, size := Ui.T_BODY) -> float:
	var w := r.size.x - PAD * 2.0
	var lines := Gfx.font().get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, w, size).y
	draw_multiline_string(Gfx.font(), Vector2(r.position.x + PAD, y + size), s, HORIZONTAL_ALIGNMENT_LEFT, w, size, -1,
		Color(col, col.a * a))
	return y + lines + Ui.S2


## The desktop menu has 4 cards: a little shorter, so the panel still fits above the footer.
func _compact() -> bool:
	return page == Page.MENU and not use_rtc()


func _draw_items(r: Rect2, y: float, a: float) -> void:
	var items := _items()
	var ch := CARD_H_SM if _compact() else CARD_H
	var cg := CARD_GAP_SM if _compact() else CARD_GAP
	if Ui.compact:
		ch = 64.0
		cg = 10.0
	for i in items.size():
		var it: Array = items[i]
		var cr := Rect2(r.position.x + PAD, y + i * (ch + cg), r.size.x - PAD * 2.0, ch)
		if Ui.compact:      # a phone: two columns of cards
			var cw := (r.size.x - PAD * 2.0 - cg) / 2.0
			cr = Rect2(r.position.x + PAD + (i % 2) * (cw + cg), y + (i / 2) * (ch + cg), cw, ch)
		if it[1] == "" and not Ui.compact:
			cr.size.y = 52.0
			cr.position.y = y + i * (52.0 + CARD_GAP)
		var on: bool = i == sel and not busy
		var k := Ui.glide("online_card_%d_%d" % [page, i], (1.0 if it[2] else 0.4) if on else 0.0)     # a locked card: a faint ring only
		# a press squishes the card; a locked one shakes its head (Reduce motion: neither)
		var ps: float = Gfx.now() - float(_press[0]) if int(_press[1]) == i else 99.0
		var shake := 0.0
		var ds := Gfx.now() - _deny_at
		if on and not it[2] and ds < 0.36 and not Ui.calm_motion:
			shake = sin(ds * 52.0) * 6.0 * (1.0 - ds / 0.36)
		var did := Ui.scale_at(self, cr.get_center(), Ui.press_k(ps), Vector2(shake, 0))
		var lr := Ui.card(self, cr, k, Gfx.GOLD, a, Ui.R_LG, not it[2])
		_hits.append([cr, i])
		var tc := Color(Gfx.TEXT if it[2] else Gfx.TEXT_DIM, a * (1.0 if it[2] else 0.55))
		var ty := lr.position.y + (30.0 if it[1] != "" else 32.0) - (4.0 if _compact() else 0.0)
		# (a narrow card: shorter words, then an ellipsis as the last resort, never clipped mid-letter)
		var t0 := String(it[0])
		var s0 := String(it[1])
		var narrow := Ui.compact and lr.size.x < 320.0
		if narrow:
			t0 = SHORT.get(t0, t0)
			s0 = SHORT.get(s0, s0)
		var tsz := 17 if narrow else 20
		var ssz := Ui.T_BODY - (1 if narrow else 0)
		draw_string(Gfx.bold(), Vector2(lr.position.x + Ui.S5, ty), Ui.fit(Gfx.bold(), t0, tsz, lr.size.x - Ui.S5 * 2 - 24),
			HORIZONTAL_ALIGNMENT_LEFT, -1, tsz, tc)
		if s0 != "":
			draw_string(Gfx.font(), Vector2(lr.position.x + Ui.S5, ty + 24),
				Ui.fit(Gfx.font(), s0, ssz, lr.size.x - Ui.S5 * 2 - 24), HORIZONTAL_ALIGNMENT_LEFT,
				-1, ssz, Color(Gfx.TEXT_DIM, a * (1.0 if it[2] else 0.6)))
		if it[2] and String(it[0]).begins_with("Copy"):     # an in-place action: a copy glyph, not a chevron
			var cc := Vector2(lr.end.x - Ui.S5 - 4, lr.get_center().y)
			var gc := Color(Gfx.TEXT_DIM, a * (0.5 + 0.5 * k))
			Ui.rrect(self, Rect2(cc + Vector2(-7, -8), Vector2(10, 12)), Color(0, 0, 0, 0), 2.5, gc, 1.4)
			Ui.rrect(self, Rect2(cc + Vector2(-3, -4), Vector2(10, 12)), Color(Ui.INK_2, a), 2.5, gc, 1.4)
		elif it[2]:
			Ui.chevron(self, Vector2(lr.end.x - Ui.S5, lr.get_center().y), 1.0, Color(Gfx.TEXT_DIM, a * (0.4 + 0.6 * k)), 6.0)
		else:
			Ui.lock(self, Vector2(lr.end.x - Ui.S5, lr.get_center().y), 7.0,
				Color(Gfx.TEXT_DIM.lerp(Gfx.GOLD, clampf(1.0 - ds / 0.5, 0.0, 1.0) if on else 0.0), a * 0.6))
		Ui.unscale(self, did)


## A phone's two narrow columns of cards: shorter words for the long ones.
const SHORT := {
	"Room code (browser friends)": "Browser friends",
	"Needs Epic Online Services (not in this build)": "Not in this build",
	"Same network (LAN), or over the internet by IP": "LAN, or over the internet",
	"Play with friends in the free browser demo": "With the free browser demo",
	"Get a short code to send to your friends": "Get a code for your friends",
	"Type the code a friend sent you": "Type a friend's code",
	"Friends in the browser join with your code": "Friends join with your code",
	"Type the code a browser friend sent you": "Type a friend's code",
	"Friends type in your address to join": "Friends type your address",
	"Type the host's IP address": "Type the host's address",
	"Puts only the code on your clipboard, ready to paste": "Just the code, ready to paste",
	"Friends appear here as they join": "Friends show up as they join",
}


func _draw_host(r: Rect2, y: float, a: float) -> void:
	if room == "":
		if error != "":
			y = _draw_text(r, y, error, Gfx.DANGER.lightened(0.15), a) + Ui.S4
			_draw_items(r, y, a)
			return
		Ui.spinner(self, Vector2(r.get_center().x, y + 52), 18.0, a)
		var s := status if status != "" else ("Connecting…" if use_rtc() else "Connecting to Epic…")
		Gfx.text_c(self, Gfx.bold(), Vector2(r.get_center().x, y + 104), s.replace("...", "…"), 16, Color(Gfx.TEXT, a))
		return
	Ui.eyebrow(self, Vector2(r.position.x + PAD, y + 4), "ROOM CODE", Color(Gfx.TEXT_DIM, a))
	var box := Rect2(r.position.x + PAD, y + 16, r.size.x - PAD * 2.0, 88)
	if room != _room_seen:
		_room_seen = room
		_room_at = Gfx.now()
	Ui.ticket(self, box, RoomCode.pretty(room), 52, a, Gfx.now() - _room_at, Ui.INK_1.lightened(0.055))
	var n: int = game.net.occupied().size()
	var who := "Room ready  ·  Waiting for friends" if n <= 1 else "Room ready  ·  %d of %d in the crew" % [n, Net.MAX_SEATS]
	y = _draw_text(r, box.end.y + Ui.S3, who, Gfx.GOOD, a) + Ui.S3
	_draw_items(r, y, a)


func _draw_join(r: Rect2, y: float, a: float) -> void:
	var help := "Ask the host for their room code. Letters and numbers, no spaces needed."
	Gfx.text_c(self, Gfx.font(), Vector2(r.get_center().x, y + Ui.T_BODY - 4), help, Ui.T_BODY, Color(Gfx.TEXT_DIM, a))
	y += Ui.T_BODY + Ui.S2 + Ui.S3
	var slot_w := 56.0
	var gap := Ui.S3
	var dash := 24.0
	var total := slot_w * RoomCode.LEN + gap * (RoomCode.LEN - 2) + dash
	var x := r.get_center().x - total / 2.0
	var pad: bool = GameSettings.inst().using_pad
	var caret_on := fmod(Gfx.now() - _t0, 1.0) < 0.55
	if entry.length() != int(_typed[1]):
		_typed = [Gfx.now() if entry.length() > int(_typed[1]) else -10.0, entry.length()]
	if error != _err_seen:
		_err_seen = error
		_err_at = Gfx.now() if error != "" else -10.0
	var es := Gfx.now() - _err_at
	if es < 0.4 and not Ui.calm_motion:
		x += sin(es * 48.0) * 7.0 * (1.0 - es / 0.4)
	for i in RoomCode.LEN:
		var sr := Rect2(x, y, slot_w, 72)
		_hits.append([sr, 0])
		var filled := i < entry.length()
		var here := (i == cursor) if pad else (i == entry.length())
		var full := entry.length() == RoomCode.LEN
		var edge := Color(Gfx.DANGER, 0.6 * a) if error != "" else Color(1, 1, 1, (0.16 if filled else 0.08) * a)
		Ui.rrect(self, sr, Color(0, 0, 0, 0.42 * a), Ui.R_MD, edge, 1)
		if here and not busy:
			Ui.focus_ring(self, sr, Ui.R_MD, a)
		elif full and i == RoomCode.LEN - 1 and not busy and not pad:
			Ui.focus_ring(self, sr, Ui.R_MD, 0.5 * a)
		if filled:
			var ts := Gfx.now() - float(_typed[0]) if i == entry.length() - 1 else 99.0
			var did := Ui.scale_at(self, sr.get_center(), 1.0 + 0.3 * Ui.bump(ts, 0.3))
			Ui.display_c(self, sr.get_center(), entry[i], 36, Color(Gfx.TEXT.lerp(Gfx.GOLD, clampf(1.0 - ts / 0.35, 0.0, 1.0)), a))
			Ui.unscale(self, did)
		elif here and caret_on and not busy:
			Ui.rrect(self, Rect2(sr.get_center().x - 1, sr.position.y + 20, 2, 32), Color(Gfx.GOLD, a), 1)
		x += slot_w + (dash if i == 2 else gap)
		if i == 2:
			Ui.rrect(self, Rect2(x - dash / 2.0 - 5, y + 35, 10, 2), Color(Gfx.TEXT_DIM, 0.6 * a), 1)
	y += 72 + Ui.S5
	var cx := r.get_center().x
	if busy:
		var sw := Gfx.text_w(Gfx.font(), status, Ui.T_BODY) + 30.0
		Ui.spinner(self, Vector2(cx - sw / 2.0 + 9, y + 8), 9.0, a, 2.5)
		draw_string(Gfx.font(), Vector2(cx - sw / 2.0 + 30, y + 13), status.replace("...", "…"), HORIZONTAL_ALIGNMENT_LEFT, -1,
			Ui.T_BODY, Color(Gfx.TEXT, a))
	elif error != "":
		Gfx.text_c(self, Gfx.font(), Vector2(cx, y + 8), error, Ui.T_BODY, Color(Gfx.DANGER.lightened(0.15), a))
	elif entry.length() == RoomCode.LEN:
		var cap := "Join room %s" % RoomCode.pretty(entry)
		Ui.key_hint(self, Vector2(cx - Ui.key_hint_w("ENTER", cap, 13) / 2.0, y + 12), "ENTER", cap, 13, a)


## `sel` on the name pill (top right): the keys and a gamepad's D-pad reach it from the first
## card with up (a pad has no pointer to tap it with).
const SEL_NAME := -1


## Up / down through the cards; up from the first card goes to the name pill (when it shows),
## down from the pill back to the first card.
func _step_sel(d: int, n: int) -> void:
	if sel == SEL_NAME:
		sel = 0 if d > 0 else maxi(n, 1) - 1
	elif d < 0 and sel == 0 and _name_pill_on():
		sel = SEL_NAME
	else:
		sel = posmod(sel + d, maxi(n, 1))


## The pages where the name pill shows (not mid-request, not on the name page itself).
func _name_pill_on() -> bool:
	return page in [Page.MENU, Page.BROWSER, Page.DIRECT] and not busy


## Top right of the panel: "<egg> Pip ✎", a tap or N changes it.
func _draw_name_pill(r: Rect2, a: float) -> void:
	var n := saved_name()
	var label := Ui.fit(Gfx.bold(), n, 15, 150.0) if n != "" else "Set your name"
	var w := Gfx.text_w(Gfx.bold(), label, 15) + 68.0
	var pr := Rect2(r.end.x - PAD - w + 8.0, r.position.y + (14.0 if Ui.compact else 22.0), w, 34.0)
	var hover := pr.has_point(_local(get_viewport().get_mouse_position())) or sel == SEL_NAME
	_hits.append([pr, HIT_NAME])
	Ui.rrect(self, pr, Color(0, 0, 0, (0.5 if hover else 0.36) * a), 17.0,
		Color(Gfx.GOLD, (0.7 if hover else 0.35) * a), 1.0)
	# a little egg (the player's crew mate) at the left
	var ec := pr.position + Vector2(18, 17)
	draw_set_transform(ec, 0.0, Vector2(0.8, 1.0))
	draw_circle(Vector2.ZERO, 8.0, Color(Gfx.GOLD if n != "" else Gfx.TEXT_DIM, a))
	draw_set_transform(Vector2.ZERO)
	draw_circle(ec + Vector2(-2.2, -1.0), 1.1, Color(0.1, 0.08, 0.1, a))
	draw_circle(ec + Vector2(2.2, -1.0), 1.1, Color(0.1, 0.08, 0.1, a))
	draw_string(Gfx.bold(), pr.position + Vector2(32, 23), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
		Color(Gfx.TEXT if n != "" else Gfx.GOLD, a))
	# a pencil
	var pc := Vector2(pr.end.x - 15, pr.get_center().y)
	var pcol := Color(Gfx.TEXT_DIM, a * (1.0 if hover else 0.7))
	draw_line(pc + Vector2(-4, 4), pc + Vector2(4, -4), pcol, 2.2, true)
	draw_line(pc + Vector2(-5, 5), pc + Vector2(-3.4, 3.4), Color(Gfx.GOLD, a), 2.2, true)
	if sel == SEL_NAME:
		Ui.focus_ring(self, pr, 17.0, a)      # (picked with the keys or the D-pad)


func _draw_name(r: Rect2, y: float, a: float) -> void:
	var help := "Your crew sees this over your egg, in the lobby and in the results."
	y = _draw_text(r, y, help, Gfx.TEXT_DIM, a) + Ui.S3
	var box := Rect2(r.position.x + PAD, y, r.size.x - PAD * 2.0, 64)
	_hits.append([box, HIT_NAME])
	var edge := Color(Gfx.DANGER, 0.6 * a) if error != "" else Color(1, 1, 1, 0.16 * a)
	Ui.rrect(self, box, Color(0, 0, 0, 0.42 * a), Ui.R_MD, edge, 1)
	Ui.focus_ring(self, box, Ui.R_MD, a)
	var shown := name_entry if name_entry != "" else ""
	var tx := box.position.x + Ui.S5
	if shown != "":
		draw_string(Gfx.bold(), Vector2(tx, box.get_center().y + 11), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(Gfx.TEXT, a))
	elif not Touch.on:
		draw_string(Gfx.font(), Vector2(tx, box.get_center().y + 7), "Type a name", HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
			Color(Gfx.TEXT_DIM, 0.6 * a))
	else:
		draw_string(Gfx.font(), Vector2(tx, box.get_center().y + 7), "Tap to type a name", HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
			Color(Gfx.TEXT_DIM, 0.8 * a))
	if not Touch.on and fmod(Gfx.now() - _t0, 1.0) < 0.55:
		var cx := tx + (Gfx.text_w(Gfx.bold(), shown, 30) + 3.0 if shown != "" else 0.0)
		Ui.rrect(self, Rect2(cx, box.position.y + 16, 2, 32), Color(Gfx.GOLD, a), 1)
	var count := "%d / %d" % [name_entry.length(), Net.MAX_NAME]
	draw_string(Gfx.font(), Vector2(box.end.x - Ui.S5 - Gfx.text_w(Gfx.font(), count, 13), box.end.y - 10), count,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Gfx.TEXT_DIM, 0.6 * a))
	y = box.end.y + Ui.S4
	if error != "":
		Gfx.text_c(self, Gfx.font(), Vector2(r.get_center().x, y + 8), error, Ui.T_BODY, Color(Gfx.DANGER.lightened(0.15), a))


func _draw_spinner(c: Vector2, a: float, rad := 18.0) -> void:
	var t := Gfx.now() * 4.0
	draw_arc(c, rad, 0.0, TAU, 40, Color(1, 1, 1, 0.08 * a), 3.0, true)
	draw_arc(c, rad, t, t + 1.8, 24, Color(Gfx.GOLD, a), 3.0, true)


func _draw_footer(a: float) -> void:
	var pad: bool = GameSettings.inst().using_pad
	var keys: Array
	if busy:
		keys = []          # (a request in flight can't be cancelled: no keys that would do nothing)
	elif page == Page.NAME:
		keys = [["Y", "Random"], ["X", "Delete"], ["A", "Save"], ["B", "Back"]] if pad \
			else [["TAB", "Random"], ["ENTER", "Save"], ["ESC", "Back"]]     # (a phone: "Random" is a tap pill too)
	elif page == Page.JOIN:
		keys = [["D-PAD", "Change"], ["X", "Delete"], ["Y", "Paste"], ["A", "Join"], ["B", "Back"]] if pad \
			else [["CTRL+V", "Paste"], ["BACKSPACE", "Delete"], ["ENTER", "Join"], ["ESC", "Back"]]
	elif pad:
		keys = [["D-PAD", "Select"], ["A", "Choose"], ["B", "Back"]]
	else:
		keys = [["W / S", "Select"], ["ENTER", "Choose"], ["ESC", "Back"]]
		if page == Page.HOST and room != "":
			keys.insert(2, ["CTRL+C", "Copy code"])
	_foot = Ui.footer(self, Rect2(0, H - 52 if Ui.compact else minf(panel_rect().end.y + 36, 592), W, 52), keys, a)
