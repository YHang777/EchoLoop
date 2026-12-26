class_name CoopHud
extends RefCounted
## The co-op pass on the HUD (presentation only: reads the sim, never writes it).
##   Rescue: a marker over every caught crewmate on the clock, seen through walls and clamped
##     to the screen edge with an arrow: their seat, a ring that empties with the time they
##     have left and fills (green) while someone frees them, "Free B  9 s" and the distance.
##   Your own cuffs: the seconds left and the rescue's progress, for the cuffed panel.


## The time a caught crewmate has left, as the panel and the marker say it ("9 s").
static func secs(ticks: int) -> String:
	return "%d s" % ceili(maxf(ticks, 0) / 60.0)


## `p` (screen) kept inside the view's safe box; [point, off-screen].
static func clamp_to(v: PlayerView, s: Vector3) -> Array:
	var vr: Rect2 = v.rect
	var safe_w := minf(vr.size.x, vr.size.y * 16.0 / 9.0)
	var r := Rect2(vr.get_center().x - safe_w / 2.0, vr.position.y, safe_w, vr.size.y).grow(-48)
	r.position.y += 60
	r.size.y -= 160
	var p := Vector2(s.x, s.y)
	var off := false
	if s.z < 0.0:
		p = vr.get_center() + (vr.get_center() - p).normalized() * 2000.0
		off = true
	if not r.has_point(p):
		off = true
		var cc := r.get_center()
		var d := p - cc
		var k := minf(absf(r.size.x / 2.0 / maxf(absf(d.x), 0.001)), absf(r.size.y / 2.0 / maxf(absf(d.y), 0.001)))
		p = cc + d * minf(k, 1.0)
	return [p, off]


## Fast layer (moves with the camera): markers over caught crewmates on the clock.
static func draw_caught_marks(hud, v: PlayerView, t: float) -> void:
	var game = hud.game
	var lv: Level = game.level
	if lv == null or not lv.coop_rescue() or v.actor == null or v.cam == null or game.state_name() != "PLAYING":
		return
	var ci: CanvasItem = hud.ci
	for o in game.lives:
		if o == v.actor or not o.cuffed:
			continue
		var left: int = lv.cuff_ticks(o)
		if left < 0:
			continue
		var cp: Array = clamp_to(v, v.to_screen(Heist3D.p3(o.position, 1.5)))
		var p: Vector2 = cp[0]
		var col: Color = Gfx.PLAYER.get(o.player, Gfx.TEXT)
		var urgent := left < 4 * 60
		var pulse := 0.5 + 0.5 * sin(t * (9.0 if urgent else 4.0))
		var k := clampf(left / (Level.CUFF_HOLD_S * 60.0), 0.0, 1.0)
		var rk := lv.rescue_progress(o)
		ci.draw_circle(p, 17.0, Color(Ui.INK_1, 0.82))
		ci.draw_arc(p, 17.0, 0, TAU, 36, Color(1, 1, 1, 0.12), 3.0, true)
		ci.draw_arc(p, 17.0, -PI / 2, -PI / 2 + TAU * k, 36, Gfx.DANGER.lerp(Color.WHITE, 0.25 * pulse), 3.0, true)
		if rk > 0.0:
			ci.draw_arc(p, 12.0, -PI / 2, -PI / 2 + TAU * rk, 32, Gfx.GOOD, 3.5, true)
		# the cuffs: two linked rings in the crewmate's colour
		ci.draw_arc(p + Vector2(-3.5, 0), 4.5, 0, TAU, 14, col, 2.0, true)
		ci.draw_arc(p + Vector2(3.5, 0), 4.5, 0, TAU, 14, col, 2.0, true)
		var dist := roundi(v.actor.position.distance_to(o.position) / Level.TILE * 2.0)
		var label := "Free %s" % o.player
		var tail := "  %s  ·  %d m" % [secs(left), dist]
		var lw := Gfx.text_w(Gfx.bold(), label, 12)
		var tw := Gfx.text_w(Gfx.font(), tail, 12)
		var pr := Rect2(p.x - (lw + tw) / 2.0 - 9, p.y + 21, lw + tw + 18, 20)
		Ui.rrect(ci, pr, Color(Ui.INK_1, 0.78), 10, Color(Gfx.DANGER, 0.35 + 0.35 * pulse if urgent else 0.3), 1)
		ci.draw_string(Gfx.bold(), pr.position + Vector2(9, 14.5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		ci.draw_string(Gfx.font(), pr.position + Vector2(9 + lw, 14.5), tail, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT)
		if cp[1]:
			var dir := (p - v.rect.get_center()).normalized()
			var tip := p + dir * 26.0
			ci.draw_colored_polygon(PackedVector2Array([tip, tip - dir * 10 + dir.orthogonal() * 6, tip - dir * 10 - dir.orthogonal() * 6]),
				Color(Gfx.DANGER, 0.75 + 0.25 * pulse))


## The cuffed panel's line while you wait on the co-op clock ("" when it doesn't apply).
static func cuffed_line(lv: Level, me: Actor) -> String:
	if lv == null or not lv.coop_rescue():
		return ""
	var left := lv.cuff_ticks(me)
	if left < 0:
		return ""
	if lv.rescue_progress(me) > 0.0:
		return "Being freed..."
	return "Hold on: %s until the guards take you" % secs(left)
