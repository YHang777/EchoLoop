class_name TouchControls
extends Node2D
## On-screen controls for phones and tablets (Touch.on: the browser page's "--web-touch"), in a
## heist and in the walkable hideout (the same stick and the same look, LOOK_K; there: Use, Run,
## Menu, Emote and View, and the waiting lobby's Ready pill is lobby_ready.gd's).
## Left thumb: a floating move stick wherever it lands. Right half: drag to look. Buttons:
## Use (hold works), Run, Throw / shove, Ping, Emote and Note (press and slide to the wheel,
## let go to pick; a quick tap on Note drops "Wait here"), Tablet, Done, Camera, the kit slots
## you own, and Menu. Lock picking: tap anywhere; the keypad: tap its keys. Everything goes through the same input actions as the keyboard
## (Input.parse_input_event with an InputEventAction, the game's own key handlers), so the
## input frames, the echoes and cross-play are exactly those of a keyboard player.
## Drawn only when something changes (a signature of what's on screen), a few flat shapes per
## button: phone-cheap.

var game        # game.gd

# radians per UI pixel (= CSS px on a phone's compact canvas) at Touch look speed 1.0: a swipe
# across the right half of a phone held sideways (~420-460 CSS px) turns about 105-115 degrees
const LOOK_K := 0.0043
# UI px: the most one drag event may turn the view by. Only a guard (a finger's own step is
# real): a browser that skipped frames sends one long step, and it must all count, or a fast
# swipe through a hitch turns less than the same swipe without one
const LOOK_STEP_MAX := 400.0
const STICK_R := 64.0           # how far the knob travels (UI px at Button size 100%)
const LEFT_ZONE := 0.42         # the left part of the screen where a thumb starts the stick
const NOTE_SLACK := 16.0        # the Note button's tap slack (it sits inside the floating stick's zone)
## The walkable hideout's buttons: Use a station, Run, Menu (the hideout's tabs, as Tab), the
## emote wheel and the camera. Back (leave) is the corner TouchBack button.
const HIDEOUT_IDS := ["p1_use", "p1_sprint", "p1_tablet", "p1_emote", "p1_camera"]

var _fingers := {}              # touch index -> {"kind": "stick" | "look" | "btn" | "tap", "id", "c", "p"}
var _sig := ""
var _ctx_at := 0.0
var _use_hot := false           # something to use right here: the Use button glows
var _use_word := ""             # ...and a two-person action names itself on it ("Boost", "Free", "Lift")

# ---- Edit layout (Settings > Touch): drag to move, pinch or the slider to resize
var editing := false
var edit_saved := false         # the last edit ended with Done
var _edit_lay := {}             # id -> {"c": centre, "r0": radius at size 1, "k": its own size}
var _edit_sel := "p1_use"
var _edit_done: Callable
var _edit_from := {}            # the dragged button's place when the finger came down (to go back to)
var _edit_drag := {}            # finger -> {"id", "off"} | {"pinch"} | {"slider"}
var _pinch0 := 0.0
var _pinch_k0 := 1.0
var _edit_hits: Array = []      # [Rect2, "reset" | "cancel" | "done" | "slider"]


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
	if game.net.reconnecting:
		return false      # (the Reconnecting… card: nothing to steer; its Leave button is the one control)
	if game.prog != null and (game.prog.ui_blocking() or game.prog.gear_hud.editing):
		return false
	return true


## Walking the walkable hideout (hideout_world.gd): no station's tab, menu or film over it.
func _walk_mode() -> bool:
	if game == null or editing or _play_mode():
		return false
	var hw = game.get("hideout_world")
	return hw != null and hw.walking()


## The corner chip outside a heist (TouchBack.target): "Back" over a menu, "Menu" on a card.
func _chip() -> String:
	return TouchBack.target(game)


## The layout settings (TouchLayout.opts_from) and the safe-area insets.
func _opts() -> Dictionary:
	return TouchLayout.opts_from(GameSettings.inst())


func _sr() -> Rect2:
	return TouchLayout.safe_rect(Vector2(_W(), _H()), Touch.insets())


var freeze_at := {}        # where a guard player's freeze button goes: {"c", "r"}


