extends Control
## Small progression overlays on top of the game HUD (drawn on their own canvas layer):
##   title     - a hideout chip with the wallet
##   briefing  - the crew's loadout card, and the Echo Trim / Delay Line editor (T)
##   playing   - the kit slot chips (keys 1-3) and the Police Scanner ETA
##   busted    - what walking away from a bust would cost

# the heist HUD's canvas (grows past 1152 x 648 on ultrawide / taller screens)
var W: float:
	get: return _hud().W
var H: float:
	get: return _hud().H

var prog                       # Progression
var editing := false           # Echo Trim / Delay Line editor open
var edit_sel := 0
var edit_ticks := 0            # trim: cut point; delay: ticks to add
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not WebProf.on:
		_process_body(delta)
		return
	var t0 := Time.get_ticks_usec()
	_process_body(delta)
	WebProf.add("gear_hud", Time.get_ticks_usec() - t0)


func _process_body(delta: float) -> void:
	_t += delta
	if Gfx.busy_frame() and not _skipped:
		_skipped = true         # frame pacing: a sim tick's frame (Gfx.busy_frame); never twice in a row
		return
	_skipped = false
	queue_redraw()


var _skipped := false


func _g():
	return prog.game


func _draw() -> void:
	Gfx.font_context(get_instance_id())     # (its own shaped-text cache: Gfx.font_context)
	_draw_body()
	Gfx.font_context_end()


func _draw_body() -> void:
	var g = _g()
	if g == null or g.level == null or g.intro != null or prog.ui_blocking():
		return
	var st: String = g.state_name()
	if st != "TITLE" and covered():
		tile_rects.clear()
		return          # under the pause menu's scrim and its questions, never over them
	if st == "BRIEFING" and g.has_method("replay_on") and g.replay_on():
		return          # the Rewind replay dims the briefing: the loadout waits for the choice
	match st:
		"TITLE":
			# (not over a modal: the Quit confirm, Settings, Play online)
			var cf = g.get("confirm")
			var online = g.get("online_ui")
			if not g.settings_open and (cf == null or cf.is_empty()) and not (online != null and online.visible) and not Ui.compact:
				_draw_title_chip()      # (a phone: the hideout is the menu's "Jobs & hideout")
		"BRIEFING":
			if not g.settings_open and (not Ui.compact or g.hud.brief_tab == 2):     # (a phone: its Loadout tab)
				_draw_loadout_card()
				if editing:
					_draw_editor()
		"PLAYING":
			if Ui.compact and g.pause_open:      # (a phone: the pause card covers this corner)
				tile_rects.clear()
			elif g.get("tablet_up") != true:     # hidden under the planning tablet, like the feed
				_draw_gadgets()
				_draw_scanner()
		"FAILED":
			if g.spotted_by == "police" and g.spotted_actor == null and Gfx.now() - g.fx_card_at > 0.3:
				if prog.bust_sticks(g):
					_note_plate(Vector2(W / 2.0, (Results.card_rect(g.hud, Gfx.now(), Results.FAIL_H).end.y - 50.0 - 30.0) if Ui.compact else H - 104.0), ["Walk away now and it counts as a bust: kit lost, Heat +2.", "Retrying costs nothing."],
						Gfx.DANGER.lightened(0.2))
				else:
					var ny := H - 96.0
					if Ui.compact:      # a phone: the card fills the short screen; the note goes just above its buttons
						ny = Results.card_rect(g.hud, Gfx.now(), Results.FAIL_H).end.y - 50.0 - 18.0
					_note_plate(Vector2(W / 2.0, ny), ["First loop: retrying or walking away costs no Heat."], Gfx.TEXT_DIM.lightened(0.15))


## A short note on a dark plate (at most 420 wide, one line per entry), centred on c.
func _note_plate(c: Vector2, lines: Array, col: Color) -> void:
	var w := 0.0
	for l in lines:
		w = maxf(w, Gfx.text_w(Gfx.font(), l, 12))
	var h := 14.0 + lines.size() * 18.0
	var r := Rect2(c.x - w / 2.0 - 16, c.y - h / 2.0, w + 32, h)
	Ui.rrect(self, r, Color(Ui.INK_1, 0.88), Ui.R_MD, Color(col, 0.35), 1)
	for i in lines.size():
		Gfx.text_c(self, Gfx.font(), Vector2(c.x, r.position.y + 16 + i * 18), lines[i], 12, col if i == 0 else Gfx.TEXT_DIM.lightened(0.15))


