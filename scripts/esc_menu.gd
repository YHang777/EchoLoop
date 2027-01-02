class_name EscMenu
extends CanvasLayer
## The Esc menu outside a heist: the walkable hideout, the classic hideout menu and the online
## waiting lobby. Esc always steps back one layer (a station's tab, a panel); at the top layer
## it opens this small menu instead of leaving silently: Resume, Settings, the way out of the
## screen (Leave hideout / Back to title / Leave lobby) and Exit game (not in a browser: a page
## can't quit). Gamepad Start opens it too; a phone's corner chip says "Menu" there (TouchBack).
## Its look is the heist's pause menu (hud.gd _draw_pause) and confirm (_draw_confirm), drawn
## here on its own layer because the hideout covers the HUD.
##
## Menu input only: nothing is paused, online or offline (the hideout has no simulation; the
## crew keeps walking around you). Layer 58: over the hideout (3 / 5) and online (50 / 55),
## under Settings (60), the corner Back chip (89) and the load curtain (90).

var game                       # game.gd
var ctx := ""                  # "hideout" (walking), "hideout_menu" (the classic tabs), "lobby"; "" = closed
var sel := 0
var confirm := {}              # {"title", "body", "yes", "do"}: a question over the menu
var _view: Control
var _t0 := -10.0               # opened (the entrance motion)
var _c0 := -10.0               # the confirm opened
var _press_at := -10.0
var _hits: Array = []          # [[Rect2, row], ...] from the last draw (_view space)
var _foot: Array = []          # the footer's hint hits
var _no_close_until := 0       # ms: a browser's pointer-lock Esc arriving after the menu opened for it


func _ready() -> void:
	layer = 58
	_view = Control.new()
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.draw.connect(_draw_menu)
	add_child(_view)
	Gfx.keep_centered(_view)
	visible = false


func is_open() -> bool:
	return ctx != ""


func open(c: String) -> void:
	if ctx != "":
		ctx = c
		return
	ctx = c
	sel = 0
	confirm = {}
	_t0 = Gfx.now()
	visible = true
	if game != null:
		game.tablet_up = false
		game.emote_wheel = false
		var hw = game.get("hideout_world")
		if hw != null and hw.lobby != null:
			hw.lobby.wheel = false
		game._play_ui("ui_open", -8.0)
	GameSettings.inst().clear_toggles()
	_view.queue_redraw()


func close() -> void:
	ctx = ""
	confirm = {}
	visible = false


## The rows: [id, label].
func items() -> Array:
	var out: Array = [["resume", "Resume"], ["settings", "Settings"]]
	if game == null:
		return out
	var st: int = game.state
	var online: bool = game.net.active
	match ctx:
		"hideout", "hideout_menu":
			if st == game.State.TITLE:
				out.append(["leave", "Back to title"])         # (the hideout from the title: leaving is the title)
			elif st == game.State.LOBBY:
				out.append(["leave", "Leave hideout"])
				out.append(["lobby", "Leave lobby" if online else "Back to title"])
			else:
				out.append(["leave", "Leave hideout"])
				out.append(["title", "Back to title"])
		"lobby":
			out.append(["lobby", "Leave lobby" if online else "Back to title"])
	if not DemoMode.web():
		out.append(["quit", "Exit game"])
	return out


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if ctx == "" or game == null or not is_instance_valid(game):
		return
	if game.settings_open:
		return       # Settings over us takes its own input; closing it comes back here
	Touch.note(event)              # (taps on the menu are a finger: no keyboard hints after them)
	var vpt := get_viewport()
	vpt.set_input_as_handled()     # nothing under the menu moves, turns or clicks
	if event is InputEventMouseMotion:
		if Touch.on and event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var i := _row_at(_local(event.position))
		if i >= 0 and i != sel and confirm.is_empty():
			sel = i
			game._play_ui("ui_hover")
		return
	if event is InputEventScreenTouch:
		if not event.pressed:
			_tap(_local(event.position))
		return
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
				and not (Touch.on and event.device == InputEvent.DEVICE_ID_EMULATION):
			_tap(_local(event.position))
		return
	var k := _key(event)
	if k < 0:
		return
	if not confirm.is_empty():
		game._menu_sound(k)
		if k in [KEY_ENTER, KEY_KP_ENTER]:
			var act: Callable = confirm["do"]
			confirm = {}
			act.call()
		elif k == KEY_ESCAPE:
			confirm = {}
		return
	var rows := items()
	sel = clampi(sel, 0, rows.size() - 1)
	game._menu_sound(k)
	match k:
		KEY_W, KEY_UP:
			sel = posmod(sel - 1, rows.size())
		KEY_S, KEY_DOWN:
			sel = posmod(sel + 1, rows.size())
		KEY_ESCAPE:
			if Time.get_ticks_msec() >= _no_close_until:
				close()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			pick(String(rows[sel][0]))


