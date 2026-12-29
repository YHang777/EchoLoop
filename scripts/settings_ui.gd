extends Control
## The Settings menu: GRAPHICS / AUDIO / CONTROLS / GAMEPLAY / COMFORT (+ TOUCH on a phone), drawn in code with the
## hideout's look (gfx.gd: near-black panels, one amber accent, Bahnschrift / Segoe).
## Opens from the title, the lobby, the briefing, the Esc menu and the hideout.
## Keyboard: Q / E tabs, W / S select, A / D change, ENTER use, R reset tab, ESC back.
## Gamepad: LB / RB tabs, D-pad, A use, X clear binding, Y reset tab, B back.
## Mouse: hover, click, drag sliders, wheel scrolls. Changes apply at once; display
## changes ask "Keep these settings?" and revert after 15 s.

# (vars, not consts: a phone's compact canvas re-lays them out to its own size, _fit_compact)
var W := 1152.0
var H := 648.0
var LIST := Rect2(32, 136, 712, 448)
var SIDE := Rect2(760, 136, 360, 448)
var ROW_H := 38.0             # ~63 px at 1080p: rows breathe; the focused row's detail is on the right
const SEC_H := 34.0
var CTRL_X := 384.0            # widget column (list-local x)
const CTRL_W := 304.0
const CHIP_W := 96.0
const CHIP_GAP := 8.0

var settings                   # GameSettings
var tab := 0
var sel := [0, 0, 0, 0, 0, 0]
var col := 0                   # binding slot under the cursor: 0 key, 1 alternate, 2 gamepad
var scroll := 0.0
var _scroll_to := 0.0
var listening := false
var _listen_at := 0.0
var _on_close: Callable
var _foot: Array = []          # the footer's hints as drawn: a tap or click on one is its key ("Back" = Esc)
var _t0 := 0.0
var _toast := ""
var _toast_t := -10.0
var _toast_bad := false
var _reset_armed := -10.0
var _list: Control
var _top: Control              # above the list: the display revert prompt
var _hits: Array = []          # [Rect2, kind, data] in UI coordinates
var _drag := ""                # slider row id being dragged
## Graphics options: what each costs in frame rate, 0 (free) .. 3 (heavy), in plain words.
const FPS_COST := {
	"display_mode": [0, "Free. Exclusive fullscreen can add a few fps on laptops."],
	"monitor": [0, "Free."],
	"resolution": [2, "More pixels cost fps on laptops. Render scale is the gentler lever."],
	"vsync": [0, "Free. On or Adaptive keeps laptops cooler and quieter."],
	"fps_limit": [0, "A lower cap saves battery and heat; the game runs the same."],
	"render_scale": [3, "The biggest saver: on a laptop, lower this first (80% looks close to full)."],
	"upscaler": [1, "FSR 1.0 is nearly free. FSR 2.2 costs fps on laptops."],
	"aa": [2, "MSAA 4x / 8x costs fps on laptops. FXAA and SMAA are cheap."],
	"preset": [2, "Low or Medium suits laptops and built-in graphics."],
	"shadows": [3, "Costs fps on laptops. Low keeps the lamps' shadows for far less."],
	"shadow_distance": [1, "A shorter distance saves a little in big rooms."],
	"ssao": [2, "Costs fps on laptops. Off looks flatter but runs smoother."],
	"glow": [1, "Cheap on graphics cards, a few fps on built-in graphics."],
	"vol_fog": [3, "Costs fps on laptops. Low keeps the beams for less."],
	"particles": [1, "Cheap. Low turns off the HUD sparkles too."],
	"reflections": [2, "Screen-space reflections cost fps on laptops; probes are cheap."],
	"gi": [3, "The most expensive option. Keep it Off on laptops."],
	"fov": [1, "A wider view draws a little more of the room."],
	"film_grain": [0, "Nearly free."],
	"brightness": [0, "Free."],
	"fps_counter": [0, "Nearly free."],
}

var _bumped := {}              # row id -> [Gfx.now() of its last change, the direction]: the control's pop


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	_list = Control.new()
	_list.position = LIST.position
	_list.size = LIST.size
	_list.clip_contents = true
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.draw.connect(_draw_list)
	add_child(_list)
	_top = Control.new()
	_top.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.draw.connect(_draw_top)
	add_child(_top)
	Gfx.keep_centered(self)     # any aspect: the 16:9 menu centred, its backdrop to the edges


func open(on_close := Callable(), t := -1) -> void:
	_on_close = on_close
	if t >= 0:
		tab = t
	visible = true
	listening = false
	_t0 = Gfx.now()
	_toast = ""
	_snap_scroll()
	var g = settings.game
	_opened_in = [g.state_name(), int(g.loop_no)] if g != null and is_instance_valid(g) else ["", 0]


var _opened_in: Array = ["", 0]       # [state, loop] when Settings opened (online: did the crew start a loop since?)


## Online, the crew started a loop while this player sat in Settings: "" when not.
func crew_started_text() -> String:
	var g = settings.game
	if g == null or not is_instance_valid(g) or not g.net.active or g.state_name() != "PLAYING":
		return ""
	if String(_opened_in[0]) == "PLAYING" and int(_opened_in[1]) == int(g.loop_no):
		return ""
	var how := "Tap ✕ to jump in" if Touch.on and Touch.last else ("%s to jump in" % (settings.menu_glyph("ESC") if settings.using_pad else "Esc"))
	return "Your crew started loop %d  ·  %s" % [int(g.loop_no), how]


func close() -> void:
	if _bug != null:
		_bug.close()
	if settings.revert_until >= 0.0:
		settings.keep_display()
	visible = false
	listening = false
	_drag = ""
	settings.save_file()
	var cb := _on_close
	_on_close = Callable()
	if cb.is_valid():
		cb.call()


func _process(delta: float) -> void:
	if not visible:
		return
	_fit_compact()
	scroll = lerpf(scroll, _scroll_to, 1.0 - exp(-delta * 18.0))
	queue_redraw()
	_list.queue_redraw()
	_top.queue_redraw()


## A phone (Ui.compact): the menu fills the small screen: one full-width list of 46 px rows
## under a short header, the focused row's description in the header, no side panel.
## Under touch the list ends over the corner "‹ Back" button's strip (TouchBack.foot_h, as the
## hideout does), so the button never sits on a section heading or a row; the footer's pills
## share that strip, beside the button, above the safe area's bottom (the gesture bar).
func _fit_compact() -> void:
	var foot := maxf(52.0, TouchBack.foot_h(size))
	if not Ui.compact or (W == size.x and H == size.y and foot == _foot_hc):
		return
	W = size.x
	H = size.y
	_foot_hc = foot
	LIST = Rect2(10, 84, W - 20, H - 84 - foot)
	SIDE = Rect2()
	ROW_H = 46.0
	CTRL_X = LIST.size.x - CTRL_W - 26.0
	_list.position = LIST.position
	_list.size = LIST.size


var _press_at := Vector2.INF     # a phone: where a row tap began (a drag scrolls instead)
var _foot_hc := 52.0             # a phone: the bottom strip under the list (the footer, the corner Back)


func _rows() -> Array:
	return settings.rows_in(tab)


func _cur() -> Dictionary:
	var rs := _rows()
	if rs.is_empty():
		return {}
	sel[tab] = clampi(sel[tab], 0, rs.size() - 1)
	return rs[sel[tab]]


## The list layout: [y, kind ("sec" / "row"), data] in list coordinates (before scrolling).
func _layout() -> Array:
	var out: Array = []
	var y := 0.0
	var last := ""
	if tab == 0 and Ui.lite and not Touch.on:      # the browser on built-in graphics: how to get the fast GPU, first
		out.append([y, "notice", null])
		y += NOTICE_H
	for r in _rows():
		if r["section"] != last:
			last = r["section"]
			out.append([y, "sec", r["section"]])
			y += SEC_H
		out.append([y, "row", r])
		y += ROW_H
	out.append([y, "end", null])
	return out


func _row_y(id: String) -> float:
	for e in _layout():
		if e[1] == "row" and e[2]["id"] == id:
			return e[0]
	return 0.0


func _content_h() -> float:
	var l := _layout()
	return l[-1][0] + 8.0


