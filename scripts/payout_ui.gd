extends Control
## The payout receipt after a heist (or what a bust cost). The formula from
## docs/PROGRESSION.md 1.2, line by line: the receipt is part of the fun.

const W := 1152.0
const H := 648.0

var prog                       # Progression
var _t0 := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	Gfx.keep_centered(self)


func show_receipt() -> void:
	_t0 = Gfx.now()
	visible = true


func _process(_d: float) -> void:
	if visible:
		queue_redraw()


## Returns true if the event was used.
func handle(event: InputEvent) -> bool:
	if Gfx.now() - _t0 < 0.4:
		return event is InputEventKey
	var go := false
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_E, KEY_H:
				go = true
			KEY_ESCAPE:
				visible = false
				return true
			_:
				return true
	elif event is InputEventMouseButton and event.pressed:
		go = true
	elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_A, JOY_BUTTON_START]:
		go = true
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
		visible = false     # like Esc: close the receipt
		return true
	if go:
		visible = false
		prog.open_hideout(0)
		return true
	return false


func _reveal(i: int) -> float:
	return clampf((Gfx.now() - _t0 - 0.25 - i * 0.06) * 6.0, 0.0, 1.0)


func _draw() -> void:
	var p: Dictionary = prog.last_payout
	if p.is_empty():
		return
	var since := Gfx.now() - _t0
	var a := clampf(since * 5.0, 0.0, 1.0)
	draw_rect(Gfx.bleed(self, Rect2(0, 0, W, H)), Color(0.01, 0.012, 0.016, 0.72 * a))
	var won: bool = p["result"] == "won"
	var accent: Color = Gfx.GOLD if won else (Gfx.DANGER if p["result"] == "busted" else Gfx.TEXT_DIM)
	# a bust / walk-away has a few rows only: size the panel to them (kit rows + 3 notes + footer)
	var hgt := 588.0
	if not won:
		var rows := 0
		for id in ["smoke_charge", "door_wedge", "extra_loop_cell"]:
			if int(p["lost"].get(id, 0)) > 0:
				rows += 1
		hgt = 418.0 + 24.0 * maxi(rows, 1)
	var r := Rect2(W / 2.0 - 290, maxf(30.0, (H - hgt) / 2.0) + (1.0 - a) * 14.0, 580, hgt)
	Gfx.rrect(self, r, Color(0.04, 0.044, 0.054, a), 6, Color(1, 1, 1, 0.09 * a), 1)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Color(accent, a))
	var x0 := r.position.x + 32
	var x1 := r.end.x - 32
	var cx := r.get_center().x
	var title := String(p["level"]).get_slice(". ", 1) if String(p["level"]).contains(". ") else String(p["level"])
	var head: String = {"won": "HEIST COMPLETE", "busted": "BUSTED", "out": "WALKED AWAY"}[p["result"]]
	Gfx.text_c(self, Gfx.font(), Vector2(cx, r.position.y + 30), "%s  ·  %s  ·  %d LOOP%s" % [head, title.to_upper(),
		p["loops"], "" if p["loops"] == 1 else "S"], 11, Color(Gfx.TEXT_DIM, a))
	if won:
		_draw_won(p, r, x0, x1, cx, since)
	else:
		_draw_lost(p, r, x0, x1, cx)
	_draw_footer(p, r, x0, x1)
	var ky := r.end.y - 18
	# what the Personal Cut can buy now (the wardrobe is one ENTER away)
	var looks: int = prog.affordable_looks()
	var nudge := "Personal Cut %s" % Progression.money(prog.personal)
	if looks > 0:
		nudge += "  ·  %d new look%s you can afford in the Wardrobe" % [looks, "" if looks == 1 else "s"]
	Gfx.text_c(self, Gfx.font(), Vector2(cx, ky - 22), nudge, 11, Color(Gfx.GHOST_TINT, 0.85 * a))
	var keys: Array = [["ENTER", "to the hideout"], ["ESC", "close"]]
	var total := 0.0
	for k in keys:
		total += maxf(Gfx.text_w(Gfx.bold(), k[0], 12) + 10, 20) + 14 + Gfx.text_w(Gfx.font(), k[1], 12) + 18
	var kx := cx - total / 2.0
	for k in keys:
		kx += Gfx.key_hint(self, Vector2(kx, ky), k[0], k[1], 12, a) + 18


