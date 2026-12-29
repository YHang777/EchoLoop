extends Control
## Settings > Gameplay > Help > Copy bug report: the card that shows the report before it is
## copied ("This is what gets copied"), with Copy and Close. Copy puts the text on the
## clipboard inside the press (the browser needs the click's user activation: Clip.copy) and
## closes the card with "Bug report copied · paste it to the developer". Nothing is sent.
##
## Keyboard: Enter / Space / C copy, Esc closes, arrows / W S / Page keys scroll. Gamepad: A
## copies, B closes, the D-pad or a stick scrolls. Mouse and touch: the buttons act on
## release over the same button, a drag or the wheel scrolls the text, a tap outside the card
## (or a right click) closes it. A child of scripts/settings_ui.gd, which hands it every event
## (already local) while it is open. Presentation only.

var menu                       # settings_ui.gd (its W / H, its toast and its sounds)
var text := ""
var _lines := PackedStringArray()
var _wrap_w := -1.0
var _scroll := 0.0
var _t0 := 0.0
var _hits: Array = []          # [Rect2, "copy" / "close" / "box" / "card"] as last drawn
var _press := ""               # what a mouse / finger press began on
var _press_at := Vector2.INF
var _dragged := false
var _copy_wait := -1.0         # web: an async clipboard write was asked for (Clip.poll)
var _msg := ""
var _msg_at := -10.0
var _box := Rect2()
const LH := 17.0               # a text line
const FS := 12

const COPIED := "Bug report copied · paste it to the developer"
const FAILED := "Couldn't copy here. Take a screenshot of this card instead."


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func open(report: String) -> void:
	text = report
	_wrap_w = -1.0
	_scroll = 0.0
	_t0 = Gfx.now()
	_msg = ""
	_press = ""
	_copy_wait = -1.0
	visible = true


func close() -> void:
	visible = false
	_press = ""
	_copy_wait = -1.0


func _process(delta: float) -> void:
	if not visible:
		return
	if _copy_wait >= 0.0:
		var r: String = Clip.poll()
		if r != "wait" or Gfx.now() - _copy_wait > 2.0:
			_copy_wait = -1.0
			_copied(r == "ok")
	# a stick scrolls the text (the D-pad steps it)
	var ay := 0.0
	for d in Input.get_connected_joypads():
		for ax in [JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_Y]:
			var v := Input.get_joy_axis(d, ax)
			if absf(v) > 0.3:
				ay = v
	if ay != 0.0:
		scroll_by(ay * 520.0 * delta)
	queue_redraw()


## Presses Copy, as the button would (inside the caller's input event: the web's copy).
func copy() -> void:
	var r: String = Clip.copy(text)
	_sound("button", -8.0, 1.5)
	if r == "wait":
		_copy_wait = Gfx.now()
	else:
		_copied(r == "ok")


func _copied(ok: bool) -> void:
	if ok:
		close()
		if menu != null:
			menu.toast(COPIED)
			menu._sound("unlock", -10.0, 1.3)
	else:
		_msg = FAILED
		_msg_at = Gfx.now()
		_sound("ui_buzz", 0.0, 1.0)


func _sound(n: String, db := -12.0, pitch := 1.0) -> void:
	if menu != null:
		menu._sound(n, db, pitch)


func scroll_by(dy: float) -> void:
	_scroll = clampf(_scroll + dy, 0.0, _max_scroll())


func _max_scroll() -> float:
	return maxf(0.0, _lines.size() * LH + 12.0 - _box.size.y)


# ---------------------------------------------------------------- input

