extends Node
## The hideout's newer tabs, drawn onto the hideout Control (hideout_ui.gd):
##   INTEL     per-contract tablet intel (Crew Fund), with a schematic of what it shows
##   CREW      your Crew Board: perks, one point per Crew Rank, free respec
##   WARDROBE  the lounge: a rotating 3D preview of your crew member (an inline SubViewport
##             with Cute.thief), categories, prices, owned / worn, a swatch per item.
##             Selecting an item tries it on before you buy it.

var W: float:      # the hideout menu's layout width (hideout_ui.gd: the screen's on a phone)
	get:
		return ui.W if ui != null else 1152.0
const TOP := 132.0
const BOTTOM := 586.0           # content ends here: S2 of air, then the footer (Ui.footer)
const WCOLS := 4
const WCOLS_DENSE := 5               # a category with more than 12 looks (hats): 5 across, shorter cards
const PREVIEW := Rect2(32, 140, 404, 446)   # ends at BOTTOM (586), like every other panel
const VIEW := Rect2(32, 170, 404, 322)   # the 3D figure, inside PREVIEW above the worn strip
const PREVIEW_SS := 1.5              # the 3D preview renders supersampled

var ui                               # hideout_ui.gd (Control): draws, entries, sel, toast
var wslot := 0                       # WARDROBE: category (Cosmetics.SLOTS index)
var _intel_first := 0                # INTEL: the first row shown (desktop: a window of the list)
var preview_yaw := NAN               # screenshots: fixed yaw instead of the slow turn
var _yaw := PI
var _icons: LookIcons
var _vp: SubViewport
var _stage: Node3D
var _fig: Dictionary = {}
var _ghost: Dictionary = {}
var _fig_key := ""
var _t := 0.0


func _prog():
	return ui.prog


# ---------------------------------------------------------------- entries

func entries(t: int) -> Array:
	var out: Array = []
	if t == ui.T_INTEL:
		out.append({"kind": "icontract"})
		for it in Progression.intel_items():
			out.append({"kind": "intel", "id": it["id"]})
	elif t == ui.T_CREW:
		for it in Progression.perk_items():
			out.append({"kind": "perk", "id": it["id"]})
		out.append({"kind": "respec"})
	elif t == ui.T_WARDROBE:
		for s in Cosmetics.SLOTS:
			out.append({"kind": "wcat", "slot": s})
		for it in Cosmetics.items_in(Cosmetics.SLOTS[wslot]):
			out.append({"kind": "look", "id": it["id"]})
	return out


func activate(e: Dictionary) -> void:
	var prog = _prog()
	match e["kind"]:
		"icontract":
			ui._change(e, 1)
		"intel":
			if not ui._boss_or_toast():
				return
			var why: String = prog.intel_reason(ui.intel_level, e["id"])
			if why != "":
				ui.toast(why + "." if why != "Bought" else "Already bought for this contract.", true)
				return
			prog.buy_intel(ui.intel_level, e["id"])
			ui.prog.game._play_ui("purchase")
			ui.toast("Bought %s for %s  (%s)" % [Progression.item(e["id"])["name"], _contract_name(ui.intel_level),
				Progression.money(-int(Progression.item(e["id"])["price"]))])
		"perk":
			var was: bool = prog.perks.has(e["id"])
			var why: String = prog.toggle_perk(e["id"])
			if why != "":
				ui.toast(why if why.ends_with(".") else why + ".", true)
			else:
				ui.toast("%s %s." % [Progression.item(e["id"])["name"], "off" if was else "on"])
		"respec":
			if prog.loadout_locked():
				ui.toast("Perks are locked in mid-heist.", true)
				return
			prog.respec()
			ui.toast("All perk points refunded.")
		"wcat":
			wslot = Cosmetics.SLOTS.find(e["slot"])
			ui.sel[ui.T_WARDROBE] = Cosmetics.SLOTS.size()
		"look":
			var id: String = e["id"]
			var it := Cosmetics.item(id)
			if prog.owns_cosmetic(id):
				if prog.is_equipped(id):
					ui.toast("Already wearing it.", true)
					return
				prog.equip(id)
				ui.prog.game._play_ui("hat_on" if it["slot"] == "hat" else "wear_on")
				ui.toast("Wearing %s." % it["name"])
				return
			var why: String = prog.cosmetic_reason(id)
			if why != "" and it.get("earn", false):
				ui.toast(why, true)
				return
			if why != "":
				ui.toast("%s: %s more needed." % [why, Progression.money(int(it["price"]) - prog.personal)], true)
				return
			prog.buy_cosmetic(id)
			ui.prog.game._play_ui("purchase")
			ui.toast("Bought %s  (%s of your cut)" % [it["name"], Progression.money(-int(it["price"]))])


