extends Control
## The Settings menu: GRAPHICS / AUDIO / CONTROLS / GAMEPLAY, drawn in code with the
## hideout's look (gfx.gd: near-black panels, one amber accent, Bahnschrift / Segoe).
## Opens from the title, the lobby, the briefing, the Esc menu and the hideout.
## Keyboard: Q / E tabs, W / S select, A / D change, ENTER use, R reset tab, ESC back.
## Gamepad: LB / RB tabs, D-pad, A use, X clear binding, Y reset tab, B back.
## Mouse: hover, click, drag sliders, wheel scrolls. Changes apply at once; display
## changes ask "Keep these settings?" and revert after 15 s.

const W := 1152.0
const H := 648.0
const LIST := Rect2(32, 136, 712, 452)
const SIDE := Rect2(760, 136, 360, 452)
const ROW_H := 34.0
const SEC_H := 34.0
const CTRL_X := 384.0          # widget column (list-local x)
const CTRL_W := 304.0
const CHIP_W := 96.0
const CHIP_GAP := 8.0

var settings                   # GameSettings
var tab := 0
var sel := [0, 0, 0, 0]
var col := 0                   # binding slot under the cursor: 0 key, 1 alternate, 2 gamepad
var scroll := 0.0
var _scroll_to := 0.0
var listening := false
var _listen_at := 0.0
var _on_close: Callable
var _t0 := 0.0
var _toast := ""
var _toast_t := -10.0
var _toast_bad := false
var _reset_armed := -10.0
var _list: Control
var _top: Control              # above the list: the display revert prompt
var _hits: Array = []          # [Rect2, kind, data] in UI coordinates
var _drag := ""                # slider row id being dragged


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


func close() -> void:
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
	scroll = lerpf(scroll, _scroll_to, 1.0 - exp(-delta * 18.0))
	queue_redraw()
	_list.queue_redraw()
	_top.queue_redraw()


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
	settings._input(event)        # keeps "last device used" current (glyphs)
	if event is InputEventMouse:
		event = make_input_local(event)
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
		KEY_1, KEY_2, KEY_3, KEY_4:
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
	if c >= 0:
		col = c


func _set_tab(t: int) -> void:
	tab = t
	_t0 = Gfx.now() - 0.1
	_snap_scroll()
	_sound("lever", -10.0, 1.3)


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
		return
	var before = settings.get_v(id)
	settings.step(id, dir)
	if settings.get_v(id) != before:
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
		return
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
	_hits = _hits.filter(func(h): return h[1] in ["row", "chip", "slider", "arrow", "keep", "revert"])
	var a := clampf((Gfx.now() - _t0) * 6.0, 0.0, 1.0)
	var in_game: bool = settings.game != null and is_instance_valid(settings.game) and settings.game.state_name() not in ["TITLE", "LOBBY"]
	# in a heist the scene shows through a little (brightness / FOV preview); header and footer stay solid
	draw_rect(Gfx.bleed(self, Rect2(0, 0, W, H)), Color(0.018, 0.02, 0.026, 0.88 if in_game else 1.0))
	if in_game:
		draw_rect(Gfx.bleed(self, Rect2(0, 0, W, 118)), Color(0.018, 0.02, 0.026, 0.9))
		draw_rect(Gfx.bleed(self, Rect2(0, 592, W, 56)), Color(0.018, 0.02, 0.026, 0.94))
	var o := Gfx.bleed(self, Rect2(0, 0, W, H)).position
	draw_polygon(PackedVector2Array([o, o + Vector2(760, 0), o + Vector2(0, 440)]),
		PackedColorArray([Color(Gfx.GOLD, 0.07), Color(Gfx.GOLD, 0.0), Color(Gfx.GOLD, 0.0)]))
	_draw_header()
	_draw_tabs()
	Gfx.rrect(self, LIST.grow(0), Color(0.045, 0.05, 0.06, 0.92), 6, Color(1, 1, 1, 0.07), 1)
	draw_set_transform(Vector2(0, (1.0 - a) * 6.0))
	_draw_side(a)
	draw_set_transform(Vector2.ZERO)
	_draw_scrollbar()
	_draw_footer()


