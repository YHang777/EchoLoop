class_name Hud
extends Control
## All screen-space UI, drawn in code. Also draws the players' 3D views
## (one full screen, or two side by side in split screen).

const W := 1152.0
const H := 648.0
const LEVEL_RECT := Rect2(0, 56, 1152, 544)
const MINIMAP := Rect2(1152 - 318, 62, 306, 163)
const MINIMAP_SPLIT := Rect2(1152 / 2.0 - 110, 60, 220, 117)

var game  # game.gd
var title_sel := 0
var confetti: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_d: float) -> void:
	queue_redraw()


func _draw() -> void:
	if game == null or game.level == null:
		return
	var t := Gfx.now()
	for v in game.views:
		if v.active:
			draw_texture_rect(v.vp.get_texture(), v.rect, false)
	if game.split_active():
		draw_rect(Rect2(W / 2.0 - 1.5, 0, 3, H), Color(0.02, 0.02, 0.04))
	var st: String = game.state_name()
	if st == "TITLE":
		_draw_title(t)
		return
	if st == "LOBBY":
		_draw_lobby(t)
		return
	if st == "PLAYING":
		for v in game.views:
			if v.active and v.actor:
				_draw_view_overlay(v, t)
	_draw_minimap(st)
	_draw_top_bar(t)
	_draw_timeline(t)
	if st != "BRIEFING":
		_draw_feed(t)
	match st:
		"PLAYING":
			_draw_police(t)
			_draw_go_banner(t)
			if game.lockpick != null:
				_draw_lockpick(t, game.lockpick)
		"REWIND":
			_draw_rewind(t)
		"BRIEFING":
			_draw_briefing(t)
		"FAILED":
			_draw_failed(t)
		"WON":
			_draw_won(t)
		"OUT_OF_TURNS":
			_draw_card(t, "OUT OF LOOPS", Gfx.DANGER, "The heist took too many loops.\nUndo a loop and try a tighter plan.",
				[["BACKSPACE", "undo last loop"], ["R", "restart heist"], ["ESC", "menu"]])
	var since: float = t - game.fx_spotted_at
	if since < 0.5:
		draw_rect(Rect2(0, 0, W, H), Color(1, 0.1, 0.1, 0.35 * (1.0 - since / 0.5)))


# ---------------------------------------------------------------- top bar

func _draw_top_bar(t: float) -> void:
	var lv: Dictionary = game.level.def
	Gfx.rrect(self, Rect2(8, 6, W - 16, 42), Gfx.PANEL, 10, Gfx.PANEL_EDGE, 1)
	var f := Gfx.bold()
	var parts := String(lv["name"]).split(". ")
	draw_string(f, Vector2(24, 34), (parts[1] if parts.size() > 1 else lv["name"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Gfx.TEXT)

	# loop pips
	var max_loops: int = game.max_loops()
	var par: int = game.par()
	var x0 := 330.0
	draw_string(Gfx.font(), Vector2(x0, 32), "LOOP", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM)
	x0 += 46
	for i in max_loops:
		var c := Vector2(x0 + i * 22, 27)
		var n := i + 1
		if n < game.loop_no:
			draw_circle(c, 8, Color(Gfx.GHOST_TINT, 0.85))
			Gfx.text_c(self, f, c, str(n), 10, Color(0.05, 0.05, 0.1))
		elif n == game.loop_no:
			draw_circle(c, 8 + 1.5 * sin(t * 5.0), Color(Gfx.GOLD, 0.35))
			draw_arc(c, 8, 0, TAU, 20, Gfx.GOLD, 2.0)
			Gfx.text_c(self, f, c, str(n), 10, Gfx.GOLD)
		else:
			draw_arc(c, 7, 0, TAU, 20, Color(1, 1, 1, 0.2), 1.5)
		if n == par:
			draw_line(c + Vector2(11, -9), c + Vector2(11, 9), Color(Gfx.GOLD, 0.6), 1.0)
	draw_string(Gfx.font(), Vector2(x0 + max_loops * 22 - 4, 33), "par %d" % par, HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
		Color(Gfx.GOLD, 0.8))

	# crew
	var cx := x0 + max_loops * 22 + 50
	draw_string(Gfx.font(), Vector2(cx, 32), "CREW", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM)
	cx += 44
	for a in game.lives:
		draw_circle(Vector2(cx, 27), 8, a.color)
		Gfx.text_c(self, f, Vector2(cx, 27), a.player, 10, Color(0.05, 0.05, 0.1))
		cx += 20
	for g in game.ghosts:
		draw_arc(Vector2(cx, 27), 7, 0, TAU, 18, Color(g.color.lerp(Gfx.GHOST_TINT, 0.4), 0.9), 2.0)
		cx += 18

	draw_circle(Vector2(945, 27), 9, Gfx.GOLD)
	Gfx.text_c(self, f, Vector2(945, 27), "$", 11, Color(0.4, 0.25, 0))
	draw_string(f, Vector2(959, 33), str(haul()), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Gfx.GOLD)

	var remaining: int = maxi(game.loop_ticks - game.tick, 0)
	var urgent: bool = remaining < 300 and game.state_name() == "PLAYING"
	var col := Gfx.DANGER if urgent else Gfx.TEXT
	var scale := 1.0 + (0.08 * absf(sin(t * 8.0)) if urgent else 0.0)
	Gfx.text_c(self, f, Vector2(1088, 27), game.fmt_time(remaining + 59), int(22 * scale), col)

	var frac := 1.0 - float(game.tick) / maxf(game.loop_ticks, 1)
	var bar := Rect2(16, 50, W - 32, 3)
	draw_rect(bar, Color(1, 1, 1, 0.07))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), Gfx.DANGER if urgent else Gfx.GOLD)


