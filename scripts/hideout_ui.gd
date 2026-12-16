extends Control
## The hideout between heists, as a tabbed menu (docs/PROGRESSION.md 2):
##   CONTRACTS (pick a heist, Heat)  INTEL (per-contract tablet intel, Crew Fund)
##   ARMORY (buy gadgets, build loadouts)  WORKSHOP (tools)  ECHO LAB (echo-tech)
##   CREW (your perks: one point per Crew Rank)  WARDROBE (your look, Personal Cut)
##   FENCE (sell, the Cleaner, recent jobs)
## Keyboard: Q / E tabs, W A S D move, ENTER use, ESC back. Mouse: hover + click.
## Drawn in code with the same look as the HUD (gfx.gd).

const W := 1152.0
const H := 648.0
const TABS := ["CONTRACTS", "INTEL", "ARMORY", "WORKSHOP", "ECHO LAB", "CREW", "WARDROBE", "FENCE"]
const T_CONTRACTS := 0
const T_INTEL := 1
const T_ARMORY := 2
const T_WORKSHOP := 3
const T_LAB := 4
const T_CREW := 5
const T_WARDROBE := 6
const T_FENCE := 7
const Lounge := preload("res://scripts/hideout_lounge.gd")
const TOP := 132.0            # content area
const BOTTOM := 598.0

var prog                       # Progression
var tab := 0
var sel := [0, 0, 0, 0, 0, 0, 0, 0]
var intel_level := 0           # INTEL: which contract the intel is for
var lounge                     # INTEL / CREW / WARDROBE drawing + the wardrobe's 3D preview (hideout_lounge.gd)
var seat := 0                  # Armory: whose loadout
var _t0 := 0.0
var _toast := ""
var _toast_t := -10.0
var _toast_bad := false
var _hits: Array = []          # [Rect2, entry index] from the last draw (mouse)
var _tab_hits: Array = []
var _code_at_open := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	lounge = Lounge.new()
	lounge.ui = self
	add_child(lounge)
	Gfx.keep_centered(self)     # any aspect: the 16:9 hideout centred, its backdrop to the edges


func open(t := -1) -> void:
	if t >= 0:
		tab = t
	visible = true
	_t0 = Gfx.now()
	_toast = ""
	var crew := _crew_seats()
	seat = crew[0] if not crew.has(seat) else seat
	_code_at_open = prog.local_code(_crew_seats().size())
	intel_level = prog.game.level_index if prog.game.state_name() in ["BRIEFING", "WON", "FAILED", "OUT_OF_TURNS"] \
		else prog.game.choice_job(prog.game.hud.title_sel)


## Closing from a fresh briefing applies a changed loadout by reloading the heist.
func close() -> void:
	visible = false
	var g = prog.game
	if g.state_name() == "BRIEFING" and g.recordings.is_empty() and prog.is_boss() \
			and prog.local_code(_crew_seats().size()) != _code_at_open:
		prog._sync_intel(g.level_index)
		g.net.request("loadout", prog.local_code(_crew_seats().size()))
		g.net.request("level", g.level_arg(g.level_index))


func _process(_d: float) -> void:
	if visible:
		queue_redraw()


func _crew_seats() -> Array:
	var g = prog.game
	var out: Array = []
	var ps: Array = g.net.occupied() if g.net.active else g.players
	for p in ps:
		out.append(Gfx.SEATS.find(p))
	if out.is_empty():
		out = [0]
	return out


func toast(s: String, bad := false) -> void:
	_toast = s
	_toast_t = Gfx.now()
	_toast_bad = bad
	if prog.game:
		prog.game._play_ui("drop" if bad else "button", -6.0, 0.8 if bad else 1.3)


# ---------------------------------------------------------------- entries per tab

## Only items that work in the game are for sale; the rest of the catalog stays data.
static func _on_sale(items: Array) -> Array:
	return items.filter(func(it: Dictionary) -> bool: return bool(it.get("mvp", false)))


func entries(t: int) -> Array:
	match t:
		0:
			var out: Array = []
			for job in prog.game.job_choices():
				out.append({"kind": "contract", "level": job})
			return out
		T_ARMORY:
			var out: Array = []
			for it in _on_sale(Progression.items_in("gadget") + Progression.items_in("consumable")):
				out.append({"kind": "buy", "id": it["id"]})
			for k in ["seat", "tool0", "tool1", "smoke", "wedge", "echo", "cell"]:
				out.append({"kind": k})
			return out
		T_WORKSHOP:
			var out: Array = []
			for it in _on_sale(Progression.items_in("tool")):
				out.append({"kind": "buy", "id": it["id"]})
			out.append({"kind": "tier"})
			return out
		T_LAB:
			var out: Array = []
			for it in _on_sale(Progression.items_in("echo")):
				out.append({"kind": "buy", "id": it["id"]})
			return out
		T_INTEL, T_CREW, T_WARDROBE:
			return lounge.entries(t)
		T_FENCE:
			var out: Array = []
			for it in Progression.CATALOG:
				var id: String = it["id"]
				if prog.owned.has(id) or int(prog.stock.get(id, 0)) > 0:
					out.append({"kind": "sell", "id": id})
			out.append({"kind": "cleaner"})
			return out
	return []


func _cols(t: int) -> int:
	return {T_CONTRACTS: prog.game.job_choices().size(), T_WORKSHOP: 5, T_LAB: 5, T_CREW: 2}.get(t, 1)


# ---------------------------------------------------------------- input