# ---------------------------------------------------------------- title

## Where the title's hideout chip sits: the page's 64 px margin from the 16:9 design column's
## right edge (on ultrawide it stays with the menu, not 1000 px away), its top level with the
## wordmark's cap height.
func title_chip_rect() -> Rect2:
	var col_r := (W - Gfx.DESIGN.x) / 2.0 + Gfx.DESIGN.x
	var oy := floorf((H - Gfx.DESIGN.y) / 2.0)
	return Rect2(col_r - 64 - 308, oy + 40, 308, 74)


func _draw_title_chip() -> void:
	var r := title_chip_rect()
	Ui.panel(self, r, 1, 0.92, Color(0, 0, 0, 0), Ui.R_LG)
	# on the title the gamepad opens the hideout with X (Progression._unhandled_input)
	var gs := GameSettings.inst()
	var key := gs.code_label("jb:%d" % JOY_BUTTON_X) if gs.using_pad else "H"
	var kw := Ui.keycap_c(self, r.position.x + 16, r.position.y + 22, key, 12)
	draw_string(Gfx.heading(), r.position + Vector2(kw + 26, 27), "Hideout and wardrobe", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Gfx.TEXT)
	Ui.rule(self, r.position + Vector2(14, 38), r.size.x - 28, Color(1, 1, 1, 0.08))
	# label -> value pairs, 8 px apart, 20 px between pairs
	var x := r.position.x + 16
	var y := r.position.y + 60
	Ui.eyebrow(self, Vector2(x, y - 1), "FUND", Gfx.TEXT_DIM)
	x += Ui.eyebrow_w("FUND") + 8
	var fund := Progression.money(prog.crew_fund)
	Ui.display(self, Vector2(x, y + 1), fund, 17, Gfx.GOLD)
	x += Gfx.text_w(Gfx.display(), fund, 17) + 20
	Ui.eyebrow(self, Vector2(x, y - 1), "RANK", Gfx.TEXT_DIM)
	x += Ui.eyebrow_w("RANK") + 8
	Ui.display(self, Vector2(x, y + 1), str(prog.rank()), 17, Gfx.TEXT)
	x += Gfx.text_w(Gfx.display(), str(prog.rank()), 17) + 20
	Ui.eyebrow(self, Vector2(x, y - 1), "HEAT", Gfx.TEXT_DIM)
	x += Ui.eyebrow_w("HEAT") + 8
	Ui.display(self, Vector2(x, y + 1), str(prog.heat), 17, Gfx.TEXT if prog.heat == 0 else Gfx.GOLD.lerp(Gfx.DANGER, prog.heat / 5.0))
	x += Gfx.text_w(Gfx.display(), str(prog.heat), 17) + 6
	Ui.heat_pips(self, Vector2(x, y - 8), prog.heat, 0.8)


# ---------------------------------------------------------------- briefing