## Bonus valuables carried out + coins (the main loot is added when you escape).
func haul() -> int:
	return game.level.haul + game.level.coins_taken * 10


# ---------------------------------------------------------------- timeline

func _draw_timeline(t: float) -> void:
	var r := Rect2(64, 606, 1024, 34)
	Gfx.rrect(self, r, Color(0.06, 0.07, 0.1, 0.92), 8, Gfx.PANEL_EDGE, 1)
	var bar := Rect2(r.position.x + 74, r.position.y + 10, r.size.x - 88, 14)
	draw_string(Gfx.bold(), r.position + Vector2(12, 22), "TIMELINE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Gfx.TEXT_DIM)
	draw_rect(bar, Color(1, 1, 1, 0.05))
	var loop: float = maxf(game.loop_ticks, 1)
	for s in range(0, int(loop / 60.0) + 1, 5):
		var x := bar.position.x + bar.size.x * (s * 60.0 / loop)
		draw_line(Vector2(x, bar.end.y), Vector2(x, bar.end.y + 3), Color(1, 1, 1, 0.25), 1.0)
	var rows: int = maxi(game.recordings.size(), 1)
	var row_h := bar.size.y / rows
	for i in game.recordings.size():
		var rec: Dictionary = game.recordings[i]
		var c: Color = Gfx.PLAYER[rec["player"]]
		var y: float = bar.position.y + row_h * (i + 0.5)
		var path: PackedVector2Array = rec["path"]
		var end_x := bar.position.x + bar.size.x * (path.size() / loop)
		draw_line(Vector2(bar.position.x, y), Vector2(end_x, y), Color(c, 0.25), maxf(row_h - 3.0, 1.5))
		for m in rec["marks"]:
			var x := bar.position.x + bar.size.x * (float(m["tick"]) / loop)
			var passed: bool = game.state_name() == "PLAYING" and m["tick"] < game.tick
			var mc := Color(c, 0.45 if passed else 1.0)
			var d := minf(row_h * 0.5, 5.0) + 1.0
			draw_colored_polygon(PackedVector2Array([Vector2(x, y - d), Vector2(x + d, y), Vector2(x, y + d), Vector2(x - d, y)]), mc)
	for i in game.cur.size():
		for m in game.cur[i]["marks"]:
			var x := bar.position.x + bar.size.x * (float(m["tick"]) / loop)
			draw_line(Vector2(x, bar.position.y - 2), Vector2(x, bar.end.y + 2), Color(game.lives[i].color, 0.9), 2.0)
	var px: float = bar.position.x + bar.size.x * (game.tick / loop)
	draw_line(Vector2(px, bar.position.y - 4), Vector2(px, bar.end.y + 4), Color.WHITE, 2.0)
	draw_colored_polygon(PackedVector2Array([Vector2(px - 4, bar.position.y - 6), Vector2(px + 4, bar.position.y - 6),
		Vector2(px, bar.position.y - 1)]), Color.WHITE)


# ---------------------------------------------------------------- feed & minimap

func _draw_feed(t: float) -> void:
	var y := 72.0 if not game.split_active() else 100.0
	var f := Gfx.font()
	for e in game.feed:
		var age: float = t - e["time"]
		if age > 5.0:
			continue
		var a := clampf(5.0 - age, 0.0, 1.0) * clampf(age * 6.0, 0.0, 1.0)
		var s: String = e["text"]
		var w := Gfx.text_w(f, s, 13) + 20
		var r := Rect2(16, y, w, 22)
		Gfx.rrect(self, r, Color(0, 0, 0, 0.6 * a), 11)
		draw_rect(Rect2(r.position + Vector2(6, 6), Vector2(3, 10)), Color(e["color"], a))
		draw_string(f, r.position + Vector2(14, 15.5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Gfx.TEXT, a))
		y += 26


func _draw_minimap(st: String) -> void:
	if game.minimap_vp == null or st == "BRIEFING":
		return
	var r := MINIMAP_SPLIT if game.split_active() else MINIMAP
	Gfx.rrect(self, r.grow(4), Color(0.03, 0.035, 0.05, 0.85), 10, Gfx.PANEL_EDGE, 1)
	draw_texture_rect(game.minimap_vp.get_texture(), r, false)
	draw_string(Gfx.bold(), r.position + Vector2(8, 16), "MAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.6))
	if st == "PLAYING":
		var k := r.size.x / 1024.0
		for v in game.views:
			if v.actor == null:
				continue
			var p: Vector2 = r.position + v.actor.position * k
			var a: float = v.yaw
			var pts := PackedVector2Array([p, p + Vector2.from_angle(a - 0.5) * 22, p + Vector2.from_angle(a + 0.5) * 22])
			draw_colored_polygon(pts, Color(v.actor.color, 0.35))


# ---------------------------------------------------------------- per-player overlay

func _draw_view_overlay(v: PlayerView, t: float) -> void:
	var r: Rect2 = v.rect
	var c := r.get_center()
	var a: Actor = v.actor
	var split: bool = game.split_active()

	# whose screen
	if game.net.active:
		Gfx.pill(self, Vector2(r.position.x + 82, 72), "YOU: PLAYER %s" % a.player, 13, a.color, Color(0.05, 0.05, 0.1), 9)

	_draw_objective(v, t)

	# someone is watching you: "?" meter above the crosshair
	var watch := 0.0
	for d in game.level.guards + game.level.cams:
		if d.get("watching") == a:
			watch = maxf(watch, d.get("sus", 0.0))
	if watch > 0.0:
		var col := Gfx.GOLD.lerp(Gfx.DANGER, watch)
		var p := c + Vector2(0, -70)
		draw_circle(p, 24, Color(0, 0, 0, 0.55))
		draw_arc(p, 24, -PI / 2, -PI / 2 + TAU * watch, 32, col, 5.0)
		Gfx.text_c(self, Gfx.bold(), p + Vector2(0, 1), "?", 26 + int(sin(t * 20.0) * 2.0), col)
		Gfx.text_c(self, Gfx.bold(), p + Vector2(0, 42), "YOU'RE BEING WATCHED", 12, col)

	draw_circle(c, 2.5, Color(1, 1, 1, 0.85))
	draw_arc(c, 9, 0, TAU, 24, Color(1, 1, 1, 0.25), 1.5)
	if a.cuffed:
		var cr := Rect2(c.x - 260, c.y - 120, 520, 64)
		Gfx.rrect(self, cr, Color(0.12, 0.02, 0.04, 0.88), 14, Gfx.DANGER, 2)
		Gfx.text_c(self, Gfx.bold(), cr.get_center() + Vector2(0, -10), "CUFFED!", 26 + int(absf(sin(t * 6.0)) * 3.0), Gfx.DANGER)
		Gfx.text_c(self, Gfx.font(), cr.get_center() + Vector2(0, 16),
			"Shout for help: a crewmate (or a ghost) must press E next to you.  ENTER: end loop", 12, Gfx.TEXT)
	var prompt: String = game.interact_prompt(v)
	var use_key := "E"
	if prompt != "":
		var f := Gfx.font()
		var w := Gfx.text_w(f, prompt, 15) + 52
		var pr := Rect2(c.x - w / 2.0, c.y + 34, w, 30)
		Gfx.rrect(self, pr, Color(0, 0, 0, 0.6), 15)
		Gfx.key_hint(self, pr.position + Vector2(8, 20), use_key, prompt, 15)
	if a.held != null:
		var kind: String = a.held["kind"]
		var w: float = Level.ITEMS.get(kind, {}).get("weight", 1.0)
		var txt := "holding %s" % Level.item_name(kind)
		if w < 0.99:
			txt += "   (heavy: %d%% slower)" % roundi((1.0 - w) * 100.0)
		Gfx.pill(self, Vector2(c.x, r.end.y - 92), txt + "   F to throw", 12,
			Color(Gfx.GOLD, 0.9) if w > 0.7 else Color(1.0, 0.6, 0.25, 0.95), Color(0.1, 0.07, 0), 9)

	# controls at the bottom of each screen
	var keys: Array = [["WASD", "move"], ["MOUSE", "look"], ["E", "use / snatch"], ["F", "throw / shove"], ["Q", "ping"],
		["ENTER", "end loop"], ["V", "3rd person"]]
	var total := 0.0
	for k in keys:
		total += Gfx.text_w(Gfx.bold(), k[0], 11) + Gfx.text_w(Gfx.font(), k[1], 11) + 34
	var x := c.x - total / 2.0
	Gfx.rrect(self, Rect2(x - 8, r.end.y - 74, total + 8, 24), Color(0, 0, 0, 0.45), 8)
	for k in keys:
		x += Gfx.key_hint(self, Vector2(x, r.end.y - 58), k[0], k[1], 11)


## A marker floating over the objective (loot, then exit), clamped to the screen edge.
func _draw_objective(v: PlayerView, t: float) -> void:
	var obj: Dictionary = game.objective(v)
	if obj.is_empty():
		return
	var s: Vector3 = v.to_screen(obj["pos"])
	var r: Rect2 = v.rect.grow(-40)
	r.position.y += 60
	r.size.y -= 150
	var p := Vector2(s.x, s.y)
	var off := false
	if s.z < 0.0:
		# behind the camera: mirror and push to the bottom edge
		p = v.rect.get_center() + (v.rect.get_center() - p).normalized() * 2000.0
		off = true
	if not r.has_point(p):
		off = true
		var cc := r.get_center()
		var d := p - cc
		var k := minf(absf(r.size.x / 2.0 / maxf(absf(d.x), 0.001)), absf(r.size.y / 2.0 / maxf(absf(d.y), 0.001)))
		p = cc + d * minf(k, 1.0)
	var col: Color = obj["col"]
	var dist: float = v.cam.global_position.distance_to(obj["pos"])
	var bounce := sin(t * 4.0) * 3.0
	var q := p + Vector2(0, bounce)
	var pts := PackedVector2Array([q + Vector2(0, -12), q + Vector2(10, 0), q + Vector2(0, 12), q + Vector2(-10, 0)])
	draw_colored_polygon(pts, Color(0, 0, 0, 0.5))
	draw_polyline(pts + PackedVector2Array([pts[0]]), col, 2.5)
	draw_circle(q, 4, col)
	var label := "%s  %dm" % [obj["label"], int(dist)]
	Gfx.text_c(self, Gfx.bold(), q + Vector2(1, 23), label, 12, Color(0, 0, 0, 0.7))
	Gfx.text_c(self, Gfx.bold(), q + Vector2(0, 22), label, 12, col)
	if off:
		var dir := (p - v.rect.get_center()).normalized()
		var tip := q + dir * 22
		draw_colored_polygon(PackedVector2Array([tip, tip - dir * 9 + dir.orthogonal() * 6, tip - dir * 9 - dir.orthogonal() * 6]), col)


# ---------------------------------------------------------------- police & lock-picking

func _draw_police(t: float) -> void:
	var left: int = game.level.police_ticks
	if left <= 0:
		return
	var red := fmod(t, 0.6) < 0.3
	var col := Color(1, 0.2, 0.2) if red else Color(0.3, 0.45, 1.0)
	# flashing screen edges
	for i in 6:
		var a := 0.13 * (1.0 - i / 6.0)
		draw_rect(Rect2(0, 56 + i * 8, W, 8), Color(col, a))
		draw_rect(Rect2(0, H - 50 - i * 8, W, 8), Color(col, a))
	var r := Rect2(W / 2.0 - 150, 62, 300, 46)
	Gfx.rrect(self, r, Color(0.05, 0.03, 0.06, 0.92), 12, col, 2)
	var urgent := left < 5 * 60
	var size := 22 + (int(absf(sin(t * 10.0)) * 3.0) if urgent else 0)
	Gfx.text_c(self, Gfx.bold(), r.get_center() + Vector2(0, -8), "POLICE ARRIVING  %s" % game.fmt_time(left + 59), size, col)
	Gfx.text_c(self, Gfx.font(), r.get_center() + Vector2(0, 12), "get the loot to the EXIT!", 12, Color(1, 1, 1, 0.8))


func _draw_lockpick(t: float, lp: Lockpick) -> void:
	var c := Vector2(W / 2.0, H / 2.0 + 10)
	var shake := Vector2(sin(t * 80.0), 0) * lp.shake * 8.0
	var r := Rect2(c.x - 230, c.y - 130, 460, 260)
	draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.35))
	Gfx.rrect(self, Rect2(r.position + Vector2(0, 8), r.size), Color(0, 0, 0, 0.45), 18)
	Gfx.rrect(self, Rect2(r.position + shake, r.size), Color(0.1, 0.11, 0.15, 0.97), 18, Gfx.GOLD, 2)
	var o := r.position + shake
	Gfx.text_c(self, Gfx.bold(), o + Vector2(230, 30), "CRACK THE SAFE", 22, Gfx.GOLD)
	# pins
	for i in Lockpick.PINS:
		var px := o.x + 230 - (Lockpick.PINS - 1) * 30.0 + i * 60.0
		var set_pin := i < lp.pin
		var base := Rect2(px - 14, o.y + 58, 28, 50)
		Gfx.rrect(self, base, Color(0.2, 0.21, 0.26), 6)
		var ph := 18.0 if set_pin else 34.0
		Gfx.rrect(self, Rect2(px - 9, o.y + 58 + (50 - ph) - (14 if set_pin else 0), 18, ph), Gfx.GOOD if set_pin else
			(Gfx.GOLD if i == lp.pin else Color(0.55, 0.56, 0.62)), 4)
	# track
	var tr := Rect2(o.x + 40, o.y + 140, 380, 26)
	Gfx.rrect(self, tr, Color(0.04, 0.04, 0.06), 8)
	var zr := Rect2(tr.position.x + tr.size.x * (lp.zone - lp.width / 2.0), tr.position.y, tr.size.x * lp.width, tr.size.y)
	if not lp.blind:
		Gfx.rrect(self, zr, Color(Gfx.GOLD, 0.55 + 0.45 * lp.flash), 6)
	elif lp.flash > 0.0:
		Gfx.rrect(self, zr, Color(Gfx.GOLD, 0.6 * lp.flash), 6)
	var nx := tr.position.x + tr.size.x * lp.needle
	var ncol := Color.WHITE
	if lp.blind and lp.in_zone():
		ncol = Gfx.GOLD   # blind: the pick only "feels" the sweet spot
		draw_circle(Vector2(nx, tr.get_center().y), 16.0, Color(Gfx.GOLD, 0.35))
	draw_line(Vector2(nx, tr.position.y - 8), Vector2(nx, tr.end.y + 8), ncol, 4.0)
	draw_colored_polygon(PackedVector2Array([Vector2(nx - 7, tr.position.y - 12), Vector2(nx + 7, tr.position.y - 12),
		Vector2(nx, tr.position.y - 3)]), ncol)
	# spotter status
	var me: Actor = game.local_view().actor
	var sp: Actor = game.level.spotter_for(me) if me != null else null
	var srow := Vector2(o.x + 230, o.y - 22)
	if sp != null:
		Gfx.pill(self, srow, "SPOTTER %s AT THE TERMINAL: sweet spot shown" % sp.tag, 13, Color(Gfx.GOOD, 0.95), Color(0.02, 0.1, 0.04), 9)
	else:
		Gfx.pill(self, srow, "CRACKING BLIND: watch for the pick to glow  (a crewmate at the TERMINAL would show you)", 12,
			Color(Gfx.DANGER, 0.9), Color.WHITE, 9)
	if lp.done:
		Gfx.text_c(self, Gfx.bold(), o + Vector2(230, 200), "CLICK! IT'S OPEN", 22, Gfx.GOOD)
	else:
		Gfx.text_c(self, Gfx.font(), o + Vector2(230, 192), "Press E (or click) when the pick is in the sweet spot", 14, Gfx.TEXT)
		Gfx.text_c(self, Gfx.font(), o + Vector2(230, 216), "A miss drops a pin.   Esc: give up", 12, Gfx.TEXT_DIM)


