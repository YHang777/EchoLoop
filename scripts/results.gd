class_name Results
extends Node
## The end of a heist and of a bust, and the money moments in between:
##   - star goals: every heist has 3 (goals()): "Done in N loops or fewer" (the par), "No
##     alarms" (nobody cuffed, no alarm but the loot's own) and a bonus one from the map (its
##     gold bar / diamond, else every coin, else nobody seen). The win card shows which were
##     met, the run's time against the best time, and a "New record!" moment. The goals ever
##     met per heist are kept in the save (Progression.star_goals, a 3-bit mask), and the
##     star count (best_stars, [stars] section) is how many of them.
##   - the fail card: one clear recap line ("Spotted by the guard at 0:42"), the advice from
##     Onboarding.fail_info(), and a small map with a pin where it went wrong.
##   - loot pop-ups: lifting a valuable floats its value ("+$400") over it.
## Display and save only: nothing here is read by the simulation (the goals read the sim's
## state at the win, after the fact), so online every PC works it out the same and keeps its own.

const CARD_H := 318.0
const FAIL_H := 236.0
const POP_S := 1.3

var game
var _pops: Array = []           # [world px, text, born, big]
var _seen := {}                 # item index -> [carried?, gone?] last frame
var _level_id := 0
var _last_tick := 0
var _cuff := {}                 # the last cuff of this loop (the police overwrite last_catch)
var _layer: CanvasLayer
var _ui: Control


func _ready() -> void:
	name = "Results"
	_layer = CanvasLayer.new()
	_layer.layer = 2
	add_child(_layer)
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw_ui)
	_layer.add_child(_ui)


# ---------------------------------------------------------------- star goals

static func _bonus_kinds(lv: Level) -> Array:
	var kinds: Array = []
	for it in lv.items:
		var k := String(it["kind"])
		if k in ["gold", "gem"] and not k in kinds:
			kinds.append(k)
	kinds.sort()
	return kinds


static func _coin_count(lv: Level) -> int:
	var n := 0
	for it in lv.items:
		if it["kind"] == "coin":
			n += 1
	return n


## The heist's 3 goals: [{"id", "text"}]. Stable for a heist (it reads the map, not the run).
static func goals(g) -> Array:
	var p: int = g.par()
	var out: Array = [{"id": "loops", "text": "Done in %d loop%s or fewer" % [p, "" if p == 1 else "s"]},
		{"id": "quiet", "text": "No alarms"}]
	var lv: Level = g.level
	var kinds := _bonus_kinds(lv)
	if not kinds.is_empty():
		var names: Array = []
		for k in kinds:
			names.append("the " + Level.item_name(k))
		out.append({"id": "bonus", "text": "Grab " + " and ".join(PackedStringArray(names))})
	elif _coin_count(lv) > 0:
		out.append({"id": "coins", "text": "Pocket every coin"})
	else:
		out.append({"id": "unseen", "text": "Nobody seen"})
	return out


## Which goals this run met: bit i = goals()[i]. Read at the win.
static func met_mask(g) -> int:
	var lv: Level = g.level
	var gear: Gear = lv.gear
	var cuffs: int = gear.cuffs if gear else g.caught_log.size()
	var mask := 0
	if g.loop_no <= g.par():
		mask |= 1
	var src: Dictionary = lv.alarm_src
	if cuffs == 0 and (src.is_empty() or String(src.get("cause", "")) == "theft"):
		mask |= 2
	match String(goals(g)[2]["id"]):
		"bonus":
			if lv.haul >= Modes.max_haul(lv):
				mask |= 4
		"coins":
			if lv.coins_taken >= _coin_count(lv):
				mask |= 4
		"unseen":
			if cuffs == 0 and (gear == null or gear.max_sus <= 0.0):
				mask |= 4
	return mask


static func popcount(m: int) -> int:
	return int(m & 1 != 0) + int(m & 2 != 0) + int(m & 4 != 0)