## A key press or a gamepad button as a menu key (A = Enter, B / Start = Esc, D-pad = arrows).
func _key(event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and not event.echo:
		return event.physical_keycode
	if event is InputEventJoypadButton and event.pressed:
		return {JOY_BUTTON_DPAD_UP: KEY_UP, JOY_BUTTON_DPAD_DOWN: KEY_DOWN, JOY_BUTTON_A: KEY_ENTER,
			JOY_BUTTON_B: KEY_ESCAPE, JOY_BUTTON_START: KEY_ESCAPE}.get(event.button_index, -1)
	return -1


func _local(p: Vector2) -> Vector2:
	return _view.get_global_transform_with_canvas().affine_inverse() * p


func _row_at(p: Vector2) -> int:
	for h in _hits:
		if (h[0] as Rect2).has_point(p):
			return int(h[1])
	return -1


func _tap(p: Vector2) -> void:
	var fk := Ui.hint_key_at(_foot, p)
	if fk > 0:
		Ui.send_key(fk)
		return
	if not confirm.is_empty():
		return
	var i := _row_at(p)
	if i >= 0:
		sel = i
		game._menu_sound(KEY_ENTER)
		pick(String(items()[i][0]))


## Opened because the browser took the pointer back (its Esc): a late Esc doesn't shut it again.
func hold_open(ms := 300) -> void:
	_no_close_until = Time.get_ticks_msec() + ms


func pick(id: String) -> void:
	_press_at = Gfx.now()
	var g = game
	var prog = g.prog
	match id:
		"resume":
			close()
		"settings":
			g._open_settings()       # (Settings closes back to this menu)
		"leave":
			close()
			_leave_hideout()
		"title":
			var body := "Your progress on this heist ends here."
			var note: String = prog.walk_away_note(g)
			if note != "":
				body += "\n" + note
			ask("Leave to the title?", body, "leave", func() -> void:
				close()
				_leave_hideout(false)
				g._leave_to_title())
		"lobby":
			var go := func() -> void:
				close()
				_leave_hideout(false)
				g._reset_ui()
				g.cancel_deal()
				g.net.leave()
				g.set_players(1)
				g.state = g.State.TITLE
			if g.net.active:
				ask("Leave the lobby?", "You'll leave the online crew.", "leave", go)
			else:
				go.call()
		"quit":
			ask("Quit Take It Back?", "Your crew, cash and unlocks are saved.", "quit", func() -> void:
				close()
				g.quit_game())


## Out of the hideout (walkable and / or the classic tabs). `apply`: close the tabs the way
## their own Esc did (a fresh briefing's changed loadout re-deals the heist).
func _leave_hideout(apply := true) -> void:
	var prog = game.prog
	if prog.hideout.visible:
		if apply:
			prog.hideout.close()
		else:
			prog.hideout.visible = false
	var hw = game.get("hideout_world")
	if hw != null and hw.active:
		game._play_ui("ui_back", -8.0)
		hw.leave()


func ask(title: String, body: String, yes: String, action: Callable) -> void:
	confirm = {"title": title, "body": body, "yes": yes, "do": action}
	_c0 = Gfx.now()


func _process(_d: float) -> void:
	if ctx != "":
		if game == null or not is_instance_valid(game):
			close()
			return
		_view.queue_redraw()


# ---------------------------------------------------------------- drawing (hud.gd's pause look)

func _draw_menu() -> void:
	_hits = []
	_foot = []
	if ctx == "" or game == null or game.settings_open:
		return
	var c := _view
	var W := c.size.x
	var H := c.size.y
	var a := Ui.ease_out((Gfx.now() - _t0) / Ui.MED)
	Ui.scrim(c, Rect2(-W, -H, W * 3, H * 3), a)
	var rows := items()
	sel = clampi(sel, 0, rows.size() - 1)
	var online: bool = game.net.active
	var top := 112.0 if online else 90.0
	var cols := 2 if Ui.compact else 1
	var rstep := 50.0 if Ui.compact else 42.0
	var ph := top + ceili(rows.size() / float(cols)) * rstep + (14.0 if footer_keys().is_empty() else 54.0)
	var pw := minf(620.0, W - 40.0) if Ui.compact else 380.0
	var r := Rect2(W / 2.0 - pw / 2.0, maxf(8.0, H / 2.0 - ph / 2.0), pw, ph)
	if Touch.on and TouchBack.at_top(game):
		# a short phone: the corner Back button stays top left over the walkable hideout / lobby
		# (touch_back.gd); the card keeps right of it rather than under it
		var bt := TouchBack.corner_rect("Back", true, Vector2(W, H))
		if r.position.y < bt.end.y + 8.0 and r.position.x < bt.end.x + 8.0:
			r.position.x = bt.end.x + 8.0
			r.size.x = minf(pw, W - 12.0 - r.position.x)
	var sc := lerpf(0.96, 1.0, a)
	var pc := r.get_center()
	c.draw_set_transform(pc - pc * sc, 0.0, Vector2(sc, sc))
	Ui.panel(c, r, 1, a, Gfx.GOLD, Ui.R_LG)
	var eb := "ONLINE LOBBY" if ctx == "lobby" else ("THE PRINT SHOP" if ctx == "hideout" else "HIDEOUT")
	Ui.eyebrow(c, r.position + Vector2(28, 34), eb, Color(Gfx.GOLD, 0.85 * a))
	Ui.display(c, r.position + Vector2(27, 66), "Menu", 32, Color(Gfx.TEXT, a))
	if online:
		var sub := "THE CREW KEEPS GOING ONLINE"
		Ui.badge(c, Vector2(r.position.x + 28 + Ui.badge_w(sub, 11) / 2.0, r.position.y + 88), sub, Gfx.GOLD, 11, 8.0, a)
	for i in rows.size():
		var it: Array = rows[i]
		var y: float = r.position.y + top + (i / cols) * rstep
		var on: bool = i == sel and confirm.is_empty()
		var k := Ui.glide(["esc_menu", i], 1.0 if on else 0.0, 22.0)
		var row := Rect2(r.position.x + 14, y, r.size.x - 28, 36)
		if Ui.compact:
			var cw := (r.size.x - 28 - 8) / 2.0
			row = Rect2(r.position.x + 14 + (i % 2) * (cw + 8), y, cw, 44)
		_hits.append([_unscale(row, pc, sc), i])
		Ui.row_select(c, row, k * a)
		var col: Color = Color(Gfx.TEXT_DIM, 0.9).lerp(Gfx.TEXT, k)
		var lx: float = row.position.x + 18 + 4 * k
		if not Ui.lite:
			var gid: String = {"resume": "resume", "settings": "settings", "leave": "hideout" if ctx != "lobby" else "leave",
				"title": "title", "lobby": "leave", "quit": "door"}.get(String(it[0]), "")
			Ui.glyph(c, gid, Vector2(lx + 7, row.get_center().y), 14.0, Color(Color(Gfx.TEXT_DIM, 0.75).lerp(Gfx.GOLD, k), a))
			lx += 24
		var quit_col: Color = Gfx.DANGER.lightened(0.25) if String(it[0]) == "quit" else Gfx.TEXT
		var sq := (1.0 + 0.08 * Ui.sel_bump(["esc_menu", i], on)) * (Ui.press_k(Gfx.now() - _press_at) if on else 1.0)
		var lc := Vector2(lx, row.get_center().y)
		c.draw_set_transform(pc - pc * sc + lc * sc - lc * sc * sq, 0.0, Vector2(sc * sq, sc * sq))
		c.draw_string(Gfx.heading(), Vector2(lx, row.get_center().y + 6), String(it[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 18,
			Color(col.lerp(quit_col, 0.35 if String(it[0]) == "quit" else 0.0), a))
		c.draw_set_transform(pc - pc * sc, 0.0, Vector2(sc, sc))
	var fh: Array = []
	var keys := footer_keys()
	if not keys.is_empty():
		fh = Ui.footer(c, Rect2(r.position.x, r.end.y - 48, r.size.x, 48), keys, a)
	c.draw_set_transform(Vector2.ZERO)
	if confirm.is_empty():
		for h in fh:
			_foot.append([_unscale(h[0], pc, sc), h[1]])
		return
	_draw_confirm(W, H)


## The menu's footer hints: a keyboard's keys, or a pad's buttons (Ui.key_hint shows them as
## menu_glyph's D-pad, A and B); a phone has none (its rows are tapped and the corner Back
## button closes the menu: no ESC keycap, no second Resume).
func footer_keys() -> Array:
	if _fingers():
		return []
	if Ui.compact and not GameSettings.inst().using_pad:
		return [["ESC", "Resume"]]
	return [["W / S", "Select"], ["ENTER", "Choose"], ["ESC", "Resume"]]


## A phone or tablet played by touch (no pad in hand): the footer shows no keyboard keys.
func _fingers() -> bool:
	return Touch.on and not GameSettings.inst().using_pad


## A rect drawn under the panel's entrance scale, in plain _view space (for the mouse).
func _unscale(rr: Rect2, pc: Vector2, sc: float) -> Rect2:
	return Rect2(pc + (rr.position - pc) * sc, rr.size * sc)


func _draw_confirm(W: float, H: float) -> void:
	var c := _view
	var paras: PackedStringArray = String(confirm["body"]).split("\n", false)
	var bw := minf(400.0, W - 100.0)
	var body_h := 0.0
	for i in paras.size():
		body_h += Gfx.font().get_multiline_string_size(paras[i], HORIZONTAL_ALIGNMENT_LEFT, bw, 13).y + (6.0 if i > 0 else 0.0)
	var h := maxf(96.0 + body_h + 20.0 + 48.0, 172.0)
	var w := minf(460.0, W - 40.0)
	var r := Rect2(W / 2.0 - w / 2.0, H / 2.0 - h / 2.0, w, h)
	var a := Ui.ease_out((Gfx.now() - _c0) / Ui.MED)
	Ui.scrim(c, Rect2(-W, -H, W * 3, H * 3), a)
	var sc := lerpf(0.96, 1.0, a)
	var pc := r.get_center()
	c.draw_set_transform(pc - pc * sc, 0.0, Vector2(sc, sc))
	Ui.panel(c, r, 1, a, Gfx.DANGER, Ui.R_LG)
	var yes := String(confirm["yes"])
	var eb: String = {"leave": "LEAVE", "quit": "QUIT GAME"}.get(yes, yes.to_upper())
	Ui.eyebrow(c, r.position + Vector2(30, 36), eb, Color(Gfx.DANGER.lightened(0.2), 0.95 * a))
	Ui.display(c, r.position + Vector2(29, 68), String(confirm["title"]), 28, Color(Gfx.TEXT, a))
	var y := r.position.y + 96.0
	for i in paras.size():
		var ph := Gfx.font().get_multiline_string_size(paras[i], HORIZONTAL_ALIGNMENT_LEFT, bw, 13).y
		c.draw_multiline_string(Gfx.font(), Vector2(r.position.x + 30, y), paras[i], HORIZONTAL_ALIGNMENT_LEFT, bw, 13, -1,
			Color(Gfx.TEXT_DIM.lightened(0.18), a) if i == 0 else Color(Gfx.TEXT_DIM.lightened(0.05), 0.95 * a))
		y += ph + 6.0
	# (a phone: its two answers as tap buttons, even after a stray key made Touch.last false)
	var lt := Touch.last
	if _fingers():
		Touch.last = true
	var fh := Ui.footer(c, Rect2(r.position.x, r.end.y - 48, r.size.x, 48), [["ENTER", Ui.cap(yes)], ["ESC", "Cancel"]], a, 0)
	Touch.last = lt
	for hh in fh:
		_foot.append([_unscale(hh[0], pc, sc), hh[1]])
	c.draw_set_transform(Vector2.ZERO)