func _draw_lobby(t: float) -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.02, 0.025, 0.04, 0.7))
	var r := Rect2(W / 2.0 - 300, 170, 600, 300)
	Gfx.rrect(self, Rect2(r.position + Vector2(0, 8), r.size), Color(0, 0, 0, 0.4), 16)
	Gfx.rrect(self, r, Gfx.PANEL, 16, Gfx.GOLD, 2)
	var cx := r.get_center().x
	if game.typing_ip:
		Gfx.text_c(self, Gfx.bold(), Vector2(cx, r.position.y + 50), "JOIN A FRIEND", 28, Gfx.GOLD)
		Gfx.text_c(self, Gfx.font(), Vector2(cx, r.position.y + 92), "Type your friend's IP address:", 15, Gfx.TEXT_DIM)
		var box := Rect2(cx - 180, r.position.y + 112, 360, 46)
		Gfx.rrect(self, box, Color(0.04, 0.05, 0.08), 10, Gfx.PLAYER["B"], 2)
		var caret := "|" if fmod(t, 1.0) < 0.5 else " "
		Gfx.text_c(self, Gfx.bold(), box.get_center(), game.join_ip + caret, 22, Gfx.TEXT)
		if game.lobby_msg != "":
			draw_multiline_string(Gfx.font(), Vector2(r.position.x + 30, r.position.y + 190), game.lobby_msg,
				HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 60, 14, -1, Gfx.DANGER)
		_draw_keys(Vector2(r.position.x, r.end.y - 30), [["ENTER", "connect"], ["ESC", "back"]], r.size.x)
		return
	var title := "HOSTING" if game.net.is_host else "JOINING"
	Gfx.text_c(self, Gfx.bold(), Vector2(cx, r.position.y + 50), title, 28, Gfx.GOLD)
	var dots := ".".repeat(int(t * 2.0) % 4)
	draw_multiline_string(Gfx.font(), Vector2(r.position.x + 30, r.position.y + 100), game.lobby_msg + dots,
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 60, 17, -1, Gfx.TEXT)
	if game.net.is_host:
		draw_multiline_string(Gfx.font(), Vector2(r.position.x + 30, r.position.y + 190),
			"Same Wi-Fi: share the IP above. Over the internet, forward port %d on your router (Steam will do this for you later)." % Net.PORT,
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 60, 13, -1, Gfx.TEXT_DIM)
	_draw_keys(Vector2(r.position.x, r.end.y - 30), [["ESC", "cancel"]], r.size.x)