func _snap_scroll() -> void:
	var c := _cur()
	if c.is_empty():
		return
	var y := _row_y(c["id"])
	var maxs := maxf(_content_h() - LIST.size.y, 0.0)
	if sel[tab] == 0:
		_scroll_to = 0.0
	elif y - SEC_H < _scroll_to:
		_scroll_to = y - SEC_H
	elif y + ROW_H + 10 > _scroll_to + LIST.size.y:
		_scroll_to = y + ROW_H + 10 - LIST.size.y
	_scroll_to = clampf(_scroll_to, 0.0, maxs)


func _sound(name: String, db := -12.0, pitch := 1.4) -> void:
	var g = settings.game
	if g != null and is_instance_valid(g) and g.has_method("_play_ui"):
		g._play_ui(name, db, pitch)


func toast(s: String, bad := false) -> void:
	_toast = s
	_toast_t = Gfx.now()
	_toast_bad = bad


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if not visible:
		return
	get_viewport().set_input_as_handled()
	settings._input(event)        # keeps "Last device used" current (glyphs)
	if event is InputEventMouse:
		event = make_input_local(event)
	if _bug != null and _bug.visible:      # the bug report card (scripts/bug_report_ui.gd) is up: it has the input
		_bug.handle(event)
		return
	if settings.revert_until >= 0.0:
		_revert_input(event)
		return
	if listening:
		_listen_input(event)
		return
	if event is InputEventMouseMotion:
		if _drag != "":
			_drag_to(_drag, event.position.x)
			return
		if Ui.compact:      # a phone: a finger dragging the list scrolls it (no hover)
			if (event.button_mask & MOUSE_BUTTON_MASK_LEFT) and _press_at != Vector2.INF:
				var maxs := maxf(_content_h() - LIST.size.y, 0.0)
				_scroll_to = clampf(_scroll_to - event.relative.y, 0.0, maxs)
				scroll = _scroll_to
				if event.position.distance_to(_press_at) > 12.0:
					_press_at = Vector2(-1e9, -1e9)     # (a drag: no tap on release)
			return
		for h in _hits:
			if h[1] in ["row", "chip"] and (h[0] as Rect2).has_point(event.position):
				_select(h[2]["i"], h[2].get("col", -1))
		return
	if event is InputEventMouseButton:
		_mouse_button(event)
		return
	var k := _menu_key(event)
	if k < 0:
		return
	handle_key(k)


