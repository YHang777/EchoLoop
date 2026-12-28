extends Control
## The payout receipt after a heist (or what a bust cost). The formula from
## docs/PROGRESSION.md 1.2, line by line: the receipt is part of the fun.

## The design canvas, or on a phone (Ui.compact) the screen itself: the receipt then starts as
## the summary, and a longer one scrolls (drag); a tap acts on release (a drag never leaves).
var W := 1152.0
var H := 648.0
var _scroll := 0.0
var _press := Vector2.INF
var _dragged := false
var _keys: Array = []          # the last frame's key pills [Rect2, key] (a phone taps them)

var prog                       # Progression
var _t0 := 0.0
var _end := 0.0                # where the last frame's content ended (the panel fits its content)
var _stamped := false
var _trophy_rang := false        # the "New trophy" line's sound played
var _rank_sounded := false
var _roll_n := -1              # the payout counter: last value a tick was played for (presentation)
var _rolled := false
var _rolled_at := 0.0            # (since) when the counter landed: the trophy chime waits for it
var _collapsed := false        # a new crew's first receipts: the summary only, TAB for the line-by-line
const WIN_HOLD := 2.0          # a win: the HUD's win card stays up this long before the receipt
const COLLAPSE_FIRST := 3      # receipts shown collapsed while the crew's history is this short


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	Gfx.keep_centered(self)


func show_receipt() -> void:
	var won: bool = not prog.last_payout.is_empty() and prog.last_payout.get("result", "") == "won"
	var card_at: float = prog.game.fx_card_at if prog.game != null else Gfx.now()     # (after the crew-framing beat)
	_t0 = (maxf(Gfx.now(), card_at) + WIN_HOLD) if won else Gfx.now()     # (the receipt waits; the win card has its moment)
	_collapsed = won and (prog.history.size() <= COLLAPSE_FIRST or Ui.compact)     # (a phone: the summary fits the screen)
	_scroll = 0.0
	_press = Vector2.INF
	_end = 0.0
	_stamped = false
	_trophy_rang = false
	_rank_sounded = false
	_roll_n = -1
	_rolled = false
	if _share != null:
		_share.close()
	visible = true


var _fx = load("res://scripts/hud_fx.gd").new()      # (HudFx, by path: scripts/web_loader.gd) star sparkles (render only; none on Particle density Low)


func _process(_d: float) -> void:
	if visible:
		_fx.step(_d)
		queue_redraw()


## The Share sheet (scripts/share_ui.gd, made on first use): a picture of the win to send.
var _share: Control = null


## Opens the Share sheet over a won receipt (S, gamepad X, or a click / tap on "Share").
func open_share() -> void:
	if not _can_expand():
		return
	if _share == null:
		_share = load("res://scripts/share_ui.gd").new()
		add_child(_share)
	_share.open(prog.game, prog.last_payout)
	if prog.game != null:
		prog.game._play_ui("button", -10.0, 1.4)


func share_open() -> bool:
	return _share != null and _share.visible


## The Share pill's key as the footer shows it: S, or the gamepad's X.
func _share_key() -> String:
	var gs := GameSettings.inst()
	return gs.code_label("jb:%d" % JOY_BUTTON_X) if gs.using_pad else "S"


## Returns true if the event was used.
func handle(event: InputEvent) -> bool:
	if share_open():
		if event is InputEventMouse:
			event = make_input_local(event)
		_share.handle(event)
		return true
	if Gfx.now() - _t0 < 0.4:
		return event is InputEventKey or (Gfx.now() < _t0 and event is InputEventJoypadButton)
	var go := false
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_E, KEY_H:
				go = true
			KEY_TAB:
				if _can_expand():
					_collapsed = not _collapsed
				return true
			KEY_S:
				open_share()
				return true
			KEY_ESCAPE:
				visible = false
				return true
			_:
				return true
	elif Ui.compact and (event is InputEventMouseButton or event is InputEventMouseMotion):
		return _compact_input(event)
	elif event is InputEventMouseButton and event.pressed:
		var lp: Vector2 = make_input_local(event).position
		for h in _keys:
			if (h[0] as Rect2).has_point(lp) and String(h[1]) == _share_key():
				open_share()       # the Share pill (any other click goes on, as before)
				return true
		go = true
	elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_A, JOY_BUTTON_START]:
		go = true
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y and _can_expand():
		_collapsed = not _collapsed
		return true
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_X and _can_expand():
		open_share()
		return true
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
		visible = false     # like Esc: close the receipt
		return true
	if go:
		visible = false
		prog.open_hideout(0)
		return true
	return false