# ---------------------------------------------------------------- banners & cards

func _draw_go_banner(t: float) -> void:
	var since: float = t - game.fx_turn_start
	if since > 1.2:
		return
	var a := clampf(1.2 - since, 0.0, 1.0)
	var frozen: bool = game.freeze_ticks > 0
	var txt := "LOOP %d" % game.loop_no if frozen else "GO!"
	var size := 54 if frozen else int(64 + since * 30)
	var c := Vector2(W / 2.0, H / 2.0)
	draw_rect(Rect2(0, c.y - 46, W, 92), Color(0, 0, 0, 0.45 * a))
	draw_rect(Rect2(0, c.y - 46, W, 3), Color(Gfx.GOLD, a))
	draw_rect(Rect2(0, c.y + 43, W, 3), Color(Gfx.GOLD, a))
	Gfx.text_c(self, Gfx.bold(), c + Vector2(3, 3), txt, size, Color(0, 0, 0, 0.5 * a))
	Gfx.text_c(self, Gfx.bold(), c, txt, size, Color(Gfx.GOLD if frozen else Color.WHITE, a))
	if frozen:
		var sub := "%d live  +  %d ghost%s" % [game.lives.size(), game.ghosts.size(), "" if game.ghosts.size() == 1 else "s"]
		Gfx.text_c(self, Gfx.font(), c + Vector2(0, 66), sub, 16, Color(1, 1, 1, a))