## A menu key (keyboard, gamepad or a tapped footer hint): Esc closes, back to whatever opened it.
func handle_key(k: int) -> void:
	var c := _cur()
	var n := _rows().size()
	match k:
		KEY_ESCAPE:
			close()
			_sound("lever", -10.0, 0.9)
		KEY_Q, KEY_PAGEUP:
			_set_tab(posmod(tab - 1, settings.TABS.size()))
		KEY_E, KEY_PAGEDOWN, KEY_TAB:
			_set_tab(posmod(tab + 1, settings.TABS.size()))
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
			if k - KEY_1 < settings.TABS.size():
				_set_tab(k - KEY_1)
		KEY_W, KEY_UP:
			sel[tab] = posmod(sel[tab] - 1, n)
			_moved()
		KEY_S, KEY_DOWN:
			sel[tab] = posmod(sel[tab] + 1, n)
			_moved()
		KEY_A, KEY_LEFT:
			_horizontal(c, -1)
		KEY_D, KEY_RIGHT:
			_horizontal(c, 1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_activate(c)
		KEY_BACKSPACE, KEY_DELETE:
			if c.get("type") == "bind":
				settings.bind(c["id"], col, "")
				_sound("drop", -10.0, 1.0)
		KEY_R:
			if Gfx.now() - _reset_armed < 2.5:
				settings.reset_tab(tab)
				_reset_armed = -10.0
				toast("%s reset to defaults." % String(settings.TABS[tab]).capitalize())
				_sound("unlock", -10.0, 1.2)
			else:
				_reset_armed = Gfx.now()
				toast("Press again to reset %s to defaults." % settings.TABS[tab])


static func _key_event(kc: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = kc as Key
	e.keycode = kc as Key
	e.pressed = true
	return e


## Keys from the keyboard or a gamepad (D-pad = arrows, A = Enter, B = Esc, LB / RB = tabs,
## X = clear a binding, Y = reset the tab).
func _menu_key(event: InputEvent) -> int:
	if event is InputEventKey and event.pressed:
		var k: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if event.echo and k not in [KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT, KEY_W, KEY_S, KEY_UP, KEY_DOWN]:
			return -1
		return k
	if event is InputEventJoypadButton and event.pressed:
		return {JOY_BUTTON_DPAD_UP: KEY_UP, JOY_BUTTON_DPAD_DOWN: KEY_DOWN, JOY_BUTTON_DPAD_LEFT: KEY_LEFT,
			JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT, JOY_BUTTON_A: KEY_ENTER, JOY_BUTTON_B: KEY_ESCAPE, JOY_BUTTON_START: KEY_ESCAPE,
			JOY_BUTTON_LEFT_SHOULDER: KEY_Q, JOY_BUTTON_RIGHT_SHOULDER: KEY_E, JOY_BUTTON_X: KEY_BACKSPACE,
			JOY_BUTTON_Y: KEY_R}.get(event.button_index, -1)
	return -1


func _moved() -> void:
	_snap_scroll()
	_sound("lever", -16.0, 1.7)


func _select(i: int, c := -1) -> void:
	if i != sel[tab]:
		sel[tab] = i
		_sound("ui_hover", 0.0, 1.0)
	if c >= 0:
		col = c


func _set_tab(t: int) -> void:
	tab = t
	_t0 = Gfx.now() - 0.1
	_snap_scroll()
	_sound("ui_swipe", 0.0, 1.0)


func _horizontal(c: Dictionary, dir: int) -> void:
	if c.is_empty():
		return
	match c["type"]:
		"bind":
			col = clampi(col + dir, 0, 2)
			_sound("lever", -16.0, 1.7)
		"button":
			pass
		_:
			_change(c["id"], dir)


func _change(id: String, dir: int) -> void:
	var why: String = settings.disabled_reason(id)
	if why != "":
		toast(why + ".", true)
		_sound("ui_buzz", 0.0, 1.0)          # locked: a soft buzz
		return
	var before = settings.get_v(id)
	settings.step(id, dir)
	if settings.get_v(id) != before:
		_bumped[id] = [Gfx.now(), dir]
		match String(settings.row(id).get("type", "")):
			"toggle":
				_sound("ui_on" if settings.get_b(id) else "ui_off", 0.0, 1.0)
			"slider":
				_slider_tick(id)
			_:
				_sound("lever", -12.0, 1.5 if dir > 0 else 1.25)


func _activate(c: Dictionary) -> void:
	if c.is_empty():
		return
	match c["type"]:
		"bind":
			listening = true
			_listen_at = Gfx.now()
			_sound("button", -10.0, 1.4)
		"button":
			if c["id"] == "touch_edit":
				_edit_touch_layout()
				return
			if c["id"] == "bug_report":
				open_bug_report()
				return
			settings.reset_binds()
			toast("Bindings reset to defaults.")
			_sound("unlock", -10.0, 1.2)
		"toggle":
			_change(c["id"], 1)
		_:
			_change(c["id"], 1)


func _mouse_button(e: InputEventMouseButton) -> void:
	if not e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT and _drag != "":
			_drag = ""
			settings.save_file()
		elif Ui.compact and e.button_index == MOUSE_BUTTON_LEFT and _press_at.x > -1e8 and _press_at != Vector2.INF:
			_tap_row(_press_at)       # a phone: a row acts on release, unless the finger dragged
		_press_at = Vector2.INF
		return
	if Ui.compact and e.button_index == MOUSE_BUTTON_LEFT:
		_press_at = e.position
	if e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if LIST.has_point(e.position):
			var maxs := maxf(_content_h() - LIST.size.y, 0.0)
			_scroll_to = clampf(_scroll_to + (-60.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 60.0), 0.0, maxs)
		return
	if e.button_index == MOUSE_BUTTON_RIGHT:
		close()
		return
	if e.button_index != MOUSE_BUTTON_LEFT:
		return
	var fk := Ui.hint_key_at(_foot, e.position)
	if fk > 0:
		_press_at = Vector2.INF     # (not a row tap on release)
		handle_key(fk)              # the footer's "Back" is Esc: the same close() from the title or a heist
		return
	for j in range(_hits.size() - 1, -1, -1):     # widgets were added after their row: they win
		var h: Array = _hits[j]
		if not (h[0] as Rect2).has_point(e.position):
			continue
		match h[1]:
			"tab":
				_set_tab(h[2])
				return
			"close":
				close()
				return
			"chip":
				_select(h[2]["i"], h[2]["col"])
				_activate(_cur())
				return
			"slider":
				_select(h[2]["i"])
				_drag = h[2]["id"]
				_drag_to(_drag, e.position.x)
				return
			"arrow":
				_select(h[2]["i"])
				_change(h[2]["id"], h[2]["dir"])
				return
			"row":
				if Ui.compact:
					return        # (on release: _tap_row)
				_select(h[2]["i"])
				var c := _cur()
				if c["type"] in ["toggle", "button"]:
					_activate(c)
				return


## Settings > Gameplay > Help > Copy bug report: the card that shows the report, then copies
## it (scripts/bug_report_ui.gd, made on first use: nothing extra compiles at start).
var _bug: Control = null


func open_bug_report() -> void:
	if _bug == null:
		_bug = load("res://scripts/bug_report_ui.gd").new()
		_bug.menu = self
		add_child(_bug)
	_bug.open(load("res://scripts/bug_report.gd").build(settings.game))
	_sound("button", -10.0, 1.4)


## Settings > Touch > Edit layout: the menu steps aside for the layout editor (scripts/
## touch_controls.gd) and comes back when it closes.
func _edit_touch_layout() -> void:
	var g = settings.game
	var tc = g.get("touch_ui") if g != null and is_instance_valid(g) else null
	if tc == null:
		toast("The layout editor needs the touch controls.", true)
		return
	visible = false
	tc.begin_edit(func() -> void:
		visible = true
		_t0 = Gfx.now()
		toast("Layout saved." if tc.edit_saved else "Layout unchanged."))
	_sound("button", -10.0, 1.4)


func _tap_row(p: Vector2) -> void:
	for j in range(_hits.size() - 1, -1, -1):
		var h: Array = _hits[j]
		if h[1] == "row" and (h[0] as Rect2).has_point(p):
			_select(h[2]["i"])
			var c := _cur()
			if c["type"] in ["toggle", "button"]:
				_activate(c)
			return


func _drag_to(id: String, x: float) -> void:
	var r: Dictionary = settings.row(id)
	var x0 := LIST.position.x + CTRL_X
	var k := clampf((x - x0) / (CTRL_W - 70.0), 0.0, 1.0)
	var v: float = r["min"] + (r["max"] - r["min"]) * k
	v = snappedf(v, r["step"])
	if absf(v - settings.get_f(id)) > 0.0001:
		settings.set_value(id, v, false)
		_bumped[id] = [Gfx.now(), 1]
		_slider_tick(id)


## A slider's tick, pitched by where it sits (low = low, full = bright).
func _slider_tick(id: String) -> void:
	var r: Dictionary = settings.row(id)
	var k: float = (settings.get_f(id) - float(r["min"])) / maxf(0.001, float(r["max"]) - float(r["min"]))
	_sound("ui_slider", 0.0, 0.75 + 0.75 * k)


func _listen_input(event: InputEvent) -> void:
	var c := _cur()
	if c.is_empty() or c.get("type") != "bind":
		listening = false
		return
	var pad_slot := col == 2
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode
		if k == KEY_ESCAPE:
			listening = false
			return
		if k == KEY_BACKSPACE or k == KEY_DELETE:
			settings.bind(c["id"], col, "")
			listening = false
			return
		if pad_slot:
			toast("Press a gamepad button for this slot.", true)
			return
		if k in settings.RESERVED_KEYS:
			toast("That key opens the menu: it can't be bound.", true)
			return
		_assign(c, settings.event_code(event))
		return
	if event is InputEventMouseButton and event.pressed:
		if Gfx.now() - _listen_at < 0.15:
			return          # the click that started listening
		if event.button_index == MOUSE_BUTTON_LEFT and Ui.hint_key_at(_foot, event.position) in [KEY_ESCAPE, KEY_BACKSPACE]:
			_listen_input(_key_event(Ui.hint_key_at(_foot, event.position)))      # (the footer's Cancel / Clear slot)
			return
		if pad_slot:
			toast("Press a gamepad button for this slot.", true)
			return
		_assign(c, settings.event_code(event))
		return
	if (event is InputEventJoypadButton and event.pressed) or event is InputEventJoypadMotion:
		var code: String = settings.event_code(event)
		if code == "":
			return
		if not pad_slot:
			if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B:
				listening = false
			return
		if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START:
			listening = false
			return
		_assign(c, code)


func _assign(c: Dictionary, code: String) -> void:
	if code == "":
		return
	listening = false
	var taken: String = settings.bind(c["id"], col, code)
	_sound("button", -8.0, 1.6)
	if taken != "" and taken != c["id"]:
		toast("%s was on %s, which is now unbound." % [settings.code_label(code), settings.action_label(taken)], true)


func _revert_input(event: InputEvent) -> void:
	var k := _menu_key(event)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for h in _hits:
			if (h[0] as Rect2).has_point(event.position):
				if h[1] == "keep":
					k = KEY_ENTER
				elif h[1] == "revert":
					k = KEY_ESCAPE
	if k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		settings.keep_display()
		toast("Display settings kept.")
	elif k == KEY_ESCAPE:
		settings.revert_display()
		toast("Display settings reverted.")


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	Gfx.font_context(get_instance_id())     # (its own shaped-text cache: Gfx.font_context)
	_draw_body()
	Gfx.font_context_end()


func _draw_body() -> void:
	_hits = _hits.filter(func(h): return h[1] in ["row", "chip", "slider", "arrow", "keep", "revert"])
	var a := Ui.ease_out((Gfx.now() - _t0) / Ui.MED)
	var in_game: bool = settings.game != null and is_instance_valid(settings.game) and settings.game.state_name() not in ["TITLE", "LOBBY"]
	# in a heist the (blurred) scene shows through a hint (brightness / FOV preview), but the
	# HUD's words (the heist name, the timer, the feed) must not read through the header
	var full := Gfx.bleed(self, Rect2(0, 0, W, H))
	if in_game:
		draw_rect(full, Color(Ui.INK_0, 0.95))
		Ui.vfade(self, Rect2(full.position.x, full.position.y, full.size.x, 230), Color(Ui.INK_0, 1.0))
		Ui.vfade(self, Rect2(full.position.x, full.end.y - 120, full.size.x, 120), Color(Ui.INK_0, 1.0), true)
	else:
		Ui.backdrop(self, full)
	if Ui.compact:
		_draw_header_compact()
	else:
		_draw_header()
	_draw_tabs()
	Ui.panel(self, LIST, 1, 1.0, Color(0, 0, 0, 0), Ui.R_LG)
	draw_set_transform(Vector2(0, (1.0 - a) * 8.0))
	if not Ui.compact:
		_draw_side(a)
	draw_set_transform(Vector2.ZERO)
	_draw_scrollbar()
	_draw_footer()


func _draw_top() -> void:
	_hits = _hits.filter(func(h): return h[1] not in ["keep", "revert"])
	# toasts on the top layer: above the list (a keycap never shows through the text)
	if _toast != "":
		Ui.toast(_top, Vector2(LIST.get_center().x, LIST.end.y - 30), _toast, Gfx.DANGER if _toast_bad else Gfx.GOOD,
			Gfx.now() - _toast_t, 2.8)
	if settings.revert_until >= 0.0:
		_draw_revert(_top)
	var go := crew_started_text()
	if go != "":
		# (the client sat in Settings when the host started: the loop runs behind this menu)
		var pulse := 0.85 + 0.15 * sin(Gfx.now() * 4.0) if not Ui.calm_motion else 1.0
		var at := Vector2(W / 2.0, 48.0) if not Ui.compact else Vector2(LIST.get_center().x, LIST.end.y - 72.0)
		Gfx.pill(_top, at, go, 14, Color(Ui.INK_1, 0.96), Color(Gfx.GOLD, pulse), 12.0)


## A phone's header: the title and the close button in one short row, the focused row's
## description beside the title (the desktop's side panel).
func _draw_header_compact() -> void:
	Ui.display(self, Vector2(16, 36), "Settings", 26, Gfx.TEXT)
	var close_r := Rect2(W - 54, 8, 44, 44)
	_hits.append([close_r, "close", null])
	Ui.rrect(self, close_r.grow(-4), Color(1, 1, 1, 0.06), 18, Color(1, 1, 1, 0.16), 1)
	draw_line(close_r.get_center() + Vector2(-6, -6), close_r.get_center() + Vector2(6, 6), Gfx.TEXT, 1.8, true)
	draw_line(close_r.get_center() + Vector2(6, -6), close_r.get_center() + Vector2(-6, 6), Gfx.TEXT, 1.8, true)
	var c := _cur()
	if not c.is_empty():
		var x := 150.0
		var desc: String = settings.row_desc(String(c["id"]), true) if c.has("id") else String(c.get("desc", ""))
		draw_multiline_string(Gfx.font(), Vector2(x, 22), desc, HORIZONTAL_ALIGNMENT_LEFT, W - 70 - x, 12, 2, Gfx.TEXT_DIM.lightened(0.15))


func _draw_header() -> void:
	var tw := Ui.header(self, Vector2(32, 34), "MENU", "Settings")
	var g = settings.game
	if g != null and is_instance_valid(g) and g.net.active and g.state_name() == "PLAYING" and crew_started_text() == "":
		var s := "ONLINE  ·  THE LOOP KEEPS RUNNING"
		Ui.badge(self, Vector2(32 + tw + 24 + Ui.eyebrow_w(s) / 2.0 + 8, 56), s, Gfx.GOLD)
	# right: renderer + live frame rate (handy while tuning graphics)
	var fps := "%d FPS" % Engine.get_frames_per_second()
	var x := W - 32.0
	var close_r := Rect2(x - 32, 30, 32, 32)
	_hits.append([close_r, "close", null])
	Ui.rrect(self, close_r, Color(1, 1, 1, 0.05), 16, Color(1, 1, 1, 0.14), 1)
	draw_line(close_r.get_center() + Vector2(-5, -5), close_r.get_center() + Vector2(5, 5), Gfx.TEXT_DIM, 1.6, true)
	draw_line(close_r.get_center() + Vector2(5, -5), close_r.get_center() + Vector2(-5, 5), Gfx.TEXT_DIM, 1.6, true)
	x -= 52
	var w1 := maxf(Gfx.text_w(Gfx.display(), "000 FPS", 20), Ui.eyebrow_w("FRAME RATE"))
	Ui.eyebrow(self, Vector2(x - w1, 34), "FRAME RATE")
	Ui.display(self, Vector2(x - w1, 60), fps, 20, Gfx.TEXT)
	x -= w1 + 20
	draw_rect(Rect2(x, 24, 1, 42), Color(1, 1, 1, 0.08))
	x -= 20
	var gpu := String(RenderingServer.get_video_adapter_name()).replace(" with Max-Q Design", "").replace("(R)", "").replace("(TM)", "")
	var api := _api_name()
	var rw := minf(maxf(maxf(Gfx.text_w(Gfx.heading(), api, 17), Gfx.text_w(Gfx.font(), gpu, 12)), Ui.eyebrow_w("RENDERER")), 280)
	Ui.eyebrow(self, Vector2(x - rw, 34), "RENDERER")
	draw_string(Gfx.heading(), Vector2(x - rw, 56), api, HORIZONTAL_ALIGNMENT_LEFT, 280, 17, Gfx.TEXT)
	draw_string(Gfx.font(), Vector2(x - rw, 76), gpu, HORIZONTAL_ALIGNMENT_LEFT, 280, 12, Gfx.TEXT_DIM)


func _api_name() -> String:
	var drv := String(RenderingServer.get_current_rendering_driver_name())
	var m := String(RenderingServer.get_current_rendering_method())
	var d: String = {"vulkan": "Vulkan", "d3d12": "Direct3D 12", "opengl3": "OpenGL", "metal": "Metal"}.get(drv, drv.capitalize())
	var mm: String = {"forward_plus": "Forward+", "mobile": "Mobile", "gl_compatibility": "Compatibility"}.get(m, m)
	return "%s %s" % [d, mm] if d != "" else "Headless"


func _draw_tabs() -> void:
	var hits := Ui.tabs(self, 16.0 if Ui.compact else 32.0, 70.0 if Ui.compact else 108.0, settings.TABS, tab, "settings_tabs", [], 0.0, Gfx.bleed(self, Rect2(0, 0, W, H)), [], true)
	for i in hits.size():
		_hits.append([hits[i], "tab", i])


func _draw_scrollbar() -> void:
	var ch := _content_h()
	if ch <= LIST.size.y:
		return
	var tr := Rect2(LIST.end.x - 8, LIST.position.y + 10, 4, LIST.size.y - 20)
	Ui.rrect(self, tr, Color(1, 1, 1, 0.05), 2)
	var k := LIST.size.y / ch
	var t := scroll / (ch - LIST.size.y)
	var hgt := tr.size.y * k
	Ui.rrect(self, Rect2(tr.position.x, tr.position.y + (tr.size.y - hgt) * t, 4, hgt), Color(1, 1, 1, 0.24), 2)


func _draw_list() -> void:
	_hits = _hits.filter(func(h): return h[1] not in ["row", "chip", "slider", "arrow"])
	var ci := _list
	var a := clampf((Gfx.now() - _t0) * 6.0, 0.0, 1.0)
	var off := Vector2(0, -scroll + (1.0 - a) * 6.0)
	var cur := _cur()
	var i := -1
	for e in _layout():
		var y: float = e[0] + off.y
		if e[1] == "row":
			i += 1
		if y > LIST.size.y + 4 or y < -ROW_H - 4:
			continue
		match e[1]:
			"sec":
				_draw_section(ci, y, e[2])
			"notice":
				_draw_gpu_notice(ci, y)
			"row":
				_draw_row(ci, y, e[2], i, e[2] == cur, a)
	# a row cut by the list's edge fades into the panel (no stray widget peeking out)
	var more := _content_h() - LIST.size.y
	if more > 0.0 and scroll < more - 1.0:
		Ui.vfade(ci, Rect2(6, LIST.size.y - 32, LIST.size.x - 22, 30), Color(Ui.INK_1.darkened(0.12), 0.97), true)
	if more > 0.0 and scroll > 1.0:
		Ui.vfade(ci, Rect2(6, 2, LIST.size.x - 22, 18), Color(Ui.INK_1.lightened(0.07), 0.9))


func _draw_section(ci: CanvasItem, y: float, text: String) -> void:
	# a small icon in the HUD's line style leads each header (not in the lite UI: no extra draws)
	var ic := Ui.icon_for(text) if not Ui.lite else ""
	var ix := 0.0
	if ic != "":
		Ui.glyph(ci, ic, Vector2(27, y + 20), 13.0, Color(Gfx.GOLD, 0.85))
		ix = 20.0
	Ui.eyebrow(ci, Vector2(20 + ix, y + 24), text, Color(Gfx.GOLD, 0.9))
	var tw := Ui.eyebrow_w(text) + ix
	var binds := text == "KEY BINDINGS"
	var rule_end := (CTRL_X - 8.0) if binds else (LIST.size.x - 28.0)     # the rule stops before the column headers
	Ui.hfade(ci, Rect2(20 + tw + 12, y + 20, rule_end - 20 - tw - 12, 1), Color(1, 1, 1, 0.1))
	if binds:
		for c in 3:
			var cx := CTRL_X + c * (CHIP_W + CHIP_GAP) + CHIP_W / 2.0
			var s: String = ["KEY", "ALTERNATE", "GAMEPAD"][c]
			Gfx.text_c(ci, Gfx.caps(), Vector2(cx, y + 20), s, 11, Gfx.TEXT_DIM.lightened(0.1))


func _hit(r: Rect2, kind: String, data) -> void:
	var g := Rect2(r.position + LIST.position, r.size).intersection(LIST)
	if g.size.x > 0 and g.size.y > 0:
		_hits.append([g, kind, data])


func _draw_row(ci: CanvasItem, y: float, r: Dictionary, i: int, on: bool, _a: float) -> void:
	var id: String = r["id"]
	var rr := Rect2(8, y, LIST.size.x - 22, ROW_H - 2)
	_hit(rr, "row", {"i": i})
	var why: String = settings.disabled_reason(id)
	var dis := why != ""
	var k := Ui.glide(["set_row", tab, i], 1.0 if on else 0.0, 22.0)
	Ui.row_select(ci, rr, k)
	var lc := (Color(Gfx.TEXT, 0.8).lerp(Gfx.TEXT, k)) if not dis else Color(Gfx.TEXT_DIM, 0.6)
	ci.draw_string(Gfx.font(), Vector2(24 + 3 * k, y + 23), r["label"], HORIZONTAL_ALIGNMENT_LEFT, CTRL_X - 40, 14, lc)
	if settings.smooth_lowered(id):
		# smooth mode shows a lighter value here than the saved one: say so (changing it wins)
		var lw := minf(Gfx.text_w(Gfx.font(), String(r["label"]), 14), CTRL_X - 40.0)
		var tx := 24 + 3 * k + lw + 10.0
		var tw := Gfx.text_w(Gfx.bold(), "Smooth", 10) + 12.0
		if tx + tw < CTRL_X - 12.0:
			Ui.rrect(ci, Rect2(tx, y + 11, tw, 16), Color(Gfx.GOLD, 0.16), 8, Color(Gfx.GOLD, 0.55), 1)
			Gfx.text_c(ci, Gfx.bold(), Vector2(tx + tw / 2.0, y + 19), "Smooth", 10, Gfx.GOLD.lightened(0.2))
	var box := Rect2(CTRL_X, y + 6, CTRL_W, ROW_H - 14)
	match r["type"]:
		"choice", "list":
			_draw_choice(ci, box, id, i, on, dis)
		"slider":
			_draw_slider(ci, box, r, i, on, dis)
		"toggle":
			_draw_toggle(ci, box, id, on, dis)
		"bind":
			_draw_binds(ci, box, id, i, on)
		"button":
			Ui.rrect(ci, box, Color(1, 1, 1, 0.07 if on else 0.03), 6, Color(Gfx.GOLD, 0.7) if on else Color(1, 1, 1, 0.12), 1)
			if on:
				Ui.glow(ci, box, 6, Color(Gfx.GOLD, 0.2), 8.0)
			Gfx.text_c(ci, Gfx.caps(), box.get_center(), {"touch_edit": "EDIT LAYOUT", "bug_report": "SHOW AND COPY"}.get(id, "RESET ALL BINDINGS"), Ui.tmin(),
				Gfx.TEXT if on else Gfx.TEXT_DIM)
	if dis:
		_lock(ci, Vector2(CTRL_X - 16, y + 19), 6, Color(Gfx.TEXT_DIM, 0.6))


## Seconds since this row's value last changed (a big number when it never did).
func _since_change(id: String) -> float:
	return Gfx.now() - float(_bumped.get(id, [-100.0, 0])[0])


func _lock(ci: CanvasItem, c: Vector2, s: float, colr: Color) -> void:
	Ui.lock(ci, c, s, colr)


func _chevron(ci: CanvasItem, c: Vector2, dir: float, colr: Color) -> void:
	Ui.chevron(ci, c, dir, colr)


func _draw_choice(ci: CanvasItem, box: Rect2, id: String, i: int, on: bool, dis: bool) -> void:
	Ui.rrect(ci, box, Color(0, 0, 0, 0.3 if on else 0.2), 6, Color(1, 1, 1, 0.14 if on else 0.06), 1)
	var o: Array = settings.options(id)
	var n: int = o[1].size()
	var idx: int = o[1].find(settings.get_v(id))
	var tc := Gfx.TEXT if not dis else Color(Gfx.TEXT_DIM, 0.7)
	var txt: String = settings.value_text(id)
	var fs := 13
	while fs > 9 and Gfx.text_w(Gfx.bold(), txt, fs) > box.size.x - 70:
		fs -= 1
	# a new value slides in from the side it was stepped to, and the arrow pressed nudges out
	var cs := _since_change(id)
	var cdir: int = int(_bumped.get(id, [0, 0])[1])
	var slide := 0.0 if Ui.calm_motion or cs > 0.22 else (1.0 - Ui.ease_out(cs / 0.22)) * 12.0 * cdir
	Gfx.text_c(ci, Gfx.bold(), box.get_center() + Vector2(slide, 0), txt, fs,
		Color(tc, tc.a * (1.0 if cs > 0.22 or Ui.calm_motion else 0.4 + 0.6 * Ui.ease_out(cs / 0.22))))
	if not dis:
		var ac := Color(Gfx.GOLD, 0.95) if on else Color(Gfx.TEXT_DIM, 0.55)
		var nudge := 4.0 * Ui.bump(cs, 0.24)
		var wrap := id not in ["resolution", "fps_limit", "monitor"]
		_chevron(ci, Vector2(box.position.x + 16 - (nudge if cdir < 0 else 0.0), box.get_center().y), -1.0, ac if (wrap or idx > 0) else Color(ac, 0.2))
		_chevron(ci, Vector2(box.end.x - 16 + (nudge if cdir > 0 else 0.0), box.get_center().y), 1.0, ac if (wrap or idx < n - 1) else Color(ac, 0.2))
		_hit(Rect2(box.position, Vector2(box.size.x / 2.0, box.size.y)), "arrow", {"i": i, "id": id, "dir": -1})
		_hit(Rect2(box.position + Vector2(box.size.x / 2.0, 0), Vector2(box.size.x / 2.0, box.size.y)), "arrow", {"i": i, "id": id, "dir": 1})


func _draw_slider(ci: CanvasItem, box: Rect2, r: Dictionary, i: int, on: bool, dis: bool) -> void:
	var id: String = r["id"]
	var v: float = settings.get_f(id)
	var k: float = (v - r["min"]) / (r["max"] - r["min"])
	var tw := CTRL_W - 70.0
	var ty := box.get_center().y
	var track := Rect2(box.position.x, ty - 2, tw, 4)
	Ui.meter(ci, track, k, Gfx.GOLD if not dis else Color(Gfx.TEXT_DIM, 0.5), Color(1, 1, 1, 0.1), on and not dis)
	if r["id"] in ["fov"]:
		var dk: float = (r["default"] - r["min"]) / (r["max"] - r["min"])
		ci.draw_rect(Rect2(track.position.x + tw * dk - 0.5, ty - 6, 1, 12), Color(1, 1, 1, 0.25))
	var kx: float = track.position.x + tw * k
	if on:
		Ui.glow(ci, Rect2(kx - 5, ty - 5, 10, 10), 5, Color(Gfx.GOLD, 0.45), 8.0)
	# a step or a drag: the knob pops (bigger while held), the value text bounces
	var cs := _since_change(id)
	var held := _drag == id and not Ui.calm_motion
	var kr := 7.0 * (1.0 + 0.3 * Ui.bump(cs, 0.26)) + (1.5 if held else 0.0)
	ci.draw_circle(Vector2(kx, ty + 1), kr + 0.5, Color(0, 0, 0, 0.35))
	ci.draw_circle(Vector2(kx, ty), kr, Color(0.97, 0.97, 0.98) if not dis else Gfx.TEXT_DIM)
	ci.draw_circle(Vector2(kx, ty), 2.5 + (1.0 if held else 0.0), Gfx.GOLD if not dis else Color(0.3, 0.3, 0.3))
	var txt: String = settings.value_text(id)
	var vx := box.end.x - Gfx.text_w(Gfx.bold(), txt, 13)
	var did := Ui.scale_at(ci, Vector2(box.end.x, ty), 1.0 + 0.16 * Ui.bump(cs, 0.26))
	ci.draw_string(Gfx.bold(), Vector2(vx, ty + 5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
		(Gfx.TEXT.lerp(Gfx.GOLD.lightened(0.3), clampf(1.0 - cs / 0.4, 0.0, 1.0))) if not dis else Gfx.TEXT_DIM)
	Ui.unscale(ci, did)
	if not dis:
		_hit(Rect2(box.position.x - 8, box.position.y - 2, tw + 16, box.size.y + 4), "slider", {"i": i, "id": id})


func _draw_toggle(ci: CanvasItem, box: Rect2, id: String, on: bool, dis: bool) -> void:
	var v: bool = settings.get_b(id)
	var sw := Rect2(box.end.x - 44, box.get_center().y - 11, 44, 22)
	var kk := Ui.glide(["toggle", id], 1.0 if v else 0.0, 18.0)
	var bg := Color(1, 1, 1, 0.12).lerp(Color(Gfx.GOLD, 0.92), kk)
	if dis:
		bg = Color(1, 1, 1, 0.06)
	if kk > 0.5 and not dis:
		Ui.glow(ci, sw, 11, Color(Gfx.GOLD, 0.25 * kk), 8.0)
	# a flip: the switch squishes, the knob stretches along its slide, "On" / "Off" pops
	var cs := _since_change(id)
	var did := Ui.scale_at(ci, sw.get_center(), Ui.press_k(cs))
	Ui.rrect(ci, sw, bg, 11, Color(1, 1, 1, 0.18) if on and not v else Color(1, 1, 1, 0.06), 1)
	var kx := lerpf(sw.position.x + 11, sw.end.x - 11, kk)
	var moving := kk > 0.02 and kk < 0.98 and not Ui.calm_motion
	var stretch := 1.0 + (0.45 * sin(kk * PI) if moving else 0.0)
	var kc := Vector2(kx, sw.get_center().y)
	var kcol := Color(0.98, 0.97, 0.95) if v else Color(0.82, 0.84, 0.87)
	if stretch > 1.001:      # a jelly knob: a capsule while it travels
		var hw := 8.0 * stretch - 8.0
		Ui.rrect(ci, Rect2(kc + Vector2(-8.0 - hw, -7.0), Vector2(16.0 + hw * 2.0, 16.0)), Color(0, 0, 0, 0.3), 8.0)
		Ui.rrect(ci, Rect2(kc + Vector2(-8.0 - hw, -8.0), Vector2(16.0 + hw * 2.0, 16.0)), kcol, 8.0)
	else:
		ci.draw_circle(kc + Vector2(0, 1), 8.0, Color(0, 0, 0, 0.3))
		ci.draw_circle(kc, 8.0, kcol)
	Ui.unscale(ci, did)
	var txt := "On" if v else "Off"
	var tx := sw.position.x - 12 - Gfx.text_w(Gfx.bold(), txt, 13)
	var did2 := Ui.scale_at(ci, Vector2(sw.position.x - 12, sw.get_center().y), 1.0 + 0.2 * Ui.bump(cs, 0.3))
	ci.draw_string(Gfx.bold(), Vector2(tx, sw.get_center().y + 5), txt,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, (Gfx.TEXT if v else Gfx.TEXT_DIM) if not dis else Color(Gfx.TEXT_DIM, 0.6))
	Ui.unscale(ci, did2)


func _draw_binds(ci: CanvasItem, box: Rect2, id: String, i: int, on: bool) -> void:
	var b: Array = settings.binds.get(id, ["", "", ""])
	var conflict := {}
	for cf in settings.conflicts():
		conflict[cf[0]] = true
	for c in 3:
		var r := Rect2(box.position.x + c * (CHIP_W + CHIP_GAP), box.position.y - 1, CHIP_W, box.size.y + 2)
		_hit(r, "chip", {"i": i, "col": c})
		var focus := on and col == c
		var code: String = b[c]
		var lab: String = settings.code_label(code)
		var live := focus and listening
		var bg := Color(0, 0, 0, 0.3)
		var edge := Color(1, 1, 1, 0.1)
		if focus:
			bg = Color(1, 1, 1, 0.08)
			edge = Color(Gfx.GOLD, 0.85)
		if live:
			var p := 0.5 + 0.5 * sin(Gfx.now() * 7.0)
			bg = Color(Gfx.GOLD, 0.12 + 0.12 * p)
			edge = Gfx.GOLD
		if conflict.has(code):
			edge = Gfx.DANGER
		Gfx.rrect(ci, r, bg, 4, edge, 1)
		if live:
			Gfx.text_c(ci, Gfx.bold(), r.get_center(), "Press…" if c < 2 else "Button…", 12, Gfx.GOLD)
			continue
		if lab == "":
			var ph := "—"
			var fixed: bool = c == 2 and id in ["p1_up", "p1_down", "p1_left", "p1_right"]
			if fixed:     # a real (fixed) binding: readable, with a small lock
				ph = "L-STICK"
				Ui.lock(ci, Vector2(r.position.x + 12, r.get_center().y - 1), 5, Color(Gfx.TEXT_DIM, 0.8))
			Gfx.text_c(ci, Gfx.font(), r.get_center() + Vector2(6 if fixed else 0, 0), ph, 12, Color(Gfx.TEXT_DIM, 0.8 if fixed else 0.45))
			continue
		var fs := 12
		while fs > 8 and Gfx.text_w(Gfx.bold(), lab, fs) > CHIP_W - 12:
			fs -= 1
		if c == 2:
			_pad_glyph(ci, r.get_center(), code, lab, fs)
		else:
			Gfx.text_c(ci, Gfx.bold(), r.get_center(), lab, fs, Gfx.TEXT)


## Gamepad buttons: face buttons drawn as coloured discs (Xbox colours or PlayStation shapes' colours).
func _pad_glyph(ci: CanvasItem, c: Vector2, code: String, lab: String, fs: int) -> void:
	var n := int(code.split(":")[1]) if code.begins_with("jb:") else -1
	if n in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y]:
		Ui.pad_button(ci, c, lab, 9.5)
		return
	Gfx.text_c(ci, Gfx.bold(), c, lab, fs, Gfx.TEXT)


# ---------------------------------------------------------------- side panel

func _draw_side(_a: float) -> void:
	Ui.panel(self, SIDE, 2, 1.0, Gfx.GOLD, Ui.R_LG)
	var c := _cur()
	if c.is_empty():
		return
	var x := SIDE.position.x + 22
	var w := SIDE.size.x - 44
	var y := SIDE.position.y + 30
	Ui.eyebrow(self, Vector2(x, y), "%s  ·  %s" % [settings.TABS[tab], c["section"]], Color(Gfx.GOLD, 0.85), 10, w)
	y += 30
	var title: String = String(c["label"])
	var fs := 22
	fs = 28
	while fs > 16 and Gfx.text_w(Gfx.display(), title, fs) > w:
		fs -= 1
	Ui.display(self, Vector2(x, y + 2), title, fs, Gfx.TEXT)
	y += 12
	Ui.rrect(self, Rect2(x, y, 32, 3), Gfx.GOLD, 1.5)
	y += 26
	var why: String = settings.disabled_reason(c["id"])
	if why != "":
		_lock(self, Vector2(x + 5, y - 4), 7, Gfx.GOLD)
		draw_string(Gfx.bold(), Vector2(x + 18, y), why, HORIZONTAL_ALIGNMENT_LEFT, w - 18, 12, Gfx.GOLD)
		y += 24
	var desc: String = settings.row_desc(String(c["id"])) if c.has("id") else String(c.get("desc", ""))
	draw_multiline_string(Gfx.font(), Vector2(x, y), desc, HORIZONTAL_ALIGNMENT_LEFT, w, 13, -1, Color(Gfx.TEXT, 0.78))
	var lines := Gfx.font().get_multiline_string_size(desc, HORIZONTAL_ALIGNMENT_LEFT, w, 13).y
	y += lines + 18
	if tab == 0 and FPS_COST.has(c["id"]):
		y = _side_cost(x, y, w, FPS_COST[c["id"]])
	match c["id"]:
		"preset", "shadows", "shadow_distance", "ssao", "glow", "vol_fog", "particles":
			y = _side_preset(x, y, w)
		"display_mode", "resolution", "monitor", "vsync", "fps_limit":
			y = _side_display(x, y, w)
		"render_scale", "upscaler", "aa":
			y = _side_render(x, y, w)
		"colorblind":
			y = _side_palette(x, y, w)
		"fov":
			y = _side_fov(x, y, w)
	if c["type"] == "bind" or c["id"] == "reset_binds":
		y = _side_binds(x, y, w, c)
	if c["tab"] == 1 and c["id"].begins_with("vol_"):
		y = _side_buses(x, y, w)
	# bottom: what changes how
	var note := "Changes apply instantly and only on this PC."
	if c["id"] in settings.DISPLAY_KEYS:
		note = "Display changes ask you to confirm (15 s)."
	draw_rect(Rect2(x, SIDE.end.y - 46, w, 1), Color(1, 1, 1, 0.06))
	draw_string(Gfx.font(), Vector2(x, SIDE.end.y - 22), note, HORIZONTAL_ALIGNMENT_LEFT, w, 12, Color(Gfx.TEXT_DIM, 0.85))


## The option's frame-rate cost: three pips (none lit = free) and a plain line.
func _side_cost(x: float, y: float, w: float, cost: Array) -> float:
	var lv: int = cost[0]
	var col: Color = [Gfx.GOOD, Gfx.TEXT_DIM.lightened(0.2), Gfx.GOLD, Gfx.DANGER.lightened(0.2)][lv]
	Ui.eyebrow(self, Vector2(x, y), "FPS COST", Color(Gfx.TEXT_DIM, 0.95), 10)
	var px := x + Ui.eyebrow_w("FPS COST", 10) + 12.0
	for i in 3:
		Ui.rrect(self, Rect2(px + i * 16.0, y - 8, 12, 6), Color(col, 0.95) if i < lv else Color(1, 1, 1, 0.1), 3)
	var word: String = ["Free", "Low", "Medium", "High"][lv]
	draw_string(Gfx.bold(), Vector2(px + 56, y), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
	y += 18
	var line: String = cost[1]
	draw_multiline_string(Gfx.font(), Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, w, 12, -1, Color(Gfx.TEXT_DIM.lightened(0.12), 1.0))
	return y + Gfx.font().get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, w, 12).y + 14


## The browser on built-in graphics (Ui.lite): how to move it onto the fast GPU, at the top
## of Settings > Graphics. The same words as the web page's hint (packaging/web/shell.html).
const NOTICE_H := 86.0


func _draw_gpu_notice(ci: CanvasItem, y: float) -> void:
	var r := Rect2(14, y + 10, LIST.size.x - 34, NOTICE_H - 14)
	Ui.rrect(ci, r, Color(Gfx.GOLD, 0.08), Ui.R_MD, Color(Gfx.GOLD, 0.4), 1)
	ci.draw_string(Gfx.bold(), Vector2(r.position.x + 14, r.position.y + 22), "Running on built-in graphics.",
		HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 28, 13, Gfx.GOLD)
	ci.draw_multiline_string(Gfx.font(), Vector2(r.position.x + 14, r.position.y + 41),
		"For smoother play on a laptop with a graphics card: Windows Settings → System → Display → Graphics → your browser → High performance, then restart the browser.",
		HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 28, 12, 2, Color(Gfx.TEXT, 0.85))


func _kv(x: float, y: float, w: float, k: String, v: String, vc := Gfx.TEXT) -> float:
	draw_string(Gfx.font(), Vector2(x, y), k, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM)
	draw_string(Gfx.bold(), Vector2(x + w - Gfx.text_w(Gfx.bold(), v, 12), y), v, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, vc)
	draw_rect(Rect2(x, y + 8, w, 1), Color(1, 1, 1, 0.04))
	return y + 24


func _side_preset(x: float, y: float, w: float) -> float:
	var cur: int = settings.get_i("preset")
	var cw := 50.0
	var lx := x + w - cw * 4
	for p in 4:
		var cx := lx + p * cw + cw / 2.0
		if p == cur:
			Gfx.rrect(self, Rect2(cx - cw / 2.0 + 2, y - 14, cw - 4, 22 + 22 * settings.PRESET_KEYS.size()), Color(Gfx.GOLD, 0.1), 4)
		Gfx.text_c(self, Gfx.bold(), Vector2(cx, y - 3), ["LOW", "MED", "HIGH", "ULTRA"][p], 12, Gfx.GOLD if p == cur else Gfx.TEXT_DIM)
	y += 22
	for k in settings.PRESET_KEYS:
		var r: Dictionary = settings.row(k)
		var mine: bool = k == _cur()["id"]
		draw_string(Gfx.font(), Vector2(x, y), r["label"], HORIZONTAL_ALIGNMENT_LEFT, lx - x - 4, 12, Gfx.TEXT if mine else Gfx.TEXT_DIM)
		for p in 4:
			var v = settings.PRESETS[k][p]
			var s := ""
			match r["type"]:
				"toggle": s = "On" if v else "Off"
				"slider": s = "%dm" % int(v)
				_: s = String(r["opts"][int(v)])
			# short forms so every cell fits its 50 px column (the full name is on the row itself)
			s = {"Probes + screen space": "Probes + SSR", "Screen-space bounce": "SSIL", "Bounce + SDFGI": "SDFGI"}.get(s, s)
			Gfx.text_c(self, Gfx.font(), Vector2(lx + p * cw + cw / 2.0, y - 4), s, 12, Gfx.TEXT if p == cur else Color(Gfx.TEXT_DIM, 0.8))
		y += 22
	return y + 10


func _side_display(x: float, y: float, w: float) -> float:
	var win := get_window()
	var scr := clampi(settings.get_i("monitor"), 0, maxi(DisplayServer.get_screen_count() - 1, 0)) if DisplayServer.get_name() != "headless" else 0
	var ss := DisplayServer.screen_get_size(scr) if DisplayServer.get_name() != "headless" else Vector2i(1920, 1080)
	var hz := DisplayServer.screen_get_refresh_rate(scr) if DisplayServer.get_name() != "headless" else 60.0
	y = _kv(x, y, w, "Window", "%d×%d" % [win.size.x, win.size.y])
	y = _kv(x, y, w, "Monitor %d" % (scr + 1), "%d×%d @ %d Hz" % [ss.x, ss.y, roundi(hz)])
	y = _kv(x, y, w, "Monitors found", str(DisplayServer.get_screen_count() if DisplayServer.get_name() != "headless" else 1))
	return y


func _side_render(x: float, y: float, w: float) -> float:
	var win := get_window().size
	var k: float = settings.get_f("render_scale") / 100.0
	y = _kv(x, y, w, "Output", "%d×%d" % [win.x, win.y])
	y = _kv(x, y, w, "3D renders at", "%d×%d" % [roundi(win.x * k), roundi(win.y * k)], Gfx.GOLD)
	y = _kv(x, y, w, "Pixels rendered", "%d%%" % roundi(k * k * 100.0))
	return y


func _side_fov(x: float, y: float, w: float) -> float:
	var h: float = settings.get_f("fov")
	y = _kv(x, y, w, "Horizontal (16:9)", "%d°" % roundi(h))
	y = _kv(x, y, w, "Vertical", "%.1f°" % GameSettings.vertical_fov(h))
	# a little top-down wedge
	var c := Vector2(x + w / 2.0, y + 66)
	var pts := PackedVector2Array([c])
	for i in 17:
		pts.append(c + Vector2.from_angle(-PI / 2 - deg_to_rad(h) / 2 + deg_to_rad(h) * i / 16.0) * 58)
	draw_colored_polygon(pts, Color(Gfx.GOLD, 0.16))
	draw_polyline(pts + PackedVector2Array([c]), Color(Gfx.GOLD, 0.7), 1.2, true)
	draw_circle(c, 4, Gfx.TEXT)
	return y + 80


func _side_palette(x: float, y: float, w: float) -> float:
	var sw := (w - 3 * 6) / 4.0 - 1.0
	for i in 4:
		var p: String = Gfx.SEATS[i]
		var r := Rect2(x + i * (sw + 6), y, sw, 34)
		Gfx.rrect(self, r, Color(Gfx.PLAYER[p], 0.18), 4, Color(Gfx.PLAYER[p], 0.7), 1)
		# the seat's chip and its own shape (Gfx.SHAPE): crew colours never rest on hue alone
		Ui.crew_chip(self, r.position + Vector2(sw * 0.32, 17), p, 20.0)
		Gfx.player_shape(self, p, r.position + Vector2(sw * 0.7, 17), 6.0, Gfx.PLAYER[p])
	y += 50
	draw_string(Gfx.font(), Vector2(x, y), "Vision cone: calm → alert", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM.lightened(0.1))
	y += 10
	for i in 24:
		draw_rect(Rect2(x + i * w / 24.0, y, w / 24.0 + 1, 10), Art.threat(i / 23.0, false) if Art.new_look() else Gfx.CONE_CALM.lerp(Gfx.CONE_ALERT, i / 23.0))
	y += 26
	var dw := Ui.badge_w("DANGER", 11)
	var gw := Ui.badge_w("SAFE", 11)
	Ui.badge(self, Vector2(x + dw / 2.0, y), "DANGER", Gfx.DANGER.lightened(0.15), 11)
	Ui.badge(self, Vector2(x + w - gw / 2.0, y), "SAFE", Gfx.GOOD, 11)
	y += 26
	# the heist's other signals: a swatch each, with its word (the words, not colour alone)
	var sigs := [[Gfx.LASER, "Laser"], [Art.LOOT, "Loot"], [Art.INTERACT, "Device"], [Gfx.NOISE, "Noise"]]
	var cw := w / 4.0
	for i in sigs.size():
		var cx := x + i * cw
		var sc: Color = sigs[i][0]
		draw_circle(Vector2(cx + 8, y - 4), 6.0, sc)
		draw_arc(Vector2(cx + 8, y - 4), 6.0, 0, TAU, 20, Color(1, 1, 1, 0.35), 1.0, true)
		draw_string(Gfx.font(), Vector2(cx + 19, y), String(sigs[i][1]), HORIZONTAL_ALIGNMENT_LEFT, cw - 20, 12, Gfx.TEXT_DIM.lightened(0.15))
	return y + 20


func _side_binds(x: float, y: float, w: float, c: Dictionary) -> float:
	var cf: Array = settings.conflicts()
	if cf.is_empty():
		draw_circle(Vector2(x + 5, y - 4), 4, Gfx.GOOD)
		draw_string(Gfx.bold(), Vector2(x + 16, y), "No conflicts", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.GOOD)
		y += 26
	else:
		for e in cf.slice(0, 4):
			draw_circle(Vector2(x + 5, y - 4), 4, Gfx.DANGER)
			draw_string(Gfx.font(), Vector2(x + 16, y), "%s: %s and %s" % [settings.code_label(e[0]), settings.action_label(e[1]),
				settings.action_label(e[2])], HORIZONTAL_ALIGNMENT_LEFT, w - 16, 12, Gfx.DANGER)
			y += 22
	if c["type"] == "bind":
		y += 6
		draw_string(Gfx.font(), Vector2(x, y), "The HUD's key hints follow these bindings.", HORIZONTAL_ALIGNMENT_LEFT, w, 12, Gfx.TEXT_DIM)
		y += 18
		draw_string(Gfx.font(), Vector2(x, y), "ESC and the gamepad's MENU button are fixed.", HORIZONTAL_ALIGNMENT_LEFT, w, 12, Gfx.TEXT_DIM)
		y += 18
	return y


func _side_buses(x: float, y: float, w: float) -> float:
	# the rows' own names; a thin track at the set volume, the live level over it
	for b in [["Master", "Master volume", "vol_master"], ["Music", "Music", "vol_music"], ["SFX", "Sound effects", "vol_sfx"],
			["Ambience", "Ambience", "vol_ambience"], ["UI", "Interface", "vol_ui"], ["Voice", "Voices", "vol_voice"]]:
		var i := AudioServer.get_bus_index(b[0])
		if i < 0:
			continue
		var l := maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0))
		var k := clampf((l + 60.0) / 60.0, 0.0, 1.0)
		var set_k := clampf(settings.get_f(b[2]) / 100.0, 0.0, 1.0)
		draw_string(Gfx.font(), Vector2(x, y), b[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM.lightened(0.1))
		var bx := x + 104
		Gfx.rrect(self, Rect2(bx, y - 8, w - 104, 6), Color(1, 1, 1, 0.07), 3)
		Gfx.rrect(self, Rect2(bx, y - 3, (w - 104) * set_k, 1.5), Color(1, 1, 1, 0.35), 1)
		Gfx.rrect(self, Rect2(bx, y - 8, (w - 104) * k, 6), Gfx.GOOD.lerp(Gfx.GOLD, k), 3)
		y += 20
	return y


# ---------------------------------------------------------------- footer & modal

func _draw_footer() -> void:
	var keys: Array
	var pad: bool = settings.using_pad
	if listening:
		# the prompt takes the footer's place (it never covers a list row)
		var t := "Press a key or mouse button" if col < 2 else "Press a gamepad button or trigger"
		Ui.rule(self, Vector2(W * 0.1, 592), W * 0.8, Color(1, 1, 1, 0.07))
		var tw := Ui.badge_w(t.to_upper(), 11)
		var kw := Ui.key_hint_w("ESC", "Cancel", 12) + 22.0 + Ui.key_hint_w("BACKSPACE", "Clear slot", 12)
		var x0 := W / 2.0 - (tw + 28.0 + kw) / 2.0
		Ui.badge(self, Vector2(x0 + tw / 2.0, 618), t.to_upper(), Gfx.GOLD, 11)
		_foot = Ui.hint_row(self, x0 + tw + 28.0, Ui.hint_baseline(618), kw, [["ESC", "Cancel"], ["BACKSPACE", "Clear slot"]], 12, 22.0)
		return
	elif pad:
		var c := _cur()
		keys = [["LB / RB", "Tabs"], ["D-PAD", "Select"], ["A", "Use"]]
		if c.get("type") == "bind":
			keys.append(["X", "Clear"])
		keys.append_array([["Y", "Reset tab"], ["B", "Back"]])
	else:
		var c := _cur()
		var enter: String = {"bind": "Rebind", "toggle": "Toggle", "button": "Reset"}.get(c.get("type", ""), "Cycle")
		if c.get("id", "") in ["touch_edit", "bug_report"]:
			enter = "Open"
		keys = [["Q / E", "Tabs"], ["W / S", "Select"], ["A / D", "Change" if c.get("type") != "bind" else "Slot"], ["ENTER", enter]]
		if c.get("type") == "bind":
			keys.append(["BACKSPACE", "Clear"])
		keys.append_array([["R", "Reset tab"], ["ESC", "Back"]])
	if Ui.compact:      # (the strip under the list, less the safe area's bottom)
		var bi := H - TouchLayout.safe_rect(Vector2(W, H), Touch.insets()).end.y if Touch.on else 0.0
		_foot = Ui.footer(self, Rect2(0, LIST.end.y, W, H - LIST.end.y - bi), keys)
	else:
		_foot = Ui.footer(self, Rect2(0, 592.0, W, 52), keys)


func _draw_revert(ci: CanvasItem) -> void:
	Ui.scrim(ci, Gfx.bleed(self, Rect2(0, 0, W, H)), 1.0)
	var left := maxf(settings.revert_until - Gfx.now(), 0.0)
	var r := Rect2(W / 2.0 - 240, H / 2.0 - 110, 480, 220)
	Ui.panel(ci, r, 1, 1.0, Gfx.GOLD)
	Ui.eyebrow(ci, r.position + Vector2(30, 36), "DISPLAY", Color(Gfx.GOLD, 0.85))
	Ui.display(ci, r.position + Vector2(29, 66), "Keep these settings?", 26, Gfx.TEXT)
	var c := Vector2(r.end.x - 58, r.position.y + 54)
	ci.draw_arc(c, 22, 0, TAU, 40, Color(1, 1, 1, 0.08), 3, true)
	ci.draw_arc(c, 22, -PI / 2, -PI / 2 + TAU * left / settings.REVERT_SECONDS, 40, Gfx.GOLD, 3, true)
	Ui.display_c(ci, c, str(ceili(left)), 20, Gfx.TEXT)
	ci.draw_string(Gfx.font(), r.position + Vector2(30, 96), "Reverting automatically when the timer runs out.",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM)
	var kb := Rect2(r.get_center().x - 200, r.end.y - 64, 190, 40)
	var rb := Rect2(r.get_center().x + 10, r.end.y - 64, 190, 40)
	_hits.append([kb, "keep", null])
	_hits.append([rb, "revert", null])
	Ui.glow(ci, kb, 10, Color(Gfx.GOLD, 0.3), 12.0)
	Ui.grad_rrect(ci, kb, Ui.ACCENT_HI, Gfx.GOLD, 10)
	for b in [[kb, "Keep", "ENTER", Ui.ACCENT_INK], [rb, "Revert", "ESC", Gfx.TEXT]]:
		var br: Rect2 = b[0]
		if b[1] == "Revert":
			Ui.rrect(ci, br, Color(1, 1, 1, 0.06), 10, Color(1, 1, 1, 0.16), 1)
		var key: String = settings.menu_glyph(b[2])
		var lw := Gfx.text_w(Gfx.heading(), b[1], 16)
		var kw := Ui.keycap_w(key, 12)
		var lx := br.get_center().x - (lw + 10 + kw) / 2.0
		ci.draw_string(Gfx.heading(), Vector2(lx, br.get_center().y + 6), b[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, b[3])
		Ui.keycap_c(ci, lx + lw + 10, br.get_center().y, key, 12)
