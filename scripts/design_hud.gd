class_name DesignHud
extends Control
## Minimal, clean draw hooks for the design pass 2 rules (the UI agent polishes the look):
##   - "?" / "!" over guards and cameras (Level.watch_stage)
##   - the sprint noise ring on the floor around anyone sprinting (Level.SPRINT_NOISE)
##   - a short stamina bar while it isn't full (Actor.stamina_k)
##   - the guided tutorial beat on training heist 1 (Onboarding.tutorial_beat)
##   - the loop note ("Loop 1 saved as Echo A1") for a few seconds after a loop ends
## Visual only: reads the game's state, never writes it.

var game


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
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


func _cam() -> Camera3D:
	var v = game.local_view() if game.has_method("local_view") else null
	return v.cam if v != null and v.get("cam") != null else get_viewport().get_camera_3d()


func _draw() -> void:
	var lv: Level = game.level
	var cam := _cam()
	var font := Gfx.font()
	if game.state_name() == "PLAYING" and cam != null:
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
				pts.append(cam.unproject_position(w3))
			if ok:
				var k := 0.5 + 0.5 * sin(Gfx.now() * 9.0)
				draw_polyline(pts, Color(1.0, 0.85, 0.4, 0.25 + 0.2 * k), 2.0, true)
		# "?" / "!" over watchers
		var watchers: Array = []
		for g in lv.guards:
			watchers.append([g, Heist3D.p3(g["pos"], 2.3)])
		for c in lv.cams:
			watchers.append([c, Heist3D.p3(c["pos"], 2.0)])
		for w in watchers:
			var st := Level.watch_stage(w[0])
			if st == 0 or cam.is_position_behind(w[1]):
				continue
			var sp := cam.unproject_position(w[1])
			var txt := "!" if st == 2 else "?"
			var col := Gfx.DANGER if st == 2 else Color(1.0, 0.82, 0.3)
			var fill := clampf(float(w[0].get("sus", 0.0)), 0.0, 1.0)
			draw_circle(sp, 15.0, Color(Ui.INK_1, 0.8))
			if st == 1 and fill > 0.0:
				draw_arc(sp, 15.0, -PI / 2, -PI / 2 + TAU * fill, 24, col, 3.0, true)
			draw_string(font, sp + Vector2(-6, 8), txt, HORIZONTAL_ALIGNMENT_CENTER, 12, 22, col)
		# stamina bar
		var me: Actor = game.local_view().actor if game.local_view() != null else null
		if me != null and me.stamina < Actor.STAMINA_MAX:
			var r := Rect2(size.x * 0.5 - 60.0, size.y * 0.5 + 46.0, 120.0, 6.0)
			draw_rect(r.grow(2.0), Color(0, 0, 0, 0.55))
			draw_rect(Rect2(r.position, Vector2(r.size.x * me.stamina_k(), r.size.y)),
				Gfx.DANGER if me.winded else Color(0.95, 0.95, 0.9, 0.9))
	# tutorial beat (training heist 1) and the loop note
	var lines: Array = []
	var beat := Onboarding.tutorial_beat(game)
	if not beat.is_empty():
		lines.append(String(beat["text"]))
	if Gfx.now() - float(game.loop_note_at) < 4.0 and String(game.loop_note) != "":
		lines.append(String(game.loop_note))
	var y := size.y * 0.18
	for t in lines:
		var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var r2 := Rect2(size.x * 0.5 - tw * 0.5 - 16.0, y - 24.0, tw + 32.0, 36.0)
		Ui.panel(self, r2, 1, 0.92, Ui.ACCENT)
		draw_string(font, Vector2(r2.position.x + 16.0, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 0.95))
		y += 44.0