func _draw_rewind(t: float) -> void:
	var k: float = game.rewind_progress()
	draw_rect(LEVEL_RECT, Color(0.2, 0.5, 1.0, 0.12))
	for i in 24:
		var y := LEVEL_RECT.position.y + fmod(i * 23.0 + t * 400.0, LEVEL_RECT.size.y)
		draw_line(Vector2(LEVEL_RECT.position.x, y), Vector2(LEVEL_RECT.end.x, y), Color(0.6, 0.85, 1, 0.12), 2.0)
	var c := LEVEL_RECT.get_center()
	var f := Gfx.bold()
	var off := sin(t * 40.0) * 2.0
	Gfx.text_c(self, f, c + Vector2(off - 3, 0), "<<  REWIND", 52, Color(1, 0.2, 0.4, 0.6))
	Gfx.text_c(self, f, c + Vector2(-off + 3, 0), "<<  REWIND", 52, Color(0.2, 0.8, 1, 0.6))
	Gfx.text_c(self, f, c, "<<  REWIND", 52, Color.WHITE)
	Gfx.text_c(self, Gfx.font(), c + Vector2(0, 44), "your runs become ghosts that join the crew", 16, Color(1, 1, 1, 0.8))
	draw_rect(Rect2(c.x - 150, c.y + 66, 300, 4), Color(1, 1, 1, 0.15))
	draw_rect(Rect2(c.x - 150, c.y + 66, 300 * k, 4), Color.WHITE)