func _draw_loadout_card() -> void:
	var g = _g()
	var gear: Gear = g.level.gear
	if gear == null:
		return
	var shown := mini(g.players.size(), 4)     # every crew seat (A-D)
	var hgt := 108.0 + shown * 22.0
	var r := Rect2(W - float(_hud().EDGE) - 318, H - (66.0 if Ui.compact else 50.0) - hgt, 318, hgt)     # (a phone: above its tabs)
	Ui.panel(self, r, 1, 1.0, Gfx.GOLD)
	var x := r.position.x + 16
	var y := r.position.y + 24
	Ui.eyebrow(self, Vector2(x, y), "LOADOUT", Color(Gfx.GOLD, 0.85))
	var hpw := Ui.heat_pips_w()
	var hs := str(gear.heat)
	var hx := r.end.x - 16 - hpw
	Ui.heat_pips(self, Vector2(hx, y - 8), gear.heat)
	draw_string(Gfx.bold(), Vector2(hx - 8 - Gfx.text_w(Gfx.bold(), hs, 12), y), hs, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT)
	Ui.eyebrow(self, Vector2(hx - 16 - Gfx.text_w(Gfx.bold(), hs, 12) - Ui.eyebrow_w("HEAT"), y), "HEAT", Gfx.TEXT_DIM)
	y += 10
	for i in mini(g.players.size(), 4):
		var p: String = g.players[i]
		var s := Gear.seat_of(p)
		y += 22
		Ui.crew_chip(self, Vector2(x + 8, y - 4), p, 16.0)
		var cx := x + 24
		var any := false
		for b in Gear.TOOL_IDS:
			if int(gear.tools[s]) & b:
				ItemIcons.draw(self, Gear.TOOL_IDS[b], Vector2(cx + 8, y - 4), 16, Gfx.TEXT)
				cx += 22
				any = true
		for k in Gear.SLOTS:
			var gid := gear.slot_id(s, k)
			if gid != "":
				ItemIcons.draw(self, gid, Vector2(cx + 8, y - 4), 16, Gfx.GOLD if gear.has_mk2(gid) else Gfx.TEXT)
				draw_string(Gfx.bold(), Vector2(cx + 18, y + 1), "×%d" % gear.slot_n(s, k), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.TEXT)
				cx += 42
				any = true
		if not any:
			draw_string(Gfx.font(), Vector2(cx, y), "No kit", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Gfx.TEXT_DIM, 0.7))
	y = r.end.y - 44
	var eid := gear.echo_id()
	if eid != "":
		ItemIcons.draw(self, eid, Vector2(x + 8, y - 4), 16, Gfx.GHOST_TINT)
		draw_string(Gfx.bold(), Vector2(x + 22, y + 1), Progression.item(eid)["name"].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.GHOST_TINT)
	else:
		draw_string(Gfx.font(), Vector2(x, y + 1), "No echo-tech slotted", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Gfx.TEXT_DIM, 0.7))
	if gear.cell:
		ItemIcons.draw(self, "extra_loop_cell", Vector2(r.end.x - 110, y - 4), 16, Gfx.GOLD)
		draw_string(Gfx.bold(), Vector2(r.end.x - 98, y + 1), "+1 LOOP", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.GOLD)
	var ky := r.end.y - 14
	# (a gamepad: the hideout is a row of the pause menu, Start; the keyboard's H goes straight there)
	var kx := Gfx.key_hint(self, Vector2(x, ky), "H", hideout_caption(), 11)
	if can_edit():
		var what: String = "Trim echo" if eid == "echo_trim" else "Delay echo"
		if GameSettings.inst().using_pad:
			what = "click: " + what          # L-stick click: say it's a press, not a stick move
		Ui.key_hint(self, Vector2(x + kx + 6, ky), "T", what, 11)


## The pause menu (or a question) is up: the loadout card and the kit chips wait under it
## (this canvas layer sits over the HUD's, where the pause menu is drawn).
func covered() -> bool:
	var g = _g()
	var cf = g.get("confirm")
	return g.get("pause_open") == true or (cf != null and not cf.is_empty())


## The loadout card's way to the hideout: H on the keyboard; a gamepad goes through the pause
## menu (Start), whose Hideout row it is.
func hideout_caption() -> String:
	return "Pause › Hideout" if GameSettings.inst().using_pad else "Hideout"


func can_edit() -> bool:
	var g = _g()
	var gear: Gear = g.level.gear
	return gear != null and gear.echo_id() in ["echo_trim", "delay_line"] and not g.recordings.is_empty() \
		and g.state_name() == "BRIEFING"


func begin_edit() -> void:
	editing = true
	edit_sel = clampi(edit_sel, 0, _g().recordings.size() - 1)
	_reset_amount()


func _reset_amount() -> void:
	var g = _g()
	var rec: Dictionary = g.recordings[edit_sel]
	if _g().level.gear.echo_id() == "echo_trim":
		edit_ticks = mini(rec["frames"].size(), g.loop_ticks)
	else:
		edit_ticks = 0


func handle_edit(event: InputEvent) -> void:
	var g = _g()
	if not can_edit():
		editing = false
		return
	var kc := -1
	if event is InputEventKey and event.pressed:
		kc = event.physical_keycode
	elif event is InputEventJoypadButton and event.pressed:     # gamepad: D-pad, A apply, B / L-stick close
		kc = {JOY_BUTTON_DPAD_UP: KEY_UP, JOY_BUTTON_DPAD_DOWN: KEY_DOWN, JOY_BUTTON_DPAD_LEFT: KEY_LEFT,
			JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT, JOY_BUTTON_A: KEY_ENTER, JOY_BUTTON_B: KEY_ESCAPE,
			JOY_BUTTON_LEFT_STICK: KEY_T}.get(event.button_index, -1)
	if kc < 0:
		return
	var trim: bool = g.level.gear.echo_id() == "echo_trim"
	var rec: Dictionary = g.recordings[edit_sel]
	var step := 30   # 0.5 s
	match kc:
		KEY_ESCAPE, KEY_T:
			editing = false
		KEY_W, KEY_UP:
			edit_sel = posmod(edit_sel - 1, g.recordings.size())
			_reset_amount()
		KEY_S, KEY_DOWN:
			edit_sel = posmod(edit_sel + 1, g.recordings.size())
			_reset_amount()
		KEY_A, KEY_LEFT:
			edit_ticks = maxi(edit_ticks - step, 0 if not trim else 30)
		KEY_D, KEY_RIGHT:
			var top: int = mini(rec["frames"].size(), g.loop_ticks) if trim else Progression.MAX_DELAY_TICKS - int(rec.get("delay", 0))
			edit_ticks = mini(edit_ticks + step, top)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if trim and edit_ticks < rec["frames"].size():
				g.net.request("trim", edit_sel * 100000 + edit_ticks)
			elif not trim and edit_ticks > 0:
				g.net.request("delay", edit_sel * 100000 + edit_ticks)
			editing = false