## Adds this run's goals to the heist's saved ones. Returns {"mask", "union", "new" (goals met
## for the first time), "stars" (this run), "best" (stars ever)}. Writes the [stars] count too.
static func record(prog, cfg: ConfigFile, job: int, mask: int) -> Dictionary:
	var key := str(job)
	var prev: int = int(prog.star_goals.get(key, 0))
	var union := (prev | mask) & 7
	if union != 0:
		prog.star_goals[key] = union
	var best := maxi(popcount(union), SaveIO.num(cfg.get_value("stars", key, 0), 0, 0, 3))
	if best > 0:
		cfg.set_value("stars", key, best)
	return {"mask": mask, "union": union, "new": mask & ~prev, "stars": popcount(mask), "best": best}


## game._win: works out the goals; saves them (never in tests, the guide or with --no-save).
static func on_win(g) -> Dictionary:
	var mask := met_mask(g)
	var res := {"mask": mask, "union": mask, "new": 0, "stars": popcount(mask), "best": popcount(mask), "goals": goals(g)}
	var guide: bool = g.get("guide") != null and g.guide.active
	if not g.test_mode and not guide and g.prog != null:
		var r := record(g.prog, g._save, g.level_index, mask)
		res.merge(r, true)
		g.prog.save()           # (the same ConfigFile: [progression] + [stars], one atomic write)
	if g.results != null:
		g.results.last = res
	return res


var last := {}                  # the last win's on_win() result (the card reads it)


## The best stars of a job: the saved count, or the goals ever met.
static func best(g, job: int) -> int:
	var n := SaveIO.num(g._save.get_value("stars", str(job), 0), 0, 0, 3)
	if g.prog != null:
		n = maxi(n, popcount(int(g.prog.star_goals.get(str(job), 0))))
	return n


# ---------------------------------------------------------------- the fail recap

## One line for the fail card: what went wrong and when ("Spotted by the guard at 0:42").
static func recap(g, cuff := {}) -> String:
	var c: Dictionary = g.level.last_catch
	if c.is_empty():
		return "Caught at %s" % g.fmt_time(g.tick)
	var cause := String(c.get("cause", "guard"))
	var tag := String(c.get("tag", ""))
	var s := ""
	if cause == "police":
		var at := int(c.get("alarm_tick", -1))
		var when: String = g.fmt_time(at) if at >= 0 else ""
		var police: String = g.fmt_time(int(c.get("tick", g.tick)))
		match String(c.get("alarm", "")):
			"theft":
				s = "Loot alarm at %s, police at %s" % [when, police]
			"guard":
				var by := "a guard"
				if String(cuff.get("cause", "guard")) == "guard" and cuff.has("by"):
					by = String(cuff["by"])      # the guard who cuffed someone this loop, by name
				s = "Spotted by %s at %s, police at %s" % [by, when, police]
			"camera":
				s = "Seen by a camera at %s, police at %s" % [when, police]
			"laser":
				s = "Tripped a laser at %s, police at %s" % [when, police]
			"":
				s = "The police arrived at %s" % police
			_:
				s = "Alarm at %s, police at %s" % [when, police]
	else:
		var when2: String = g.fmt_time(int(c.get("tick", g.tick)))
		match cause:
			"laser": s = "Tripped a laser at %s" % when2
			"camera": s = "Seen by a camera at %s" % when2
			_: s = "Spotted by %s at %s" % [String(c.get("by", "the guard")), when2]
	if tag.length() > 1 and tag[0] in "ABCD":     # an echo did it
		s = "Echo %s: %s" % [tag, s.left(1).to_lower() + s.substr(1)]
	elif tag.length() == 1 and tag in Gfx.SEATS and g.get("net") != null and g.net.name_of(tag) != "":
		s = "%s: %s" % [g.net.name_of(tag), s.left(1).to_lower() + s.substr(1)]     # online: who it was, by name
	return s