## [id, centre, radius, label] for every button on screen now (TouchLayout plans where).
func _buttons() -> Array:
	var W := _W()
	var H := _H()
	var o := _opts()
	var sr := _sr()
	var out: Array = []
	if not _play_mode():
		if _walk_mode():
			var hl := TouchLayout.resolve(Vector2(W, H), o, Touch.insets(), HIDEOUT_IDS)
			for id in hl:
				out.append([id, hl[id]["c"], hl[id]["r"], "TABS" if id == "p1_tablet" else String(hl[id]["label"])])     # (the corner chip is Menu: the Esc menu)
		return out        # (menus: the corner Back / Menu button is TouchBack, over every menu)
	var lay := TouchLayout.resolve(Vector2(W, H), o, Touch.insets(), _shown_ids())
	if game.lockpick != null:
		var e: Dictionary = TouchLayout.resolve(Vector2(W, H), o, Touch.insets(), ["esc"])["esc"]
		out.append(["esc", e["c"], maxf(e["r"], 32.0), "Give up"])
		return out
	if game.keypad_open:
		return out        # (the keypad's own keys, CLR and ESC included)
	freeze_at = {}
	var rush: bool = game.level != null and game.level.rush
	for id in lay:
		var b: Dictionary = lay[id]
		if id == "p1_throw" and rush and not editing and game.rush_ui.guard():
			freeze_at = b      # (a guard player: the snowflake sits here, scripts/rush_pvp_ui.gd)
			continue
		if id == "p1_use" and rush and not editing and game.rush_ui.guard():
			continue      # (guards carry and open nothing)
		out.append([id, b["c"], b["r"], b["label"] if not rush else {"p1_tablet": "MAP", "p1_done": "QUIT"}.get(id, b["label"])])
	var gear = game.level.gear
	var me = game.local_view().actor
	if Ui.compact and game.prog != null:
		# a phone: the HUD's own kit tiles (top left: icon, charges) are the kit buttons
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
		var s := _s()
		for n in owned.size():      # kit slots in a row along the top left
			var k: int = owned[n]
			out.append(["p1_gadget%d" % (k + 1), Vector2(sr.position.x + 40 * s + n * 66 * s, sr.position.y + 100 * s), 26.0 * s, "KIT %d" % (k + 1)])
	return out


## The buttons a heist shows now: Throw only while you carry something (in the Rush always: it
## shoves guards and drops the bomb).
func _shown_ids() -> Array:
	var ids: Array = TouchLayout.BUTTONS.keys()
	var v = game.local_view() if game != null else null
	var carrying: bool = v != null and v.actor != null and (v.actor.held != null or game.level.rush)
	if not carrying and not editing:
		ids.erase("p1_throw")
	if game.level != null and game.level.rush:
		ids.erase("p1_note")      # (no echoes to leave a note for)
	return ids


func _hit(p: Vector2) -> Array:
	var best: Array = []
	var bd := INF
	for b in _buttons():
		var d := p.distance_to(b[1]) - float(b[2])
		# a little slack around each button (half the gap); Note sits alone in the stick's
		# side, so it gets more: a thumb just off it presses Note, never grabs the stick
		var slack := NOTE_SLACK if b[0] == "p1_note" else TouchLayout.GAP / 2.0
		# (a short screen shrinks the set: a button still takes taps 44 px across, the nearest wins)
		slack = maxf(slack, 22.0 - float(b[2]))
		if d <= slack and d < bd:
			best = b
			bd = d
	return best