## One event from the menu (mouse positions already in the menu's coordinates).
func handle(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		var k: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		match k:
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_C:
				if not event.echo:
					copy()
			KEY_ESCAPE, KEY_BACKSPACE:
				if not event.echo:
					close()
					_sound("lever", -10.0, 0.9)
			KEY_UP, KEY_W:
				scroll_by(-LH * 2.0)
			KEY_DOWN, KEY_S:
				scroll_by(LH * 2.0)
			KEY_PAGEUP:
				scroll_by(-_box.size.y * 0.8)
			KEY_PAGEDOWN:
				scroll_by(_box.size.y * 0.8)
			KEY_HOME:
				_scroll = 0.0
			KEY_END:
				_scroll = _max_scroll()
		return
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_A:
				copy()
			JOY_BUTTON_B, JOY_BUTTON_START:
				close()
				_sound("lever", -10.0, 0.9)
			JOY_BUTTON_DPAD_UP:
				scroll_by(-LH * 3.0)
			JOY_BUTTON_DPAD_DOWN:
				scroll_by(LH * 3.0)
		return
	if event is InputEventMouseMotion:
		if _press != "" and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			if _dragged or event.position.distance_to(_press_at) > 10.0:
				_dragged = true
				scroll_by(-event.relative.y)
		return
	if event is InputEventMouseButton:
		var e := event as InputEventMouseButton
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if e.pressed:
				scroll_by(-LH * 3.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else LH * 3.0)
			return
		if e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
			close()
			return
		if e.button_index != MOUSE_BUTTON_LEFT:
			return
		if e.pressed:
			_press = _hit_at(e.position)
			_press_at = e.position
			_dragged = false
			return
		var was := _press
		_press = ""
		if was == "" or _dragged or _hit_at(e.position) != was:
			return
		match was:
			"copy":
				copy()
			"close", "outside":
				close()
				_sound("lever", -10.0, 0.9)


## What is under p: "copy", "close", "box", "card" or "outside".
func _hit_at(p: Vector2) -> String:
	for h in _hits:
		if (h[0] as Rect2).has_point(p):
			return h[1]
	return "outside"


# ---------------------------------------------------------------- drawing

func _card_rect() -> Rect2:
	var w: float = menu.W if menu != null else size.x
	var h: float = menu.H if menu != null else size.y
	if Ui.compact:
		return Rect2(8, 6, w - 16, h - 12)
	return Rect2(w / 2.0 - 340, h / 2.0 - 262, 680, 524)


func _draw() -> void:
	Gfx.font_context(get_instance_id())
	_draw_card()
	Gfx.font_context_end()


func _draw_card() -> void:
	var a := Ui.ease_out((Gfx.now() - _t0) / Ui.MED)
	var w: float = menu.W if menu != null else size.x
	var h: float = menu.H if menu != null else size.y
	Ui.scrim(self, Gfx.bleed(self, Rect2(0, 0, w, h)), a)
	var r := _card_rect()
	r.position.y += (1.0 - a) * 12.0
	var c := Ui.compact
	_hits = [[r, "card"]]
	Ui.rrect(self, r, Color(Ui.INK_1.darkened(0.12), 1.0), Ui.R_LG)     # (opaque: Settings' text behind never shows through)
	Ui.panel(self, r, 1, 1.0, Gfx.GOLD)
	var pad := 16.0 if c else 30.0
	var x := r.position.x + pad
	var iw := r.size.x - pad * 2.0
	var y := r.position.y + (26.0 if c else 38.0)
	# a little round bug in a gold ring: the help card, friendly not alarming
	var ic := Vector2(r.end.x - pad - 22, y - 4 + (4.0 if c else 10.0))
	draw_circle(ic, 17.0, Color(Gfx.GOLD, 0.1))
	draw_arc(ic, 17.0, 0, TAU, 32, Color(Gfx.GOLD, 0.6), 1.5, true)
	_bug_glyph(ic + Vector2(0, 1), 1.0)
	Ui.eyebrow(self, Vector2(x, y), "HELP  ·  BUG REPORT", Color(Gfx.GOLD, 0.9), 11)
	y += 28.0 if c else 32.0
	Ui.display(self, Vector2(x, y), "This is what gets copied", 20 if c else 26, Gfx.TEXT)
	y += 20.0 if c else 24.0
	draw_string(Gfx.font(), Vector2(x, y), "Nothing is sent anywhere. Paste it to the developer, with what you were doing.",
		HORIZONTAL_ALIGNMENT_LEFT, iw - 44, 12, Gfx.TEXT_DIM.lightened(0.15))
	y += 22.0
	# what it never holds, ticked off (the reason to trust the Copy button)
	var cx := x
	for s in ["No names", "No room codes", "No IP addresses", "No folder names"]:
		var tw := Gfx.text_w(Gfx.bold(), s, 11)
		var chip := Rect2(cx, y - 13, tw + 30, 20)
		if chip.end.x > r.end.x - pad:
			break
		Ui.rrect(self, chip, Color(Gfx.GOOD, 0.1), 10, Color(Gfx.GOOD, 0.35), 1)
		Ui.check(self, chip.position + Vector2(11, 10), 3.5, Gfx.GOOD, 1.6)
		draw_string(Gfx.bold(), chip.position + Vector2(20, 14), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.GOOD.lightened(0.3))
		cx = chip.end.x + 8
	y += 16.0
	var foot := 58.0 if c else 76.0
	_box = Rect2(x, y, iw, r.end.y - foot - y)
	_hits.push_front([_box, "box"])
	_draw_text_box()
	# the buttons: Copy (the gold one) and Close. A phone with the corner "‹ Back" up: that is
	# the Close, so only Copy, in the room right of it (TouchBack.corner_rect)
	var bh := 40.0 if c else 44.0
	var by := r.end.y - foot + (foot - bh) / 2.0
	var lo := r.position.x + pad
	var back := Touch.on and TouchBack.showing
	if back:
		lo = maxf(lo, TouchBack.corner_rect("Back", false, Vector2(w, h)).end.x + 16.0)
	var mid := (lo + r.end.x - pad) / 2.0
	var bw := 190.0 if not c else minf(220.0, (r.end.x - pad - lo) / 2.0 - 8.0)
	var cb := Rect2(mid - bw / 2.0, by, bw, bh) if back else Rect2(mid - bw - 8, by, bw, bh)
	var xb := Rect2(mid + 8, by, bw, bh) if not back else Rect2()
	_hits.push_front([cb, "copy"])
	if not back:
		_hits.push_front([xb, "close"])
	var pk := _press == "copy" and not _dragged
	Ui.glow(self, cb, 10, Color(Gfx.GOLD, 0.3), 12.0)
	Ui.grad_rrect(self, cb.grow(-1.0 if pk else 0.0), Ui.ACCENT_HI, Gfx.GOLD, 10)
	if not back:
		Ui.rrect(self, xb, Color(1, 1, 1, 0.1 if _press == "close" else 0.06), 10, Color(1, 1, 1, 0.16), 1)
	var gs = GameSettings.inst()
	for b in [[cb, "Copy", "ENTER", Ui.ACCENT_INK], [xb, "Close", "ESC", Gfx.TEXT]].slice(0, 1 if back else 2):
		var br: Rect2 = b[0]
		var touch: bool = Touch.on and not (gs != null and gs.using_pad)     # (a phone: a tap, no keycaps)
		var key: String = gs.menu_glyph(b[2]) if gs != null else String(b[2])
		var lw := Gfx.text_w(Gfx.heading(), b[1], 16)
		var kw := 0.0 if touch else Ui.keycap_w(key, 12) + 10.0
		var lx := br.get_center().x - (lw + kw) / 2.0
		draw_string(Gfx.heading(), Vector2(lx, br.get_center().y + 6), b[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, b[3])
		if not touch:
			Ui.keycap_c(self, lx + lw + 10, br.get_center().y, key, 12)
	if _msg != "":
		Ui.toast(self, Vector2(r.get_center().x, by - 26), _msg, Gfx.DANGER, Gfx.now() - _msg_at, 4.0)


## A small cute beetle (round shell, a seam, spots, six legs, two antennae), centred on c.
func _bug_glyph(c: Vector2, s: float) -> void:
	var col := Gfx.GOLD
	for side in [-1.0, 1.0]:
		for k in 3:
			var a := c + Vector2(side * 5.0, -2.0 + k * 4.0) * s
			draw_line(a, a + Vector2(side * 4.5, (k - 1) * 2.2) * s, Color(col, 0.85), 1.4, true)
		draw_line(c + Vector2(side * 2.0, -8.0) * s, c + Vector2(side * 4.5, -12.0) * s, Color(col, 0.85), 1.2, true)
		draw_circle(c + Vector2(side * 4.8, -12.3) * s, 1.2 * s, col)
	draw_circle(c + Vector2(0, -7.0) * s, 3.2 * s, col.darkened(0.25))
	Gfx.ellipse(self, c + Vector2(0, 1.0) * s, Vector2(6.2, 7.2) * s, col, 20)
	draw_line(c + Vector2(0, -5.5) * s, c + Vector2(0, 8.0) * s, Color(Ui.ACCENT_INK, 0.8), 1.2, true)
	for p in [Vector2(-3.0, -1.0), Vector2(3.2, 0.5), Vector2(-2.6, 4.2), Vector2(2.8, 4.6)]:
		draw_circle(c + p * s, 1.1 * s, Color(Ui.ACCENT_INK, 0.75))
	draw_circle(c + Vector2(-2.5, -3.0) * s, 1.3 * s, Color(1, 1, 1, 0.45))


func _draw_text_box() -> void:
	var b := _box
	Ui.rrect(self, b, Color(Ui.INK_0, 0.9), 8, Color(1, 1, 1, 0.08), 1)
	var tw := b.size.x - 30.0
	if tw != _wrap_w:
		_wrap_w = tw
		_lines = wrap_text(text, Gfx.font(), FS, tw)
		_scroll = clampf(_scroll, 0.0, _max_scroll())
	var top := b.position.y + 8.0
	var first := int(floor(_scroll / LH))
	var off := _scroll - first * LH
	var n := int(ceil(b.size.y / LH)) + 1
	for i in range(first, mini(first + n, _lines.size())):
		var ly := top + (i - first) * LH - off + FS
		if ly - FS < b.position.y + 2.0 or ly > b.end.y - 4.0:
			continue      # (only whole lines inside the box)
		var s: String = _lines[i]
		var col := Gfx.TEXT if i == 0 else Color(Gfx.TEXT, 0.82)
		if s.begins_with("  ERR") or s.contains("ERROR:"):
			col = Gfx.DANGER.lightened(0.25)
		elif s.contains("WARNING:"):
			col = Gfx.GOLD.lightened(0.1)
		elif s.begins_with("Log (") or s.begins_with("Heist feed") or s.begins_with("What happened"):
			col = Color(Gfx.GOLD, 0.9)
		var f := Gfx.bold() if i == 0 else Gfx.font()
		var colon := s.find(": ")
		if colon > 0 and colon < 14 and not s.begins_with(" "):     # "Renderer: ..." with the key a little dimmer
			var k := s.left(colon + 1)
			draw_string(Gfx.bold(), Vector2(b.position.x + 14, ly), k, HORIZONTAL_ALIGNMENT_LEFT, -1, FS, Gfx.TEXT_DIM.lightened(0.2))
			draw_string(f, Vector2(b.position.x + 14 + Gfx.text_w(Gfx.bold(), k + " ", FS), ly), s.substr(colon + 2),
				HORIZONTAL_ALIGNMENT_LEFT, -1, FS, col)
		else:
			draw_string(f, Vector2(b.position.x + 14, ly), s, HORIZONTAL_ALIGNMENT_LEFT, -1, FS, col)
	# fades where the text runs on, and a thin scrollbar
	var more := _max_scroll()
	if more > 0.0:
		if _scroll < more - 1.0:
			Ui.vfade(self, Rect2(b.position.x + 1, b.end.y - 26, b.size.x - 2, 25), Color(Ui.INK_0, 0.95), true)
		if _scroll > 1.0:
			Ui.vfade(self, Rect2(b.position.x + 1, b.position.y + 1, b.size.x - 2, 18), Color(Ui.INK_0, 0.95))
		var tr := Rect2(b.end.x - 8, b.position.y + 8, 3, b.size.y - 16)
		Ui.rrect(self, tr, Color(1, 1, 1, 0.05), 1.5)
		var k := b.size.y / (b.size.y + more)
		var hh := maxf(tr.size.y * k, 18.0)
		Ui.rrect(self, Rect2(tr.position.x, tr.position.y + (tr.size.y - hh) * (_scroll / more), 3, hh), Color(1, 1, 1, 0.28), 1.5)


## The report's lines wrapped to `w` px (words kept whole; a word too long is cut).
static func wrap_text(t: String, f: Font, fs: int, w: float) -> PackedStringArray:
	var out := PackedStringArray()
	for raw in t.split("\n"):
		var line := String(raw)
		if f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= w:
			out.append(line)
			continue
		var indent := "    " if line.begins_with(" ") else "  "
		var cur := ""
		for word in line.split(" "):
			var nxt := word if cur == "" else cur + " " + word
			if cur != "" and f.get_string_size(nxt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
				out.append(cur)
				cur = indent + word
			else:
				cur = nxt
			while f.get_string_size(cur, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w and cur.length() > 8:
				var cut := cur.length() - 1
				while cut > 8 and f.get_string_size(cur.left(cut), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
					cut -= 1
				out.append(cur.left(cut))
				cur = indent + cur.substr(cut)
		if cur.strip_edges() != "":
			out.append(cur)
	return out
