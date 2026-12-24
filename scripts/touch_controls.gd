class_name TouchControls
extends Node2D
## On-screen controls for phones and tablets (Touch.on: the browser page's "--web-touch").
## Left thumb: a floating move stick wherever it lands. Right half: drag to look. Buttons:
## Use (hold works), Run, Throw / shove, Ping and Emote (press and slide to the wheel, let go
## to pick), Tablet, Done, Camera, the kit slots you own, and Menu. Lock picking: tap anywhere;
## the keypad: tap its keys. Everything goes through the same input actions as the keyboard
## (Input.parse_input_event with an InputEventAction, the game's own key handlers), so the
## input frames, the echoes and cross-play are exactly those of a keyboard player.
## Drawn only when something changes (a signature of what's on screen), a few flat shapes per
## button: phone-cheap.

var game        # game.gd

const LOOK_K := 0.0055          # radians per UI pixel of drag at Touch look speed 1.0
const STICK_R := 64.0           # how far the knob travels (UI px at Button size 100%)
const LEFT_ZONE := 0.42         # the left part of the screen where a thumb starts the stick

var _fingers := {}              # touch index -> {"kind": "stick" | "look" | "btn" | "tap", "id", "c", "p"}
var _sig := ""
var _ctx_at := 0.0
var _use_hot := false           # something to use right here: the Use button glows


func _ready() -> void:
	set_process_input(true)


func _s() -> float:
	# a phone's compact canvas is about one UI px per CSS px: the buttons at their phone size
	# (Use about 80 px across, the smallest about 40 px with 8 px of slack around each)
	return GameSettings.inst().get_f("touch_size") / 100.0 * (0.8 if Ui.compact else 1.2)


func _W() -> float:
	return Hud.W


func _H() -> float:
	return Hud.H


## Heist controls are up: playing, no menu, overlay or film over it.
func _play_mode() -> bool:
	if game == null or game.level == null or game.state != game.State.PLAYING or game.intro != null:
		return false
	if game.pause_open or game.settings_open or not game.confirm.is_empty():
		return false
	if game.prog != null and (game.prog.ui_blocking() or game.prog.gear_hud.editing):
		return false
	return true


## The corner chip outside a heist: "Back" over a menu, "Menu" on a screen that has one.
func _chip() -> String:
	if game == null or game.level == null or game.intro != null:
		return ""
	var over: bool = game.pause_open or game.settings_open or not game.confirm.is_empty() \
		or (game.prog != null and game.prog.ui_blocking())
	if over:
		return "Back"
	if game.state == game.State.PLAYING:
		return ""         # (the heist's own Menu button)
	if game.state == game.State.TITLE or (Ui.compact and game.state == game.State.BRIEFING):
		return ""         # (the title is a menu; a phone's briefing has its own Menu button)
	return "Menu"


## [id, centre, radius, label] for every button on screen now.
func _buttons() -> Array:
	var W := _W()
	var H := _H()
	var s := _s()
	var out: Array = []
	if not _play_mode():
		var chip := _chip()
		if chip != "":
			# bottom-left corner: clear of every screen's title and cards
			out.append(["esc", Vector2(40 * s, H - 26 * s), 22.0 * s, chip])
		return out
	if game.lockpick != null:
		out.append(["esc", Vector2(W - 70 * s, 48 * s), 32.0 * s, "Give up"])
		return out
	if game.keypad_open:
		return out        # (the keypad's own keys, CLR and ESC included)
	# right thumb: Use biggest and lowest, the rest in an arc above it (clear of the HUD's
	# "crew decides" pill in the corner); the right edge: Done, Tablet, Menu
	out.append(["p1_use", Vector2(W - 118 * s, H - 152 * s), 50.0 * s, "USE"])
	out.append(["p1_throw", Vector2(W - 238 * s, H - 98 * s), 34.0 * s, "THROW"])
	out.append(["p1_sprint", Vector2(W - 248 * s, H - 208 * s), 34.0 * s, "RUN"])
	out.append(["p1_ping", Vector2(W - 124 * s, H - 280 * s), 32.0 * s, "PING"])
	out.append(["p1_emote", Vector2(W - 222 * s, H - 316 * s), 28.0 * s, "EMOTE"])
	out.append(["p1_done", Vector2(W - 44 * s, H - 236 * s), 28.0 * s, "DONE"])
	out.append(["p1_tablet", Vector2(W - 44 * s, H - 322 * s), 28.0 * s, "TABLET"])
	out.append(["p1_camera", Vector2(W - 128 * s, H - 376 * s), 24.0 * s, "VIEW"])
	out.append(["esc", Vector2(W - 44 * s, H - 404 * s), 24.0 * s, "MENU"])
	var gear = game.level.gear
	var me = game.local_view().actor
	if Ui.compact and game.prog != null:
		# a phone: the HUD's own kit tiles (bottom left: icon, charges) are the kit buttons
		var tr: Dictionary = game.prog.gear_hud.tile_rects
		for k in tr:
			var rr: Rect2 = tr[k]
			out.append(["p1_gadget%d" % (k + 1), rr.get_center(), maxf(rr.size.x, rr.size.y) / 2.0, "", true])
		gear = null
	if gear != null and me != null:
		var seat := Gear.seat_of(me.player)
		var owned: Array = []
		for k in Gear.SLOTS:
			if gear.slot_id(seat, k) != "":
				owned.append(k)
		for n in owned.size():      # kit slots in a row left of Throw, slot 1 leftmost
			var k: int = owned[n]
			out.append(["p1_gadget%d" % (k + 1), Vector2(W - 336 * s - (owned.size() - 1 - n) * 66 * s, H - 70 * s), 26.0 * s, "KIT %d" % (k + 1)])
	return out


