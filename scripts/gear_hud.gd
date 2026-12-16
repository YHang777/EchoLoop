extends Control
## Small progression overlays on top of the game HUD (drawn on their own canvas layer):
##   title     - a hideout chip with the wallet
##   briefing  - the crew's loadout card, and the Echo Trim / Delay Line editor (T)
##   playing   - gadget chips (1 smoke, 2 wedge) and the Police Scanner ETA
##   busted    - what walking away from a bust would cost

# the heist HUD's canvas (grows past 1152 x 648 on ultrawide / taller screens)
var W: float:
	get: return Hud.W
var H: float:
	get: return Hud.H

var prog                       # Progression
var editing := false           # Echo Trim / Delay Line editor open
var edit_sel := 0
var edit_ticks := 0            # trim: cut point; delay: ticks to add
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _g():
	return prog.game


func _draw() -> void:
	var g = _g()
	if g == null or g.level == null or g.intro != null or prog.ui_blocking():
		return
	var st: String = g.state_name()
	match st:
		"TITLE":
			if not g.settings_open:
				_draw_title_chip()
		"BRIEFING":
			if not g.settings_open:
				_draw_loadout_card()
				if editing:
					_draw_editor()
		"PLAYING":
			_draw_gadgets()
			_draw_scanner()
		"FAILED":
			if g.spotted_by == "police" and g.spotted_actor == null and Gfx.now() - g.fx_card_at > 0.3:
				if prog.bust_sticks(g):
					Gfx.pill(self, Vector2(W / 2.0, H - 96), "Walk away now and it counts as a bust: kit lost, Heat +2.   Retrying costs nothing.",
						12, Color(0, 0, 0, 0.6), Color(Gfx.DANGER, 0.95), 10)
				else:
					Gfx.pill(self, Vector2(W / 2.0, H - 96), "First loop: retrying or walking away costs no Heat.",
						12, Color(0, 0, 0, 0.6), Color(Gfx.TEXT_DIM, 0.95), 10)


# ---------------------------------------------------------------- title

func _draw_title_chip() -> void:
	var r := Rect2(W - 300, 18, 282, 54)
	Gfx.rrect(self, r, Color(Gfx.PANEL, 0.8), 6, Gfx.PANEL_EDGE, 1)
	draw_string(Gfx.font(), r.position + Vector2(178, 44), "HEAT", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Gfx.TEXT_DIM)
	# on the title the gamepad opens the hideout with X (Progression._unhandled_input)
	var gs := GameSettings.inst()
	var key := gs.code_label("jb:%d" % JOY_BUTTON_X) if gs.using_pad else "H"
	var kw := Gfx.key_hint(self, r.position + Vector2(14, 22), key, "HIDEOUT", 12)
	draw_string(Gfx.font(), r.position + Vector2(14, 44), "CREW FUND", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Gfx.TEXT_DIM)
	draw_string(Gfx.heading(), r.position + Vector2(72, 45), Progression.money(prog.crew_fund), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.GOLD)
	draw_string(Gfx.font(), r.position + Vector2(130, 44), "RANK %d" % prog.rank(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Gfx.TEXT_DIM)
	_heat_bars(r.position + Vector2(208, 37), prog.heat, 9.0, 7.0)
	draw_string(Gfx.font(), r.position + Vector2(kw + 22, 26), "armory · workshop · contracts", HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
		Color(Gfx.TEXT_DIM, 0.7))


func _heat_bars(p: Vector2, lv: int, w: float, h: float) -> void:
	for i in 5:
		var on := i < lv
		var col := Color(1, 1, 1, 0.12)
		if on:
			col = Gfx.GOLD.lerp(Gfx.DANGER, float(i) / 4.0)
		draw_rect(Rect2(p + Vector2(i * (w + 2), 0), Vector2(w, h)), col)


# ---------------------------------------------------------------- briefing

func _draw_loadout_card() -> void:
	var g = _g()
	var gear: Gear = g.level.gear
	if gear == null:
		return
	var shown := mini(g.players.size(), 4)     # every crew seat (A-D)
	var hgt := 108.0 + shown * 22.0
	var r := Rect2(W - 24 - 318, H - 50 - hgt, 318, hgt)
	Gfx.rrect(self, r, Color(Gfx.PANEL, 0.9), 6, Gfx.PANEL_EDGE, 1)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Color(Gfx.GOLD, 0.9))
	var x := r.position.x + 16
	var y := r.position.y + 24
	draw_string(Gfx.font(), Vector2(x, y), "LOADOUT", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	draw_string(Gfx.font(), Vector2(r.end.x - 98, y), "HEAT", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.TEXT_DIM)
	_heat_bars(Vector2(r.end.x - 66, y - 8), gear.heat, 8.0, 8.0)
	y += 10
	for i in mini(g.players.size(), 4):
		var p: String = g.players[i]
		var s := Gear.seat_of(p)
		y += 22
		Gfx.player_shape(self, p, Vector2(x + 5, y - 4), 5, Gfx.PLAYER[p])
		var cx := x + 20
		var any := false
		for b in Gear.TOOL_IDS:
			if int(gear.tools[s]) & b:
				ItemIcons.draw(self, Gear.TOOL_IDS[b], Vector2(cx + 8, y - 4), 16, Gfx.TEXT)
				cx += 22
				any = true
		for pair in [["smoke_charge", gear.smoke[s]], ["door_wedge", gear.wedge[s]]]:
			if int(pair[1]) > 0:
				ItemIcons.draw(self, pair[0], Vector2(cx + 8, y - 4), 16, Gfx.TEXT)
				draw_string(Gfx.bold(), Vector2(cx + 18, y + 1), "×%d" % int(pair[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.TEXT)
				cx += 42
				any = true
		if not any:
			draw_string(Gfx.font(), Vector2(cx, y), "no kit", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Gfx.TEXT_DIM, 0.7))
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
	var kx := Gfx.key_hint(self, Vector2(x, ky), "H", "hideout", 11)
	if can_edit():
		var what: String = "trim echo" if eid == "echo_trim" else "delay echo"
		if GameSettings.inst().using_pad:
			what = "click: " + what          # L-stick click: say it's a press, not a stick move
		Gfx.key_hint(self, Vector2(x + kx + 6, ky), "T", what, 11)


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
	var r := Rect2(W / 2.0 - 160, 96, 600, 120 + n * 30)
	draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.35))
	Gfx.rrect(self, r, Color(0.035, 0.038, 0.045, 0.97), 6, Color(1, 1, 1, 0.1), 1)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Gfx.GHOST_TINT)
	var x := r.position.x + 22
	ItemIcons.draw(self, "echo_trim" if trim else "delay_line", Vector2(x + 10, r.position.y + 30), 22, Gfx.GHOST_TINT)
	draw_string(Gfx.heading(), Vector2(x + 30, r.position.y + 38), "ECHO TRIM" if trim else "DELAY LINE", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Gfx.TEXT)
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
			draw_rect(Rect2(r.position.x + 8, y - 4, r.size.x - 16, 26), Color(1, 1, 1, 0.06))
			draw_rect(Rect2(r.position.x + 8, y - 4, 2, 26), Gfx.GHOST_TINT)
		Gfx.player_shape(self, rec["player"], Vector2(x + 8, y + 9), 5, c.lerp(Gfx.GHOST_TINT, 0.4), 1.5)
		draw_string(Gfx.bold(), Vector2(x + 20, y + 14), g.ghost_tag(rec), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT if sel else Gfx.TEXT_DIM)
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
				draw_string(Gfx.bold(), Vector2(cx + 5, bar.position.y - 3), "cut %s" % _secs(edit_ticks), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.DANGER)
			elif edit_ticks > 0:
				var sx: float = bar.position.x + bar_w * d0 / loop
				draw_rect(Rect2(sx, bar.position.y - 3, bar_w * edit_ticks / loop, 16), Color(Gfx.GHOST_TINT, 0.35))
				draw_string(Gfx.bold(), Vector2(sx + 4, bar.position.y - 5), "+%s" % _secs(edit_ticks), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.GHOST_TINT)
	var ky := r.end.y - 20
	var kx := r.position.x + 22
	kx += Gfx.key_hint(self, Vector2(kx, ky), "W / S", "echo", 12) + 12
	kx += Gfx.key_hint(self, Vector2(kx, ky), "A / D", "move cut" if trim else "delay", 12) + 12
	kx += Gfx.key_hint(self, Vector2(kx, ky), "ENTER", "apply", 12) + 12
	Gfx.key_hint(self, Vector2(kx, ky), "ESC", "close", 12)


