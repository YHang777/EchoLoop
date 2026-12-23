class_name DesignHud
extends Control
## Draw hooks for the design pass 2 rules, in the HUD's style:
##   - "?" / "!" speech bubbles over guards and cameras (Level.watch_stage): they pop up as the
##     stage changes, the "?" fills as suspicion builds, the "!" gives a little shake
##   - the sprint noise ring on the floor around anyone sprinting (Level.SPRINT_NOISE)
##   - a short stamina pill under the crosshair while it isn't full (Actor.stamina_k)
##   - the guided tutorial beat on training heist 1 (Onboarding.tutorial_beat): a tip card under
##     the top bar plus a bouncing "Here" marker over the spot it talks about
##   - the loop note ("Loop 1 saved as Echo A1") for a few seconds after a loop ends
## Visual only: reads the game's state, never writes it. Positions come through the player
## view's to_screen (the 3D view may render at a different size from the UI canvas).
## No glows or soft shadows here (the browser's draw budget on built-in GPUs).

var game
var _stage_at := {}      # watcher key -> [stage, when it changed]
var _beat_id := ""
var _beat_at := -10.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)     # (anchors alone left it 0 x 0: the tip card sat off screen)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


var _odd := false


func _process(_d: float) -> void:
	if game != null and game.level != null and game.state_name() in ["PLAYING", "BRIEFING", "REWIND"]:
		visible = true
		_odd = not _odd
		if not (OS.has_feature("web") and _odd):     # browser: 30 Hz (each redraw rebuilds GPU buffers)
			queue_redraw()
	else:
		visible = false


func _view():
	return game.local_view() if game.has_method("local_view") else null


## World point -> UI canvas point; null when behind the camera.
func _screen(v, w3: Vector3):
	if v == null or v.get("cam") == null:
		return null
	var s: Vector3 = v.to_screen(w3)
	if s.z < 0.0:
		return null
	return Vector2(s.x, s.y)


func _draw() -> void:
	var lv: Level = game.level
	var v = _view()
	var font := Gfx.font()
	var now := Gfx.now()
	if game.state_name() == "PLAYING" and v != null and v.get("cam") != null:
		var cam: Camera3D = v.cam
		# sprint noise rings (floor circles, projected)
		for a in game.ghosts + game.lives:
			if not a.sprinting:
				continue
			var pts := PackedVector2Array()
			var ok := true
			for i in 33:
				var ang := TAU * i / 32.0
				var w3 := Heist3D.p3(a.position + Vector2.from_angle(ang) * Level.SPRINT_NOISE, 0.05)
				if cam.is_position_behind(w3):
					ok = false
					break
				var sp = _screen(v, w3)
				pts.append(sp)
			if ok:
				var k := 0.5 + 0.5 * sin(now * 9.0)
				draw_polyline(pts, Color(1.0, 0.85, 0.4, 0.25 + 0.2 * k), 2.0, true)
		# "?" / "!" bubbles over watchers
		var watchers: Array = []
		for i in lv.guards.size():
			watchers.append(["g%d" % i, lv.guards[i], Heist3D.p3(lv.guards[i]["pos"], 2.3)])
		for i in lv.cams.size():
			watchers.append(["c%d" % i, lv.cams[i], Heist3D.p3(lv.cams[i]["pos"], 2.0)])
		for w in watchers:
			var st := Level.watch_stage(w[1])
			var rec: Array = _stage_at.get(w[0], [0, -10.0])
			if st != int(rec[0]):
				rec = [st, now]
				_stage_at[w[0]] = rec
			if st == 0:
				continue
			var sp = _screen(v, w[2])
			if sp == null:
				continue
			_bubble(sp, st, clampf(float(w[1].get("sus", 0.0)), 0.0, 1.0), now - float(rec[1]), now)
		# stamina pill
		var me: Actor = v.actor
		if me != null and me.stamina < Actor.STAMINA_MAX:
			var c: Vector2 = v.rect.get_center()
			var r := Rect2(c.x - 50.0, c.y + 44.0, 100.0, 8.0)
			Ui.rrect(self, r.grow(2.0), Color(Ui.INK_1, 0.75), 6.0)
			var fw := maxf(r.size.x * me.stamina_k(), 8.0)
			var col: Color = Gfx.DANGER.lightened(0.1) if me.winded else Color(0.95, 0.95, 0.9, 0.92)
			if me.winded and not Gfx.calm_fx:
				col.a = 0.65 + 0.35 * sin(now * 10.0)      # winded: it blinks until you can sprint again
			Ui.rrect(self, Rect2(r.position, Vector2(fw, r.size.y)), col, 4.0)
	# tutorial beat (training heist 1) and the loop note: tip cards under the top bar
	var lines: Array = []
	var beat := Onboarding.tutorial_beat(game)
	if not beat.is_empty():
		if String(beat["id"]) != _beat_id:
			_beat_id = String(beat["id"])
			_beat_at = now
		lines.append(["TIP", String(beat["text"]), _beat_at])
		var cell: Vector2i = beat.get("cell", Vector2i(-1, -1))
		if cell.x >= 0 and game.state_name() == "PLAYING" and v != null:
			_here(v, cell, now)
	else:
		_beat_id = ""
	# (the loop note is in the feed, the rewind and the GO banner's echo chips: no second card)
	var y := 152.0     # (under the top bar and the objective plate)
	var maxw := minf(680.0, size.x - 240.0)
	for ln in lines:
		var txt: String = ln[1]
		var age: float = now - float(ln[2])
		var a := Ui.ease_out(age / 0.25)
		var one := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var tw := minf(one, maxw)
		var two := one > maxw            # a long tip wraps onto a second line (never clipped)
		var ew := Ui.eyebrow_w(ln[0])
		var h := 58.0 if two else 38.0
		var r2 := Rect2(size.x * 0.5 - (tw + ew + 50.0) * 0.5, y - 20.0 + (0.0 if Ui.calm_motion else (1.0 - a) * -10.0), tw + ew + 50.0, h)
		Ui.rrect(self, r2, Color(Ui.INK_1, 0.9 * a), 19.0, Color(Ui.ACCENT, 0.45 * a), 1.0)
		var tag := Rect2(r2.position + Vector2(8, 8), Vector2(ew + 16.0, 22.0))
		Ui.rrect(self, tag, Color(Ui.ACCENT if ln[0] == "TIP" else Gfx.GHOST_TINT, 0.95 * a), 11.0)
		Ui.eyebrow(self, tag.position + Vector2(8, 15.5), ln[0], Color(Ui.ACCENT_INK, a))
		draw_multiline_string(font, Vector2(tag.end.x + 12.0, r2.position.y + 24.5), txt, HORIZONTAL_ALIGNMENT_LEFT, tw + 2.0, 15, 2,
			Color(1, 1, 1, 0.96 * a))
		y += h + 8.0