func _row(y: float, x0: float, x1: float, label: String, amount: String, col: Color, i: int, sub := "", bold := false) -> void:
	var k := _reveal(i)
	if k <= 0.0:
		return
	var dx := (1.0 - k) * 10.0
	var f := Gfx.bold() if bold else Gfx.font()
	draw_string(f, Vector2(x0 + dx, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Gfx.TEXT if col != Gfx.TEXT_DIM else Gfx.TEXT_DIM, k))
	if sub != "":
		draw_string(Gfx.font(), Vector2(x0 + dx + Gfx.text_w(f, label, 13) + 10, y), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
			Color(Gfx.TEXT_DIM, 0.8 * k))
	var w := Gfx.text_w(Gfx.heading(), amount, 15)
	draw_string(Gfx.heading(), Vector2(x1 - w, y + 1), amount, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(col, k))
	# dotted leader
	var lx: float = x0 + dx + Gfx.text_w(f, label, 13) + (Gfx.text_w(Gfx.font(), sub, 11) + 16.0 if sub != "" else 8.0)
	var rx := x1 - w - 8
	var d := lx
	while d < rx:
		draw_rect(Rect2(d, y - 3, 1.5, 1.5), Color(1, 1, 1, 0.12 * k))
		d += 5.0


func _rule(y: float, x0: float, x1: float, i: int) -> void:
	draw_rect(Rect2(x0, y, (x1 - x0) * _reveal(i), 1), Color(1, 1, 1, 0.1))


