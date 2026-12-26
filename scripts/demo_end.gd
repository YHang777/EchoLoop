extends CanvasLayer
## The browser demo's end screen and its "Get the full game" call to action (demo_mode.gd).
## Added by game.gd only when DemoMode.active(). Shows once, after the training and
## DemoMode.CASING_JOBS Casing wins (when the payout receipt is closed); the title keeps a
## small store chip. Presentation only: never touches the simulation.

const W := 1152.0
const H := 648.0
const SEEN_KEY := "demo_end_seen"

var game
var shown_at := -1.0          # Gfx.now() when the end screen opened, -1 = closed
var _sig := ""
var _c: Control               # the drawing canvas (16:9, centred)
var _buy := Rect2()           # last-drawn buttons (mouse)
var _keep := Rect2()
var _chip := Rect2()
var _hover := ""
var _press_at := -10.0       # the store button pressed: it squishes


func _ready() -> void:
	layer = 60
	game = get_parent()
	_c = Control.new()
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_c)
	Gfx.keep_centered(_c)
	_c.draw.connect(_draw_all)
	if "--demo-end-preview" in OS.get_cmdline_user_args():
		# (the page's ?demo_end: shows the end screen for a look, without marking it seen)
		get_tree().create_timer(1.0).timeout.connect(func() -> void: shown_at = Gfx.now())


func is_open() -> bool:
	return shown_at >= 0.0


func seen() -> bool:
	var p = game.prog
	return p != null and p.cfg != null and bool(p.cfg.get_value(Progression.SECTION, SEEN_KEY, false))


## Opens the end screen (and remembers that it was shown, in the save).
func open() -> void:
	shown_at = Gfx.now()
	var p = game.prog
	if p != null and p.cfg != null:
		p.cfg.set_value(Progression.SECTION, SEEN_KEY, true)
		p.save()
	_c.queue_redraw()


func close() -> void:
	shown_at = -1.0
	_c.queue_redraw()


func _title_idle() -> bool:
	var g = game
	return g.state == g.State.TITLE and not g.settings_open and g.intro == null and g.prog != null \
		and not g.prog.hideout.visible and g.confirm.is_empty() \
		and not (Ui.compact and g.prog.ui_blocking())     # (a phone: not over the walkable hideout's crew fund either)


func _process(_d: float) -> void:
	var g = game
	if g == null or g.prog == null:
		return
	if not is_open() and not seen() and DemoMode.finished(g.prog) and not g.prog.payout_ui.visible \
			and (g.state in [g.State.WON, g.State.TITLE] or g.prog.hideout.visible):
		open()
	# re-recorded only while open, or when the title pill shows / hides (every redraw rebuilds
	# its GPU buffers: on built-in GPUs in the browser that was a measurable share of the frame)
	var sig := "%s|%s|%s" % [is_open(), _title_idle(), get_viewport().get_visible_rect().size]
	if is_open() or sig != _sig:
		_sig = sig
		_c.queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var p := _local(event.position)
		_hover = "buy" if _buy.has_point(p) else ("keep" if _keep.has_point(p) else ("chip" if _chip.has_point(p) else ""))
		return
	if is_open():
		var go := ""
		if event is InputEventKey and event.pressed and not event.echo:
			match event.physical_keycode:
				KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_G:
					go = "buy"
				KEY_ESCAPE, KEY_BACKSPACE:
					go = "keep"
		elif event is InputEventJoypadButton and event.pressed:
			go = "buy" if event.button_index in [JOY_BUTTON_A, JOY_BUTTON_START] else ("keep" if event.button_index == JOY_BUTTON_B else "")
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var p := _local(event.position)
			go = "buy" if _buy.has_point(p) else ("keep" if _keep.has_point(p) else "")
		if go == "buy":
			_press_at = Gfx.now()
			DemoMode.open_store()
		elif go == "keep":
			close()
		get_viewport().set_input_as_handled()     # modal: nothing reaches the game under it
		return
	if _title_idle() and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and _chip.has_point(_local(event.position)):
		DemoMode.open_store()
		get_viewport().set_input_as_handled()


func _local(p: Vector2) -> Vector2:
	return _c.get_global_transform_with_canvas().affine_inverse() * p


func _draw_all() -> void:
	_buy = Rect2()
	_keep = Rect2()
	_chip = Rect2()
	if is_open():
		_draw_end()
	elif _title_idle():
		_draw_chip()


