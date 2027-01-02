extends Control
## The hideout between heists, as a tabbed menu (docs/PROGRESSION.md 2):
##   CONTRACTS (pick a heist, Heat)  INTEL (per-contract tablet intel, Crew Fund)
##   ARMORY (buy gadgets, build loadouts)  WORKSHOP (tools)  ECHO LAB (echo-tech)
##   CREW (your perks: one point per Crew Rank)  WARDROBE (your look, Personal Cut)
##   FENCE (sell, the Cleaner, recent jobs)
## Keyboard: Q / E tabs, W A S D move, ENTER use, ESC back. Mouse: hover + click.
## Drawn in code with the same look as the HUD (gfx.gd).

## The canvas the menu lays out to: the 1152 x 648 design, or on a phone (Ui.compact) the
## screen itself, about 844 x 390. A phone keeps every tab's own layout at the screen's width
## and scrolls its content area under a short header (C_TOP): drag to scroll, tap to pick.
var W := 1152.0
var H := 648.0
const C_TOP := 92.0           # a phone: the header (title + wallet, then the tabs) ends here
const TABS := ["Contracts", "Intel", "Armory", "Workshop", "Echo Lab", "Crew", "Wardrobe", "Fence", "Jobs"]
const T_CONTRACTS := 0
const T_INTEL := 1
const T_ARMORY := 2
const T_WORKSHOP := 3
const T_LAB := 4
const T_CREW := 5
const T_WARDROBE := 6
const T_FENCE := 7
const T_JOBS := 8             # game modes: daily, weekly, crime spree, modifiers (modes_ui.gd)
const Lounge := preload("res://scripts/hideout_lounge.gd")
const Board := preload("res://scripts/modes_ui.gd")
const TOP := 132.0            # content area
const ARM_COLS := 4           # Armory supply grid
const WS_COLS := 7            # Workshop grid (tools + gadget Mk II upgrades)
const BOTTOM := 586.0           # content ends here: S2 of air, then the footer (Ui.footer)

var prog                       # Progression
var tab := 0
var sel := [0, 0, 0, 0, 0, 0, 0, 0, 0]
var intel_level := 0           # INTEL: which contract the intel is for
var board                      # JOBS: the game modes (modes_ui.gd)
var lounge                     # INTEL / CREW / WARDROBE drawing + the wardrobe's 3D preview (hideout_lounge.gd)
var seat := 0                  # Armory: whose loadout
var _t0 := 0.0
var _toast := ""
var _toast_t := -10.0
var _toast_bad := false
var _hits: Array = []          # [Rect2, entry index] from the last draw (mouse)
var _tab_hits: Array = []
var _foot: Array = []          # the footer's hints as drawn (a PC: a click on "Back" is Esc)
var _code_at_open := 0
var scroll := 0.0              # a phone: how far the content area is scrolled (content px)
var _press := Vector2.INF      # a phone: where the finger came down (a tap acts on release)
var _dragged := false
var _synth := false            # the release's click, replayed through handle()
var _follow := false           # a key moved the selection: scroll it into view
var content_end := BOTTOM      # a phone: where the tab's content ends (it stacks taller than the design)
const C_GAP := 12.0            # a phone: the gap between cards and panels
const C_CARD_COLS := 3         # a phone: contract cards per row
const NARROW_W := 760.0        # a phone narrower than this (568 x 320): side-by-side panels stack
const C_WS_COLS := 5           # a phone: Workshop cards per row


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	lounge = Lounge.new()
	lounge.ui = self
	add_child(lounge)
	board = Board.new()
	board.ui = self
	add_child(board)
	Gfx.keep_centered(self)     # any aspect: the 16:9 hideout centred, its backdrop to the edges


func open(t := -1) -> void:
	if t >= 0:
		tab = t
	visible = true
	_t0 = Gfx.now()
	_toast = ""
	var crew := _crew_seats()
	seat = crew[0] if not crew.has(seat) else seat
	_code_at_open = hash([prog.local_code(_crew_seats().size()), prog.local_kits(_crew_seats().size())])
	intel_level = prog.game.level_index if prog.game.state_name() in ["BRIEFING", "WON", "FAILED", "OUT_OF_TURNS"] \
		else prog.game.choice_job(prog.game.hud.title_sel)


## Closing from a fresh briefing applies a changed loadout by reloading the heist.
func close() -> void:
	visible = false
	var g = prog.game
	if g.state_name() == "BRIEFING" and g.recordings.is_empty() and prog.is_boss() \
			and hash([prog.local_code(_crew_seats().size()), prog.local_kits(_crew_seats().size())]) != _code_at_open:
		prog._sync_intel(g.level_index)
		prog.sync_gear(_crew_seats().size())
		g.with_level_arg(g.level_index, func(a: int) -> void: g.net.request("level", a))


func _process(_d: float) -> void:
	if visible:
		queue_redraw()


func _crew_seats() -> Array:
	var g = prog.game
	var out: Array = []
	var ps: Array = g.net.occupied() if g.net.active else g.players
	for p in ps:
		if Gfx.SEATS.find(p) < 4:      # (the Rush takes six, a heist four: no kit for the others)
			out.append(Gfx.SEATS.find(p))
	if out.is_empty():
		out = [0]
	return out


func toast(s: String, bad := false) -> void:
	_toast = s
	_toast_t = Gfx.now()
	_toast_bad = bad
	if prog.game:
		prog.game._play_ui("ui_error" if bad else "ui_toast")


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
			for k in ["seat", "tool0", "tool1", "slot0", "slot1", "slot2", "echo", "cell"]:
				out.append({"kind": k})
			return out
		T_WORKSHOP:
			var out: Array = []
			for it in _on_sale(Progression.items_in("tool")) + _on_sale(Progression.items_in("upgrade")):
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
	if Ui.compact:
		return {T_CONTRACTS: mini(C_CARD_COLS, prog.game.job_choices().size()), T_WORKSHOP: C_WS_COLS, T_LAB: 5, T_CREW: 2}.get(t, 1)
	return {T_CONTRACTS: prog.game.job_choices().size(), T_WORKSHOP: WS_COLS, T_LAB: 5, T_CREW: 2}.get(t, 1)


# ---------------------------------------------------------------- input

func handle(event: InputEvent) -> void:
	if Ui.compact and not _synth and _compact_input(event):
		return
	if (event is InputEventKey or event is InputEventJoypadButton) and event.pressed:
		_follow = true
	if tab == T_JOBS and _handle_jobs(event):
		return
	if tab in [T_INTEL, T_WARDROBE] and lounge.handle(event):
		return
	var es := entries(tab)
	sel[tab] = clampi(sel[tab], 0, maxi(es.size() - 1, 0))
	if event is InputEventMouseMotion:
		for h in _hits:
			if (h[0] as Rect2).has_point(_to_local(event.position)):
				if sel[tab] != h[1]:
					prog.game._play_ui("ui_hover")
				sel[tab] = h[1]
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var p := _to_local(event.position)
		var fk := Ui.hint_key_at(_foot, p)
		if fk > 0:
			Ui.send_key(fk)       # the footer's hints: "Back" is Esc
			return
		for i in _tab_hits.size():
			if (_tab_hits[i] as Rect2).has_point(p):
				_set_tab(i)
				return
		for h in _hits:
			if (h[0] as Rect2).has_point(p):
				sel[tab] = h[1]
				var e: Dictionary = es[h[1]]
				if String(e["kind"]).begins_with("slot") and p.x > (h[0] as Rect2).end.x - 96:
					_activate(e)        # the charge pips: one more charge
				elif e["kind"] in ["seat", "tool0", "tool1", "slot0", "slot1", "slot2", "echo", "icontract"]:
					_change(e, -1 if p.x < (h[0] as Rect2).get_center().x else 1)
				else:
					_activate(e)
				return
		return
	var k := -1
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		prog.game.open_esc_menu("hideout" if _walked() else "hideout_menu")     # the gamepad's Menu button
		return
	if event is InputEventKey and event.pressed:
		k = event.physical_keycode
	elif event is InputEventJoypadButton and event.pressed:
		k = {JOY_BUTTON_DPAD_UP: KEY_W, JOY_BUTTON_DPAD_DOWN: KEY_S, JOY_BUTTON_DPAD_LEFT: KEY_A, JOY_BUTTON_DPAD_RIGHT: KEY_D,
			JOY_BUTTON_A: KEY_ENTER, JOY_BUTTON_B: KEY_ESCAPE if _walked() else KEY_H, JOY_BUTTON_LEFT_SHOULDER: KEY_Q,
			JOY_BUTTON_RIGHT_SHOULDER: KEY_E, JOY_BUTTON_START: KEY_O}.get(event.button_index, -1)
	if k < 0:
		return
	var cols := _cols(tab)
	var n := es.size()
	if tab == T_ARMORY and k in [KEY_W, KEY_S, KEY_A, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT] and _armory_nav(es, k):
		prog.game._play_ui("lever", -14.0, 1.6)
		return
	match k:
		KEY_ESCAPE:
			if _walked():
				close()         # a station's tab: back to walking the print shop
			else:
				prog.game.open_esc_menu("hideout_menu")     # the top layer: Resume / Settings / Leave / Exit game
		KEY_H:
			close()
		KEY_O:
			GameSettings.inst().open_menu()     # settings hook
		KEY_Q, KEY_PAGEUP:
			_set_tab(posmod(tab - 1, TABS.size()))
		KEY_E, KEY_TAB, KEY_PAGEDOWN:
			_set_tab(posmod(tab + 1, TABS.size()))
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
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


## Opened from a station of the walkable hideout (Esc steps back to walking, not to the Esc menu).
func _walked() -> bool:
	var hw = prog.game.get("hideout_world")
	return hw != null and hw.active


## Armory: the supply is a grid (W A S D move in it, D off its right edge / S off its
## bottom goes to the loadout list); the loadout is a list (W S move, A D change).
func _armory_nav(es: Array, k: int) -> bool:
	var nbuy := es.filter(func(e): return e["kind"] == "buy").size()
	var i: int = sel[tab]
	if i < nbuy:
		match k:
			KEY_A, KEY_LEFT: sel[tab] = maxi(i - 1, 0)
			KEY_D, KEY_RIGHT: sel[tab] = nbuy if i % ARM_COLS == ARM_COLS - 1 or i == nbuy - 1 else i + 1
			KEY_W, KEY_UP: sel[tab] = maxi(i - ARM_COLS, i % ARM_COLS)
			KEY_S, KEY_DOWN: sel[tab] = i + ARM_COLS if i + ARM_COLS < nbuy else nbuy
		return true
	match k:
		KEY_W, KEY_UP:
			sel[tab] = i - 1 if i > nbuy else nbuy - 1
			return true
		KEY_S, KEY_DOWN:
			sel[tab] = mini(i + 1, es.size() - 1)
			return true
	return false