func _section(y: float, x0: float, label: String, i: int) -> void:
	draw_string(Gfx.font(), Vector2(x0, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(Gfx.TEXT_DIM, 0.85 * _reveal(i)))


func _draw_won(p: Dictionary, r: Rect2, x0: float, x1: float, cx: float, since: float) -> void:
	var d: Dictionary = p["d"]
	var q: Dictionary = p["p"]
	# the big number counts up
	var k := clampf((since - 0.2) / 1.1, 0.0, 1.0)
	k = 1.0 - pow(1.0 - k, 3.0)
	Gfx.text_c(self, Gfx.heading(), Vector2(cx, r.position.y + 72), Progression.money(roundi(q["net"] * k)), 46, Gfx.GOLD)
	Gfx.text_c(self, Gfx.font(), Vector2(cx, r.position.y + 104), "net, after the fence", 11, Gfx.TEXT_DIM)
	var y := r.position.y + 140
	var i := 0
	_section(y, x0, "THE TAKE", i)
	y += 22
	i += 1
	_row(y, x0, x1, "Money bag", Progression.money(d["loot"]), Gfx.TEXT, i)
	if int(d["haul"]) > 0:
		y += 21
		i += 1
		_row(y, x0, x1, "Bonus valuables", Progression.money(d["haul"]), Gfx.TEXT, i, "carried out")
	if int(d["coins"]) > 0:
		y += 21
		i += 1
		_row(y, x0, x1, "Coins", Progression.money(int(d["coins"]) * 10), Gfx.TEXT, i, "%d × $10" % d["coins"])
	y += 21
	i += 1
	var heat: int = d["heat"]
	_row(y, x0, x1, "Gross", Progression.money(q["gross"]), Gfx.TEXT, i,
		"take %s  ×%.2f contract%s" % [Progression.money(q["take"]), d["contract"], ("  ×%.1f heat" % (1.0 + 0.1 * heat)) if heat > 0 else ""], true)
	y += 14
	_rule(y, x0, x1, i)
	y += 24
	i += 1
	_section(y, x0, "BONUSES", i)
	for b in [["Ghost Job", "ghost_job", "nobody seen, nobody cuffed", 25], ["Clean Plan", "clean", "won at par", 15],
			["No Cuffs", "no_cuffs", "nobody cuffed", 10]]:
		y += 21
		i += 1
		var got: bool = d[b[1]]
		var amt: int = int(q["bonus"].get(b[0], 0))
		_row(y, x0, x1, b[0], ("+" + Progression.money(amt)) if got else "—", Gfx.GOOD if got else Gfx.TEXT_DIM, i,
			"+%d%%  ·  %s" % [b[3], b[2]])
	y += 14
	_rule(y, x0, x1, i)
	y += 24
	i += 1
	_section(y, x0, "EXPENSES", i)
	y += 21
	i += 1
	_row(y, x0, x1, "Fence cut", "-" + Progression.money(q["fence"]), Gfx.DANGER, i, "25% of gross")
	if int(q["bail"]) > 0:
		y += 21
		i += 1
		_row(y, x0, x1, "Bail", "-" + Progression.money(q["bail"]), Gfx.DANGER, i, "%d still cuffed × $150" % d["cuffed"])
	# the split
	y += 22
	i += 1
	var kk := _reveal(i)
	if kk > 0.0:
		var bar := Rect2(x0, y, x1 - x0, 8)
		var fw := bar.size.x * Progression.CREW_SHARE
		draw_rect(Rect2(bar.position, Vector2(fw * kk, 8)), Color(Gfx.GOLD, 0.9))
		draw_rect(Rect2(bar.position + Vector2(fw + 2, 0), Vector2((bar.size.x - fw - 2) * kk, 8)), Color(Gfx.GHOST_TINT, 0.8))
		var crew: int = p["crew"]
		draw_string(Gfx.font(), Vector2(x0, y + 26), "CREW FUND 70%", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
		draw_string(Gfx.heading(), Vector2(x0 + 92, y + 27), ("+" + Progression.money(q["fund"])) if p["boss"] else "host's save",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Gfx.GOLD)
		var cut := "PERSONAL CUT 30%" + ("  ÷ %d" % crew if crew > 1 else "")
		var amt := "+" + Progression.money(q["cut_each"])
		var aw := Gfx.text_w(Gfx.heading(), amt, 15)
		draw_string(Gfx.heading(), Vector2(x1 - aw, y + 27), amt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Gfx.GHOST_TINT)
		draw_string(Gfx.font(), Vector2(x1 - aw - 8 - Gfx.text_w(Gfx.font(), cut, 10), y + 26), cut, HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
			Gfx.TEXT_DIM)
	# stars + loops
	y += 62
	i += 1
	var ks := _reveal(i)
	if ks > 0.0:
		var stars: int = int(p.get("stars", 0))
		for s in 3:
			Gfx.star(self, Vector2(cx - 92 + s * 20, y - 4), 7.0, Color(Gfx.GOLD if s < stars else Color(1, 1, 1, 0.15), ks))
		draw_string(Gfx.font(), Vector2(cx - 30, y + 1), "escaped in loop %d  ·  par %d" % [p["loops"], p["par"]],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT_DIM, ks))


func _draw_lost(p: Dictionary, r: Rect2, x0: float, x1: float, cx: float) -> void:
	var busted: bool = p["result"] == "busted"
	Gfx.text_c(self, Gfx.heading(), Vector2(cx, r.position.y + 72), "NO PAYOUT", 40, Gfx.DANGER if busted else Gfx.TEXT)
	Gfx.text_c(self, Gfx.font(), Vector2(cx, r.position.y + 104),
		"The police got there first and the crew walked away." if busted else "The crew walked away without the loot.", 12, Gfx.TEXT_DIM)
	var y := r.position.y + 150
	var i := 0
	_section(y, x0, "KIT LOST" if busted else "KIT USED", i)
	var any := false
	for id in ["smoke_charge", "door_wedge", "extra_loop_cell"]:
		var n: int = int(p["lost"].get(id, 0))
		if n <= 0:
			continue
		any = true
		y += 24
		i += 1
		if _reveal(i) > 0.0:
			ItemIcons.draw(self, id, Vector2(x0 + 8, y - 5), 16, Color(Gfx.TEXT, _reveal(i)))
		_row(y, x0 + 24, x1, Progression.item(id)["name"], "-" + Progression.money(n * int(Progression.item(id)["price"])),
			Gfx.DANGER, i, "× %d" % n)
	if not any:
		y += 24
		i += 1
		_row(y, x0, x1, "Nothing", "$0", Gfx.TEXT_DIM, i, "no gadgets were brought" if busted else "no gadgets used")
	y += 16
	_rule(y, x0, x1, i)
	y += 30
	i += 1
	_section(y, x0, "WHAT IT MEANS", i)
	var lines: Array = []
	if busted:
		lines = ["Everything in the kit is gone (used or not).", "Heat +2: security is tighter on every contract.",
			"Retrying a busted loop costs nothing, and a first-loop bust is free to leave."]
	else:
		lines = ["Only the gadgets your final timeline used are gone.", "No Heat: you walked away clean.",
			"Undo a loop (%s) next time: it refunds that loop's gadgets." % GameSettings.inst().menu_glyph("BACKSPACE").capitalize()]
	for l in lines:
		y += 22
		i += 1
		var k := _reveal(i)
		draw_circle(Vector2(x0 + 4, y - 4), 2.0, Color(Gfx.TEXT_DIM, k))
		draw_string(Gfx.font(), Vector2(x0 + 14, y), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Gfx.TEXT, k))


