extends Node
## The hideout's JOBS tab (docs/MODES.md): the four game modes as cards, and under the
## selected one its details: contract modifiers to stack, the Daily Job / Weekly Heist with
## the local best-score board and share code, or the Crime Spree (sealed contracts, the
## bag, boons and hires, cash out). Drawn onto the hideout Control with the Ui design system.
## Only the host (or solo) starts jobs and changes the crew's choices; clients see it all.

var W: float:      # the hideout menu's layout width (hideout_ui.gd: the screen's on a phone)
	get:
		return ui.W if ui != null else 1152.0
const TOP := 132.0
const BOTTOM := 586.0           # content ends here: S2 of air, then the footer (Ui.footer)

var ui                               # hideout_ui.gd (Control)
var row := 0                         # 0 = the mode cards, 1+ = the detail rows
var col := [0, 0, 0, 0, 0]
var focus_mode := 0                  # which mode card is open
var _hits: Array = []                # [Rect2, row, col]


func _modes() -> Modes:
	return ui.prog.game.modes


# ---------------------------------------------------------------- layout model

## Detail rows of the open mode: arrays of entries {"kind", ...}.
func rows() -> Array:
	var out: Array = [[]]
	for m in Modes.MODE_COUNT:
		out[0].append({"kind": "mode", "m": m})
	var md := _modes()
	match focus_mode:
		Modes.STANDARD:
			var a: Array = []
			var b: Array = []
			for i in Modes.MUTATORS.size():
				(a if i < 4 else b).append({"kind": "mod", "bit": Modes.MUTATORS[i]["bit"]})
			out.append(a)
			out.append(b)
			out.append([{"kind": "contracts"}])
		Modes.DAILY, Modes.WEEKLY:
			out.append([{"kind": "play", "m": focus_mode}])
		Modes.SPREE:
			if not md.spree_active():
				out.append([{"kind": "new_spree"}])
			else:
				var os: Array = []
				for o in md.offers():
					os.append({"kind": "offer", "i": o["i"]})
				out.append(os)
				var bs: Array = []
				for b2 in Modes.BOONS:
					bs.append({"kind": "boon", "bit": b2["bit"]})
				out.append(bs)
				out.append([{"kind": "play", "m": Modes.SPREE}, {"kind": "cash_out"}])
	return out


func current() -> Dictionary:
	var rs := rows()
	row = clampi(row, 0, rs.size() - 1)
	var r: Array = rs[row]
	col[row] = clampi(col[row], 0, r.size() - 1)
	return r[col[row]]


# ---------------------------------------------------------------- input