# ---------------------------------------------------------------- cards (drawn by hud.gd)

static func card_rect(hud, t: float, h := CARD_H) -> Rect2:
	var r: Rect2 = hud._card_rect(t, h)
	var sh := float(_hud().H)
	r.position.y = minf(r.position.y, sh - 8.0 - h)
	if Ui.compact:
		# a phone: centred, the stamp on its top edge kept on screen; with a mode run's strip
		# (modes_hud.gd, 56 px over the card) the two are centred together
		var glide: float = r.position.y - roundf((sh - h) / 2.0)
		var y := roundf((sh - h) / 2.0)
		var run: Dictionary = hud.game.modes.last_run if hud.game.get("modes") != null else {}
		if h == CARD_H and not run.is_empty() and run.get("won", false):
			y = roundf((sh - h - 56.0) / 2.0) + 56.0
		r.position.y = clampf(y, minf(30.0, sh - 8.0 - h), sh - 8.0 - h) + glide
	return r


## The fail card (after the caught scene): title, the recap line, advice, the map pin.
static func draw_fail(hud, t: float) -> void:
	var g = hud.game
	var ci: CanvasItem = hud.ci
	var r := card_rect(hud, t, FAIL_H)
	var a: float = hud._card_frame(t, r, Gfx.DANGER)
	var who: Actor = g.spotted_actor
	var title := "BUSTED" if who == null else ("PARADOX" if who.is_ghost else "SPOTTED")
	Ui.stamp(ci, Vector2(r.get_center().x, r.position.y + 6), title, Gfx.DANGER, t - g.fx_card_at - 0.12, 40, -0.06)
	var info: Dictionary = g.fail_info
	var cuff: Dictionary = g.results._cuff if g.results != null else {}
	var line := recap(g, cuff)
	# the map: a small copy of the tablet with a pin where it went wrong
	var pos: Vector2 = info.get("pos", Vector2.INF)
	var map_w := 0.0
	var tex: Texture2D = g.minimap_vp.get_texture() if g.minimap_vp != null else null
	if tex != null and pos != Vector2.INF and g.level != null:
		var ts := Vector2(g.minimap_vp.size)
		var k := minf(176.0 / ts.x, 104.0 / ts.y)
		var mr := Rect2(Vector2(r.end.x - 28 - ts.x * k, r.position.y + 62), ts * k)
		map_w = mr.size.x + 20
		Ui.rrect(ci, mr.grow(4), Color(0.015, 0.02, 0.03, a), 8, Color(1, 1, 1, 0.12 * a), 1)
		ci.draw_texture_rect(tex, mr, false, Color(1, 1, 1, a))
		var pp: Vector2 = mr.position + pos * (mr.size.x / (g.level.w * Level.TILE))
		var pulse := 0.5 + 0.5 * sin(t * 5.0)
		ci.draw_arc(pp, 6.0 + 6.0 * pulse, 0, TAU, 24, Color(Gfx.DANGER, (0.9 - 0.6 * pulse) * a), 2.0, true)
		_pin(ci, pp, Color(Gfx.DANGER, a))
		Ui.eyebrow(ci, Vector2(mr.position.x, mr.end.y + 18), "WHERE IT WENT WRONG", Color(Gfx.TEXT_DIM, a))
	var x := r.position.x + 30
	var tw := r.size.x - 60 - map_w
	var fs := 16
	while fs > 12 and Gfx.text_w(Gfx.bold(), line, fs) > tw - 26:
		fs -= 1
	var lr := Rect2(x - 6, r.position.y + 62, tw, 34)
	Ui.rrect(ci, lr, Color(Gfx.DANGER, 0.14 * a), 10, Color(Gfx.DANGER, 0.45 * a), 1)
	ci.draw_circle(lr.position + Vector2(16, 17), 4.0, Color(Gfx.DANGER.lightened(0.2), a))
	ci.draw_string(Gfx.bold(), lr.position + Vector2(28, 17 + fs * 0.36), Ui.fit(Gfx.bold(), line, fs, tw - 36),
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(Gfx.TEXT, a))
	var advice := String(info.get("advice", ""))
	if advice != "":
		ci.draw_multiline_string(Gfx.font(), Vector2(x, r.position.y + 122), advice, HORIZONTAL_ALIGNMENT_LEFT, tw, 13, 4,
			Color(Gfx.TEXT_DIM.lightened(0.15), a))
	hud._mhits["card_keys"] = Ui.footer(ci, Rect2(r.position.x, r.end.y - 50, r.size.x, 50), hud._retry_keys(), a)