## Rep + rank bar, Heat change, kit spent. Shared by every result.
func _draw_footer(p: Dictionary, r: Rect2, x0: float, x1: float) -> void:
	var y := r.end.y - 112
	draw_rect(Rect2(r.position.x, y - 16, r.size.x, 1), Color(1, 1, 1, 0.07))
	var k := _reveal(16)
	var gain: int = p["rep"]
	var before: int = p["rep_before"]
	var rk := Progression.rank_of(before + gain)
	var lo := Progression.rep_for_rank(rk)
	var hi := Progression.rep_for_rank(rk + 1)
	draw_string(Gfx.font(), Vector2(x0, y + 4), "REP", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	draw_string(Gfx.heading(), Vector2(x0 + 30, y + 6), "+%d" % gain, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(Gfx.TEXT, k))
	var up: bool = rk > int(p["rank_before"])
	draw_string(Gfx.bold(), Vector2(x0, y + 30), ("RANK UP!  CREW RANK %d" % rk) if up else "CREW RANK %d" % rk, HORIZONTAL_ALIGNMENT_LEFT, -1,
		11, Gfx.GOLD if up else Gfx.TEXT)
	var bar := Rect2(x0, y + 40, 220, 5)
	draw_rect(bar, Color(1, 1, 1, 0.1))
	var f0 := clampf(float(before - lo) / maxf(hi - lo, 1), 0.0, 1.0) if not up else 0.0
	var f1 := clampf(float(before + gain - lo) / maxf(hi - lo, 1), 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * f0, 5)), Gfx.TEXT_DIM)
	draw_rect(Rect2(bar.position + Vector2(bar.size.x * f0, 0), Vector2(bar.size.x * (f1 - f0) * k, 5)), Gfx.GOLD)
	draw_string(Gfx.font(), Vector2(x0, y + 60), "%d / %d to rank %d" % [before + gain, hi, rk + 1], HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
		Gfx.TEXT_DIM)
	# heat
	var hx := x0 + 270
	var hb: int = p["heat_before"]
	var ha: int = p["heat_after"]
	draw_string(Gfx.font(), Vector2(hx, y + 4), "HEAT", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	var delta := ha - hb
	var dtxt := "no change" if delta == 0 else ("%+d" % delta)
	draw_string(Gfx.heading(), Vector2(hx + 38, y + 6), dtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
		Gfx.TEXT_DIM if delta == 0 else (Gfx.GOOD if delta < 0 else Gfx.DANGER))
	for i in 5:
		var col := Color(1, 1, 1, 0.1)
		if i < ha:
			col = Gfx.GOLD.lerp(Gfx.DANGER, i / 4.0)
		elif i < hb:
			col = Color(Gfx.GOOD, 0.35)
		draw_rect(Rect2(hx + i * 20, y + 22, 17, 10), col)
	draw_string(Gfx.font(), Vector2(hx, y + 50), Progression.HEAT_RULES[ha], HORIZONTAL_ALIGNMENT_LEFT, x1 - hx, 10, Gfx.TEXT_DIM)
	if p["result"] == "won":
		var lost: Dictionary = p["lost"]
		var kx := hx
		var any := false
		for id in ["smoke_charge", "door_wedge", "extra_loop_cell"]:
			if int(lost.get(id, 0)) > 0:
				if not any:
					draw_string(Gfx.font(), Vector2(kx, y + 66), "KIT SPENT", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
					kx += 62
					any = true
				ItemIcons.draw(self, id, Vector2(kx + 7, y + 62), 14, Gfx.TEXT)
				draw_string(Gfx.bold(), Vector2(kx + 17, y + 67), "×%d" % lost[id], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.TEXT)
				kx += 44
		if p.get("first", false):
			Gfx.pill(self, Vector2(x1 - 58, y + 4), "FIRST CLEAR +100", 10, Color(Gfx.GOLD, 0.18), Gfx.GOLD, 8)