func _card_rect(t: float, height: float) -> Rect2:
	var since: float = t - game.fx_card_at
	var e := 1.0 - pow(1.0 - clampf(since * 4.0, 0.0, 1.0), 3.0)
	return Rect2(W / 2.0 - 330, H * 0.68 - height / 2.0 + (1.0 - e) * 30.0, 660, height)


func _card_frame(t: float, r: Rect2, accent: Color) -> float:
	var since: float = t - game.fx_card_at
	var a := clampf(since * 4.0, 0.0, 1.0)
	draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.35 * a))
	Gfx.rrect(self, Rect2(r.position + Vector2(0, 8), r.size), Color(0, 0, 0, 0.4 * a), 16)
	Gfx.rrect(self, r, Color(Gfx.PANEL, 0.97 * a), 16, Color(accent, 0.8 * a), 2)
	draw_rect(Rect2(r.position + Vector2(16, 0), Vector2(r.size.x - 32, 4)), Color(accent, a))
	return a


func _draw_keys(left: Vector2, keys: Array, width: float) -> void:
	var total := 0.0
	var f := Gfx.font()
	for k in keys:
		total += maxf(Gfx.text_w(Gfx.bold(), k[0], 13) + 12, 22) + 14 + Gfx.text_w(f, k[1], 13) + 18
	var x := left.x + (width - total) / 2.0
	for k in keys:
		x += Gfx.key_hint(self, Vector2(x, left.y), k[0], k[1], 13) + 18


func _draw_card(t: float, title: String, accent: Color, body: String, keys: Array) -> void:
	var r := _card_rect(t, 230)
	_card_frame(t, r, accent)
	Gfx.text_c(self, Gfx.bold(), Vector2(r.get_center().x, r.position.y + 48), title, 34, accent)
	draw_multiline_string(Gfx.font(), Vector2(r.position.x + 40, r.position.y + 96), body, HORIZONTAL_ALIGNMENT_CENTER,
		r.size.x - 80, 16, -1, Gfx.TEXT)
	_draw_keys(Vector2(r.position.x, r.end.y - 30), keys, r.size.x)