static func _pin(ci: CanvasItem, p: Vector2, col: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([p, p + Vector2(-6, -11), p + Vector2(6, -11)]), col)
	ci.draw_circle(p + Vector2(0, -13), 6.0, col)
	ci.draw_circle(p + Vector2(0, -13), 2.4, Color(1, 1, 1, col.a))


## The win card (after the 4 s scene and the haul tally): the take, the 3 star goals, the
## time against the best, "New record!".
static func draw_won(hud, t: float) -> void:
	var g = hud.game
	var ci: CanvasItem = hud.ci
	var r := card_rect(hud, t)
	var a: float = hud._card_frame(t, r, Gfx.GOLD)
	var cx := r.get_center().x
	var since: float = t - g.fx_card_at
	var guide_done: bool = g.get("guide") != null and g.guide.just_done
	Ui.stamp(ci, Vector2(cx, r.position.y + 6), "GUIDE COMPLETE" if guide_done else "HEIST COMPLETE", Gfx.GOLD, since - 0.1, 30, -0.04)
	var pay: Dictionary = g.prog.last_payout if g.prog != null else {}
	var won_pay: bool = pay.get("result", "") == "won"
	var amt: int = int(pay.get("p", {}).get("net", 1000 + hud.haul())) if won_pay else 1000 + hud.haul()
	var mc := Vector2(cx, r.position.y + 86)
	Ui.light(ci, mc, Vector2(220, 60), Color(Gfx.GOLD, 0.12 * a))
	var did := Ui.scale_at(ci, mc, 1.0 + 0.14 * Ui.bump(since - 1.15, 0.36))
	Ui.display_c(ci, mc, Progression.money(Ui.count(amt, since, 0.9, 0.25)), 50, Color(Gfx.GOLD, a))
	Ui.unscale(ci, did)
	var keys: Array = []
	if guide_done:
		var lines := ["You can sneak, use keys and plates, and let your echo help.", "Next: the first training heist."]
		for i in lines.size():
			var la := Ui.ease_out((since - 0.9 - i * 0.2) / 0.3) * a
			Gfx.text_c(ci, Gfx.font() if i == 0 else Gfx.bold(), Vector2(cx, r.position.y + 150 + i * 30), lines[i], 15,
				Color(Gfx.TEXT if i == 0 else Gfx.GOLD, la))
		keys = [["ENTER", "Play heist 1"], ["ESC", "Menu"]]
		hud._mhits["card_keys"] = Ui.footer(ci, Rect2(r.position.x, r.end.y - 50, r.size.x, 50), keys, a)
		return
	var res: Dictionary = g.results.last if g.results != null else {}
	var gl: Array = res.get("goals", goals(g))
	var mask: int = int(res.get("mask", 0))
	var fresh: int = int(res.get("new", 0))
	var gap := 178.0
	for i in 3:
		var st0 := 1.2 + i * 0.22
		var appear := Ui.ease_out_back(clampf((since - st0) / 0.25, 0.0, 1.0), 2.4)
		if Ui.calm_motion:
			appear = Ui.ease_out((since - st0) / 0.2)
		var p := Vector2(cx + (i - 1) * gap, r.position.y + 140)
		var got := mask & (1 << i) != 0
		Ui.star_outline(ci, p, 15.0, Color(Gfx.TEXT_DIM, 0.75 * a))
		if got and appear > 0.0:
			if since - st0 > 0.12 and hud.once(["won_star", g.fx_card_at, i]):
				hud.fx.burst(p, 8, Gfx.GOLD, 130.0)
				g._play_ui(Sfx.star_pop(mask, i))     # each star a step higher
			var ring := clampf((since - st0 - 0.1) / 0.4, 0.0, 1.0)
			if ring > 0.0 and ring < 1.0 and not Ui.calm_motion:
				ci.draw_arc(p, 15.0 + 18.0 * Ui.ease_out(ring), 0, TAU, 28, Color(Gfx.GOLD, 0.6 * (1.0 - ring)), 2.0, true)
			Ui.glow(ci, Rect2(p - Vector2(4, 4), Vector2(8, 8)), 4, Color(Gfx.GOLD, 0.35 * appear), 10.0)
			Gfx.star(ci, p, 15.0 * appear, Gfx.GOLD)
			Gfx.star(ci, p + Vector2(-3, -3.5), 5.0 * appear, Color(1, 0.97, 0.85, 0.55))
		# the goal under its star: ticked or not, "New" the first time it is met
		var ga := Ui.ease_out((since - st0 + 0.1) / 0.3) * a
		var txt := String(gl[i]["text"]) if i < gl.size() else ""
		var col: Color = Gfx.TEXT if got else Gfx.TEXT_DIM
		ci.draw_multiline_string(Gfx.font(), Vector2(p.x - 80, r.position.y + 176), txt, HORIZONTAL_ALIGNMENT_CENTER, 160, 12, 2,
			Color(col, ga))
		if got and fresh & (1 << i) != 0:
			Ui.badge(ci, p + Vector2(22, -16), "NEW", Gfx.GOOD, 9, 6.0, ga)
	# the time and the record
	var ta := Ui.ease_out((since - 2.0) / 0.3) * a
	var ticks: int = int(pay.get("time", Modes.run_ticks(g))) if won_pay else Modes.run_ticks(g)
	var best_t: int = int(pay.get("best", ticks)) if won_pay else ticks
	var line := "Time %s  ·  Best %s  ·  Loop %d, par %d" % [g.fmt_time(ticks), g.fmt_time(best_t), g.loop_no, g.par()]
	var nc: int = g.combo_log.size() if g.get("combo_log") != null else 0
	if nc > 0:                       # echo combos of the whole heist (scripts/combos.gd)
		line += "  ·  %d echo combo%s" % [nc, "" if nc == 1 else "s"]
	var ly := r.position.y + (224.0 if Ui.compact else 232.0)     # (a phone: the record badge clear of the tap buttons)
	Gfx.text_c(ci, Gfx.font(), Vector2(cx, ly), line, 13, Color(Gfx.TEXT_DIM.lightened(0.15), ta))
	var news: Dictionary = pay.get("records", {}) if won_pay else {}
	if news.get("ticks", false):
		var first: bool = not bool(pay.get("had_record", true))
		var label := "First clear!" if first else "New record!"
		var rs := since - 2.2
		if rs > 0.0:
			var sc := Ui.ease_out_back(clampf(rs / 0.3, 0.0, 1.0), 2.6) if not Ui.calm_motion else 1.0
			var bc := Vector2(cx, ly + (24.0 if Ui.compact else 26.0))
			if hud.once(["won_record", g.fx_card_at]) and not first:
				hud.fx.burst(bc, 12, Gfx.GOOD, 160.0)
				g._play_ui("record_new")
			var d2 := Ui.scale_at(ci, bc, sc)
			Ui.badge(ci, bc, label.to_upper(), Gfx.GOOD if not first else Gfx.GOLD, 12, 10.0, a)
			Ui.unscale(ci, d2)
	keys = [["R", "Replay heist"], ["ESC", "Menu"]]
	keys.push_front(["ENTER", "Job board" if g.modes.mode() != Modes.STANDARD else ("Next job" if LevelGen.is_dealt(g.next_job()) else "Next heist")])
	hud._mhits["card_keys"] = Ui.footer(ci, Rect2(r.position.x, r.end.y - 50, r.size.x, 50), keys, a)