## A phone: drag scrolls a receipt taller than the screen; a tap on a key pill does its key,
## anywhere else goes on to the hideout (like Enter).
func _compact_input(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		if _press != Vector2.INF and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			if _dragged or event.position.distance_to(_press) > 10.0:
				_dragged = true
				_scroll = maxf(_scroll - event.relative.y, 0.0)
		return true
	if event.button_index != MOUSE_BUTTON_LEFT:
		return true
	if event.pressed:
		_press = event.position
		_dragged = false
		return true
	var was := _press
	_press = Vector2.INF
	if was == Vector2.INF or _dragged:
		return true
	var p: Vector2 = get_global_transform_with_canvas().affine_inverse() * was
	for h in _keys:
		if (h[0] as Rect2).has_point(p):
			match String(h[1]):
				"TAB":
					_collapsed = not _collapsed
					_scroll = 0.0
				"ESC":
					visible = false
				"S", "X", "□":
					open_share()
				_:
					visible = false
					prog.open_hideout(0)
			return true
	visible = false
	prog.open_hideout(0)
	return true


func _can_expand() -> bool:
	return prog.last_payout.get("result", "") == "won"


func _reveal(i: int) -> float:
	return clampf((Gfx.now() - _t0 - 0.25 - i * 0.06) * 6.0, 0.0, 1.0)


## Under the content: S5, the rule, Rep / Heat (~84), the Personal Cut nudge, the keys.
const FOOT := 182.0


func _draw() -> void:
	Gfx.font_context(get_instance_id())     # (its own shaped-text cache: Gfx.font_context)
	_draw_body()
	Gfx.font_context_end()


func _draw_body() -> void:
	var p: Dictionary = prog.last_payout
	if p.is_empty():
		return
	var since := Gfx.now() - _t0
	if since < 0.0:
		return     # the win card's moment
	var a := Ui.ease_out(since / Ui.MED)
	if Ui.compact:
		W = size.x
		H = size.y
	var full := Gfx.bleed(self, Rect2(0, 0, W, H))
	Ui.scrim(self, full, a)
	draw_rect(full, Color(Ui.INK_0, 0.55 * a))     # near-opaque: the menu behind never competes with the receipt
	var won: bool = p["result"] == "won"
	var accent: Color = Gfx.GOLD if won else (Gfx.DANGER if p["result"] == "busted" else Gfx.TEXT_DIM)
	# the panel fits its content (measured last frame): no dead space on a short receipt
	var hgt := clampf((_end + FOOT) if _end > 0.0 else (580.0 if won else 440.0), 360.0, 604.0)     # (the full receipt needs it; first receipts are collapsed and short)
	var r := Rect2(W / 2.0 - 290, (H - hgt) / 2.0 + (1.0 - a) * 16.0, 580, hgt)
	if Ui.compact and hgt > H - 16.0:     # a phone: taller than the screen: from the top, scrolled
		_scroll = clampf(_scroll, 0.0, hgt - (H - 16.0))
		r.position.y = 8.0 - _scroll + (1.0 - a) * 16.0
	elif Ui.compact:
		_scroll = 0.0
	Ui.rrect(self, r, Color(Ui.INK_1, a), Ui.R_LG)     # opaque under the panel: the HUD never shows through
	Ui.panel(self, r, 1, a, accent)
	var x0 := r.position.x + 36
	var x1 := r.end.x - 36
	var cx := r.get_center().x
	var title := String(p["level"]).get_slice(". ", 1) if String(p["level"]).contains(". ") else String(p["level"])
	# (a lost receipt's stamp already says the result: the header names the job only)
	var line := "%s  ·  %d LOOP%s" % [title.to_upper(), p["loops"], "" if p["loops"] == 1 else "S"]
	if won:
		line = "HEIST COMPLETE  ·  " + line
	Gfx.text_c(self, Gfx.caps(), Vector2(cx, r.position.y + 28), line, 11, Color(accent.lerp(Gfx.TEXT_DIM, 0.3), a))
	if not _stamped and since > 0.42:
		_stamped = true
		if prog.game != null:
			prog.game._play_ui("ui_stamp", 0.0, 0.85 if not won else 1.0)     # the stamp lands
	if won:
		_end = _draw_won(p, r, x0, x1, cx, since) - r.position.y
	else:
		_end = _draw_lost(p, r, x0, x1, cx) - r.position.y
	_draw_footer(p, r, x0, x1)
	var ky := Ui.hint_baseline(r.end.y - 26)     # the keys centred S5 + 2 above the bottom edge
	# what the Personal Cut can buy now (the wardrobe is one ENTER away)
	var looks: int = prog.affordable_looks()
	var new_tr: Array = p.get("trophies", [])
	if not new_tr.is_empty():     # a new trophy for the hideout's shelf (and the hat it unlocks) comes first
		if not _trophy_rang and prog.game != null and since > (_rolled_at + 0.45 if _rolled else 3.0):
			_trophy_rang = true
			prog.game._play_ui("trophy_new")
		var tr: String = Trophies.info(new_tr[0]).get("name", "")
		var tline := "New trophy: %s" % tr if new_tr.size() == 1 else "New trophies: %s +%d" % [tr, new_tr.size() - 1]
		var hats: Array = new_tr.map(func(id): return Trophies.hat_for(id).get("name", "")).filter(func(n): return n != "")
		if not hats.is_empty():
			tline += "  ·  Unlocked: %s" % ", ".join(PackedStringArray(hats))
		Gfx.text_c(self, Gfx.bold(), Vector2(cx, r.end.y - 58), tline, 12, Color(Gfx.GOLD, 0.95 * a))
	elif looks > 0 or prog.personal > 0:     # (nothing to say about an empty cut)
		var nudge := "Your cut: %s" % Progression.money(prog.personal)
		if looks > 0:
			nudge += "  ·  %d new look%s you can afford in the Wardrobe" % [looks, "" if looks == 1 else "s"]
		Gfx.text_c(self, Gfx.font(), Vector2(cx, r.end.y - 58), nudge, 12, Color(Gfx.GHOST_TINT, 0.9 * a))
	var keys: Array = [["ENTER", "To the hideout"]]
	if _can_expand():
		keys.append(["TAB", "Details" if _collapsed else "Summary"])
		keys.append([_share_key(), "Share"])
	keys.append(["ESC", "Close"])
	_keys = Ui.hint_row(self, r.position.x, ky, r.size.x, keys, 12, Ui.S5, a)
	if Ui.compact and r.end.y > H - 4.0:     # a phone: more below: a fade and a nudge to drag
		Ui.vfade(self, Rect2(r.position.x, H - 46, r.size.x, 46), Color(Ui.INK_1, 0.95 * a), true)
		var bob := 0.0 if Ui.calm_motion else 3.0 * sin(Gfx.now() * 4.0)
		Ui.chevron_v(self, Vector2(r.get_center().x, H - 16 + bob), 1.0, Color(Gfx.TEXT, 0.8 * a))
	_fx.draw(self)


func _row(y: float, x0: float, x1: float, label: String, amount: String, col: Color, i: int, sub := "", bold := false) -> void:
	var k := _reveal(i)
	if k <= 0.0:
		return
	var dx := (1.0 - k) * 10.0
	var f := Gfx.bold() if bold else Gfx.font()
	draw_string(f, Vector2(x0 + dx, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Gfx.TEXT if col != Gfx.TEXT_DIM else Gfx.TEXT_DIM, k))
	if sub != "":
		draw_string(Gfx.font(), Vector2(x0 + dx + Gfx.text_w(f, label, 13) + 10, y), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Color(Gfx.TEXT_DIM, 0.8 * k))
	var w := Gfx.text_w(Gfx.display(), amount, 18)
	draw_string(Gfx.display(), Vector2(x1 - w, y + 2), amount, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(col, k))
	# dotted leader
	var lx: float = x0 + dx + Gfx.text_w(f, label, 13) + (Gfx.text_w(Gfx.font(), sub, 11) + 16.0 if sub != "" else 8.0)
	var rx := x1 - w - 8
	var d := lx
	while d < rx:
		draw_rect(Rect2(d, y - 3, 1.5, 1.5), Color(1, 1, 1, 0.12 * k))
		d += 5.0


func _rule(y: float, x0: float, x1: float, i: int) -> void:
	Ui.rule(self, Vector2(x0, y), (x1 - x0) * _reveal(i), Color(1, 1, 1, 0.12))


func _section(y: float, x0: float, label: String, i: int) -> void:
	Ui.eyebrow(self, Vector2(x0, y), label, Color(Gfx.GOLD, 0.8 * _reveal(i)))


func _draw_won(p: Dictionary, r: Rect2, x0: float, x1: float, cx: float, since: float) -> float:
	var d: Dictionary = p["d"]
	var q: Dictionary = p["p"]
	# the big number counts up
	var k := clampf((since - 0.2) / 1.1, 0.0, 1.0)
	k = 1.0 - pow(1.0 - k, 3.0)
	Ui.light(self, Vector2(cx, r.position.y + 76), Vector2(240, 60), Color(Gfx.GOLD, 0.12))
	# anchored on the final width: the rolling figure never jiggles about the centre
	var wf := Gfx.text_w(Gfx.display(), Progression.money(int(q["net"])), 58)
	Ui.scale_at(self, Vector2(cx, r.position.y + 76), 1.0 + 0.12 * Ui.bump(since - 1.3, 0.38))     # it lands with a squash
	draw_string(Gfx.display(), Vector2(cx - wf / 2.0, r.position.y + 76 + 58 * 0.36), Progression.money(roundi(q["net"] * k)),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 58, Gfx.GOLD.lerp(Color(1, 0.95, 0.8), clampf(1.0 - absf(since - 1.32) / 0.25, 0.0, 1.0)))
	draw_set_transform(Vector2.ZERO)
	if since > 1.3 and _fx.once(["net", _t0]):
		_fx.burst(Vector2(cx, r.position.y + 76), 10, Gfx.GOLD, 170.0)
	_roll_sound(k, since)
	Gfx.text_c(self, Gfx.caps(), Vector2(cx, r.position.y + 112), "NET, AFTER THE FENCE", 11, Gfx.TEXT_DIM)
	Ui.stamp(self, Vector2(r.end.x - 86, r.position.y + 78), "PAID", Gfx.GOOD, since - 1.2, 24, 0.18)
	# a clean job earns a second stamp on the other side: UNSEEN (nobody saw a thing) or CLEAN (at par)
	var cs := "UNSEEN" if d.get("ghost_job", false) else ("CLEAN" if d.get("clean", false) else "")
	if cs != "":
		var sc := Color(0.42, 0.78, 1.0) if cs == "UNSEEN" else Gfx.GOOD.lightened(0.15)
		Ui.stamp(self, Vector2(r.position.x + 92, r.position.y + 80), cs, sc, since - 1.6, 20, -0.16)
		if since > 1.78 and _fx.once(["clean", _t0]):
			if not Ui.lite:     # (built-in GPU in the browser: the stamp lands without sparkles)
				_fx.burst(Vector2(r.position.x + 92, r.position.y + 80), 5, sc, 140.0)
			if prog.game != null:
				prog.game._play_ui("ui_stamp", -4.0, 1.15)
	if since > 1.38 and _fx.once(["paid", _t0]) and not Ui.lite:
		_fx.burst(Vector2(r.end.x - 86, r.position.y + 78), 7, Gfx.GOOD, 110.0)
	var y := r.position.y + 140
	var i := 0
	if _collapsed:     # the summary: gross, then straight to the split and the stars
		_row(y + 8, x0, x1, "Gross", Progression.money(q["gross"]), Gfx.TEXT, i, "Before the fence takes its cut", true)
		_row(y + 30, x0, x1, "Bonuses", "+" + Progression.money(_bonus_total(q)), Gfx.GOOD, i + 1)
		_row(y + 52, x0, x1, "Fence cut and bail", "−" + Progression.money(int(q["fence"]) + int(q["bail"])), Gfx.DANGER, i + 2)
		if _crew_row(y + 78, x0, x1, i + 3):
			return _draw_split_stars(p, q, y + 78, i + 4, x0, x1, cx)
		return _draw_split_stars(p, q, y + 52, i + 3, x0, x1, cx)
	_section(y, x0, "THE TAKE", i)
	y += 22
	i += 1
	_row(y, x0, x1, "Money bag", Progression.money(d["loot"]), Gfx.TEXT, i)
	if int(d["haul"]) > 0:
		y += 20
		i += 1
		_row(y, x0, x1, "Bonus valuables", Progression.money(d["haul"]), Gfx.TEXT, i, "Carried out")
	if int(d["coins"]) > 0:
		y += 20
		i += 1
		_row(y, x0, x1, "Coins", Progression.money(int(d["coins"]) * 10), Gfx.TEXT, i, "%d × $10" % d["coins"])
	y += 20
	i += 1
	var heat: int = d["heat"]
	_row(y, x0, x1, "Gross", Progression.money(q["gross"]), Gfx.TEXT, i,
		"Take %s  ×%.1f contract%s" % [Progression.money(q["take"]), d["contract"], ("  ×%.1f Heat" % (1.0 + 0.1 * heat)) if heat > 0 else ""], true)
	if _crew_row(y + 26, x0, x1, i + 1):
		y += 30
		i += 1
	y += 14
	_rule(y, x0, x1, i)
	y += 22
	i += 1
	_section(y, x0, "BONUSES", i)
	for b in [["Unseen", "ghost_job", "Nobody seen, nobody cuffed", 25], ["Clean Plan", "clean", "Won at par", 15],
			["No Cuffs", "no_cuffs", "Nobody cuffed", 10]]:
		y += 20
		i += 1
		var got: bool = d[b[1]]
		var amt: int = int(q["bonus"].get(b[0], 0))
		_row(y, x0, x1, b[0], ("+" + Progression.money(amt)) if got else "—", Gfx.GOOD if got else Gfx.TEXT_DIM, i,
			"+%d%%" % b[3])     # (what each bonus asks for is on the briefing's mastery card)
	if int(q["bonus"].get("Echo Combos", 0)) > 0:      # echo combos in the winning loop (scripts/combos.gd)
		y += 20
		i += 1
		var nc := int(d.get("combos", 0))
		_row(y, x0, x1, "Echo Combos", "+" + Progression.money(int(q["bonus"]["Echo Combos"])), Gfx.GOOD, i,
			"%d × +%d%%" % [mini(nc, EchoCombos.BONUS_MAX), roundi(EchoCombos.BONUS_PCT * 100)])
	# game modes (modes.gd): modifiers, mastery, daily / weekly first clear, on one line
	var ex: Dictionary = d.get("extra", {}) if d.get("extra", {}) is Dictionary else {}
	if not ex.is_empty():
		y += 20
		i += 1
		var tot := 0
		for bk in ex:
			tot += int(q["bonus"].get(bk, 0))
		_row(y, x0, x1, "Job bonuses", "+" + Progression.money(tot), Gfx.GOLD, i, "  ·  ".join(PackedStringArray(ex.keys())))
	y += 14
	_rule(y, x0, x1, i)
	y += 22
	i += 1
	_section(y, x0, "EXPENSES", i)
	y += 20
	i += 1
	_row(y, x0, x1, "Fence cut", "−" + Progression.money(q["fence"]), Gfx.DANGER, i, "25% of gross")
	if int(q["bail"]) > 0:
		y += 20
		i += 1
		_row(y, x0, x1, "Bail", "−" + Progression.money(q["bail"]), Gfx.DANGER, i, "%d still cuffed × $150" % d["cuffed"])
	return _draw_split_stars(p, q, y, i, x0, x1, cx)


## Who carried what out (the HUD's render-side tally of the winning loop): a crew chip, the
## value and what it was, per seat. False (nothing drawn) when there is nothing to show.
func _crew_row(y: float, x0: float, x1: float, i: int) -> bool:
	var g = prog.game
	if g == null or g.get("hud") == null:
		return false
	var tally: Dictionary = g.hud.fx.crew_tally
	if tally.is_empty():
		return false
	var k := _reveal(i)
	if k <= 0.0:
		return true
	Ui.eyebrow(self, Vector2(x0, y), "CARRIED OUT", Color(Gfx.TEXT_DIM, 0.9 * k), 10)
	var x := x0 + Ui.eyebrow_w("CARRIED OUT", 10) + 16.0
	var rows := crew_row_items(g, tally)
	for row in rows:
		var who: String = row["seat"]
		Ui.crew_chip(self, Vector2(x + 9, y - 4), who, 18.0, "live", k)
		var ax := x + 24
		if row["name"] != "":         # online: the name by the chip (the name page promises it)
			var tag := Ui.fit(Gfx.bold(), String(row["name"]), 12, 96.0)
			draw_string(Gfx.bold(), Vector2(ax, y), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
				Color(Gfx.PLAYER.get(who, Gfx.TEXT).lerp(Color.WHITE, 0.35), k))
			ax += Gfx.text_w(Gfx.bold(), tag, 12) + 6
		var amt: String = row["amount"]
		draw_string(Gfx.bold(), Vector2(ax, y), amt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Gfx.GOLD, k))
		var nx := ax + Gfx.text_w(Gfx.bold(), amt, 13) + 6
		var room := (x1 - nx) if row == rows[-1] else (80.0 if row["name"] != "" else 120.0)
		var nm := Ui.fit(Gfx.font(), String(row["what"]), 12, room)
		draw_string(Gfx.font(), Vector2(nx, y), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT_DIM, 0.9 * k))
		x = nx + Gfx.text_w(Gfx.font(), nm, 12) + 18
		if x > x1 - 60:
			break
	return true


