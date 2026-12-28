class_name TouchBack
extends CanvasLayer
## Phones and tablets (Touch.on): one "‹ Back" button for every screen that Esc closes or
## steps back from (Settings, Play online, the hideout and its tabs, the payout receipt, the
## pause menu, confirms, the kit editor, the demo's end screen, the online lobby...), in the
## bottom-left corner of the safe area, over every menu (layer 89: under the load curtain).
## A tap sends Esc, so each screen does exactly what its Esc does (from the title or in a
## heist). Off a menu, on a briefing / result card, it says "Menu" (Esc opens the pause menu).
## Never on the bare title (Esc there would ask to quit) or in play (the heist's own Menu).
## At the top of the hideout and in the online lobby it says "Menu" too (esc_menu.gd).
##
## The browser's back (Android's back gesture, the back button): while a screen is open the
## page holds one extra history entry; going back pops it and sends the same Esc. On the bare
## title there is no entry, so back leaves the page as usual.
## Presentation and menu input only: the simulation never sees any of this.

var game        # game.gd

## The button is up now (Ui.hint_row leaves a "Back" / "Close" Esc hint out of a phone's
## footer then: this corner is Back).
static var showing := false

const H_PX := 44.0              # the hit height (44 px: a fingertip)
const LABELS := {"Back": "Back", "Menu": "Menu"}

var _d: Node2D                  # draws the button
var _sig := ""
var _down := -1                 # the finger on it (sends Esc when it lifts on it)
var _js_cb = null               # JavaScriptBridge callback (popstate)
var _js_ok := false
var _hist := false              # the page holds our history entry
var _pop := false               # the browser went back: Esc next frame


func _ready() -> void:
	layer = 89
	_d = Node2D.new()
	add_child(_d)
	_d.draw.connect(_draw_button)


## What the corner says now: "Back", "Menu" or "" (not shown).
static func target(g) -> String:
	if g == null or not is_instance_valid(g) or g.intro != null:
		return ""
	var tc = g.get("touch_ui")
	if tc != null and tc.editing:
		return ""           # (the layout editor's own Cancel / Done)
	if g.dealing != "":
		return "Back"       # the deal curtain: Esc cancels it
	var prog = g.prog
	var over: bool = g.pause_open or g.settings_open or not g.confirm.is_empty() or g.typing_ip \
		or (g.has_method("esc_menu_open") and g.esc_menu_open())
	var hideout_top := false     # the top layer of the hideout: Esc opens the Esc menu (esc_menu.gd)
	if prog != null:
		over = over or (prog.payout_ui != null and prog.payout_ui.visible) or prog.gear_hud.editing
		if not over and prog.ui_blocking():
			var hw = g.get("hideout_world")
			hideout_top = not (hw != null and hw.active and prog.hideout.visible)    # (a station's tab: Back to walking)
			over = not hideout_top
	if g.online != null and g.online.help_open:
		over = true
	if g.get("loop_choice") != null and g.loop_choice.replaying():
		over = true
	var de = g.get_node_or_null("DemoEnd")
	if de != null and de.is_open():
		over = true
	if over:
		return "Back"
	if hideout_top:
		return "Menu"       # (Esc: Resume / Settings / Leave hideout / Exit game)
	if g.state == g.State.LOBBY:
		return "Menu" if g.net.active else "Back"     # (Esc: the lobby's menu; still joining: cancel)
	if g.state == g.State.PLAYING:
		return ""           # (the heist's own Menu button)
	if g.state == g.State.TITLE or (Ui.compact and g.state == g.State.BRIEFING):
		return ""           # (the title is the root; a phone's briefing has its own Menu button)
	return "Menu"


## The button's rect (UI px): bottom-left of the safe area, clear of the notch and home bar;
## top-left while walking the hideout or the online lobby (the move stick owns the bottom left
## there: a thumb steering the egg must never land on Menu), and over the Esc menu opened there.
func rect(label: String = "Back") -> Rect2:
	return corner_rect(label, at_top(game), Vector2(Hud.W, Hud.H))


## The button's rect for `label`, at the top left or the bottom left of a `size` canvas.
static func corner_rect(label: String, top: bool, size: Vector2) -> Rect2:
	var sr := TouchLayout.safe_rect(size, Touch.insets())
	var w := maxf(Gfx.text_w(Gfx.bold(), LABELS.get(label, label), 15) + 44.0, 88.0)
	if top:
		return Rect2(roundf(sr.position.x + 12.0), roundf(sr.position.y + 10.0), roundf(w), H_PX)
	return Rect2(roundf(sr.position.x + 12.0), roundf(sr.end.y - 8.0 - H_PX), roundf(w), H_PX)


## The walkable hideout / lobby is the screen: walked in, or its Esc menu over it (the menu's
## card and its question leave the top-left corner free; Settings and a station's tab have their own top left,
## so the button goes back to the bottom there).
static func at_top(g) -> bool:
	if g == null or not is_instance_valid(g):
		return false
	var hw = g.get("hideout_world")
	if hw == null or not hw.has_method("walking"):
		return false
	if hw.walking():
		return true
	return hw.active and hw.mode == "walk" and g.has_method("esc_menu_open") and g.esc_menu_open() \
		and not g.settings_open and g.confirm.is_empty() and not g.prog.hideout.visible     # (its Exit game question too)


