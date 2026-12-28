class_name ModesHud
extends RefCounted
## Game-mode overlays on the HUD (docs/MODES.md), kept apart from hud.gd: the mode chip and
## active modifiers under the job title, the speedrun clock, the briefing's mode panel
## (modifiers, boons, mastery challenges, today's best), the run summary over the win card,
## the lobby's mode line, and the Lights Out look of the 3D level. Render only.

const BoardUi := preload("res://scripts/modes_ui.gd")


static func _active(g) -> bool:
	return g.modes.mode() != Modes.STANDARD or g.modes.mods() != 0 or (g.level and g.level.gear and g.level.gear.mode_bits != 0)


static func _bits(g) -> int:
	return g.level.gear.mode_bits if g.level and g.level.gear else Modes.sim_bits_of(g.modes.code)


## Under the job title: the mode badge and one round glyph per modifier; the run clock.
static func draw_top(ci: CanvasItem, g, t: float) -> void:
	if not _active(g) or g.state_name() == "BRIEFING":
		return          # (the briefing's own mode panel shows it all)
	var m: int = g.modes.mode()
	var info: Dictionary = Modes.MODE_INFO[m]
	var x := 22.0
	var y := 78.0
	var label := String(info["name"])
	if m == Modes.SPREE:
		label += "  ·  JOB %d / %d" % [Modes.stage_of(g.modes.code) + 1, Modes.SPREE_LEN]
	var r := Ui.badge(ci, Vector2(x + Ui.eyebrow_w(label) / 2.0 + 8, y), label, info["col"])
	x = r.end.x + 10
	# each modifier's name for the first 6 s of a loop (icon + name), then just the icon
	var named: bool = g.state_name() == "PLAYING" and g.tick < 360
	for mm in Modes.mod_list(_bits(g) & Modes.MOD_MASK):
		BoardUi.draw_mod_icon(ci, Vector2(x + 9, y), mm, 9.0)
		x += 22
		if named:
			var nm := String(mm["name"])
			Gfx.pill(ci, Vector2(x + Gfx.text_w(Gfx.bold(), nm, 12) / 2.0 + 6, y), nm, 12, Color(Ui.INK_1, 0.75), Gfx.TEXT, 6)
			x += Gfx.text_w(Gfx.bold(), nm, 12) + 22
	# speedrun: the run clock against the target
	if _bits(g) & Modes.M_SPEED and g.state_name() in ["PLAYING", "BRIEFING", "FAILED", "WON"]:
		var used := Modes.run_ticks(g)
		var target := Modes.speed_target(g)
		var over := used > target
		var s := "RUN %s / %s" % [g.fmt_time(used), g.fmt_time(target)]
		x += 8
		# a fixed width (the widest clock), so the badge never shifts as the seconds tick
		var bw := maxf(Ui.badge_w("RUN 88:88 / 88:88"), Ui.badge_w(s))
		Ui.badge(ci, Vector2(x + bw / 2.0, y), s, Gfx.DANGER if over else Gfx.GOOD)


## Briefing: a panel on the right with the mode, its modifiers and boons, and this job's
## mastery challenges (ticked once done on this save).
## The briefing's Mastery / modifiers card (top right), where draw_briefing puts it once its
## entrance is done (design_hud.gd keeps the briefing's tips clear of it).
static func briefing_rect(g) -> Rect2:
	var bits := _bits(g)
	var ml := Modes.mod_list(bits & Modes.MOD_MASK)
	var boons := (bits >> 8) & Modes.BOON_MASK
	var bl: Array = Modes.BOONS.filter(func(b): return boons & int(b["bit"]))
	var plain: bool = g.modes.mode() == Modes.STANDARD and ml.is_empty() and bl.is_empty() and not (bits & Modes.M_SPEED)
	var h := 116.0 if plain else 136.0 + ml.size() * 54.0 + (bl.size() * 20.0 + 22.0 if not bl.is_empty() else 0.0) + 86.0
	return Rect2(Hud.W - Hud.EDGE - 360, 72, 360, h)