## The title's quiet store link: right-aligned above the job cards, on the "CHOOSE THE JOB"
## line (the page's bar has the main CTA; this one is secondary).
func _draw_chip() -> void:
	var s := "FREE DEMO  ·  " + DemoMode.CTA_LABEL.to_upper()
	var w := Ui.eyebrow_w(s, 10) + 26.0
	var right := W - 64 + floorf((Gfx.ui_size(_c).x - W) / 2.0)     # the cards' right edge on wide windows too
	var r := Rect2(right - w, 451, w, 22)
	if Ui.compact:      # a phone: the top-right corner, above the job grid
		r = Rect2(_c.size.x - 24 - w, 14, w, 26)
	var k := Ui.glide(["demo_chip"], 1.0 if _hover == "chip" else 0.0, 18.0)
	Ui.rrect(_c, r, Color(Gfx.GOLD, 0.04 + 0.12 * k), 6, Color(Gfx.GOLD, 0.3 + 0.45 * k), 1.0)
	Gfx.text_c(_c, Gfx.caps(), r.get_center() + Vector2(0, 1), s, 10, Color(Gfx.GOLD, 0.7 + 0.3 * k))
	_chip = r


func _draw_end() -> void:
	var since := Gfx.now() - shown_at
	var a := Ui.ease_out(since / Ui.MED)
	Ui.scrim(_c, Rect2(-W, -H, W * 3, H * 3), a)
	var r := Rect2(W / 2.0 - 400, H / 2.0 - 262 + (1.0 - a) * 14.0, 800, 524)
	Ui.panel(_c, r, 1, a, Gfx.GOLD, Ui.R_LG)
	var x := r.position.x + 44
	var y := r.position.y + 54
	Ui.eyebrow(_c, Vector2(x, y), "FREE DEMO COMPLETE", Color(Gfx.GOLD, 0.9 * a))
	Ui.display(_c, Vector2(x, y + 46), "THAT'S THE DEMO", 40, Color(Gfx.TEXT, a))
	_c.draw_string(Gfx.font(), Vector2(x, y + 76), "Thanks for playing. Echo Loop is in development: here is what the full game adds.",
		HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 88, 14, Color(Gfx.TEXT_DIM.lightened(0.15), a))
	# left: this crew's own run (straight from the save: no made-up numbers)
	var top := y + 104
	var lc := Rect2(x, top, 216, 254)
	Ui.rrect(_c, lc, Color(1, 1, 1, 0.035 * a), 12, Color(1, 1, 1, 0.07 * a), 1)
	Ui.eyebrow(_c, lc.position + Vector2(18, 28), "YOUR CREW SO FAR", Color(Gfx.TEXT_DIM, a))
	var prog = game.prog
	var n := DemoMode.casing_clears(prog)
	var trained := 0
	for i in game.levels.size():
		if int(prog.clears.get(str(i), 0)) > 0:
			trained += 1
	var stats := [["Training heists", "%d of %d" % [trained, game.levels.size()]],
		["Casing jobs", str(n)], ["Crew rank", str(prog.rank())], ["Crew fund", Progression.money(prog.crew_fund)]]
	for i in stats.size():
		var sy := lc.position.y + 60 + i * 48
		var ia := Ui.ease_out((since - 0.1 - i * 0.05) / 0.3) * a
		_c.draw_string(Gfx.font(), Vector2(lc.position.x + 18, sy), stats[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT_DIM, ia))
		Ui.display(_c, Vector2(lc.position.x + 18, sy + 26), stats[i][1], 22, Color(Gfx.GOLD if i == 3 else Gfx.TEXT, ia))
	# right: what the full game adds, as four tiles (an icon each)
	Ui.eyebrow(_c, Vector2(lc.end.x + 28, top + 4), "IN THE FULL GAME", Color(Gfx.GOLD, 0.9 * a))
	var gx := lc.end.x + 28
	var tw := (r.end.x - 44 - gx - 14) / 2.0
	var icons := ["tiers", "online", "jobs", "hideout"]
	var short := ["Three more difficulties", "Online on every job", "Daily, Weekly, Spree", "Twists and trophies"]     # (fit a tile; the long names are on the locked cards)
	for i in DemoMode.FULL_GAME.size():
		var e: Array = DemoMode.FULL_GAME[i]
		var ia := Ui.ease_out((since - 0.15 - i * 0.07) / 0.3) * a
		var tr := Rect2(gx + (i % 2) * (tw + 14), top + 20 + (i / 2) * 122 + (1.0 - ia) * 8.0, tw, 112)
		Ui.rrect(_c, tr, Color(1, 1, 1, 0.04 * ia), 12, Color(Gfx.GOLD, 0.16 * ia), 1)
		var ic := tr.position + Vector2(30, 32)
		_c.draw_circle(ic, 17, Color(Gfx.GOLD, 0.14 * ia))
		if icons[i] == "tiers":
			Ui.tier_emblem(_c, ic, 3, 9.0, Color(Gfx.GOLD, ia))
		else:
			Ui.glyph(_c, icons[i], ic, 20.0, Color(Gfx.GOLD, ia))
		_c.draw_string(Gfx.bold(), tr.position + Vector2(58, 37), short[i] if i < short.size() else e[0], HORIZONTAL_ALIGNMENT_LEFT, tw - 66, 14,
			Color(Gfx.TEXT, ia))
		_c.draw_multiline_string(Gfx.font(), tr.position + Vector2(16, 68), e[1], HORIZONTAL_ALIGNMENT_LEFT, tw - 28, 12, 3,
			Color(Gfx.TEXT_DIM, ia))
	# buttons: the store (gold, default) and keep playing
	var by := r.end.y - 78
	# the buttons land after the list, hop when the pointer finds them and squish on a press;
	# the store button catches a slow sheen now and then (not in the lite UI or Reduce motion)
	var ba := Ui.ease_out((since - 0.45) / 0.3) * a
	var kb := Ui.glide(["demo_buy"], 1.0 if _hover == "buy" else 0.0, 18.0)
	_buy = Rect2(x, by, 280, 44)
	var bl := Rect2(_buy.position + Vector2(0, -2.0 * kb - 3.0 * Ui.sel_bump("demo_buy", _hover == "buy", 0.3) + (1.0 - ba) * 8.0), _buy.size)
	var did := Ui.scale_at(_c, bl.get_center(), Ui.press_k(Gfx.now() - _press_at))
	Ui.glow(_c, bl, 10, Color(Gfx.GOLD, (0.25 + 0.25 * kb) * ba), 12.0)
	Ui.rrect(_c, bl, Color(Gfx.GOLD, (0.9 + 0.1 * kb) * ba), 10)
	var sh := fmod(since - 1.0, 4.0) / 0.7
	if not Ui.lite and not Ui.calm_motion and since > 1.0 and sh < 1.0:
		var sx := bl.position.x + 14.0 + (bl.size.x - 40.0) * smoothstep(0.0, 1.0, sh)
		_c.draw_colored_polygon(PackedVector2Array([Vector2(sx, bl.end.y - 3), Vector2(sx + 10, bl.position.y + 3),
			Vector2(sx + 22, bl.position.y + 3), Vector2(sx + 12, bl.end.y - 3)]), Color(1, 1, 0.95, 0.32 * sin(sh * PI) * ba))
	Gfx.text_c(_c, Gfx.caps(), bl.get_center() + Vector2(0, 1), DemoMode.CTA_LABEL.to_upper(), 14, Color(0.06, 0.05, 0.03, ba))
	Ui.unscale(_c, did)
	var kk := Ui.glide(["demo_keep"], 1.0 if _hover == "keep" else 0.0, 18.0)
	_keep = Rect2(_buy.end.x + 16, by, r.end.x - 44 - _buy.end.x - 16, 44)
	var kl := Rect2(_keep.position + Vector2(0, -2.0 * kk - 3.0 * Ui.sel_bump("demo_keep", _hover == "keep", 0.3) + (1.0 - ba) * 8.0), _keep.size)
	Ui.rrect(_c, kl, Color(1, 1, 1, (0.04 + 0.06 * kk) * ba), 10, Color(1, 1, 1, (0.16 + 0.2 * kk) * ba), 1)
	Gfx.text_c(_c, Gfx.caps(), kl.get_center() + Vector2(0, 1), "KEEP PLAYING CASING", 13, Color(Gfx.TEXT, (0.8 + 0.2 * kk) * ba))
	Ui.hint_row(_c, x, r.end.y - 18, r.size.x - 88, [["ENTER", "Updates"], ["ESC", "Keep playing"]], 11, 22.0, 0.8 * a)