# ---------------------------------------------------------------- loot pop-ups

func _process(_delta: float) -> void:
	if game == null or game.level == null:
		return
	var lv: Level = game.level
	var st: String = game.state_name()
	if lv.get_instance_id() != _level_id or game.tick < _last_tick or st == "BRIEFING":
		_level_id = lv.get_instance_id()
		_seen.clear()
		_pops.clear()
		_cuff = {}
	_last_tick = game.tick
	if st == "PLAYING":
		var c: Dictionary = lv.last_catch
		if not c.is_empty() and String(c.get("cause", "")) != "police":
			_cuff = c
		var now := Gfx.now()
		for i in lv.items.size():
			var it: Dictionary = lv.items[i]
			var kind := String(it["kind"])
			var val := int(Level.ITEMS.get(kind, {}).get("value", 0))
			if val <= 0:
				continue
			var carried: bool = it["carrier"] != null
			var gone: bool = it["gone"]
			var was: Array = _seen.get(i, [carried, gone, false])
			if not _seen.has(i):
				_seen[i] = was
				continue
			if kind == "coin":
				if gone and not bool(was[1]):
					_pops.append([it["pos"], "+" + Progression.money(val), now, false])
			elif carried and not bool(was[0]) and not bool(was[2]):
				# your own pickup already flies a chip to the haul (HudFx): only a crewmate's floats here
				var mine: bool = not Ui.calm_motion and game.local_view() != null and it["carrier"] == game.local_view().actor
				_pops.append([it["pos"], "+" + Progression.money(val), now, true, mine])
				game._play_ui("loot_tick")      # the "+$" glint (sound only)
				was[2] = true       # once per item per loop
			_seen[i] = [carried, gone, was[2]]
	_pops = _pops.filter(func(p): return Gfx.now() - float(p[2]) < POP_S)
	if game.level != null and game.level.rush and game.rush_ui.guard():
		_pops.clear()      # (the other side's money: it read like the guard's own reward)
	var vis: bool = not _pops.is_empty() and st == "PLAYING" and game.get("tablet_up") != true
	if _ui.visible != vis:
		_ui.visible = vis
	if vis:
		_ui.queue_redraw()