## Screen -> the menu's content space (a phone: the scrolled content area; the tab hit rects
## are kept in the same space).
func _to_local(p: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * p - Vector2(0, _cy())


## A phone: content y -> screen y offset (the content's TOP sits under the short header).
func _cy() -> float:
	return (C_TOP + 6.0 - TOP - scroll) if Ui.compact else 0.0


## A phone: how far the content can scroll (its bottom, plus room to lift the last row clear
## of the corner Back button, or of the strip it sits on under touch).
func _max_scroll() -> float:
	var foot := _foot_h()
	return maxf(0.0, content_end + (12.0 + foot if foot > 0.0 else 60.0) - TOP - (H - C_TOP - 6.0)) if Ui.compact else 0.0


## A phone under touch: the bottom strip the corner "‹ Back" button sits on (TouchBack.rect: 8 px
## over the safe area's bottom, 44 px tall, 8 px of air above), a solid plate the content scrolls
## under, so the button never covers a tile (it sat on the Jobs tab's first modifier until you
## scrolled). 0 without touch (a PC's compact window keeps its full height).
func _foot_h() -> float:
	return TouchBack.foot_h(Vector2(W, H))


## A phone: a finger drags the content to scroll it; a tap (no drag) acts on release, as a
## click. Hover does nothing (no pointer). Returns true when the event is used up here.
func _compact_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if event.pressed:
				scroll = clampf(scroll + (-48.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 48.0), 0.0, _max_scroll())
			return true
		if event.button_index != MOUSE_BUTTON_LEFT:
			return false
		if event.pressed:
			_press = event.position
			_dragged = false
			return true
		var was := _press
		_press = Vector2.INF
		var foot := _foot_h()
		if foot > 0.0 and was != Vector2.INF and (get_global_transform_with_canvas().affine_inverse() * was).y > H - foot:
			return true     # (a tap on the Back strip: the content scrolled under it isn't there)
		if was != Vector2.INF and not _dragged:
			var click: InputEventMouseButton = event.duplicate()
			click.pressed = true
			click.position = was
			_synth = true
			handle(click)
			_synth = false
		return true
	if event is InputEventMouseMotion:
		if _press != Vector2.INF and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			if _dragged or event.position.distance_to(_press) > 10.0:
				_dragged = true
				scroll = clampf(scroll - event.relative.y, 0.0, _max_scroll())
		return true
	return false


func _set_tab(t: int) -> void:
	tab = t
	_t0 = Gfx.now() - 0.15
	prog.game._play_ui("ui_swipe", 0.0, 1.0)
	prog.game._play_ui("ui_tab")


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
				if DemoMode.active():
					toast(DemoMode.LOCKED_MSG + " Opening the updates page.", true)
					DemoMode.open_store()
					return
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
			prog.game._play_ui("purchase")
			toast("Bought %s  ·  %s" % [Progression.item(id)["name"], Progression.money(-int(Progression.item(id)["price"]))])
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
				toast("The Cleaner did their job. Heat −1.")
		"cell":
			_change(e, 1)
		"slot0", "slot1", "slot2":
			if not _boss_or_toast():
				return
			if prog.loadout_locked():
				toast("The loadout is locked mid-heist. Restart the heist (R) to change it.", true)
				return
			var sk := int(String(e["kind"]).right(1))
			var sl: Array = prog.loadout["seats"][seat]["kit"][sk]
			if sl[0] == "":
				_change(e, 1)
				return
			var why: String = prog.change_slot_n(seat, sk, 1)
			if why != "":
				# full: wrap back to one charge
				sl[1] = 1
				prog.save()
				toast("%s: back to 1 charge.  (%s)" % [Gadgets.def(sl[0])["name"], why])
			else:
				toast("%s ×%d" % [Gadgets.def(sl[0])["name"], int(sl[1])])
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
	if k not in ["tool0", "tool1", "slot0", "slot1", "slot2", "echo", "cell"]:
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
		"slot0", "slot1", "slot2":
			var sk := int(k.right(1))
			if prog.slot_choices(seat, sk).size() <= 1 and prog.loadout["seats"][seat]["kit"][sk][0] == "":
				toast("No gadgets in stock: buy some on the left.", true)
				return
			if not prog.cycle_slot(seat, sk, dir):
				toast("Nothing else fits: kit capacity %d." % prog.kit_cap(), true)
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
	Gfx.font_context(get_instance_id())     # (its own shaped-text cache: Gfx.font_context)
	_draw_body()
	Gfx.font_context_end()


func _draw_body() -> void:
	_hits.clear()
	_tab_hits.clear()
	if Ui.compact:
		W = size.x
		H = size.y
		scroll = clampf(scroll, 0.0, _max_scroll())     # (last frame's content height)
	content_end = BOTTOM
	var a := Ui.ease_out((Gfx.now() - _t0) / Ui.MED)
	Ui.backdrop(self, Gfx.bleed(self, Rect2(0, 0, W, H)))
	if not Ui.compact:
		_draw_header()
		_draw_tabs()
	var es := entries(tab)
	sel[tab] = clampi(sel[tab], 0, maxi(es.size() - 1, 0))
	draw_set_transform(Vector2(0, (1.0 - a) * 12.0 + _cy()))
	match tab:
		T_CONTRACTS: _draw_contracts(es)
		T_INTEL: lounge.draw_intel(es)
		T_ARMORY: _draw_armory(es)
		T_WORKSHOP: _draw_grid_shop(es, "tool")
		T_LAB: _draw_grid_shop(es, "echo")
		T_CREW: lounge.draw_crew(es)
		T_WARDROBE: lounge.draw_wardrobe(es)
		T_FENCE: _draw_fence(es)
		T_JOBS: board.draw()
	draw_set_transform(Vector2.ZERO)
	if a < 1.0:     # the new tab fades in over the backdrop
		draw_rect(Rect2(0, TOP - 4 + _cy(), W, BOTTOM - TOP + 8), Color(Ui.INK_0, (1.0 - a) * 0.85))
	if Ui.compact:
		scroll = clampf(scroll, 0.0, _max_scroll())     # (this frame's content height: for the next frame)
		_follow_sel()
		var foot := _foot_h()
		if foot > 0.0:      # the corner Back's strip: the content scrolls under it
			if scroll < _max_scroll() - 1.0:
				Ui.vfade(self, Rect2(0, H - foot - 14.0, W, 14), Color(0, 0, 0, 0.45), true)
			draw_rect(Rect2(0, H - foot, W, foot), Ui.INK_0)
			draw_line(Vector2(0, H - foot), Vector2(W, H - foot), Color(1, 1, 1, 0.06), 1.0)
		_draw_header_compact()
		_draw_tabs()
	_draw_footer()


## A phone: a key or pad moved the selection: scroll its card into view.
func _follow_sel() -> void:
	if not _follow:
		return
	_follow = false
	var view := Rect2(0, TOP - 6.0 + scroll, W, H - C_TOP - 6.0 - _foot_h())
	for h in _hits:
		if h[1] == sel[tab]:
			var r: Rect2 = h[0]
			if r.position.y < view.position.y:
				scroll = clampf(r.position.y - TOP + 6.0 - 8.0, 0.0, _max_scroll())
			elif r.end.y > view.end.y:
				scroll = clampf(r.end.y - (TOP - 6.0) - view.size.y + 8.0, 0.0, _max_scroll())
			return


## A phone: one short header over the scrolled content: the title and the wallet on one
## row, the tabs under it (44 px to tap), on a solid plate the content scrolls under.
func _draw_header_compact() -> void:
	draw_rect(Rect2(0, 0, W, C_TOP), Ui.INK_0)
	if scroll > 1.0:
		Ui.vfade(self, Rect2(0, C_TOP, W, 14), Color(0, 0, 0, 0.45))
	Ui.display(self, Vector2(16, 32), "Hideout", 24, Gfx.TEXT)
	var x := W - 16.0
	var parts: Array = [["HEAT", str(prog.heat), Gfx.GOLD.lerp(Gfx.DANGER, prog.heat / 5.0) if prog.heat > 0 else Gfx.TEXT],
		["RANK", str(prog.rank()), Gfx.TEXT]]
	if tab == T_WARDROBE:
		parts.append(["YOUR CUT", Progression.money(prog.personal), Gfx.GHOST_TINT])
	else:
		parts.append(["CREW FUND", Progression.money(prog.crew_fund), Gfx.GOLD])
	for pt in parts:
		var vw := Gfx.text_w(Gfx.display(), pt[1], 20)
		x -= vw
		Ui.display(self, Vector2(x, 31), pt[1], 20, pt[2])
		x -= 8.0 + Ui.eyebrow_w(pt[0], 11)
		Ui.eyebrow(self, Vector2(x, 26), pt[0], Gfx.TEXT_DIM, 11)
		x -= 22.0
	if prog.game.net.active:
		var s := "SEAT %s%s" % [Gfx.SEATS[prog.game.net.local_idx], "  ·  HOST" if prog.game.net.is_host else ""]
		var bx := 16.0 + Gfx.text_w(Gfx.display(), "Hideout", 24) + 16.0 + Ui.eyebrow_w(s, 11) / 2.0 + 8.0
		if bx + Ui.eyebrow_w(s, 11) / 2.0 + 16.0 < x:
			Ui.badge(self, Vector2(bx, 24), s, Gfx.TEXT_DIM, 11)


func _draw_header() -> void:
	var tw := Ui.header(self, Vector2(32, 34), "THE PRINT SHOP", "HIDEOUT")
	if prog.game.net.active:
		var s := "ONLINE  ·  SEAT %s%s" % [Gfx.SEATS[prog.game.net.local_idx], "  ·  HOST" if prog.game.net.is_host else ""]
		Ui.badge(self, Vector2(32 + tw + 24 + Ui.eyebrow_w(s) / 2.0 + 8, 56), s, Gfx.TEXT_DIM)
	# wallet, right-aligned stats
	var x := W - 32.0
	x = _chip_heat(x, prog.heat)
	x = _chip_rank(x)
	if tab == T_WARDROBE:     # the wardrobe spends your own cut; everything else the crew's fund
		_chip(x, "YOUR CUT", Progression.money(prog.personal), Gfx.GHOST_TINT)
	else:
		_chip(x, "CREW FUND", Progression.money(prog.crew_fund), Gfx.GOLD)


func _chip(right: float, label: String, value: String, col: Color) -> float:
	var x := Ui.stat(self, right, 34, label, value, col)
	draw_rect(Rect2(x - 20, 24, 1, 42), Color(1, 1, 1, 0.08))
	return x - 40


func _chip_rank(right: float) -> float:
	var w := 150.0
	var x := right - w
	var rk: int = prog.rank()
	var lo := Progression.rep_for_rank(rk)
	var hi := Progression.rep_for_rank(rk + 1)
	Ui.eyebrow(self, Vector2(x, 34), "CREW RANK")
	Ui.display(self, Vector2(x, 62), str(rk), 26, Gfx.TEXT)
	var bx := x + Gfx.text_w(Gfx.display(), str(rk), 26) + 10
	if rk >= 50:     # the rank cap
		Ui.meter(self, Rect2(bx, 56, right - bx, 4), 1.0, Gfx.GOLD, Color(1, 1, 1, 0.1), true)
		Ui.eyebrow(self, Vector2(bx, 51), "MAX RANK", Gfx.GOLD, 11)
	else:
		# progress inside this rank (the same numbers as the receipt), so the text matches the bar
		Ui.meter(self, Rect2(bx, 56, right - bx, 4), float(prog.rep - lo) / maxf(hi - lo, 1), Gfx.GOLD, Color(1, 1, 1, 0.1), true)
		draw_string(Gfx.font(), Vector2(bx, 51), "%s / %s rep" % [Ui.num(prog.rep - lo), Ui.num(hi - lo)], HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Gfx.TEXT_DIM.lightened(0.1))
	draw_rect(Rect2(x - 20, 24, 1, 42), Color(1, 1, 1, 0.08))
	return x - 40


func _chip_heat(right: float, lv: int) -> float:
	var vs := str(lv)
	var w := Gfx.text_w(Gfx.display(), vs, 26) + 10 + Ui.heat_pips_w()
	var x := right - w
	Ui.eyebrow(self, Vector2(x, 34), "HEAT")
	Ui.display(self, Vector2(x, 62), vs, 26, Gfx.TEXT if lv == 0 else Gfx.GOLD.lerp(Gfx.DANGER, lv / 5.0))
	Ui.heat_pips(self, Vector2(x + Gfx.text_w(Gfx.display(), vs, 26) + 10, 52), lv, 1.0)
	draw_rect(Rect2(x - 20, 24, 1, 42), Color(1, 1, 1, 0.08))
	return x - 40


func _heat_bars(p: Vector2, lv: int, scale: float) -> void:
	Ui.heat_pips(self, p, lv, scale)


func _draw_tabs() -> void:
	var locked: Array = [T_LAB] if prog.rank() < Progression.LAB_RANK else []
	if Ui.compact:      # a phone: labels only, each tab 44 px tall to tap; kept in content space
		_tab_hits = Ui.tabs(self, 22.0, 72.0, TABS, tab, "hideout_tabs", locked, 0.0, Gfx.bleed(self, Rect2(0, 0, W, H)), [], false, _nudges(),
			_tab_gap(locked))
		for i in _tab_hits.size():
			var r: Rect2 = _tab_hits[i]
			_tab_hits[i] = Rect2(r.position.x, 48.0 - _cy(), r.size.x, 44.0)
		return
	_tab_hits = Ui.tabs(self, 32.0, 108.0, TABS, tab, "hideout_tabs", locked, 0.0, Gfx.bleed(self, Rect2(0, 0, W, H)), [], true, _nudges())


## A phone's tab row: the usual 32 px after each label, less on a narrow screen (568 px wide:
## Fence and Jobs ran off the right edge, out of reach) so every tab stays on screen.
func _tab_gap(locked: Array) -> float:
	var words := 0.0
	for t in TABS:
		words += Gfx.text_w(Gfx.heading(), String(t), 15)
	var room := Gfx.ui_size(self).x - 22.0 - 12.0
	for g in range(32, 13, -1):
		if words + g * TABS.size() + maxf(0.0, 26.0 - g) * locked.size() <= room:
			return float(g)
	return 14.0


## "What do I do next": tabs with something waiting get a small dot (an empty kit with money
## to spend, unspent crew perk points). Display only.
func _nudges() -> Array:
	var out: Array = []
	if _kit_empty() and prog.crew_fund > 0:
		out.append(T_ARMORY)
	if prog.perk_points() > prog.perk_spent():
		for it in Progression.items_in("perk"):     # (only when a perk can actually be switched on)
			if not prog.perks.has(it["id"]) and prog.perk_reason(it["id"]) == "":
				out.append(T_CREW)
				break
	return out


func _kit_empty() -> bool:
	for s in _crew_seats():
		var lo: Dictionary = prog.loadout["seats"][s]
		if not (lo["tools"] as Array).is_empty():
			return false
		for sl in lo["kit"]:
			if sl[0] != "" and int(sl[1]) > 0:
				return false
	return prog.loadout["echo"] == ""


## The contract card the crew should look at next: the next training heist while training
## lasts, then the hardest difficulty open to them. -1 when nothing is open.
func _next_pick(es: Array) -> int:
	var best := -1
	for i in es.size():
		var job: int = es[i]["level"]
		if not LevelGen.is_dealt(job):
			return i
		if prog.tier_unlocked(LevelGen.tier_of(job)):
			best = i
	return best


func _draw_footer() -> void:
	var keys := footer_keys()
	_draw_footer_keys(keys)


## The footer's key hints, [key, caption] (Ui.footer turns the keys into the pad's buttons).
func footer_keys() -> Array:
	var keys: Array = [["Q / E", "Tabs"], ["W A S D", "Move"]]
	var el := _enter_label()
	if el != "":       # (nothing to do on this entry: no ENTER hint with an empty caption)
		keys.append(["ENTER", el])
	if GameSettings.inst().using_pad:
		# a gamepad: Start opens the Esc menu (Settings is in it); B steps back to walking, or
		# leaves the hideout from its top layer (menu_glyph: ESC is B, O is Start)
		keys.append_array([["O", "Menu"], ["ESC", "Back" if _walked() else "Leave"]])
	else:
		keys.append_array([["O", "Settings"], ["ESC", "Back"]] if _walked() else [["H", "Leave"], ["ESC", "Menu"]])
	return keys


func _draw_footer_keys(keys: Array) -> void:
	var age := Gfx.now() - _toast_t
	if Ui.compact:      # a phone: no key hints (taps say it all; the corner chip is Back)
		if _toast != "":     # (on the Back strip under touch: beside the button, else just over the strip)
			var at := Vector2(W / 2.0, H - 34)
			var foot := _foot_h()
			if foot > 0.0:
				var sr := TouchLayout.safe_rect(Vector2(W, H), Touch.insets())
				var tw := Ui.toast_w(_toast)
				var left := sr.position.x + 12.0 + 120.0 + 12.0      # (the Back button: 88-120 px wide)
				at = Vector2(maxf(W / 2.0, left + tw / 2.0), H - foot / 2.0 - (H - sr.end.y) / 2.0)
				if at.x + tw / 2.0 > sr.end.x - 8.0:
					at = Vector2(W / 2.0, H - foot - 26.0)
			Ui.toast(self, at, _toast, Gfx.DANGER if _toast_bad else Gfx.GOOD, age)
		_foot = []
		return
	_foot = Ui.footer(self, Rect2(0, 592, W, 52), keys)
	if _toast != "":     # above the footer, on its own solid plate (never over the bottom row)
		var at := Vector2(W / 2.0, BOTTOM - 26) if tab != T_WARDROBE else Vector2(244, BOTTOM - 104)      # (the wardrobe: by the figure, not over the words about it)
		Ui.toast(self, at, _toast, Gfx.DANGER if _toast_bad else Gfx.GOOD, age)


func _enter_label() -> String:
	if tab == T_JOBS:
		return board.enter_label()
	var es := entries(tab)
	if es.is_empty():
		return ""
	var e: Dictionary = es[clampi(sel[tab], 0, es.size() - 1)]
	match e["kind"]:
		"contract": return "Take the job"
		"buy":
			if prog.owned.has(e["id"]) and not prog.is_consumable(e["id"]):
				return ""      # owned for good (tools, Mk II, echo-tech): nothing to buy here
			return "Buy"
		"intel": return "Buy intel"
		"icontract": return "Next contract"
		"perk": return "Toggle"
		"respec": return "Respec · free" if prog.perk_spent() > 0 else ""
		"wcat": return "Browse"
		"look":
			if prog.is_equipped(e["id"]):
				return ""
			if not prog.owns_cosmetic(e["id"]) and Cosmetics.item(e["id"]).get("earn", false):
				return ""          # earned, never bought (trophy shelf / game modes): the detail says how
			return "Wear" if prog.owns_cosmetic(e["id"]) else "Buy and wear"
		"tier": return "Upgrade"
		"slot0", "slot1", "slot2": return "+1 charge"
		"sell": return "Sell one"
		"cleaner": return "Pay the Cleaner" if prog.heat > 0 else ""
	return "Change"


func _panel(r: Rect2, title := "", sub := "") -> void:
	Ui.panel(self, r, 1, 1.0, Color(0, 0, 0, 0), Ui.R_LG)
	if r.position.y > 14.0 and not Ui.lite:     # a dossier folder tab: the crew's colours on the file
		var cols: Array = []
		if prog.game != null:
			for p in prog.game.players:
				cols.append(Gfx.PLAYER.get(String(p), Gfx.TEXT))
		Ui.dossier_tab(self, r, 1.0, cols)
	if title != "":
		Ui.eyebrow(self, r.position + Vector2(18, 26), title, Color(Gfx.GOLD, 0.85))
		var sw := r.size.x - 40 - Ui.eyebrow_w(title)
		if Ui.compact and Gfx.text_w(Gfx.font(), sub, 11) > sw:
			# a phone's narrow panel: the subtitle's first part ("A  ·  B"), or none, never cut off
			sub = sub.get_slice("  ·  ", 0)
			if Gfx.text_w(Gfx.font(), sub, 11) > sw:
				sub = ""
		if sub != "":
			draw_string(Gfx.font(), r.position + Vector2(18 + Ui.eyebrow_w(title) + 12, 26), sub,
				HORIZONTAL_ALIGNMENT_LEFT, sw, 11, Color(Gfx.TEXT_DIM, 0.75))


func _lock_glyph(c: Vector2, s: float, col: Color) -> void:
	Ui.lock(self, c, s, col)


func _icon_tile(c: Vector2, id: String, size: float, col: Color, bg: Color) -> void:
	Ui.rrect(self, Rect2(c - Vector2(size, size) / 2.0, Vector2(size, size)), bg, 6, Color(1, 1, 1, 0.06), 1)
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

const C_CARD_H := 206.0       # contract cards; the focused one's details sit in the panel below

func _draw_contracts(es: Array) -> void:
	var n := es.size()
	var nxt := _next_pick(es)
	var gap := Ui.S4
	var cols := n
	var ch := C_CARD_H
	if Ui.compact:      # a phone: rows of three cards, then the detail and Heat stacked under them
		gap = C_GAP
		cols = mini(C_CARD_COLS, n)
		ch = 184.0
	var cw := (W - 64 - gap * (cols - 1)) / cols
	for i in n:
		var job: int = es[i]["level"]
		var on: bool = i == sel[tab]
		var r := Rect2(32 + (i % cols) * (cw + gap), TOP + 8 + (i / cols) * (ch + gap), cw, ch)
		_hits.append([r, i])
		if LevelGen.is_dealt(job):
			_difficulty_card(r, job, on)
		else:
			_training_card(r, job, on)
		if i == nxt:
			_next_ribbon(r, on, Gfx.GOOD if not LevelGen.is_dealt(job) else LevelGen.tier_color(LevelGen.tier_of(job)))
	# one detail panel for the focused card, Heat + kit summary beside it
	if Ui.compact:
		var cy0 := TOP + 8 + ceili(float(n) / cols) * (ch + gap) + 4.0
		var cdr := Rect2(32, cy0, W - 64, 230)
		if not es.is_empty():
			_contract_detail(cdr, int(es[clampi(sel[tab], 0, n - 1)]["level"]))
		_draw_status(Rect2(32, cdr.end.y + gap, W - 64, 200))
		content_end = cdr.end.y + gap + 200
		return
	var y0 := TOP + 8 + C_CARD_H + Ui.S5
	var side := 360.0
	var dr := Rect2(32, y0, W - 64 - side - Ui.S4, BOTTOM - y0)
	if not es.is_empty():
		_contract_detail(dr, int(es[clampi(sel[tab], 0, n - 1)]["level"]))
	_draw_status(Rect2(dr.end.x + Ui.S4, y0, side, BOTTOM - y0))


## The focused contract, in full, in two columns: a blueprint of the heist on the left (sealed
## for dealt jobs: every deal is a fresh layout), and on the right its name, a one-line pitch,
## what's waiting inside (threat and device chips), then par, crew and the crew's record.
## Training shows its place on the four-heist path; dealt jobs how the take is worked out.
func _contract_detail(r: Rect2, job: int) -> void:
	var x := r.position.x + 24
	var dealt := LevelGen.is_dealt(job)
	var t := LevelGen.tier_of(job) if dealt else 0
	var T: Dictionary = LevelGen.tier_info(t) if dealt else {}
	var lv: Dictionary = {} if dealt else prog.game.levels[job]
	var accent: Color = LevelGen.tier_color(t) if dealt else Gfx.GOOD
	var n_train: int = prog.game.levels.size()
	if dealt:
		_panel(r, String(T["tag"]).to_upper(), "New layout every time  ·  %s" % Ui.cap(String(T["blurb"])))
	else:
		_panel(r, "TRAINING", "Hand-built heist %d of %d" % [job + 1, n_train])
	draw_rect(Rect2(r.position.x + 1, r.position.y + 12, 2, r.size.y - 24), Color(accent, 0.6))
	var hy := r.position.y + 26
	# header right: the training path (done / this one / still to come), or bought intel
	if not dealt:
		var sx := r.end.x - 24 - n_train * 30 + 6
		Ui.eyebrow(self, Vector2(sx - 12 - Ui.eyebrow_w("PATH"), hy), "PATH", Color(Gfx.TEXT_DIM, 0.8))
		if job + 1 < n_train and prog.game.best_stars(job) <= 0:      # (they look like buttons: say why they aren't yet)
			var why := "Finish heist %d to open %d" % [job + 1, job + 2]
			draw_string(Gfx.font(), Vector2(sx - 30 - Ui.eyebrow_w("PATH") - Gfx.text_w(Gfx.font(), why, 12), hy), why, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT_DIM, 0.9))
		for i in n_train:
			var c := Vector2(sx + i * 30 + 12, hy - 4)
			var done: bool = prog.game.best_stars(i) > 0
			var pr := Rect2(c - Vector2(12, 12), Vector2(24, 24))
			if i == job:
				Ui.rrect(self, pr, Color(Gfx.GOOD, 0.2), 7, Gfx.GOOD, 2)
				Gfx.text_c(self, Gfx.bold(), c, str(i + 1), 12, Gfx.TEXT)
			elif done:
				Ui.rrect(self, pr, Color(Gfx.GOOD, 0.75), 7)
				Ui.check(self, c, 4.5, Color(0.04, 0.06, 0.05), 2.0)
			else:
				Ui.rrect(self, pr, Color(1, 1, 1, 0.04), 7, Color(1, 1, 1, 0.12), 1)
				Gfx.text_c(self, Gfx.bold(), c, str(i + 1), 12, Color(Gfx.TEXT_DIM, 0.8))
	else:
		var ni: int = prog.intel_for(job).size()
		if ni > 0 and prog.tier_unlocked(t):
			var s := "INTEL ×%d BOUGHT" % ni
			Ui.badge(self, Vector2(r.end.x - 24 - (Ui.eyebrow_w(s, 10) + 16.0) / 2.0, hy - 4), s, Gfx.GOOD, 10)

	# ---- left: the blueprint
	var tr := Rect2(x, r.position.y + 46, 244, r.size.y - 46 - 20)
	Ui.rrect(self, tr, Color(0.03, 0.06, 0.1, 0.9), Ui.R_MD, Color(0.55, 0.75, 1.0, 0.16), 1)
	Ui.blueprint(self, tr.grow(-1), 0.05)
	var tex: Texture2D = null if dealt else Ui.map_thumb(lv)
	if tex != null:
		var ts := Vector2(tex.get_size())
		var k := minf((tr.size.x - 24) / ts.x, (tr.size.y - 40) / ts.y)
		var mr := Rect2(tr.get_center() - ts * k / 2.0 + Vector2(0, -8), ts * k)
		draw_texture_rect(tex, mr, false)
		var leg := [[Gfx.PLAYER["A"], "Start"], [Gfx.GOLD, "Loot"], [Gfx.GOOD, "Exit"]]
		var lx := tr.position.x + 12
		for e in leg:
			draw_rect(Rect2(lx, tr.end.y - 17, 8, 8), e[0])
			draw_string(Gfx.font(), Vector2(lx + 13, tr.end.y - 9), e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT_DIM, 0.9))
			lx += 13 + Gfx.text_w(Gfx.font(), e[1], 12) + 16
	else:
		# sealed: faint rooms that change with the difficulty, under a stamp
		var rng := RandomNumberGenerator.new()
		rng.seed = 1000 + t
		var cols: int = int(T["cols"][1]) if dealt else 3
		var inner := tr.grow(-18)
		inner.size.y -= 10
		var cwid := inner.size.x / cols
		for i in cols:
			var hgt := inner.size.y * rng.randf_range(0.45, 0.95)
			var rr := Rect2(inner.position.x + i * cwid + 3, inner.end.y - hgt, cwid - 6, hgt)
			Ui.rrect(self, rr, Color(0.55, 0.75, 1.0, 0.05), 3, Color(0.55, 0.75, 1.0, 0.22), 1)
		var sc := tr.get_center() + Vector2(0, -4)
		var sw := Ui.eyebrow_w("SEALED") + 28.0
		var sr := Rect2(sc - Vector2(sw / 2.0, 15), Vector2(sw, 30))
		Ui.rrect(self, sr.grow(6), Color(0.03, 0.05, 0.08, 0.92), 10)     # clears the rooms behind the stamp
		Ui.rrect(self, sr, Color(0.03, 0.05, 0.08, 0.92), 6, Color(accent, 0.8), 1.5)
		Gfx.text_c(self, Gfx.caps(), sc, "SEALED", 12, accent)
		Gfx.text_c(self, Gfx.font(), Vector2(sc.x, tr.end.y - 16), "A fresh layout every deal", 12, Color(Gfx.TEXT_DIM, 0.9))

	# ---- right: name, pitch, chips, stats
	var rx := tr.end.x + 28
	var rw := r.end.x - 24 - rx
	var y := r.position.y + 70
	var name := String(T["name"]) if dealt else String(lv["name"]).get_slice(". ", 1)
	var fs := 24
	while fs > 16 and Gfx.text_w(Gfx.display(), name, fs) > rw:
		fs -= 1
	Ui.display(self, Vector2(rx, y), name, fs, Gfx.TEXT)
	if dealt and DemoMode.active() and not DemoMode.tier_ok(t):
		Ui.lock(self, Vector2(rx + 8, y + 34), 10, Color(Gfx.TEXT_DIM, 0.8))
		draw_string(Gfx.bold(), Vector2(rx + 26, y + 40), "In the full game", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Gfx.TEXT)
		draw_multiline_string(Gfx.font(), Vector2(rx, y + 68), "%s. The free demo has the training and Casing jobs. ENTER: get updates." % String(T["threats"]),
			HORIZONTAL_ALIGNMENT_LEFT, rw, 13, 3, Gfx.TEXT_DIM)
		return
	if dealt and not prog.tier_unlocked(t):
		Ui.lock(self, Vector2(rx + 8, y + 34), 10, Color(Gfx.TEXT_DIM, 0.8))
		draw_string(Gfx.bold(), Vector2(rx + 26, y + 40), "Opens at Crew Rank %d" % T["rank"], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Gfx.TEXT)
		draw_multiline_string(Gfx.font(), Vector2(rx, y + 68), "The crew is rank %d. Pull off jobs to earn rep." % prog.rank(),
			HORIZONTAL_ALIGNMENT_LEFT, rw, 13, 2, Gfx.TEXT_DIM)
		return
	var pitch := ""
	if dealt:
		pitch = "%s. Every deal is a new heist; the dossier opens at the briefing." % String(T["threats"])
	else:
		pitch = String(lv["hint"]).trim_prefix("Intel: ").get_slice("\n", 0)
		pitch = Ui.cap(pitch)
	draw_multiline_string(Gfx.font(), Vector2(rx, y + 24), pitch, HORIZONTAL_ALIGNMENT_LEFT, rw, 13, 2, Color(Gfx.TEXT_DIM, 0.95))
	# what's inside, as glyph + word chips (one row; the rest counted)
	var cy := r.position.y + 128
	var chips := _contract_chips(dealt, T, lv)
	var cx := rx
	for i in chips.size():
		var c: Array = chips[i]
		var w := Ui.tag_chip_w(c[0], c[1])
		var more := chips.size() - i
		if cx + w > rx + rw - (0.0 if more == 1 else 76.0):
			Ui.tag_chip(self, Vector2(cx, cy), "", "+%d more" % more, Gfx.TEXT_DIM)
			break
		Ui.tag_chip(self, Vector2(cx, cy), c[0], c[1], accent)
		cx += w + 8
	# stats
	var sy := r.end.y - 42
	var crew_n := _crew_seats().size()
	var par := LevelGen.par_loops(t, crew_n) if dealt else int(lv["par_solo"] if crew_n <= 1 and lv.has("par_solo") else lv["par"])
	var cols := [["PAR", "%d loops" % par], ["CREW", ("%s players" % String(T["crew_hint"]).replace("-", "–")) if dealt else "1–4 players"]]
	if dealt:     # the contract and Heat as two parts (the card's chip shows the contract alone)
		cols.append(["PAYOUT", "×%.1f" % (float(T["mult"]) * (1.0 + 0.1 * prog.heat))])
	cols.append(["RECORD", ""])
	var colw := rw / cols.size()
	for i in cols.size():
		var fx: float = rx + i * colw
		Ui.eyebrow(self, Vector2(fx, sy), cols[i][0], Color(Gfx.TEXT_DIM, 0.85))
		if cols[i][0] == "RECORD":
			var clears := int(prog.clears.get(str(job), 0))
			if dealt:     # a dealt tier: how often the crew cleared it (stars belong to one layout)
				draw_string(Gfx.bold(), Vector2(fx, sy + 24), ("Cleared ×%d" % clears) if clears > 0 else "Not yet", HORIZONTAL_ALIGNMENT_LEFT,
					colw - 8, 14, Gfx.TEXT if clears > 0 else Gfx.TEXT_DIM)
			else:
				Ui.stars(self, Vector2(fx + 7, sy + 19), prog.game.best_stars(job), 6.5, 18.0)
				if clears > 0:
					draw_string(Gfx.font(), Vector2(fx + 62, sy + 24), "×%d" % clears, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM.lightened(0.1))
		else:
			draw_string(Gfx.bold(), Vector2(fx, sy + 24), cols[i][1], HORIZONTAL_ALIGNMENT_LEFT, colw - 8, 14, Gfx.TEXT)
			if cols[i][0] == "PAYOUT" and prog.heat > 0:     # the card chip is the contract alone: say what's folded in
				draw_string(Gfx.font(), Vector2(fx + Gfx.text_w(Gfx.bold(), cols[i][1], 14) + 6, sy + 24), "with Heat", HORIZONTAL_ALIGNMENT_LEFT,
					-1, 12, Gfx.TEXT_DIM.lightened(0.1))


