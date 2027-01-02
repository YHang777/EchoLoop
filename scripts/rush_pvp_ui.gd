class_name RushPvpUi
## What the Rush shows when players guard (rush_pvp.gd): the guard's card and view, clues, the
## freeze, the match table. Draws only; called by RushUi (`ui`).

const ICY := Color(0.62, 0.9, 1.0)
const COP := Color(0.5, 0.65, 1.0)


## Who guards: the switch before the first round.
static func mode_text(ui: RushUi) -> String:
	return "Guards: %s" % ("players" if ui.pvp() else "computer")


static func draw_mode(ui: RushUi, c: Vector2) -> Rect2:
	var txt := mode_text(ui) + "   ‹ ›"
	var kw := 0.0 if Touch.on else 30.0
	var w := Gfx.text_w(Gfx.bold(), txt, 15) + 32.0 + kw
	var r := Rect2(c.x - w / 2, c.y - 17, w, 34)
	var col: Color = COP if ui.pvp() else Gfx.GOLD
	if not Ui.calm_motion:      # (a newcomer never noticed it could be changed)
		Ui.rrect(ui, r.grow(3.0), Color(0, 0, 0, 0), 17, Color(col, 0.35 + 0.3 * sin(Gfx.now() * 2.4)), 1.5)
	Ui.rrect(ui, r, Color(col, 0.16), 14, Color(col, 0.8), 1.5)
	if kw > 0.0:
		Ui.keycap_c(ui, r.position.x + 10, c.y, "V", 12)
	Gfx.text_c(ui, Gfx.bold(), r.get_center() + Vector2(kw / 2, 0), txt, 15, col.lightened(0.2))
	return r


## The draft page of somebody who guards this round: what they can do, in place of the cards.
static func draw_card(ui: RushUi, W: float, t: float) -> void:
	var k := Ui.ease_out_back(clampf(t / 0.3, 0.0, 1.0))
	var cw := minf(860.0, W - 40.0)
	var r := Rect2(W / 2 - cw / 2, 140 + (1.0 - k) * 60, cw, 196)
	Ui.shadow(ui, r, 18)
	Ui.rrect(ui, r, Color(Ui.INK_1).lerp(COP, 0.16), 18, COP, 2.5)
	Ui.display_c(ui, Vector2(W / 2, r.position.y + 36), "You guard this round", 30, Gfx.TEXT)
	var key := "The snowflake button" if Touch.on else GameSettings.inst().hint("p1_throw")
	var bw := (cw - 68.0) / 3.0
	var tips := [["Catch", "Run into a thief to grab them: they go to the cell. They can shove you over when you are close."],
		["Freeze", "%s fires a cold shot where you look. It holds a thief for 1.5 s. Ready again after 20 s." % key],
		["Clues", "Loot just taken, the trail of a rewind, and paw prints of thieves who sprint. Thieves get a head start."]]
	for i in 3:
		var x := r.position.x + 24 + i * (bw + 10.0)
		var b := Rect2(x, r.position.y + 66, bw, 110)
		Ui.rrect(ui, b, Color(0, 0, 0, 0.25), 12)
		Gfx.text_c(ui, Gfx.heading(), Vector2(b.get_center().x, b.position.y + 22), tips[i][0], 19, [Gfx.GOLD, ICY, Gfx.GOOD][i])
		var y := b.position.y + 48
		for l in ui._wrap(tips[i][1], 14, b.size.x - 24):
			Gfx.text_c(ui, Gfx.font(), Vector2(b.get_center().x, y), l, 14, Gfx.TEXT)
			y += 19


## "3 s ago"
static func _ago(lv: Level, t: int) -> String:
	var s := (lv.tick - t) / 60
	return "just now" if s < 1 else "%d s ago" % s


static var _nabs := 0
static var _line_told := 0
static var _loot_told := 0      # frames the note about loot has been up
static var _nab_at := -10.0
static var _nab_who := "A"


## Somebody is in the cell: how long its lock still holds (stay and watch, or go after the others?).
static func _lock_row(ui: RushUi) -> String:
	var lv: Level = ui.game.level
	var most := -1
	for t in ui.game.lives:
		if t.jailed:
			most = maxi(most, t.jail_t)
	if most < 0:
		return ""
	return "  ·  " + ("You're watching: the lock holds" if Rush.watched(lv) else "Lock: %d s left" % ceili((Rush.cell_self(lv) - most) / 60.0))