static func draw_briefing(ci: CanvasItem, g, t: float) -> void:
	var md: Modes = g.modes
	var bits := _bits(g)
	var mods := bits & Modes.MOD_MASK
	var boons := (bits >> 8) & Modes.BOON_MASK
	var since: float = t - g.fx_card_at
	var e := Ui.ease_out((since - 0.08) / 0.3)
	var ml := Modes.mod_list(mods)
	var bl: Array = Modes.BOONS.filter(func(b): return boons & int(b["bit"]))
	var m := md.mode()
	# a plain contract with nothing on it: only the mastery challenges (no empty mode header)
	var plain: bool = m == Modes.STANDARD and ml.is_empty() and bl.is_empty() and not (bits & Modes.M_SPEED)
	var h := 136.0 + ml.size() * 54.0 + (bl.size() * 20.0 + 22.0 if not bl.is_empty() else 0.0) + 86.0
	if plain:
		h = 116.0
	var W: float = Hud.W
	var r := Rect2(W - Hud.EDGE - 360 + (1.0 - e) * 30.0, 72, 360, h)
	var acc: Color = Modes.MODE_INFO[m]["col"]
	Ui.panel(ci, r, 1, e, acc)
	var x := r.position.x + 24
	var y := r.position.y + 30
	if plain:
		y -= 30
		_draw_mastery(ci, g, md, x, y, r, e)
		return
	Ui.eyebrow(ci, Vector2(x, y), String(Modes.MODE_INFO[m]["tag"]).to_upper(), Color(acc, 0.9 * e))
	var title := String(Modes.MODE_INFO[m]["name"])
	if m == Modes.DAILY:
		title += "  " + Modes.date_text(Modes.day_of(md.code))
	elif m == Modes.SPREE:
		title = "Spree  ·  Job %d of %d" % [Modes.stage_of(md.code) + 1, Modes.SPREE_LEN]
	Ui.display(ci, Vector2(x, y + 30), title, 20, Color(Gfx.TEXT, e))
	y += 52
	if ml.is_empty():
		ci.draw_string(Gfx.font(), Vector2(x, y + 8), "No modifiers on this job.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT_DIM, e))
		y += 22
	else:
		Ui.eyebrow(ci, Vector2(x, y + 4), "MODIFIERS  ·  +%d%% PAYOUT" % Modes.mod_bonus(mods), Color(Gfx.GOLD, 0.85 * e))
		y += 16
		for mm in ml:
			BoardUi.draw_mod_icon(ci, Vector2(x + 10, y + 10), mm, 10.0)
			ci.draw_string(Gfx.bold(), Vector2(x + 28, y + 8), String(mm["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(Gfx.TEXT, e))
			ci.draw_multiline_string(Gfx.font(), Vector2(x + 28, y + 23), String(mm["desc"]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 56, 11,
				2, Color(Gfx.TEXT_DIM.lightened(0.12), e))
			y += 54
	if not bl.is_empty():
		Ui.eyebrow(ci, Vector2(x, y + 6), "ON YOUR SIDE", Color(Gfx.GOOD, 0.85 * e))
		y += 10
		for b in bl:
			y += 20
			ci.draw_string(Gfx.font(), Vector2(x, y), "%s: %s" % [String(b["name"]).replace("Hire: ", ""), b["desc"]],
				HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 48, 12, Color(Gfx.TEXT, e))
		y += 4
	# mastery
	y += 12
	Ui.rule(ci, Vector2(x, y), r.size.x - 44, Color(1, 1, 1, 0.08 * e))
	_draw_mastery(ci, g, md, x, y, r, e)
	if m in [Modes.DAILY, Modes.WEEKLY]:
		var best := md.best_for(m)
		var bs := ("Your best: %s" % Ui.num(int(best["score"]))) if not best.is_empty() else "First clear pays a bonus"
		if m == Modes.DAILY and md.streak_now() > 0:
			bs += "  ·  Streak %d" % md.streak_now()
		# (top right, on the eyebrow's line: under the title it ran into the modifiers)
		ci.draw_string(Gfx.font(), Vector2(r.end.x - 22 - Gfx.text_w(Gfx.font(), bs, 11), r.position.y + 30), bs, HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
			Color(Gfx.TEXT_DIM.lightened(0.12), e))


static func _draw_mastery(ci: CanvasItem, g, md, x: float, y: float, r: Rect2, e: float) -> void:
	y += 18
	Ui.eyebrow(ci, Vector2(x, y), "MASTERY  ·  THIS JOB", Color(Gfx.TEXT_DIM, e))
	var have := int(md.mastery.get(str(g.level_index), 0))
	y += 8
	y += 2
	for c in Modes.CHALLENGES:
		y += 20
		var done := have & int(c["bit"]) != 0
		if done:
			Ui.check(ci, Vector2(x + 5, y - 4), 4.0, Gfx.GOOD, 1.8)
		else:
			ci.draw_arc(Vector2(x + 5, y - 4), 4.5, 0, TAU, 12, Color(Gfx.TEXT_DIM, 0.6 * e), 1.2)
		ci.draw_string(Gfx.bold(), Vector2(x + 16, y), String(c["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Color(Gfx.GOOD if done else Gfx.TEXT, e))
		ci.draw_string(Gfx.font(), Vector2(x + 118, y), String(c["desc"]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 142, 11,
			Color(Gfx.TEXT_DIM.lightened(0.12), e))


## Over the win card: the run summary (time, loops, loot, stealth, score) and mastery.
static func draw_won(ci: CanvasItem, g, t: float, card: Rect2) -> void:
	var run: Dictionary = g.modes.last_run
	if run.is_empty() or not run.get("won", false):
		return
	var since: float = t - g.fx_card_at
	var a := Ui.ease_out((since - 0.5) / 0.3)
	if a <= 0.0:
		return
	var m := int(run["mode"])
	var acc: Color = Modes.MODE_INFO[m]["col"]
	if Ui.compact:      # a phone: one short strip over the card (it shows the time and loops itself)
		var sr := Rect2(card.position.x, card.position.y - 56 - (1.0 - a) * 6.0, card.size.x, 40)
		if sr.position.y < 4.0:
			# a short screen (a 360 px tall phone, a browser bar): no room above the card, so the
			# strip's line sits inside the card, under its stamp, without a panel of its own
			sr = Rect2(card.position.x + 4, card.position.y + 30, card.size.x - 8, 40)
		else:
			Ui.panel(ci, sr, 1, a, acc)
		var lab := "%s  ·  SCORE %s" % [String(Modes.MODE_INFO[m]["name"]).to_upper(), Ui.num(int(run["score"]))]
		Ui.eyebrow(ci, Vector2(sr.position.x + 18, sr.position.y + 25), lab, Color(acc, 0.9 * a))
		var cx2 := sr.end.x - 18
		for i in range(Modes.CHALLENGES.size() - 1, -1, -1):
			var c: Dictionary = Modes.CHALLENGES[i]
			var ok2: bool = int(run["challenges"]) & int(c["bit"]) != 0
			var nm := String(c["name"])
			cx2 -= Gfx.text_w(Gfx.bold(), nm, 12)
			ci.draw_string(Gfx.bold(), Vector2(cx2, sr.position.y + 25), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
				Color(Gfx.GOOD if ok2 else Gfx.TEXT_DIM.lightened(0.12), a))
			if ok2:
				Ui.check(ci, Vector2(cx2 - 10, sr.position.y + 21), 4.0, Gfx.GOOD, 1.8)
			else:
				ci.draw_arc(Vector2(cx2 - 10, sr.position.y + 21), 4.5, 0, TAU, 12, Color(Gfx.TEXT_DIM, 0.5 * a), 1.2)
			cx2 -= 30
		return
	var r := Rect2(card.position.x, card.position.y - 148 - (1.0 - a) * 10.0, card.size.x, 116)
	Ui.panel(ci, r, 1, a, acc)
	var x := r.position.x + 22
	Ui.eyebrow(ci, Vector2(x, r.position.y + 26), "RUN SUMMARY  ·  %s" % Modes.MODE_INFO[m]["name"], Color(acc, 0.9 * a))
	var stats := [["TIME", g.fmt_time(int(run["ticks"]))], ["LOOPS", "%d / par %d" % [run["loops"], run["par"]]],
		["TAKE", Progression.money(int(run["loot"]))], ["STEALTH", String(run["stealth"])], ["SCORE", Ui.num(int(run["score"]))]]
	var cw := (r.size.x - 44) / stats.size()
	for i in stats.size():
		var sx := x + i * cw
		Ui.eyebrow(ci, Vector2(sx, r.position.y + 50), stats[i][0], Color(Gfx.TEXT_DIM, a))
		var col := Gfx.GOLD if i == 4 else (BoardUi._stealth_col(stats[i][1]) if i == 3 else Gfx.TEXT)
		Ui.display(ci, Vector2(sx, r.position.y + 76), stats[i][1], 20, Color(col, a))
	# mastery ticks + unlocks
	var y := r.position.y + 100
	var cx := x
	for c in Modes.CHALLENGES:
		var ok: bool = int(run["challenges"]) & int(c["bit"]) != 0
		if ok:
			Ui.check(ci, Vector2(cx + 5, y - 4), 4.0, Gfx.GOOD, 1.8)
		else:
			ci.draw_arc(Vector2(cx + 5, y - 4), 4.5, 0, TAU, 12, Color(Gfx.TEXT_DIM, 0.5 * a), 1.2)
		ci.draw_string(Gfx.bold(), Vector2(cx + 15, y), String(c["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
			Color(Gfx.GOOD if ok else Gfx.TEXT_DIM.lightened(0.12), a))
		cx += 30 + Gfx.text_w(Gfx.bold(), String(c["name"]), 11)
	var note := ""
	if run.get("spree_paid", 0) > 0:
		note = "Spree complete: the bag pays %s" % Progression.money(int(run["spree_paid"]))
	elif not (run.get("unlocked", []) as Array).is_empty():
		note = "Unlocked: " + ", ".join((run["unlocked"] as Array).map(func(id): return Cosmetics.item(id).get("name", id)))
	elif m in [Modes.DAILY, Modes.WEEKLY]:
		var best: Dictionary = g.modes.best_for(m)
		note = "New best" if not best.is_empty() and int(best["score"]) == int(run["score"]) else ""
	if note != "":
		ci.draw_string(Gfx.bold(), Vector2(r.end.x - 22 - Gfx.text_w(Gfx.bold(), note, 11), y), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
			Color(Gfx.GOLD, a))


## The lobby: which mode the host picked (everyone sees it).
static func draw_lobby_mode(ci: CanvasItem, g, c: Vector2, right_edge := false) -> void:
	var m: int = g.modes.mode() if not g.net.is_host else g.lobby_mode
	var info: Dictionary = Modes.MODE_INFO[m]
	var mods := Modes.mods_of(g.modes.code) if not g.net.is_host else Modes.mods_of(g.modes.code_for(m))
	var s := "%s%s" % [String(info["name"]).to_upper(), ("  ·  " + Modes.mod_names(mods).to_upper()) if mods else ""]
	if right_edge:     # c is the badge's right end
		c.x -= Ui.badge_w(s, 11, 12.0) / 2.0
	Ui.badge(ci, c, s, info["col"], 11, 12.0)


## Lights Out: the ceiling lamps go dark except a few red emergency lights, the scene dims.
static func apply_visuals(heist: Node, bits: int) -> void:
	if not (bits & Modes.M_LIGHTS) or heist == null:
		return
	var i := 0
	for n in heist.get_children():
		if n is OmniLight3D and is_equal_approx((n as OmniLight3D).omni_attenuation, 1.6):
			i += 1
			if i % 4 == 0:
				n.light_color = Color(1.0, 0.32, 0.26)
				n.light_energy = 1.4
			else:
				n.visible = false
	var env_node = heist.get("_env_node")
	if env_node is WorldEnvironment and env_node.environment:
		env_node.environment.adjustment_brightness = 0.8
		env_node.environment.tonemap_exposure = 0.5
		env_node.environment.glow_intensity = 0.9     # the red emergency lights bloom in the dark