func _hit(p: Vector2) -> Array:
	for b in _buttons():
		if p.distance_to(b[1]) <= b[2] + 10.0 * _s():     # a little slack around each button
			return b
	return []


func _local(p: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * p


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if not Touch.on or game == null:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		Touch.note(event)       # (handled here, a finger never reaches the Settings node: note it first,
								# else the key a button sends would count as a keyboard)
	var play := _play_mode()
	# the mouse events a browser makes from a touch: in a heist the fingers are handled here
	# (else a tap on a button would also click, and a lock-pick tap count twice)
	if play and event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		var p := _local(event.position)
		if event.pressed:
			_down(event.index, p, play)
		else:
			_up(event.index, p)
		queue_redraw()
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		_drag(event.index, _local(event.position), get_global_transform_with_canvas().affine_inverse().basis_xform(event.relative))


func _down(i: int, p: Vector2, play: bool) -> void:
	var b := _hit(p)
	if not b.is_empty():
		_fingers[i] = {"kind": "btn", "id": b[0], "c": b[1], "p": p}
		_press(String(b[0]), true)
		get_viewport().set_input_as_handled()
		return
	if not play:
		return          # menus: the tap reaches them as a mouse click
	if game.lockpick != null:
		_fingers[i] = {"kind": "tap", "id": "p1_use", "c": p, "p": p}
		_act("p1_use", true)        # lock picking: a tap anywhere sets the pin
	elif game.keypad_open:
		var k: int = game.hud.keypad_key_at(p) if game.hud.has_method("keypad_key_at") else -1
		if k > 0:
			_key(k)
	elif p.x < _W() * LEFT_ZONE:
		var s := _s()
		var c := Vector2(clampf(p.x, 90 * s, _W() * LEFT_ZONE), clampf(p.y, 90 * s, _H() - 80 * s))
		_fingers[i] = {"kind": "stick", "c": c, "p": p}
		_stick(i)
	else:
		_fingers[i] = {"kind": "look", "c": p, "p": p}
	get_viewport().set_input_as_handled()


func _drag(i: int, p: Vector2, rel: Vector2) -> void:
	var f: Dictionary = _fingers[i]
	f["p"] = p
	match String(f["kind"]):
		"stick":
			_stick(i)
		"look":
			if game.ping_wheel or game.emote_wheel:
				game.ping_aim = (game.ping_aim + rel).limit_length(90.0)
			elif _play_mode() and game.lockpick == null:
				var v = game.local_view()
				var k: float = LOOK_K * GameSettings.inst().get_f("touch_sens")
				v.yaw = wrapf(v.yaw + rel.x * k, -PI, PI)
				v.pitch = game._clamp_pitch(v.pitch - rel.y * k * (-1.0 if game.invert_y else 1.0))
		"btn":
			if f["id"] in ["p1_ping", "p1_emote"]:
				game.ping_aim = ((p - f["c"]) * 1.4).limit_length(90.0)    # slide from the button towards a wedge
	get_viewport().set_input_as_handled()


func _up(i: int, _p: Vector2) -> void:
	if not _fingers.has(i):
		return
	var f: Dictionary = _fingers[i]
	_fingers.erase(i)
	match String(f["kind"]):
		"stick":
			game.touch_move = Vector2.ZERO
		"btn":
			_press(String(f["id"]), false)
		"tap":
			_act(String(f["id"]), false)
	get_viewport().set_input_as_handled()


func _stick(i: int) -> void:
	var f: Dictionary = _fingers[i]
	var d: Vector2 = (f["p"] - f["c"]) / (STICK_R * _s())
	game.touch_move = d.limit_length(1.0) if d.length() > 0.18 else Vector2.ZERO


func _press(id: String, down: bool) -> void:
	if id == "esc":
		if down:
			_key(KEY_ESCAPE)
		return
	if id in ["p1_done", "p1_camera"] and not down:
		return          # (one-shot: on the press)
	if id in ["p1_done", "p1_camera"]:
		_act(id, true)
		_act(id, false)
		return
	_act(id, down)


func _act(action: String, down: bool) -> void:
	if not InputMap.has_action(action):
		return
	var e := InputEventAction.new()
	e.action = action
	e.pressed = down
	e.strength = 1.0 if down else 0.0
	Input.parse_input_event(e)


func _key(kc: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = kc as Key
		e.keycode = kc as Key
		e.pressed = down
		Input.parse_input_event(e)


## Fingers lifted while a menu took over (or the heist ended): let go of everything.
func _release_all() -> void:
	for i in _fingers.keys():
		_up(i, Vector2.ZERO)
	_fingers.clear()
	game.touch_move = Vector2.ZERO


# ---------------------------------------------------------------- drawing

func _process(_delta: float) -> void:
	if game == null or not Touch.on:
		return
	var play := _play_mode()
	if not play and not _fingers.is_empty():
		var keep := false
		for f in _fingers.values():
			keep = keep or f["kind"] == "btn"
		if not keep:
			_release_all()
	var now := Gfx.now()
	if play and now - _ctx_at > 0.1:
		_ctx_at = now
		var v = game.local_view()
		_use_hot = v != null and v.actor != null and game.interact_prompt(v) != ""
	var gs := GameSettings.inst()
	var sig := "%s|%s|%s|%s|%s|%d|%s|%s" % [game.state, play, _chip(), game.lockpick != null, game.keypad_open,
		game._pending_bits & Actor.END, _use_hot, gs.held_state("p1_sprint") if gs.has_method("held_state") else false]
	for f in _fingers.values():
		sig += "|%s%d,%d" % [f.get("id", f["kind"]), roundi(f["p"].x / 3.0), roundi(f["p"].y / 3.0)]
	sig += "|%d|%d|%s" % [roundi(_W()), roundi(_H()), gs.get_f("touch_size")]
	if sig != _sig:
		_sig = sig
		queue_redraw()


func _draw() -> void:
	if game == null or not Touch.on:
		return
	var s := _s()
	var held := {}
	for f in _fingers.values():
		if f["kind"] == "btn":
			held[f["id"]] = true
	var gs := GameSettings.inst()
	for b in _buttons():
		var id: String = b[0]
		var c: Vector2 = b[1]
		var r: float = b[2]
		var on: bool = held.has(id)
		var lit := on
		if id == "p1_sprint" and gs.has_method("held_state"):
			lit = lit or gs.held_state("p1_sprint")
		if id == "p1_done":
			lit = lit or (game._pending_bits & Actor.END) != 0
		var hot: bool = id == "p1_use" and _use_hot
		if b.size() > 4:
			if on:      # (a kit tile: the HUD draws it; a pressed ring only)
				draw_arc(c, r + 3.0, 0, TAU, 32, Color(Ui.ACCENT, 0.9), 3.0, true)
			continue
		_button(c, r, String(b[3]), on, lit, hot, s)
	if not _play_mode() or game.lockpick != null or game.keypad_open:
		return
	# the move stick: where the thumb landed, or a faint home ring until it does
	var stick = null
	for f in _fingers.values():
		if f["kind"] == "stick":
			stick = f
	var R := STICK_R * s
	if stick == null:
		var home := Vector2(275 * s, _H() - 150 * s)     # (clear of the kit tiles and the carried-item card)
		if Ui.compact:
			home = Vector2(_W() * 0.30, _H() * 0.56)
		draw_arc(home, R, 0, TAU, 40, Color(1, 1, 1, 0.16), 2.0, true)
		draw_circle(home, R * 0.42, Color(1, 1, 1, 0.08))
		Gfx.text_c(self, Gfx.caps(), home + Vector2(0, R + 18 * s), "MOVE", maxi(int(12 * s), Ui.tmin()), Color(1, 1, 1, 0.38))
	else:
		var c: Vector2 = stick["c"]
		var k: Vector2 = c + (stick["p"] - c).limit_length(R)
		draw_circle(c, R, Color(Ui.INK_1, 0.35))
		draw_arc(c, R, 0, TAU, 40, Color(1, 1, 1, 0.22), 2.0, true)
		draw_circle(k, R * 0.44, Color(Ui.ACCENT, 0.85))
		draw_arc(k, R * 0.44, 0, TAU, 28, Color(1, 1, 1, 0.5), 1.5, true)


func _button(c: Vector2, r: float, label: String, pressed: bool, lit: bool, hot: bool, s: float) -> void:
	var fill := Color(Ui.ACCENT, 0.92) if pressed else (Color(Ui.ACCENT, 0.42) if lit else Color(Ui.INK_2, 0.62))
	draw_circle(c, r * (0.94 if pressed else 1.0), fill)
	var rim := Color(Ui.ACCENT_HI, 0.95) if hot or lit else Color(1, 1, 1, 0.2)
	draw_arc(c, r * (0.94 if pressed else 1.0), 0, TAU, 36, rim, 2.5 if hot else 1.5, true)
	var size := int(clampf(r * 0.36, 11.0 * s, 16.0 * s))
	if label.length() > 5:
		size = int(size * 0.85)
	size = maxi(size, Ui.tmin())      # (a phone: never under 12 CSS px)
	var col := Ui.ACCENT_INK if pressed else (Ui.ACCENT_HI if hot else Gfx.TEXT)
	Gfx.text_c(self, Gfx.caps(), c, label.to_upper(), size, col)