func _draw_top() -> void:
	_hits = _hits.filter(func(h): return h[1] not in ["keep", "revert"])
	if settings.revert_until >= 0.0:
		_draw_revert(_top)


func _draw_header() -> void:
	draw_string(Gfx.font(), Vector2(32, 34), "ECHO LOOP", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	draw_string(Gfx.heading(), Vector2(32, 64), "SETTINGS", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Gfx.TEXT)
	var g = settings.game
	if g != null and is_instance_valid(g) and g.net.active and g.state_name() == "PLAYING":
		Gfx.pill(self, Vector2(32 + 140 + 118, 55), "ONLINE  ·  THE LOOP KEEPS RUNNING", 10, Color(Gfx.GOLD, 0.14), Gfx.GOLD, 9)
	# right: renderer + live frame rate (handy while tuning graphics)
	var fps := "%d FPS" % Engine.get_frames_per_second()
	var x := W - 32.0
	var close_r := Rect2(x - 30, 30, 30, 30)
	_hits.append([close_r, "close", null])
	Gfx.rrect(self, close_r, Color(1, 1, 1, 0.05), 15, Color(1, 1, 1, 0.12), 1)
	draw_line(close_r.get_center() + Vector2(-5, -5), close_r.get_center() + Vector2(5, 5), Gfx.TEXT_DIM, 1.6, true)
	draw_line(close_r.get_center() + Vector2(5, -5), close_r.get_center() + Vector2(-5, 5), Gfx.TEXT_DIM, 1.6, true)
	x -= 48
	var w1 := Gfx.text_w(Gfx.heading(), fps, 22)
	draw_string(Gfx.font(), Vector2(x - maxf(w1, 40), 34), "FRAME RATE", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	draw_string(Gfx.heading(), Vector2(x - maxf(w1, 40), 62), fps, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Gfx.GOLD)
	x -= maxf(w1, 40) + 20
	draw_rect(Rect2(x, 24, 1, 42), Color(1, 1, 1, 0.08))
	x -= 20
	var gpu := String(RenderingServer.get_video_adapter_name()).replace(" with Max-Q Design", "").replace("(R)", "").replace("(TM)", "")
	var api := _api_name()
	var rw := minf(maxf(Gfx.text_w(Gfx.heading(), api, 17), Gfx.text_w(Gfx.font(), gpu, 11)), 280)
	draw_string(Gfx.font(), Vector2(x - rw, 34), "RENDERER", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	draw_string(Gfx.heading(), Vector2(x - rw, 56), api, HORIZONTAL_ALIGNMENT_LEFT, 280, 17, Gfx.TEXT)
	draw_string(Gfx.font(), Vector2(x - rw, 72), gpu, HORIZONTAL_ALIGNMENT_LEFT, 280, 11, Gfx.TEXT_DIM)


func _api_name() -> String:
	var drv := String(RenderingServer.get_current_rendering_driver_name())
	var m := String(RenderingServer.get_current_rendering_method())
	var d: String = {"vulkan": "Vulkan", "d3d12": "Direct3D 12", "opengl3": "OpenGL", "metal": "Metal"}.get(drv, drv.capitalize())
	var mm: String = {"forward_plus": "Forward+", "mobile": "Mobile", "gl_compatibility": "Compatibility"}.get(m, m)
	return "%s %s" % [d, mm] if d != "" else "Headless"


func _draw_tabs() -> void:
	var x := 32.0
	var y := 104.0
	x += maxf(Gfx.key_hint(self, Vector2(x, y), "TAB_PREV", "", 11, 0.7) + 2.0, 36.0)
	for i in settings.TABS.size():
		var on: bool = i == tab
		var label: String = settings.TABS[i]
		var w := Gfx.text_w(Gfx.heading(), label, 15)
		_hits.append([Rect2(x - 10, y - 22, w + 20, 34), "tab", i])
		if on:
			draw_rect(Rect2(x - 10, y + 10, w + 20, 2), Gfx.GOLD)
		draw_string(Gfx.heading(), Vector2(x, y + 1), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Gfx.TEXT if on else Color(Gfx.TEXT_DIM, 0.9))
		x += w + 34
	Gfx.key_hint(self, Vector2(x - 8, y), "TAB_NEXT", "", 11, 0.7)
	draw_rect(Gfx.bleed(self, Rect2(0, y + 12, W, 1)), Color(1, 1, 1, 0.07))


func _draw_scrollbar() -> void:
	var ch := _content_h()
	if ch <= LIST.size.y:
		return
	var tr := Rect2(LIST.end.x - 6, LIST.position.y + 8, 3, LIST.size.y - 16)
	draw_rect(tr, Color(1, 1, 1, 0.05))
	var k := LIST.size.y / ch
	var t := scroll / (ch - LIST.size.y)
	var hgt := tr.size.y * k
	draw_rect(Rect2(tr.position.x, tr.position.y + (tr.size.y - hgt) * t, 3, hgt), Color(1, 1, 1, 0.22))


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
			"row":
				_draw_row(ci, y, e[2], i, e[2] == cur, a)


func _draw_section(ci: CanvasItem, y: float, text: String) -> void:
	ci.draw_string(Gfx.font(), Vector2(18, y + 24), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(Gfx.GOLD, 0.85))
	var tw := Gfx.text_w(Gfx.font(), text, 10)
	ci.draw_rect(Rect2(18 + tw + 10, y + 20, LIST.size.x - 46 - tw - 10, 1), Color(1, 1, 1, 0.06))
	if text == "KEY BINDINGS":
		for c in 3:
			var cx := CTRL_X + c * (CHIP_W + CHIP_GAP) + CHIP_W / 2.0
			var s: String = ["KEY", "ALTERNATE", "GAMEPAD"][c]
			var w := Gfx.text_w(Gfx.font(), s, 9) + 12
			ci.draw_rect(Rect2(cx - w / 2.0, y + 15, w, 11), Color(0.045, 0.05, 0.06))
			Gfx.text_c(ci, Gfx.font(), Vector2(cx, y + 20), s, 9, Gfx.TEXT_DIM)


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
	if on:
		Gfx.rrect(ci, rr, Color(1, 1, 1, 0.06), 4)
		ci.draw_rect(Rect2(rr.position.x, rr.position.y + 6, 2, rr.size.y - 12), Gfx.GOLD)
	var lc := (Gfx.TEXT if on else Color(Gfx.TEXT, 0.82)) if not dis else Color(Gfx.TEXT_DIM, 0.6)
	ci.draw_string(Gfx.font(), Vector2(24, y + 21), r["label"], HORIZONTAL_ALIGNMENT_LEFT, CTRL_X - 40, 14, lc)
	var box := Rect2(CTRL_X, y + 5, CTRL_W, ROW_H - 12)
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
			Gfx.rrect(ci, box, Color(1, 1, 1, 0.07 if on else 0.03), 4, Color(Gfx.GOLD, 0.7) if on else Color(1, 1, 1, 0.12), 1)
			Gfx.text_c(ci, Gfx.bold(), box.get_center(), "RESET ALL BINDINGS", 11, Gfx.TEXT if on else Gfx.TEXT_DIM)
	if dis:
		_lock(ci, Vector2(CTRL_X - 16, y + 17), 6, Color(Gfx.TEXT_DIM, 0.6))


func _lock(ci: CanvasItem, c: Vector2, s: float, colr: Color) -> void:
	ci.draw_arc(c + Vector2(0, -s * 0.35), s * 0.45, PI, TAU, 10, colr, maxf(1.2, s * 0.2))
	Gfx.rrect(ci, Rect2(c + Vector2(-s * 0.6, -s * 0.3), Vector2(s * 1.2, s * 0.95)), colr, 2)


func _chevron(ci: CanvasItem, c: Vector2, dir: float, colr: Color) -> void:
	ci.draw_polyline(PackedVector2Array([c + Vector2(-2.5 * dir, -5), c + Vector2(2.5 * dir, 0), c + Vector2(-2.5 * dir, 5)]), colr, 1.8, true)


func _draw_choice(ci: CanvasItem, box: Rect2, id: String, i: int, on: bool, dis: bool) -> void:
	Gfx.rrect(ci, box, Color(0, 0, 0, 0.28 if on else 0.18), 4, Color(1, 1, 1, 0.12 if on else 0.06), 1)
	var o: Array = settings.options(id)
	var n: int = o[1].size()
	var idx: int = o[1].find(settings.get_v(id))
	var tc := Gfx.TEXT if not dis else Color(Gfx.TEXT_DIM, 0.7)
	var txt: String = settings.value_text(id)
	var fs := 13
	while fs > 9 and Gfx.text_w(Gfx.bold(), txt, fs) > box.size.x - 70:
		fs -= 1
	Gfx.text_c(ci, Gfx.bold(), box.get_center() + Vector2(0, -2 if n <= 8 and not dis else 0), txt, fs, tc)
	if not dis:
		var ac := Color(Gfx.GOLD, 0.95) if on else Color(Gfx.TEXT_DIM, 0.55)
		var wrap := id not in ["resolution", "fps_limit", "monitor"]
		_chevron(ci, Vector2(box.position.x + 16, box.get_center().y), -1.0, ac if (wrap or idx > 0) else Color(ac, 0.2))
		_chevron(ci, Vector2(box.end.x - 16, box.get_center().y), 1.0, ac if (wrap or idx < n - 1) else Color(ac, 0.2))
		_hit(Rect2(box.position, Vector2(box.size.x / 2.0, box.size.y)), "arrow", {"i": i, "id": id, "dir": -1})
		_hit(Rect2(box.position + Vector2(box.size.x / 2.0, 0), Vector2(box.size.x / 2.0, box.size.y)), "arrow", {"i": i, "id": id, "dir": 1})
		if n > 1 and n <= 8:
			var pw := 14.0
			var gap := 3.0
			var total := n * pw + (n - 1) * gap
			for p in n:
				var px := box.get_center().x - total / 2.0 + p * (pw + gap)
				ci.draw_rect(Rect2(px, box.end.y - 4, pw, 2), Gfx.GOLD if p == idx else Color(1, 1, 1, 0.14))


func _draw_slider(ci: CanvasItem, box: Rect2, r: Dictionary, i: int, on: bool, dis: bool) -> void:
	var id: String = r["id"]
	var v: float = settings.get_f(id)
	var k: float = (v - r["min"]) / (r["max"] - r["min"])
	var tw := CTRL_W - 70.0
	var ty := box.get_center().y
	var track := Rect2(box.position.x, ty - 2, tw, 4)
	Gfx.rrect(ci, track, Color(1, 1, 1, 0.1), 2)
	Gfx.rrect(ci, Rect2(track.position, Vector2(tw * k, 4)), Gfx.GOLD if not dis else Color(Gfx.TEXT_DIM, 0.5), 2)
	if r["id"] in ["fov"]:
		var dk: float = (r["default"] - r["min"]) / (r["max"] - r["min"])
		ci.draw_rect(Rect2(track.position.x + tw * dk - 0.5, ty - 6, 1, 12), Color(1, 1, 1, 0.25))
	var kx: float = track.position.x + tw * k
	if on:
		ci.draw_circle(Vector2(kx, ty), 10.0, Color(Gfx.GOLD, 0.18))
	ci.draw_circle(Vector2(kx, ty), 6.5, Color(0.95, 0.95, 0.96) if not dis else Gfx.TEXT_DIM)
	ci.draw_circle(Vector2(kx, ty), 2.5, Gfx.GOLD if not dis else Color(0.3, 0.3, 0.3))
	var txt: String = settings.value_text(id)
	ci.draw_string(Gfx.bold(), Vector2(box.end.x - Gfx.text_w(Gfx.bold(), txt, 13), ty + 5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
		Gfx.TEXT if not dis else Gfx.TEXT_DIM)
	if not dis:
		_hit(Rect2(box.position.x - 8, box.position.y - 2, tw + 16, box.size.y + 4), "slider", {"i": i, "id": id})


func _draw_toggle(ci: CanvasItem, box: Rect2, id: String, on: bool, dis: bool) -> void:
	var v: bool = settings.get_b(id)
	var sw := Rect2(box.end.x - 42, box.get_center().y - 10, 42, 20)
	var bg := Color(Gfx.GOLD, 0.9) if v else Color(1, 1, 1, 0.12)
	if dis:
		bg = Color(1, 1, 1, 0.06)
	Gfx.rrect(ci, sw, bg, 10, Color(1, 1, 1, 0.15) if on and not v else Color(0, 0, 0, 0), 1)
	var kx := sw.end.x - 10 if v else sw.position.x + 10
	ci.draw_circle(Vector2(kx, sw.get_center().y), 7.0, Color(0.06, 0.06, 0.07) if v else Color(0.85, 0.86, 0.88))
	var txt := "On" if v else "Off"
	ci.draw_string(Gfx.bold(), Vector2(sw.position.x - 12 - Gfx.text_w(Gfx.bold(), txt, 13), sw.get_center().y + 5), txt,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, (Gfx.TEXT if v else Gfx.TEXT_DIM) if not dis else Color(Gfx.TEXT_DIM, 0.6))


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
			Gfx.text_c(ci, Gfx.bold(), r.get_center(), "PRESS..." if c < 2 else "BUTTON...", 10, Gfx.GOLD)
			continue
		if lab == "":
			var ph := "—"
			if c == 2 and id in ["p1_up", "p1_down", "p1_left", "p1_right"]:
				ph = "L-STICK"
			Gfx.text_c(ci, Gfx.font(), r.get_center(), ph, 10, Color(Gfx.TEXT_DIM, 0.45))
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
		var ps: bool = settings.playstation()
		var cols := {JOY_BUTTON_A: Color(0.42, 0.78, 0.32), JOY_BUTTON_B: Color(0.9, 0.3, 0.28),
			JOY_BUTTON_X: Color(0.3, 0.55, 0.95), JOY_BUTTON_Y: Color(0.95, 0.78, 0.2)}
		if ps:
			cols = {JOY_BUTTON_A: Color(0.45, 0.62, 0.95), JOY_BUTTON_B: Color(0.92, 0.35, 0.38),
				JOY_BUTTON_X: Color(0.85, 0.45, 0.8), JOY_BUTTON_Y: Color(0.3, 0.8, 0.7)}
		ci.draw_circle(c, 9.0, Color(cols[n], 0.22))
		ci.draw_arc(c, 9.0, 0, TAU, 24, cols[n], 1.4, true)
		Gfx.text_c(ci, Gfx.bold(), c + Vector2(0, -0.5), lab, 11, cols[n].lightened(0.25))
		return
	Gfx.text_c(ci, Gfx.bold(), c, lab, fs, Gfx.TEXT)


# ---------------------------------------------------------------- side panel

func _draw_side(_a: float) -> void:
	Gfx.rrect(self, SIDE, Color(0.045, 0.05, 0.06, 0.92), 6, Color(1, 1, 1, 0.07), 1)
	var c := _cur()
	if c.is_empty():
		return
	var x := SIDE.position.x + 22
	var w := SIDE.size.x - 44
	var y := SIDE.position.y + 30
	draw_string(Gfx.font(), Vector2(x, y), "%s  ·  %s" % [settings.TABS[tab], c["section"]], HORIZONTAL_ALIGNMENT_LEFT, w, 10, Gfx.TEXT_DIM)
	y += 30
	var title: String = String(c["label"]).to_upper()
	var fs := 22
	while fs > 14 and Gfx.text_w(Gfx.heading(), title, fs) > w:
		fs -= 1
	draw_string(Gfx.heading(), Vector2(x, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Gfx.TEXT)
	y += 12
	draw_rect(Rect2(x, y, 28, 2), Gfx.GOLD)
	y += 26
	var why: String = settings.disabled_reason(c["id"])
	if why != "":
		_lock(self, Vector2(x + 5, y - 4), 7, Gfx.GOLD)
		draw_string(Gfx.bold(), Vector2(x + 18, y), why, HORIZONTAL_ALIGNMENT_LEFT, w - 18, 12, Gfx.GOLD)
		y += 24
	var desc: String = c.get("desc", "")
	draw_multiline_string(Gfx.font(), Vector2(x, y), desc, HORIZONTAL_ALIGNMENT_LEFT, w, 13, -1, Color(Gfx.TEXT, 0.78))
	var lines := Gfx.font().get_multiline_string_size(desc, HORIZONTAL_ALIGNMENT_LEFT, w, 13).y
	y += lines + 18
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
	if c["type"] in ["bind", "button"]:
		y = _side_binds(x, y, w, c)
	if c["tab"] == 1 and c["id"].begins_with("vol_"):
		y = _side_buses(x, y, w)
	# bottom: what changes how
	var note := "Changes apply instantly and only on this PC."
	if c["id"] in settings.DISPLAY_KEYS:
		note = "Display changes ask you to confirm (15 s)."
	draw_rect(Rect2(x, SIDE.end.y - 46, w, 1), Color(1, 1, 1, 0.06))
	draw_string(Gfx.font(), Vector2(x, SIDE.end.y - 22), note, HORIZONTAL_ALIGNMENT_LEFT, w, 11, Color(Gfx.TEXT_DIM, 0.85))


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
		Gfx.text_c(self, Gfx.bold(), Vector2(cx, y - 3), ["LOW", "MED", "HIGH", "ULTRA"][p], 10, Gfx.GOLD if p == cur else Gfx.TEXT_DIM)
	y += 22
	for k in settings.PRESET_KEYS:
		var r: Dictionary = settings.row(k)
		var mine: bool = k == _cur()["id"]
		draw_string(Gfx.font(), Vector2(x, y), r["label"], HORIZONTAL_ALIGNMENT_LEFT, lx - x - 4, 11, Gfx.TEXT if mine else Gfx.TEXT_DIM)
		for p in 4:
			var v = settings.PRESETS[k][p]
			var s := ""
			match r["type"]:
				"toggle": s = "On" if v else "Off"
				"slider": s = "%dm" % int(v)
				_: s = String(r["opts"][int(v)])
			Gfx.text_c(self, Gfx.font(), Vector2(lx + p * cw + cw / 2.0, y - 4), s, 10, Gfx.TEXT if p == cur else Color(Gfx.TEXT_DIM, 0.8))
		y += 22
	return y + 10


func _side_display(x: float, y: float, w: float) -> float:
	var win := get_window()
	var scr := clampi(settings.get_i("monitor"), 0, maxi(DisplayServer.get_screen_count() - 1, 0)) if DisplayServer.get_name() != "headless" else 0
	var ss := DisplayServer.screen_get_size(scr) if DisplayServer.get_name() != "headless" else Vector2i(1920, 1080)
	var hz := DisplayServer.screen_get_refresh_rate(scr) if DisplayServer.get_name() != "headless" else 60.0
	y = _kv(x, y, w, "Window", "%dx%d" % [win.size.x, win.size.y])
	y = _kv(x, y, w, "Monitor %d" % (scr + 1), "%dx%d  @ %d Hz" % [ss.x, ss.y, roundi(hz)])
	y = _kv(x, y, w, "Monitors found", str(DisplayServer.get_screen_count() if DisplayServer.get_name() != "headless" else 1))
	return y


func _side_render(x: float, y: float, w: float) -> float:
	var win := get_window().size
	var k: float = settings.get_f("render_scale") / 100.0
	y = _kv(x, y, w, "Output", "%dx%d" % [win.x, win.y])
	y = _kv(x, y, w, "3D renders at", "%dx%d" % [roundi(win.x * k), roundi(win.y * k)], Gfx.GOLD)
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
	var sw := (w - 18) / 4.0
	for i in 4:
		var p: String = Gfx.SEATS[i]
		var r := Rect2(x + i * (sw + 6), y, sw, 34)
		Gfx.rrect(self, r, Color(Gfx.PLAYER[p], 0.18), 4, Color(Gfx.PLAYER[p], 0.7), 1)
		Gfx.player_shape(self, p, r.position + Vector2(16, 17), 6, Gfx.PLAYER[p])
		draw_string(Gfx.bold(), r.position + Vector2(30, 22), "CREW " + p, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT)
	y += 50
	draw_string(Gfx.font(), Vector2(x, y), "Vision cone  calm → alert", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.TEXT_DIM)
	y += 10
	for i in 24:
		draw_rect(Rect2(x + i * w / 24.0, y, w / 24.0 + 1, 10), Gfx.CONE_CALM.lerp(Gfx.CONE_ALERT, i / 23.0))
	y += 26
	Gfx.pill(self, Vector2(x + 44, y), "DANGER", 10, Color(Gfx.DANGER, 0.25), Gfx.DANGER, 9)
	Gfx.pill(self, Vector2(x + 130, y), "SAFE", 10, Color(Gfx.GOOD, 0.25), Gfx.GOOD, 9)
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
		draw_string(Gfx.font(), Vector2(x, y), "The HUD's key hints follow these bindings.", HORIZONTAL_ALIGNMENT_LEFT, w, 11, Gfx.TEXT_DIM)
		y += 18
		draw_string(Gfx.font(), Vector2(x, y), "ESC and the gamepad's MENU button are fixed.", HORIZONTAL_ALIGNMENT_LEFT, w, 11, Gfx.TEXT_DIM)
		y += 18
	return y


func _side_buses(x: float, y: float, w: float) -> float:
	for b in ["Master", "Music", "SFX", "UI", "Voice"]:
		var i := AudioServer.get_bus_index(b)
		if i < 0:
			continue
		var l := maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0))
		var k := clampf((l + 60.0) / 60.0, 0.0, 1.0)
		draw_string(Gfx.font(), Vector2(x, y), b, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.TEXT_DIM)
		Gfx.rrect(self, Rect2(x + 60, y - 8, w - 60, 6), Color(1, 1, 1, 0.07), 3)
		Gfx.rrect(self, Rect2(x + 60, y - 8, (w - 60) * k, 6), Gfx.GOOD.lerp(Gfx.GOLD, k), 3)
		y += 20
	return y


# ---------------------------------------------------------------- footer & modal

func _draw_footer() -> void:
	var keys: Array
	var pad: bool = settings.using_pad
	if listening:
		keys = [["ESC", "cancel"], ["BACKSPACE", "clear slot"]]
		var t := "Press a key or mouse button" if col < 2 else "Press a gamepad button or trigger"
		Gfx.text_c(self, Gfx.bold(), Vector2(W / 2.0, 604), t, 13, Gfx.GOLD)
	elif pad:
		keys = [["LB / RB", "tabs"], ["D-PAD", "select / change"], ["A", "use"], ["X", "clear"], ["Y", "reset tab"], ["B", "back"]]
	else:
		var c := _cur()
		var enter: String = {"bind": "rebind", "toggle": "toggle", "button": "reset"}.get(c.get("type", ""), "next")
		keys = [["Q / E", "tabs"], ["W / S", "select"], ["A / D", "change" if c.get("type") != "bind" else "slot"], ["ENTER", enter]]
		if c.get("type") == "bind":
			keys.append(["BACKSPACE", "clear"])
		keys.append_array([["R", "reset tab"], ["ESC", "back"]])
	var total := 0.0
	for k in keys:
		total += maxf(Gfx.text_w(Gfx.bold(), k[0], 12) + 10, 20) + 14 + Gfx.text_w(Gfx.font(), k[1], 12) + 22
	var x := W / 2.0 - total / 2.0
	for k in keys:
		x += Gfx.key_hint(self, Vector2(x, 626), k[0], k[1], 12) + 22
	var age := Gfx.now() - _toast_t
	if _toast != "" and age < 2.8:
		var al := clampf((2.8 - age) * 3.0, 0.0, 1.0) * clampf(age * 8.0, 0.0, 1.0)
		var r := Gfx.pill(self, Vector2(LIST.get_center().x, LIST.end.y - 22 - age * 2.0), _toast, 12, Color(0.06, 0.065, 0.08, 0.97 * al),
			Color(Gfx.DANGER if _toast_bad else Gfx.GOOD, al), 12)
		draw_rect(Rect2(r.position.x + 10, r.end.y - 1, r.size.x - 20, 1), Color(Gfx.DANGER if _toast_bad else Gfx.GOOD, 0.4 * al))


func _draw_revert(ci: CanvasItem) -> void:
	ci.draw_rect(Gfx.bleed(self, Rect2(0, 0, W, H)), Color(0, 0, 0, 0.55))
	var left := maxf(settings.revert_until - Gfx.now(), 0.0)
	var r := Rect2(W / 2.0 - 230, H / 2.0 - 100, 460, 200)
	Gfx.rrect(ci, r, Color(0.035, 0.038, 0.045, 0.99), 8, Color(1, 1, 1, 0.1), 1)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x * left / settings.REVERT_SECONDS, 2)), Gfx.GOLD)
	Gfx.text_c(ci, Gfx.heading(), Vector2(r.get_center().x, r.position.y + 44), "KEEP THESE DISPLAY SETTINGS?", 20, Gfx.TEXT)
	var c := Vector2(r.get_center().x, r.position.y + 98)
	ci.draw_arc(c, 22, 0, TAU, 40, Color(1, 1, 1, 0.08), 3, true)
	ci.draw_arc(c, 22, -PI / 2, -PI / 2 + TAU * left / settings.REVERT_SECONDS, 40, Gfx.GOLD, 3, true)
	Gfx.text_c(ci, Gfx.heading(), c, str(ceili(left)), 18, Gfx.TEXT)
	Gfx.text_c(ci, Gfx.font(), Vector2(c.x, c.y + 40), "Reverting automatically when the timer runs out.", 12, Gfx.TEXT_DIM)
	var kb := Rect2(r.get_center().x - 170, r.end.y - 44, 160, 30)
	var rb := Rect2(r.get_center().x + 10, r.end.y - 44, 160, 30)
	_hits.append([kb, "keep", null])
	_hits.append([rb, "revert", null])
	Gfx.rrect(ci, kb, Color(Gfx.GOLD, 0.9), 4)
	Gfx.text_c(ci, Gfx.bold(), kb.get_center(), "KEEP  ·  ENTER", 12, Color(0.06, 0.05, 0.03))
	Gfx.rrect(ci, rb, Color(1, 1, 1, 0.06), 4, Color(1, 1, 1, 0.16), 1)
	Gfx.text_c(ci, Gfx.bold(), rb.get_center(), "REVERT  ·  ESC", 12, Gfx.TEXT)
