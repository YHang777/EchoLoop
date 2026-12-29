class_name TwistsHud
extends RefCounted
## Heist twists on screen (scripts/twists.gd): the twist glyphs, the briefing card (icon,
## name, one-line rule, when it happens) and the in-play countdown chip. Render only.


## A round twist glyph: power cut (a bolt), guard pup (a paw), night cat (a cat's head), moving safe (a safe and an
## arrow), bonus room (a door with a sparkle). Vector strokes, like the modifier glyphs.
static func draw_icon(ci: CanvasItem, c: Vector2, tw: int, r: float, alpha := 1.0) -> void:
	var col: Color = Twists.info(tw).get("col", Gfx.GOLD)
	col.a = alpha
	ci.draw_circle(c, r, Color(col, 0.18 * alpha))
	ci.draw_arc(c, r, 0, TAU, 28, Color(col, 0.85 * alpha), 1.6, true)
	var k := r / 13.0
	var w := maxf(1.5, 1.8 * k)
	var P := func(pts: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for q in pts:
			out.append(c + Vector2(q[0], q[1]) * k)
		return out
	match tw:
		Twists.POWER:
			ci.draw_colored_polygon(P.call([[1.5, -8], [-4.5, 1], [-0.5, 1], [-2, 8], [4.5, -1.5], [0.5, -1.5], [2.5, -8]]), col)
			ci.draw_line(c + Vector2(-7, -7) * k, c + Vector2(7, 7) * k, Color(Ui.INK_1, alpha), w + 1.6, true)
			ci.draw_line(c + Vector2(-7, -7) * k, c + Vector2(7, 7) * k, col, w * 0.8, true)
		Twists.DOG:
			ci.draw_circle(c + Vector2(0, 3) * k, 4.2 * k, col)
			for q in [[-5.2, -2.2], [-1.9, -5.6], [1.9, -5.6], [5.2, -2.2]]:
				ci.draw_circle(c + Vector2(q[0], q[1]) * k, 1.9 * k, col)
		Twists.MOVE:
			Ui.rrect(ci, Rect2(c + Vector2(-7, -5) * k, Vector2(9, 10) * k), Color(0, 0, 0, 0), 2.0 * k, col, w * 0.8)
			ci.draw_circle(c + Vector2(-2.5, 0) * k, 1.6 * k, col)
			ci.draw_polyline(P.call([[3.5, 0], [8, 0]]), col, w, true)
			ci.draw_polyline(P.call([[5.5, -2.6], [8.2, 0], [5.5, 2.6]]), col, w, true)
		Twists.CAT:
			# a cat's head: round face, two pointed ears, slit eyes, and the red dot
			ci.draw_circle(c + Vector2(-1, 2) * k, 5.6 * k, col)
			ci.draw_colored_polygon(P.call([[-6.4, 0], [-6.2, -7.5], [-2.4, -3.6]]), col)
			ci.draw_colored_polygon(P.call([[4.4, 0], [4.2, -7.5], [0.4, -3.6]]), col)
			ci.draw_line(c + Vector2(-3.4, 1) * k, c + Vector2(-3.4, 3.4) * k, Color(Ui.INK_1, alpha), w * 0.8, true)
			ci.draw_line(c + Vector2(1.4, 1) * k, c + Vector2(1.4, 3.4) * k, Color(Ui.INK_1, alpha), w * 0.8, true)
			ci.draw_circle(c + Vector2(7.4, 6.4) * k, 1.9 * k, Color(1.0, 0.25, 0.28, alpha))
		Twists.BONUS:
			ci.draw_polyline(P.call([[-5, 7], [-5, -6], [3, -6], [3, 7]]), col, w, true)
			ci.draw_line(c + Vector2(-7, 7) * k, c + Vector2(5, 7) * k, col, w, true)
			ci.draw_circle(c + Vector2(1, 1) * k, 1.0 * k, col)
			Gfx.star(ci, c + Vector2(6.5, -6.5) * k, 3.4 * k, col)


## "At 1:12 for 0:25" / "At 0:58": when a twist happens, for the briefing.
static func when_text(g, tw: Dictionary) -> String:
	match int(tw.get("id", 0)):
		Twists.POWER:
			return "Lights out at %s for %s" % [g.fmt_time(int(tw["from"])), g.fmt_time(int(tw["to"]) - int(tw["from"]))]
		Twists.BONUS:
			return "Open at %s for %s" % [g.fmt_time(int(tw["from"])), g.fmt_time(int(tw["to"]) - int(tw["from"]))]
		Twists.MOVE:
			return "The safe moves at %s" % g.fmt_time(int(tw["at"]))
		Twists.DOG, Twists.CAT:
			return "On patrol from the start"
	return ""


## Briefing dossier: the twist strip under the goal (top-left at p, width w): its glyph, the
## name, when it happens and the one-line rule. Returns the height used (0: no twist).
static func draw_briefing(ci: CanvasItem, g, p: Vector2, w: float, e: float) -> float:
	if g.level == null or g.level.twist.is_empty():
		return 0.0
	var tw: Dictionary = g.level.twist
	var id := int(tw.get("id", 0))
	var inf := Twists.info(id)
	var col: Color = inf["col"]
	var lw := w - 58.0
	var line := line_for(g, id)
	var lh := Gfx.font().get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, lw, 12).y
	var h := 34.0 + minf(lh, Gfx.font().get_height(12) * 2.0) + 10.0
	var r := Rect2(p, Vector2(w, h))
	Ui.rrect(ci, r, Color(col, 0.09 * e), 8, Color(col, 0.32 * e), 1)
	draw_icon(ci, r.position + Vector2(24, 24), id, 13.0, e)
	var x := r.position.x + 46
	ci.draw_string(Gfx.heading(), Vector2(x, r.position.y + 23), "Twist: %s" % inf["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
		Color(col.lightened(0.3), e))
	var wt := when_text(g, tw)
	var ww := Gfx.text_w(Gfx.bold(), wt, 11)
	var nw := Gfx.text_w(Gfx.heading(), "Twist: %s" % inf["name"], 14)
	if x + nw + 12 + ww < r.end.x - 12:
		ci.draw_string(Gfx.bold(), Vector2(r.end.x - 12 - ww, r.position.y + 22), wt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
			Color(Gfx.TEXT_DIM.lightened(0.15), e))
	ci.draw_multiline_string(Gfx.font(), Vector2(x, r.position.y + 41), line, HORIZONTAL_ALIGNMENT_LEFT, lw, 12, 2,
		Color(Gfx.TEXT_DIM.lightened(0.15), e))
	return h


## The strip's one-line rule. The night cat for a crew that has no Laser Pointer and can't buy
## one yet (a Casing daily can deal it at Crew Rank 1): what works without it.
const CAT_NO_POINTER := "Freeze when it looks your way (Laser Pointer at Crew Rank 2)."


static func line_for(g, id: int) -> String:
	if id == Twists.CAT and g != null and not crew_has_pointer(g) and g.get("prog") != null and g.prog.rank() < 2:
		return CAT_NO_POINTER
	return String(Twists.info(id)["line"])


## Does anyone in the crew carry a Laser Pointer this attempt (its kit)?
static func crew_has_pointer(g) -> bool:
	if g.level == null or g.level.gear == null:
		return false
	for s in Gfx.SEATS.size():
		for k in Gear.SLOTS:
			if g.level.gear.slot_id(s, k) == "laser_pointer":
				return true
	return false


## In play: a chip with the next twist moment ("Power cut in 0:12"), top centre under the
## top bar; it pulses in the last 5 s. The guard pup gets its name for the first seconds.
static func draw_top(ci: CanvasItem, g, t: float) -> void:
	if g.level == null or g.level.twist.is_empty() or g.state_name() != "PLAYING":
		return
	var lv: Level = g.level
	var id := int(lv.twist.get("id", 0))
	var cd := Twists.countdown(lv)
	var s := ""
	var hot := false
	if not cd.is_empty():
		s = "%s %s" % [cd[0], g.fmt_time(int(cd[1]))]
		hot = int(cd[1]) <= 300
	elif id == Twists.POWER and Twists.power_on(lv):
		s = "Power cut"
	elif id == Twists.DOG and lv.tick < 360:
		s = "A guard pup is on patrol"
	elif id == Twists.CAT and lv.tick < 360:
		s = "A Night Cat is on the prowl"
	if s == "":
		return
	var inf := Twists.info(id)
	var col: Color = inf["col"]
	var live: bool = (id == Twists.POWER and Twists.power_on(lv)) or (id == Twists.BONUS and Twists.bonus_open(lv))
	var fs := 13
	var tw := Gfx.text_w(Gfx.bold(), s, fs)
	var cw := tw + 52.0
	var c := Vector2(float(_hud().W) / 2.0, 154.0)     # (under the compass and the objective pill)
	var r := Rect2(c.x - cw / 2.0, c.y - 15.0, cw, 30.0)
	var pulse := (0.5 + 0.5 * sin(t * 8.0)) if hot else 0.0
	Ui.rrect(ci, r, Color(Ui.INK_1, 0.82), 15.0, Color(col, 0.55 + 0.4 * pulse if not live else 0.95), 1.5)
	draw_icon(ci, Vector2(r.position.x + 17, c.y), id, 10.0)
	ci.draw_string(Gfx.bold(), Vector2(r.position.x + 34, c.y + 5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
		col.lightened(0.25) if live or hot else Gfx.TEXT)


## Hud by path, not class name (scripts/web_loader.gd: the menus compile apart from the HUD in
## the browser's start-up).
static func _hud() -> Script:
	return load("res://scripts/hud.gd")