const DEVICE_WORDS := {
	"plate": ["plate", "Pressure plates"], "button": ["plate", "Buttons"], "lever": ["relay", "Levers"],
	"laser": ["laser", "Lasers"], "dualkey": ["key", "Key consoles"], "keypad": ["keypad", "Keypad"],
	"wheel_hub": ["wheel", "Vault wheel"], "vent": ["vent", "Vents"], "deadman": ["plate", "Dead-man plate"],
	"talk": ["talk", "Small talk"], "crate": ["crate", "Heavy crate"], "emitter": ["beam", "Light beam"],
	"twin": ["palm", "Palm scanner"], "reader": ["palm", "Card reader"], "tape": ["tape", "Tape deck"],
	"fuse": ["relay", "Fuse box"], "relay": ["relay", "Relays"], "radio": ["talk", "Radio"],
	"plate_door": ["plate", "Pressure plates"], "laser_plate": ["laser", "Lasers"], "keypad_door": ["keypad", "Keypads"],
	"relay_door": ["relay", "Relays"], "deadman_door": ["plate", "Dead-man plates"], "vent_lever": ["vent", "Vents"], "ledge_lever": ["vent", "Boost ledge"], "ledge": ["vent", "Boost ledge"],
	"breaker_laser": ["laser", "Breakers"], "wheel_vault": ["wheel", "Vault wheel"], "dualkey_vault": ["key", "Key consoles"],
	"plate_vault": ["plate", "Plate vault"],
}