func _draw_editor() -> void:
	var g = _g()
	var trim: bool = g.level.gear.echo_id() == "echo_trim"
	var n: int = g.recordings.size()
	var x0 := 24.0 + 390.0 + 16.0     # beside the briefing card (hud.gd _draw_briefing), never under it
	var r := Rect2(x0, 96, minf(600.0, W - x0 - 24.0), 120 + n * 30)
	Ui.scrim(self, Rect2(-W, -H, W * 3, H * 3), 0.7)
	Ui.panel(self, r, 1, 1.0, Gfx.GHOST_TINT)
	var x := r.position.x + 22
	ItemIcons.draw(self, "echo_trim" if trim else "delay_line", Vector2(x + 10, r.position.y + 30), 22, Gfx.GHOST_TINT)
	draw_string(Gfx.heading(), Vector2(x + 30, r.position.y + 38), "Echo Trim" if trim else "Delay Line", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Gfx.TEXT)
	draw_string(Gfx.font(), Vector2(x + 170, r.position.y + 37),
		"Cut an echo's tail: it stands still from there." if trim else "Start an echo later (up to 3 s in total).",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM)
	var bar_x := x + 70
	var bar_w := r.size.x - 120
	var loop: float = maxf(g.loop_ticks, 1)
	for i in n:
		var rec: Dictionary = g.recordings[i]
		var y: float = r.position.y + 70 + i * 30
		var sel: bool = i == edit_sel
		var c: Color = Gfx.PLAYER[rec["player"]]
		if sel:
			Ui.row_select(self, Rect2(r.position.x + 8, y - 4, r.size.x - 16, 26), 1.0, Gfx.GHOST_TINT)
		Ui.crew_chip(self, Vector2(x + 9, y + 9), rec["player"], 18.0, "echo")
		draw_string(Gfx.bold(), Vector2(x + 26, y + 14), g.ghost_tag(rec), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT if sel else Gfx.TEXT_DIM)
		var len_f: float = minf(rec["frames"].size(), loop)
		var bar := Rect2(bar_x, y + 4, bar_w, 10)
		draw_rect(bar, Color(0, 0, 0, 0.4))
		var d0: int = int(rec.get("delay", 0))
		draw_rect(Rect2(bar.position.x + bar_w * d0 / loop, bar.position.y, bar_w * (len_f - d0) / loop, 10), Color(c, 0.45))
		if d0 > 0:
			draw_rect(Rect2(bar.position.x, bar.position.y, bar_w * d0 / loop, 10), Color(1, 1, 1, 0.12))
		for m in rec["marks"]:
			draw_rect(Rect2(bar.position.x + bar_w * float(m["tick"]) / loop - 1, bar.position.y - 2, 2, 14), c)
		if sel:
			if trim:
				var cx: float = bar.position.x + bar_w * edit_ticks / loop
				var ex: float = bar.position.x + bar_w * len_f / loop
				draw_rect(Rect2(cx, bar.position.y, maxf(ex - cx, 0.0), 10), Color(0.05, 0.05, 0.06, 0.85))
				draw_rect(Rect2(cx, bar.position.y + 4, maxf(ex - cx, 0.0), 2), Color(Gfx.DANGER, 0.5))
				draw_rect(Rect2(cx - 1, bar.position.y - 5, 2, 20), Gfx.DANGER)
				draw_string(Gfx.bold(), Vector2(cx + 5, bar.position.y - 3), "Cut %s" % _secs(edit_ticks), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.DANGER)
			elif edit_ticks > 0:
				var sx: float = bar.position.x + bar_w * d0 / loop
				draw_rect(Rect2(sx, bar.position.y - 3, bar_w * edit_ticks / loop, 16), Color(Gfx.GHOST_TINT, 0.35))
				draw_string(Gfx.bold(), Vector2(sx + 4, bar.position.y - 5), "+%s" % _secs(edit_ticks), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.GHOST_TINT)
	var ky := r.end.y - 20
	var kx := r.position.x + 22
	kx += Ui.key_hint(self, Vector2(kx, ky), "W / S", "Echo", 12) + 12
	kx += Ui.key_hint(self, Vector2(kx, ky), "A / D", "Move cut" if trim else "Delay", 12) + 12
	kx += Ui.key_hint(self, Vector2(kx, ky), "ENTER", "Apply", 12) + 12
	Ui.key_hint(self, Vector2(kx, ky), "ESC", "Close", 12)