## The thieves' head start: time to look at the building and think where they will go.
static func _draw_wait(ui: RushUi, W: float, H: float, me: Actor) -> void:
	var lv: Level = ui.game.level
	var low := H < 560.0
	var top := 128.0 if not low else 104.0
	var box := Rect2(W / 2 - 300, top, 600, H - top - (150.0 if not low else 112.0))
	Ui.rrect(ui, box, Color(Ui.INK_1, 0.9), 18, Color(COP, 0.5), 1.25)
	var s := str(ceili(me.ice / 60.0))
	Ui.display_c(ui, Vector2(box.end.x - 48, top + (44.0 if not low else 36.0)), s, 48 if not low else 34, COP.lightened(0.3))
	ui.draw_string(Gfx.bold(), Vector2(box.position.x + 24, top + 32), "The thieves get a head start", HORIZONTAL_ALIGNMENT_LEFT, -1, 20 if not low else 17, Gfx.TEXT)
	ui.draw_string(Gfx.font(), Vector2(box.position.x + 24, top + 54), "Where will they go first?", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Gfx.TEXT_DIM.lightened(0.35))
	var mh := box.size.y - 72.0 - 40.0
	var mw := minf(552.0, mh * lv.w / lv.h)
	ui._draw_plan(Rect2(W / 2 - mw / 2, top + 72, mw, mh), false)
	var k := minf(mh / lv.h, mw / lv.w)      # (as _draw_plan places it)
	var you := Vector2(W / 2 - mw / 2, top + 72 + (mh - k * lv.h) / 2.0) + me.position / Level.TILE * k
	var f := me.facing.normalized()
	ui.draw_circle(you, 11.0, Color(COP, 0.35))
	ui.draw_colored_polygon(PackedVector2Array([you + f * 10.0, you - f * 6.0 + f.orthogonal() * 7.0, you - f * 6.0 - f.orthogonal() * 7.0]), Color.WHITE)
	Gfx.pill(ui, you + Vector2(0, -20), "You", 12, Color(Ui.INK_1, 0.92), Color.WHITE, 7)
	# what the colours are, in one line
	var keys: Array = [[Gfx.GOOD, "Their van"], [Gfx.GOLD, "Gold"], [Color(0.88, 0.9, 0.95), "Safe"], [Color(0.55, 0.92, 1.0), "Jewel"], [Color(1.0, 0.35, 0.35), "Computer guards"]]
	if ui.heist():
		keys.insert(1, [ui._ch(1), "Vault"])
	var w := -22.0
	for q in keys:
		w += 18.0 + Gfx.text_w(Gfx.font(), q[1], 13) + 22.0
	var x := W / 2 - w / 2
	for q in keys:
		Ui.rrect(ui, Rect2(x, box.end.y - 25, 11, 11), q[0], 3)
		ui.draw_string(Gfx.font(), Vector2(x + 18, box.end.y - 15), q[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Gfx.TEXT)
		x += 18.0 + Gfx.text_w(Gfx.font(), q[1], 13) + 22.0


static func draw_guard(ui: RushUi, W: float, H: float, me: Actor) -> void:
	var game = ui.game
	var lv: Level = game.level
	var v = game.local_view()
	var row := "Guard  ·  %d of %d catches" % [RushPvp.catches(game.lives), RushPvp.goal(game.lives)]
	if ui.heist():
		row = "Guard  ·  %d of %d thieves in the cell" % [game.lives.filter(func(a): return not a.cop and a.jailed).size(), game.lives.filter(func(a): return not a.cop).size()]
		row += _lock_row(ui)
		var dg := RushHeist.note(lv)
		if dg.begins_with("Drilling"):
			row += "  ·  You hear a drill at the vault"
		elif dg.begins_with("Cranking"):
			row += "  ·  Somebody cranks the gate up"
		if RushHeist.bin_near(lv, me) >= 0:
			ui._prompt(W, H, "USE" if Touch.on else GameSettings.inst().hint("p1_use"), "Look into the bin")
		var dp := RushHeist.prompt(lv, me)
		if not dp.is_empty():
			ui._prompt(W, H, "USE" if Touch.on else GameSettings.inst().hint("p1_use"), dp[0], 0.001)
	Gfx.pill(ui, Vector2(ui.top_mid(W), 64), row, 13, Color(Ui.INK_1, 0.85), COP.lightened(0.2), 10)
	_freeze_button(ui, W, H, me)
	if lv.tick < RushPvp.head_start(lv) and me.ice > 0:
		_draw_wait(ui, W, H, me)
		return
	if me.nabbed != _nabs:      # (your own catch: big, and long enough to read)
		if me.nabbed > _nabs:
			_nab_at = Gfx.now()
			for t in game.lives:
				if t.jailed and t.jail_t == 0:
					_nab_who = t.player
		_nabs = me.nabbed
	if Gfx.now() - _nab_at < 2.2 and me.nabbed > 0 and me.down == 0:
		Ui.display_c(ui, Vector2(W / 2, H * big_y()), "You caught %s!" % ui.seat_label(_nab_who), 48 if not Touch.on else 34, Gfx.GOLD)
		Gfx.pill(ui, Vector2(W / 2, H * big_y() + 44), "+%s" % RushUi.money(RushPvp.CATCH), 16, Color(Ui.INK_1, 0.88), Gfx.GOLD, 10)
		return
	if me.down > 0:
		Ui.display_c(ui, Vector2(W / 2, H * 0.36), "Flattened!", 48, Gfx.TEXT)
		Gfx.pill(ui, Vector2(W / 2, H * 0.36 + 46), "A thief got you first. Up again in %d s. Freeze them before you get close" % ceili(me.down / 60.0), 15, Color(Ui.INK_1, 0.88), Gfx.TEXT, 10)
		return
	if me.ice > 0:      # holding somebody: it only counts once they are in the cell
		var mine: int = game.lives.find(me)
		var held: Array = game.lives.filter(func(a): return a.grab_t > 0 and a.grab_cop == mine)
		if not held.is_empty():
			_held = held[0]
			var bw := 260.0 if not Touch.on else 150.0
			Ui.display_c(ui, Vector2(W / 2, H * big_y()), "Hold on…", 48, Gfx.TEXT)
			Ui.rrect(ui, Rect2(W / 2 - bw / 2, H * big_y() + 38, bw, 8), Color(0, 0, 0, 0.5), 4)
			Ui.rrect(ui, Rect2(W / 2 - bw / 2, H * big_y() + 38, bw * (1.0 - float(held[0].grab_t) / Rush.GRAB), 8), Gfx.GOLD, 4)
		elif not (is_instance_valid(_held) and _held.jailed):
			Ui.display_c(ui, Vector2(W / 2, H * big_y()), "Slipped away!", 48, Gfx.TEXT_DIM.lightened(0.3))
		return
	for s in lv.rush_shots:
		if not s["hit"] and int(s["t"]) != _miss_t and me.position.distance_to(s["from"]) < 60.0:
			_miss_t = s["t"]
			_miss_at = Gfx.now()
			_miss = "They can't be frozen yet" if s.get("spared", false) else "Your mate has them" if _taken(ui, me) else "Missed"
	if Gfx.now() - _miss_at < 1.6:      # (half a second went by unseen)
		Gfx.pill(ui, Vector2(W / 2, H / 2 + 74), _miss, 17, Color(Ui.INK_1, 0.85), ICY, 10)
	var near_van: bool = RushPvp.van_dist(lv, me.position) < RushPvp.KEEP_OFF + 8.0
	var open: bool = game.lives.any(func(a): return not a.cop and not a.jailed and RushPvp.overstayed(a))
	var say := Vector2(W / 2, H * (big_y() + 0.03))
	if RushPvp.overstayed(me):
		Gfx.pill(ui, say, "You waited at the van too long: go further in to catch again", 15, Color(Ui.INK_1, 0.88), Gfx.DANGER.lightened(0.25), 10)
	elif open:
		Gfx.pill(ui, say, "A thief stayed at the van too long: go and get them!", 15, Color(Ui.INK_1, 0.88), Gfx.GOLD, 10)
	elif me.van_t > RushPvp.CAMP - 180:
		Gfx.pill(ui, say, "Don't wait at the van: in %d s you can't catch here" % ceili((RushPvp.CAMP - me.van_t) / 60.0), 15, Color(Ui.INK_1, 0.88), Gfx.GOLD, 10)
	elif near_van and _line_told < 240:
		_line_told += 1      # (once or twice: then the line on the floor says it)
		Gfx.pill(ui, say, "Guards can't cross the line round the van", 15, Color(Ui.INK_1, 0.85), COP.lightened(0.3), 10)
	elif _loot_told < 150 and lv.items.any(func(it): return not it["gone"] and it["carrier"] == null and Rush.worth(it) > 0 \
			and me.position.distance_to(it["pos"]) < 80.0 and lv._reach(me.position, it["pos"])):
		_loot_told += 1      # (the first few times only)
		Gfx.pill(ui, say, "You can't take loot: catch whoever comes for it", 15, Color(Ui.INK_1, 0.85), COP.lightened(0.3), 10)
	# a thin cross: the shot goes where you look
	var c := Vector2(W / 2, H / 2)
	var cc := Color(ICY if me.ice_cd == 0 else Gfx.TEXT_DIM, 0.8)
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		ui.draw_line(c + d * 6.0, c + d * 13.0, cc, 2.0, true)
	if me.wind > 0:
		ui.draw_arc(c, 10.0 + mini(me.wind, RushPvp.AIM) * 2.0, 0, TAU, 32, ICY, 3.0, true)
	var safes: Array = []
	for t in game.lives:      # just out of the cell, or back from a rewind: not yet
		if not t.cop and not t.jailed and t.safe > 0 and not RushPvp.hidden(me, t):
			var tp: Vector3 = v.to_screen(Heist3D.p3(game.heist.render_pos(t), 0.55))
			if tp.z > 0.0 and not safes.any(func(q): return absf(q.x - tp.x) < 70.0 and absf(q.y - tp.y) < 24.0):
				safes.append(tp)
				Gfx.pill(ui, Vector2(tp.x, tp.y), "Safe %d s" % ceili(t.safe / 60.0), 12, Color(Ui.INK_1, 0.8), Gfx.TEXT_DIM.lightened(0.3), 8)
	# nothing to go on for a while: a noise somewhere, and which way that is
	if not lv.rush_hint.is_empty() and lv.tick - int(lv.rush_hint["t"]) < 300:
		var hr := wrapf(((lv.rush_hint["c"] as Vector2) - me.position).angle() - v.yaw, -PI, PI)
		var ht := "You hear something" + Rush.where(lv, lv.rush_hint["cell"])
		Gfx.pill(ui, Vector2(W / 2 + clampf(hr / (PI * 0.6), -1.0, 1.0) * (W / 2 - 170), H * 0.36), ("‹  " + ht if hr < -0.4 else ht + "  ›" if hr > 0.4 else ht), 14, Color(Ui.INK_1, 0.85), Gfx.GOLD, 10)
	# the clues: where they are, or which way
	var shown := 0
	var put: Array = []
	for i in range(lv.rush_clues.size() - 1, -1, -1):
		var cl: Dictionary = lv.rush_clues[i]
		var pts: PackedVector2Array = cl["pts"]
		var at: Vector2 = pts[0]
		var col: Color = Gfx.GOLD if pts.size() == 1 else ICY
		var k := 1.0 - float(lv.tick - int(cl["t"])) / RushPvp.CLUE
		var txt := "%s %s" % ["Loot taken" if pts.size() == 1 else "Rewound from here", _ago(lv, int(cl["t"]))]
		var sp: Vector3 = v.to_screen(Heist3D.p3(at, 1.3))
		var p := Vector2(sp.x, sp.y)
		if sp.z <= 0.0 or p.x < 110 or p.x > W - 110 or p.y < 150 or p.y > H - 140:
			var rel := wrapf((at - me.position).angle() - v.yaw, -PI, PI)
			p = Vector2(W / 2 + clampf(rel / (PI * 0.6), -1.0, 1.0) * (W / 2 - 120), H * 0.42 + shown * 30)
			txt = txt.replace(" from here", "")
			txt = ("‹  %s" if rel < 0.0 else "%s  ›") % txt
		while put.any(func(q): return absf(q.x - p.x) < 170.0 and absf(q.y - p.y) < 27.0):
			p.y += 9.0
		put.append(p)
		Gfx.pill(ui, p, txt, 13, Color(Ui.INK_1, 0.35 + 0.5 * k), Color(col, 0.4 + 0.6 * k), 9)
		shown += 1
		if shown >= 3:
			break


static func _freeze_button(ui: RushUi, W: float, H: float, me: Actor) -> void:
	var ready := me.ice_cd == 0
	var hints: Rect2 = ui.game.hud._controls_bar(Rect2(0, 0, W, H))
	var c := Vector2(W / 2, H - 64.0 if hints.size.x <= 0.0 else hints.position.y - 46.0)
	var rad := 27.0
	if Touch.on:
		c = Vector2(W - 290.0, H - 60.0)
		rad += 7.0
		ui.game.touch_ui._buttons()
		var fa: Dictionary = ui.game.touch_ui.freeze_at
		if not fa.is_empty():
			c = fa["c"]
			rad = fa["r"]
	ui._back_btn = Rect2(c - Vector2(rad, rad), Vector2(rad, rad) * 2)
	var col: Color = ICY if ready else Gfx.TEXT_DIM
	ui.draw_circle(c, rad, Color(Ui.INK_1, 0.86))
	ui.draw_arc(c, rad - 3.0, -PI / 2, -PI / 2 + TAU * (1.0 - minf(1.0, float(me.ice_cd) / RushPvp.ICE_CD)), 48, col, 4.0, true)
	for i in 3:      # a snowflake
		var d := Vector2.from_angle(i * PI / 3.0 + PI / 2) * rad * 0.48
		ui.draw_line(c - d, c + d, col, 2.5, true)
		for s in [-1.0, 1.0]:
			for q in [-0.5, 0.5]:
				ui.draw_line(c + d * s * 0.55, c + d * s * 0.55 + (d * s).rotated(q * 1.6) * 0.35, col, 2.0, true)
	var txt := "Freeze" if ready else "%d s" % ceili(me.ice_cd / 60.0)
	if Touch.on:
		Gfx.pill(ui, c + Vector2(0, rad - 4), txt, 12, Color(Ui.INK_1, 0.9), col, 8)
	else:
		Gfx.pill(ui, c + Vector2(0, rad + 6), "%s  %s" % [GameSettings.inst().hint("p1_throw"), txt], 12, Color(Ui.INK_1, 0.9), col, 8)


## On a thief's screen: the head start, and being frozen. True: nothing else is drawn over it.
static func draw_thief(ui: RushUi, W: float, H: float, me: Actor) -> bool:
	var lv: Level = ui.game.level
	if lv.tick < RushPvp.head_start(lv):
		Gfx.pill(ui, Vector2(W / 2, 156), "The guards start in %d s: go!" % ceili((RushPvp.head_start(lv) - lv.tick) / 60.0), 15, Color(Ui.INK_1, 0.85), COP.lightened(0.25), 11)
	if me.ice <= 0:
		if not me.jailed and me.grab_t <= 0:
			_warn(ui, W, H, me)
		return false
	var k := float(me.ice) / RushPvp.ICE
	ui.draw_rect(Rect2(0, 0, W, H), Color(0.45, 0.8, 1.0, 0.16 + 0.14 * k))
	_frost(ui, W, H, k)
	if me.grab_t > 0:
		return false
	var fy := 0.34 if not Touch.on else 0.4
	Ui.display_c(ui, Vector2(W / 2, H * fy), "Frozen!", 58, Color(0.92, 0.98, 1.0))
	Ui.rrect(ui, Rect2(W / 2 - 130, H * fy + 42, 260, 8), Color(0, 0, 0, 0.4), 4)
	Ui.rrect(ui, Rect2(W / 2 - 130, H * fy + 42, 260 * k, 8), ICY, 4)
	return true


## A thief's warnings: a shot about to come, a guard player behind, and the van that won't
## protect forever. Only what you could see if you turned round.
static var warned := -10        # the frame a warning about a guard player was last up (one warning at a time)


static func _warn(ui: RushUi, W: float, H: float, me: Actor) -> void:
	var game = ui.game
	var lv: Level = game.level
	var say := Vector2(W / 2, H * (big_y() + 0.03))
	for c in game.lives:
		if not c.cop or c.down > 0 or RushPvp.hidden(me, c):
			continue
		var to: Vector2 = me.position - c.position
		var aim: Vector2 = c.shot if c.wind <= RushPvp.LOCK else c.facing
		if c.wind > 0 and c.ice == 0 and me.safe == 0 and to.length() < RushPvp.REACH and to.dot(aim) > 0.0 and absf(to.cross(aim)) < RushPvp.WIDTH * 2.5:
			var fr := wrapf((-to).angle() - game.local_view().yaw, -PI, PI)
			warned = Engine.get_process_frames()
			Gfx.pill(ui, say, "Freeze shot%s: sidestep!" % (" from behind" if absf(fr) > 2.3 else "" if absf(fr) < 0.9 else " from the left" if fr < 0.0 else " from the right"), 20, Color(Ui.INK_1, 0.9), ICY, 12)
			return
	var ahead: bool = game.lives.any(func(q): return q.cop and not RushPvp.hidden(me, q) \
		and absf(wrapf((q.position - me.position).angle() - game.local_view().yaw, -PI, PI)) <= 0.9)
	for c in game.lives:
		if not c.cop or c.down > 0 or RushPvp.hidden(me, c) or me.position.distance_to(c.position) > 7.0 * Level.TILE or Rush.at_van(lv, me) or me.safe > 0:
			continue
		var rel := wrapf((c.position - me.position).angle() - game.local_view().yaw, -PI, PI)
		if absf(rel) > 0.9:
			var txt := "Guard behind you" if absf(rel) > 2.3 else "‹  Guard on your left" if rel < 0.0 else "Guard on your right  ›"
			if ahead:      # (the one you can see is not the one meant)
				txt = txt.replace("Guard", "Another guard")
			warned = Engine.get_process_frames()
			Gfx.pill(ui, say, txt, 16, Color(Ui.INK_1, 0.88), Gfx.DANGER.lightened(0.25), 10)
			return
	if RushPvp.overstayed(me):
		Gfx.pill(ui, say, "The van doesn't protect you any more: go!", 16, Color(Ui.INK_1, 0.88), Gfx.DANGER.lightened(0.25), 10)
	elif me.van_t > RushPvp.LINGER - 300:
		Gfx.pill(ui, say, "Move on: guards may come to the van in %d s" % ceili((RushPvp.LINGER - me.van_t) / 60.0), 15, Color(Ui.INK_1, 0.88), Gfx.GOLD, 10)


## Somebody is being held by another guard, near where you shot.
static func _taken(ui: RushUi, me: Actor) -> bool:
	return ui.game.lives.any(func(t): return not t.cop and t.grab_t > 0 \
		and me.position.distance_to(t.position) < RushPvp.REACH)


## The line guard players can't cross: round the van.
static var _line_for = null
static var _line: PackedVector2Array = []


static func _lines(lv: Level) -> PackedVector2Array:
	if _line_for == lv.def and not _line.is_empty():
		return _line
	_line_for = lv.def
	_line = PackedVector2Array()
	for e in lv.exit_cells:
		for i in 48:
			var p := Level.center(e) + Vector2.from_angle(TAU * i / 48.0) * RushPvp.KEEP_OFF
			if lv.tile_at(Level.cell_of(p)) == Level.FLOOR and RushPvp.van_dist(lv, p) > RushPvp.KEEP_OFF - 1.0:
				_line.append(p)
	return _line


## Frost round the edge of the screen: white at the rim, gone towards the middle, with a few
## crystals growing in from the corners.
static func _frost(ui: RushUi, W: float, H: float, k: float) -> void:
	var rim := Color(0.88, 0.98, 1.0, 0.75 * k)
	var none := Color(0.7, 0.93, 1.0, 0.0)
	var d := minf(W, H) * 0.24 * (0.6 + 0.4 * k)
	var out := [Vector2.ZERO, Vector2(W, 0), Vector2(W, H), Vector2(0, H)]
	var ins := [Vector2(d, d), Vector2(W - d, d), Vector2(W - d, H - d), Vector2(d, H - d)]
	for i in 4:
		var j := (i + 1) % 4
		ui.draw_polygon(PackedVector2Array([out[i], out[j], ins[j], ins[i]]), PackedColorArray([rim, rim, none, none]))
	for i in 4:
		for n in 5:
			var a: float = ((ins[i] as Vector2) - out[i]).angle() + (n - 2) * 0.34
			var l: float = d * (1.5 - 0.22 * absf(n - 2)) * k
			var v := Vector2.from_angle(a)
			var c := Color(0.94, 1.0, 1.0, 0.55 * k)
			ui.draw_line(out[i], out[i] + v * l, c, 2.0, true)
			for q in [0.45, 0.65, 0.82]:
				for s in [-1.0, 1.0]:
					ui.draw_line(out[i] + v * l * q, out[i] + v * l * q + v.rotated(s * 0.95) * l * 0.16, c, 1.5, true)


## Where a guard's big words go (of the height): on a phone below the compass.
static func big_y() -> float:
	return 0.27 if not Touch.on else 0.38


static var _held = null      # the thief this screen's guard last had hold of (looks only)


## Under a round's result: what everybody has after this round. Returns the headline.
static var _miss_t := -1
static var _miss_at := -9.0
static var _miss := ""


static func headline(ui: RushUi) -> String:
	var m: Dictionary = ui.game.rush_match
	if not RushPvp.final(m):
		return "Round %d of %d" % [int(m["round"]) + 1, RushPvp.rounds(m["order"].size())]
	var best := 0
	for p in m["total"]:
		best = maxi(best, int(m["total"][p]))
	var top: Array = m["total"].keys().filter(func(p): return int(m["total"][p]) == best)
	if top.size() != 1:
		return "It's a tie!"
	return "You win the match!" if top[0] == ui.seat() else "%s wins the match" % ui.seat_label(top[0])


## [who, as what, colour, this round, the match so far], the best first.
static func rows(ui: RushUi) -> Array:
	var game = ui.game
	var m: Dictionary = game.rush_match
	var out: Array = []
	for a in game.lives:
		var what: String = ("%d caught" % a.nabbed) if a.cop else Rush.POWERS.get(a.power, {"name": "Thief"})["name"]
		var why: Array = []      # where this round's money came from
		if a.cop:
			if a.nabbed > 0:
				why.append("Catches %s" % RushUi.money(a.nabbed * RushPvp.CATCH))
			if a.assists > 0:
				why.append("Freezes %s" % RushUi.money(a.assists * RushPvp.ASSIST))
			why.append("Loot kept in %s" % RushUi.money(RushPvp.saved(game.level, game.lives)))
		else:
			why.append("Loot carried out %s" % RushUi.money(int(game.level.rush_by.get(a.tag, 0))))
			if a.caught > 0:
				why.append("Caught %d×" % a.caught)
		var before := int(m["total"].get(a.player, 0)) - int(m.get("last", {}).get(a.player, 0))
		if before != 0:
			why.append("%s %s" % ["Earlier rounds" if RushPvp.rounds(m["order"].size()) != 2 else "As a thief" if a.cop else "As a guard", RushUi.money(before)])
		out.append([ui.seat_label(a.player), what, Gfx.PLAYER[a.player], int(m.get("last", {}).get(a.player, 0)), int(m["total"].get(a.player, 0)), "  ·  ".join(PackedStringArray(why))])
	out.sort_custom(func(x, y): return x[4] > y[4])
	return out


# ---------------------------------------------------------------- in the building

## Freeze shots, ice round the frozen, and (for guards) the clues on the floor.
static func world(ui: RushUi, fx: Node3D) -> void:
	var game = ui.game
	var lv: Level = game.level
	var me: Actor = game.local_view().actor
	var n := 0
	for s in lv.rush_shots:
		var k: float = 1.0 - (lv.tick - int(s["t"])) / 30.0
		var far: Vector2 = (s["to"] as Vector2) - (s["from"] as Vector2)
		var mine: bool = me != null and me.position.distance_to(s["from"]) < 20.0      # (your own: it starts ahead of your eyes)
		var a := Heist3D.p3((s["from"] as Vector2) + far.normalized() * minf(far.length() * 0.5, 50.0 if mine else 16.0), 0.7)
		var b := Heist3D.p3(s["to"], 0.85)
		var m := _mesh(fx, "shot", n)
		n += 1
		m.visible = a.distance_to(b) > 0.2
		if m.visible:
			m.look_at_from_position((a + b) / 2.0, b)
			m.scale = Vector3(0.05 * k + 0.008, 0.05 * k + 0.008, a.distance_to(b))
			(m.material_override as StandardMaterial3D).albedo_color = Color(ICY, 0.85 * k)
	_hide(fx, "shot", n)
	n = 0
	for a in game.lives:
		if a.cop and a.wind > 0:      # about to fire: a cold light in the guard's hands
			var w := _mesh(fx, "ice", n)
			n += 1
			w.position = Heist3D.p3(a.position + a.facing * 16.0, 0.85)
			w.scale = Vector3.ONE * 0.12 * (1.0 + maxi(0, RushPvp.AIM - a.wind) / 6.0)
			if a == me and not game.third_person:      # your own: at the mitt (at full size it covered half the screen)
				var cam: Transform3D = game.local_view().cam.global_transform
				w.position = cam * Vector3(0.085, -0.075, -0.62)
				w.scale *= 0.08
		if a.cop or a.ice <= 0 or a == me:
			continue
		var m := _mesh(fx, "ice", n)
		n += 1
		m.position = Heist3D.p3(game.heist.render_pos(a), 0.62)
		m.scale = Vector3(0.62, 0.82, 0.62) * minf(1.0, a.ice / 8.0)
	_hide(fx, "ice", n)
	n = 0
	if me != null and me.cop:
		for cl in lv.rush_clues:
			var pts: PackedVector2Array = cl["pts"]
			var k: float = 1.0 - float(lv.tick - int(cl["t"])) / RushPvp.CLUE
			for i in pts.size():
				var m := _mesh(fx, "clue", n)
				n += 1
				m.position = Heist3D.p3(pts[i], 0.08 + 0.05 * sin(Gfx.now() * 3.0 + i))
				m.scale = Vector3.ONE * (0.3 if pts.size() == 1 else 0.3 if i == 0 else 0.19 - 0.011 * mini(i, 10)) * (0.4 + 0.6 * k)
				(m.material_override as StandardMaterial3D).albedo_color = Color(Gfx.GOLD if pts.size() == 1 else ICY, 0.25 + 0.6 * k)
	_hide(fx, "clue", n)
	_prints(fx, lv, me)
	n = 0
	if me != null and not game.rush_match.is_empty():
		var open: bool = game.lives.any(func(a): return not a.cop and not a.jailed and RushPvp.overstayed(a))
		for p in _lines(lv):      # painted dashes along it (dots this far apart were not seen at all)
			var m := _mesh(fx, "line", n)
			var mid := Level.center(lv.exit_cells[0])
			for e in lv.exit_cells:
				if p.distance_to(Level.center(e)) < p.distance_to(mid):
					mid = Level.center(e)
			n += 1
			m.position = Heist3D.p3(p, 0.035)
			m.rotation.y = -(p - mid).angle()
			m.scale = Vector3(0.11, 0.012, 0.62)
			(m.material_override as StandardMaterial3D).albedo_color = Color(Gfx.DANGER if open else COP.lightened(0.5) if me.cop else Gfx.GOOD, 0.9)
	_hide(fx, "line", n)


## Paw prints on the floor, for guards: one draw, a pad and three toes each, fading.
static func _prints(fx: Node3D, lv: Level, me: Actor) -> void:
	var mi: MultiMeshInstance3D = fx.get_node_or_null("prints")
	if me == null or not me.cop or lv.rush_prints.is_empty():
		if mi != null:
			mi.visible = false
		return
	if mi == null:
		mi = MultiMeshInstance3D.new()
		mi.name = "prints"
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _paw()
		mm.instance_count = 320
		mi.multimesh = mm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-10, -1, -10), Vector3(200, 4, 200))
		fx.add_child(mi)
	mi.visible = true
	var n := 0
	for i in lv.rush_prints.size():
		var q: Dictionary = lv.rush_prints[i]
		var age: int = lv.tick - int(q["t"])
		if age < RushPvp.PRINT_LATE or n >= 320:
			continue
		var d: Vector2 = (q["d"] as Vector2).normalized()
		var side := 5.0 if (int(q["t"]) / RushPvp.PRINT_EVERY) % 2 == 0 else -5.0
		var at := Heist3D.p3((q["p"] as Vector2) + d.orthogonal() * side, 0.03)
		mi.multimesh.set_instance_transform(n, Transform3D(Basis(Vector3.UP, -d.angle()).scaled(Vector3(1.5, 1.0, 1.5)), at))
		mi.multimesh.set_instance_color(n, Color(1.0, 0.72, 0.2, 0.95 * (1.0 - float(age) / RushPvp.PRINT)))
		n += 1
	mi.multimesh.visible_instance_count = n