func _draw_briefing(t: float) -> void:
	var lv: Dictionary = game.level.def
	var since: float = t - game.fx_card_at
	var e := 1.0 - pow(1.0 - clampf(since * 4.0, 0.0, 1.0), 3.0)
	var r := Rect2(16 - (1.0 - e) * 40.0, 64, 404, 532)
	Gfx.rrect(self, Rect2(r.position + Vector2(0, 8), r.size), Color(0, 0, 0, 0.4 * e), 16)
	Gfx.rrect(self, r, Color(Gfx.PANEL, 0.96 * e), 16, Color(Gfx.GOLD, 0.8 * e), 2)
	draw_rect(Rect2(r.position + Vector2(16, 0), Vector2(r.size.x - 32, 4)), Color(Gfx.GOLD, e))
	var x := r.position.x + 28
	var y := r.position.y + 40
	var f := Gfx.bold()
	var mode := "SOLO"
	if game.net.active:
		mode = "ONLINE · YOU ARE %s" % ["A", "B"][game.net.local_idx]
	draw_string(Gfx.font(), Vector2(x, y), "HEIST %d   ·   LOOP %d OF %d   ·   %s" % [game.level_index + 1, game.loop_no,
		game.max_loops(), mode], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Gfx.TEXT_DIM)
	var best: int = game.best_stars(game.level_index)
	for i in 3:
		Gfx.star(self, Vector2(r.end.x - 70 + i * 20, y - 5), 7, Gfx.GOLD if i < best else Color(1, 1, 1, 0.15))
	var parts := String(lv["name"]).split(". ")
	y += 42
	draw_string(f, Vector2(x, y), (parts[1] if parts.size() > 1 else lv["name"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Gfx.TEXT)
	y += 26
	Gfx.pill(self, Vector2(x + Gfx.text_w(f, "GOAL: " + lv["goal"], 12) / 2.0 + 10, y), "GOAL: " + lv["goal"], 12,
		Gfx.GOOD, Color(0.02, 0.1, 0.05), 8)
	y += 30
	draw_multiline_string(Gfx.font(), Vector2(x, y), lv["hint"], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 56, 14, -1, Gfx.TEXT_DIM)
	y += 168
	draw_line(Vector2(x, y), Vector2(r.end.x - 28, y), Color(1, 1, 1, 0.08), 1.0)
	y += 26
	Gfx.text_c(self, f, Vector2(r.get_center().x, y), "THIS LOOP'S CREW", 13, Gfx.TEXT_DIM)
	y += 28
	var crew: Array = []
	for a in game.lives:
		var you: bool = game.net.active and a.player == ["A", "B"][game.net.local_idx]
		crew.append([("YOU (%s)" % a.player) if you else (a.player if game.is_solo() else "PLAYER " + a.player), a.color, true])
	for g in game.ghosts:
		crew.append([g.tag, g.color.lerp(Gfx.GHOST_TINT, 0.35), false])
	var gx := r.get_center().x
	var widths: Array = []
	var total := 0.0
	for m in crew:
		var w := Gfx.text_w(f, m[0], 13) + 22
		widths.append(w)
		total += w + 6
	gx -= total / 2.0
	for i in crew.size():
		var m: Array = crew[i]
		var col: Color = m[1]
		Gfx.pill(self, Vector2(gx + widths[i] / 2.0, y), m[0], 13, col if m[2] else Color(col, 0.75), Color(0.05, 0.05, 0.1), 8)
		gx += widths[i] + 6
	y += 30
	var expl := "Everyone plays at the same time. When the loop ends, the level rewinds and each of you leaves a ghost that repeats your moves exactly." \
		if game.ghosts.is_empty() else "Ghosts replay their last run exactly (routes on the map). They can't dodge, so plan around them."
	if game.is_solo() and game.ghosts.is_empty():
		expl = "Play a loop. When it ends, the level rewinds and your ghost repeats everything you did, so next loop you have help."
	draw_multiline_string(Gfx.font(), Vector2(x, y), expl, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 56, 13, -1, Gfx.TEXT_DIM)
	var ky := r.end.y - 58
	Gfx.key_hint(self, Vector2(x, ky), "SPACE", "start loop", 13)
	Gfx.key_hint(self, Vector2(x + 190, ky), "BACKSPACE", "undo loop", 13)
	Gfx.key_hint(self, Vector2(x, ky + 32), "[ ]", "change heist", 13)
	Gfx.key_hint(self, Vector2(x + 190, ky + 32), "ESC", "menu", 13)


func _draw_failed(t: float) -> void:
	if t - game.fx_spotted_at < 0.55:
		return
	var a: Actor = game.spotted_actor
	if a == null and game.spotted_by == "police":
		_draw_card(t, "BUSTED!", Gfx.DANGER, "The police arrived at %s.\nOnce you take something valuable, you have %d seconds to get the loot out." % [
			game.fmt_time(game.tick), int(game.level.def.get("police_seconds", Level.POLICE_SECONDS))],
			[["SPACE", "retry loop"], ["BACKSPACE", "undo previous loop"], ["ESC", "menu"]])
		return
	var paradox: bool = a != null and a.is_ghost
	var who: String = a.tag if a else "?"
	var body := ""
	if paradox:
		body = "Ghost %s was spotted by the %s at %s.\nGhosts can't dodge: someone changed what it was counting on." % [who, game.spotted_by, game.fmt_time(game.tick)]
	else:
		body = "Player %s was caught by the %s at %s.\nStay out of the light, or move while it looks away." % [a.player if a else "?", game.spotted_by, game.fmt_time(game.tick)]
	_draw_card(t, "PARADOX!" if paradox else "SPOTTED!", Gfx.DANGER, body,
		[["SPACE", "retry loop"], ["BACKSPACE", "undo previous loop"], ["ESC", "menu"]])


func _draw_won(t: float) -> void:
	var r := _card_rect(t, 290)
	_card_frame(t, r, Gfx.GOLD)
	var cx := r.get_center().x
	Gfx.text_c(self, Gfx.bold(), Vector2(cx, r.position.y + 54), "HEIST COMPLETE!", 38, Gfx.GOLD)
	var stars: int = game.last_stars
	var since: float = t - game.fx_card_at
	for i in 3:
		var appear := clampf((since - 0.25 - i * 0.18) * 6.0, 0.0, 1.0)
		var s := 22.0 * (appear + 0.35 * sin(appear * PI))
		var c := Vector2(cx - 60 + i * 60, r.position.y + 124)
		Gfx.star(self, c, 22, Color(1, 1, 1, 0.1))
		if i < stars and appear > 0.0:
			Gfx.star(self, c, s, Gfx.GOLD)
	Gfx.text_c(self, Gfx.font(), Vector2(cx, r.position.y + 180),
		"Escaped in loop %d  (par %d)   ·   haul: $%d" % [game.loop_no, game.par(), 1000 + haul()], 17, Gfx.TEXT)
	var keys: Array = [["R", "replay heist"], ["ESC", "menu"]]
	if game.level_index < game.levels.size() - 1:
		keys.push_front(["N", "next heist"])
	_draw_keys(Vector2(r.position.x, r.end.y - 30), keys, r.size.x)
	_draw_confetti(t)


func _draw_confetti(t: float) -> void:
	if confetti.is_empty():
		for i in 90:
			confetti.append({"x": randf() * W, "y": -randf() * 400.0, "vy": 120 + randf() * 160, "rot": randf() * TAU,
				"col": [Gfx.GOLD, Gfx.PLAYER["A"], Gfx.PLAYER["B"], Gfx.GOOD][i % 4]})
	var dt := get_process_delta_time()
	for c in confetti:
		c["y"] += c["vy"] * dt
		c["rot"] += dt * 4.0
		var p := Vector2(c["x"] + sin(t * 2.0 + c["rot"]) * 10.0, c["y"])
		if p.y < H:
			draw_set_transform(p, c["rot"], Vector2.ONE)
			draw_rect(Rect2(-3, -5, 6, 10), c["col"])
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ---------------------------------------------------------------- title screen

func _draw_title(t: float) -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.02, 0.025, 0.04, 0.45))
	draw_rect(Rect2(0, 210, W, 400), Color(0.02, 0.025, 0.04, 0.35))
	var f := Gfx.bold()
	var c := Vector2(W / 2.0, 120)
	for i in range(4, 0, -1):
		var off := Vector2(-i * 9 + sin(t * 2.0 + i) * 3.0, i * 3.0)
		Gfx.text_c(self, f, c + off, "ECHO LOOP", 86, Color(Gfx.PLAYER["A"].lerp(Gfx.GHOST_TINT, 0.4), 0.12 * (5 - i)))
	Gfx.text_c(self, f, c + Vector2(4, 5), "ECHO LOOP", 86, Color(0, 0, 0, 0.6))
	Gfx.text_c(self, f, c, "ECHO LOOP", 86, Gfx.TEXT)
	Gfx.text_c(self, Gfx.font(), c + Vector2(0, 58), "Co-op heists where every loop, your past selves join the crew", 19, Gfx.TEXT_DIM)

	var n: int = game.levels.size()
	var cw := 250.0
	var gap := 24.0
	var x0 := W / 2.0 - (n * cw + (n - 1) * gap) / 2.0
	for i in n:
		var lv: Dictionary = game.levels[i]
		var sel := i == title_sel
		var lift := -6.0 - 2.0 * sin(t * 4.0) if sel else 0.0
		var r := Rect2(x0 + i * (cw + gap), 236 + lift, cw, 136)
		Gfx.rrect(self, Rect2(r.position + Vector2(0, 8), r.size), Color(0, 0, 0, 0.4), 14)
		Gfx.rrect(self, r, Color(0.09, 0.1, 0.15) if not sel else Color(0.12, 0.14, 0.21), 14,
			Gfx.GOLD if sel else Gfx.PANEL_EDGE, 2 if sel else 1)
		var parts := String(lv["name"]).split(". ")
		Gfx.text_c(self, f, r.position + Vector2(cw / 2, 36), "HEIST " + parts[0], 13, Gfx.TEXT_DIM)
		Gfx.text_c(self, f, r.position + Vector2(cw / 2, 68), parts[1] if parts.size() > 1 else lv["name"], 22, Gfx.TEXT)
		var best: int = game.best_stars(i)
		for s in 3:
			Gfx.star(self, r.position + Vector2(cw / 2 - 26 + s * 26, 104), 9, Gfx.GOLD if s < best else Color(1, 1, 1, 0.12))

	# menu
	var items := [["SOLO", "Team up with your own ghosts"], ["HOST ONLINE", "Start a game and invite a friend"],
		["JOIN ONLINE", "Join a friend's game by IP"]]
	var y := 404.0
	for i in items.size():
		var sel: bool = i == game.menu_sel
		var col: Color = Gfx.GOLD if sel else Color(1, 1, 1, 0.1)
		Gfx.pill(self, Vector2(W / 2.0 - 120, y + i * 34), "  %s  " % items[i][0], 15, col,
			Color(0.05, 0.05, 0.1) if sel else Gfx.TEXT_DIM, 9)
		draw_string(Gfx.font(), Vector2(W / 2.0 - 30, y + i * 34 + 5), items[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			Gfx.TEXT if sel else Gfx.TEXT_DIM)
	_draw_keys(Vector2(0, 528), [["A / D", "choose heist"], ["W / S", "choose mode"], ["SPACE", "go"]], W)
	if game.title_msg != "":
		Gfx.text_c(self, Gfx.font(), Vector2(W / 2, 570), game.title_msg, 14, Gfx.DANGER)
	else:
		Gfx.text_c(self, Gfx.font(), Vector2(W / 2, 570), "WASD + mouse  ·  E use  ·  F throw  ·  Q ping  ·  gamepad works too", 13,
			Color(Gfx.TEXT_DIM, 0.85))