## A phone under touch: the bottom strip a menu keeps free for the button (rect: 8 px over the safe
## area's bottom, 44 px tall, 8 px of air above), on a `size` canvas. 0 without touch or off a
## phone's compact UI. The hideout and Settings end their scrolled content above it.
static func foot_h(size: Vector2) -> float:
	if not Ui.compact or not Touch.on:
		return 0.0
	var sr := TouchLayout.safe_rect(size, Touch.insets())
	return (size.y - sr.end.y) + 8.0 + H_PX + 8.0


func _local(p: Vector2) -> Vector2:
	return _d.get_global_transform_with_canvas().affine_inverse() * p


func _input(event: InputEvent) -> void:
	if not Touch.on or game == null or not is_instance_valid(game):
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		Touch.note(event)       # (a tap here is a finger: the Esc it sends must not read as a keyboard)
	var t := target(game)
	if t == "":
		_down = -1
		return
	var r := rect(t).grow(6.0)
	if event is InputEventScreenTouch:
		var p := _local(event.position)
		if event.pressed and r.has_point(p) and _down < 0:
			_down = event.index
			_d.queue_redraw()
			get_viewport().set_input_as_handled()
		elif not event.pressed and event.index == _down:
			_down = -1
			_d.queue_redraw()
			get_viewport().set_input_as_handled()
			if r.grow(16.0).has_point(p):
				press()
	elif event is InputEventScreenDrag and event.index == _down:
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and r.has_point(_local(event.position)):
		# the mouse click a browser / the engine makes from the same finger: never reaches the
		# screen under the button (a card there would be picked too)
		get_viewport().set_input_as_handled()
		if event.device != InputEvent.DEVICE_ID_EMULATION and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			press()        # (a real mouse on a touch screen)


## Back: the Esc the open screen already handles.
func press() -> void:
	Ui.send_key(KEY_ESCAPE)


func _process(_delta: float) -> void:
	if game != null and not is_instance_valid(game):
		queue_free()       # (its game left: a test building another)
		game = null
	if game == null or not Touch.on:
		showing = false
		return
	var t := target(game)
	showing = t != ""
	if _pop:
		_pop = false
		press()        # the browser's back: one screen back (in play or on a card: the pause menu)
		return         # (the history entry comes back next frame if a screen is still up)
	var sig := "%s|%s|%s|%d" % [t, rect(t) if t != "" else Rect2(), _down >= 0, int(Ui.compact)]
	if sig != _sig:
		_sig = sig
		_d.queue_redraw()
	_history(t)


func _draw_button() -> void:
	var t := target(game) if Touch.on and game != null else ""
	if t == "":
		return
	var r := rect(t)
	var on := _down >= 0
	Ui.rrect(_d, r, Color(Ui.ACCENT, 0.92) if on else Color(Ui.INK_2, 0.94), r.size.y / 2.0,
		Color(Ui.ACCENT_HI, 0.9) if on else Color(1, 1, 1, 0.22), 1.5)
	var col := Ui.ACCENT_INK if on else Gfx.TEXT
	var label: String = LABELS.get(t, t)
	var tw := Gfx.text_w(Gfx.bold(), label, 15)
	var x := r.get_center().x - (tw + 14.0) / 2.0
	var cy := r.get_center().y
	if t == "Back":      # a chevron (the fonts have no "‹" at every weight)
		_d.draw_polyline(PackedVector2Array([Vector2(x + 7, cy - 6), Vector2(x + 1, cy), Vector2(x + 7, cy + 6)]), col, 2.2, true)
	else:                # Menu: three short lines
		for i in 3:
			_d.draw_line(Vector2(x, cy - 5 + i * 5), Vector2(x + 9, cy - 5 + i * 5), col, 1.8, true)
	_d.draw_string(Gfx.bold(), Vector2(x + 14.0, cy + 15 * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)


# ---------------------------------------------------------------- the browser's back

## One history entry while anything but the bare title is up (a screen, a briefing, a heist);
## the browser's back pops it (-> Esc). Back on the bare title leaves the page.
func _history(t: String) -> void:
	if not OS.has_feature("web"):
		return
	var want: bool = t != "" or (game.state != game.State.TITLE and game.intro == null)
	if not _js_ok:
		_js_ok = true
		JavaScriptBridge.eval("""(function () {
			if (window.__echoBack) return;
			var s = window.__echoBack = { pushed: false, ignore: 0, cb: null, pops: 0 };
			window.addEventListener('popstate', function () {
				if (s.ignore > 0) { s.ignore--; return; }
				if (s.pushed) { s.pushed = false; s.pops++; if (s.cb) s.cb(); }
			});
			s.want = function (on) {
				if (on && !s.pushed) { history.pushState({ echoBack: 1 }, ''); s.pushed = true; }
				else if (!on && s.pushed) { s.pushed = false; s.ignore++; history.back(); }
			};
		})()""", true)
		_js_cb = JavaScriptBridge.create_callback(_on_popstate)
		var s = JavaScriptBridge.get_interface("__echoBack")
		if s != null:
			s.cb = _js_cb
	if want != _hist:
		_hist = want
		JavaScriptBridge.eval("window.__echoBack && window.__echoBack.want(%s)" % ("true" if want else "false"), true)


func _on_popstate(_args) -> void:
	_hist = false       # (the page dropped the entry; it comes back next frame if still wanted)
	_pop = true