func _secs(ticks: int) -> String:
	return "%.1f s" % (ticks / 60.0)


# ---------------------------------------------------------------- playing

## The kit slots along the bottom left: a tile per slot with the gadget's icon, its key as a
## badge, charge pips, an accent sweep while its effect runs (or a charge ring while you aim
## it), a ready pulse when there is something right here to use it on (plus the hint), a
## flash when it is used, a shake when an empty one is pressed; empty slots go grey.
var _seen_n := {}            # slot -> charges last frame (a drop = just used: flash)
var _used_at := {}           # slot -> Gfx.now() of that use


## The kit tiles drawn this frame, slot -> rect (UI space): the phone's on-screen kit buttons.
var tile_rects := {}


func _draw_gadgets() -> void:
	tile_rects.clear()
	var g = _g()
	var gear: Gear = g.level.gear
	var me: Actor = g.local_view().actor
	if gear == null or me == null:
		return
	var s := Gear.seat_of(me.player)
	var now := Gfx.now()
	var x := 20.0
	var y := H - 166.0     # S4 above the carried-item chip (58 tall, top at H - 104), never touching it
	var kz: Rect2 = g.hud.touch_zones().get("kit", Rect2())
	if kz.size.x > 0.0:     # a phone: the touch layout's kit row, under the top bar (tiles grow from its outer edge)
		x = kz.position.x
		y = kz.position.y
	var from_right := kz.size.x > 0.0 and kz.get_center().x > W / 2.0
	if from_right:
		x = kz.end.x
	var aim: Dictionary = g.gadget_aim
	var dud: Dictionary = prog.gadgets_fx.last_dud if prog.gadgets_fx != null else {}
	for k in Gear.SLOTS:
		var id := gear.slot_id(s, k)
		if id == "":
			continue
		var left := gear.left(me, k)
		if left < int(_seen_n.get(k, left)):
			_used_at[k] = now
		_seen_n[k] = left
		var ready: bool = left > 0 and not me.cuffed
		var hint: String = Gadgets.hint(gear, g.level, me, id) if ready else ""
		var hot := hint != ""
		var acc := GadgetModels.accent(id)
		var full := gear.slot_n(s, k)
		var hw := Gfx.text_w(Gfx.bold(), hint, 11) + 14.0 if hot else 0.0
		if kz.size.x > 0.0 and hw > 0.0 and hw > kz.size.x - 2.0 * (58.0 + Ui.S3) - 4.0:
			hw = 0.0      # (a phone: no room in the kit row for the words; the tile still glows)
		var shake := 0.0
		if not dud.is_empty() and dud["id"] == id and now - float(dud["at"]) < 0.35:
			shake = sin((now - float(dud["at"])) * 60.0) * 4.0 * (1.0 - (now - float(dud["at"])) / 0.35)
		var tx := x - (58.0 + hw) if from_right else x
		var r := Rect2(tx + shake, y, 58 + hw, 50)
		tile_rects[k] = Rect2(tx, y, 58 + hw, 50)     # (a phone taps the tile: scripts/touch_controls.gd)
		Ui.rrect(self, r, Color(Ui.INK_1, 0.8), Ui.R_MD, Color(Gfx.GOLD, 0.9) if hot else Color(1, 1, 1, 0.08), 1)
		if hot:
			Ui.glow(self, r, Ui.R_MD, Color(Gfx.GOLD, 0.22 + 0.16 * sin(_t * 6.0)), 8)
		# icon tile
		var c := r.position + Vector2(29, 22)
		var tile := Rect2(c - Vector2(19, 18), Vector2(38, 36))
		Ui.rrect(self, tile, Color(acc.darkened(0.75), 0.9) if ready else Color(0.1, 0.1, 0.12, 0.85), Ui.R_SM + 2,
			Color(acc, 0.35) if ready else Color(1, 1, 1, 0.05), 1)
		var pop := 1.0
		var ut: float = now - float(_used_at.get(k, -10.0))
		if ut < 0.35:
			pop = 1.0 + 0.25 * sin(ut / 0.35 * PI)
		var ic := Gfx.GOLD if gear.has_mk2(id) else Gfx.TEXT
		ItemIcons.draw(self, id, c, 26 * pop, ic if ready else Color(0.55, 0.56, 0.6, 0.45))
		# the effect running (sweep), or aiming (charge ring)
		var sweep := _active_frac(gear, g.level, me, id)
		var ring_r := 23.0
		if int(aim.get("slot", -1)) == k:
			var ch := clampf((now - float(aim["t0"])) / 0.35, 0.0, 1.0)
			draw_arc(c, ring_r, -PI / 2, -PI / 2 + TAU * ch, 32, acc, 3.0, true)
			if ch >= 1.0:
				draw_arc(c, ring_r + 2.0 + 2.0 * sin(_t * 10.0), 0, TAU, 32, Color(acc, 0.4), 1.5, true)
		elif sweep > 0.0:
			draw_arc(c, ring_r, 0, TAU, 32, Color(acc, 0.15), 3.0, true)
			draw_arc(c, ring_r, -PI / 2, -PI / 2 + TAU * sweep, 32, acc, 3.0, true)
		if ut < 0.45:
			var q := ut / 0.45
			draw_arc(c, ring_r + q * 14.0, 0, TAU, 32, Color(acc, (1.0 - q) * 0.9), 2.5 * (1.0 - q) + 0.5, true)
		# charge pips
		var pw := 7.0
		var px := c.x - (full * pw + (full - 1) * 3.0) / 2.0
		for i in full:
			var pr := Rect2(px + i * (pw + 3.0), r.end.y - 7.0, pw, 3.0)
			if i < left:
				draw_rect(pr, acc if ready else Color(acc, 0.4))
			else:
				draw_rect(pr, Color(1, 1, 1, 0.14))
		# key badge, top-left of the tile
		if not Touch.on:      # (a phone taps the tile itself: no key on it)
			Ui.keycap(self, r.position + Vector2(-4, 6), GameSettings.inst().hint("p1_gadget%d" % (k + 1)), 10, 1.0 if ready else 0.5)
		if hot and hw > 0.0:
			draw_string(Gfx.bold(), r.position + Vector2(58, 29), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(11, Ui.tmin()), Gfx.GOLD)
		x += -(r.size.x + Ui.S3) if from_right else r.size.x + Ui.S3