static func _paw() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for o in [[Vector2(-0.03, 0.0), Vector2(0.11, 0.1)], [Vector2(0.12, -0.1), Vector2(0.055, 0.04)], [Vector2(0.16, 0.0), Vector2(0.06, 0.042)], [Vector2(0.12, 0.1), Vector2(0.055, 0.04)]]:
		for i in 14:
			for a in [-1.0, i * TAU / 14.0, (i + 1) * TAU / 14.0]:
				var p: Vector2 = o[0] + (Vector2.from_angle(a) * (o[1] as Vector2) if a >= 0.0 else Vector2.ZERO)
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(p.x, 0.0, p.y))
	return st.commit()


static func _mesh(fx: Node3D, kind: String, i: int) -> MeshInstance3D:
	var nm := "%s%d" % [kind, i]
	if fx.has_node(nm):
		var old: MeshInstance3D = fx.get_node(nm)
		old.visible = true
		return old
	var m := MeshInstance3D.new()
	m.name = nm
	if kind in ["shot", "line"]:
		m.mesh = BoxMesh.new()
	else:
		var s := SphereMesh.new()
		s.radius = 1.0
		s.height = 2.0 if kind == "ice" else 0.5
		s.radial_segments = 48 if kind == "ice" else 20
		s.rings = 24 if kind == "ice" else 10
		m.mesh = s
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.7, 0.93, 1.0, 0.42)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.add_child(m)
	return m


static func _hide(fx: Node3D, kind: String, from: int) -> void:
	while fx.has_node("%s%d" % [kind, from]):
		fx.get_node("%s%d" % [kind, from]).visible = false
		from += 1