## WARDROBE keyboard: a category row above a grid of looks. Returns true if used.
func handle(event: InputEvent) -> bool:
	if ui.tab != ui.T_WARDROBE:
		return false
	var k := -1
	if event is InputEventKey and event.pressed:
		k = event.physical_keycode
	elif event is InputEventJoypadButton and event.pressed:
		k = {JOY_BUTTON_DPAD_UP: KEY_W, JOY_BUTTON_DPAD_DOWN: KEY_S, JOY_BUTTON_DPAD_LEFT: KEY_A,
			JOY_BUTTON_DPAD_RIGHT: KEY_D}.get(event.button_index, -1)
	if k not in [KEY_W, KEY_S, KEY_A, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		return false
	var ncat := Cosmetics.SLOTS.size()
	var nitems := entries(ui.T_WARDROBE).size() - ncat
	var cols := wcols(nitems)
	var i: int = ui.sel[ui.T_WARDROBE]
	if i < ncat:
		match k:
			KEY_A, KEY_LEFT:
				i = posmod(i - 1, ncat)
				wslot = i
			KEY_D, KEY_RIGHT:
				i = posmod(i + 1, ncat)
				wslot = i
			KEY_S, KEY_DOWN:
				i = ncat
	else:
		var j := i - ncat
		match k:
			KEY_A, KEY_LEFT:
				j = posmod(j - 1, nitems)
			KEY_D, KEY_RIGHT:
				j = posmod(j + 1, nitems)
			KEY_W, KEY_UP:
				j = j - cols if j >= cols else -1
			KEY_S, KEY_DOWN:
				j = mini(j + cols, nitems - 1)
		i = wslot if j < 0 else ncat + j
	ui.sel[ui.T_WARDROBE] = i
	ui.prog.game._play_ui("lever", -14.0, 1.6)
	return true


## Columns of the wardrobe grid for a category of n looks.
static func wcols(n: int) -> int:
	if Ui.compact:
		return 3          # a phone: three across (hideout_ui.gd scrolls the page)
	return WCOLS_DENSE if n > 3 * WCOLS else WCOLS


# ---------------------------------------------------------------- shared drawing bits

func _contract_name(i: int) -> String:
	if LevelGen.is_dealt(i):
		return "%s job" % String(LevelGen.tier_info(LevelGen.tier_of(i))["name"]).capitalize()
	var n := String(ui.prog.game.levels[i]["name"])
	return n.get_slice(". ", 1) if n.contains(". ") else n


func _row_bg(r: Rect2, on: bool, accent := Gfx.GOLD) -> void:
	if on:
		Ui.row_select(ui, r, 1.0, accent)


func _switch(c: Vector2, on: bool, col := Gfx.GOLD) -> void:
	var tog := Rect2(c - Vector2(17, 9), Vector2(34, 18))
	if on:
		Ui.glow(ui, tog, 9, Color(col, 0.3), 8.0)
	Ui.rrect(ui, tog, Color(col, 0.9) if on else Color(1, 1, 1, 0.22), 9, Color(1, 1, 1, 0.08) if on else Ui.LINE_HI, 1)
	ui.draw_circle(Vector2(tog.end.x - 9 if on else tog.position.x + 9, c.y), 6.5, Color.WHITE if on else Gfx.TEXT_DIM)


# ---------------------------------------------------------------- INTEL

func draw_intel(es: Array) -> void:
	var prog = ui.prog
	var lvl: int = ui.intel_level
	var lr := Rect2(32, TOP + 8, 540, BOTTOM - TOP - 8)
	var rx := 588.0
	var rr := Rect2(rx, TOP + 8, W - 32 - rx, BOTTOM - TOP - 8)      # what the tablet will show
	if Ui.compact:      # a phone: the tablet preview keeps 310 px; the list runs as tall as it needs
		rx = W - 32 - 310
		var lh := maxf(BOTTOM - TOP - 8, 150 + (es.size() - 1) * 74)
		lr = Rect2(32, TOP + 8, rx - 16 - 32, lh)
		rr = Rect2(rx, TOP + 8, W - 32 - rx, BOTTOM - TOP - 8)
		if W < ui.NARROW_W:     # a narrow phone (568 px): the list full width, the preview under it
			lr = Rect2(32, TOP + 8, W - 64, lh)
			rr = Rect2(32, lr.end.y + ui.C_GAP, W - 64, 300)
		ui.content_end = maxf(lr.end.y, rr.end.y)
	ui._panel(lr, "INTEL", "Per contract, used up when it pays out or busts")
	# contract picker
	var on0: bool = ui.sel[ui.tab] == 0
	var pr := Rect2(lr.position.x + 8, lr.position.y + 40, lr.size.x - 16, 62)
	ui._hits.append([pr, 0])
	Gfx.rrect(ui, pr, Color(Gfx.GOLD, 0.1) if on0 else Color(1, 1, 1, 0.035), 6, Color(Gfx.GOLD, 0.8) if on0 else Color(1, 1, 1, 0.08), 1)
	var head := "NEXT JOB AT THIS DIFFICULTY  ·  SEALED"
	var lv: Dictionary = {}       # (a dealt job's plans stay sealed until the briefing)
	if not LevelGen.is_dealt(lvl):
		lv = prog.game.levels[lvl]
		head = "TRAINING HEIST %s  ·  %s" % [String(lv["name"]).get_slice(".", 0), String(lv.get("theme", "vault")).to_upper()]
	Ui.eyebrow(ui, pr.position + Vector2(40, 22), head, Gfx.TEXT_DIM, 11)
	ui.draw_string(Gfx.heading(), pr.position + Vector2(40, 48), _contract_name(lvl), HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Gfx.TEXT)
	Ui.chevron(ui, pr.position + Vector2(20, 34), -1.0, Gfx.GOLD if on0 else Gfx.TEXT_DIM, 6.0)
	Ui.chevron(ui, Vector2(pr.end.x - 18, pr.position.y + 34), 1.0, Gfx.GOLD if on0 else Gfx.TEXT_DIM, 6.0)
	var nb: int = prog.intel_for(lvl).size()
	var nbuy := 0     # only what this contract sells (no Insider Tip on a job without secrets)
	for i in range(1, es.size()):
		if prog.intel_reason(lvl, es[i]["id"]) != "No secrets on this job":
			nbuy += 1
	Gfx.pill(ui, Vector2(pr.end.x - 96, pr.position.y + 31), "%d / %d BOUGHT" % [nb, nbuy], 11,
		Color(Gfx.GOOD, 0.14) if nb > 0 else Color(1, 1, 1, 0.06), Gfx.GOOD if nb > 0 else Gfx.TEXT_DIM, 8)
	# the intel rows: on a desktop screen a window of them that keeps the selection in view
	# (eight kinds since the rank unlocks: they ran past the panel, under its note); a phone
	# shows every row (the page scrolls)
	var y := pr.end.y + 12
	var n := es.size() - 1
	var vis := n if Ui.compact else maxi(1, int((lr.end.y - 34.0 - y + 4.0) / 74.0))
	var first := clampi(_intel_first, 0, maxi(0, n - vis))
	if ui.sel[ui.tab] >= 1:
		first = clampi(ui.sel[ui.tab] - 1 - vis + 2, 0, maxi(0, n - vis))
	_intel_first = first
	if first > 0:
		Ui.chevron_v(ui, Vector2(lr.get_center().x, y - 6), -1.0, Color(Gfx.TEXT_DIM, 0.8))
	for i in range(1 + first, 1 + mini(n, first + vis)):
		var id: String = es[i]["id"]
		var it := Progression.item(id)
		var on: bool = ui.sel[ui.tab] == i
		var row := Rect2(lr.position.x + 8, y, lr.size.x - 16, 70)
		ui._hits.append([row, i])
		_row_bg(row, on)
		var why: String = prog.intel_reason(lvl, id)
		var bought: bool = why == "Bought"
		var locked: bool = prog.lock_reason(id) != "" or why == "No secrets on this job"
		var ic := row.position + Vector2(34, 35)
		Gfx.rrect(ui, Rect2(ic - Vector2(22, 22), Vector2(44, 44)), Color(Gfx.GOLD, 0.16) if bought else Color(1, 1, 1, 0.05), 22)
		ItemIcons.draw(ui, id, ic, 26, Gfx.GOLD if bought else Color(Gfx.TEXT, 0.4 if locked else 0.95))
		# the description only for the focused row: the rest read as a clean list
		ui.draw_string(Gfx.bold(), row.position + Vector2(68, 27 if on else 40), it["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			Color(Gfx.TEXT, 0.5 if locked else 1.0))
		if on:
			ui.draw_multiline_string(Gfx.font(), row.position + Vector2(68, 45), it["desc"], HORIZONTAL_ALIGNMENT_LEFT, row.size.x - 190, 12,
				2, Color(Gfx.TEXT_DIM, 0.7 if locked else 1.0))
		var st := ""
		var col := Gfx.TEXT
		var f: Font = Gfx.heading()
		var fs := 16
		if bought:
			st = "BOUGHT"
			col = Gfx.GOOD
		elif why != "" and why != "Not enough in the Crew Fund":
			st = Ui.cap(why)
			col = Gfx.TEXT_DIM.lightened(0.1)
			f = Gfx.font()
			fs = 12
		else:
			st = Progression.money(int(it["price"]))
			col = Gfx.TEXT if why == "" else Color(Gfx.DANGER, 0.85)
		var sy := row.position.y + (31.0 if on else 41.0)     # level with the name
		ui.draw_string(f, Vector2(row.end.x - 16 - Gfx.text_w(f, st, fs), sy), st, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		if bought:
			_check(Vector2(row.end.x - 16 - Gfx.text_w(f, st, fs) - 14, sy - 5), Gfx.GOOD)
		y += 74
	ui.draw_string(Gfx.font(), Vector2(lr.position.x + 18, lr.end.y - 16),
		"Shows on every crew tablet (hold %s)." % GameSettings.inst().hint("p1_tablet"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
		Gfx.TEXT_DIM.lightened(0.1))
	if first + vis < n:     # more below: a chevron and the count, at the note's right end
		var more := "%d more" % (n - first - vis)
		var mx := lr.end.x - 18 - Gfx.text_w(Gfx.font(), more, 12)
		ui.draw_string(Gfx.font(), Vector2(mx, lr.end.y - 16), more, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM.lightened(0.1))
		Ui.chevron_v(ui, Vector2(mx - 12, lr.end.y - 20), 1.0, Color(Gfx.TEXT_DIM, 0.8))
	ui._panel(rr, "ON THE TABLET", "At the start of the job")
	var mask: int = prog.intel_mask(lvl)
	var preview := 0
	var e: Dictionary = es[ui.sel[ui.tab]]
	if e["kind"] == "intel" and not prog.intel_for(lvl).has(e["id"]):
		preview = int(Progression.INTEL_BITS[e["id"]])
	var sr := Rect2(rr.position + Vector2(16, 44), Vector2(rr.size.x - 32, rr.size.y - 106))
	if lv.is_empty():     # a dealt job: the plans are sealed until the briefing, so say so
		Gfx.rrect(ui, sr, Color(0.015, 0.018, 0.026), 6)
		var rng := RandomNumberGenerator.new()
		rng.seed = 77 + lvl
		var inner := sr.grow(-24)
		for i in 4:
			var hgt := inner.size.y * rng.randf_range(0.45, 0.95)
			Ui.rrect(ui, Rect2(inner.position.x + i * inner.size.x / 4.0 + 3, inner.end.y - hgt, inner.size.x / 4.0 - 6, hgt),
				Color(0.55, 0.75, 1.0, 0.04), 3, Color(0.55, 0.75, 1.0, 0.18), 1)
		var sc := sr.get_center() + Vector2(0, -10)
		var stw := Ui.eyebrow_w("SEALED") + 28.0
		var stamp := Rect2(sc - Vector2(stw / 2.0, 15), Vector2(stw, 30))
		Ui.rrect(ui, stamp.grow(6), Color(0.015, 0.018, 0.026, 0.94), 10)
		Ui.rrect(ui, stamp, Color(0.03, 0.05, 0.08, 0.92), 6, Color(Gfx.GOLD, 0.8), 1.5)
		Gfx.text_c(ui, Gfx.caps(), sc, "SEALED", 12, Gfx.GOLD)
		Gfx.text_c(ui, Gfx.font(), sc + Vector2(0, 38), "Intel you buy shows on the tablet once the job is dealt.", 12, Gfx.TEXT_DIM.lightened(0.1))
	else:
		_draw_schematic(sr, lv, mask, preview)
	# legend chips
	var lx := rr.position.x + 18
	var ly := rr.end.y - 34
	for pair in [["blueprint", "LAYOUT"], ["guard_schedule", "GUARDS"], ["camera_feed", "CAMERAS"], ["insider_tip", "TIP"]]:
		var bit: int = Progression.INTEL_BITS[pair[0]]
		var has := (mask & bit) != 0
		var pv := (preview & bit) != 0
		var c := Gfx.GOOD if has else (Gfx.GOLD if pv else Color(Gfx.TEXT_DIM, 0.8))
		var pw := Gfx.text_w(Gfx.bold(), pair[1], 11) + 18
		if not (has or pv):
			Ui.rrect(ui, Rect2(lx, ly - 10, pw, 20), Color(0, 0, 0, 0), 10, Ui.LINE_HI, 1)
		Gfx.pill(ui, Vector2(lx + pw / 2.0, ly), pair[1], 11, Color(c, 0.14 if has or pv else 0.05), c, 9)
		lx += pw + 8
	var tail := "PREVIEW" if preview != 0 else ""
	if tail != "":
		var pulse := 0.6 + 0.4 * sin(Gfx.now() * 4.0)
		ui.draw_string(Gfx.bold(), Vector2(rr.end.x - 18 - Gfx.text_w(Gfx.bold(), tail, 12), ly + 4), tail, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Color(Gfx.GOLD, pulse))


func _check(c: Vector2, col: Color) -> void:
	ui.draw_polyline(PackedVector2Array([c + Vector2(-4, 0), c + Vector2(-1, 3), c + Vector2(5, -4)]), col, 2.0)


## A small schematic of the contract's map with the intel that's bought (solid) or being
## looked at (pulsing gold). Without the Blueprint only the way in is known.
func _draw_schematic(r: Rect2, lv: Dictionary, mask: int, preview: int) -> void:
	var rows: Array = lv.get("map", [])
	if rows.is_empty():
		return
	var mh := rows.size()
	var mw := String(rows[0]).length()
	var k := minf(r.size.x / mw, r.size.y / mh)
	var o := r.position + (r.size - Vector2(mw, mh) * k) / 2.0
	var pulse := 0.55 + 0.45 * sin(Gfx.now() * 4.0)
	var all := mask | preview
	var bp_a := 1.0 if mask & Fog.I_BLUEPRINT else (pulse if preview & Fog.I_BLUEPRINT else 0.0)
	var spawn := Vector2i(1, 1)
	for y in mh:
		var row := String(rows[y])
		var x1 := row.find("1")
		if x1 >= 0:
			spawn = Vector2i(x1, y)
	Gfx.rrect(ui, Rect2(o - Vector2(6, 6), Vector2(mw, mh) * k + Vector2(12, 12)), Color(0.015, 0.018, 0.026), 6)
	var legend: Dictionary = lv.get("legend", {})
	var secrets: Array = []
	for y in mh:
		var row := String(rows[y])
		for x in mw:
			var ch := row[x] if x < row.length() else "#"
			var cr := Rect2(o + Vector2(x, y) * k, Vector2(k, k))
			var near := Vector2(x, y).distance_to(Vector2(spawn)) <= 4.5
			var a := maxf(bp_a, 1.0 if near else 0.0)
			if legend.has(ch) and legend[ch] is Dictionary and bool(legend[ch].get("secret", false)):
				secrets.append(Vector2i(x, y))
				ch = "#"
			if a <= 0.0:
				continue
			var col := Color(0.2, 0.225, 0.3) if ch == "#" else (Color(0.03, 0.05, 0.08) if ch == "~" else Color(0.12, 0.13, 0.17))
			ui.draw_rect(cr, Color(col, a))
			if ch == "#" and y + 1 < mh and String(rows[y + 1])[x] != "#":
				ui.draw_rect(Rect2(cr.position + Vector2(0, k - maxf(1.0, k * 0.2)), Vector2(k, maxf(1.0, k * 0.2))), Color(0.34, 0.38, 0.5, a))
			if ch == "X":
				ui.draw_rect(cr.grow(-1), Color(Gfx.GOOD, 0.55 * a))
	# fog hatching where nothing is known
	if bp_a < 1.0:
		var fa := 1.0 - bp_a
		Gfx.text_c(ui, Gfx.heading(), r.get_center() + Vector2(0, 8), "Unscouted", 20, Color(Gfx.TEXT_DIM, 0.55 * fa))
		Gfx.text_c(ui, Gfx.font(), r.get_center() + Vector2(0, 30), "Buy the Blueprint to see the layout", 12, Color(Gfx.TEXT_DIM, 0.75 * fa))
	var c := func(p) -> Vector2: return o + (Vector2(p[0], p[1]) + Vector2(0.5, 0.5)) * k
	# the crew comes in here
	Gfx.player_shape(ui, "A", c.call([spawn.x, spawn.y]), maxf(3.0, k * 0.35), Gfx.PLAYER["A"])
	if all & Fog.I_GUARDS:
		var ga := 1.0 if mask & Fog.I_GUARDS else pulse
		for gd in lv.get("guards", []):
			var pts: Array = gd["path"] if gd.has("path") else [gd["post"]]      # (a standing guard has a post)
			for i in range(1, pts.size()):
				_dash(c.call(pts[i - 1]), c.call(pts[i]), Color(1.0, 0.42, 0.36, 0.85 * ga), maxf(1.5, k * 0.12))
			for p in pts:
				ui.draw_circle(c.call(p), maxf(1.5, k * 0.14), Color(1.0, 0.42, 0.36, ga))
			if not pts.is_empty():
				ui.draw_circle(c.call(pts[0]), maxf(3.0, k * 0.36), Color(0.2, 0.24, 0.42, ga))
				ui.draw_arc(c.call(pts[0]), maxf(3.0, k * 0.36), 0, TAU, 16, Color(1.0, 0.42, 0.36, ga), 1.5)
	if all & Fog.I_CAMS:
		var ca := 1.0 if mask & Fog.I_CAMS else pulse
		for cd in lv.get("cameras", []):
			var p: Vector2 = c.call(cd["cell"])
			var a0 := deg_to_rad(float(cd["from"]))
			var a1 := deg_to_rad(float(cd["to"]))
			var rng := float(cd.get("range", 6.0)) * k
			var pts := PackedVector2Array([p])
			for i in 13:
				pts.append(p + Vector2.from_angle(lerpf(a0, a1, i / 12.0)) * rng)
			ui.draw_colored_polygon(pts, Color(1, 0.88, 0.3, 0.12 * ca))
			ui.draw_polyline(pts + PackedVector2Array([p]), Color(1, 0.88, 0.3, 0.45 * ca), 1.0)
			ui.draw_circle(p, maxf(2.5, k * 0.3), Color(0.85, 0.87, 0.92, ca))
	if all & Fog.I_TIP and not secrets.is_empty():
		var ta := 1.0 if mask & Fog.I_TIP else pulse
		secrets.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
		var p: Vector2 = c.call([secrets[0].x, secrets[0].y])
		ui.draw_circle(p, k * 0.9, Color(Gfx.GOLD, 0.2 * ta))
		ui.draw_arc(p, k * 0.9 + 2.0 * pulse, 0, TAU, 24, Color(Gfx.GOLD, 0.9 * ta), 2.0)
		Gfx.text_c(ui, Gfx.bold(), p + Vector2(0, 4), "?", int(maxf(10.0, k * 0.9)), Color(Gfx.GOLD, ta))


func _dash(a: Vector2, b: Vector2, col: Color, w: float) -> void:
	var len := a.distance_to(b)
	if len < 1.0:
		return
	var dir := (b - a) / len
	var d := 0.0
	while d < len:
		ui.draw_line(a + dir * d, a + dir * minf(d + 4.0, len), col, w)
		d += 7.0


# ---------------------------------------------------------------- CREW

func draw_crew(es: Array) -> void:
	var prog = ui.prog
	var strip := Rect2(32, TOP + 8, W - 64, 66)
	ui._panel(strip)
	var sx := strip.position.x + 18
	var pts: int = prog.perk_points()
	var spent: int = prog.perk_spent()
	Ui.eyebrow(ui, Vector2(sx, strip.position.y + 24), "PERK POINTS", Gfx.TEXT_DIM)
	# one quantity: the free points, big; spent / total beside them (a bar, so 50 points still fit)
	var big := "%d free" % (pts - spent)
	ui.draw_string(Gfx.heading(), Vector2(sx, strip.position.y + 52), big, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Gfx.GOLD)
	var bx := sx + Gfx.text_w(Gfx.heading(), big, 24) + 14
	ui.draw_string(Gfx.font(), Vector2(bx, strip.position.y + 38), "%d / %d spent" % [spent, pts], HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
		Gfx.TEXT_DIM.lightened(0.1))
	if pts <= 12:
		for i in pts:
			Ui.rrect(ui, Rect2(bx + i * 14, strip.position.y + 45, 10, 6), Gfx.GOLD if i < spent else Color(Gfx.GOLD, 0.25), 2)
	else:
		Ui.meter(ui, Rect2(bx, strip.position.y + 46, 160, 4), float(spent) / maxf(pts, 1), Gfx.GOLD, Color(Gfx.GOLD, 0.2), true)
	var blx := bx + 200.0     # clear of the pips / bar, S6 before the blurb
	var blurb := "One point per Crew rank. Switch freely between heists."
	if Ui.compact:
		blx = bx + maxf(minf(pts, 12) * 14.0 if pts <= 12 else 160.0,
			Gfx.text_w(Gfx.font(), "%d / %d spent" % [spent, pts], 12)) + 24.0
		blurb = Ui.fit(Gfx.font(), blurb, 13, strip.end.x - 170 - blx)
	ui.draw_multiline_string(Gfx.font(), Vector2(blx, strip.position.y + (32 if Ui.compact else 40)), blurb,
		HORIZONTAL_ALIGNMENT_LEFT, strip.end.x - 170 - blx, 13, 2, Gfx.TEXT_DIM)
	var ri := es.size() - 1
	var rb := Rect2(strip.end.x - 150, strip.position.y + 13, 136, 40)
	ui._hits.append([rb, ri])
	var on_r: bool = ui.sel[ui.tab] == ri
	Gfx.rrect(ui, rb, Color(Gfx.GOLD, 0.16) if on_r else Color(1, 1, 1, 0.04), 5, Color(Gfx.GOLD, 0.9) if on_r else Color(1, 1, 1, 0.1), 1)
	Gfx.text_c(ui, Gfx.bold(), rb.get_center(), "Respec · free", 13, Gfx.TEXT if spent > 0 else Color(Gfx.TEXT_DIM, 0.7))
	# the perk cards, 2 x 2
	var gap := Ui.S4
	var gy := strip.end.y + Ui.S4
	var ch := minf(128.0, (BOTTOM - 26.0 - gy - gap) / 2.0)     # the note line keeps its own row under them
	if Ui.compact:      # a phone: every card at full height, the page scrolls
		gap = ui.C_GAP
		gy = strip.end.y + gap
		ch = 140.0
		ui.content_end = gy + ceili((es.size() - 1) / 2.0) * (ch + gap) + 20.0
	var cw := (W - 64 - gap) / 2.0
	for i in es.size() - 1:
		var id: String = es[i]["id"]
		var it := Progression.item(id)
		var r := Rect2(32 + (i % 2) * (cw + gap), gy + (i / 2) * (ch + gap), cw, ch)
		ui._hits.append([r, i])
		var on: bool = ui.sel[ui.tab] == i
		var has: bool = prog.perks.has(id)
		var lock: String = prog.lock_reason(id)
		var why: String = prog.perk_reason(id)
		r = ui.card(r, on, Gfx.GOLD, ["perk", i], false, has)
		var ic := r.position + Vector2(52, r.size.y / 2.0)
		Gfx.rrect(ui, Rect2(ic - Vector2(34, 34), Vector2(68, 68)), Color(Gfx.GOLD, 0.16 if has else 0.05), 34)
		if has:
			ui.draw_arc(ic, 36, 0, TAU, 40, Color(Gfx.GOLD, 0.6), 1.5)
		ItemIcons.draw(ui, id, ic, 40, Gfx.GOLD if has else Color(Gfx.TEXT, 0.4 if lock != "" else 0.9))
		var x := r.position.x + 108
		ui.draw_string(Gfx.heading(), Vector2(x, r.position.y + 34), String(it["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 19,
			Color(Gfx.TEXT, 0.6 if lock != "" else 1.0))
		var cost := int(it["price"])
		for p in cost:
			Ui.rrect(ui, Rect2(x + p * 14, r.position.y + 46, 10, 6), Gfx.GOLD if has else Color(Gfx.GOLD, 0.55), 2)
		Ui.eyebrow(ui, Vector2(x + cost * 14 + 6, r.position.y + 53), "%d POINT%s" % [cost, "" if cost == 1 else "S"], Gfx.TEXT_DIM, 11)
		ui.draw_multiline_string(Gfx.font(), Vector2(x, r.position.y + 78), String(it["desc"]).replace("->", "→"), HORIZONTAL_ALIGNMENT_LEFT,
			r.size.x - 130, 13, 3, Color(Gfx.TEXT, 0.6) if lock != "" else Gfx.TEXT_DIM.lightened(0.05))
		var sc := Vector2(r.end.x - 40, r.position.y + 34)
		if lock != "":
			ui._lock_glyph(sc, 9, Color(Gfx.TEXT_DIM, 0.7))
			var lt := lock.replace("Crew Rank", "Crew rank")
			ui.draw_string(Gfx.font(), Vector2(sc.x - 16 - Gfx.text_w(Gfx.font(), lt, 12), r.position.y + 38), lt,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM.lightened(0.1))
		else:
			_switch(sc, has)
			if not has and why != "":
				var lt := Ui.cap(why)
				ui.draw_string(Gfx.font(), Vector2(sc.x - 26 - Gfx.text_w(Gfx.font(), lt, 12), sc.y + 4), lt, HORIZONTAL_ALIGNMENT_LEFT, -1,
					12, Gfx.DANGER.lightened(0.2))
	if prog.loadout_locked():
		ui.draw_string(Gfx.font(), Vector2(32, (ui.content_end if Ui.compact else BOTTOM) - 4), "Locked mid-heist: change perks between heists.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Color(Gfx.TEXT_DIM, 0.75))


# ---------------------------------------------------------------- WARDROBE

## The look the preview wears: your outfit with the selected item tried on.
func _try_on() -> Dictionary:
	var o: Dictionary = ui.prog.outfit.duplicate()
	var es := entries(ui.T_WARDROBE)
	var i: int = clampi(ui.sel[ui.T_WARDROBE], 0, es.size() - 1)
	if es[i]["kind"] == "look":
		var it := Cosmetics.item(es[i]["id"])
		o[it["slot"]] = it["id"]
	return o


func draw_wardrobe(es: Array) -> void:
	var prog = ui.prog
	var me: String = prog.my_seat()
	var pcol: Color = Gfx.PLAYER[me]
	# preview panel
	_ensure_preview()
	var pv := PREVIEW
	var vr := VIEW
	if Ui.compact:
		# a phone: the lounge stays put on the left (the looks scroll past it), sized to the
		# visible content area, the figure at its own aspect over a one-row outfit strip
		var top: float = TOP + 8.0 + ui.scroll
		var ph: float = ui.H - ui.C_TOP - 20.0
		var vh := ph - 30.0 - 64.0
		var vw := vh * VIEW.size.x / VIEW.size.y
		pv = Rect2(16, top, vw + 16, ph)
		vr = Rect2(24, top + 30.0, vw, vh)
	Ui.panel(ui, pv, 1, 1.0, Color(0, 0, 0, 0), Ui.R_LG)
	# warm lamp glow behind the figure
	var gc := pv.get_center() + Vector2(0, -20)
	for i in 6:
		Gfx.ellipse(ui, gc, Vector2(160, 150) * (1.0 - i * 0.13), Color(Gfx.GOLD, 0.016))
	ui.draw_texture_rect(_vp.get_texture(), vr, false)
	if not Ui.compact:      # (a phone: no room beside the player chip)
		Ui.eyebrow(ui, pv.position + Vector2(18, 26), "THE LOUNGE", Gfx.TEXT_DIM)
		ui.draw_string(Gfx.font(), pv.position + Vector2(18 + Ui.eyebrow_w("THE LOUNGE") + 12, 26), "Your crew sees it too",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT_DIM, 0.75))
	var tried := _try_on()
	var trying := Cosmetics.sanitize(tried) != Cosmetics.sanitize(prog.outfit)
	var pl := "Trying on" if trying and Ui.compact else "%s (you)" % Ui.fit(Gfx.bold(), Net.label(prog.game, me), 12, 150.0) if prog.game.net.active else "Your look"
	var plw := Gfx.text_w(Gfx.bold(), pl, 12)
	ui.draw_string(Gfx.bold(), Vector2(pv.end.x - 18 - plw, pv.position.y + 26), pl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, pcol)
	Ui.crew_chip(ui, Vector2(pv.end.x - 18 - plw - 16, pv.position.y + 22), me, 18.0)
	if trying and not Ui.compact:
		var pulse := 0.9 + 0.1 * sin(Gfx.now() * 4.0)
		Gfx.pill(ui, Vector2(pv.get_center().x, pv.position.y + 54), "TRYING ON", 12, Color(Gfx.GOLD, 0.22), Color(Gfx.GOLD.lightened(0.25), pulse), 8)
	# the outfit: one swatch per slot along the bottom of the preview
	var by := pv.end.y - 90
	var sw_y := 46.0          # the swatch row under the OUTFIT line (a phone: no eyebrow, one short row)
	if Ui.compact:
		by = pv.end.y - 64
		sw_y = 32.0
	ui.draw_rect(Rect2(pv.position.x + 16, by, pv.size.x - 32, 1), Color(1, 1, 1, 0.07))
	if not Ui.compact:
		Ui.eyebrow(ui, Vector2(pv.position.x + 18, by + 20), "OUTFIT", Gfx.TEXT_DIM, 11)
	var step := (pv.size.x - 32) / Cosmetics.SLOTS.size()
	var short := {"hat": "HAT", "mask": "FACE", "color": "COLOUR", "body": "OUTFIT", "mitt": "PAWS", "back": "BACK", "trail": "TRAIL"}
	var clean := Cosmetics.sanitize(tried)
	for i in Cosmetics.SLOTS.size():
		var s: String = Cosmetics.SLOTS[i]
		var it := Cosmetics.item(clean[s])
		var c := Vector2(pv.position.x + 16 + step * (i + 0.5), by + sw_y)
		var changed: bool = clean[s] != Cosmetics.sanitize(prog.outfit)[s]
		if changed:
			ui.draw_arc(c, 16, 0, TAU, 28, Color(Gfx.GOLD, 0.9), 1.5)
		_swatch(c, 12, it, pcol)
		if step < 52.0:
			continue      # (a narrow lounge, a phone: the swatches alone; the pills above name the slots)
		Gfx.text_c(ui, Gfx.font(), c + Vector2(0, 32), Ui.cap(String(short[s]).to_lower()), 11, Gfx.GOLD if changed else Color(Gfx.TEXT_DIM, 0.95))
	# category row
	var rx := pv.end.x + 16
	var rw := W - 32 - rx
	var x := rx
	var ncat := Cosmetics.SLOTS.size()
	for i in ncat:
		var s: String = Cosmetics.SLOTS[i]
		var label: String = Cosmetics.SLOT_NAMES[s]
		var w := Gfx.text_w(Gfx.bold(), label, 11) + (16 if Ui.compact else 26)
		var r := Rect2(x, TOP + 10, w, 30)
		ui._hits.append([r.grow_individual(4, 7, 4, 7) if Ui.compact else r, i])     # (a phone: 44 px to tap)
		var cur := i == wslot
		var on: bool = ui.sel[ui.tab] == i
		Gfx.rrect(ui, r, Color(Gfx.GOLD, 0.9) if cur else Color(1, 1, 1, 0.05), 15, Color(1, 1, 1, 0.08), 1.0)
		if on:     # focus sits outside the fill, so "current" and "focused" never look alike
			Gfx.rrect(ui, r.grow(3), Color(0, 0, 0, 0), 18, Gfx.GOLD.lightened(0.25), 2.0)
		Gfx.text_c(ui, Gfx.bold(), r.get_center() + Vector2(0, 1), label, 11, Color(0.05, 0.05, 0.06) if cur else Gfx.TEXT_DIM.lightened(0.1))
		x += w + (5 if Ui.compact else 8)
	# owned count for the category
	var slot: String = Cosmetics.SLOTS[wslot]
	var items := Cosmetics.items_in(slot)
	var own := items.filter(func(it): return prog.owns_cosmetic(it["id"])).size()
	var oc := "%d / %d OWNED" % [own, items.size()]
	if not Ui.compact:      # (a phone: in the detail panel, the pills fill the row)
		Ui.eyebrow(ui, Vector2(W - 32 - Ui.eyebrow_w(oc, 11), TOP + 29), oc, Gfx.TEXT_DIM, 11)
	# the grid of looks
	var cols := wcols(items.size())
	var dense := cols > WCOLS
	if Ui.compact:
		cols = 3      # a phone: three across, names in full; the page scrolls past the lounge
	var gap := 10.0 if dense else 14.0     # ~24 px at 1080p
	var cw := (rw - gap * (cols - 1)) / cols
	var ch := 70.0 if dense else 92.0
	if not Ui.compact and not items.is_empty():
		_icons.want(items[0]["slot"], items, pcol)
	var tight := dense and items.size() > 4 * cols      # a fifth row (the hats): shorter cards
	if tight:
		ch = 53.0
		gap = 8.0
	var gy := TOP + 52
	var sw_c := Vector2(24, 21) if tight else Vector2(24, 27) if dense else Vector2(30, 34)     # the swatch
	var sw_r := 11.0 if tight else 13.0 if dense else 17.0
	var tx := 44.0 if dense else 56.0
	var sy := ch - (9.0 if tight else 11.0 if dense else 12.0)                    # the status line's baseline
	for j in items.size():
		var it: Dictionary = items[j]
		var id: String = it["id"]
		var idx := ncat + j
		var r := Rect2(rx + (j % cols) * (cw + gap), gy + (j / cols) * (ch + gap), cw, ch)
		ui._hits.append([r, idx])
		var on: bool = ui.sel[ui.tab] == idx
		var owned: bool = prog.owns_cosmetic(id)
		var worn: bool = prog.is_equipped(id)
		var trophy: bool = it.get("trophy", "") != ""
		r = ui.card(r, on, Gfx.GOLD, ["look", idx], false, false)     # (worn: the WEARING pill says it)
		var big := minf(ch - 10.0, tx - 9.0)      # the thing itself, worn; a swatch until it is drawn (and on a phone)
		var box := Rect2(r.position + Vector2(5.0, (ch - big) / 2.0), Vector2(big, big))
		var pic: bool = not Ui.compact and not it["kind"] in ["none"] and _icons.draw(ui, box, it["slot"], id)
		if not pic:
			_swatch(r.position + sw_c, sw_r, it, pcol)
		if trophy and not owned:     # a trophy hat not earned yet: a padlock over its swatch
			if pic:
				ui.draw_circle(box.end - Vector2(7, 9), 9.0, Color(Ui.INK_1, 0.9))
				Ui.lock(ui, box.end - Vector2(7, 8), 5.5, Color(1, 1, 1, 0.92))
			else:
				ui.draw_circle(r.position + sw_c, sw_r + 1.0, Color(Ui.INK_1, 0.55))
				Ui.lock(ui, r.position + sw_c + Vector2(0, 1), sw_r * 0.75, Color(1, 1, 1, 0.92))
		var name: String = it["name"]
		# name only (the tab already says what kind of look it is); a long one wraps, never below 12 px
		var nw := cw - tx - (6.0 if dense else 10.0)
		var two: bool = Gfx.text_w(Gfx.bold(), name, 13) > nw
		if two and not name.contains(" ") and Gfx.text_w(Gfx.bold(), name, 12) <= nw:
			two = false          # one long word ("Headphones"): a size down on one line, never split mid-word
		var fs := 13 if Gfx.text_w(Gfx.bold(), name, 13) <= nw or two else 12
		var ny := (16.0 if two else 25.0) if tight else (24.0 if two else 31.0) if dense else (32.0 if two else 39.0)
		ui.draw_multiline_string(Gfx.bold(), r.position + Vector2(tx, ny), name, HORIZONTAL_ALIGNMENT_LEFT, nw,
			fs if not two else 12, 2, Gfx.TEXT if owned or not trophy else Gfx.TEXT_DIM.lightened(0.15))
		var st := ""
		var col := Gfx.TEXT
		if worn:
			Gfx.pill(ui, r.position + Vector2(r.size.x / 2.0 if not pic else tx + (r.size.x - tx) / 2.0, sy - 4.0), "WEARING", 11, Color(Gfx.GOLD, 0.9), Color(0.06, 0.05, 0.03), 9)
		elif owned:
			st = "Owned"
			col = Gfx.GOOD
		elif trophy:
			st = "Trophy"            # the trophy shelf (trophies.gd): the detail line says which
			col = Gfx.GOLD
		elif it.get("earn", false):
			st = "Earn it"           # game modes (modes.gd): never sold
			col = Gfx.GOLD
		else:
			st = Progression.money(int(it["price"]))
			col = Gfx.GHOST_TINT if int(it["price"]) <= prog.personal else Color(Gfx.DANGER, 0.85)
		if st != "":
			Gfx.text_c(ui, Gfx.heading(), r.position + Vector2(r.size.x / 2.0, sy), st, 13 if not dense else 12, col)     # one size for every state
	# detail of what's selected
	var dr := Rect2(rx, BOTTOM - 74, rw, 74)
	if Ui.compact:
		dr.position.y = gy + ceili(float(items.size()) / cols) * (ch + gap) + 2.0
		ui.content_end = maxf(dr.end.y, pv.end.y - ui.scroll)
	ui._panel(dr)
	if Ui.compact:
		Ui.eyebrow(ui, Vector2(dr.end.x - 18 - Ui.eyebrow_w(oc, 11), dr.end.y - 12.0), oc, Gfx.TEXT_DIM, 11)
	var e: Dictionary = es[clampi(ui.sel[ui.tab], 0, es.size() - 1)]
	if e["kind"] == "look":
		var it := Cosmetics.item(e["id"])
		ui.draw_string(Gfx.heading(), dr.position + Vector2(18, 28), String(it["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Gfx.TEXT)
		ui.draw_string(Gfx.font(), dr.position + Vector2(18, 50), it["desc"], HORIZONTAL_ALIGNMENT_LEFT, dr.size.x - 220, 12, Gfx.TEXT_DIM)
		var act := ""
		var acol := Gfx.TEXT
		if prog.is_equipped(e["id"]):
			act = "Wearing"
			acol = Gfx.GOLD
		elif prog.owns_cosmetic(e["id"]):
			act = "Owned"
			acol = Gfx.GOOD
		elif it.get("trophy", "") != "":
			act = "Locked"
			acol = Gfx.GOLD
		elif it.get("earn", false):
			act = Ui.cap(prog.cosmetic_reason(e["id"]))
			acol = Gfx.GOLD
		elif int(it["price"]) <= prog.personal:
			act = Progression.money(int(it["price"]))
			acol = Gfx.GHOST_TINT
		else:
			act = "Need %s more" % Progression.money(int(it["price"]) - prog.personal)
			acol = Gfx.DANGER.lightened(0.2)
		var aw := Gfx.text_w(Gfx.heading(), act, 15)
		ui.draw_string(Gfx.heading(), Vector2(dr.end.x - 18 - aw, dr.position.y + 30), act,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, acol)
		if act == "Locked":
			Ui.lock(ui, Vector2(dr.end.x - 30 - aw, dr.position.y + 25), 8.0, acol)
		var note := "Paid from your cut: every round of the Rush adds to it" if not prog.owns_cosmetic(e["id"]) else ""
		if it.get("trophy", "") != "":
			note = "From the trophy shelf" if prog.owns_cosmetic(e["id"]) else \
				"Unlock: " + Trophies.how(it["trophy"])
		elif it.get("earn", false):
			note = "Earned in the game modes"
		ui.draw_string(Gfx.font(), Vector2(dr.end.x - 18 - Gfx.text_w(Gfx.font(), note, 12), dr.position.y + 50),
			note, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM.lightened(0.05))
	else:
		ui.draw_string(Gfx.heading(), dr.position + Vector2(18, 28), Ui.cap(String(Cosmetics.SLOT_NAMES[slot]).to_lower()), HORIZONTAL_ALIGNMENT_LEFT, -1,
			16, Gfx.TEXT)
		ui.draw_string(Gfx.font(), dr.position + Vector2(18, 50),
			"Browse %s. Your crew sees your look online." % String(Cosmetics.SLOT_NAMES[slot]).to_lower(),
			HORIZONTAL_ALIGNMENT_LEFT, dr.size.x - 36, 12, Gfx.TEXT_DIM)


## A round colour swatch for a look (patterns drawn in, crew colour where it's yours).
func _swatch(c: Vector2, r: float, it: Dictionary, pcol: Color) -> void:
	var col: Color = it.get("col", Color(0, 0, 0, 0))
	var col2: Color = it.get("col2", Color(0, 0, 0, 0))
	var kind: String = it["kind"]
	ui.draw_circle(c + Vector2(0, 1.5), r + 1.5, Color(0, 0, 0, 0.35))
	match it["slot"]:
		"color":
			if kind == "any":      # a slice of everything
				var cols := [Color(0.93, 0.27, 0.27), Color(0.96, 0.8, 0.22), Color(0.2, 0.66, 0.38), Color(0.25, 0.5, 0.95), Color(0.58, 0.38, 0.93), Color(0.98, 0.5, 0.74)]
				for i in 6:
					var pts := PackedVector2Array([c])
					for k in 7:
						pts.append(c + Vector2.from_angle((i + k / 6.0) * TAU / 6.0) * r)
					ui.draw_colored_polygon(pts, cols[i])
			else:
				ui.draw_circle(c, r, col)
		"body" when it.get("own", false):
			ui.draw_circle(c, r, col)
			ui.draw_arc(c, r * 0.52, 0, TAU, 24, col2, maxf(2.5, r * 0.34))
		"body":
			ui.draw_circle(c, r, pcol)
			var cream := Color(0.96, 0.94, 0.88)
			match kind:
				"stripes", "pinstripe":
					var n := 3 if kind == "stripes" else 6
					var sw := r * 2.0 / (n * 2.0)
					for i in n:
						var yy := -r + sw * (i * 2 + 0.5)
						var hw := sqrt(maxf(r * r - pow(yy + sw * 0.5, 2.0), 0.0))
						ui.draw_rect(Rect2(c + Vector2(-hw, yy), Vector2(hw * 2.0, sw)), cream)
				"dots":
					for p in [Vector2(-0.45, -0.4), Vector2(0.35, -0.45), Vector2(0.0, 0.1), Vector2(-0.5, 0.45), Vector2(0.5, 0.4)]:
						ui.draw_circle(c + p * r, r * 0.17, cream)
				"camo":
					Gfx.ellipse(ui, c + Vector2(-0.3, -0.3) * r, Vector2(0.45, 0.3) * r, pcol.darkened(0.42))
					Gfx.ellipse(ui, c + Vector2(0.35, 0.3) * r, Vector2(0.4, 0.32) * r, pcol.darkened(0.42))
					Gfx.ellipse(ui, c + Vector2(0.3, -0.35) * r, Vector2(0.25, 0.2) * r, pcol.lerp(cream, 0.35))
					Gfx.ellipse(ui, c + Vector2(-0.35, 0.4) * r, Vector2(0.28, 0.18) * r, pcol.lerp(cream, 0.35))
				"solid":
					Gfx.ellipse(ui, c + Vector2(-0.3, -0.35) * r, Vector2(0.3, 0.2) * r, Color(1, 1, 1, 0.35))
		"trail":
			for i in 4:
				ui.draw_circle(c, r * (1.0 - i * 0.18), Color(col, 0.25 + i * 0.18))
			ui.draw_arc(c, r, 0, TAU, 28, col, 1.5)
		"back":
			if kind == "none":
				ui.draw_arc(c, r, 0, TAU, 28, Color(Gfx.TEXT_DIM, 0.5), 1.5)
				ui.draw_line(c + Vector2(-r, r) * 0.6, c + Vector2(r, -r) * 0.6, Color(Gfx.TEXT_DIM, 0.5), 1.5)
			else:
				ui.draw_circle(c, r, col)
				ui.draw_arc(c, r * 0.62, 0, TAU, 24, col2, maxf(2.0, r * 0.18))
		_:
			var main := pcol.darkened(0.2) if col.a <= 0.0 else col
			ui.draw_circle(c, r, main)
			if col2.a > 0.0:
				ui.draw_arc(c, r - maxf(1.5, r * 0.13), 0, TAU, 28, col2, maxf(2.0, r * 0.26))
			elif it["slot"] == "hat":
				ui.draw_arc(c, r - maxf(1.5, r * 0.13), 0, TAU, 28, Color(0.96, 0.94, 0.88), maxf(2.0, r * 0.26))
	ui.draw_circle(c + Vector2(-r * 0.35, -r * 0.4), r * 0.18, Color(1, 1, 1, 0.3))
	ui.draw_arc(c, r + 0.5, 0, TAU, 28, Color(1, 1, 1, 0.16 if col.get_luminance() > 0.25 or col.a <= 0.0 else 0.5), 1.0 if col.get_luminance() > 0.25 or col.a <= 0.0 else 1.5)


# ---------------------------------------------------------------- 3D preview

func _ensure_preview() -> void:
	if _vp != null:
		return
	_icons = LookIcons.new()
	add_child(_icons)
	_vp = SubViewport.new()
	_vp.size = Vector2i(VIEW.size * PREVIEW_SS)
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_stage = Node3D.new()
	_vp.add_child(_stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.62)
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_stage.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.75, 0.55, 0)
	key.light_energy = 1.35
	key.light_color = Color(1.0, 0.93, 0.82)
	key.shadow_enabled = true
	_stage.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(-0.35, PI - 0.5, 0)
	rim.light_energy = 0.9
	rim.light_color = Color(0.65, 0.78, 1.0)
	_stage.add_child(rim)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-1.4, 1.2, 2.0)
	fill.light_energy = 0.5
	fill.omni_range = 6.0
	_stage.add_child(fill)
	# a round plinth with an amber edge light: the designer-toy display stand
	var plinth := Cute.satin(Color(0.13, 0.12, 0.14), 0.35, Color.WHITE, 0.0, 0.0, 0.02, 0.2, 0.6)
	Cute._mi(Cute.cyl(0.66, 0.14), plinth, _stage, Vector3(0, -0.07, 0))
	Cute._mi(Cute.cyl(0.6, 0.012), Cute.satin(Color(0.2, 0.19, 0.21), 0.25, Color.WHITE, 0.0, 0.0, 0.02, 0.2, 0.7), _stage,
		Vector3(0, 0.001, 0))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.655
	ring.outer_radius = 0.682
	ring.rings = 96
	ring.ring_segments = 8
	Cute._mi(ring, Heist3D.glow_mat(Gfx.GOLD.darkened(0.25), 0.6), _stage, Vector3(0, -0.012, 0))     # softer than the gold focus accent
	var cam := Camera3D.new()
	cam.fov = 24.0
	cam.position = Vector3(0, 1.38, 4.45)
	_stage.add_child(cam)
	cam.look_at(Vector3(0, 0.56, 0))


func _rebuild(look_outfit: Dictionary, col: Color, ghost: bool) -> void:
	var key := "%s|%s|%s" % [str(Cosmetics.sanitize(look_outfit)), col.to_html(), ghost]
	if key == _fig_key:
		return
	_fig_key = key
	for d in [_fig, _ghost]:
		if not d.is_empty():
			d["root"].queue_free()
	_ghost = {}
	var look := Cosmetics.outfit_look(look_outfit)
	_fig = Cute.thief(col, false, look)
	_fig["seed"] = 0.4
	_stage.add_child(_fig["root"])
	if ghost:
		_ghost = Cute.thief(col, true, look)
		_ghost["seed"] = 1.7
		_ghost["root"].position = Vector3(0.72, 0.0, -0.75)
		_ghost["root"].scale = Vector3.ONE * 0.78
		_stage.add_child(_ghost["root"])
		_fig["root"].position = Vector3(-0.18, 0, 0.1)


func _process(delta: float) -> void:
	var show: bool = ui != null and ui.visible and ui.tab == ui.T_WARDROBE
	if _vp == null:
		return
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if show else SubViewport.UPDATE_DISABLED
	if not show:
		return
	_t += delta
	var es := entries(ui.T_WARDROBE)
	var e: Dictionary = es[clampi(ui.sel[ui.T_WARDROBE], 0, es.size() - 1)]
	var trail: bool = Cosmetics.SLOTS[wslot] == "trail" or (e["kind"] == "look" and Cosmetics.item(e["id"])["slot"] == "trail")
	_rebuild(_try_on(), Gfx.PLAYER[ui.prog.my_seat()], trail)
	# it turns to show what you are picking: the face, or the back; swaying a little
	var want := PI + 0.5 * sin(_t * 0.6)
	if Cosmetics.SLOTS[wslot] in ["back", "trail"]:
		want = TAU + 0.35 + 0.55 * sin(_t * 0.6)
	_yaw = lerp_angle(_yaw, want, 1.0 - exp(-7.0 * delta))
	var yaw := _yaw if is_nan(preview_yaw) else preview_yaw
	for d in [_fig, _ghost]:
		if d.is_empty():
			continue
		d["root"].rotation.y = yaw
		Cute.animate_thief(d, delta, _t if is_nan(preview_yaw) else 1.0, false, false, false)