func handle(event: InputEvent) -> void:
	if tab in [T_INTEL, T_WARDROBE] and lounge.handle(event):
		return
	var es := entries(tab)
	sel[tab] = clampi(sel[tab], 0, maxi(es.size() - 1, 0))
	if event is InputEventMouseMotion:
		for h in _hits:
			if (h[0] as Rect2).has_point(_to_local(event.position)):
				sel[tab] = h[1]
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var p := _to_local(event.position)
		for i in _tab_hits.size():
			if (_tab_hits[i] as Rect2).has_point(p):
				_set_tab(i)
				return
		for h in _hits:
			if (h[0] as Rect2).has_point(p):
				sel[tab] = h[1]
				var e: Dictionary = es[h[1]]
				if e["kind"] in ["seat", "tool0", "tool1", "smoke", "wedge", "echo", "icontract"]:
					_change(e, -1 if p.x < (h[0] as Rect2).get_center().x else 1)
				else:
					_activate(e)
				return
		return
	var k := -1
	if event is InputEventKey and event.pressed:
		k = event.physical_keycode
	elif event is InputEventJoypadButton and event.pressed:
		k = {JOY_BUTTON_DPAD_UP: KEY_W, JOY_BUTTON_DPAD_DOWN: KEY_S, JOY_BUTTON_DPAD_LEFT: KEY_A, JOY_BUTTON_DPAD_RIGHT: KEY_D,
			JOY_BUTTON_A: KEY_ENTER, JOY_BUTTON_B: KEY_ESCAPE, JOY_BUTTON_LEFT_SHOULDER: KEY_Q,
			JOY_BUTTON_RIGHT_SHOULDER: KEY_E, JOY_BUTTON_START: KEY_O}.get(event.button_index, -1)
	if k < 0:
		return
	var cols := _cols(tab)
	var n := es.size()
	match k:
		KEY_ESCAPE, KEY_H:
			close()
		KEY_O:
			GameSettings.inst().open_menu()     # settings hook
		KEY_Q, KEY_PAGEUP:
			_set_tab(posmod(tab - 1, TABS.size()))
		KEY_E, KEY_TAB, KEY_PAGEDOWN:
			_set_tab(posmod(tab + 1, TABS.size()))
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
			_set_tab(k - KEY_1)
		KEY_W, KEY_UP:
			sel[tab] = posmod(sel[tab] - cols, n) if cols > 1 else posmod(sel[tab] - 1, n)
		KEY_S, KEY_DOWN:
			if cols > 1:
				sel[tab] = mini(sel[tab] + cols, n - 1) if sel[tab] + cols < n or sel[tab] / cols < (n - 1) / cols else sel[tab] % cols
			else:
				sel[tab] = posmod(sel[tab] + 1, n)
		KEY_A, KEY_LEFT:
			if cols > 1:
				sel[tab] = posmod(sel[tab] - 1, n)
			else:
				_change(es[sel[tab]], -1)
		KEY_D, KEY_RIGHT:
			if cols > 1:
				sel[tab] = posmod(sel[tab] + 1, n)
			else:
				_change(es[sel[tab]], 1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_activate(es[sel[tab]])
	if k in [KEY_W, KEY_S, KEY_UP, KEY_DOWN, KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT]:
		prog.game._play_ui("lever", -14.0, 1.6)


func _to_local(p: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * p


func _set_tab(t: int) -> void:
	tab = t
	_t0 = Gfx.now() - 0.15
	prog.game._play_ui("lever", -10.0, 1.3)


func _boss_or_toast() -> bool:
	if prog.is_boss():
		return true
	toast("Only the host spends the Crew Fund.", true)
	return false


func _activate(e: Dictionary) -> void:
	match e["kind"]:
		"contract":
			if not prog.is_boss():
				toast("The host picks the contract.", true)
				return
			if LevelGen.is_dealt(e["level"]) and not prog.tier_unlocked(LevelGen.tier_of(e["level"])):
				toast("Legend jobs open at Crew Rank %d." % LevelGen.tier_info(3)["rank"], true)
				return
			prog.start_contract(e["level"])
		"buy":
			var id: String = e["id"]
			if tab == T_LAB and prog.owned.has(id):
				if prog.loadout_locked():
					toast("Echo-tech is locked in mid-heist.", true)
					return
				prog.loadout["echo"] = "" if prog.loadout["echo"] == id else id
				prog.save()
				toast(("%s slotted." % Progression.item(id)["name"]) if prog.loadout["echo"] == id else "Echo slot cleared.")
				return
			if not _boss_or_toast():
				return
			var why: String = prog.can_buy(id)
			if why != "":
				toast(why if why != "Owned" else "Already owned.", true)
				return
			prog.buy(id)
			toast("Bought %s  (%s)" % [Progression.item(id)["name"], Progression.money(-int(Progression.item(id)["price"]))])
		"tier":
			if not _boss_or_toast():
				return
			var price: int = prog.workshop_upgrade_price()
			if price <= 0:
				toast("The Workshop is fully upgraded.", true)
			elif not prog.upgrade_workshop():
				toast("Not enough in the Crew Fund.", true)
			else:
				toast("Workshop upgraded to tier %s." % ["I", "II", "III"][prog.workshop - 1])
		"sell":
			if not _boss_or_toast():
				return
			var id: String = e["id"]
			var price: int = prog.sell_price(id)
			if prog.loadout_locked():
				toast("Mid-heist the crew's kit is locked in: sell it after the heist.", true)
				return
			if prog.sell(id):
				toast("Sold %s  (+%s)" % [Progression.item(id)["name"], Progression.money(price)])
		"cleaner":
			if not _boss_or_toast():
				return
			if prog.heat <= 0:
				toast("Heat is already zero.", true)
			elif not prog.clean_heat():
				toast("The Cleaner wants %s." % Progression.money(prog.cleaner_price()), true)
			else:
				toast("The Cleaner did their job. Heat -1.")
		"cell":
			_change(e, 1)
		"intel", "perk", "respec", "look", "wcat", "icontract":
			lounge.activate(e)
		_:
			_change(e, 1)


func _change(e: Dictionary, dir: int) -> void:
	var k: String = e["kind"]
	if k == "icontract":
		var all := range(LevelGen.JOB0 + LevelGen.TIER_COUNT)
		intel_level = all[posmod(all.find(intel_level) + dir, all.size())]
		return
	if k == "seat":
		var crew := _crew_seats()
		seat = crew[posmod(crew.find(seat) + dir, crew.size())]
		return
	if k not in ["tool0", "tool1", "smoke", "wedge", "echo", "cell"]:
		return
	if not _boss_or_toast():
		return
	if prog.loadout_locked():
		toast("The loadout is locked mid-heist. Restart the heist (R) to change it.", true)
		return
	match k:
		"tool0", "tool1":
			if prog.tool_choices(seat, int(k.right(1))).size() <= 1:
				toast("No tools owned yet: buy them in the Workshop.", true)
				return
			prog.cycle_tool(seat, int(k.right(1)), dir)
		"smoke", "wedge":
			if not prog.change_kit(seat, k, dir) and dir > 0:
				var id := "smoke_charge" if k == "smoke" else "door_wedge"
				if prog.assigned(k) >= int(prog.stock.get(id, 0)):
					toast("None left in stock: buy more above.", true)
				else:
					toast("Kit is full (capacity %d)." % Progression.KIT_CAP, true)
		"echo":
			if prog.echo_choices().size() <= 1:
				toast("No echo-tech owned yet: see the Echo Lab.", true)
				return
			prog.cycle_echo(dir)
		"cell":
			if int(prog.stock.get("extra_loop_cell", 0)) <= 0:
				toast("No Extra Loop Cell in stock.", true)
				return
			prog.toggle_cell()


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	_hits.clear()
	_tab_hits.clear()
	var a := clampf((Gfx.now() - _t0) * 6.0, 0.0, 1.0)
	draw_rect(Gfx.bleed(self, Rect2(0, 0, W, H)), Color(0.022, 0.025, 0.031))
	# a faint warm light from the top left, like a lamp over the planning table
	var o := Gfx.bleed(self, Rect2(0, 0, W, H)).position
	draw_polygon(PackedVector2Array([o, o + Vector2(720, 0), o + Vector2(0, 420)]),
		PackedColorArray([Color(Gfx.GOLD, 0.06), Color(Gfx.GOLD, 0.0), Color(Gfx.GOLD, 0.0)]))
	_draw_header()
	_draw_tabs()
	var es := entries(tab)
	sel[tab] = clampi(sel[tab], 0, maxi(es.size() - 1, 0))
	draw_set_transform(Vector2(0, (1.0 - a) * 8.0))
	match tab:
		T_CONTRACTS: _draw_contracts(es)
		T_INTEL: lounge.draw_intel(es)
		T_ARMORY: _draw_armory(es)
		T_WORKSHOP: _draw_grid_shop(es, "tool")
		T_LAB: _draw_grid_shop(es, "echo")
		T_CREW: lounge.draw_crew(es)
		T_WARDROBE: lounge.draw_wardrobe(es)
		T_FENCE: _draw_fence(es)
	draw_set_transform(Vector2.ZERO)
	_draw_footer()


func _draw_header() -> void:
	draw_string(Gfx.font(), Vector2(32, 34), "THE PRINT SHOP", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	draw_string(Gfx.heading(), Vector2(32, 64), "HIDEOUT", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Gfx.TEXT)
	if prog.game.net.active:
		Gfx.pill(self, Vector2(32 + 150 + 50, 55), "ONLINE  ·  SEAT %s%s" % [Gfx.SEATS[prog.game.net.local_idx],
			"  ·  HOST" if prog.game.net.is_host else ""], 10, Color(1, 1, 1, 0.07), Gfx.TEXT_DIM, 8)
	# wallet, right-aligned chips
	var x := W - 32.0
	x = _chip_heat(x, prog.heat)
	x = _chip_rank(x)
	x = _chip(x, "PERSONAL CUT", Progression.money(prog.personal), Gfx.GHOST_TINT)
	_chip(x, "CREW FUND", Progression.money(prog.crew_fund), Gfx.GOLD)


func _chip(right: float, label: String, value: String, col: Color) -> float:
	var w := maxf(Gfx.text_w(Gfx.heading(), value, 22), Gfx.text_w(Gfx.font(), label, 10)) + 4
	var x := right - w
	draw_string(Gfx.font(), Vector2(x, 34), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	draw_string(Gfx.heading(), Vector2(x, 62), value, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, col)
	draw_rect(Rect2(x - 20, 24, 1, 42), Color(1, 1, 1, 0.08))
	return x - 40


func _chip_rank(right: float) -> float:
	var w := 120.0
	var x := right - w
	var rk: int = prog.rank()
	var lo := Progression.rep_for_rank(rk)
	var hi := Progression.rep_for_rank(rk + 1)
	draw_string(Gfx.font(), Vector2(x, 34), "CREW RANK", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	draw_string(Gfx.heading(), Vector2(x, 62), str(rk), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Gfx.TEXT)
	var bx := x + 30
	draw_rect(Rect2(bx, 52, w - 30, 4), Color(1, 1, 1, 0.1))
	draw_rect(Rect2(bx, 52, (w - 30) * clampf(float(prog.rep - lo) / maxf(hi - lo, 1), 0, 1), 4), Gfx.GOLD)
	draw_string(Gfx.font(), Vector2(bx, 46), "%d / %d rep" % [prog.rep, hi], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Gfx.TEXT_DIM)
	draw_rect(Rect2(x - 20, 24, 1, 42), Color(1, 1, 1, 0.08))
	return x - 40


func _chip_heat(right: float, lv: int) -> float:
	var w := 5 * 14.0
	var x := right - w
	draw_string(Gfx.font(), Vector2(x, 34), "HEAT", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	_heat_bars(Vector2(x, 46), lv, 12.0, 14.0)
	return x - 40


func _heat_bars(p: Vector2, lv: int, w: float, h: float) -> void:
	for i in 5:
		var col := Color(1, 1, 1, 0.1)
		if i < lv:
			col = Gfx.GOLD.lerp(Gfx.DANGER, i / 4.0)
		draw_rect(Rect2(p + Vector2(i * (w + 2), 0), Vector2(w, h)), col)


func _draw_tabs() -> void:
	var x := 32.0
	var y := 104.0
	x += maxf(Gfx.key_hint(self, Vector2(x, y), "TAB_PREV", "", 11, 0.7) + 2.0, 36.0)
	for i in TABS.size():
		var on := i == tab
		var label: String = TABS[i]
		var w := Gfx.text_w(Gfx.heading(), label, 15)
		var r := Rect2(x - 10, y - 22, w + 20, 34)
		_tab_hits.append(r)
		var locked: bool = i == T_LAB and prog.rank() < Progression.LAB_RANK
		if on:
			draw_rect(Rect2(x - 10, y + 10, w + 20, 2), Gfx.GOLD)
		draw_string(Gfx.heading(), Vector2(x, y + 1), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
			Gfx.TEXT if on else Color(Gfx.TEXT_DIM, 0.55 if locked else 0.9))
		if locked:
			_lock_glyph(Vector2(x + w + 9, y - 4), 7, Color(Gfx.TEXT_DIM, 0.6))
		x += w + 30
	Gfx.key_hint(self, Vector2(x - 8, y), "TAB_NEXT", "", 11, 0.7)
	draw_rect(Gfx.bleed(self, Rect2(0, y + 12, W, 1)), Color(1, 1, 1, 0.07))


func _draw_footer() -> void:
	var keys: Array = [["Q / E", "tabs"], ["W A S D", "move"], ["ENTER", _enter_label()], ["O", "settings"], ["ESC", "back"]]
	var total := 0.0
	for k in keys:
		total += maxf(Gfx.text_w(Gfx.bold(), k[0], 12) + 10, 20) + 14 + Gfx.text_w(Gfx.font(), k[1], 12) + 22
	var x := W / 2.0 - total / 2.0
	for k in keys:
		x += Gfx.key_hint(self, Vector2(x, 626), k[0], k[1], 12) + 22
	var age := Gfx.now() - _toast_t
	if _toast != "" and age < 2.6:
		var al := clampf((2.6 - age) * 3.0, 0.0, 1.0) * clampf(age * 8.0, 0.0, 1.0)
		var r := Gfx.pill(self, Vector2(W / 2.0, 598 - age * 2.0), _toast, 12, Color(0.06, 0.065, 0.08, 0.96 * al),
			Color(Gfx.DANGER if _toast_bad else Gfx.GOOD, al), 12)
		draw_rect(Rect2(r.position.x + 10, r.end.y - 1, r.size.x - 20, 1), Color(Gfx.DANGER if _toast_bad else Gfx.GOOD, 0.4 * al))


func _enter_label() -> String:
	var es := entries(tab)
	if es.is_empty():
		return "select"
	var e: Dictionary = es[clampi(sel[tab], 0, es.size() - 1)]
	match e["kind"]:
		"contract": return "take the job"
		"buy":
			if tab == T_LAB and prog.owned.has(e["id"]):
				return "slot / unslot"
			return "buy"
		"intel": return "buy intel"
		"icontract": return "next contract"
		"perk": return "switch on / off"
		"respec": return "respec (free)"
		"wcat": return "browse"
		"look":
			if prog.is_equipped(e["id"]):
				return "worn"
			return "wear" if prog.owns_cosmetic(e["id"]) else "buy and wear"
		"tier": return "upgrade"
		"sell": return "sell one"
		"cleaner": return "pay the Cleaner"
	return "change"


func _panel(r: Rect2, title := "", sub := "") -> void:
	Gfx.rrect(self, r, Color(0.05, 0.055, 0.066, 0.92), 6, Color(1, 1, 1, 0.07), 1)
	if title != "":
		draw_string(Gfx.font(), r.position + Vector2(18, 26), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
		if sub != "":
			draw_string(Gfx.font(), r.position + Vector2(18 + Gfx.text_w(Gfx.font(), title, 10) + 12, 26), sub,
				HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 40, 10, Color(Gfx.TEXT_DIM, 0.6))


func _lock_glyph(c: Vector2, s: float, col: Color) -> void:
	draw_arc(c + Vector2(0, -s * 0.35), s * 0.45, PI, TAU, 10, col, maxf(1.2, s * 0.18))
	Gfx.rrect(self, Rect2(c + Vector2(-s * 0.6, -s * 0.3), Vector2(s * 1.2, s * 0.95)), col, 2)


func _icon_tile(c: Vector2, id: String, size: float, col: Color, bg: Color) -> void:
	Gfx.rrect(self, Rect2(c - Vector2(size, size) / 2.0, Vector2(size, size)), bg, 5)
	ItemIcons.draw(self, id, c, size * 0.62, col)


## Price / status text and colour for a shop item.
func _status(id: String) -> Array:
	var it := Progression.item(id)
	var why: String = prog.lock_reason(id)
	if why == "Coming soon":
		return ["COMING SOON", Color(Gfx.TEXT_DIM, 0.55)]
	if why != "":
		return [why.to_upper(), Color(Gfx.TEXT_DIM, 0.8)]
	if not prog.is_consumable(id) and prog.owned.has(id):
		return ["OWNED", Gfx.GOOD]
	var col := Gfx.TEXT if int(it["price"]) <= prog.crew_fund else Color(Gfx.DANGER, 0.85)
	return [Progression.money(int(it["price"])), col]


# ---------------------------------------------------------------- CONTRACTS

func _draw_contracts(es: Array) -> void:
	var g = prog.game
	var n := es.size()
	var gap := 16.0
	var cw := (W - 64 - gap * (n - 1)) / n
	for i in n:
		var job: int = es[i]["level"]
		var on: bool = i == sel[tab]
		var r := Rect2(32 + i * (cw + gap), TOP + 8, cw, 236)
		_hits.append([r, i])
		if LevelGen.is_dealt(job):
			_difficulty_card(r, job, on)
		else:
			_training_card(r, job, on)
	# Heat panel
	var hr := Rect2(32, TOP + 262, 640, BOTTOM - TOP - 262)
	_panel(hr, "HEAT", "how much attention the crew draws  ·  applies to every contract")
	var hx := hr.position.x + 18
	var hy := hr.position.y + 66
	draw_string(Gfx.heading(), Vector2(hx, hy + 6), str(prog.heat), HORIZONTAL_ALIGNMENT_LEFT, -1, 44,
		Gfx.GOLD.lerp(Gfx.DANGER, prog.heat / 5.0) if prog.heat > 0 else Gfx.TEXT)
	_heat_bars(Vector2(hx + 2, hy + 20), prog.heat, 14.0, 6.0)
	draw_string(Gfx.font(), Vector2(hx, hy + 48), "PAYOUT", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Gfx.TEXT_DIM)
	draw_string(Gfx.heading(), Vector2(hx, hy + 70), "×%.1f" % (1.0 + 0.1 * prog.heat), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Gfx.GOLD)
	var lx := hx + 110
	var ly := hr.position.y + 54
	for i in range(1, 6):
		var act: bool = i <= prog.heat
		var col := Gfx.TEXT if act else Color(Gfx.TEXT_DIM, 0.55)
		draw_rect(Rect2(lx, ly - 9, 18, 12), Gfx.GOLD.lerp(Gfx.DANGER, (i - 1) / 4.0) if act else Color(1, 1, 1, 0.07))
		Gfx.text_c(self, Gfx.bold(), Vector2(lx + 9, ly - 3), str(i), 9, Color(0, 0, 0, 0.8) if act else Color(Gfx.TEXT_DIM, 0.6))
		draw_string(Gfx.font(), Vector2(lx + 28, ly + 1), Progression.HEAT_RULES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		draw_string(Gfx.font(), Vector2(hr.end.x - 54, ly + 1), "×%.1f" % (1.0 + 0.1 * i), HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
			Color(Gfx.GOLD, 0.9 if act else 0.35))
		ly += 24
	draw_string(Gfx.font(), Vector2(lx, ly + 10), "Lower it with a Ghost Job (-1), or pay the Cleaner at the Fence.",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Gfx.TEXT_DIM, 0.8))
	# Bringing panel
	var br := Rect2(688, TOP + 262, W - 32 - 688, BOTTOM - TOP - 262)
	_panel(br, "BRINGING", "set in the Armory")
	_draw_bringing(br.position + Vector2(18, 56), br.size.x - 36)


## A difficulty card: what the crew can expect, never the job itself (the dossier stays
## sealed until the briefing: every deal is a fresh heist).
func _difficulty_card(r: Rect2, job: int, on: bool) -> void:
	var t := LevelGen.tier_of(job)
	var T: Dictionary = LevelGen.tier_info(t)
	var accent := LevelGen.tier_color(t)
	var locked: bool = not prog.tier_unlocked(t)
	var cw := r.size.x
	Gfx.rrect(self, r, Color(0.06, 0.065, 0.078, 0.95) if on else Color(0.05, 0.055, 0.066, 0.9), 6,
		Color(accent, 0.85) if on else Color(1, 1, 1, 0.07), 1)
	if on:
		draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), accent)
	var x := r.position.x + 20
	var y := r.position.y + 30
	draw_string(Gfx.font(), Vector2(x, y), "DIFFICULTY  ·  %s" % String(T["tag"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	var mult := float(T["mult"])
	Gfx.pill(self, Vector2(r.end.x - 42, y - 4), "×%.1f" % mult, 11, Color(accent, 0.14), accent, 7)
	y += 34
	draw_string(Gfx.heading(), Vector2(x, y), String(T["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, accent if on else Color(Gfx.TEXT, 0.85))
	y += 18
	if locked:
		draw_string(Gfx.font(), Vector2(x, y + 12), "Opens at Crew Rank %d  (you: %d)" % [T["rank"], prog.rank()],
			HORIZONTAL_ALIGNMENT_LEFT, cw - 40, 12, Gfx.TEXT_DIM)
		return
	var best: int = prog.game.best_stars(job)
	for s in 3:
		Gfx.star(self, Vector2(x + 6 + s * 16, y + 4), 6.0, Gfx.GOLD if s < best else Color(1, 1, 1, 0.12))
	var clears := int(prog.clears.get(str(job), 0))
	draw_string(Gfx.font(), Vector2(x + 56, y + 8), ("pulled off ×%d" % clears) if clears > 0 else "never pulled off",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	var ni: int = prog.intel_for(job).size()
	if ni > 0:
		Gfx.pill(self, Vector2(r.end.x - 52, y + 4), "INTEL ×%d" % ni, 10, Color(Gfx.GOOD, 0.14), Gfx.GOOD, 7)
	y += 34
	var rows := [["THE JOB", "Sealed: revealed at the briefing"], ["THREATS", String(T["threats"])],
		["CREW", "best with %s  ·  %s" % [T["crew_hint"], T["blurb"]]]]
	for row in rows:
		draw_string(Gfx.font(), Vector2(x, y), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(Gfx.TEXT_DIM, 0.8))
		draw_string(Gfx.font(), Vector2(x + 66, y), row[1], HORIZONTAL_ALIGNMENT_LEFT, cw - 100, 12, Gfx.TEXT)
		y += 20
	y += 8
	draw_rect(Rect2(x, y - 12, cw - 40, 1), Color(1, 1, 1, 0.07))
	var hm: float = 1.0 + 0.1 * prog.heat
	var lo := roundi(1000 * mult * hm)
	var hi := roundi((1000 + LevelGen.extra_take(t)) * mult * hm * 1.5)
	draw_string(Gfx.font(), Vector2(x, y + 8), "TAKE AT HEAT %d" % prog.heat, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Gfx.TEXT_DIM)
	var txt := "%s - %s" % [Progression.money(lo), Progression.money(hi)]
	var fs := 20
	while fs > 12 and Gfx.text_w(Gfx.heading(), txt, fs) > cw - 40:
		fs -= 1
	draw_string(Gfx.heading(), Vector2(x, y + 32), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Gfx.GOLD)
	if on:
		Gfx.key_hint(self, Vector2(r.end.x - 92, y + 8), "ENTER", "take it", 10)


## The first-run path: the next hand-made training heist, shown in full.
func _training_card(r: Rect2, i: int, on: bool) -> void:
	var lv: Dictionary = prog.game.levels[i]
	var cw := r.size.x
	Gfx.rrect(self, r, Color(0.06, 0.065, 0.078, 0.95) if on else Color(0.05, 0.055, 0.066, 0.9), 6,
		Color(Gfx.GOOD, 0.85) if on else Color(1, 1, 1, 0.07), 1)
	if on:
		draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Gfx.GOOD)
	var x := r.position.x + 20
	var y := r.position.y + 30
	draw_string(Gfx.font(), Vector2(x, y), "TRAINING  ·  HEIST %d OF %d" % [i + 1, prog.game.levels.size()],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	y += 34
	var parts := String(lv["name"]).split(". ")
	var title: String = (parts[1] if parts.size() > 1 else lv["name"]).to_upper()
	var tsize := 22
	while tsize > 13 and Gfx.text_w(Gfx.heading(), title, tsize) > cw - 40:
		tsize -= 1
	draw_string(Gfx.heading(), Vector2(x, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, tsize, Gfx.TEXT if on else Color(Gfx.TEXT, 0.85))
	y += 30
	draw_string(Gfx.font(), Vector2(x, y), "The crew's first jobs, built by hand.", HORIZONTAL_ALIGNMENT_LEFT, cw - 40, 12, Gfx.TEXT)
	y += 20
	draw_string(Gfx.font(), Vector2(x, y), "Clear all %d and the fence only deals" % prog.game.levels.size(), HORIZONTAL_ALIGNMENT_LEFT, cw - 40, 11, Gfx.TEXT_DIM)
	y += 16
	draw_string(Gfx.font(), Vector2(x, y), "fresh jobs by difficulty.", HORIZONTAL_ALIGNMENT_LEFT, cw - 40, 11, Gfx.TEXT_DIM)
	y += 30
	var est := roundi(1000 * Progression.contract_mult(i) * (1.0 + 0.1 * prog.heat))
	draw_string(Gfx.heading(), Vector2(x, y + 20), Progression.money(est), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Gfx.GOLD)
	if on:
		Gfx.key_hint(self, Vector2(r.end.x - 92, y + 8), "ENTER", "start", 10)


func _draw_bringing(p: Vector2, width: float) -> void:
	var y := p.y
	for s in _crew_seats():
		var lo: Dictionary = prog.loadout["seats"][s]
		var pl: String = Gfx.SEATS[s]
		Gfx.player_shape(self, pl, Vector2(p.x + 6, y - 4), 6, Gfx.PLAYER[pl])
		var x := p.x + 22
		var any := false
		for id in lo["tools"]:
			_icon_tile(Vector2(x + 13, y - 4), id, 26, Gfx.TEXT, Color(1, 1, 1, 0.06))
			x += 32
			any = true
		for pair in [["smoke_charge", lo["smoke"]], ["door_wedge", lo["wedge"]]]:
			if int(pair[1]) > 0:
				_icon_tile(Vector2(x + 13, y - 4), pair[0], 26, Gfx.TEXT, Color(1, 1, 1, 0.06))
				draw_string(Gfx.bold(), Vector2(x + 29, y + 1), "×%d" % pair[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.TEXT)
				x += 54
				any = true
		if not any:
			draw_string(Gfx.font(), Vector2(x, y + 1), "empty kit", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT_DIM, 0.7))
		y += 36
		if y > p.y + 110:
			break
	var eid: String = prog.loadout["echo"]
	draw_rect(Rect2(p.x, y - 14, width, 1), Color(1, 1, 1, 0.06))
	y += 8
	if eid != "":
		_icon_tile(Vector2(p.x + 13, y - 4), eid, 26, Gfx.GHOST_TINT, Color(Gfx.GHOST_TINT, 0.1))
		draw_string(Gfx.bold(), Vector2(p.x + 34, y + 1), Progression.item(eid)["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.GHOST_TINT)
	else:
		draw_string(Gfx.font(), Vector2(p.x, y + 1), "No echo-tech", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT_DIM, 0.7))
	if prog.loadout["cell"]:
		_icon_tile(Vector2(p.x + width - 90, y - 4), "extra_loop_cell", 26, Gfx.GOLD, Color(Gfx.GOLD, 0.1))
		draw_string(Gfx.bold(), Vector2(p.x + width - 72, y + 1), "+1 LOOP", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.GOLD)
	var notes := ["A gadget an echo used is used again every loop, for one charge.",
		"Walk away from a bust and the whole kit is lost."]
	y = maxf(y + 34, p.y + 118)
	for nline in notes:
		draw_circle(Vector2(p.x + 3, y - 4), 1.8, Color(Gfx.TEXT_DIM, 0.7))
		draw_string(Gfx.font(), Vector2(p.x + 12, y), nline, HORIZONTAL_ALIGNMENT_LEFT, width - 12, 11, Color(Gfx.TEXT_DIM, 0.85))
		y += 19


# ---------------------------------------------------------------- ARMORY

func _draw_armory(es: Array) -> void:
	var lr := Rect2(32, TOP + 8, 548, BOTTOM - TOP - 8)
	_panel(lr, "SUPPLY", "gadgets go into the crew's stock, then into someone's kit")
	var nbuy := 0
	for e in es:
		if e["kind"] == "buy":
			nbuy += 1
	var y := lr.position.y + 44
	for i in nbuy:
		var id: String = es[i]["id"]
		var it := Progression.item(id)
		var on: bool = sel[tab] == i
		var row := Rect2(lr.position.x + 8, y, lr.size.x - 16, 31)
		_hits.append([row, i])
		var dim: bool = prog.lock_reason(id) != ""
		if on:
			Gfx.rrect(self, row, Color(1, 1, 1, 0.06), 4)
			draw_rect(Rect2(row.position, Vector2(2, row.size.y)), Gfx.GOLD)
		var c := row.position + Vector2(24, 15.5)
		ItemIcons.draw(self, id, c, 20, Color(Gfx.TEXT, 0.35 if dim else 0.95))
		draw_string(Gfx.bold() if on else Gfx.font(), row.position + Vector2(46, 20), it["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			Color(Gfx.TEXT, 0.45 if dim else 1.0))
		# kit cost pips
		if it["cat"] == "gadget":
			for k in int(it["kit"]):
				draw_rect(Rect2(row.position.x + 210 + k * 8, row.position.y + 12, 5, 8), Color(Gfx.TEXT_DIM, 0.35 if dim else 0.8))
		var st := _status(id)
		var stock: int = int(prog.stock.get(id, 0))
		if not dim:
			draw_string(Gfx.font(), row.position + Vector2(260, 20), "in stock", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
			draw_string(Gfx.heading(), row.position + Vector2(310, 21), "×%d" % stock, HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
				Gfx.TEXT if stock > 0 else Color(Gfx.TEXT_DIM, 0.7))
		var sw := Gfx.text_w(Gfx.heading() if not dim else Gfx.font(), st[0], 14 if not dim else 10)
		draw_string(Gfx.heading() if not dim else Gfx.font(), Vector2(row.end.x - 14 - sw, row.position.y + 21), st[0],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14 if not dim else 10, st[1])
		y += 33
	# loadout column
	var rr := Rect2(596, TOP + 8, W - 32 - 596, BOTTOM - TOP - 8)
	_panel(rr, "LOADOUT", "locked mid-heist" if prog.loadout_locked() else "per player, before the heist")
	var x := rr.position.x + 18
	y = rr.position.y + 48
	var lo: Dictionary = prog.loadout["seats"][seat]
	var rows := [
		["seat", "PLAYER", ""],
		["tool0", "TOOL 1", lo["tools"][0] if lo["tools"].size() > 0 else ""],
		["tool1", "TOOL 2", lo["tools"][1] if lo["tools"].size() > 1 else ""],
		["smoke", "KIT", "smoke_charge"],
		["wedge", "", "door_wedge"],
		["echo", "ECHO SLOT", prog.loadout["echo"]],
		["cell", "CREW", "extra_loop_cell"],
	]
	for j in rows.size():
		var idx := nbuy + j
		var kind: String = rows[j][0]
		var on: bool = sel[tab] == idx
		if kind == "echo":
			y += 10
			draw_rect(Rect2(x, y - 6, rr.size.x - 36, 1), Color(1, 1, 1, 0.07))
			y += 4
		var row := Rect2(rr.position.x + 8, y, rr.size.x - 16, 38)
		_hits.append([row, idx])
		if on:
			Gfx.rrect(self, row, Color(1, 1, 1, 0.06), 4)
			draw_rect(Rect2(row.position, Vector2(2, row.size.y)), Gfx.GOLD)
		draw_string(Gfx.font(), row.position + Vector2(12, 24), rows[j][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Gfx.TEXT_DIM)
		var vx := row.position.x + 92
		var cy := row.position.y + 19
		match kind:
			"seat":
				for s in _crew_seats():
					var pl: String = Gfx.SEATS[s]
					var chip := Rect2(vx, row.position.y + 6, 62, 26)
					var me: bool = s == seat
					Gfx.rrect(self, chip, Color(Gfx.PLAYER[pl], 0.22) if me else Color(1, 1, 1, 0.04), 13,
						Color(Gfx.PLAYER[pl], 0.9) if me else Color(1, 1, 1, 0.1), 1)
					Gfx.player_shape(self, pl, chip.position + Vector2(16, 13), 5, Gfx.PLAYER[pl])
					draw_string(Gfx.bold(), chip.position + Vector2(28, 18), pl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
						Gfx.TEXT if me else Gfx.TEXT_DIM)
					vx += 70
				if prog.game.net.active and seat == prog.game.net.local_idx:
					draw_string(Gfx.font(), Vector2(vx + 4, row.position.y + 24), "you", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.TEXT_DIM)
			"tool0", "tool1":
				var id: String = rows[j][2]
				_value_row(row, vx, id, Progression.item(id).get("name", "Empty slot") if id != "" else "Empty slot", id == "", on)
			"smoke", "wedge":
				var id: String = rows[j][2]
				var n: int = int(lo[kind])
				_value_row(row, vx, id, "%s  ×%d" % [Progression.item(id)["name"], n], n == 0, on)
				if kind == "smoke":
					# kit capacity
					var used: int = prog.kit_used(seat)
					draw_string(Gfx.font(), Vector2(row.end.x - 150, cy + 4), "CAPACITY %d/%d" % [used, Progression.KIT_CAP],
						HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Gfx.TEXT_DIM)
					for k in Progression.KIT_CAP:
						draw_rect(Rect2(row.end.x - 62 + k * 12, cy - 2, 9, 6), Gfx.GOLD if k < used else Color(1, 1, 1, 0.12))
			"echo":
				var id: String = rows[j][2]
				_value_row(row, vx, id, Progression.item(id).get("name", "Nothing slotted") if id != "" else "Nothing slotted", id == "",
					on, Gfx.GHOST_TINT)
			"cell":
				var has: bool = prog.loadout["cell"]
				_icon_tile(Vector2(vx + 14, cy), "extra_loop_cell", 28, Gfx.GOLD if has else Color(Gfx.TEXT_DIM, 0.5), Color(1, 1, 1, 0.05))
				draw_string(Gfx.bold() if has else Gfx.font(), Vector2(vx + 38, cy + 5), "Extra Loop Cell: %s" % ("bring it" if has else "leave it"),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.TEXT if has else Gfx.TEXT_DIM)
				var tog := Rect2(row.end.x - 54, cy - 8, 32, 16)
				Gfx.rrect(self, tog, Color(Gfx.GOLD, 0.8) if has else Color(1, 1, 1, 0.12), 8)
				draw_circle(Vector2(tog.end.x - 8 if has else tog.position.x + 8, cy), 6, Color.WHITE if has else Gfx.TEXT_DIM)
		y += 42
	# detail of what's selected
	var e: Dictionary = es[sel[tab]]
	var did := ""
	if e["kind"] == "buy":
		did = e["id"]
	elif e["kind"] in ["tool0", "tool1"]:
		var tl: Array = lo["tools"]
		var slot := int(String(e["kind"]).right(1))
		did = tl[slot] if tl.size() > slot else ""
	elif e["kind"] == "smoke":
		did = "smoke_charge"
	elif e["kind"] == "wedge":
		did = "door_wedge"
	elif e["kind"] == "echo":
		did = prog.loadout["echo"]
	elif e["kind"] == "cell":
		did = "extra_loop_cell"
	var dr := Rect2(rr.position.x + 8, rr.end.y - 96, rr.size.x - 16, 86)
	Gfx.rrect(self, dr, Color(0, 0, 0, 0.25), 5)
	if did != "":
		var it := Progression.item(did)
		draw_string(Gfx.bold(), dr.position + Vector2(14, 22), it["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.TEXT)
		draw_multiline_string(Gfx.font(), dr.position + Vector2(14, 42), it["desc"], HORIZONTAL_ALIGNMENT_LEFT, dr.size.x - 28, 11, -1,
			Gfx.TEXT_DIM)
	elif e["kind"] == "seat":
		draw_multiline_string(Gfx.font(), dr.position + Vector2(14, 24),
			"%s picks whose kit you're packing. Tools are the crew's: anyone can bring one. Gadgets come out of the shared stock. In the heist: %s throws smoke, %s wedges a door." % [
				GameSettings.inst().menu_glyph("A / D"), GameSettings.inst().hint("p1_gadget1"), GameSettings.inst().hint("p1_gadget2")],
			HORIZONTAL_ALIGNMENT_LEFT, dr.size.x - 28, 11, -1, Gfx.TEXT_DIM)
	else:
		draw_string(Gfx.font(), dr.position + Vector2(14, 24), "Empty. %s to choose." % GameSettings.inst().menu_glyph("A / D"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.TEXT_DIM)


func _value_row(row: Rect2, vx: float, id: String, label: String, empty: bool, on: bool, col := Gfx.TEXT) -> void:
	var cy := row.position.y + 19
	if id != "":
		_icon_tile(Vector2(vx + 14, cy), id, 28, Color(col, 0.45) if empty else col, Color(1, 1, 1, 0.05))
	else:
		Gfx.rrect(self, Rect2(vx, cy - 14, 28, 28), Color(1, 1, 1, 0.03), 5, Color(1, 1, 1, 0.1), 1)
	draw_string(Gfx.bold() if not empty else Gfx.font(), Vector2(vx + 38, cy + 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
		col if not empty else Gfx.TEXT_DIM)
	if on:
		draw_string(Gfx.bold(), Vector2(vx - 16, cy + 5), "<", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.GOLD)
		draw_string(Gfx.bold(), Vector2(row.end.x - 18, cy + 5), ">", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.GOLD)


# ---------------------------------------------------------------- WORKSHOP / ECHO LAB

func _draw_grid_shop(es: Array, cat: String) -> void:
	var accent: Color = Gfx.GOLD if cat == "tool" else Gfx.GHOST_TINT
	var lab_locked: bool = cat == "echo" and prog.rank() < Progression.LAB_RANK
	# top strip
	var strip := Rect2(32, TOP + 8, W - 64, 58)
	_panel(strip)
	var sx := strip.position.x + 18
	if cat == "tool":
		draw_string(Gfx.font(), Vector2(sx, strip.position.y + 24), "WORKSHOP TIER", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
		draw_string(Gfx.heading(), Vector2(sx, strip.position.y + 48), ["I", "II", "III"][prog.workshop - 1], HORIZONTAL_ALIGNMENT_LEFT, -1,
			22, Gfx.TEXT)
		for i in 3:
			draw_rect(Rect2(sx + 44 + i * 22, strip.position.y + 36, 18, 6), Gfx.GOLD if i < prog.workshop else Color(1, 1, 1, 0.1))
		draw_string(Gfx.font(), Vector2(sx + 130, strip.position.y + 26), "Permanent tools. Each player equips up to 2; one lock-pick tool at most.",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM)
		draw_string(Gfx.font(), Vector2(sx + 130, strip.position.y + 45), "Higher tiers unlock better tools.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Color(Gfx.TEXT_DIM, 0.7))
		# the tier upgrade (last entry)
		var ti := es.size() - 1
		var ur := Rect2(strip.end.x - 250, strip.position.y + 9, 240, 40)
		_hits.append([ur, ti])
		var on: bool = sel[tab] == ti
		var price: int = prog.workshop_upgrade_price()
		Gfx.rrect(self, ur, Color(Gfx.GOLD, 0.16) if on else Color(1, 1, 1, 0.04), 5, Color(Gfx.GOLD, 0.9) if on else Color(1, 1, 1, 0.1), 1)
		if price > 0:
			draw_string(Gfx.bold(), ur.position + Vector2(14, 25), "UPGRADE TO TIER %s" % ["I", "II", "III"][prog.workshop],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT)
			var ps := Progression.money(price)
			draw_string(Gfx.heading(), Vector2(ur.end.x - 14 - Gfx.text_w(Gfx.heading(), ps, 16), ur.position.y + 27), ps,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Gfx.GOLD if price <= prog.crew_fund else Color(Gfx.DANGER, 0.85))
		else:
			Gfx.text_c(self, Gfx.bold(), ur.get_center(), "FULLY UPGRADED", 12, Gfx.GOOD)
	else:
		var eid: String = prog.loadout["echo"]
		draw_string(Gfx.font(), Vector2(sx, strip.position.y + 24), "CREW ECHO SLOT", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
		if eid != "":
			ItemIcons.draw(self, eid, Vector2(sx + 10, strip.position.y + 41), 18, Gfx.GHOST_TINT)
			draw_string(Gfx.heading(), Vector2(sx + 26, strip.position.y + 48), Progression.item(eid)["name"].to_upper(),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Gfx.GHOST_TINT)
		else:
			draw_string(Gfx.heading(), Vector2(sx, strip.position.y + 48), "EMPTY", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(Gfx.TEXT_DIM, 0.7))
		draw_string(Gfx.font(), Vector2(sx + 250, strip.position.y + 26), "Echo-tech bends one rule of the time loop. The crew slots one per heist.",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM)
		draw_string(Gfx.font(), Vector2(sx + 250, strip.position.y + 45), "Trim and Delay Line are used in the briefing (%s)." % GameSettings.inst().menu_glyph("T"),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT_DIM, 0.7))
	# the grid
	var cols := 5
	var gap := 12.0
	var gx := 32.0
	var gy := TOP + 80
	var cw := (W - 64 - gap * (cols - 1)) / cols
	var ch := 150.0
	var ncards := es.size() - (1 if cat == "tool" else 0)
	for i in ncards:
		var id: String = es[i]["id"]
		var it := Progression.item(id)
		var r := Rect2(gx + (i % cols) * (cw + gap), gy + (i / cols) * (ch + gap), cw, ch)
		_hits.append([r, i])
		var on: bool = sel[tab] == i
		var why: String = prog.lock_reason(id)
		var owned: bool = prog.owned.has(id)
		var slotted: bool = cat == "echo" and prog.loadout["echo"] == id
		var dim := why != "" and not owned
		Gfx.rrect(self, r, Color(0.06, 0.065, 0.078, 0.95) if on else Color(0.05, 0.055, 0.066, 0.9), 6,
			Color(accent, 0.85) if on else (Color(accent, 0.35) if slotted else Color(1, 1, 1, 0.07)), 1)
		if on:
			draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), accent)
		var ic := r.position + Vector2(r.size.x / 2.0, 46)
		Gfx.rrect(self, Rect2(ic - Vector2(28, 28), Vector2(56, 56)), Color(accent, 0.1 if not dim else 0.03), 28)
		ItemIcons.draw(self, id, ic, 34, Color(accent if owned else Gfx.TEXT, 0.3 if dim else 1.0))
		Gfx.text_c(self, Gfx.bold(), r.position + Vector2(r.size.x / 2.0, 96), it["name"], 13, Color(Gfx.TEXT, 0.45 if dim else 1.0))
		var st := _status(id)
		if slotted:
			st = ["SLOTTED", Gfx.GHOST_TINT]
		Gfx.text_c(self, Gfx.heading() if not dim else Gfx.font(), r.position + Vector2(r.size.x / 2.0, 124), st[0], 15 if not dim else 10, st[1])
		if dim and why != "Coming soon":
			_lock_glyph(r.position + Vector2(r.size.x - 16, 18), 8, Color(Gfx.TEXT_DIM, 0.6))
	# detail of the selected one
	var e: Dictionary = es[sel[tab]]
	var dr := Rect2(32, gy + 2 * (ch + gap) + 2, W - 64, BOTTOM - (gy + 2 * (ch + gap) + 2))
	_panel(dr)
	if e["kind"] == "buy":
		var it := Progression.item(e["id"])
		ItemIcons.draw(self, e["id"], dr.position + Vector2(36, dr.size.y / 2.0), 30, accent)
		draw_string(Gfx.heading(), dr.position + Vector2(70, 30), it["name"].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Gfx.TEXT)
		draw_string(Gfx.font(), dr.position + Vector2(70, 50), it["desc"], HORIZONTAL_ALIGNMENT_LEFT, dr.size.x - 330, 12, Gfx.TEXT_DIM)
		var req: String = it["req"]
		var rtxt := "Available from the start"
		if req.begins_with("rank:"):
			rtxt = "Unlocks at Crew Rank " + req.get_slice(":", 1)
		elif req.begins_with("ws:"):
			rtxt = "Needs Workshop tier " + ["I", "II", "III"][int(req.get_slice(":", 1)) - 1]
		elif req.begins_with("lab:"):
			rtxt = "Echo Lab tier " + ["I", "II", "III"][int(req.get_slice(":", 1)) - 1]
		elif req == "later":
			rtxt = "Unlocks in a later district"
		draw_string(Gfx.font(), Vector2(dr.end.x - 230, dr.position.y + 30), rtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.TEXT_DIM)
		var st := _status(e["id"])
		draw_string(Gfx.heading(), Vector2(dr.end.x - 230, dr.position.y + 54), st[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, st[1])
	else:
		draw_string(Gfx.heading(), dr.position + Vector2(24, 30), "WORKSHOP UPGRADE", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Gfx.TEXT)
		draw_string(Gfx.font(), dr.position + Vector2(24, 50), "Tier II unlocks the Steady Rig, Spotter Earpiece and Police Scanner. Tier III: the Thermal Drill.",
			HORIZONTAL_ALIGNMENT_LEFT, dr.size.x - 48, 12, Gfx.TEXT_DIM)
	if lab_locked:
		var lr := Rect2(32, TOP + 74, W - 64, BOTTOM - TOP - 74)
		Gfx.rrect(self, lr, Color(0.022, 0.025, 0.031, 0.95), 6)
		var c := lr.get_center() + Vector2(0, -20)
		_lock_glyph(c + Vector2(0, -34), 26, Color(Gfx.GHOST_TINT, 0.8))
		Gfx.text_c(self, Gfx.heading(), c + Vector2(0, 14), "THE ECHO LAB OPENS AT CREW RANK %d" % Progression.LAB_RANK, 22, Gfx.TEXT)
		Gfx.text_c(self, Gfx.font(), c + Vector2(0, 42), "Earn Rep from every heist, more for clean ones and first clears.", 13, Gfx.TEXT_DIM)
		var need := Progression.rep_for_rank(Progression.LAB_RANK)
		var bar := Rect2(c.x - 160, c.y + 62, 320, 6)
		draw_rect(bar, Color(1, 1, 1, 0.1))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(float(prog.rep) / need, 0, 1), 6)), Gfx.GHOST_TINT)
		Gfx.text_c(self, Gfx.font(), c + Vector2(0, 88), "%d / %d rep" % [prog.rep, need], 11, Gfx.TEXT_DIM)


# ---------------------------------------------------------------- FENCE

func _draw_fence(es: Array) -> void:
	var lr := Rect2(32, TOP + 8, 548, BOTTOM - TOP - 8)
	_panel(lr, "SELL", "the fence pays %d%% of the price" % roundi(Progression.SELL_BACK * 100))
	var y := lr.position.y + 44
	var nsell := es.size() - 1
	if nsell == 0:
		Gfx.text_c(self, Gfx.font(), lr.get_center(), "Nothing to sell yet.", 13, Gfx.TEXT_DIM)
	for i in nsell:
		var id: String = es[i]["id"]
		var it := Progression.item(id)
		var on: bool = sel[tab] == i
		var row := Rect2(lr.position.x + 8, y, lr.size.x - 16, 34)
		_hits.append([row, i])
		if on:
			Gfx.rrect(self, row, Color(1, 1, 1, 0.06), 4)
			draw_rect(Rect2(row.position, Vector2(2, row.size.y)), Gfx.GOLD)
		ItemIcons.draw(self, id, row.position + Vector2(24, 17), 20, Gfx.GHOST_TINT if it["cat"] == "echo" else Gfx.TEXT)
		draw_string(Gfx.bold() if on else Gfx.font(), row.position + Vector2(46, 22), it["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.TEXT)
		var q := "×%d in stock" % int(prog.stock[id]) if prog.is_consumable(id) else "owned"
		draw_string(Gfx.font(), row.position + Vector2(250, 22), q, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.TEXT_DIM)
		var ps := "+" + Progression.money(prog.sell_price(id))
		draw_string(Gfx.heading(), Vector2(row.end.x - 14 - Gfx.text_w(Gfx.heading(), ps, 14), row.position.y + 23), ps,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Gfx.GOOD)
		y += 36
		if y > lr.end.y - 40:
			break
	# the Cleaner
	var ci := es.size() - 1
	var cr := Rect2(596, TOP + 8, W - 32 - 596, 196)
	_panel(cr, "THE CLEANER", "makes the crew's trail go cold")
	var on: bool = sel[tab] == ci
	var br := Rect2(cr.position.x + 8, cr.position.y + 40, cr.size.x - 16, cr.size.y - 48)
	_hits.append([br, ci])
	if on:
		Gfx.rrect(self, br, Color(1, 1, 1, 0.05), 5, Color(Gfx.GOLD, 0.8), 1)
	var x := br.position.x + 16
	draw_string(Gfx.font(), Vector2(x, br.position.y + 26), "HEAT NOW", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	_heat_bars(Vector2(x, br.position.y + 38), prog.heat, 30.0, 16.0)
	draw_string(Gfx.font(), Vector2(x, br.position.y + 84), Progression.HEAT_RULES[prog.heat], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT)
	draw_string(Gfx.font(), Vector2(x, br.position.y + 104), "Payout ×%.1f at this Heat. Some crews keep it high on purpose." % (1.0 + 0.1 * prog.heat),
		HORIZONTAL_ALIGNMENT_LEFT, br.size.x - 32, 11, Gfx.TEXT_DIM)
	var price: int = prog.cleaner_price()
	var px := br.end.x - 16
	if prog.heat > 0:
		var ps := Progression.money(price)
		draw_string(Gfx.heading(), Vector2(px - Gfx.text_w(Gfx.heading(), ps, 24), br.position.y + 56), ps, HORIZONTAL_ALIGNMENT_LEFT, -1, 24,
			Gfx.GOLD if price <= prog.crew_fund else Color(Gfx.DANGER, 0.85))
		var t := "HEAT -1"
		draw_string(Gfx.font(), Vector2(px - Gfx.text_w(Gfx.font(), t, 10), br.position.y + 26), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	else:
		var t := "ALL QUIET"
		draw_string(Gfx.heading(), Vector2(px - Gfx.text_w(Gfx.heading(), t, 18), br.position.y + 52), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Gfx.GOOD)
	# terms + history
	var hr := Rect2(596, TOP + 216, W - 32 - 596, BOTTOM - TOP - 216)
	_panel(hr, "RECENT JOBS", "the fence takes %d%% of every gross" % roundi(Progression.FENCE_CUT * 100))
	var hy := hr.position.y + 52
	if prog.history.is_empty():
		draw_string(Gfx.font(), Vector2(hr.position.x + 18, hy + 4), "No jobs yet. Pick a contract.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Color(Gfx.TEXT_DIM, 0.8))
	for h in prog.history:
		var res: String = h["result"]
		var col: Color = Gfx.GOOD if res == "won" else (Gfx.DANGER if res == "busted" else Gfx.TEXT_DIM)
		var tag: String = {"won": "PAID", "busted": "BUSTED", "out": "WALKED"}.get(res, res.to_upper())
		Gfx.rrect(self, Rect2(hr.position.x + 18, hy - 12, 62, 18), Color(col, 0.14), 9)
		Gfx.text_c(self, Gfx.bold(), Vector2(hr.position.x + 49, hy - 3), tag, 9, col)
		var nm := String(h["level"]).get_slice(". ", 1) if String(h["level"]).contains(". ") else String(h["level"])
		draw_string(Gfx.font(), Vector2(hr.position.x + 92, hy + 1), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT)
		var amt := Progression.money(int(h["net"])) if res == "won" else "—"
		draw_string(Gfx.heading(), Vector2(hr.end.x - 100 - Gfx.text_w(Gfx.heading(), amt, 14), hy + 2), amt, HORIZONTAL_ALIGNMENT_LEFT, -1,
			14, Gfx.GOLD if res == "won" else Gfx.TEXT_DIM)
		_heat_bars(Vector2(hr.end.x - 84, hy - 7), int(h["heat"]), 10.0, 8.0)
		hy += 30
		if hy > hr.end.y - 10:
			break