## A speech bubble over a watcher: "?" (amber, fills with suspicion) or "!" (red, shakes).
func _bubble(p: Vector2, st: int, fill: float, age: float, now: float) -> void:
	var alarm := st == 2
	var col: Color = Gfx.DANGER if alarm else Color(1.0, 0.82, 0.3)
	var s := 1.0
	var rot := 0.0
	if not Ui.calm_motion:
		s = lerpf(0.4, 1.0, Ui.ease_out_back(age / 0.22, 3.0))
		if alarm and age < 0.5:
			rot = sin(age * 40.0) * 0.18 * (1.0 - age / 0.5)
		elif not alarm:
			p.y += sin(now * 4.0) * 1.5      # a little bob while it wonders
	draw_set_transform(p, rot, Vector2(s, s))
	var rr := 15.0
	# the tail points down at the watcher
	draw_colored_polygon(PackedVector2Array([Vector2(-6, rr - 4), Vector2(6, rr - 4), Vector2(0, rr + 7)]), Color(Ui.INK_1, 0.92))
	draw_circle(Vector2.ZERO, rr, Color(Ui.INK_1, 0.92))
	if alarm:
		draw_circle(Vector2.ZERO, rr - 2.5, col)
	elif fill > 0.0:
		draw_arc(Vector2.ZERO, rr - 1.5, -PI / 2, -PI / 2 + TAU * fill, 24, col, 3.0, true)
	draw_arc(Vector2.ZERO, rr, 0, TAU, 28, Color(col, 0.55), 1.2, true)
	var txt := "!" if alarm else "?"
	Gfx.text_c(self, Gfx.display(), Vector2(0, 0.5), txt, 22, Color.WHITE if alarm else col)
	draw_set_transform(Vector2.ZERO)


## The tutorial's "Here" marker: a mint chevron bouncing over the cell the tip talks about
## (clamped inside the view when it is off screen or behind you).
func _here(v, cell: Vector2i, now: float) -> void:
	var w3 := Heist3D.p3(Level.center(cell), 1.3)
	var s: Vector3 = v.to_screen(w3)
	var vr: Rect2 = v.rect
	var inner := vr.grow(-70.0)
	inner.position.y += 60.0
	inner.size.y -= 150.0
	var p := Vector2(s.x, s.y)
	if s.z < 0.0:
		p = vr.get_center() + (vr.get_center() - p).normalized() * 4000.0
	var off := not inner.has_point(p)
	if off:
		var d := p - inner.get_center()
		var k := minf(absf(inner.size.x / 2.0 / maxf(absf(d.x), 0.001)), absf(inner.size.y / 2.0 / maxf(absf(d.y), 0.001)))
		p = inner.get_center() + d * minf(k, 1.0)
	var col := Color(0.42, 1.0, 0.82)        # Art.INTERACT (mint): co-op devices and plates
	var bob := 0.0 if Ui.calm_motion else absf(sin(now * 3.2)) * -8.0
	var q := p + Vector2(0, bob)
	if off:
		var dir := (p - vr.get_center()).normalized()
		Ui.arrow_head(self, p + dir * 4.0, dir.angle(), 9.0, col)
		Ui.rrect(self, Rect2(p - dir * 28.0 - Vector2(24, 11), Vector2(48, 22)), Color(Ui.INK_1, 0.85), 11.0, Color(col, 0.6), 1.0)
		Gfx.text_c(self, Gfx.bold(), p - dir * 28.0, "Here", 12, col)
		return
	draw_colored_polygon(PackedVector2Array([q + Vector2(-11, -12), q + Vector2(11, -12), q]), Color(0, 0, 0, 0.35))
	draw_colored_polygon(PackedVector2Array([q + Vector2(-10, -14), q + Vector2(10, -14), q + Vector2(0, -2)]), col)
	var lr := Rect2(q + Vector2(-24, -40), Vector2(48, 22))
	Ui.rrect(self, lr, Color(Ui.INK_1, 0.85), 11.0, Color(col, 0.6), 1.0)
	Gfx.text_c(self, Gfx.bold(), lr.get_center(), "Here", 12, col)