## The CARRIED OUT row's data, by seat: {seat, name ("" offline / no name), amount, what}.
static func crew_row_items(g, tally: Dictionary) -> Array:
	var seats: Array = tally.keys()
	seats.sort()
	var out: Array = []
	for who in seats:
		var e: Array = tally[who]
		var nm := ""
		if g != null and g.get("net") != null:
			nm = g.net.name_of(String(who))
		out.append({"seat": String(who), "name": nm, "amount": Progression.money(int(e[0])), "what": String(e[1])})
	return out


func _bonus_total(q: Dictionary) -> int:
	var t := 0
	for k in q["bonus"]:
		t += int(q["bonus"][k])
	return t


## The crew / personal split bar, then the stars and loops line. Returns where it ended.
func _draw_split_stars(p: Dictionary, q: Dictionary, y: float, i: int, x0: float, x1: float, cx: float) -> float:
	y += 22
	i += 1
	var kk := _reveal(i)
	if kk > 0.0:
		var bar := Rect2(x0, y, x1 - x0, 8)
		var fw := bar.size.x * Progression.CREW_SHARE
		draw_rect(Rect2(bar.position, Vector2(fw * kk, 8)), Color(Gfx.GOLD, 0.9))
		draw_rect(Rect2(bar.position + Vector2(fw + 2, 0), Vector2((bar.size.x - fw - 2) * kk, 8)), Color(Gfx.GHOST_TINT, 0.8))
		var crew: int = p["crew"]
		Ui.eyebrow(self, Vector2(x0, y + 27), "CREW FUND 70%", Gfx.TEXT_DIM)
		draw_string(Gfx.heading(), Vector2(x0 + Ui.eyebrow_w("CREW FUND 70%") + 12, y + 27), ("+" + Progression.money(q["fund"])) if p["boss"] else "host's save",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Gfx.GOLD)
		var cut := "PERSONAL CUT 30%" + ("  ÷ %d" % crew if crew > 1 else "")
		var amt := "+" + Progression.money(q["cut_each"])
		var aw := Gfx.text_w(Gfx.heading(), amt, 15)
		draw_string(Gfx.heading(), Vector2(x1 - aw, y + 27), amt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Gfx.GHOST_TINT)
		Ui.eyebrow(self, Vector2(x1 - aw - 12 - Ui.eyebrow_w(cut), y + 27), cut, Gfx.TEXT_DIM)
	# stars + loops
	y += 52
	i += 1
	var ks := _reveal(i)
	if ks > 0.0:
		var stars: int = int(p.get("stars", 0))
		var st := "Escaped in loop %d  ·  Par %d" % [p["loops"], p["par"]]
		var gw := 3 * 20.0 + 12.0 + Gfx.text_w(Gfx.font(), st, 12)     # measured: centred as one group
		var gx := cx - gw / 2.0
		var ls := Gfx.now() - _t0 - 0.25 - i * 0.06      # (since this row's reveal)
		for s in 3:
			var sc := Vector2(gx + 7 + s * 20, y - 4)
			if s < stars:
				# each star pops in on its own beat, with a few sparkles as it lands
				var e := Ui.ease_out_back(clampf((ls - 0.15 - s * 0.14) / 0.25, 0.0, 1.0), 2.6)
				if Ui.calm_motion:
					e = Ui.ease_out((ls - 0.15 - s * 0.14) / 0.2)
				Ui.star_outline(self, sc, 7.0, Color(1, 1, 1, 0.35 * ks * (1.0 - e)))
				if e > 0.0:
					Gfx.star(self, sc, 7.0 * e, Color(Gfx.GOLD, ks))
					if ls - 0.15 - s * 0.14 > 0.1 and _fx.once(["star", _t0, s]):
						_fx.burst(sc, 5, Gfx.GOLD, 80.0)
			else:
				Ui.star_outline(self, sc, 7.0, Color(1, 1, 1, 0.35 * ks))
		draw_string(Gfx.font(), Vector2(gx + 72, y + 1), st, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT_DIM.lightened(0.1), ks))
	return y