func _secs(ticks: int) -> String:
	return "%.1f s" % (ticks / 60.0)


# ---------------------------------------------------------------- playing

func _draw_gadgets() -> void:
	var g = _g()
	var gear: Gear = g.level.gear
	var me: Actor = g.local_view().actor
	if gear == null or me == null:
		return
	var s := Gear.seat_of(me.player)
	var x := 16.0
	var y := H - 124.0
	for k in 2:
		if int([gear.smoke, gear.wedge][k][s]) <= 0:
			continue
		var id: String = ["smoke_charge", "door_wedge"][k]
		var left := gear.left(me, k)
		var ready: bool = left > 0 and not me.cuffed
		var hot: bool = k == 1 and gear.can_wedge(g.level, me)
		var r := Rect2(x, y, 142, 34)
		Gfx.rrect(self, r, Color(0, 0, 0, 0.5), 5, Color(Gfx.GOLD, 0.9) if hot else Color(1, 1, 1, 0.1), 1)
		Gfx.key_hint(self, r.position + Vector2(9, 22), str(k + 1), "", 11, 1.0 if ready else 0.4)
		ItemIcons.draw(self, id, r.position + Vector2(48, 17), 20, Gfx.TEXT if ready else Color(Gfx.TEXT_DIM, 0.5))
		draw_string(Gfx.bold(), r.position + Vector2(64, 15), ["SMOKE", "WEDGE"][k], HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
			Gfx.GOLD if hot else (Gfx.TEXT if ready else Gfx.TEXT_DIM))
		draw_string(Gfx.heading(), r.position + Vector2(64, 29), "×%d" % left, HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			Gfx.TEXT if ready else Color(Gfx.TEXT_DIM, 0.6))
		if hot:
			draw_string(Gfx.font(), r.position + Vector2(98, 29), "door!", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Gfx.GOLD)
		x += 150


func _draw_scanner() -> void:
	var g = _g()
	var gear: Gear = g.level.gear
	if gear == null or not gear.any_tool(Gear.T_SCANNER):
		return
	var left: int = g.level.police_ticks
	if left > 0:
		Gfx.pill(self, Vector2(W / 2.0, 106), "POLICE SCANNER  ·  ETA %.1f s  ·  +4 s" % (left / 60.0), 11,
			Color(0, 0, 0, 0.6), Gfx.GOLD, 9)