func pop_count() -> int:
	return _pops.size()


func _draw_ui() -> void:
	var v = game.local_view() if game != null else null
	if v == null or v.cam == null:
		return
	var now := Gfx.now()
	for p in _pops:
		if p.size() > 4 and p[4]:
			continue
		var age := now - float(p[2])
		var k := age / POP_S
		var sp: Vector3 = v.to_screen(Heist3D.p3(p[0], 1.5))
		if sp.z < 0.0:
			continue
		var a := Ui.ease_out(age / 0.12) * clampf((1.0 - k) / 0.35, 0.0, 1.0)
		var big: bool = p[3]
		var at := Vector2(sp.x, sp.y - (54.0 if big else 30.0) * Ui.ease_out(k))
		var s := 1.0 + (0.35 * Ui.bump(age, 0.3) if big and not Ui.calm_motion else 0.0)
		var did := Ui.scale_at(_ui, at, s)
		var fs := 30 if big else 16
		Ui.display_c(_ui, at + Vector2(0, 3), String(p[1]), fs, Color(0, 0, 0, 0.5 * a))
		Ui.display_c(_ui, at, String(p[1]), fs, Color(Gfx.GOLD.lightened(0.1), a))
		Ui.unscale(_ui, did)


## Hud by path, not class name (scripts/web_loader.gd: the menus compile apart from the HUD in
## the browser's start-up).
static func _hud() -> Script:
	return load("res://scripts/hud.gd")