func _draw_lost(p: Dictionary, r: Rect2, x0: float, x1: float, cx: float) -> float:
	var busted: bool = p["result"] == "busted"
	Ui.stamp(self, Vector2(cx, r.position.y + 72), "BUSTED" if busted else "NO PAYOUT", Gfx.DANGER if busted else Gfx.TEXT_DIM,
		Gfx.now() - _t0 - 0.2, 44, -0.07)
	Gfx.text_c(self, Gfx.font(), Vector2(cx, r.position.y + 120),
		"The police got there first and the crew walked away." if busted else "The crew walked away without the loot.", 12, Gfx.TEXT_DIM)
	var y := r.position.y + 160
	var i := 0
	_section(y, x0, "KIT LOST" if busted else "KIT USED", i)
	var any := false
	var total := 0
	var rest_n := 0
	var rest_v := 0
	for id in Gadgets.IDS.slice(1) + ["extra_loop_cell"]:
		var n: int = int(p["lost"].get(id, 0))
		if n <= 0:
			continue
		if i >= 5:             # a big crew's kit: the rest on one line
			rest_n += n
			rest_v += n * int(Progression.item(id)["price"])
			continue
		any = true
		y += 24
		i += 1
		if _reveal(i) > 0.0:
			ItemIcons.draw(self, id, Vector2(x0 + 8, y - 5), 16, Color(Gfx.TEXT, _reveal(i)))
		_row(y, x0 + 24, x1, Progression.item(id)["name"], "−" + Progression.money(n * int(Progression.item(id)["price"])),
			Gfx.DANGER, i, "× %d" % n)
		total += n * int(Progression.item(id)["price"])
	if rest_n > 0:
		y += 24
		i += 1
		_row(y, x0 + 24, x1, "Other gadgets", "−" + Progression.money(rest_v), Gfx.DANGER, i, "× %d" % rest_n)
		total += rest_v
	if not any:
		y += 24
		i += 1
		_row(y, x0, x1, "Nothing", "$0", Gfx.TEXT_DIM, i, "No gadgets were brought" if busted else "No gadgets used")
	y += 16
	_rule(y, x0, x1, i)
	if any:
		y += 22
		i += 1
		_row(y, x0, x1, "Total", "−" + Progression.money(total), Gfx.DANGER, i, "", true)
	y += 30
	i += 1
	_section(y, x0, "WHAT IT MEANS", i)
	var lines: Array = []
	if busted:
		lines = ["Everything in the kit is gone (used or not).", "Heat +2: security is tighter on every contract.",
			"Retrying a busted loop costs nothing, and a first-loop bust is free to leave."]
	else:
		lines = ["Only the gadgets your final timeline used are gone." if any or rest_n > 0 else "Nothing was used, so nothing is gone.",
			"No Heat: you walked away clean.",
			"Undo a loop (%s) next time: it refunds that loop's gadgets." % GameSettings.inst().menu_glyph("BACKSPACE").capitalize()]
	for l in lines:
		y += 22
		i += 1
		var k := _reveal(i)
		draw_circle(Vector2(x0 + 4, y - 4), 2.0, Color(Gfx.TEXT_DIM, k))
		draw_string(Gfx.font(), Vector2(x0 + 14, y), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Gfx.TEXT, k))
	return y