## Returns true if the event was used (tab keys, Esc and settings fall through to the hideout).
func handle(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		for h in _hits:
			if (h[0] as Rect2).has_point(ui._to_local(event.position)):
				if h[1] != row or (h[2] >= 0 and h[2] != col[h[1]]):
					ui.prog.game._play_ui("ui_hover")
				_focus(h[1], h[2])
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var p: Vector2 = ui._to_local(event.position)
		for h in _hits:
			if (h[0] as Rect2).has_point(p):
				_focus(h[1], h[2])
				activate(current())
				return true
		return false
	var k := -1
	if event is InputEventKey and event.pressed:
		k = event.physical_keycode
	elif event is InputEventJoypadButton and event.pressed:
		k = {JOY_BUTTON_DPAD_UP: KEY_W, JOY_BUTTON_DPAD_DOWN: KEY_S, JOY_BUTTON_DPAD_LEFT: KEY_A, JOY_BUTTON_DPAD_RIGHT: KEY_D,
			JOY_BUTTON_A: KEY_ENTER}.get(event.button_index, -1)
	var rs := rows()
	match k:
		KEY_W, KEY_UP:
			_focus(maxi(row - 1, 0), -1)
		KEY_S, KEY_DOWN:
			_focus(mini(row + 1, rs.size() - 1), -1)
		KEY_A, KEY_LEFT:
			_focus(row, posmod(col[row] - 1, (rs[row] as Array).size()))
		KEY_D, KEY_RIGHT:
			_focus(row, posmod(col[row] + 1, (rs[row] as Array).size()))
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			activate(current())
		_:
			return false
	if k in [KEY_W, KEY_S, KEY_A, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		ui.prog.game._play_ui("lever", -14.0, 1.6)
	return true


func _focus(r: int, c: int) -> void:
	row = r
	if c >= 0:
		col[r] = c
	if row == 0:
		var m: int = clampi(col[0], 0, Modes.MODE_COUNT - 1)
		if m != focus_mode:
			focus_mode = m
			for i in range(1, col.size()):
				col[i] = 0


func enter_label() -> String:
	var e := current()
	match e["kind"]:
		"mode": return "open"
		"mod": return ""
		"contracts": return "Pick a difficulty"
		"play": return "play"
		"new_spree": return "Start a spree"
		"offer": return "Choose this job"
		"boon": return "buy"
		"cash_out": return "Cash out"
	return "select"


func activate(e: Dictionary) -> void:
	var md := _modes()
	var g = ui.prog.game
	match e["kind"]:
		"mode":
			_focus(1, 0)
		"mod":
			if not ui._boss_or_toast():
				return
			md.toggle_std_mod(int(e["bit"]))
			var m := Modes.mutator(int(e["bit"]))
			ui.toast(("%s on  (+%d%%)" % [m["name"], m["bonus"]]) if md.std_mods & int(e["bit"]) else "%s off" % m["name"])
			_announce_lobby(Modes.STANDARD)
		"contracts":
			ui._set_tab(ui.T_CONTRACTS)
		"play":
			if g.get("hideout_world") != null:
				g.hideout_world.note_start()
			var why := md.start(int(e["m"]))
			if why != "":
				ui.toast(why, true)
				return
			ui.close()
		"new_spree":
			if not ui._boss_or_toast():
				return
			md.new_spree()
			ui.toast("The fence fronts you %s. Pick your first job." % Progression.money(Modes.SPREE_STAKE))
			_focus(1, 0)
			_announce_lobby(Modes.SPREE)
		"offer":
			if not ui._boss_or_toast():
				return
			if g.prog.loadout_locked() and Modes.mode_of(md.code) == Modes.SPREE:
				ui.toast("Finish (or walk away from) the job in progress first.", true)
				return
			md.pick_offer(int(e["i"]))
			ui.toast("%s job chosen. ENTER on PLAY to go." % String(md.current_offer().get("name", "")).capitalize())
			_announce_lobby(Modes.SPREE)
			_focus(3, 0)
		"boon":
			if not ui._boss_or_toast():
				return
			var why := md.boon_reason(int(e["bit"]))
			if why != "":
				ui.toast(why + ".", true)
				return
			md.buy_boon(int(e["bit"]))
			ui.toast("%s  (-%s from the bag)" % [Modes.boon(int(e["bit"]))["name"], Progression.money(int(Modes.boon(int(e["bit"]))["price"]))])
		"cash_out":
			if not ui._boss_or_toast():
				return
			if g.prog.loadout_locked():
				ui.toast("Finish (or walk away from) the job in progress first.", true)
				return
			g.ask_confirm("CASH OUT THE SPREE?", "You keep %s of the bag (%s) and the spree ends." % [
				"half", Progression.money(roundi(int(md.spree.get("bag", 0)) * Modes.SPREE_CASH_OUT) if int(md.spree.get("stage", 0)) > 0 else 0)],
				"Cash out", func() -> void:
					var paid := md.cash_out()
					ui.toast("Cashed out: +%s to the Crew Fund." % Progression.money(paid)))


## In the online lobby the crew sees the host's choice of mode at once.
func _announce_lobby(m: int) -> void:
	var g = ui.prog.game
	if g.net.active and g.net.is_host and g.state_name() == "LOBBY":
		_modes().announce(m)


# ---------------------------------------------------------------- drawing

## A narrow phone (568 px: hideout_ui.gd NARROW_W): the mode cards two by two and the detail
## panels stacked, every line wrapped (the page scrolls). Wider screens keep the design's rows.
func _narrow() -> bool:
	return Ui.compact and W < ui.NARROW_W


func draw() -> void:
	_hits.clear()
	var md := _modes()
	current()
	var n := Modes.MODE_COUNT
	var gap := 14.0
	var per := 2 if _narrow() else n
	var cw := (W - 64 - gap * (per - 1)) / per
	# every card as tall as the fullest one needs (its lines wrap, never cut or "…"): the
	# design's 172 px when that's enough
	var ch := 172.0
	if Ui.compact:      # (the design's screen keeps its fixed rows: the details fill to BOTTOM)
		for m in n:
			ch = maxf(ch, _card_h(cw, m))
	var cy := TOP + 6.0
	for m in n:
		var r := Rect2(32 + (m % per) * (cw + gap), cy + (m / per) * (ch + gap), cw, ch)
		_hits.append([r, 0, m])
		_mode_card(r, m, row == 0 and col[0] == m, focus_mode == m)
	var cards_end := cy + ceili(float(n) / per) * (ch + gap) - gap
	var dr := Rect2(32, cards_end + 16, W - 64, BOTTOM - TOP - 196)
	# a phone: the details panel as tall as its wrapped content (measured as it was drawn last
	# frame: the panel's plate goes down before its text)
	var key := "%d|%d|%s" % [focus_mode, int(W), md.spree_active()]
	if Ui.compact:
		dr.size.y = _ph(key, dr.size.y)
	_detail_end = dr.position.y
	match focus_mode:
		Modes.STANDARD: _draw_contract(dr)
		Modes.DAILY, Modes.WEEKLY: _draw_daily(dr, focus_mode)
		Modes.SPREE: _draw_spree(dr)
	if Ui.compact:
		_pm(key, _detail_end + 16.0 - dr.position.y)
		ui.content_end = maxf(BOTTOM, maxf(dr.end.y, _detail_end + 16.0))


var _detail_end := BOTTOM      # a phone: where the open mode's wrapped details end (the drawers raise it)
var _meas := {}                # a phone: panel heights measured on the last draw, by key
const LINE := 16.0             # a 12 px text line's step


## A phone: a panel's height: its content's as measured last frame, at least `base`.
func _ph(key: String, base: float) -> float:
	return maxf(base, float(_meas.get(key, base)))


func _pm(key: String, h: float) -> void:
	_meas[key] = ceilf(h)


## Lines of `text` at `size` px wrapped into `w`.
static func _lines(f: Font, text: String, size: int, w: float) -> int:
	if text == "" or w <= 1.0:
		return 0
	return maxi(1, roundi(f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, size).y / maxf(f.get_height(size), 1.0)))


## A mode card's text: [eyebrow, name, line, blurb, sub] (the line and sub change with the day).
func _card_text(m: int) -> Array:
	var info: Dictionary = Modes.MODE_INFO[m]
	var md := _modes()
	var line := ""
	var sub := ""
	var day := md.today()
	match m:
		Modes.STANDARD:
			var nm := Modes.mod_list(md.std_mods).size()
			line = ("%d modifier%s  ·  +%d%% payout" % [nm, "" if nm == 1 else "s", Modes.mod_bonus(md.std_mods)]) if nm > 0 else "No modifiers yet"
			sub = "Any difficulty, your rules."
		Modes.DAILY:
			line = "%s  ·  %s" % [LevelGen.tier_info(Modes.daily_tier(day))["name"], Modes.mod_names(Modes.daily_mods(day))]
			var best := md.best_for(Modes.DAILY)
			sub = ("Best today: %d" % int(best["score"])) if not best.is_empty() else "Not played today"
			if md.streak_now() > 0:
				sub += "  ·  Streak %d" % md.streak_now()
		Modes.WEEKLY:
			line = "Mastermind  ·  %s" % Modes.mod_names(Modes.weekly_mods(Modes.week_of(day)))
			var best := md.best_for(Modes.WEEKLY)
			sub = ("Best this week: %d" % int(best["score"])) if not best.is_empty() else "Not cracked this week"
		Modes.SPREE:
			if md.spree_active():
				line = "Job %d of %d  ·  Bag %s" % [int(md.spree["stage"]) + 1, Modes.SPREE_LEN, Progression.money(int(md.spree["bag"]))]
				sub = "Spree Heat %d" % int(md.spree["heat"])
			else:
				line = "Four jobs to the Big Score"
				sub = ("Sprees finished: %d" % int(md.counters.get("sprees", 0)))
	sub = DemoMode.LOCK_LINE if m != Modes.STANDARD and DemoMode.active() else sub     # (the free demo: Casing only)
	return [String(info["tag"]).to_upper(), String(info["name"]), line, String(info["blurb"]), sub]


## How tall a mode card of width w must be for all of its text (card.gd insets: 18 px).
func _card_h(w: float, m: int) -> float:
	var t := _card_text(m)
	var tw := w - 36.0
	var h := 26.0 + 62.0      # (eyebrow, name, the line's baseline)
	h += (_lines(Gfx.bold(), t[2], 12, tw) - 1) * LINE + 24.0
	h += (_lines(Gfx.font(), t[3], 12, tw) - 1) * LINE
	h += 14.0 + _lines(Gfx.bold(), t[4], 12, tw) * LINE + 8.0
	return ceilf(h)


func _mode_card(r: Rect2, m: int, on: bool, open: bool) -> void:
	var info: Dictionary = Modes.MODE_INFO[m]
	var acc: Color = info["col"]
	var md := _modes()
	var lr: Rect2 = ui.card(r, on, acc, ["jobs_mode", m], false, open)
	var x := lr.position.x + 18
	var y := lr.position.y + 26
	var tw := lr.size.x - 36
	var t := _card_text(m)
	Ui.eyebrow(ui, Vector2(x, y), t[0], Color(acc, 0.9))
	if Modes.mode_of(md.code) == m and ui.prog.game.state_name() not in ["TITLE", "LOBBY"]:
		Ui.badge(ui, Vector2(lr.end.x - 46, y - 4), "PLAYING", acc)
	Ui.display(ui, Vector2(x, y + 32), t[1], 24, Gfx.TEXT if on or open else Color(Gfx.TEXT, 0.8))
	# the line and the blurb wrap (a long modifier list, a narrow card): nothing cut off or "…"
	# (the design's screen: one line and two of the blurb, as laid out for its 172 px cards)
	var ly := y + 62
	if Ui.compact:
		ui.draw_multiline_string(Gfx.bold(), Vector2(x, ly), t[2], HORIZONTAL_ALIGNMENT_LEFT, tw, 12, -1, Gfx.TEXT)
		ly += (_lines(Gfx.bold(), t[2], 12, tw) - 1) * LINE
	else:
		ui.draw_string(Gfx.bold(), Vector2(x, ly), Ui.fit(Gfx.bold(), t[2], 12, tw), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT)
	ly += 24.0
	ui.draw_multiline_string(Gfx.font(), Vector2(x, ly), t[3], HORIZONTAL_ALIGNMENT_LEFT, tw, 12, -1 if Ui.compact else 2,
		Color(Gfx.TEXT_DIM, 0.95))
	# the accent only for a live state (a spree under way); plain stats stay neutral
	var live: bool = m == Modes.SPREE and md.spree_active()
	var sl := _lines(Gfx.bold(), t[4], 12, tw)
	ui.draw_multiline_string(Gfx.bold(), Vector2(x, lr.end.y - 16 - (sl - 1) * LINE), t[4], HORIZONTAL_ALIGNMENT_LEFT, tw, 12, -1,
		Color(acc, 0.9) if live else Color(Gfx.TEXT_DIM, 0.9).lightened(0.1))


## A modifier tile: icon disc, name, bonus, on/off.
func _mod_tile(r: Rect2, m: Dictionary, on_sel: bool, active: bool, locked := false) -> void:
	var acc := Gfx.GOLD if active else Color(0.6, 0.65, 0.75)
	var lr: Rect2 = ui.card(r, on_sel, acc, ["jobs_mod", m["bit"]], not active)
	var c := lr.position + Vector2(26, lr.size.y / 2.0)
	draw_mod_icon(ui, c, m, 13.0, active)
	var name := Ui.cap(String(m["name"]).to_lower())
	var fs := 13      # never below 12: a long name keeps 12 and the tile is wide enough for it
	if Gfx.text_w(Gfx.heading(), name, fs) > lr.size.x - 76:
		fs = 12
	ui.draw_string(Gfx.heading(), lr.position + Vector2(48, 25), Ui.fit(Gfx.heading(), name, fs, lr.size.x - (54 if Ui.compact else 72)),
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Gfx.TEXT if active else Color(Gfx.TEXT, 0.8))
	ui.draw_string(Gfx.font(), lr.position + Vector2(48, 42), ("+%d%%" if Ui.compact else "+%d%% payout") % m["bonus"], HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
		Color(Gfx.GOLD, 0.9 if active else 0.7))
	if active:
		Ui.check(ui, Vector2(lr.end.x - 20, lr.position.y + 20), 6, Gfx.GOOD, 2.0)
	elif locked:
		Ui.lock(ui, Vector2(lr.end.x - 20, lr.position.y + 20), 6, Color(Gfx.TEXT_DIM, 0.6))


## The round modifier glyph (also used by the HUD).
static func draw_mod_icon(ci: CanvasItem, c: Vector2, m: Dictionary, r: float, active := true) -> void:
	var col := Gfx.GOLD if active else Color(Gfx.TEXT_DIM, 0.85)
	ci.draw_circle(c, r, Color(col, 0.16))
	ci.draw_arc(c, r, 0, TAU, 24, Color(col, 0.8), 1.5, true)
	# a vector glyph per modifier (single letters read like keycaps: Q and S are tab keys)
	var k := r / 13.0
	var w := maxf(1.4, 1.6 * k)
	var g := func(pts: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for q in pts:
			out.append(c + Vector2(q[0], q[1]) * k)
		return out
	match String(m.get("id", "")):
		"lights_out":     # a bulb, struck through
			ci.draw_arc(c + Vector2(0, -2) * k, 5.0 * k, PI * 0.8, PI * 2.2, 16, col, w, true)
			ci.draw_line(c + Vector2(-3, 4) * k, c + Vector2(3, 4) * k, col, w)
			ci.draw_line(c + Vector2(-2, 7) * k, c + Vector2(2, 7) * k, col, w)
			ci.draw_line(c + Vector2(-7, -8) * k, c + Vector2(7, 8) * k, col, w)
		"one_take":       # a single bar with a flag: one take
			ci.draw_polyline(g.call([[-3, -4], [1, -7], [1, 7]]), col, w)
			ci.draw_line(c + Vector2(-3, 7) * k, c + Vector2(5, 7) * k, col, w)
		"no_talking":     # a speech bubble, struck through
			ci.draw_polyline(g.call([[-6, -5], [6, -5], [6, 3], [-1, 3], [-4, 6], [-4, 3], [-6, 3], [-6, -5]]), col, w)
			ci.draw_line(c + Vector2(-7, 7) * k, c + Vector2(7, -7) * k, col, w)
		"glass_cannon":   # a cracked pane
			ci.draw_polyline(g.call([[-6, -7], [6, -7], [6, 7], [-6, 7], [-6, -7]]), col, w)
			ci.draw_polyline(g.call([[-1, -7], [1, -2], [-2, 2], [1, 7]]), col, w)
		"double_patrols": # two shields
			for dx in [-3.5, 3.5]:
				ci.draw_polyline(g.call([[dx - 3.5, -5], [dx + 3.5, -5], [dx + 3.5, 0], [dx, 5], [dx - 3.5, 0], [dx - 3.5, -5]]), col, w)
		"speedrun":       # a stopwatch
			ci.draw_arc(c + Vector2(0, 1) * k, 6.0 * k, 0, TAU, 20, col, w, true)
			ci.draw_line(c + Vector2(0, 1) * k, c + Vector2(2.5, -2) * k, col, w)
			ci.draw_line(c + Vector2(-2, -7.5) * k, c + Vector2(2, -7.5) * k, col, w)
		"greedy":         # a loot bag
			ci.draw_polyline(g.call([[-2, -6], [2, -6], [1, -3], [5, 1], [5, 6], [-5, 6], [-5, 1], [-1, -3], [-2, -6]]), col, w)
			ci.draw_line(c + Vector2(-2, -3) * k, c + Vector2(2, -3) * k, col, w)
		"ghost":          # an eye, closed: nobody seen
			ci.draw_arc(c + Vector2(0, -4) * k, 7.0 * k, PI * 0.2, PI * 0.8, 12, col, w, true)
			for dx in [-4.0, 0.0, 4.0]:
				ci.draw_line(c + Vector2(dx, 2.2) * k, c + Vector2(dx * 1.2, 5) * k, col, w)
		_:
			Gfx.text_c(ci, Gfx.display(), c + Vector2(0, 0.5), String(m["icon"]), int(r * 1.25), col)


## A button caption with a drawn chevron 8 px after it (no ASCII ">").
static func button_label(ci: CanvasItem, c: Vector2, text: String, f: Font, size: int, col: Color, chev := true) -> void:
	var tw := Gfx.text_w(f, text, size)
	var total := tw + (14.0 if chev else 0.0)
	Gfx.text_c(ci, f, c - Vector2((total - tw) / 2.0, 0), text, size, col)
	if chev:
		Ui.chevron(ci, Vector2(c.x - total / 2.0 + tw + 10, c.y - size * 0.33 + 1), 1.0, col, 4.0, 1.6)


func _draw_contract(dr: Rect2) -> void:
	if Ui.compact:
		_draw_contract_compact(dr)
		return
	var md := _modes()
	ui._panel(dr, "CONTRACT MODIFIERS", "Stack them on any contract for a bigger payout  ·  The crew sees them on the briefing")
	var gx := dr.position.x + 18
	var gy := dr.position.y + 44
	var sidew := 300.0     # the focused modifier's column
	var tw := (dr.size.x - 36 - sidew - 40 - 3 * 14.0) / 4.0
	for i in Modes.MUTATORS.size():
		var m: Dictionary = Modes.MUTATORS[i]
		var rr := 1 + i / 4
		var cc := i % 4
		var r := Rect2(gx + cc * (tw + 14.0), gy + (rr - 1) * 70, tw, 56)
		_hits.append([r, rr, cc])
		_mod_tile(r, m, row == rr and col[rr] == cc, md.std_mods & int(m["bit"]) != 0)
	# focused modifier + total
	var side := Rect2(dr.end.x - 18 - sidew, dr.position.y + 40, sidew, dr.size.y - 56)
	var e := current()
	var y := side.position.y + 8
	if e["kind"] == "mod":
		var m := Modes.mutator(int(e["bit"]))
		Ui.eyebrow(ui, Vector2(side.position.x, y + 4), "MODIFIER", Color(Gfx.GOLD, 0.85))
		Ui.display(ui, Vector2(side.position.x, y + 32), Ui.cap(String(m["name"]).to_lower()), 20, Gfx.TEXT)
		ui.draw_multiline_string(Gfx.font(), Vector2(side.position.x, y + 54), String(m["desc"]), HORIZONTAL_ALIGNMENT_LEFT,
			side.size.x, 12, 4, Gfx.TEXT_DIM)
	else:
		ui.draw_multiline_string(Gfx.font(), Vector2(side.position.x, y + 16), CONTRACT_NOTE,
			HORIZONTAL_ALIGNMENT_LEFT, side.size.x, 12, 5, Gfx.TEXT_DIM)
	var tot := Modes.mod_bonus(md.std_mods)
	Ui.eyebrow(ui, Vector2(side.position.x, side.end.y - 26), "PAYOUT BONUS")
	Ui.display(ui, Vector2(side.position.x + Ui.eyebrow_w("PAYOUT BONUS") + 12, side.end.y - 26), "+%d%%" % tot, 22, Gfx.GOLD if tot > 0 else Gfx.TEXT_DIM)
	var br := Rect2(gx, gy + 70 + 56 + Ui.S4, 260, 34)
	_hits.append([br, 3, 0])
	var lr: Rect2 = ui.card(br, row == 3, Gfx.GOLD, "jobs_contracts")
	button_label(ui, lr.get_center(), "Pick a difficulty", Gfx.bold(), 13, Gfx.TEXT)


const CONTRACT_NOTE := "Modifiers stack, and apply to any contract. Each one adds to the payout. Pick its difficulty next."


## Modifier tiles per row on a phone (a narrow one: two, so every name fits the tile).
func _mod_cols() -> int:
	return 2 if _narrow() else 4


## A phone: the modifier tiles across the panel's whole width (their names fit: they were cut to
## "Glass can…" beside the side column), then Pick a difficulty and the payout bonus, then the
## focused modifier's description, all wrapped.
func _draw_contract_compact(dr: Rect2) -> void:
	var md := _modes()
	ui._panel(dr, "CONTRACT MODIFIERS", "Stack them on any contract for a bigger payout  ·  The crew sees them on the briefing")
	var gx := dr.position.x + 18
	var gy := dr.position.y + 44
	var cols := _mod_cols()
	var tw := (dr.size.x - 36 - (cols - 1) * 14.0) / cols
	for i in Modes.MUTATORS.size():
		var m: Dictionary = Modes.MUTATORS[i]
		var rr := 1 + i / 4         # (the keyboard's rows and columns stay 4 across)
		var cc := i % 4
		var r := Rect2(gx + (i % cols) * (tw + 14.0), gy + (i / cols) * 70, tw, 56)
		_hits.append([r, rr, cc])
		_mod_tile(r, m, row == rr and col[rr] == cc, md.std_mods & int(m["bit"]) != 0)
	var y := gy + ceili(float(Modes.MUTATORS.size()) / cols) * 70.0 - 14.0 + Ui.S4
	var br := Rect2(gx, y, minf(260.0, dr.size.x - 36), 34)
	_hits.append([br, 3, 0])
	var lr: Rect2 = ui.card(br, row == 3, Gfx.GOLD, "jobs_contracts")
	button_label(ui, lr.get_center(), "Pick a difficulty", Gfx.bold(), 13, Gfx.TEXT)
	var tot := Modes.mod_bonus(md.std_mods)
	var bw := Ui.eyebrow_w("PAYOUT BONUS") + 12 + Gfx.text_w(Gfx.display(), "+%d%%" % tot, 22)
	var bx := dr.end.x - 18 - bw
	var by := br.get_center().y + 7
	if bx < br.end.x + 16:      # (no room beside the button: under it)
		bx = gx
		by = br.end.y + 28
		y += 34
	Ui.eyebrow(ui, Vector2(bx, by), "PAYOUT BONUS")
	Ui.display(ui, Vector2(bx + Ui.eyebrow_w("PAYOUT BONUS") + 12, by), "+%d%%" % tot, 22, Gfx.GOLD if tot > 0 else Gfx.TEXT_DIM)
	y += 34 + Ui.S5
	var w := dr.size.x - 36
	var e := current()
	if e["kind"] == "mod":
		var m := Modes.mutator(int(e["bit"]))
		Ui.eyebrow(ui, Vector2(gx, y + 4), "MODIFIER", Color(Gfx.GOLD, 0.85))
		Ui.display(ui, Vector2(gx + Ui.eyebrow_w("MODIFIER") + 12, y + 6), Ui.cap(String(m["name"]).to_lower()), 20, Gfx.TEXT)
		y += 28
		ui.draw_multiline_string(Gfx.font(), Vector2(gx, y), String(m["desc"]), HORIZONTAL_ALIGNMENT_LEFT, w, 12, -1, Gfx.TEXT_DIM)
		y += _lines(Gfx.font(), String(m["desc"]), 12, w) * LINE
	else:
		y += 6
		ui.draw_multiline_string(Gfx.font(), Vector2(gx, y), CONTRACT_NOTE, HORIZONTAL_ALIGNMENT_LEFT, w, 12, -1, Gfx.TEXT_DIM)
		y += _lines(Gfx.font(), CONTRACT_NOTE, 12, w) * LINE
	_detail_end = maxf(_detail_end, y + 8)


func _draw_daily(dr: Rect2, m: int) -> void:
	if Ui.compact:
		_draw_daily_compact(dr, m)
		return
	var md := _modes()
	var day := md.today()
	var weekly := m == Modes.WEEKLY
	var acc: Color = Modes.MODE_INFO[m]["col"]
	var t := 2 if weekly else Modes.daily_tier(day)
	var mods := Modes.weekly_mods(Modes.week_of(day)) if weekly else Modes.daily_mods(day)
	var lw := 520.0
	var left := Rect2(dr.position, Vector2(lw, dr.size.y))
	ui._panel(left, "THIS WEEK'S HEIST" if weekly else "TODAY'S JOB", ("Week %d" % Modes.week_of(day)) if weekly else _day_text(day))
	var x := left.position.x + 18
	var y := left.position.y + 60
	Ui.tier_emblem(ui, Vector2(x + 12, y - 8), t, 10, LevelGen.tier_color(t))
	Ui.display(ui, Vector2(x + 34, y), "%s JOB" % LevelGen.tier_info(t)["name"], 22, LevelGen.tier_color(t))
	var sd := Modes.weekly_seed(Modes.week_of(day)) if weekly else Modes.daily_seed(day)
	ui.draw_string(Gfx.font(), Vector2(x + 34, y + 20), "Somewhere like %s. Same job for every crew %s." % [
		Modes.STYLE_WORDS.get(Modes.style_hint(t, sd), "a bank"), "this week" if weekly else "today"], HORIZONTAL_ALIGNMENT_LEFT, lw - 70, 12, Gfx.TEXT_DIM)
	y += 44
	var step := 40 if Modes.mod_list(mods).size() + (0 if weekly else 1) <= 2 else 35     # (weekend: 2 modifiers + the twist)
	for mm in Modes.mod_list(mods):
		draw_mod_icon(ui, Vector2(x + 12, y + 8), mm, 11.0)
		ui.draw_string(Gfx.bold(), Vector2(x + 34, y + 6), "%s  +%d%%" % [Ui.cap(String(mm["name"]).to_lower()), mm["bonus"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			Gfx.TEXT)
		ui.draw_string(Gfx.font(), Vector2(x + 34, y + 22), String(mm["desc"]), HORIZONTAL_ALIGNMENT_LEFT, lw - 70, 12, Gfx.TEXT_DIM)
		y += step
	if not weekly:
		# the heist twist of the day (twists.gd): every crew gets the same one today
		var tw := Modes.daily_twist(day)
		var ti := Twists.info(tw)
		TwistsHud.draw_icon(ui, Vector2(x + 12, y + 8), tw, 11.0)
		ui.draw_string(Gfx.bold(), Vector2(x + 34, y + 6), "Twist: %s" % ti["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, (ti["col"] as Color).lightened(0.2))
		ui.draw_string(Gfx.font(), Vector2(x + 34, y + 22), String(ti["line"]), HORIZONTAL_ALIGNMENT_LEFT, lw - 70, 12, Gfx.TEXT_DIM)
		y += step
	y += 4
	Ui.eyebrow(ui, Vector2(x, y + 6), "SHARE CODE")
	ui.draw_string(Gfx.bold(), Vector2(x + 90, y + 7), Modes.share_code(m, day), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, acc)
	ui.draw_string(Gfx.bold(), Vector2(x, y + 34), "First clear %s: +%s and +%d rep." % ["this week" if weekly else "today",
		Progression.money(Modes.WEEKLY_CASH if weekly else Modes.DAILY_CASH), Modes.WEEKLY_REP if weekly else Modes.DAILY_REP],
		HORIZONTAL_ALIGNMENT_LEFT, lw - 40, 13, Gfx.GOOD)
	if not weekly:
		# the streak: days in a row with a clear (alive if today or yesterday was cleared)
		var sn := md.streak_now()
		var sb := int(md.streak.get("best", 0))
		var st := ("Streak: %d day%s" % [sn, "" if sn == 1 else "s"]) if sn > 0 else ("Best streak: %d" % sb if sb > 0 else "No streak yet")
		if sn > 0 and sb > sn:
			st += "  ·  Best %d" % sb
		ui.draw_string(Gfx.bold(), Vector2(left.end.x - 18 - Gfx.text_w(Gfx.bold(), st, 12), left.position.y + 25), st,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.GOLD if sn > 0 else Color(Gfx.TEXT_DIM, 0.9))
	var pr := Rect2(left.end.x - 168, left.end.y - 50, 150, 36)
	_hits.append([pr, 1, 0])
	var lr: Rect2 = ui.card(pr, row == 1, acc, ["jobs_play", m])
	button_label(ui, lr.get_center(), "Play", Gfx.heading(), 16, Gfx.TEXT)
	# the board
	var right := Rect2(left.end.x + 16, dr.position.y, dr.size.x - lw - 16, dr.size.y)
	ui._panel(right, "YOUR BEST RUNS", "This PC  ·  score = loops, time, loot and stealth")
	var runs := md.board_for(m)
	var hx := right.position.x + 18
	var hy := right.position.y + 52
	var cols := [["#", 0], ["SCORE", 26], ["TIME", 108], ["LOOPS", 180], ["LOOT", 240], ["STARS", 322], ["STEALTH", 402], ["CREW", 474]]
	for c in cols:
		Ui.eyebrow(ui, Vector2(hx + c[1], hy), c[0])
	hy += 10
	if runs.is_empty():
		ui.draw_string(Gfx.font(), Vector2(hx, hy + 34), "No runs yet. Your first clear sets the bar.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Color(Gfx.TEXT_DIM, 0.85))
	for i in runs.size():
		var rn: Dictionary = runs[i]
		var ry := hy + 14 + i * 32
		if i == 0:
			Ui.row_select(ui, Rect2(hx - 8, ry - 4, right.size.x - 20, 28), 0.7, acc)
		var vals := ["%d" % (i + 1), "%d" % rn["score"], ui.prog.game.fmt_time(int(rn["ticks"])), "%d" % rn["loops"],
			Progression.money(int(rn["loot"])), "", String(rn["stealth"]), "%d" % rn["crew"]]
		Ui.stars(ui, Vector2(hx + cols[5][1] + 6, ry + 10), int(rn.get("stars", 0)), 5.5, 14.0)
		for j in cols.size():
			var f := Gfx.heading() if j == 1 else Gfx.bold()
			ui.draw_string(f, Vector2(hx + cols[j][1], ry + 15), vals[j], HORIZONTAL_ALIGNMENT_LEFT, -1, 14 if j == 1 else 12,
				Gfx.GOLD if j == 1 else (_stealth_col(vals[j]) if j == 6 else Gfx.TEXT))


## A phone: today's job (or the week's) with every line wrapped, Play under it; the best-runs
## board beside it (its columns squeezed to fit) or, on a narrow phone, under it.
func _draw_daily_compact(dr: Rect2, m: int) -> void:
	var md := _modes()
	var day := md.today()
	var weekly := m == Modes.WEEKLY
	var acc: Color = Modes.MODE_INFO[m]["col"]
	var t := 2 if weekly else Modes.daily_tier(day)
	var mods := Modes.weekly_mods(Modes.week_of(day)) if weekly else Modes.daily_mods(day)
	var narrow := _narrow()
	var lw := dr.size.x if narrow else minf(520.0, dr.size.x * 0.56)
	var runs := md.board_for(m)
	var bh := 52.0 + 10.0 + 14.0 + maxi(1, runs.size()) * 32.0 + 12.0
	var lkey := "daily_l|%d|%d" % [m, int(W)]
	var lh := _ph(lkey, 0.0 if narrow else bh)      # (never from dr: that is measured from these)
	var left := Rect2(dr.position, Vector2(lw, lh))
	ui._panel(left, "THIS WEEK'S HEIST" if weekly else "TODAY'S JOB", ("Week %d" % Modes.week_of(day)) if weekly else _day_text(day))
	var x := left.position.x + 18
	var tw := lw - 36 - 34
	var y := left.position.y + 60
	Ui.tier_emblem(ui, Vector2(x + 12, y - 8), t, 10, LevelGen.tier_color(t))
	Ui.display(ui, Vector2(x + 34, y), "%s JOB" % LevelGen.tier_info(t)["name"], 22, LevelGen.tier_color(t))
	var sd := Modes.weekly_seed(Modes.week_of(day)) if weekly else Modes.daily_seed(day)
	var where := "Somewhere like %s. Same job for every crew %s." % [Modes.STYLE_WORDS.get(Modes.style_hint(t, sd), "a bank"), "this week" if weekly else "today"]
	ui.draw_multiline_string(Gfx.font(), Vector2(x + 34, y + 20), where, HORIZONTAL_ALIGNMENT_LEFT, tw, 12, -1, Gfx.TEXT_DIM)
	y += 20 + _lines(Gfx.font(), where, 12, tw) * LINE + 14
	var items: Array = []      # [icon kind, value, title, colour, line]
	for mm in Modes.mod_list(mods):
		items.append(["mod", mm, "%s  +%d%%" % [Ui.cap(String(mm["name"]).to_lower()), mm["bonus"]], Gfx.TEXT, String(mm["desc"])])
	if not weekly:
		var tw2 := Modes.daily_twist(day)
		var ti := Twists.info(tw2)
		items.append(["twist", tw2, "Twist: %s" % ti["name"], (ti["col"] as Color).lightened(0.2), String(ti["line"])])
	for it in items:
		if it[0] == "mod":
			draw_mod_icon(ui, Vector2(x + 12, y + 8), it[1], 11.0)
		else:
			TwistsHud.draw_icon(ui, Vector2(x + 12, y + 8), it[1], 11.0)
		ui.draw_string(Gfx.bold(), Vector2(x + 34, y + 6), it[2], HORIZONTAL_ALIGNMENT_LEFT, tw, 13, it[3])
		ui.draw_multiline_string(Gfx.font(), Vector2(x + 34, y + 22), it[4], HORIZONTAL_ALIGNMENT_LEFT, tw, 12, -1, Gfx.TEXT_DIM)
		y += 22 + _lines(Gfx.font(), it[4], 12, tw) * LINE + 6
	y += 4
	Ui.eyebrow(ui, Vector2(x, y + 6), "SHARE CODE")
	ui.draw_string(Gfx.bold(), Vector2(x + 90, y + 7), Modes.share_code(m, day), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, acc)
	var first := "First clear %s: +%s and +%d rep." % ["this week" if weekly else "today",
		Progression.money(Modes.WEEKLY_CASH if weekly else Modes.DAILY_CASH), Modes.WEEKLY_REP if weekly else Modes.DAILY_REP]
	ui.draw_multiline_string(Gfx.bold(), Vector2(x, y + 32), first, HORIZONTAL_ALIGNMENT_LEFT, lw - 36, 13, -1, Gfx.GOOD)
	y += 32 + _lines(Gfx.bold(), first, 13, lw - 36) * LINE
	if not weekly:
		# the streak: days in a row with a clear (alive if today or yesterday was cleared)
		var sn := md.streak_now()
		var sb := int(md.streak.get("best", 0))
		var st := ("Streak: %d day%s" % [sn, "" if sn == 1 else "s"]) if sn > 0 else ("Best streak: %d" % sb if sb > 0 else "No streak yet")
		if sn > 0 and sb > sn:
			st += "  ·  Best %d" % sb
		ui.draw_string(Gfx.bold(), Vector2(x, y + 6), st, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.GOLD if sn > 0 else Color(Gfx.TEXT_DIM, 0.9))
		y += 22
	var pr := Rect2(x, y + 4, 150, 36)
	_hits.append([pr, 1, 0])
	var lr: Rect2 = ui.card(pr, row == 1, acc, ["jobs_play", m])
	button_label(ui, lr.get_center(), "Play", Gfx.heading(), 16, Gfx.TEXT)
	var lend := pr.end.y + 16
	_pm(lkey, maxf(lend - left.position.y, 0.0 if narrow else bh))
	_detail_end = maxf(_detail_end, lend)
	# the board
	var right := Rect2(left.end.x + 16, dr.position.y, dr.size.x - lw - 16, maxf(lh, bh))
	if narrow:
		right = Rect2(dr.position.x, left.end.y + 16, dr.size.x, bh)
	ui._panel(right, "YOUR BEST RUNS", "This device  ·  Score = loops, time, loot and stealth")
	var hx := right.position.x + 18
	var hy := right.position.y + 52
	var cols := [["#", 0], ["SCORE", 26], ["TIME", 108], ["LOOPS", 180], ["LOOT", 240], ["STARS", 322], ["STEALTH", 402], ["CREW", 474]]
	var f := minf(1.0, (right.size.x - 36.0 - 44.0) / 474.0)     # (squeezed to the panel)
	if f < 0.72:      # too tight for every column: no Crew, then no Stars
		cols = cols.slice(0, 7) if f >= 0.62 else [cols[0], cols[1], cols[2], cols[3], cols[4], cols[6]]
	var span: float = float(cols[-1][1])
	f = minf(1.0, (right.size.x - 36.0 - 54.0) / span)
	for c in cols:
		Ui.eyebrow(ui, Vector2(hx + c[1] * f, hy), c[0])
	hy += 10
	if runs.is_empty():
		ui.draw_multiline_string(Gfx.font(), Vector2(hx, hy + 34), "No runs yet. Your first clear sets the bar.", HORIZONTAL_ALIGNMENT_LEFT,
			right.size.x - 36, 12, -1, Color(Gfx.TEXT_DIM, 0.85))
	for i in runs.size():
		var rn: Dictionary = runs[i]
		var ry := hy + 14 + i * 32
		if i == 0:
			Ui.row_select(ui, Rect2(hx - 8, ry - 4, right.size.x - 20, 28), 0.7, acc)
		var vals := {"#": "%d" % (i + 1), "SCORE": "%d" % rn["score"], "TIME": ui.prog.game.fmt_time(int(rn["ticks"])), "LOOPS": "%d" % rn["loops"],
			"LOOT": Progression.money(int(rn["loot"])), "STARS": "", "STEALTH": String(rn["stealth"]), "CREW": "%d" % rn["crew"]}
		for c in cols:
			var cx: float = hx + c[1] * f
			if c[0] == "STARS":
				Ui.stars(ui, Vector2(cx + 6, ry + 10), int(rn.get("stars", 0)), 5.5, 14.0)
				continue
			var fo := Gfx.heading() if c[0] == "SCORE" else Gfx.bold()
			ui.draw_string(fo, Vector2(cx, ry + 15), vals[c[0]], HORIZONTAL_ALIGNMENT_LEFT, -1, 14 if c[0] == "SCORE" else 12,
				Gfx.GOLD if c[0] == "SCORE" else (_stealth_col(vals[c[0]]) if c[0] == "STEALTH" else Gfx.TEXT))
	_detail_end = maxf(_detail_end, right.end.y)


## "Tue 22 Dec  ·  resets in 5 h" (the daily job turns over at midnight UTC).
static func _day_text(day: int) -> String:
	var now := int(Time.get_unix_time_from_system())
	var left := maxi(0, (day + 1) * 86400 - now) if day > 0 else 0
	var d := Time.get_datetime_dict_from_unix_time(day * 86400)
	var wd: String = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][int(d["weekday"])]
	var mo: String = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][int(d["month"]) - 1]
	var s := "%s %d %s" % [wd, int(d["day"]), mo]
	if left > 0 and left <= 86400:
		s += "  ·  Resets in %d h" % maxi(1, ceili(left / 3600.0))
	return s


static func _stealth_col(s: String) -> Color:
	return {"S": Gfx.GOOD, "A": Color(0.6, 0.85, 1.0), "B": Gfx.GOLD}.get(s, Gfx.DANGER)


func _draw_spree(dr: Rect2) -> void:
	var md := _modes()
	var acc: Color = Modes.MODE_INFO[Modes.SPREE]["col"]
	if Ui.compact and (not md.spree_active() or _narrow()):
		_draw_spree_compact(dr)
		return
	if not md.spree_active():
		ui._panel(dr, "CRIME SPREE", "A run of four jobs")
		var x := dr.position.x + 18
		var y := dr.position.y + 58
		var lines := SPREE_LINES
		for l in lines:
			ui.draw_circle(Vector2(x + 4, y - 4), 2.2, acc)
			ui.draw_string(Gfx.font(), Vector2(x + 16, y), l, HORIZONTAL_ALIGNMENT_LEFT, dr.size.x - 60, 13, Gfx.TEXT)
			y += 30
		_last_spree(Vector2(x, y + 10))
		var pr := Rect2(dr.end.x - 236, dr.end.y - 54, 218, 38)
		_hits.append([pr, 1, 0])
		var lr: Rect2 = ui.card(pr, row == 1, acc, "jobs_newspree")
		button_label(ui, lr.get_center(), "Start a spree", Gfx.heading(), 16, Gfx.TEXT)
		return
	_spree_head(Rect2(dr.position.x, dr.position.y, dr.size.x, 34))
	# sealed contracts
	var os := md.offers()
	var oy := dr.position.y + 34 + Ui.S3
	var n := os.size()
	var ow := (dr.size.x - 330 - Ui.S3 * (n - 1)) / n
	for i in n:
		_offer_card(Rect2(dr.position.x + i * (ow + Ui.S3), oy, ow, 150), os[i], i)
	# boons + hires
	_fixer(Rect2(dr.end.x - 320, oy, 320, dr.end.y - oy))
	# play / cash out
	var py := oy + 150 + Ui.S4
	_spree_buttons(Vector2(dr.position.x, py))
	_spree_log(Vector2(dr.position.x + 220 + Ui.S3 + 180 + Ui.S5, py), dr.end.x - 320 - (dr.position.x + 220 + Ui.S3 + 180 + Ui.S5) - 20)     # S5 right of CASH OUT


const SPREE_LINES := ["Four sealed jobs in a row, each harder than the last, ending in the Big Score.",
	"Between jobs pick the next of 2–3 sealed contracts (theme and modifiers hinted), buy one-shot boons, hire specialists.",
	"Every job pays as usual, and half of it also goes into the spree bag. Finish the Big Score and the bag pays out double.",
	"Spree Heat rises with every cuff: at 2 the patrols double, at 3 the lights go out. A bust ends the spree and the bag is gone."]


## The last spree's result line at p (nothing before the first spree). Returns its height.
func _last_spree(p: Vector2) -> float:
	var md := _modes()
	var last: String = md.spree.get("result", "")
	if last == "":
		return 0.0
	var paid := int(md.spree.get("paid", 0))
	ui.draw_string(Gfx.bold(), p, "Last spree: %s%s" % [{"won": "Pulled off the Big Score", "busted": "Busted",
		"cashed": "Cashed out"}.get(last, last), ("  ·  Paid %s" % Progression.money(paid)) if paid > 0 else ""],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.GOOD if last == "won" else Gfx.TEXT_DIM)
	return 22.0


## A phone: the Crime Spree with every line wrapped. Not under way: the rules, then Start. Under
## way on a narrow phone: the progress strip (the bag and Spree Heat on a second row), the sealed
## contracts one per row, Play / Cash out, the jobs so far, then the Fixer.
func _draw_spree_compact(dr: Rect2) -> void:
	var md := _modes()
	var acc: Color = Modes.MODE_INFO[Modes.SPREE]["col"]
	var x := dr.position.x + 18
	var w := dr.size.x - 36
	if not md.spree_active():
		ui._panel(dr, "CRIME SPREE", "A run of four jobs")
		var y := dr.position.y + 58
		for l in SPREE_LINES:
			ui.draw_circle(Vector2(x + 4, y - 4), 2.2, acc)
			ui.draw_multiline_string(Gfx.font(), Vector2(x + 16, y), l, HORIZONTAL_ALIGNMENT_LEFT, w - 16, 13, -1, Gfx.TEXT)
			y += _lines(Gfx.font(), l, 13, w - 16) * 18.0 + 10.0
		y += _last_spree(Vector2(x, y + 4))
		var pr := Rect2(dr.end.x - 18 - 218, y + 4, 218, 38)
		_hits.append([pr, 1, 0])
		var lr: Rect2 = ui.card(pr, row == 1, acc, "jobs_newspree")
		button_label(ui, lr.get_center(), "Start a spree", Gfx.heading(), 16, Gfx.TEXT)
		_detail_end = maxf(_detail_end, pr.end.y + 4)
		return
	_spree_head(Rect2(dr.position.x, dr.position.y, dr.size.x, 62))
	var oy := dr.position.y + 62 + Ui.S3
	var os := md.offers()
	for i in os.size():
		_offer_card(Rect2(dr.position.x, oy, dr.size.x, 150), os[i], i)
		oy += 150 + Ui.S3
	var py := oy + Ui.S1
	_spree_buttons(Vector2(dr.position.x, py))
	var ly := py + 40 + Ui.S4
	ly += _spree_log(Vector2(dr.position.x + 4, ly + 10), dr.size.x - 8)
	var fr := Rect2(dr.position.x, ly + Ui.S3, dr.size.x, 38 + Modes.BOONS.size() * 30 + 46)
	_fixer(fr)
	_detail_end = maxf(_detail_end, fr.end.y)


## The spree's progress strip: the four jobs, which one is next, the bag and Spree Heat (a tall
## strip, a phone's: those two on a second row).
func _spree_head(head: Rect2) -> void:
	var md := _modes()
	var acc: Color = Modes.MODE_INFO[Modes.SPREE]["col"]
	var st := int(md.spree["stage"])
	var sx := head.position.x
	Ui.panel(ui, head, 1, 1.0, Color(acc, 0.8), Ui.R_MD, false)
	var cy := head.position.y + 17.0
	for i in Modes.SPREE_LEN:
		var c := Vector2(sx + 30 + i * 34, cy)
		var done := i < st
		ui.draw_circle(c, 9, Color(acc, 0.9) if done else (Color(acc, 0.3) if i == st else Color(1, 1, 1, 0.08)))
		if done:
			Ui.check(ui, c, 4, Ui.INK_0, 2.0)
		else:
			Gfx.text_c(ui, Gfx.bold(), c, str(i + 1), 12, Gfx.TEXT)
	ui.draw_string(Gfx.heading(), Vector2(sx + 176, head.position.y + 23), ("JOB %d OF %d" % [st + 1, Modes.SPREE_LEN]) if st < Modes.SPREE_LEN - 1 else "THE BIG SCORE",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Gfx.TEXT)
	var x := head.end.x - 18.0
	var ry := head.position.y + (head.size.y - 34.0 if head.size.y > 40.0 else 0.0)      # (the row the bag and heat sit on)
	for pair in [["BAG", Progression.money(int(md.spree["bag"])), Gfx.GOLD], ["SPREE HEAT", "", Gfx.DANGER]]:
		if pair[0] == "SPREE HEAT":
			var hx := x - 60
			Ui.eyebrow(ui, Vector2(hx - 74, ry + 21), "SPREE HEAT")
			for k in 3:
				Ui.rrect(ui, Rect2(hx + k * 18, ry + 12, 14, 10), Gfx.GOLD.lerp(Gfx.DANGER, k / 2.0) if k < int(md.spree["heat"]) else Color(1, 1, 1, 0.09), 2)
			x = hx - 96
		else:
			var w := Gfx.text_w(Gfx.heading(), pair[1], 16)
			ui.draw_string(Gfx.heading(), Vector2(x - w, ry + 24), pair[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pair[2])
			Ui.eyebrow(ui, Vector2(x - w - 36, ry + 21), pair[0])
			x -= w + 60


## A sealed contract's card (the i-th offer).
func _offer_card(r: Rect2, o: Dictionary, i: int) -> void:
	var md := _modes()
	var pick := int(md.spree.get("pick", -1))
	_hits.append([r, 1, i])
	var tc := LevelGen.tier_color(int(o["tier"]))
	var lr: Rect2 = ui.card(r, row == 1 and col[1] == i, tc, ["jobs_offer", i], false, pick == i)
	var px := lr.position.x + 16
	Ui.eyebrow(ui, Vector2(px, lr.position.y + 22), "SEALED  ·  %s" % o["name"], Color(tc, 0.9))
	if pick == i:
		Ui.badge(ui, Vector2(lr.end.x - 44, lr.position.y + 18), "CHOSEN", Gfx.GOOD)
	Ui.tier_emblem(ui, Vector2(px + 10, lr.position.y + 44), int(o["tier"]), 8, tc)
	Ui.display(ui, Vector2(px + 28, lr.position.y + 52), "%s" % LevelGen.tier_info(int(o["tier"]))["name"], 20, Gfx.TEXT)
	ui.draw_string(Gfx.font(), Vector2(px, lr.position.y + 74), "Word is it's %s." % Modes.STYLE_WORDS.get(o["style"], "a bank"),
		HORIZONTAL_ALIGNMENT_LEFT, lr.size.x - 32, 11, Gfx.TEXT_DIM)
	var iy := lr.position.y + 96
	var ix := px
	if Modes.mod_list(int(o["mods"])).is_empty():
		ui.draw_string(Gfx.font(), Vector2(px, iy + 4), "No modifiers", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Gfx.TEXT_DIM, 0.8))
	for mm in Modes.mod_list(int(o["mods"])):
		draw_mod_icon(ui, Vector2(ix + 10, iy), mm, 9.0)
		ui.draw_string(Gfx.bold(), Vector2(ix + 24, iy + 4), String(mm["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT)
		ix += 34 + Gfx.text_w(Gfx.bold(), String(mm["name"]), 10)
	ui.draw_string(Gfx.heading(), Vector2(px, lr.end.y - 14), "×%.1f payout" % float(o["mult"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Gfx.GOLD)


## The Fixer: boons and hires, paid from the bag; the focused one's line at the bottom.
func _fixer(br: Rect2) -> void:
	var md := _modes()
	var acc: Color = Modes.MODE_INFO[Modes.SPREE]["col"]
	ui._panel(br, "THE FIXER", "Paid from the bag")
	for i in Modes.BOONS.size():
		var b: Dictionary = Modes.BOONS[i]
		var rr := Rect2(br.position.x + 10, br.position.y + 38 + i * 30, br.size.x - 20, 27)
		_hits.append([rr, 2, i])
		var on: bool = row == 2 and col[2] == i
		Ui.row_select(ui, rr, Ui.glide(["jobs_boon", i], 1.0 if on else 0.0, 18.0), acc)
		var why := md.boon_reason(int(b["bit"]))
		var owned := why in ["Bought", "Hired"]
		ui.draw_string(Gfx.bold(), rr.position + Vector2(12, 18), String(b["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Gfx.GOOD if owned else Gfx.TEXT)
		var ps := why.to_upper() if owned else Progression.money(int(b["price"]))
		var pc := Gfx.GOOD if owned else (Gfx.TEXT if why == "" else Color(Gfx.DANGER, 0.8))
		ui.draw_string(Gfx.bold(), Vector2(rr.end.x - 8 - Gfx.text_w(Gfx.bold(), ps, 11), rr.position.y + 18), ps, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, pc)
	var e := current()
	var ty := br.end.y - 18
	if e["kind"] == "boon":
		ui.draw_multiline_string(Gfx.font(), Vector2(br.position.x + 18, ty - 14), String(Modes.boon(int(e["bit"]))["desc"]),
			HORIZONTAL_ALIGNMENT_LEFT, br.size.x - 36, 11, 2, Gfx.TEXT_DIM)


## Play the job / Cash out, from p.
func _spree_buttons(p: Vector2) -> void:
	var md := _modes()
	var acc: Color = Modes.MODE_INFO[Modes.SPREE]["col"]
	var pick := int(md.spree.get("pick", -1))
	var play := Rect2(p.x, p.y, 220, 40)
	_hits.append([play, 3, 0])
	var lp: Rect2 = ui.card(play, row == 3 and col[3] == 0, acc, "jobs_spree_play", pick < 0)
	button_label(ui, lp.get_center(), "Play the job" if pick >= 0 else "Choose a job first", Gfx.heading(), 15,
		Gfx.TEXT if pick >= 0 else Gfx.TEXT_DIM, pick >= 0)
	var co := Rect2(p.x + 220 + Ui.S3, p.y, 180, 40)
	_hits.append([co, 3, 1])
	var lc: Rect2 = ui.card(co, row == 3 and col[3] == 1, Gfx.GOLD, "jobs_cashout")
	Gfx.text_c(ui, Gfx.bold(), lc.get_center(), "CASH OUT (½ BAG)", 12, Gfx.TEXT)


## The jobs of this spree so far, one per line from p (`w` wide). Returns the height used.
func _spree_log(p: Vector2, w: float) -> float:
	var log: Array = _modes().spree.get("log", [])
	for i in log.size():
		var le: Dictionary = log[i]
		ui.draw_string(Gfx.font(), Vector2(p.x, p.y + 14 + i * 16), "%d. %s  %s" % [i + 1, String(le["name"]).get_slice(". ", 1) if "." in String(le["name"]) else le["name"],
			("+" + Progression.money(int(le["net"]))) if le["result"] == "won" else String(le["result"]).to_upper()],
			HORIZONTAL_ALIGNMENT_LEFT, w, 11, Gfx.TEXT_DIM)
	return log.size() * 16.0