## 0..1 left of this player's running effect of a gadget (skates, box, EMP, jammer, veil,
## decoy, anchor, goo), 0 when none is running. Read-only.
func _active_frac(gear: Gear, lv: Level, me: Actor, id: String) -> float:
	match id:
		"speed_skates", "cardboard_box":
			var t := Gadgets.active_left(gear, lv, me, id)
			var full: float = float(Gadgets.v(Gadgets.SKATE_T if id == "speed_skates" else Gadgets.BOX_T, gear.has_mk2(id))) / 60.0
			return clampf(t / full, 0.0, 1.0) if t > 0.0 else 0.0
	var best := 0.0
	for e in gear.fx:
		if GadgetModels.FX_ID.get(String(e["k"]), "") != id or String(e.get("by", "")) != me.tag:
			continue
		var span := float(int(e["until"]) - int(e["t0"]))
		if span <= 0.0 or span > 60.0 * 600.0:
			continue
		best = maxf(best, clampf(float(int(e["until"]) - lv.tick) / span, 0.0, 1.0))
	return best


func _draw_scanner() -> void:
	var g = _g()
	var gear: Gear = g.level.gear
	if gear == null or not gear.any_tool(Gear.T_SCANNER):
		return
	var left: int = g.level.police_ticks
	if left > 0:
		Gfx.pill(self, Vector2(W / 2.0, 106), "POLICE SCANNER  ·  ETA %.1f s  ·  +4 s" % (left / 60.0), 11,
			Color(0, 0, 0, 0.6), Gfx.GOLD, 9)


## Hud by path, not class name (scripts/web_loader.gd: the menus compile apart from the HUD in
## the browser's start-up).
static func _hud() -> Script:
	return load("res://scripts/hud.gd")