## [glyph, word] chips for what's inside a contract: guards and cameras first, then devices.
func _contract_chips(dealt: bool, T: Dictionary, lv: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	var add := func(k: String) -> void:
		if DEVICE_WORDS.has(k) and not seen.has(DEVICE_WORDS[k][1]):
			seen[DEVICE_WORDS[k][1]] = true
			out.append(DEVICE_WORDS[k])
	if dealt:
		if int(T["guards"][1]) > 0:
			out.append(["guard", "Patrols" if float(T["smart"]) < 0.5 else "Sharp guards"])
		if int(T["cams"][1]) > 0:
			out.append(["camera", "Cameras"])
		for k in T["kinds"]:
			add.call(String(k))
		for k in T["vaults"]:
			add.call(String(k))
	else:
		if not (lv.get("guards", []) as Array).is_empty():
			out.append(["guard", "Guards"])
		if not (lv.get("cameras", []) as Array).is_empty():
			out.append(["camera", "Cameras"])
		var legend: Dictionary = lv.get("legend", {})
		for ch in legend:
			add.call(String(legend[ch].get("type", "")))
		for d in lv.get("devices", []):
			add.call(String(d.get("kind", "")))
	return out


func _detail_field(p: Vector2, label: String, value: String, w := -1.0) -> void:
	Ui.eyebrow(self, p, label, Color(Gfx.TEXT_DIM, 0.8))
	if value != "":
		draw_multiline_string(Gfx.font(), p + Vector2(0, 23), value, HORIZONTAL_ALIGNMENT_LEFT, w, 13, 4, Gfx.TEXT)


## A difficulty card: tier, name, one threat line and the take. The rest is in the detail panel.
## (The dossier stays sealed until the briefing: every deal is a fresh heist.)
func _difficulty_card(r: Rect2, job: int, on: bool) -> void:
	var t := LevelGen.tier_of(job)
	var T: Dictionary = LevelGen.tier_info(t)
	var accent := LevelGen.tier_color(t)
	var locked: bool = not prog.tier_unlocked(t)
	r = card(r, on, accent, ["contract", job], locked)
	var cw := r.size.x
	var x := r.position.x + 24
	var y := r.position.y + 34
	Ui.eyebrow(self, Vector2(x, y), String(T["tag"]).to_upper(), Color(accent, 0.95) if not locked else Color(Gfx.TEXT_DIM, 0.7))
	var mult := float(T["mult"])
	Ui.badge(self, Vector2(r.end.x - 44, y - 4), "×%.1f" % mult, accent if not locked else Gfx.TEXT_DIM, 10)
	Ui.tier_emblem(self, Vector2(x + 10, y + 30), t, 9.0, Color(accent, 0.9) if not locked else Color(1, 1, 1, 0.15))
	y += 44
	Ui.display(self, Vector2(x + 30, y), String(T["name"]), 28, Color(Gfx.TEXT, 0.55 if locked else 1.0))
	y += 34
	if locked:
		Ui.lock(self, Vector2(x + 6, y + 2), 8, Color(Gfx.TEXT_DIM, 0.8))
		draw_string(Gfx.font(), Vector2(x + 20, y + 7), DemoMode.LOCK_LINE if DemoMode.active() else "Crew rank %d" % T["rank"], HORIZONTAL_ALIGNMENT_LEFT, cw - 50, 13, Gfx.TEXT_DIM)
		if DemoMode.active():
			Ui.badge(self, Vector2(x + 76, r.end.y - 40), DemoMode.CTA_LABEL.to_upper(), Gfx.GOLD, 10)
		return
	draw_string(Gfx.font(), Vector2(x, y + 6), String(T["threats"]), HORIZONTAL_ALIGNMENT_LEFT, cw - 48, 13, Color(Gfx.TEXT_DIM, 0.95))
	var ni: int = prog.intel_for(job).size()
	if ni > 0:
		Ui.badge(self, Vector2(r.end.x - 50, r.end.y - 84), "INTEL ×%d" % ni, Gfx.GOOD, 10)
	y = r.end.y - 52
	_risk(Vector2(r.end.x - 24, y + 6), t + 1, accent)
	var hm: float = 1.0 + 0.1 * prog.heat
	var lo := roundi(1000 * mult * hm)
	var hi := roundi((1000 + LevelGen.extra_take(t)) * mult * hm * 1.5)
	Ui.eyebrow(self, Vector2(x, y + 6), "TAKE", Gfx.TEXT_DIM)
	var txt := "%s – %s" % [Progression.money(lo), Progression.money(hi)]
	# one size across the row (the widest card's), so the take figures line up
	var fs := 24
	while fs > 12 and Gfx.text_w(Gfx.display(), "%s – %s" % [Progression.money(roundi(1000 * 3.0 * hm)), Progression.money(roundi(6000 * 3.0 * hm * 1.5))], fs) > cw - 48:
		fs -= 1
	Ui.display(self, Vector2(x, y + 34), txt, fs, Gfx.GOLD)


## The first-run path: the next hand-made training heist.
func _training_card(r: Rect2, i: int, on: bool) -> void:
	var lv: Dictionary = prog.game.levels[i]
	r = card(r, on, Gfx.GOOD, ["training", i])
	var cw := r.size.x
	var x := r.position.x + 24
	var y := r.position.y + 34
	var eb := "TRAINING  ·  %d OF %d" % [i + 1, prog.game.levels.size()]
	var bs := "×%.1f" % Progression.contract_mult(i)
	var sub := "Hand-built"
	if x + Ui.eyebrow_w(eb) > r.end.x - 44 - Ui.badge_w(bs, 11) / 2.0 - 14.0:
		eb = "TRAINING"      # (a narrow card: the count moves down a line, never under the badge)
		sub = "Hand-built  ·  Heist %d of %d" % [i + 1, prog.game.levels.size()]
	Ui.eyebrow(self, Vector2(x, y), eb, Color(Gfx.GOOD, 0.95))
	Ui.badge(self, Vector2(r.end.x - 44, y - 4), bs, Gfx.GOOD, 11)
	y += 44
	var parts := String(lv["name"]).split(". ")
	var title: String = (parts[1] if parts.size() > 1 else lv["name"])
	var tsize := 28
	while tsize > 14 and Gfx.text_w(Gfx.display(), title, tsize) > cw - 48:
		tsize -= 1
	Ui.display(self, Vector2(x, y), title, tsize, Gfx.TEXT)
	y += 34
	draw_string(Gfx.font(), Vector2(x, y + 6), sub, HORIZONTAL_ALIGNMENT_LEFT, cw - 48, 13, Color(Gfx.TEXT_DIM, 0.95))
	y = r.end.y - 52
	_risk(Vector2(r.end.x - 24, y + 6), 1, Gfx.GOOD)
	Ui.eyebrow(self, Vector2(x, y + 6), "TAKE", Gfx.TEXT_DIM)
	var est := roundi(1000 * Progression.contract_mult(i) * (1.0 + 0.1 * prog.heat))
	Ui.display(self, Vector2(x, y + 34), Progression.money(est), 24, Gfx.GOLD)


## Heat (level, payout, what comes next) over a one-line summary of the kit the crew is bringing.
func _draw_status(r: Rect2) -> void:
	_panel(r, "HEAT", "Applies to every contract")
	var x := r.position.x + 24
	var y := r.position.y + 72
	draw_string(Gfx.heading(), Vector2(x, y + 6), str(prog.heat), HORIZONTAL_ALIGNMENT_LEFT, -1, 40,
		Gfx.GOLD.lerp(Gfx.DANGER, prog.heat / 5.0) if prog.heat > 0 else Gfx.TEXT)
	var hx := x + 44
	_heat_bars(Vector2(hx, y - 22), prog.heat, 1.3)
	draw_string(Gfx.font(), Vector2(hx, y + 4), "Payout ×%.1f" % (1.0 + 0.1 * prog.heat), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.GOLD)
	var nxt := "Maximum Heat: lockdown"
	if prog.heat < 5:
		var rule := String(Progression.HEAT_RULES[prog.heat + 1])
		nxt = "If Heat rises: " + rule.left(1).to_lower() + rule.substr(1)
	draw_string(Gfx.font(), Vector2(x, y + 32), nxt, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 48, 12, Color(Gfx.TEXT_DIM, 0.85))
	# the kit, icons only
	var ky := y + 46
	Ui.rule(self, Vector2(x, ky), r.size.x - 48, Color(1, 1, 1, 0.07))
	Ui.eyebrow(self, Vector2(x, ky + 28), "BRINGING", Color(Gfx.GOLD, 0.85))
	var counts := {}
	var order: Array = []
	for s in _crew_seats():
		var lo: Dictionary = prog.loadout["seats"][s]
		for id in lo["tools"]:
			if not counts.has(id):
				order.append(id)
			counts[id] = int(counts.get(id, 0))
		for sl in lo["kit"]:
			if sl[0] != "" and int(sl[1]) > 0:
				if not counts.has(sl[0]):
					order.append(sl[0])
				counts[sl[0]] = int(counts.get(sl[0], 0)) + int(sl[1])
	var eid: String = prog.loadout["echo"]
	if eid != "":
		order.append(eid)
	var ix := x
	var iy := ky + 58
	if order.is_empty():
		Ui.glyph(self, "armory", Vector2(ix + 10, iy), 16.0, Color(Gfx.TEXT_DIM, 0.8))
		draw_string(Gfx.font(), Vector2(ix + 26, iy + 5), "Empty kit. Pack it in the Armory.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT_DIM, 0.85))
	for oi in order.size():
		var id: String = order[oi]
		if ix > r.end.x - 60 - 36:     # out of room: a "+N" chip for the rest
			Ui.badge(self, Vector2(ix + 16, iy), "+%d" % (order.size() - oi), Gfx.TEXT_DIM, 11)
			break
		var echo: bool = id == eid
		_icon_tile(Vector2(ix + 14, iy), id, 28, Gfx.GHOST_TINT if echo else Gfx.TEXT, Color(Gfx.GHOST_TINT, 0.12) if echo else Color(1, 1, 1, 0.06))
		ix += 34
		if int(counts.get(id, 0)) > 0:
			draw_string(Gfx.bold(), Vector2(ix - 2, iy + 5), "×%d" % counts[id], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.TEXT_DIM)
			ix += 22
	if prog.loadout["cell"]:
		Ui.badge(self, Vector2(r.end.x - 24 - Ui.badge_w("+1 LOOP", 11) / 2.0, ky + 24), "+1 LOOP", Gfx.GOLD, 11)


# ---------------------------------------------------------------- ARMORY

func _draw_armory(es: Array) -> void:
	var lr := Rect2(32, TOP + 8, 600, BOTTOM - TOP - 8)
	var nbuy := 0
	for e in es:
		if e["kind"] == "buy":
			nbuy += 1
	var gap := Ui.S4                 # 27 px at 1080p
	var pad := Ui.S4
	if Ui.compact:      # a phone: the supply across the screen, the loadout stacked under it
		gap = C_GAP
		pad = 16.0
		lr = Rect2(32, TOP + 8, W - 64, 44 + pad + ceili(float(nbuy) / ARM_COLS) * (98.0 + gap) - gap)
	_panel(lr, "SUPPLY", "Buy for the crew, pack it below" if Ui.compact else "Buy for the crew, pack it on the right")
	var cw := (lr.size.x - 2 * pad - gap * (ARM_COLS - 1)) / ARM_COLS
	var rows := ceili(float(nbuy) / ARM_COLS)
	var chh := minf(98.0, (lr.size.y - 44 - pad - gap * (rows - 1)) / rows)
	for i in nbuy:
		var id: String = es[i]["id"]
		var it := Progression.item(id)
		var on: bool = sel[tab] == i
		var r := Rect2(lr.position.x + pad + (i % ARM_COLS) * (cw + gap), lr.position.y + 44 + (i / ARM_COLS) * (chh + gap), cw, chh)
		_hits.append([r, i])
		var why: String = prog.lock_reason(id)
		var dim := why != ""
		var mk2: bool = prog.owned.has(Gadgets.mk2_id(id))
		var cr := card(r, on, Gfx.GOLD, ["arm", id], dim, mk2)
		# icon + name; stock and price along the foot. Kit weight, counter and Mk II live in the detail.
		var ic := cr.position + Vector2(28, 30)
		Ui.rrect(self, Rect2(ic - Vector2(18, 18), Vector2(36, 36)), Color(Gfx.GOLD, 0.03 if dim else 0.1), 18)
		ItemIcons.draw(self, id, ic, 24, Color(Gfx.GOLD if mk2 else Gfx.TEXT, 0.3 if dim else 1.0))
		var nw := cr.size.x - 62      # a long name wraps onto a second line rather than shrink
		var two: bool = Gfx.text_w(Gfx.bold(), it["name"], 12) > nw
		draw_multiline_string(Gfx.bold(), cr.position + Vector2(54, 26 if two else 34), it["name"], HORIZONTAL_ALIGNMENT_LEFT, nw, 12, 2,
			Color(Gfx.TEXT, 0.45 if dim else 1.0))
		if dim:
			_lock_glyph(cr.position + Vector2(16, cr.size.y - 18), 6, Color(Gfx.TEXT_DIM, 0.8))
			draw_string(Gfx.font(), cr.position + Vector2(28, cr.size.y - 13), why.replace("Crew Rank", "Rank"), HORIZONTAL_ALIGNMENT_LEFT,
				cr.size.x - 36, 11, Color(Gfx.TEXT_DIM, 0.8))
		else:
			var stock: int = int(prog.stock.get(id, 0))
			if stock > 0:
				Ui.badge(self, cr.position + Vector2(14 + Ui.badge_w("×%d" % stock, 11) / 2.0, cr.size.y - 17), "×%d" % stock, Gfx.TEXT, 11)
			elif mk2:
				Ui.badge(self, cr.position + Vector2(14 + Ui.badge_w("MK II", 11) / 2.0, cr.size.y - 17), "MK II", Gfx.GOLD, 11)
			var st := _status(id)
			var sw := Gfx.text_w(Gfx.heading(), st[0], 13)
			draw_string(Gfx.heading(), cr.position + Vector2(cr.size.x - 14 - sw, cr.size.y - 12), st[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, st[1])
	# loadout column
	var rr := Rect2(648, TOP + 8, W - 32 - 648, BOTTOM - TOP - 8)
	var lrh := 31.0          # a loadout row (a phone: 44, a thumb's height)
	if Ui.compact:
		lrh = 44.0
		rr = Rect2(32, lr.end.y + gap, W - 64, 40 + 8 * (lrh + 2) + 28 + 16 + 8 + 120)
		content_end = rr.end.y
	_panel(rr, "LOADOUT", "Locked mid-heist" if prog.loadout_locked() else "%s  ·  Tools are the crew's" % Ui.fit(Gfx.bold(), Net.label(prog.game, seat), 13, 150.0))
	var x := rr.position.x + 18
	var y := rr.position.y + 40
	var lo: Dictionary = prog.loadout["seats"][seat]
	var lrows := [
		["seat", "PLAYER", ""],
		["tool0", "TOOL 1", lo["tools"][0] if lo["tools"].size() > 0 else ""],
		["tool1", "TOOL 2", lo["tools"][1] if lo["tools"].size() > 1 else ""],
		["slot0", "KIT 1", lo["kit"][0][0]],
		["slot1", "KIT 2", lo["kit"][1][0]],
		["slot2", "KIT 3", lo["kit"][2][0]],
		["echo", "ECHO", prog.loadout["echo"]],
		["cell", "CELL", "extra_loop_cell"],
	]
	for j in lrows.size():
		var idx := nbuy + j
		var kind: String = lrows[j][0]
		var on: bool = sel[tab] == idx
		if kind == "slot0":
			# kit capacity
			var used: int = prog.kit_used(seat)
			var cap: int = prog.kit_cap()
			# its own row with air above and below (not wedged between TOOL 2 and KIT 1)
			var over := used > cap
			y += 4
			Ui.eyebrow(self, Vector2(x, y + 10), "KIT  %d / %d" % [used, cap], Gfx.DANGER.lightened(0.15) if over else Gfx.TEXT_DIM)
			for k in maxi(cap, used):
				Ui.rrect(self, Rect2(x + 84 + k * 14, y + 3, 10, 6), Gfx.DANGER if over else (Gfx.GOLD if k < used else Color(1, 1, 1, 0.12)), 2)
			if over:
				draw_string(Gfx.font(), Vector2(x + 84 + maxi(cap, used) * 14 + 6, y + 10), "Over the kit limit", HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
					Gfx.DANGER.lightened(0.15))
			y += 24
		if kind == "echo":
			y += 8
			draw_rect(Rect2(x, y - 4, rr.size.x - 36, 1), Color(1, 1, 1, 0.07))
			y += 4
		var row := Rect2(rr.position.x + 8, y, rr.size.x - 16, lrh)
		_hits.append([row, idx])
		if on:
			Ui.row_select(self, row, 1.0)
		Ui.eyebrow(self, row.position + Vector2(12, row.size.y / 2.0 + 5.5), lrows[j][1], Gfx.TEXT_DIM)
		var vx := row.position.x + 84
		var cy := row.position.y + row.size.y / 2.0
		match kind:
			"seat":
				for s in _crew_seats():
					var pl: String = Gfx.SEATS[s]
					var chip := Rect2(vx, row.get_center().y - 13, 26, 26)
					var me: bool = s == seat
					if me:
						Ui.rrect(self, chip.grow(3), Color(0, 0, 0, 0), 10, Color(Gfx.PLAYER[pl], 0.95), 2)
					Ui.crew_chip(self, chip.get_center(), pl, 24.0, "live" if me else "gone")
					vx += 38
				if prog.game.net.active and seat == prog.game.net.local_idx:
					draw_string(Gfx.font(), Vector2(vx + 10, cy + 5.5), "You", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM.lightened(0.1))
				elif _crew_seats().size() <= 1:
					draw_string(Gfx.font(), Vector2(vx + 10, cy + 5.5), "Solo", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM)
			"tool0", "tool1":
				var id: String = lrows[j][2]
				_value_row(row, vx, id, Progression.item(id).get("name", "Empty slot") if id != "" else "Empty slot", id == "", on)
			"slot0", "slot1", "slot2":
				var sl: Array = lo["kit"][int(kind.right(1))]
				var id: String = sl[0]
				var mk2: bool = id != "" and prog.owned.has(Gadgets.mk2_id(id))
				_value_row(row, vx, id, Gadgets.def(id).get("name", "Empty slot") if id != "" else "Empty slot", id == "", on, Gfx.GOLD if mk2 else Gfx.TEXT)
				if id != "":
					for k in Gear.SLOT_MAX:
						var pc := Vector2(row.end.x - 22 - 6 - (Gear.SLOT_MAX - 1 - k) * 16, cy)     # right edge shared with the toggle
						Ui.rrect(self, Rect2(pc - Vector2(6, 6), Vector2(12, 12)), Gfx.GOLD if k < int(sl[1]) else Color(1, 1, 1, 0.1), 6)
			"echo":
				var id: String = lrows[j][2]
				_value_row(row, vx, id, Progression.item(id).get("name", "Nothing slotted") if id != "" else "Nothing slotted", id == "",
					on, Gfx.GHOST_TINT)
			"cell":
				var has: bool = prog.loadout["cell"]
				_icon_tile(Vector2(vx + 14, cy), "extra_loop_cell", 28, Gfx.GOLD if has else Color(Gfx.TEXT_DIM, 0.5), Color(1, 1, 1, 0.05))
				draw_string(Gfx.bold() if has else Gfx.font(), Vector2(vx + 38, cy + 5), "Extra Loop Cell", HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
					Gfx.TEXT if has else Gfx.TEXT_DIM)
				var stw := Gfx.text_w(Gfx.font(), "Extra Loop Cell", 13)
				draw_string(Gfx.font(), Vector2(vx + 38 + stw + 8, cy + 5), "Bringing it" if has else "Left at home", HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
					Color(Gfx.TEXT_DIM, 0.9))
				var tog := Rect2(row.end.x - 54, cy - 8, 32, 16)
				Gfx.rrect(self, tog, Color(Gfx.GOLD, 0.8) if has else Color(1, 1, 1, 0.22), 8, Color(1, 1, 1, 0.0) if has else Ui.LINE_HI, 1)
				draw_circle(Vector2(tog.end.x - 8 if has else tog.position.x + 8, cy), 6, Color.WHITE if has else Gfx.TEXT_DIM)
		y += lrh + 2.0
	# detail of what's selected
	var e: Dictionary = es[sel[tab]]
	var did := ""
	if e["kind"] == "buy":
		did = e["id"]
	elif e["kind"] in ["tool0", "tool1"]:
		var tl: Array = lo["tools"]
		var slot := int(String(e["kind"]).right(1))
		did = tl[slot] if tl.size() > slot else ""
	elif String(e["kind"]).begins_with("slot"):
		did = lo["kit"][int(String(e["kind"]).right(1))][0]
	elif e["kind"] == "echo":
		did = prog.loadout["echo"]
	elif e["kind"] == "cell":
		did = "extra_loop_cell"
	var dtop := maxf(y + Ui.S2, rr.end.y - (128.0 if Ui.compact else 112.0))     # below the last loadout row
	var dr := Rect2(rr.position.x + 8, dtop, rr.size.x - 16, rr.end.y - 8.0 - dtop)
	Ui.rrect(self, dr, Color(0, 0, 0, 0.25), Ui.R_MD)
	if did != "":
		var it := Progression.item(did)
		draw_string(Gfx.bold(), dr.position + Vector2(14, 20), it["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.TEXT)
		if it.get("cat", "") == "gadget":
			var kw := int(it["kit"])
			var kx := dr.end.x - 14 - kw * 14 + 4
			var klab := "Uses %d kit point%s" % [kw, "" if kw == 1 else "s"]
			draw_string(Gfx.font(), Vector2(kx - 8 - Gfx.text_w(Gfx.font(), klab, 12), dr.position.y + 20), klab, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
				Gfx.TEXT_DIM.lightened(0.1))
			for k in kw:     # the same 10×6 pip as the KIT row
				Ui.rrect(self, Rect2(kx + k * 14, dr.position.y + 13, 10, 6), Gfx.GOLD, 2)
		var gd := Gadgets.def(did)
		var ty := 38.0
		var body: String = Ui.prompt(it["desc"])     # ("Hold E": the bound key, or the pad button)
		# as many lines as fit above the COUNTER / MK II lines (they never overlap)
		var nl := 3 if gd.is_empty() else clampi(int((dr.size.y - 84.0) / 16.0) + 1, 1, 3)
		draw_multiline_string(Gfx.font(), dr.position + Vector2(14, ty), body, HORIZONTAL_ALIGNMENT_LEFT, dr.size.x - 28, 12, nl, Gfx.TEXT_DIM)
		if not gd.is_empty():
			var mk2: bool = prog.owned.has(Gadgets.mk2_id(did))
			var c1 := "COUNTER"
			Ui.eyebrow(self, dr.position + Vector2(14, dr.size.y - 28), c1, Gfx.DANGER.lightened(0.2), 11)
			draw_string(Gfx.font(), dr.position + Vector2(22 + Ui.eyebrow_w(c1, 11), dr.size.y - 28), String(gd.get("counter", "")),
				HORIZONTAL_ALIGNMENT_LEFT, dr.size.x - 36 - Ui.eyebrow_w(c1, 11), 11, Gfx.TEXT_DIM.lightened(0.1))
			var c2 := "MK II OWNED" if mk2 else "WORKSHOP MK II"
			Ui.eyebrow(self, dr.position + Vector2(14, dr.size.y - 12), c2, Gfx.GOLD if mk2 else Color(Gfx.GOLD, 0.8), 11)
			draw_string(Gfx.font(), dr.position + Vector2(22 + Ui.eyebrow_w(c2, 11), dr.size.y - 12), String(gd["mk2_desc"]),
				HORIZONTAL_ALIGNMENT_LEFT, dr.size.x - 36 - Ui.eyebrow_w(c2, 11), 11, Gfx.TEXT_DIM.lightened(0.1))
	elif e["kind"] == "seat":
		draw_multiline_string(Gfx.font(), dr.position + Vector2(14, 24),
			"%s picks whose kit you're packing. Tools are the crew's. Each player packs three gadget slots, up to %d kit points. Your ECHO replays every gadget you used, one charge, every loop." % [
				GameSettings.inst().menu_glyph("A / D"), prog.kit_cap()],
			HORIZONTAL_ALIGNMENT_LEFT, dr.size.x - 28, 12, -1, Gfx.TEXT_DIM)
	else:
		draw_string(Gfx.font(), dr.position + Vector2(14, 24), "Empty. %s to choose." % GameSettings.inst().menu_glyph("A / D"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM)


## A lock reason short enough for a compact card ("Tier 2", "Rank 6").
func _short_req(why: String) -> String:
	return why.replace("Needs Workshop tier ", "Tier ").replace("Workshop tier ", "Tier ").replace("Workshop ", "Tier ").replace("Crew Rank ", "Rank ").replace("Crew rank ", "Rank ")


func _value_row(row: Rect2, vx: float, id: String, label: String, empty: bool, on: bool, col := Gfx.TEXT) -> void:
	var cy := row.position.y + row.size.y * 0.5 + 1.0
	if id != "":
		_icon_tile(Vector2(vx + 14, cy), id, 28, Color(col, 0.45) if empty else col, Color(1, 1, 1, 0.05))
	else:
		Gfx.rrect(self, Rect2(vx, cy - 14, 28, 28), Color(1, 1, 1, 0.03), 5, Color(1, 1, 1, 0.14), 1)
		var pc := Vector2(vx + 14, cy)     # "+": something goes here
		draw_line(pc - Vector2(5, 0), pc + Vector2(5, 0), Color(Gfx.TEXT_DIM, 0.6), 1.5)
		draw_line(pc - Vector2(0, 5), pc + Vector2(0, 5), Color(Gfx.TEXT_DIM, 0.6), 1.5)
		if on and label == "Empty slot":
			label = "Empty  ·  %s to pick" % GameSettings.inst().menu_glyph("A / D")
	draw_string(Gfx.bold() if not empty else Gfx.font(), Vector2(vx + 38, cy + 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
		col if not empty else Gfx.TEXT_DIM)
	if on:
		Ui.chevron(self, Vector2(vx - 12, cy), -1.0, Gfx.GOLD)
		Ui.chevron(self, Vector2(row.end.x - 12, cy), 1.0, Gfx.GOLD)


# ---------------------------------------------------------------- WORKSHOP / ECHO LAB

func _draw_grid_shop(es: Array, cat: String) -> void:
	var accent: Color = Gfx.GOLD if cat == "tool" else Gfx.GHOST_TINT
	var lab_locked: bool = cat == "echo" and prog.rank() < Progression.LAB_RANK
	# top strip
	var strip := Rect2(32, TOP + 8, W - 64, 58)
	_panel(strip)
	var sx := strip.position.x + 18
	if cat == "tool":
		Ui.eyebrow(self, Vector2(sx, strip.position.y + 24), "WORKSHOP TIER", Gfx.TEXT_DIM)
		var tt := "Tier %d of 3" % prog.workshop
		draw_string(Gfx.heading(), Vector2(sx, strip.position.y + 48), tt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Gfx.TEXT)
		var px := sx + Gfx.text_w(Gfx.heading(), tt, 20) + 12
		for i in 3:
			Ui.rrect(self, Rect2(px + i * 22, strip.position.y + 38, 18, 6), Gfx.GOLD if i < prog.workshop else Color(1, 1, 1, 0.14), 2)
		draw_string(Gfx.font(), Vector2(px + 84, strip.position.y + 44), "Permanent tools and Mk II gadget upgrades",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.TEXT_DIM)
		# the tier upgrade (last entry)
		var ti := es.size() - 1
		var ur := Rect2(strip.end.x - 250, strip.position.y + 9, 240, 40)
		_hits.append([ur, ti])
		var on: bool = sel[tab] == ti
		var price: int = prog.workshop_upgrade_price()
		var ucr := card(ur, on, Gfx.GOLD, ["ws_tier"])     # the same focus ring as every card
		if price > 0:
			draw_string(Gfx.bold(), ucr.position + Vector2(14, 25), "Upgrade to tier %d" % (prog.workshop + 1),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.TEXT)
			var ps := Progression.money(price)
			var afford: bool = price <= prog.crew_fund
			draw_string(Gfx.heading(), Vector2(ucr.end.x - 14 - Gfx.text_w(Gfx.heading(), ps, 16), ucr.position.y + 27), ps,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Gfx.GOLD if afford else Gfx.TEXT_DIM)
			if not afford:
				Ui.lock(self, Vector2(ucr.end.x - 24 - Gfx.text_w(Gfx.heading(), ps, 16), ucr.position.y + 21), 6, Gfx.TEXT_DIM)
		else:
			Gfx.text_c(self, Gfx.bold(), ucr.get_center(), "Fully upgraded", 13, Gfx.GOOD)
	else:
		var eid: String = prog.loadout["echo"]
		Ui.eyebrow(self, Vector2(sx, strip.position.y + 24), "CREW ECHO SLOT", Gfx.TEXT_DIM)
		if eid != "":
			ItemIcons.draw(self, eid, Vector2(sx + 10, strip.position.y + 41), 18, Gfx.GHOST_TINT)
			draw_string(Gfx.heading(), Vector2(sx + 26, strip.position.y + 48), Progression.item(eid)["name"],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Gfx.GHOST_TINT)
		else:
			draw_string(Gfx.font(), Vector2(sx, strip.position.y + 48), "Nothing slotted", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(Gfx.TEXT_DIM, 0.9))
		var vend := sx + 26 + (Gfx.text_w(Gfx.heading(), Progression.item(eid)["name"], 18) if eid != "" else Gfx.text_w(Gfx.font(), "Nothing slotted", 15))
		draw_string(Gfx.font(), Vector2(maxf(vend + Ui.S6, sx + 220), strip.position.y + 44), "Echo-tech bends one rule of the loop. One per heist.",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.TEXT_DIM)
	# the grid (the Workshop: tools and gadget Mk II upgrades, compact cards)
	var cols := (C_WS_COLS if Ui.compact else WS_COLS) if cat == "tool" else (clampi(es.size(), 1, 5) if cat == "echo" else 5)
	var gap := C_GAP if Ui.compact else Ui.S4
	var gx := 32.0
	var gy := TOP + 80
	var cw := (W - 64 - gap * (cols - 1)) / cols
	if cat == "echo":     # a short shelf: modest cards, centred (not three huge, mostly empty ones)
		cw = minf(cw, 300.0)
		gx = (W - (cols * cw + gap * (cols - 1))) / 2.0
	var ncards := es.size() - (1 if cat == "tool" else 0)
	var nrows := maxi(1, ceili(float(ncards) / cols))
	var ch := 150.0 if cat != "tool" else minf(150.0, (BOTTOM - gy - 84 - Ui.S4 - gap * (nrows - 1)) / nrows)
	if cat == "echo":
		ch = clampf(BOTTOM - gy - 96.0 - Ui.S4 - gap * (nrows - 1), 150.0, 180.0) / nrows
	if Ui.compact and cat == "tool":
		ch = 112.0      # a phone: rows of compact cards, as tall as they need (the page scrolls)
	var oy := (ch - 150.0) / 2.0 if ch > 150.0 else 0.0
	var compact := ch < 120.0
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
		r = card(r, on, accent, ["grid", tab, i], dim, slotted)
		var st := _status(id)
		if slotted:
			st = ["SLOTTED", Gfx.GHOST_TINT]
		if compact:
			var ic2 := r.position + Vector2(r.size.x / 2.0, 26)
			Gfx.rrect(self, Rect2(ic2 - Vector2(18, 18), Vector2(36, 36)), Color(accent, 0.1 if not dim else 0.03), 18)
			ItemIcons.draw(self, id, ic2, 24, Color(accent if owned else Gfx.TEXT, 0.3 if dim else 1.0))
			var nm: String = it["name"]
			var mk: bool = nm.ends_with(" Mk II")
			nm = nm.trim_suffix(" Mk II")
			# never below 11 px: a long name wraps onto two lines
			var nfs := 12 if Ui.compact else 11      # (a phone: never under 12 CSS px)
			var two: bool = Gfx.text_w(Gfx.bold(), nm, nfs) > r.size.x - 16
			draw_multiline_string(Gfx.bold(), r.position + Vector2(8, 56 if two else 60), nm, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 16, nfs, 2,
				Color(Gfx.TEXT, 0.6 if dim else 1.0))
			if mk:
				Ui.badge(self, r.position + Vector2(r.size.x - 7 - Ui.badge_w("MK II", 11, 5.0) / 2.0, 13), "MK II", Gfx.GOLD, 11, 5.0)
			if dim:
				_lock_glyph(r.position + Vector2(r.size.x / 2.0 - Gfx.text_w(Gfx.font(), _short_req(why), 11) / 2.0 - 8, r.size.y - 13), 5,
					Color(Gfx.TEXT_DIM, 0.8))
				Gfx.text_c(self, Gfx.font(), r.position + Vector2(r.size.x / 2.0 + 4, r.size.y - 9), _short_req(why), 11, Color(Gfx.TEXT_DIM, 0.85))
			else:
				Gfx.text_c(self, Gfx.heading(), r.position + Vector2(r.size.x / 2.0, r.size.y - 9), st[0], 12, st[1])
			continue
		var ic := r.position + Vector2(r.size.x / 2.0, 46 + oy)
		Gfx.rrect(self, Rect2(ic - Vector2(28, 28), Vector2(56, 56)), Color(accent, 0.1 if not dim else 0.03), 28)
		ItemIcons.draw(self, id, ic, 34, Color(accent if owned else Gfx.TEXT, 0.3 if dim else 1.0))
		Gfx.text_c(self, Gfx.bold(), r.position + Vector2(r.size.x / 2.0, 98 + oy), it["name"], 14, Color(Gfx.TEXT, 0.6 if dim else 1.0))
		Gfx.text_c(self, Gfx.heading() if not dim else Gfx.font(), r.position + Vector2(r.size.x / 2.0, 126 + oy), st[0], 15 if not dim else 12, st[1])
		if dim and why != "Coming soon":
			_lock_glyph(r.position + Vector2(r.size.x - 16, 18), 8, Color(Gfx.TEXT_DIM, 0.8))
	# detail of the selected one
	var e: Dictionary = es[sel[tab]]
	# S4 under the grid, at most 96 tall and anchored to the bottom; its text centred in it
	var gend := gy + nrows * (ch + gap) - gap
	var dh := minf(BOTTOM - gend - Ui.S4, 96.0)
	var dr := Rect2(32, BOTTOM - dh, W - 64, dh)
	if Ui.compact:
		dh = 96.0
		dr = Rect2(32, maxf(gend + gap, BOTTOM - dh), W - 64, dh)
		content_end = dr.end.y
	var my := dh / 2.0
	_panel(dr)
	if e["kind"] == "buy":
		var it := Progression.item(e["id"])
		ItemIcons.draw(self, e["id"], dr.position + Vector2(40, my), 30, accent)
		draw_string(Gfx.heading(), dr.position + Vector2(76, my - 5), it["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Gfx.TEXT)
		var desc: String = Ui.prompt(String(it["desc"]).replace(".  ", ". "))
		var dw := dr.size.x - 340
		if e["id"] in ["echo_trim", "delay_line"]:     # the briefing key, as a keycap
			var kc := GameSettings.inst().menu_glyph("T")
			var lead := "Used in the briefing:"
			dw -= Gfx.text_w(Gfx.font(), lead, 12) + Ui.keycap_w(kc, 11) + 16
			var dtw := minf(Gfx.text_w(Gfx.font(), desc, 12), dw)
			var lx := dr.position.x + 76 + dtw + 8
			draw_string(Gfx.font(), Vector2(lx, dr.position.y + my + 17), lead, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM)
			Ui.keycap_c(self, lx + Gfx.text_w(Gfx.font(), lead, 12) + 6, dr.position.y + my + 13, kc, 11)
		draw_string(Gfx.font(), dr.position + Vector2(76, my + 17), desc, HORIZONTAL_ALIGNMENT_LEFT, dw, 12, Gfx.TEXT_DIM)
		var req: String = it["req"]
		var rtxt := "Available from the start"
		if req.begins_with("rank:"):
			rtxt = "Unlocks at Crew rank " + req.get_slice(":", 1)
		elif req.begins_with("ws:"):
			var need_t := int(req.get_slice(":", 1))
			rtxt = ("Needs Workshop tier %d" % need_t) if prog.workshop < need_t else ("Workshop tier %d" % need_t)
		elif req.begins_with("lab:"):
			rtxt = "Echo Lab tier %d" % int(req.get_slice(":", 1))
		elif req == "later":
			rtxt = "Unlocks in a later district"
		draw_string(Gfx.font(), Vector2(dr.end.x - 236, dr.position.y + my - 7), rtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM.lightened(0.1))
		var st := _status(e["id"])
		draw_string(Gfx.heading(), Vector2(dr.end.x - 236, dr.position.y + my + 17), st[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, st[1])
	else:
		draw_string(Gfx.heading(), dr.position + Vector2(24, my - 5), "Workshop upgrade", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Gfx.TEXT)
		draw_string(Gfx.font(), dr.position + Vector2(24, my + 17), "Tier II unlocks the Steady Rig, Spotter Earpiece and Police Scanner. Tier III: the Thermal Drill.",
			HORIZONTAL_ALIGNMENT_LEFT, dr.size.x - 48, 12, Gfx.TEXT_DIM)
	if lab_locked:
		var lr := Rect2(32, TOP + 74, W - 64, BOTTOM - TOP - 74)
		Gfx.rrect(self, lr, Color(0.022, 0.025, 0.031, 0.985), 6)     # nothing reads through
		var c := lr.get_center() + Vector2(0, -20)
		_lock_glyph(c + Vector2(0, -34), 26, Color(Gfx.GHOST_TINT, 0.8))
		Gfx.text_c(self, Gfx.heading(), c + Vector2(0, 14), "The Echo Lab opens at Crew rank %d" % Progression.LAB_RANK, 22, Gfx.TEXT)
		Gfx.text_c(self, Gfx.font(), c + Vector2(0, 42), "Earn Rep from every heist, more for clean ones and first clears.", 13, Gfx.TEXT_DIM)
		var need := Progression.rep_for_rank(Progression.LAB_RANK)
		var bar := Rect2(c.x - 160, c.y + 62, 320, 6)
		draw_rect(bar, Color(1, 1, 1, 0.1))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(float(prog.rep) / need, 0, 1), 6)), Gfx.GHOST_TINT)
		Gfx.text_c(self, Gfx.font(), c + Vector2(0, 88), "%s / %s rep" % [Ui.num(prog.rep), Ui.num(need)], 12, Gfx.TEXT_DIM.lightened(0.1))


# ---------------------------------------------------------------- FENCE

var _fence_first := 0       # the sell list's scroll (first row shown)


func _draw_fence(es: Array) -> void:
	var lr := Rect2(32, TOP + 8, 548, BOTTOM - TOP - 8)
	var frh := 34.0          # a sell row (a phone: 44 to tap, every row shown: the page scrolls)
	var side_x := 596.0
	if Ui.compact:
		frh = 44.0
		side_x = W - 32 - 330
		lr = Rect2(32, TOP + 8, side_x - 16 - 32, maxf(BOTTOM - TOP - 8, 64 + (es.size() - 1) * (frh + 2)))
		content_end = lr.end.y
	_panel(lr, "SELL", "The fence pays %d%% of the price" % roundi(Progression.SELL_BACK * 100))
	var y := lr.position.y + 44
	var nsell := es.size() - 1
	if nsell == 0:
		_empty_state(lr.get_center(), "Nothing to sell yet", "Buy kit in the Armory, sell the spares here.", "fence")
	# a scrolling window that keeps the selection in view (a late save sells ~30 items)
	var vis := int((lr.end.y - 40 - y) / (frh + 2.0))
	var first := clampi(_fence_first, 0, maxi(0, nsell - vis))     # (the Cleaner focused: keep the list where it was)
	if sel[tab] < nsell:
		first = clampi(sel[tab] - vis + 2, 0, maxi(0, nsell - vis))
	_fence_first = first
	if first > 0:
		Ui.chevron_v(self, Vector2(lr.get_center().x, y - 6), -1.0, Color(Gfx.TEXT_DIM, 0.8))
	for i in range(first, mini(nsell, first + vis)):
		var id: String = es[i]["id"]
		var it := Progression.item(id)
		var on: bool = sel[tab] == i
		var row := Rect2(lr.position.x + 8, y, lr.size.x - 16, frh)
		_hits.append([row, i])
		if on:
			Ui.row_select(self, row, 1.0)
		var ry := row.position.y + (frh - 34.0) / 2.0     # (the PC row's text, centred in a taller row)
		ItemIcons.draw(self, id, Vector2(row.position.x + 24, ry + 17), 20, Gfx.GHOST_TINT if it["cat"] == "echo" else Gfx.TEXT)
		var q := "×%d in stock" % int(prog.stock[id]) if prog.is_consumable(id) else "Owned"
		var nf := Gfx.bold() if on else Gfx.font()
		var ps := "+" + Progression.money(prog.sell_price(id))
		var amt_x := row.end.x - 14 - Gfx.text_w(Gfx.heading(), ps, 14)
		# (a narrow phone: the name keeps clear of the stock label; with no room for both, the
		# name stays whole and the stock label goes)
		var name_w := row.end.x - 110 - Gfx.text_w(Gfx.font(), q, 12) - 10 - (row.position.x + 46)
		var show_q := name_w >= Gfx.text_w(nf, it["name"], 13) or name_w >= 110.0
		if not show_q:
			name_w = amt_x - 10 - (row.position.x + 46)
		draw_string(nf, Vector2(row.position.x + 46, ry + 22), Ui.fit(nf, it["name"], 13, name_w), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.TEXT)
		if show_q:
			draw_string(Gfx.font(), Vector2(row.end.x - 110 - Gfx.text_w(Gfx.font(), q, 12), ry + 22), q, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
				Gfx.TEXT_DIM.lightened(0.1))
		draw_string(Gfx.heading(), Vector2(amt_x, ry + 23), ps, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Gfx.GOOD)
		y += frh + 2.0
	if first + vis < nsell:
		Ui.chevron_v(self, Vector2(lr.get_center().x, lr.end.y - 14), 1.0, Color(Gfx.TEXT_DIM, 0.8))
	# the Cleaner
	var ci := es.size() - 1
	var cr := Rect2(side_x, TOP + 8, W - 32 - side_x, 196 if prog.heat > 0 else 172)
	_panel(cr, "THE CLEANER", "Makes the crew's trail go cold")
	var on: bool = sel[tab] == ci
	var br := Rect2(cr.position.x + 8, cr.position.y + 40, cr.size.x - 16, cr.size.y - 48)
	_hits.append([br, ci])
	if on:
		Gfx.rrect(self, br, Color(1, 1, 1, 0.05), 5, Color(Gfx.GOLD, 0.8), 1)
	var x := br.position.x + 16
	Ui.eyebrow(self, Vector2(x, br.position.y + 26), "HEAT NOW", Gfx.TEXT_DIM)
	Ui.display(self, Vector2(x, br.position.y + 62), str(prog.heat), 30, Gfx.GOLD.lerp(Gfx.DANGER, prog.heat / 5.0) if prog.heat > 0 else Gfx.TEXT)
	_heat_bars(Vector2(x + Gfx.text_w(Gfx.display(), str(prog.heat), 30) + 12, br.position.y + 46), prog.heat, 1.6)
	draw_string(Gfx.font(), Vector2(x, br.position.y + 88), Progression.HEAT_RULES[prog.heat], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT)
	if prog.heat > 0:
		draw_string(Gfx.font(), Vector2(x, br.position.y + 108), "Payout ×%.1f at this Heat. Some crews keep it high on purpose." % (1.0 + 0.1 * prog.heat),
			HORIZONTAL_ALIGNMENT_LEFT, br.size.x - 32, 12, Gfx.TEXT_DIM)
	var price: int = prog.cleaner_price()
	var px := br.end.x - 16
	if prog.heat > 0:
		var ps := Progression.money(price)
		draw_string(Gfx.heading(), Vector2(px - Gfx.text_w(Gfx.heading(), ps, 24), br.position.y + 56), ps, HORIZONTAL_ALIGNMENT_LEFT, -1, 24,
			Gfx.GOLD if price <= prog.crew_fund else Color(Gfx.DANGER, 0.85))
		var t := "HEAT −1"
		draw_string(Gfx.font(), Vector2(px - Gfx.text_w(Gfx.font(), t, 12), br.position.y + 26), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM)
	else:
		var t := "Nothing to clean"
		draw_string(Gfx.heading(), Vector2(px - Gfx.text_w(Gfx.heading(), t, 18), br.position.y + 52), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Gfx.GOOD)
	# terms + history
	var htop := cr.end.y + 12
	var hr := Rect2(side_x, htop, W - 32 - side_x, BOTTOM - htop)
	if Ui.compact:
		hr.size.y = maxf(hr.size.y, 64 + prog.history.size() * 30)
		content_end = maxf(content_end, hr.end.y)
	_panel(hr, "RECENT JOBS", "The fence takes %d%% of every gross" % roundi(Progression.FENCE_CUT * 100))
	var hy := hr.position.y + 52
	if prog.history.is_empty():
		_empty_state(hr.get_center() + Vector2(0, 12), "No jobs yet", "Pick a contract: every payout shows up here.", "jobs")
	for h in prog.history:
		var res: String = h["result"]
		var col: Color = Gfx.GOOD if res == "won" else (Gfx.DANGER if res == "busted" else Gfx.TEXT_DIM)
		var tag: String = {"won": "PAID", "busted": "BUSTED", "out": "WALKED"}.get(res, res.to_upper())
		Gfx.rrect(self, Rect2(hr.position.x + 18, hy - 12, 62, 18), Color(col, 0.14), 9)
		Gfx.text_c(self, Gfx.bold(), Vector2(hr.position.x + 49, hy - 3), tag, 12, col)
		var nm := String(h["level"]).get_slice(". ", 1) if String(h["level"]).contains(". ") else String(h["level"])
		var amt := Progression.money(int(h["net"])) if res == "won" else "—"
		var amt_x := hr.end.x - 100 - Gfx.text_w(Gfx.heading(), amt, 14)
		draw_string(Gfx.font(), Vector2(hr.position.x + 92, hy + 1), Ui.fit(Gfx.font(), nm, 12, amt_x - 16 - hr.position.x - 92),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT)
		draw_string(Gfx.heading(), Vector2(amt_x, hy + 2), amt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Gfx.GOLD if res == "won" else Gfx.TEXT_DIM)
		var hl := "Heat %d" % int(h["heat"])
		Ui.badge(self, Vector2(hr.end.x - 18 - Ui.badge_w(hl, 11) / 2.0, hy - 3), hl, Gfx.TEXT_DIM, 11)
		hy += 30
		if hy > hr.end.y - 10:
			break


## The "next up" ribbon: a tab on the card's top edge, and (until the card has focus) a slow
## breathing outline, so the eye finds the next step without being pushed.
func _next_ribbon(r: Rect2, on: bool, col: Color) -> void:
	var lr := Rect2(r.position + Vector2(0, -4.0 if on else 0.0), r.size)
	if not on and not Ui.lite:
		var br := 0.5 if Ui.calm_motion else 0.5 + 0.5 * sin(Gfx.now() * 2.4)
		draw_style_box(Ui.box(Color(0, 0, 0, 0), Ui.R_LG + 3, Color(col, 0.18 + 0.3 * br), 1.5), lr.grow(3.0))
	Ui.badge(self, Vector2(lr.get_center().x, lr.position.y + 7.0), "NEXT UP", col, 10)


## "RISK" and its pips, right-aligned to `right` on the eyebrow baseline (beside TAKE).
func _risk(right: Vector2, n: int, col: Color) -> void:
	if Ui.lite:     # (built-in GPUs: one line of text, not eight pips)
		var s := "RISK %d/4" % n
		Ui.eyebrow(self, Vector2(right.x - Ui.eyebrow_w(s), right.y), s, Color(col, 0.9))
		return
	var pw := 3 * 11.0 + 8.0
	_diff_pips(Vector2(right.x - pw + 4.0, right.y - 4.0), n, col)
	var ew := Ui.eyebrow_w("RISK")
	Ui.eyebrow(self, Vector2(right.x - pw - 10.0 - ew, right.y), "RISK", Gfx.TEXT_DIM)


## Difficulty at a glance: four pips, `n` lit (training is 1, then one per difficulty).
func _diff_pips(p: Vector2, n: int, col: Color) -> void:
	for i in 4:
		var c := p + Vector2(i * 11.0, 0)
		if i < n:
			draw_circle(c, 3.6, col)
		else:
			draw_arc(c, 3.2, 0, TAU, 12, Color(col, 0.45), 1.2, not Ui.lite)


## An empty list: the tab's icon on a soft disc with a dashed ring, the state, and one line
## saying what to do (and, with `key`, the key that does it).
func _empty_state(c: Vector2, title: String, action: String, icon := "", key := "", key_cap := "") -> void:
	var gc := c + Vector2(0, -44)
	draw_circle(gc, 26, Color(1, 1, 1, 0.04))
	if Ui.lite:
		draw_arc(gc, 26, 0, TAU, 32, Color(Gfx.TEXT_DIM, 0.35), 1.5, false)
	else:
		for i in 12:     # a dashed ring: "nothing here yet", not "broken"
			var a0 := TAU * i / 12.0
			draw_arc(gc, 26, a0, a0 + TAU / 24.0, 3, Color(Gfx.TEXT_DIM, 0.45), 1.5, true)
	if icon != "":
		Ui.glyph(self, icon, gc, 24.0, Color(Gfx.TEXT_DIM, 0.8))
	else:
		draw_line(gc + Vector2(-7, 0), gc + Vector2(7, 0), Color(Gfx.TEXT_DIM, 0.6), 1.5)
	Gfx.text_c(self, Gfx.bold(), c, title, 15, Gfx.TEXT)
	Gfx.text_c(self, Gfx.font(), c + Vector2(0, 22), action, 12, Gfx.TEXT_DIM.lightened(0.1))
	if key != "":
		var kw := Ui.key_hint_w(key, key_cap, 12)
		Ui.key_hint(self, Vector2(c.x - kw / 2.0, c.y + 50), key, key_cap, 12)


func card(r: Rect2, on: bool, accent: Color, key, dim := false, marked := false) -> Rect2:
	var k := Ui.glide(["ho_card", key], 1.0 if on else 0.0, 16.0)
	var lr := Ui.card(self, r, k, accent, 1.0, Ui.R_LG, dim)
	if marked:     # owned / worn: a short accent edge along the top (a full border would read as focus)
		Ui.rrect(self, Rect2(lr.position.x + 14, lr.position.y, minf(48.0, lr.size.x - 28), 2), Color(accent, 0.85), 1)
	return lr


## JOBS tab: the board takes movement and ENTER; tab keys, Esc and settings fall through.
func _handle_jobs(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed:
		var p := _to_local(event.position)
		for r in _tab_hits:
			if (r as Rect2).has_point(p):
				return false
	return board.handle(event)