func _local(p: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * p


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if not Touch.on or game == null:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		Touch.note(event)       # (handled here, a finger never reaches the Settings node: note it first,
								# else the key a button sends would count as a keyboard)
	if editing:
		_edit_input(event)
		return
	var play := _play_mode()
	var walk := not play and _walk_mode()
	# the mouse events a browser makes from a touch: in a heist (and walking the hideout) the
	# fingers are handled here (else a tap on a button would also click, and a lock-pick tap count twice)
	if (play or walk) and event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		var p := _local(event.position)
		if event.pressed:
			if walk and _on_lobby_pill(event.position):
				return      # (the waiting lobby's Ready pill and room code take it: lobby_ready.gd)
			var dh = game.get("design_hud")
			if dh != null and is_instance_valid(dh) and dh.close_at(event.position):
				get_viewport().set_input_as_handled()      # a tip card's ×: the tip closes, no look finger
				queue_redraw()
				return
			_down(event.index, p, play or walk)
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
	var heist := _play_mode()       # (else the walkable hideout: only the stick and the look below)
	if heist and game.lockpick != null:
		_fingers[i] = {"kind": "tap", "id": "p1_use", "c": p, "p": p}
		_act("p1_use", true)        # lock picking: a tap anywhere sets the pin
	elif heist and game.keypad_open:
		var k: int = game.hud.keypad_key_at(p) if game.hud.has_method("keypad_key_at") else -1
		if k > 0:
			_key(k)
	elif _stick_start(p) != Vector2.INF:
		_fingers[i] = {"kind": "stick", "c": _stick_start(p), "p": p}
		_stick(i)
	else:
		_fingers[i] = {"kind": "look", "c": p, "p": p}
	get_viewport().set_input_as_handled()


func _drag(i: int, p: Vector2, _rel: Vector2) -> void:
	var f: Dictionary = _fingers[i]
	# this finger's own step since its last event: the event's `relative` is unreliable with two
	# fingers down in browsers (it can carry the other finger's motion, so a look drag while the
	# stick moves jumped); a capped step also keeps one late event from flinging the view round
	var rel: Vector2 = (p - Vector2(f["p"])).limit_length(LOOK_STEP_MAX)
	f["p"] = p
	match String(f["kind"]):
		"stick":
			_stick(i)
		"look":
			var hw = game.get("hideout_world")
			if hw != null and hw.active and not _play_mode():
				if hw.lobby != null and hw.lobby.wheel:
					hw.lobby._aim = (hw.lobby._aim + rel).limit_length(LobbyReady.WHEEL_R)
				elif _walk_mode():
					# the hideout's own yaw turns the other way round (its mouse look: yaw - x)
					var hk: float = LOOK_K * GameSettings.inst().get_f("touch_sens")
					hw.yaw = wrapf(hw.yaw - rel.x * hk, -PI, PI)
					hw.pitch = hw._clamp_pitch(hw.pitch - rel.y * hk * (-1.0 if game.invert_y else 1.0))
			elif game.ping_wheel or game.emote_wheel or game.note_wheel:
				game.ping_aim = (game.ping_aim + rel).limit_length(90.0)
			elif _play_mode() and game.lockpick == null:
				var v = game.local_view()
				var k: float = LOOK_K * GameSettings.inst().get_f("touch_sens")
				v.yaw = wrapf(v.yaw + rel.x * k, -PI, PI)
				v.pitch = game._clamp_pitch(v.pitch - rel.y * k * (-1.0 if game.invert_y else 1.0))
		"btn":
			var hw2 = game.get("hideout_world")
			if f["id"] == "p1_emote" and hw2 != null and hw2.active and hw2.lobby != null and hw2.lobby.wheel:
				hw2.lobby._aim = ((p - f["c"]) * 1.4).limit_length(LobbyReady.WHEEL_R)    # the hideout's wheel
			elif f["id"] in ["p1_ping", "p1_emote", "p1_note"]:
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


## The waiting lobby's Ready pill (lobby_ready.gd, its own canvas) is under the finger at `at`
## (the event's position).
func _on_lobby_pill(at: Vector2) -> bool:
	var hw = game.get("hideout_world")
	if hw == null or hw.lobby == null:
		return false
	var lp: Vector2 = hw.lobby._local(at)
	var pr: Rect2 = hw.lobby._pill
	var cr: Rect2 = hw.lobby.code_r
	return (pr.size.x > 0.0 and pr.grow(10.0).has_point(lp)) or (cr.size.x > 0.0 and cr.has_point(lp))


## Where a thumb at p starts the stick (INF: not a stick touch). Floating: anywhere in the
## stick's 40% of the screen, the ring kept on screen; fixed: on or near the ring.
func _stick_start(p: Vector2) -> Vector2:
	var o := _opts()
	var st: Array = TouchLayout.stick(Vector2(_W(), _H()), o, Touch.insets())
	var R: float = st[1]
	if int(o.get("stick", 0)) == 1:
		return st[0] if p.distance_to(st[0]) <= R * 1.5 else Vector2.INF
	if not TouchLayout.stick_zone(Vector2(_W(), _H()), o).has_point(p):
		return Vector2.INF
	if _near_note(p):
		return Vector2.INF      # (Note's own patch of the zone: _hit takes it, a look drag else)
	var sr := _sr()
	return Vector2(clampf(p.x, sr.position.x + R + 8.0, sr.end.x - R - 8.0), clampf(p.y, sr.position.y + R + 8.0, sr.end.y - R - 8.0))


## On or just off the Note button (its circle plus the tap slack): never a stick touch.
func _near_note(p: Vector2) -> bool:
	for b in _buttons():
		if b[0] == "p1_note":
			return p.distance_to(b[1]) <= float(b[2]) + NOTE_SLACK
	return false


func _stick_r() -> float:
	return TouchLayout.stick(Vector2(_W(), _H()), _opts(), Touch.insets())[1]


func _stick(i: int) -> void:
	var f: Dictionary = _fingers[i]
	var d: Vector2 = (f["p"] - f["c"]) / _stick_r()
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


## ?stats on the page (web only): the view's yaw / pitch, the state and the corner button, for
## tools/web/touch_feel_check.mjs and touch_back_check.mjs (window.__echoLook).
var _probe := ""


func _look_probe() -> void:
	var v = game.local_view() if game.views.size() > 0 else null
	var st: String = "INTRO" if game.intro != null else game.state_name()
	var d := {"yaw": snappedf(v.yaw, 0.00001) if v != null else 0.0, "pitch": snappedf(v.pitch, 0.00001) if v != null else 0.0,
		"state": st, "chip": _chip(), "ask": game.guide != null and game.guide.asking}
	var s := JSON.stringify(d)
	if s != _probe:
		_probe = s
		JavaScriptBridge.eval("window.__echoLook = %s" % s, true)


## ?stats on the page (web only): where the things a test taps are now, in the viewport's pixels
## (window.__echoUi; "vw" x "vh" is the viewport, which fills the canvas: tools/web/phone_boot.mjs
## scales by the canvas's CSS size over vw for CSS px; a phone's compact UI px is about one CSS px), so
## a test taps a button by name, never a fixed coordinate that a layout change moves:
## {"title": {"Solo": [x, y, w, h], ...}, "jobs": [[x, y, w, h, level, locked], ...],
##  "ask": {"Play the guide": [...], "Skip": [...]}, "card": {"ENTER": [...], ...},
##  "touch": {"p1_use": [cx, cy, r], ...}, "back": [...] or [], "stick": [cx, cy, r], "state", "sel"}
var _ui_probe := ""
var _ui_probe_t := 0.0


func _ui_probe_now() -> void:
	var now := Gfx.now()
	if now - _ui_probe_t < 0.2:
		return
	_ui_probe_t = now
	var hud = game.hud
	var vr := get_viewport().get_visible_rect().size
	var d := {"state": game.state_name(), "sel": hud.title_sel if hud != null else -1, "vw": roundi(vr.x), "vh": roundi(vr.y)}
	if hud != null:
		var hx: Transform2D = hud.get_global_transform_with_canvas()
		var mh: Dictionary = hud._mhits
		var title := {}
		for h in mh.get("title", []):
			title[String(Hud.TITLE_ITEMS[int(h[1])][0])] = _px(hx, h[0])
		d["title"] = title
		var jobs: Array = []
		for h in mh.get("jobs", []):
			var job: int = game.choice_job(int(h[1]))
			var locked: bool = LevelGen.is_dealt(job) and not game.prog.tier_unlocked(LevelGen.tier_of(job))
			jobs.append(_px(hx, h[0]) + [job, locked])
		d["jobs"] = jobs
		var card := {}
		for h in mh.get("card_keys", []):
			card[String(h[1])] = _px(hx, h[0])
		d["card"] = card
	var ask := {}
	var gd = game.guide
	if gd != null and gd.asking and gd._ui != null:
		var gx: Transform2D = gd._ui.get_global_transform_with_canvas()
		for h in gd._ask_hits:
			ask["Play the guide" if int(h[1]) == 0 else "Skip"] = _px(gx, h[0])
	d["ask"] = ask
	# the walkable hideout: where the egg is, its view, the focused station, the lobby's Ready pill
	var hw = game.get("hideout_world")
	if hw != null and hw.active:
		var w := {"pos": [snappedf(hw.pos.x, 0.01), snappedf(hw.pos.y, 0.01)], "yaw": snappedf(hw.yaw, 0.0001),
			"pitch": snappedf(hw.pitch, 0.0001), "mode": String(hw.mode), "focus": String(hw.focus.get("id", "")),
			"curtain": game.curtain != null and game.curtain.is_up()}
		if hw.lobby != null and hw.lobby._pill.size.x > 0.0:
			w["pill"] = _px(hw.lobby._ui.get_global_transform_with_canvas(), hw.lobby._pill)
			w["ready"] = hw.lobby.my_ready()
		d["walk"] = w
	# the hideout menu: its tabs and every card / tile it drew, on screen (a phone: the part of
	# each in the scrolled view, between the header and the corner Back's strip)
	var hd = game.prog.hideout if game.prog != null else null
	if hd != null and hd.visible:
		var hx2: Transform2D = hd.get_global_transform_with_canvas()
		var cy: float = hd._cy()
		var view := Rect2(0, 0, hd.W, hd.H)
		if Ui.compact:
			view = Rect2(0, hd.C_TOP, hd.W, hd.H - hd.C_TOP - hd._foot_h())
		var tabs := {}
		for ti in hd._tab_hits.size():
			var tr: Rect2 = hd._tab_hits[ti]
			if Ui.compact:
				tr.position.y += cy      # (a phone keeps the tabs' rects in content space)
			tabs[String(hd.TABS[ti])] = _px(hx2, tr)
		var hits: Array = []
		var lists: Array = [hd._hits]
		if hd.tab == hd.T_JOBS and hd.board != null:
			lists.append(hd.board._hits)
		for lst in lists:
			for h in lst:
				var r: Rect2 = (h[0] as Rect2)
				r.position.y += cy
				r = r.intersection(view)
				if r.size.x > 1.0 and r.size.y > 1.0:
					hits.append(_px(hx2, r))
		d["hideout"] = {"tab": int(hd.tab), "tabs": tabs, "hits": hits}
	var tx := get_global_transform_with_canvas()
	var touch := {}
	for b in _buttons():
		var c: Vector2 = tx * Vector2(b[1])
		touch[String(b[0])] = [roundi(c.x), roundi(c.y), roundi(float(b[2]) * tx.get_scale().x)]
	d["touch"] = touch
	var st: Array = TouchLayout.stick(Vector2(_W(), _H()), _opts(), Touch.insets())
	var sc: Vector2 = tx * Vector2(st[0])
	d["stick"] = [roundi(sc.x), roundi(sc.y), roundi(float(st[1]) * tx.get_scale().x)]
	var tb = game.get("touch_back")
	d["back"] = []
	if tb != null and is_instance_valid(tb) and TouchBack.showing:
		var t := TouchBack.target(game)
		if t != "":
			d["back"] = _px(tb._d.get_global_transform_with_canvas(), tb.rect(t))
	# the Esc menu (esc_menu.gd): its rows by id, on screen
	var em = game.get("esc_menu")
	if em != null and is_instance_valid(em) and em.is_open() and em._view != null:
		var ex: Transform2D = em._view.get_global_transform_with_canvas()
		var rows := {}
		var its: Array = em.items()
		for h in em._hits:
			var i := int(h[1])
			if i >= 0 and i < its.size():
				rows[String(its[i][0])] = _px(ex, h[0])
		d["esc"] = rows
	var j := JSON.stringify(d)
	if j != _ui_probe:
		_ui_probe = j
		JavaScriptBridge.eval("window.__echoUi = %s" % j, true)


static func _px(xf: Transform2D, r: Rect2) -> Array:
	var a: Vector2 = xf * r.position
	var b: Vector2 = xf * r.end
	return [roundi(a.x), roundi(a.y), roundi(b.x - a.x), roundi(b.y - a.y)]


# ---------------------------------------------------------------- drawing

var _cfg_at := -1.0
var _cfg_sig := ""


func _process(_delta: float) -> void:
	if game == null or not Touch.on:
		return
	if game._web_stats:
		_look_probe()
		_ui_probe_now()
	var play := _play_mode()
	var walk := not play and _walk_mode()
	if not play and not walk and not _fingers.is_empty():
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
		_use_word = use_word(game.level.interact_info(v.actor)) if _use_hot else ""
	elif walk:
		_use_hot = not game.hideout_world.focus.is_empty()     # (at a station: Use opens it)
	var gs := GameSettings.inst()
	var sig := "%s|%s|%s|%s|%s|%s|%d|%s|%s" % [game.state, play, walk, _chip(), game.lockpick != null, game.keypad_open,
		game._pending_bits & Actor.END, _use_hot, gs.held_state("p1_sprint") if gs.has_method("held_state") else false] + _use_word
	for f in _fingers.values():
		sig += "|%s%d,%d" % [f.get("id", f["kind"]), roundi(f["p"].x / 3.0), roundi(f["p"].y / 3.0)]
	# the layout's inputs (screen size, Settings > Touch) change rarely: looked up 4 times a second
	# (every frame while editing). Formatting all of it every frame cost ~0.15 ms on a mid-range phone.
	if editing or now - _cfg_at > 0.25:
		_cfg_at = now
		_cfg_sig = "|%d|%d|%s|%s|%s|%s|%s" % [roundi(_W()), roundi(_H()), gs.get_f("touch_size"), gs.get_f("touch_opacity"),
			gs.get_i("touch_preset"), gs.get_i("touch_stick"), gs.get_f("touch_stick_size")]
	sig += _cfg_sig + ("|%d" % _shown_ids().size())
	if play:
		sig += "|feed%s" % _feed_on(Rect2(Vector2.ZERO, Vector2(_W() * 0.45, _H())))
	if editing:
		sig += "|edit%d%s%s" % [Time.get_ticks_msec() / 100, _edit_sel, str(_edit_lay.get(_edit_sel, {}))]
	if sig != _sig:
		_sig = sig
		queue_redraw()


func _draw() -> void:
	if game == null or not Touch.on:
		return
	if editing:
		_draw_edit()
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
		_button(c, r, _use_word if hot and _use_word != "" else String(b[3]), on, lit, hot, s)
	var play := _play_mode()
	if not (play or _walk_mode()) or (play and (game.lockpick != null or game.keypad_open)):
		return
	# the move stick: where the thumb landed, or a faint home ring until it does
	var stick = null
	for f in _fingers.values():
		if f["kind"] == "stick":
			stick = f
	var st: Array = TouchLayout.stick(Vector2(_W(), _H()), _opts(), Touch.insets())
	var R: float = st[1]
	var op := _op()
	if stick == null:
		var home: Vector2 = st[0]     # (clear of the kit tiles and the carried-item card)
		if play and _feed_on(Rect2(home - Vector2(R, R), Vector2(R, R) * 2.0)):
			return      # the faint home ring would only show through the feed's chips: it waits
		draw_arc(home, R, 0, TAU, 40, Color(1, 1, 1, 0.16 * op), 2.0, true)
		draw_circle(home, R * 0.42, Color(1, 1, 1, 0.08 * op))
		Gfx.text_c(self, Gfx.caps(), home + Vector2(0, 5), "MOVE", maxi(int(12 * s), Ui.tmin()), Color(1, 1, 1, 0.38 * op))
	else:
		var c: Vector2 = stick["c"]
		var k: Vector2 = c + (stick["p"] - c).limit_length(R)
		# over the feed: a solid disc first, so the ring reads on top of the chips under it
		draw_circle(c, R, Color(Ui.INK_0, 0.55 if play and _feed_on(Rect2(c - Vector2(R, R), Vector2(R, R) * 2.0)) else 0.0))
		draw_circle(c, R, Color(Ui.INK_1, 0.35))
		draw_arc(c, R, 0, TAU, 40, Color(1, 1, 1, 0.22), 2.0, true)
		draw_circle(k, R * 0.44, Color(Ui.ACCENT, 0.85))
		draw_arc(k, R * 0.44, 0, TAU, 28, Color(1, 1, 1, 0.5), 1.5, true)


## The word a two-person action puts on the Use button (Level.interact_info "touch"), or "".
static func use_word(info: Dictionary) -> String:
	return String(info.get("touch", ""))


## The HUD's event feed is showing chips over r (hud.gd feed_box).
func _feed_on(r: Rect2) -> bool:
	var fb = game.hud.get("feed_box") if game != null and game.hud != null else null
	return fb is Rect2 and fb.size != Vector2.ZERO and fb.intersects(r)


## The buttons' opacity (Settings > Touch), 0.3..1.
func _op() -> float:
	return clampf(GameSettings.inst().get_f("touch_opacity") / 100.0, 0.3, 1.0)


func _button(c: Vector2, r: float, label: String, pressed: bool, lit: bool, hot: bool, s: float) -> void:
	var op := 1.0 if pressed else _op()
	var fill := Color(Ui.ACCENT, 0.92) if pressed else (Color(Ui.ACCENT, 0.42 * op) if lit else Color(Ui.INK_2, 0.62 * op))
	draw_circle(c, r * (0.94 if pressed else 1.0), fill)
	var rim := Color(Ui.ACCENT_HI, 0.95) if hot or lit else Color(1, 1, 1, 0.2 * op)
	draw_arc(c, r * (0.94 if pressed else 1.0), 0, TAU, 36, rim, 2.5 if hot else 1.5, true)
	var size := int(clampf(r * 0.36, 11.0 * s, 16.0 * s))
	if label.length() > 5:
		size = int(size * 0.85)
	size = maxi(size, Ui.tmin())      # (a phone: never under 12 CSS px)
	var col := Ui.ACCENT_INK if pressed else (Ui.ACCENT_HI if hot else Color(Gfx.TEXT, maxf(op, 0.6)))
	Gfx.text_c(self, Gfx.caps(), c, label.to_upper(), size, col)


# ---------------------------------------------------------------- Edit layout

## Opens the layout editor over the screen (Settings > Touch > Edit layout). `done` runs when
## it closes (Done or Cancel). Every button shows, Throw included.
func begin_edit(done := Callable()) -> void:
	editing = true
	edit_saved = false
	_edit_done = done
	_edit_drag.clear()
	_release_all()
	_edit_load(_opts())
	queue_redraw()


func _edit_load(o: Dictionary) -> void:
	_edit_lay.clear()
	var lay := TouchLayout.resolve(Vector2(_W(), _H()), o, Touch.insets(), TouchLayout.BUTTONS.keys())
	var custom: Dictionary = o.get("custom", {}).get(str(int(o.get("preset", 0))), {})
	for id in lay:
		var k := 1.0
		if custom.has(id) and (custom[id] as Array).size() == 5:
			k = clampf(float(custom[id][4]), 0.7, 1.4)
		_edit_lay[id] = {"c": lay[id]["c"], "r0": float(lay[id]["r"]) / k, "k": k}


func _edit_layout() -> Dictionary:
	var out := {}
	for id in _edit_lay:
		var e: Dictionary = _edit_lay[id]
		out[id] = {"c": e["c"], "r": float(e["r0"]) * float(e["k"]), "label": String(TouchLayout.BUTTONS[id][0])}
	return out


## The layout editor's buttons sized to their words at font size fs, the spare room shared
## out evenly; [] when they don't fit in `inner` px.
func _edit_button_widths(items: Array, fs: int, inner: float) -> Array:
	var need: Array = []
	var total := 0.0
	for it in items:
		var w := Gfx.text_w(Gfx.bold(), String(it[0]), fs) + 20.0
		need.append(w)
		total += w
	if total > inner:
		return []
	var extra := (inner - total) / float(items.size())
	return need.map(func(w: float) -> float: return w + extra)


## The editor's panel: in the middle of the screen, where no button goes (on the stick's
## side it covered the Move stick and the Note button, the ones you'd most want to drag).
func _edit_panel() -> Rect2:
	var sr := _sr()
	var w := minf(340.0, sr.size.x * 0.46)
	var c := sr.get_center()
	return Rect2(roundf(c.x - w / 2.0), roundf(c.y - 70.0), w, 140.0)


## Can button `id` sit at centre c with radius r? (on screen, GAP from the others, off the
## HUD's text and the editor's panel)
func edit_fits(id: String, c: Vector2, r: float) -> bool:
	var size := Vector2(_W(), _H())
	var sr := _sr()
	if not sr.grow(-4.0).encloses(Rect2(c - Vector2.ONE * r, Vector2.ONE * r * 2.0)):
		return false
	for other in _edit_lay:
		if other == id:
			continue
		var e: Dictionary = _edit_lay[other]
		if c.distance_to(e["c"]) < r + float(e["r0"]) * float(e["k"]) + TouchLayout.GAP - 0.01:
			return false
	var zones := TouchLayout.hud_zones(size, _opts(), Touch.insets())
	zones["edit"] = _edit_panel()
	for zn in zones:
		if TouchLayout._circle_hits(c, r, zones[zn]):
			return false
	return true


## A button dropped at c: snapped to the grid and kept on screen; if it lands on something,
## the nearest free grid spot (within about 160 px), else back where it was.
func edit_drop(id: String, c: Vector2) -> Vector2:
	var e: Dictionary = _edit_lay[id]
	var r := float(e["r0"]) * float(e["k"])
	var p := TouchLayout.snap(TouchLayout.clamp_in(c, r, _sr()))
	p = TouchLayout.clamp_in(p, r, _sr())
	if edit_fits(id, p, r):
		e["c"] = p
		return p
	for ring in range(1, 21):
		var best := Vector2.INF
		for dx in range(-ring, ring + 1):
			for dy in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var q := p + Vector2(dx, dy) * TouchLayout.GRID
				if edit_fits(id, q, r) and (best == Vector2.INF or q.distance_to(c) < best.distance_to(c)):
					best = q
		if best != Vector2.INF:
			e["c"] = best
			return best
	e["c"] = _edit_from.get(id, e["c"])
	return e["c"]


## A new size for the selected button (0.7..1.4 of the preset's): smaller steps back until it fits.
func edit_resize(id: String, k: float) -> void:
	var e: Dictionary = _edit_lay[id]
	k = snappedf(clampf(k, 0.7, 1.4), 0.05)
	while k > 0.7 and not edit_fits(id, e["c"], float(e["r0"]) * k):
		k -= 0.05
	if edit_fits(id, e["c"], float(e["r0"]) * k):
		e["k"] = k


func edit_reset() -> void:
	var o := _opts()
	o["custom"] = {}
	_edit_load(o)


## Done: the edited buttons go into the settings file (this preset's entry), as offsets from
## the nearest corner.
func edit_commit() -> void:
	var gs := GameSettings.inst()
	var o := _opts()
	var all: Dictionary = o.get("custom", {}).duplicate(true)
	var mine := {}
	var base := TouchLayout.resolve(Vector2(_W(), _H()), {"preset": o["preset"], "size": o["size"], "custom": {}},
		Touch.insets(), TouchLayout.BUTTONS.keys())
	for id in _edit_lay:
		var e: Dictionary = _edit_lay[id]
		if (e["c"] as Vector2).distance_to(base[id]["c"]) < 0.5 and absf(float(e["k"]) - 1.0) < 0.01:
			continue      # (untouched: it follows the preset)
		mine[id] = TouchLayout.to_entry(e["c"], e["k"], _sr())
	if mine.is_empty():
		all.erase(str(int(o["preset"])))
	else:
		all[str(int(o["preset"]))] = mine
	gs.set_value("touch_layout", JSON.stringify(all) if not all.is_empty() else "")
	end_edit(true)


func end_edit(saved := false) -> void:
	editing = false
	edit_saved = saved
	_edit_drag.clear()
	queue_redraw()
	var cb := _edit_done
	_edit_done = Callable()
	if cb.is_valid():
		cb.call()


func _edit_input(event: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	if event is InputEventScreenTouch:
		var p := _local(event.position)
		if event.pressed:
			for h in _edit_hits:
				if (h[0] as Rect2).has_point(p):
					match String(h[1]):
						"reset": edit_reset()
						"cancel": end_edit()
						"done": edit_commit()
						"slider":
							_edit_drag[event.index] = {"slider": true}
							_edit_slide(p)
					queue_redraw()
					return
			# a second finger while one holds a button: pinch to resize it
			for f in _edit_drag.values():
				if f.has("id"):
					_edit_drag[event.index] = {"pinch": true, "p": p}
					_pinch0 = maxf(p.distance_to(_edit_lay[f["id"]]["c"]), 1.0)
					_pinch_k0 = float(_edit_lay[f["id"]]["k"])
					return
			var best := ""
			var bd := INF
			for id in _edit_lay:
				var e: Dictionary = _edit_lay[id]
				var d := p.distance_to(e["c"]) - float(e["r0"]) * float(e["k"])
				if d < 10.0 and d < bd:
					best = id
					bd = d
			if best != "":
				_edit_sel = best
				_edit_from[best] = _edit_lay[best]["c"]
				_edit_drag[event.index] = {"id": best, "off": _edit_lay[best]["c"] - p}
		else:
			var f: Dictionary = _edit_drag.get(event.index, {})
			_edit_drag.erase(event.index)
			if f.has("id"):
				edit_drop(f["id"], _edit_lay[f["id"]]["c"])
			elif f.has("pinch"):
				edit_resize(_edit_sel, float(_edit_lay[_edit_sel]["k"]))
		queue_redraw()
	elif event is InputEventScreenDrag and _edit_drag.has(event.index):
		var p := _local(event.position)
		var f: Dictionary = _edit_drag[event.index]
		if f.has("id"):
			var e: Dictionary = _edit_lay[f["id"]]
			e["c"] = TouchLayout.clamp_in(p + f["off"], float(e["r0"]) * float(e["k"]), _sr())
		elif f.has("pinch"):
			var e: Dictionary = _edit_lay[_edit_sel]
			e["k"] = clampf(_pinch_k0 * p.distance_to(e["c"]) / _pinch0, 0.7, 1.4)
		elif f.has("slider"):
			_edit_slide(p)
		queue_redraw()


func _edit_slide(p: Vector2) -> void:
	for h in _edit_hits:
		if h[1] == "slider":
			var r: Rect2 = h[0]
			edit_resize(_edit_sel, lerpf(0.7, 1.4, clampf((p.x - r.position.x) / r.size.x, 0.0, 1.0)))


func _draw_edit() -> void:
	var W := _W()
	var H := _H()
	draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.45))
	# the grid it snaps to, faint
	var g := TouchLayout.GRID * 4.0
	var x := 0.0
	while x < W:
		draw_line(Vector2(x, 0), Vector2(x, H), Color(1, 1, 1, 0.04), 1.0)
		x += g
	var y := 0.0
	while y < H:
		draw_line(Vector2(0, y), Vector2(W, y), Color(1, 1, 1, 0.04), 1.0)
		y += g
	# the HUD's text keeps these: buttons can't go there
	for z in TouchLayout.hud_zones(Vector2(W, H), _opts(), Touch.insets()).values():
		Ui.rrect(self, z, Color(1, 1, 1, 0.04), 6.0, Color(1, 1, 1, 0.12), 1.0)
	var st: Array = TouchLayout.stick(Vector2(W, H), _opts(), Touch.insets())
	draw_arc(st[0], st[1], 0, TAU, 40, Color(1, 1, 1, 0.3), 2.0, true)
	Gfx.text_c(self, Gfx.caps(), st[0], "MOVE", Ui.tmin(), Color(1, 1, 1, 0.5))
	for id in _edit_lay:
		var e: Dictionary = _edit_lay[id]
		var r := float(e["r0"]) * float(e["k"])
		var sel: bool = id == _edit_sel
		_button(e["c"], r, String(TouchLayout.BUTTONS[id][0]), false, sel, sel, _s())
		if sel:
			draw_arc(e["c"], r + 5.0, 0, TAU, 40, Color(Ui.ACCENT_HI, 0.9), 2.0, true)
	# the panel: what to do, the selected button's size, Reset / Cancel / Done
	var pr := _edit_panel()
	_edit_hits.clear()
	# while a button is dragged the panel steps back, so you see what you're doing around it
	var dragging := false
	for f in _edit_drag.values():
		dragging = dragging or f.has("id")
	if dragging:
		Ui.rrect(self, pr, Color(Ui.INK_1, 0.35), 14.0, Color(Ui.ACCENT, 0.3), 1.0)
		Gfx.text_c(self, Gfx.font(), pr.get_center(), "Buttons can't go here", 12, Color(Gfx.TEXT_DIM, 0.7))
		return
	Ui.rrect(self, pr, Color(Ui.INK_1, 0.94), 14.0, Color(Ui.ACCENT, 0.5), 1.0)
	var px := pr.position.x + 14.0
	draw_string(Gfx.heading(), Vector2(px, pr.position.y + 24), "Edit layout", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Gfx.TEXT)
	draw_string(Gfx.font(), Vector2(px, pr.position.y + 42), "Drag a button to move it. Pinch or slide to resize.",
		HORIZONTAL_ALIGNMENT_LEFT, pr.size.x - 28.0, 12, Gfx.TEXT_DIM)
	var lab := "%s size" % String(TouchLayout.BUTTONS[_edit_sel][0]).capitalize()
	draw_string(Gfx.font(), Vector2(px, pr.position.y + 66), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT)
	var k := float(_edit_lay[_edit_sel]["k"])
	var tr := Rect2(px + 96.0, pr.position.y + 50, pr.size.x - 28.0 - 96.0 - 44.0, 24)
	_edit_hits.append([tr.grow_individual(8, 10, 8, 10), "slider"])
	Ui.rrect(self, Rect2(tr.position.x, tr.get_center().y - 2, tr.size.x, 4), Color(1, 1, 1, 0.12), 2.0)
	var kx := tr.position.x + tr.size.x * (k - 0.7) / 0.7
	Ui.rrect(self, Rect2(tr.position.x, tr.get_center().y - 2, kx - tr.position.x, 4), Ui.ACCENT, 2.0)
	draw_circle(Vector2(kx, tr.get_center().y), 9.0, Ui.ACCENT_HI)
	draw_string(Gfx.font(), Vector2(tr.end.x + 8.0, pr.position.y + 66), "%d%%" % roundi(k * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT)
	var inner := pr.size.x - 28.0 - 16.0
	var by := pr.end.y - 54.0
	var items := [["Reset to default", "reset"], ["Cancel", "cancel"], ["Done", "done"]]
	# each button as wide as its words (never "Reset to defa…"): the font steps down, and on
	# the narrowest screens the reset button says just "Reset"
	var fs := 13
	var widths := _edit_button_widths(items, fs, inner)
	while widths.is_empty() and fs > 11:
		fs -= 1
		widths = _edit_button_widths(items, fs, inner)
	if widths.is_empty():
		items[0][0] = "Reset"
		widths = _edit_button_widths(items, fs, inner)
	if widths.is_empty():
		widths = [inner / 3.0, inner / 3.0, inner / 3.0]
	var bx := px
	for i in 3:
		var bw: float = widths[i]
		var br := Rect2(bx, by, bw, 44)
		bx += bw + 8.0
		_edit_hits.append([br, items[i][1]])
		var primary: bool = items[i][1] == "done"
		Ui.rrect(self, br, Color(Ui.ACCENT, 0.9) if primary else Color(1, 1, 1, 0.06), 10.0, Color(1, 1, 1, 0.16), 1.0)
		Gfx.text_c(self, Gfx.bold(), br.get_center(), Ui.fit(Gfx.bold(), items[i][0], fs, bw - 8.0), fs, Ui.ACCENT_INK if primary else Gfx.TEXT)
