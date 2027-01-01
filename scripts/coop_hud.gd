class_name CoopHud
extends RefCounted
## The co-op pass on the HUD (presentation only: reads the sim, never writes it).
##   Rescue: a marker over every caught crewmate on the clock, seen through walls and clamped
##     to the screen edge with an arrow: their seat, a ring that empties with the time they
##     have left and fills (green) while someone frees them, "Free B  9 s" and the distance
##     (online: "Free Pip", the name the crewmate chose: ping.gd hides their name tag meanwhile).
##   Your own cuffs: the seconds left and the rescue's progress, for the cuffed panel.
##   Echo combos: a toast pops in under the top bar ("ECHO COMBO  Echo boost", the line under
##     it) with a burst of sparkles, then floats off; the combo count of the heist so far.

const TOAST_S := 2.4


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
	var bubbles := _bubble_rects(game, v)
	for o in game.lives:
		if o == v.actor or not o.cuffed:
			continue
		var left: int = lv.cuff_ticks(o)
		if left < 0:
			continue
		var cp: Array = clamp_to(v, v.to_screen(Heist3D.p3(o.position, 1.5)))
		var p: Vector2 = cp[0]
		if not cp[1]:
			p = _clear_of(p, bubbles)      # a guard standing over them: his speech stays readable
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
		var label := free_label(game, o.player)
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


## The rescue marker's label: "Free B"; online "Free Pip" (their name tag hides meanwhile).
static func free_label(game, player: String) -> String:
	return "Free %s" % Ui.fit(Gfx.bold(), Net.label(game, player, player), 12, 120.0)


## The guards' speech bubbles in view v (screen rects, like LabelLayout.world_blocks).
static func _bubble_rects(game, v: PlayerView) -> Array:
	var out: Array = []
	var h = game.get("heist")
	if h == null or not ("_guards" in h):
		return out
	for n in h._guards:
		var b = n.get("bubble") if n is Dictionary else null
		if b == null or not is_instance_valid(b):
			continue
		var r := SpeechBubble.screen_rect(b as Label3D, v)     # the line on its bubble, tail and all
		if r.has_area():
			out.append(r)
	return out


## The marker (its ring and the "Free B" pill under it: 58 px tall) moved down until it
## touches no bubble.
static func _clear_of(p: Vector2, blocks: Array) -> Vector2:
	for k in 3:
		var m := Rect2(p.x - 70.0, p.y - 19.0, 140.0, 62.0)
		var hit := false
		for b in blocks:
			if m.intersects(b):
				p.y = (b as Rect2).end.y + 22.0
				hit = true
		if not hit:
			break
	return p


## Fast layer: the echo-combo toast (HudFx moment "combo", its text "Echo boost: A vaulted...").
static func draw_combo_toast(hud, t: float) -> void:
	var since: float = hud.fx.since("combo")
	if since > TOAST_S or hud.game.state_name() != "PLAYING" or hud.game.level.rush:      # (the Rush: one every few seconds)
		return
	var me: Actor = hud.game.local_view().actor
	if me != null and me.cuffed:
		return      # (the Cuffed card is there; the feed has the combo too)
	var ci: CanvasItem = hud.ci
	var text := String(hud.fx.value("combo", ""))
	var name := text.get_slice(":", 0)
	var line := text.substr(name.length() + 1).strip_edges()
	var n: int = hud.game.combo_log.size() + hud.game.level.combos.size()
	var x := clampf(since / 0.22, 0.0, 1.0)
	var out := clampf((since - (TOAST_S - 0.4)) / 0.4, 0.0, 1.0)
	var a := Ui.ease_out(x) * (1.0 - out)
	var s := 1.0 if Ui.calm_motion else lerpf(0.6, 1.0, Ui.ease_out_back(x, 2.6))
	var c := Vector2(Hud.W / 2.0, (maxf(226.0, DesignHud.tips_end + 38.0) if not Ui.compact else 300.0) - 14.0 * out)     # (under the tip bar, clear of the crosshair: it covered the safe)
	var did := Ui.scale_at(ci, c, s)
	var nw := maxf(Gfx.text_w(Gfx.display(), name, 24), Gfx.text_w(Gfx.font(), line, 13)) + 64.0
	var r := Rect2(c.x - nw / 2.0, c.y - 30, nw, 74)
	Ui.glow(ci, r, 14, Color(Art.INTERACT if Art.new_look() else Gfx.GOOD, 0.22 * a), 16.0)
	Ui.rrect(ci, r, Color(Ui.INK_1, 0.86 * a), 16, Color(Gfx.GOLD, 0.6 * a), 1.5)
	Ui.eyebrow(ci, Vector2(c.x - Ui.eyebrow_w("ECHO COMBO", 11) / 2.0, r.position.y + 15), "ECHO COMBO", Color(Gfx.GOLD, a), 11)
	Ui.display_c(ci, Vector2(c.x, r.position.y + 37), name, 24, Color(Art.INTERACT if Art.new_look() else Gfx.GOOD, a))
	Gfx.text_c(ci, Gfx.font(), Vector2(c.x, r.position.y + 58), line, 13, Color(Gfx.TEXT, a))
	if n > 1:
		Ui.badge(ci, Vector2(r.end.x - 10, r.position.y + 2), "×%d" % n, Gfx.GOLD, 11, 7.0, a)
	Ui.unscale(ci, did)
	if since < 0.1 and hud.fx.once(["combo_burst", hud.fx.at("combo")]):
		hud.fx.burst_ring(r, 12, Gfx.GOLD, 150.0)   # (from the edge out: never over the words)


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