## The counter rolls with a tick for every step it climbs (rising, quicker), then lands on a ding.
func _roll_sound(k: float, since: float) -> void:
	if prog.game == null or since < 0.2:
		return
	if k < 1.0:
		var n := int(k * 24.0)
		if n != _roll_n:
			_roll_n = n
			prog.game._play_ui("ui_count", 0.0, 0.9 + 0.5 * k)
	elif not _rolled:
		_rolled = true
		_rolled_at = since
		prog.game._play_ui("ui_count_end", 0.0, 1.0)


## Rep + rank bar, Heat change, kit spent. Shared by every result.
func _draw_footer(p: Dictionary, r: Rect2, x0: float, x1: float) -> void:
	var y := r.end.y - 144
	Ui.rule(self, Vector2(r.position.x + 20, y - 18), r.size.x - 40, Color(1, 1, 1, 0.1))
	var k := _reveal(16)
	var gain: int = p["rep"]
	var before: int = p["rep_before"]
	var rk := Progression.rank_of(before + gain)
	var lo := Progression.rep_for_rank(rk)
	var hi := Progression.rep_for_rank(rk + 1)
	var capped := rk >= 50
	Ui.eyebrow(self, Vector2(x0, y + 4), "REP", Gfx.TEXT_DIM)
	Ui.display(self, Vector2(x0 + 34, y + 7), "+%d" % Ui.count(gain, Gfx.now() - _t0 - 1.0, 0.6, 0.0), 20, Color(Gfx.TEXT, k))
	var up: bool = rk > int(p["rank_before"])
	if up and not _rank_sounded and k > 0.5 and prog.game != null:
		_rank_sounded = true
		prog.game._play_ui("rank_up")
	var rkx := x0
	if up:     # the rank-up moment: a badge, then the new rank larger, with a small pop as it lands
		Ui.badge(self, Vector2(x0 + Ui.badge_w("RANK UP", 11) / 2.0, y + 25), "RANK UP", Gfx.GOLD, 11)
		rkx += Ui.badge_w("RANK UP", 11) + 8
		var pop := 1.0 + 0.25 * maxf(0.0, 1.0 - absf(k - 0.6) / 0.3) * (1.0 if k < 0.99 else 0.0)
		draw_set_transform(Vector2(rkx, y + 31), 0.0, Vector2(pop, pop))
		Ui.display(self, Vector2.ZERO, "Crew rank %d" % rk, 18, Gfx.GOLD)
		draw_set_transform(Vector2.ZERO)
		rkx += Gfx.text_w(Gfx.display(), "Crew rank %d" % rk, 18)
	else:
		draw_string(Gfx.bold(), Vector2(x0, y + 30), "Crew rank %d" % rk, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.TEXT)
		rkx += Gfx.text_w(Gfx.bold(), "Crew rank %d" % rk, 13)
	if p.get("first", false):     # on the REP line, after the gain (never over the Heat column or the cut nudge)
		var ft := "FIRST CLEAR  +100"
		var gx := x0 + 34 + Gfx.text_w(Gfx.display(), "+%d" % gain, 20) + 12
		Ui.badge(self, Vector2(gx + Ui.badge_w(ft, 11) / 2.0, y), ft, Gfx.GOLD, 11)
	var bar := Rect2(x0, y + 40, 220, 5)
	var f0 := clampf(float(before - lo) / maxf(hi - lo, 1), 0.0, 1.0) if not up else 0.0
	var f1 := 1.0 if capped else clampf(float(before + gain - lo) / maxf(hi - lo, 1), 0.0, 1.0)
	Ui.meter(self, bar, f0 + (f1 - f0) * k, Gfx.GOLD, Color(1, 1, 1, 0.1), true)
	if f0 > 0.0:     # the "before" part, square on its right end where the gain starts
		Ui.rrect(self, Rect2(bar.position, Vector2(bar.size.x * f0, bar.size.y)), Gfx.TEXT_DIM, bar.size.y / 2.0)
		draw_rect(Rect2(bar.position.x + maxf(bar.size.x * f0 - bar.size.y / 2.0, bar.size.y / 2.0), bar.position.y,
			minf(bar.size.y / 2.0, bar.size.x * f0), bar.size.y), Gfx.TEXT_DIM)
	# progress inside the rank: the same numbers the hideout's rank chip shows
	var rtxt := "Max rank" if capped else "%s / %s rep to rank %d" % [Ui.num(before + gain - lo), Ui.num(hi - lo), rk + 1]
	draw_string(Gfx.font(), Vector2(x0, y + 60), rtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM.lightened(0.1))
	# heat
	var hx := x0 + 270
	var hb: int = p["heat_before"]
	var ha: int = p["heat_after"]
	Ui.eyebrow(self, Vector2(hx, y + 4), "HEAT", Gfx.TEXT_DIM)
	var delta := ha - hb
	var dtxt := "No change" if delta == 0 else Ui.signed(delta)
	draw_string(Gfx.display(), Vector2(hx + 44, y + 7), dtxt.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
		Gfx.TEXT_DIM if delta == 0 else (Gfx.GOOD if delta < 0 else Gfx.DANGER))
	Ui.heat_pips(self, Vector2(hx, y + 22), ha, 1.4, hb)
	if delta != 0:     # what Heat does now, only when it moved
		var rule := String(Progression.HEAT_RULES[ha])
		draw_string(Gfx.font(), Vector2(hx, y + 50), "Heat %d: %s" % [ha, rule.left(1).to_lower() + rule.substr(1)], HORIZONTAL_ALIGNMENT_LEFT,
			x1 - hx, 12, Gfx.GOOD if delta < 0 else Gfx.TEXT_DIM.lightened(0.1))
	if p["result"] == "won":
		var lost: Dictionary = p["lost"]
		var kx := hx
		var any := false
		for id in Gadgets.IDS.slice(1) + ["extra_loop_cell"]:
			if int(lost.get(id, 0)) > 0:
				if not any:
					Ui.eyebrow(self, Vector2(kx, y + 67), "KIT SPENT", Gfx.TEXT_DIM)
					kx += Ui.eyebrow_w("KIT SPENT") + 12
					any = true
				ItemIcons.draw(self, id, Vector2(kx + 7, y + 62), 14, Gfx.TEXT)
				draw_string(Gfx.bold(), Vector2(kx + 17, y + 67), "×%d" % lost[id], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.TEXT)
				kx += 44

